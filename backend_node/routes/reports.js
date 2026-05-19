const express = require('express');
const crypto = require('crypto');
const { Op } = require('sequelize');
const { Report, UserScore } = require('../models');

const router = express.Router();
const userRouter = express.Router();
const lineRouter = express.Router();
const reports = new Map();
const userScores = new Map();

function scoreFor(userId) {
  if (!userScores.has(userId)) {
    userScores.set(userId, { score: 0, reportCount: 0, confirmedCount: 0 });
  }
  return userScores.get(userId);
}

function reliability(report) {
  const total = report.votes.confirm + report.votes.deny;
  return total === 0 ? 50 : (report.votes.confirm / total) * 100;
}

function serialize(report) {
  return {
    id: report.id,
    userId: report.userId,
    busId: report.busId,
    line: report.line,
    type: report.type,
    description: report.description,
    photoUrl: report.photoUrl || '',
    timestamp: report.timestamp,
    confirmVotes: report.votes.confirm,
    denyVotes: report.votes.deny,
    voters: report.voters,
    status: report.status,
    reliabilityScore: reliability(report),
  };
}

function reliabilityFromVotes(confirmVotes, denyVotes) {
  const total = confirmVotes + denyVotes;
  return total === 0 ? 50 : (confirmVotes / total) * 100;
}

function serializeDb(report) {
  const plain = report.toJSON ? report.toJSON() : report;
  return {
    id: plain.id,
    userId: plain.userId,
    busId: plain.busId,
    line: plain.line,
    type: plain.type,
    description: plain.description,
    photoUrl: plain.photoUrl || '',
    timestamp: plain.createdAt,
    confirmVotes: plain.confirmVotes,
    denyVotes: plain.denyVotes,
    voters: plain.voters || [],
    status: plain.status,
    reliabilityScore: reliabilityFromVotes(plain.confirmVotes, plain.denyVotes),
  };
}

async function scoreForDb(userId) {
  const [score] = await UserScore.findOrCreate({
    where: { userId },
    defaults: { userId, score: 0, reportCount: 0, confirmedCount: 0 },
  });
  return score;
}

router.post('/', async (req, res) => {
  const { userId, busId, line, type, description, photoUrl } = req.body;
  try {
    const report = await Report.create({
      userId,
      busId,
      line,
      type,
      description: description || '',
      photoUrl: photoUrl || null,
    });
    const score = await scoreForDb(userId);
    await score.increment('reportCount');
    return res.status(201).json(serializeDb(report));
  } catch (_) {}

  const report = {
    id: crypto.randomUUID(),
    userId,
    busId,
    line,
    type,
    description: description || '',
    photoUrl: photoUrl || '',
    timestamp: new Date().toISOString(),
    votes: { confirm: 0, deny: 0 },
    voters: [],
    status: 'open',
  };
  reports.set(report.id, report);
  scoreFor(userId).reportCount += 1;
  res.status(201).json({ ...serialize(report), reliabilityScore: 50 });
});

router.get('/', async (req, res) => {
  const line = req.query.line ? String(req.query.line) : undefined;
  const limit = Number(req.query.limit || 20);
  try {
    const where = line ? { line } : {};
    const dbReports = await Report.findAll({
      where,
      order: [['createdAt', 'DESC']],
      limit,
    });
    return res.json(dbReports.map(serializeDb));
  } catch (_) {}

  const data = [...reports.values()]
    .filter((report) => !line || report.line === line)
    .sort((a, b) => new Date(b.timestamp) - new Date(a.timestamp))
    .slice(0, limit)
    .map(serialize);
  res.json(data);
});

router.post('/:reportId/vote', async (req, res) => {
  const { userId, vote } = req.body;
  try {
    const report = await Report.findByPk(req.params.reportId);
    if (report) {
      if ((report.voters || []).includes(userId)) {
        return res.status(409).json({ error: 'already_voted' });
      }
      if (vote !== 'confirm' && vote !== 'deny') {
        return res.status(400).json({ error: 'invalid_vote' });
      }

      const nextConfirm = report.confirmVotes + (vote === 'confirm' ? 1 : 0);
      const nextDeny = report.denyVotes + (vote === 'deny' ? 1 : 0);
      const nextVoters = [...(report.voters || []), userId];
      const updates = {
        confirmVotes: nextConfirm,
        denyVotes: nextDeny,
        voters: nextVoters,
      };
      const authorScore = await scoreForDb(report.userId);

      if (nextConfirm >= 3 && report.status !== 'confirmed') {
        updates.status = 'confirmed';
        await authorScore.increment({ score: 10, confirmedCount: 1 });
        module.exports
          .sendToUser(report.userId, {
            title: 'Signalement confirmé !',
            body: 'La communauté a validé votre signalement. +10 pts',
            data: { type: 'report_confirmed' },
          })
          .catch(() => {});
      }
      if (nextDeny >= 3 && report.status !== 'dismissed') {
        updates.status = 'dismissed';
        await authorScore.decrement('score', { by: 5 });
      }

      await report.update(updates);
      return res.json(serializeDb(report));
    }
  } catch (_) {}

  const report = reports.get(req.params.reportId);
  if (!report) return res.status(404).json({ error: 'report_not_found' });

  if (report.voters.includes(userId)) {
    return res.status(409).json({ error: 'already_voted' });
  }
  if (vote !== 'confirm' && vote !== 'deny') {
    return res.status(400).json({ error: 'invalid_vote' });
  }

  report.votes[vote] += 1;
  report.voters.push(userId);
  const authorScore = scoreFor(report.userId);

  if (report.votes.confirm >= 3 && report.status !== 'confirmed') {
    report.status = 'confirmed';
    authorScore.score += 10;
    authorScore.confirmedCount += 1;
    module.exports
      .sendToUser(report.userId, {
        title: 'Signalement confirmé !',
        body: 'La communauté a validé votre signalement. +10 pts',
        data: { type: 'report_confirmed' },
      })
      .catch(() => {});
  }
  if (report.votes.deny >= 3 && report.status !== 'dismissed') {
    report.status = 'dismissed';
    authorScore.score -= 5;
  }

  res.json(serialize(report));
});

userRouter.get('/users/:userId/score', async (req, res) => {
  try {
    const score = await scoreForDb(req.params.userId);
    const plain = score.toJSON();
    const badge =
      plain.score >= 100
        ? 'voyageur fiable'
        : plain.score >= 50
          ? 'contributeur actif'
          : null;
    return res.json({ ...plain, badge });
  } catch (_) {}

  const score = scoreFor(req.params.userId);
  const badge =
    score.score >= 100
      ? 'voyageur fiable'
      : score.score >= 50
        ? 'contributeur actif'
        : null;
  res.json({ ...score, badge });
});

lineRouter.get('/:line/reliability', async (req, res) => {
  try {
    const since = new Date(Date.now() - 24 * 60 * 60 * 1000);
    const confirmedCount = await Report.count({
      where: {
        line: req.params.line,
        status: 'confirmed',
        createdAt: { [Op.gte]: since },
      },
    });
    return res.json({
      line: req.params.line,
      reliabilityScore: Math.max(0, 100 - confirmedCount * 10),
      confirmedReportsLast24h: confirmedCount,
    });
  } catch (_) {}

  const since = Date.now() - 24 * 60 * 60 * 1000;
  const confirmedCount = [...reports.values()].filter(
    (report) =>
      report.line === req.params.line &&
      report.status === 'confirmed' &&
      new Date(report.timestamp).getTime() >= since
  ).length;
  res.json({
    line: req.params.line,
    reliabilityScore: Math.max(0, 100 - confirmedCount * 10),
    confirmedReportsLast24h: confirmedCount,
  });
});

module.exports = {
  router,
  userRouter,
  lineRouter,
  sendToUser: async () => null,
};

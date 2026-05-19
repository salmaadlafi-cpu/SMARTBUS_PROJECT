const express = require('express');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const { User } = require('../models');
const { signToken, verifyToken } = require('../middleware/auth');

const router = express.Router();
const saltRounds = Number(process.env.BCRYPT_SALT_ROUNDS || 12);
const jwtSecret =
  process.env.JWT_SECRET || process.env.SECRET_KEY || 'smartbus-dev-secret';
const resetSecret = process.env.JWT_RESET_SECRET || `${jwtSecret}:reset`;

function normalizeEmail(email) {
  return String(email || '').trim().toLowerCase();
}

function validateCredentials(email, password) {
  if (!email.includes('@') || !email.includes('.')) {
    return 'Email invalide.';
  }
  if (String(password || '').length < 6) {
    return 'Le mot de passe doit contenir au moins 6 caracteres.';
  }
  return null;
}

function publicUser(user) {
  return {
    id: user.id,
    email: user.email,
    role: user.role,
    createdAt: user.createdAt,
  };
}

function validatePassword(password) {
  if (String(password || '').length < 6) {
    return 'Le mot de passe doit contenir au moins 6 caracteres.';
  }
  return null;
}

function signPasswordResetToken(user) {
  return jwt.sign(
    {
      sub: String(user.id),
      email: user.email,
      purpose: 'password_reset',
    },
    resetSecret,
    { expiresIn: '15m' }
  );
}

router.post('/register', async (req, res, next) => {
  try {
    const email = normalizeEmail(req.body.email);
    const password = String(req.body.password || '');
    const validationError = validateCredentials(email, password);
    if (validationError) {
      return res.status(400).json({ error: 'validation_error', message: validationError });
    }

    const existing = await User.findOne({ where: { email } });
    if (existing) {
      return res.status(409).json({ error: 'email_exists', message: 'Email deja utilise.' });
    }

    const passwordHash = await bcrypt.hash(password, saltRounds);
    const user = await User.create({ email, passwordHash });
    const token = signToken(user);
    return res.status(201).json({ ok: true, user: publicUser(user), token });
  } catch (error) {
    return next(error);
  }
});

router.post('/login', async (req, res, next) => {
  try {
    const email = normalizeEmail(req.body.email);
    const password = String(req.body.password || '');
    const validationError = validateCredentials(email, password);
    if (validationError) {
      return res.status(400).json({ error: 'validation_error', message: validationError });
    }

    const user = await User.findOne({ where: { email } });
    if (!user || !user.passwordHash) {
      return res.status(401).json({ error: 'invalid_credentials', message: 'Email ou mot de passe incorrect.' });
    }

    const valid = await bcrypt.compare(password, user.passwordHash);
    if (!valid) {
      return res.status(401).json({ error: 'invalid_credentials', message: 'Email ou mot de passe incorrect.' });
    }

    const token = signToken(user);
    return res.json({ ok: true, user: publicUser(user), token });
  } catch (error) {
    return next(error);
  }
});

router.post('/auth/forgot-password', async (req, res, next) => {
  try {
    const email = normalizeEmail(req.body.email);
    if (!email.includes('@') || !email.includes('.')) {
      return res.status(400).json({
        error: 'validation_error',
        message: 'Email invalide.',
      });
    }

    const user = await User.findOne({ where: { email } });
    if (user) {
      const token = signPasswordResetToken(user);
      const resetLink = `${process.env.FRONTEND_URL || 'http://127.0.0.1:8088'}/reset-password?token=${token}`;
      console.log('[SmartBus password reset simulated email]', {
        to: user.email,
        resetLink,
        expiresIn: '15 minutes',
      });
    }

    return res.json({
      ok: true,
      message:
        'Si ce compte existe, un lien de reinitialisation a ete envoye.',
    });
  } catch (error) {
    return next(error);
  }
});

router.post('/auth/reset-password', async (req, res, next) => {
  try {
    const token = String(req.body.token || '');
    const newPassword = String(req.body.new_password || req.body.newPassword || '');
    const validationError = validatePassword(newPassword);
    if (!token || validationError) {
      return res.status(400).json({
        error: 'validation_error',
        message: validationError || 'Token requis.',
      });
    }

    let payload;
    try {
      payload = jwt.verify(token, resetSecret);
    } catch {
      return res.status(401).json({
        error: 'invalid_or_expired_token',
        message: 'Lien de reinitialisation invalide ou expire.',
      });
    }

    if (payload.purpose !== 'password_reset' || !payload.sub) {
      return res.status(401).json({
        error: 'invalid_token_purpose',
        message: 'Token invalide.',
      });
    }

    const user = await User.findByPk(payload.sub);
    if (!user) {
      return res.status(404).json({
        error: 'user_not_found',
        message: 'Utilisateur introuvable.',
      });
    }

    user.passwordHash = await bcrypt.hash(newPassword, saltRounds);
    await user.save();

    return res.json({
      ok: true,
      message: 'Mot de passe reinitialise avec succes.',
    });
  } catch (error) {
    return next(error);
  }
});

router.get('/me', verifyToken, async (req, res, next) => {
  try {
    const user = await User.findByPk(req.user.sub);
    if (!user) return res.status(404).json({ error: 'user_not_found' });
    return res.json({ user: publicUser(user) });
  } catch (error) {
    return next(error);
  }
});

router.get('/protected', verifyToken, (req, res) => {
  res.json({ ok: true, user: req.user });
});

module.exports = router;

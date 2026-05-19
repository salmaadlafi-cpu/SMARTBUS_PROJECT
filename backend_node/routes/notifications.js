const express = require('express');
const admin = require('firebase-admin');
const { User } = require('../models');

const router = express.Router();
const tokenStore = new Map();

if (!admin.apps.length && process.env.FIREBASE_SERVICE_ACCOUNT) {
  try {
    admin.initializeApp({
      credential: admin.credential.cert(
        JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT)
      ),
    });
  } catch (error) {
    console.warn('Firebase admin init skipped:', error.message);
  }
}

router.post('/register', async (req, res) => {
  const { userId, fcmToken } = req.body;
  if (!userId || !fcmToken) {
    return res.status(400).json({ error: 'userId_and_fcmToken_required' });
  }
  tokenStore.set(userId, fcmToken);
  try {
    await User.update({ fcmToken }, { where: { id: userId } });
  } catch (_) {}
  res.json({ ok: true });
});

async function sendToUser(userId, { title, body, data = {} }) {
  const token = tokenStore.get(userId);
  if (!token || !admin.apps.length) return null;
  return admin.messaging().send({
    token,
    notification: { title, body },
    data,
    android: { priority: 'high' },
    apns: { payload: { aps: { sound: 'default' } } },
  });
}

async function sendSilent(userId, data) {
  const token = tokenStore.get(userId);
  if (!token || !admin.apps.length) return null;
  return admin.messaging().send({
    token,
    data,
    android: { priority: 'high' },
    apns: {
      headers: { 'apns-push-type': 'background' },
      payload: { aps: { 'content-available': 1 } },
    },
  });
}

module.exports = { router, sendToUser, sendSilent, tokenStore };

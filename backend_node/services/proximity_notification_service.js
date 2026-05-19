const admin = require('firebase-admin');
const { sequelize } = require('../config/database');

const PROXIMITY_METERS = Number(process.env.BUS_PROXIMITY_METERS || 500);

async function findNearbyFavoriteStops() {
  const [rows] = await sequelize.query(
    `
    SELECT
      u.id::text AS user_id,
      u.fcm_token,
      b.id AS bus_id,
      b.number AS bus_number,
      b.line,
      bs.id AS stop_id,
      bs.name AS stop_name,
      ST_Distance(
        ST_SetSRID(ST_MakePoint(b.longitude::double precision, b.latitude::double precision), 4326)::geography,
        ST_SetSRID(ST_MakePoint(bs.longitude::double precision, bs.latitude::double precision), 4326)::geography
      ) AS distance_meters
    FROM user_favorite_stops ufs
    JOIN users u ON u.id::text = ufs.user_id
    JOIN bus_stops bs ON bs.id = ufs.stop_id
    JOIN buses b ON b.line = bs.line
    WHERE u.fcm_token IS NOT NULL
      AND ST_DWithin(
        ST_SetSRID(ST_MakePoint(b.longitude::double precision, b.latitude::double precision), 4326)::geography,
        ST_SetSRID(ST_MakePoint(bs.longitude::double precision, bs.latitude::double precision), 4326)::geography,
        :meters
      )
    ORDER BY distance_meters ASC;
    `,
    { replacements: { meters: PROXIMITY_METERS } }
  );
  return rows;
}

async function sendBusApproachNotification(row) {
  if (!admin.apps.length) return null;
  return admin.messaging().send({
    token: row.fcm_token,
    notification: {
      title: 'SmartBus',
      body: `Votre bus de la ligne ${row.line} approche ! Il est a moins de 5 minutes de votre arret.`,
    },
    data: {
      type: 'eta_alert',
      userId: String(row.user_id),
      busId: String(row.bus_id),
      stopId: String(row.stop_id),
      line: String(row.line),
      distance: String(Math.round(Number(row.distance_meters || 0))),
    },
    android: { priority: 'high' },
    apns: { payload: { aps: { sound: 'default' } } },
  });
}

async function checkBusProximityAndNotify() {
  const rows = await findNearbyFavoriteStops();
  const sent = new Set();
  for (const row of rows) {
    const key = `${row.user_id}:${row.bus_id}:${row.stop_id}`;
    if (sent.has(key)) continue;
    sent.add(key);
    await sendBusApproachNotification(row).catch(() => null);
  }
  return sent.size;
}

function startProximityScheduler(intervalMs = 60 * 1000) {
  return setInterval(() => {
    checkBusProximityAndNotify().catch((error) => {
      console.error('Proximity notification error:', error.message);
    });
  }, intervalMs);
}

module.exports = {
  findNearbyFavoriteStops,
  checkBusProximityAndNotify,
  startProximityScheduler,
};

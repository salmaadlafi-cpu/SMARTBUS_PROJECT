require('dotenv').config();

const { Sequelize } = require('sequelize');

const databaseUrl =
  process.env.DATABASE_URL ||
  'postgres://smartbus:smartbus123@localhost:5432/smartbus_db';

const sequelize = new Sequelize(databaseUrl, {
  dialect: 'postgres',
  logging: process.env.SQL_LOGGING === 'true' ? console.log : false,
});

async function initDatabase() {
  await sequelize.authenticate();
  await sequelize.query('CREATE EXTENSION IF NOT EXISTS postgis;');
  await sequelize.sync({ alter: process.env.DB_SYNC_ALTER === 'true' });
  await sequelize.query(
    'ALTER TABLE users ADD COLUMN IF NOT EXISTS password_hash VARCHAR(255);'
  );
  await sequelize.query('ALTER TABLE users ADD COLUMN IF NOT EXISTS fcm_token TEXT;');
  await sequelize.query('ALTER TABLE reports ADD COLUMN IF NOT EXISTS photo_url TEXT;');
  await sequelize.query(`
    CREATE TABLE IF NOT EXISTS user_favorite_stops (
      user_id VARCHAR(120) NOT NULL,
      stop_id INTEGER NOT NULL REFERENCES bus_stops(id) ON DELETE CASCADE,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      PRIMARY KEY (user_id, stop_id)
    );
  `);
  await sequelize.query(
    'CREATE INDEX IF NOT EXISTS idx_user_favorite_stops_user ON user_favorite_stops(user_id);'
  );
}

module.exports = { sequelize, initDatabase };

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(180) NOT NULL UNIQUE,
  password_hash VARCHAR(255),
  password VARCHAR(255),
  role VARCHAR(40) NOT NULL DEFAULT 'passenger',
  fcm_token TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS buses (
  id SERIAL PRIMARY KEY,
  number VARCHAR(40) NOT NULL UNIQUE,
  line VARCHAR(20) NOT NULL,
  latitude NUMERIC(10, 7) NOT NULL,
  longitude NUMERIC(10, 7) NOT NULL,
  location GEOGRAPHY(POINT, 4326) NOT NULL,
  speed INTEGER NOT NULL DEFAULT 0,
  status VARCHAR(30) NOT NULL DEFAULT 'on_time',
  favorite BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bus_stops (
  id SERIAL PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  latitude NUMERIC(10, 7) NOT NULL,
  longitude NUMERIC(10, 7) NOT NULL,
  location GEOGRAPHY(POINT, 4326) NOT NULL,
  line VARCHAR(20) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS eta_infos (
  id SERIAL PRIMARY KEY,
  bus_id INTEGER NOT NULL REFERENCES buses(id) ON DELETE CASCADE,
  stop_id INTEGER NOT NULL REFERENCES bus_stops(id) ON DELETE CASCADE,
  eta_minutes INTEGER NOT NULL,
  delayed BOOLEAN NOT NULL DEFAULT FALSE,
  source VARCHAR(40) NOT NULL DEFAULT 'classic',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id VARCHAR(120) NOT NULL,
  bus_id INTEGER NOT NULL,
  line VARCHAR(20) NOT NULL,
  type VARCHAR(40) NOT NULL,
  description VARCHAR(240) NOT NULL DEFAULT '',
  photo_url TEXT,
  confirm_votes INTEGER NOT NULL DEFAULT 0,
  deny_votes INTEGER NOT NULL DEFAULT 0,
  voters TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  status VARCHAR(30) NOT NULL DEFAULT 'open',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS subscriptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id VARCHAR(120) NOT NULL UNIQUE,
  stripe_customer_id VARCHAR(120),
  stripe_subscription_id VARCHAR(120),
  active BOOLEAN NOT NULL DEFAULT FALSE,
  current_period_end INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS line_reliability (
  line VARCHAR(20) PRIMARY KEY,
  reliability_score NUMERIC(5, 2) NOT NULL DEFAULT 100,
  confirmed_reports_last_24h INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS user_scores (
  user_id VARCHAR(120) PRIMARY KEY,
  score INTEGER NOT NULL DEFAULT 0,
  report_count INTEGER NOT NULL DEFAULT 0,
  confirmed_count INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS user_favorite_stops (
  user_id VARCHAR(120) NOT NULL,
  stop_id INTEGER NOT NULL REFERENCES bus_stops(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, stop_id)
);

CREATE INDEX IF NOT EXISTS idx_buses_line ON buses(line);
CREATE INDEX IF NOT EXISTS idx_buses_location ON buses USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_bus_stops_line ON bus_stops(line);
CREATE UNIQUE INDEX IF NOT EXISTS idx_bus_stops_line_name ON bus_stops(line, name);
CREATE INDEX IF NOT EXISTS idx_bus_stops_location ON bus_stops USING GIST(location);
CREATE INDEX IF NOT EXISTS idx_eta_infos_bus_stop ON eta_infos(bus_id, stop_id);
CREATE INDEX IF NOT EXISTS idx_reports_line ON reports(line);
CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status);
CREATE INDEX IF NOT EXISTS idx_user_favorite_stops_user ON user_favorite_stops(user_id);

INSERT INTO bus_stops (name, latitude, longitude, location, line)
VALUES
  ('Arret 01', 32.316087, -6.382085, ST_SetSRID(ST_MakePoint(-6.382085, 32.316087), 4326)::geography, 'L1'),
  ('Arret 02', 32.326368, -6.378544, ST_SetSRID(ST_MakePoint(-6.378544, 32.326368), 4326)::geography, 'L1'),
  ('Arret 03', 32.330875, -6.376741, ST_SetSRID(ST_MakePoint(-6.376741, 32.330875), 4326)::geography, 'L1'),
  ('Arret 04', 32.335977, -6.374638, ST_SetSRID(ST_MakePoint(-6.374638, 32.335977), 4326)::geography, 'L1'),
  ('Arret 05', 32.335941, -6.368013, ST_SetSRID(ST_MakePoint(-6.368013, 32.335941), 4326)::geography, 'L1'),
  ('Arret 06', 32.334099, -6.358422, ST_SetSRID(ST_MakePoint(-6.358422, 32.334099), 4326)::geography, 'L1'),
  ('Arret 07', 32.337082, -6.352516, ST_SetSRID(ST_MakePoint(-6.352516, 32.337082), 4326)::geography, 'L1'),
  ('Arret 08', 32.339165, -6.346046, ST_SetSRID(ST_MakePoint(-6.346046, 32.339165), 4326)::geography, 'L1'),
  ('Arret 09', 32.341260, -6.343546, ST_SetSRID(ST_MakePoint(-6.343546, 32.341260), 4326)::geography, 'L1'),
  ('Arret 10', 32.345160, -6.341121, ST_SetSRID(ST_MakePoint(-6.341121, 32.345160), 4326)::geography, 'L1'),
  ('Arret 11', 32.347551, -6.338892, ST_SetSRID(ST_MakePoint(-6.338892, 32.347551), 4326)::geography, 'L1'),
  ('Arret 12', 32.352804, -6.336667, ST_SetSRID(ST_MakePoint(-6.336667, 32.352804), 4326)::geography, 'L1'),
  ('Arret 13', 32.362304, -6.331338, ST_SetSRID(ST_MakePoint(-6.331338, 32.362304), 4326)::geography, 'L1'),
  ('Arret 14', 32.375948, -6.322695, ST_SetSRID(ST_MakePoint(-6.322695, 32.375948), 4326)::geography, 'L1'),
  ('Arret 15', 32.376355, -6.321309, ST_SetSRID(ST_MakePoint(-6.321309, 32.376355), 4326)::geography, 'L1'),
  ('Arret 16', 32.374890, -6.320470, ST_SetSRID(ST_MakePoint(-6.320470, 32.374890), 4326)::geography, 'L1'),
  ('Arret 17', 32.372911, -6.319364, ST_SetSRID(ST_MakePoint(-6.319364, 32.372911), 4326)::geography, 'L1'),
  ('Arret 18', 32.371178, -6.318506, ST_SetSRID(ST_MakePoint(-6.318506, 32.371178), 4326)::geography, 'L1'),
  ('Arret 19', 32.366722, -6.316079, ST_SetSRID(ST_MakePoint(-6.316079, 32.366722), 4326)::geography, 'L1'),
  ('Arret 20', 32.372090, -6.314143, ST_SetSRID(ST_MakePoint(-6.314143, 32.372090), 4326)::geography, 'L1'),
  ('Arret 21', 32.376345, -6.316441, ST_SetSRID(ST_MakePoint(-6.316441, 32.376345), 4326)::geography, 'L1')
ON CONFLICT DO NOTHING;

INSERT INTO buses (number, line, latitude, longitude, location, speed, status, favorite)
VALUES
  ('B-101', 'L1', 32.337082, -6.352516, ST_SetSRID(ST_MakePoint(-6.352516, 32.337082), 4326)::geography, 28, 'on_time', TRUE),
  ('B-204', 'L1', 32.335941, -6.368013, ST_SetSRID(ST_MakePoint(-6.368013, 32.335941), 4326)::geography, 12, 'delayed', FALSE),
  ('B-310', 'L1', 32.376355, -6.321309, ST_SetSRID(ST_MakePoint(-6.321309, 32.376355), 4326)::geography, 24, 'on_time', TRUE)
ON CONFLICT (number) DO NOTHING;

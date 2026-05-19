# SmartBus PostgreSQL/PostGIS backend

This backend now supports a persistent PostgreSQL database with PostGIS for GPS coordinates.

## Stack

- Node.js + Express.js
- Sequelize ORM
- PostgreSQL
- PostGIS geography points for buses and stops

## Start PostGIS with Docker

```powershell
cd C:\Users\ordi\Desktop\smartbus_project\backend_node
docker compose up -d postgres
```

The database is initialized by `db/init.sql`.

## Run the Node API locally

```powershell
cd C:\Users\ordi\Desktop\smartbus_project\backend_node
copy .env.example .env
npm.cmd install
npm.cmd start
```

Default database URL:

```text
postgres://smartbus:smartbus123@localhost:5432/smartbus_db
```

## Seed manually

The API seeds automatically at startup when PostgreSQL is available. You can also run:

```powershell
npm.cmd run seed
```

## Main tables

- `users`
- `buses`
- `bus_stops`
- `eta_infos`
- `reports`
- `subscriptions`
- `line_reliability`
- `user_scores`

## PostGIS fields

`buses.location` and `bus_stops.location` are `GEOGRAPHY(POINT, 4326)` columns.

Coordinates are stored twice:

- `latitude` and `longitude` for simple API/mobile use
- `location` for geospatial queries and distance calculations

## API examples

List stops:

```http
GET /api/bus-stops
```

Find nearby stops with PostGIS:

```http
GET /api/bus-stops?lat=32.337082&lng=-6.352516&radiusMeters=1500
```

Create a stop:

```http
POST /api/bus-stops
Content-Type: application/json

{
  "name": "Arret 22",
  "latitude": 32.380000,
  "longitude": -6.310000,
  "line": "L1"
}
```

Update bus GPS position:

```http
PATCH /api/buses/1/location
Content-Type: application/json

{
  "latitude": 32.337900,
  "longitude": -6.350100,
  "speed": 22,
  "status": "on_time"
}
```

Find nearby buses:

```http
GET /api/buses/nearby?lat=32.337082&lng=-6.352516&radiusMeters=2000
```

Store ETA:

```http
POST /api/eta-infos
Content-Type: application/json

{
  "busId": 1,
  "stopId": 7,
  "etaMinutes": 4,
  "delayed": false,
  "source": "classic"
}
```

## Compatibility endpoints

The existing Flutter app still uses:

- `GET /stops`
- `GET /buses`

When PostgreSQL is connected, these endpoints read from the database. If PostgreSQL is unavailable, the API falls back to the old in-memory arrays.

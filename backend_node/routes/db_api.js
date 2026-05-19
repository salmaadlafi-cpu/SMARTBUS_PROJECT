const express = require('express');
const { QueryTypes } = require('sequelize');
const { sequelize, Bus, BusStop, EtaInfo } = require('../models');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

function point(longitude, latitude) {
  return {
    type: 'Point',
    coordinates: [Number(longitude), Number(latitude)],
  };
}

function busStopPayload(body) {
  return {
    name: body.name,
    latitude: Number(body.latitude),
    longitude: Number(body.longitude),
    line: body.line,
    location: point(body.longitude, body.latitude),
  };
}

function busPayload(body) {
  return {
    number: body.number,
    line: body.line,
    latitude: Number(body.latitude),
    longitude: Number(body.longitude),
    speed: Number(body.speed || 0),
    status: body.status || 'on_time',
    favorite: body.favorite === true,
    location: point(body.longitude, body.latitude),
  };
}

router.get('/bus-stops', async (req, res, next) => {
  try {
    const { line, lat, lng, radiusMeters = 2000 } = req.query;
    if (lat && lng) {
      const replacements = {
        latitude: Number(lat),
        longitude: Number(lng),
        radiusMeters: Number(radiusMeters),
        line: line || null,
      };
      const stops = await sequelize.query(
        `
        SELECT
          id,
          name,
          latitude,
          longitude,
          line,
          created_at AS "createdAt",
          ST_Distance(
            location,
            ST_SetSRID(ST_MakePoint(:longitude, :latitude), 4326)::geography
          ) AS "distanceMeters"
        FROM bus_stops
        WHERE (:line IS NULL OR line = :line)
          AND ST_DWithin(
            location,
            ST_SetSRID(ST_MakePoint(:longitude, :latitude), 4326)::geography,
            :radiusMeters
          )
        ORDER BY "distanceMeters" ASC;
        `,
        { replacements, type: QueryTypes.SELECT }
      );
      return res.json(stops);
    }

    const where = line ? { line } : {};
    const stops = await BusStop.findAll({ where, order: [['id', 'ASC']] });
    res.json(stops);
  } catch (error) {
    next(error);
  }
});

router.get('/bus-stops/:id', async (req, res, next) => {
  try {
    const stop = await BusStop.findByPk(req.params.id);
    if (!stop) return res.status(404).json({ error: 'bus_stop_not_found' });
    res.json(stop);
  } catch (error) {
    next(error);
  }
});

router.post('/bus-stops', verifyToken, async (req, res, next) => {
  try {
    const stop = await BusStop.create(busStopPayload(req.body));
    res.status(201).json(stop);
  } catch (error) {
    next(error);
  }
});

router.put('/bus-stops/:id', verifyToken, async (req, res, next) => {
  try {
    const stop = await BusStop.findByPk(req.params.id);
    if (!stop) return res.status(404).json({ error: 'bus_stop_not_found' });
    await stop.update(busStopPayload(req.body));
    res.json(stop);
  } catch (error) {
    next(error);
  }
});

router.delete('/bus-stops/:id', verifyToken, async (req, res, next) => {
  try {
    const deleted = await BusStop.destroy({ where: { id: req.params.id } });
    if (!deleted) return res.status(404).json({ error: 'bus_stop_not_found' });
    res.json({ ok: true });
  } catch (error) {
    next(error);
  }
});

router.post('/users/:userId/favorite-stops', async (req, res, next) => {
  try {
    const userId = String(req.params.userId);
    const stopId = Number(req.body.stopId);
    const favorite = req.body.favorite === true;
    if (!userId || !Number.isInteger(stopId)) {
      return res.status(400).json({ error: 'user_id_and_stop_id_required' });
    }
    if (favorite) {
      await sequelize.query(
        `
        INSERT INTO user_favorite_stops (user_id, stop_id)
        VALUES (:userId, :stopId)
        ON CONFLICT (user_id, stop_id) DO NOTHING;
        `,
        { replacements: { userId, stopId } }
      );
    } else {
      await sequelize.query(
        `
        DELETE FROM user_favorite_stops
        WHERE user_id = :userId AND stop_id = :stopId;
        `,
        { replacements: { userId, stopId } }
      );
    }
    res.json({ ok: true, favorite });
  } catch (error) {
    next(error);
  }
});

router.get('/buses', async (req, res, next) => {
  try {
    const where = req.query.line ? { line: req.query.line } : {};
    const buses = await Bus.findAll({ where, order: [['id', 'ASC']] });
    res.json(buses);
  } catch (error) {
    next(error);
  }
});

router.post('/buses', verifyToken, async (req, res, next) => {
  try {
    const bus = await Bus.create(busPayload(req.body));
    res.status(201).json(bus);
  } catch (error) {
    next(error);
  }
});

router.patch('/buses/:id/location', verifyToken, async (req, res, next) => {
  try {
    const bus = await Bus.findByPk(req.params.id);
    if (!bus) return res.status(404).json({ error: 'bus_not_found' });
    await bus.update({
      latitude: Number(req.body.latitude),
      longitude: Number(req.body.longitude),
      speed: Number(req.body.speed ?? bus.speed),
      status: req.body.status || bus.status,
      location: point(req.body.longitude, req.body.latitude),
    });
    res.json(bus);
  } catch (error) {
    next(error);
  }
});

router.get('/buses/nearby', async (req, res, next) => {
  try {
    const { lat, lng, radiusMeters = 2000 } = req.query;
    const buses = await sequelize.query(
      `
      SELECT
        id,
        number,
        line,
        latitude,
        longitude,
        speed,
        status,
        favorite,
        ST_Distance(
          location,
          ST_SetSRID(ST_MakePoint(:longitude, :latitude), 4326)::geography
        ) AS "distanceMeters"
      FROM buses
      WHERE ST_DWithin(
        location,
        ST_SetSRID(ST_MakePoint(:longitude, :latitude), 4326)::geography,
        :radiusMeters
      )
      ORDER BY "distanceMeters" ASC;
      `,
      {
        replacements: {
          latitude: Number(lat),
          longitude: Number(lng),
          radiusMeters: Number(radiusMeters),
        },
        type: QueryTypes.SELECT,
      }
    );
    res.json(buses);
  } catch (error) {
    next(error);
  }
});

router.get('/eta-infos', async (req, res, next) => {
  try {
    const where = {};
    if (req.query.busId) where.busId = Number(req.query.busId);
    if (req.query.stopId) where.stopId = Number(req.query.stopId);
    const etas = await EtaInfo.findAll({ where, order: [['createdAt', 'DESC']] });
    res.json(etas);
  } catch (error) {
    next(error);
  }
});

router.post('/eta-infos', verifyToken, async (req, res, next) => {
  try {
    const eta = await EtaInfo.create({
      busId: Number(req.body.busId),
      stopId: Number(req.body.stopId),
      etaMinutes: Number(req.body.etaMinutes),
      delayed: req.body.delayed === true,
      source: req.body.source || 'classic',
    });
    res.status(201).json(eta);
  } catch (error) {
    next(error);
  }
});

module.exports = router;

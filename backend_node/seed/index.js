const { Bus, BusStop } = require('../models');
const { busStops } = require('./bus_stops');

const buses = [
  {
    number: 'B-101',
    line: 'L1',
    latitude: 32.337082,
    longitude: -6.352516,
    speed: 28,
    status: 'on_time',
    favorite: true,
  },
  {
    number: 'B-204',
    line: 'L1',
    latitude: 32.335941,
    longitude: -6.368013,
    speed: 12,
    status: 'delayed',
    favorite: false,
  },
  {
    number: 'B-310',
    line: 'L1',
    latitude: 32.376355,
    longitude: -6.321309,
    speed: 24,
    status: 'on_time',
    favorite: true,
  },
];

async function seedDatabase() {
  const stopCount = await BusStop.count();
  if (stopCount === 0) {
    await BusStop.bulkCreate(busStops);
  }

  const busCount = await Bus.count();
  if (busCount === 0) {
    await Bus.bulkCreate(
      buses.map((bus) => ({
        ...bus,
        location: {
          type: 'Point',
          coordinates: [bus.longitude, bus.latitude],
        },
      }))
    );
  }
}

module.exports = { seedDatabase };

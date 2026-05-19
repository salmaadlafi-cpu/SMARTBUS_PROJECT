require('dotenv').config();

const express = require('express');
const cors = require('cors');
const subscriptionsRouter = require('./routes/subscriptions');
const authRouter = require('./routes/auth');
const chatbotPlacesRouter = require('./routes/chatbot_places');
const {
  geocodePlaceText,
  findBestBusRoute,
  formatRouteReply,
} = require('./services/places_route_service');
const { initDatabase } = require('./config/database');
const { Bus, BusStop } = require('./models');
const { seedDatabase } = require('./seed');
const dbApiRouter = require('./routes/db_api');
const {
  router: notifRouter,
  sendToUser,
  sendSilent,
  tokenStore,
} = require('./routes/notifications');
const { startScheduler } = require('./routes/notifications_scheduler');
const reportsModule = require('./routes/reports');
const { startProximityScheduler } = require('./services/proximity_notification_service');

const app = express();
const port = process.env.PORT || 3000;
const aiServiceUrl = process.env.AI_SERVICE_URL || 'http://localhost:5001';
let databaseReady = false;

app.use(cors());
app.use('/webhooks/stripe', express.raw({ type: 'application/json' }));
app.use(express.json());
app.use('/', authRouter);
app.use('/', chatbotPlacesRouter);
app.use('/', subscriptionsRouter);
app.use('/notifications', notifRouter);
reportsModule.sendToUser = sendToUser;
app.use('/reports', reportsModule.router);
app.use('/', reportsModule.userRouter);
app.use('/lines', reportsModule.lineRouter);
app.use('/api', dbApiRouter);

const stops = [
  { id: 1, name: 'Arret 01', lat: 32.316087, lng: -6.382085, line: 'L1', distance: 180 },
  { id: 2, name: 'Arret 02', lat: 32.326368, lng: -6.378544, line: 'L1', distance: 360 },
  { id: 3, name: 'Arret 03', lat: 32.330875, lng: -6.376741, line: 'L1', distance: 540 },
  { id: 4, name: 'Arret 04', lat: 32.335977, lng: -6.374638, line: 'L1', distance: 720 },
  { id: 5, name: 'Arret 05', lat: 32.335941, lng: -6.368013, line: 'L1', distance: 900 },
  { id: 6, name: 'Arret 06', lat: 32.334099, lng: -6.358422, line: 'L1', distance: 1080 },
  { id: 7, name: 'Arret 07', lat: 32.337082, lng: -6.352516, line: 'L1', distance: 1260 },
  { id: 8, name: 'Arret 08', lat: 32.339165, lng: -6.346046, line: 'L1', distance: 1440 },
  { id: 9, name: 'Arret 09', lat: 32.341260, lng: -6.343546, line: 'L1', distance: 1620 },
  { id: 10, name: 'Arret 10', lat: 32.345160, lng: -6.341121, line: 'L1', distance: 1800 },
  { id: 11, name: 'Arret 11', lat: 32.347551, lng: -6.338892, line: 'L1', distance: 1980 },
  { id: 12, name: 'Arret 12', lat: 32.352804, lng: -6.336667, line: 'L1', distance: 2160 },
  { id: 13, name: 'Arret 13', lat: 32.362304, lng: -6.331338, line: 'L1', distance: 2340 },
  { id: 14, name: 'Arret 14', lat: 32.375948, lng: -6.322695, line: 'L1', distance: 2520 },
  { id: 15, name: 'Arret 15', lat: 32.376355, lng: -6.321309, line: 'L1', distance: 2700 },
  { id: 16, name: 'Arret 16', lat: 32.374890, lng: -6.320470, line: 'L1', distance: 2880 },
  { id: 17, name: 'Arret 17', lat: 32.372911, lng: -6.319364, line: 'L1', distance: 3060 },
  { id: 18, name: 'Arret 18', lat: 32.371178, lng: -6.318506, line: 'L1', distance: 3240 },
  { id: 19, name: 'Arret 19', lat: 32.366722, lng: -6.316079, line: 'L1', distance: 3420 },
  { id: 20, name: 'Arret 20', lat: 32.372090, lng: -6.314143, line: 'L1', distance: 3600 },
  { id: 21, name: 'Arret 21', lat: 32.376345, lng: -6.316441, line: 'L1', distance: 3780 }
];

let buses = [
  { id: 1, number: 'B-101', line: 'L1', lat: 32.337082, lng: -6.352516, speed: 28, status: 'on_time', favorite: true },
  { id: 2, number: 'B-204', line: 'L1', lat: 32.335941, lng: -6.368013, speed: 12, status: 'delayed', favorite: false },
  { id: 3, number: 'B-310', line: 'L1', lat: 32.376355, lng: -6.321309, speed: 24, status: 'on_time', favorite: true }
];

const routes = [
  { id: 'L1', name: 'L1 Centre - Gare', stops: ['Centre Ville', 'Gare Routiere'], duration: 18, transfers: 0 },
  { id: 'L2', name: 'L2 Centre - ENSA', stops: ['Centre Ville', 'Faculte Polydisciplinaire', 'ENSA Beni Mellal'], duration: 24, transfers: 0 },
  { id: 'L3', name: 'L3 Hopital - Centre', stops: ['Hopital Regional', 'Centre Ville'], duration: 15, transfers: 0 }
];

function moveBuses() {
  buses = buses.map((bus, index) => {
    const step = 0.00035 + index * 0.00008;
    const lat = bus.lat + Math.sin(Date.now() / 7000 + index) * step;
    const lng = bus.lng + Math.cos(Date.now() / 6500 + index) * step;
    const speed = Math.max(8, Math.round(bus.speed + Math.sin(Date.now() / 5000 + index) * 4));
    return { ...bus, lat, lng, speed, status: speed < 16 ? 'delayed' : 'on_time' };
  });
}

function getBuses() {
  moveBuses();
  return buses;
}

function dbStopToApi(stop, index = 0) {
  const plain = stop.toJSON ? stop.toJSON() : stop;
  return {
    id: plain.id,
    name: plain.name,
    lat: Number(plain.latitude),
    lng: Number(plain.longitude),
    line: plain.line,
    distance: plain.distance ?? (index + 1) * 180,
  };
}

function dbBusToApi(bus) {
  const plain = bus.toJSON ? bus.toJSON() : bus;
  return {
    id: plain.id,
    number: plain.number,
    line: plain.line,
    lat: Number(plain.latitude),
    lng: Number(plain.longitude),
    speed: plain.speed,
    status: plain.status,
    favorite: plain.favorite,
  };
}

function classicEta(distanceMeters, speedKmh = 24) {
  const minutes = Math.ceil((distanceMeters / 1000 / Math.max(speedKmh, 8)) * 60);
  return Math.max(1, minutes);
}

async function predictEta(distance, timeOfDay) {
  try {
    const url = new URL('/predict', aiServiceUrl);
    url.searchParams.set('distance', String(distance));
    url.searchParams.set('time_of_day', String(timeOfDay));
    const response = await fetch(url);
    if (!response.ok) throw new Error('AI service failed');
    return await response.json();
  } catch {
    const fallback = Math.ceil(distance / 170 + (timeOfDay >= 17 ? 3 : 0));
    return { eta_ai: fallback, reason: 'AI fallback estimate' };
  }
}

app.get('/health', (_req, res) => {
  res.json({ status: 'ok', service: 'smartbus-node-api' });
});

app.get('/buses', async (_req, res, next) => {
  try {
    if (databaseReady) {
      const dbBuses = await Bus.findAll({ order: [['id', 'ASC']] });
      return res.json(dbBuses.map(dbBusToApi));
    }
  } catch (error) {
    return next(error);
  }
  moveBuses();
  res.json(buses);
});

app.get('/stops', async (_req, res, next) => {
  try {
    if (databaseReady) {
      const dbStops = await BusStop.findAll({ order: [['id', 'ASC']] });
      return res.json(dbStops.map(dbStopToApi));
    }
  } catch (error) {
    return next(error);
  }
  res.json(stops);
});

app.get('/eta', async (req, res) => {
  const busId = Number(req.query.busId || buses[0].id);
  const stopId = Number(req.query.stopId || stops[0].id);
  const userId = String(req.query.userId || 'local-passenger');
  const bus = buses.find((item) => item.id === busId) || buses[0];
  const stop = stops.find((item) => item.id === stopId) || stops[0];
  const eta = classicEta(stop.distance, bus.speed);
  res.json({
    busId: bus.id,
    busNumber: bus.number,
    stopId: stop.id,
    stopName: stop.name,
    eta,
    delayed: bus.status === 'delayed',
    status: bus.status
  });
  if (eta > 0 && eta <= 5) {
    sendToUser(userId, {
      title: 'Ton bus arrive bientôt',
      body: `Bus ${bus.line} dans ${eta} min — prépare-toi !`,
      data: { type: 'eta_alert', busId: String(bus.id) }
    }).catch(() => {});
  }
  sendSilent(userId, { type: 'eta_update', eta: String(eta) }).catch(() => {});
});

app.get('/predict', async (req, res) => {
  const distance = Number(req.query.distance || 750);
  const timeOfDay = Number(req.query.timeOfDay || new Date().getHours());
  const classic = classicEta(distance);
  const prediction = await predictEta(distance, timeOfDay);
  res.json({
    eta_classic: classic,
    eta_ai: prediction.eta_ai,
    reason: prediction.reason || (prediction.eta_ai > classic ? 'traffic detected' : 'normal traffic')
  });
});

app.get('/route', (req, res) => {
  const start = String(req.query.start || 'Centre Ville').toLowerCase();
  const destination = String(req.query.destination || 'ENSA').toLowerCase();
  const direct = routes.find((route) =>
    route.stops.some((stop) => stop.toLowerCase().includes(start)) &&
    route.stops.some((stop) => stop.toLowerCase().includes(destination))
  );
  const route = direct || {
    id: 'L1+L2',
    name: 'L1 puis L2 via Centre Ville',
    stops: ['Gare Routiere', 'Centre Ville', 'ENSA Beni Mellal'],
    duration: 34,
    transfers: 1
  };
  res.json({
    start: req.query.start || 'Centre Ville',
    destination: req.query.destination || 'ENSA Beni Mellal',
    bestRoute: route.name,
    duration: route.duration,
    transfers: route.transfers,
    stops: route.stops
  });
});

app.post('/chatbot', async (req, res, next) => {
  const rawMessage = String(req.body.message || '').trim();
  const message = rawMessage.toLowerCase();
  let reply = 'Je peux vous aider à trouver une ligne, un arrêt, un itinéraire ou une estimation d’arrivée.';
  if (message.includes('ensa')) {
    reply = 'Pour aller à ENSA, prenez la ligne L2 depuis Centre Ville ou Faculté Polydisciplinaire.';
  } else if (message.includes('hopital')) {
    reply = 'La ligne L3 dessert Hôpital Régional et Centre Ville.';
  } else if (message.includes('retard') || message.includes('delay')) {
    reply = 'Les retards sont surveillés en temps réel. Consultez la page Arrivées IA pour comparer l’estimation classique et intelligente.';
  } else if (message.includes('gare')) {
    reply = 'La ligne L1 relie Centre Ville à Gare Routière.';
  } else if (rawMessage.length >= 3) {
    try {
      const destination = await geocodePlaceText(rawMessage);
      if (destination) {
        const route = await findBestBusRoute({
          latUser: Number(req.body.latUser ?? 32.3373),
          lngUser: Number(req.body.lngUser ?? -6.3498),
          latDest: destination.lat,
          lngDest: destination.lng,
        });
        if (route) {
          return res.json({
            reply: formatRouteReply(destination, route),
            place: destination,
            route,
          });
        }
      }
    } catch (error) {
      return next(error);
    }
  }
  res.json({ reply });
});

app.get('/search', (req, res) => {
  const q = String(req.query.q || '').toLowerCase();
  const places = [
    { label: 'ENSA Beni Mellal' },
    { label: 'Ain Asserdoun' },
    { label: 'Centre Ville Beni Mellal' },
    { label: 'Gare Routiere Beni Mellal' },
    { label: 'Cafe Glacier Beni Mellal' },
  ];
  const suggestions = [
    ...stops.filter((stop) => stop.name.toLowerCase().includes(q)).map((stop) => ({ type: 'stop', label: stop.name })),
    ...routes.filter((route) => route.name.toLowerCase().includes(q) || route.id.toLowerCase().includes(q)).map((route) => ({ type: 'line', label: route.name })),
    ...places.filter((place) => place.label.toLowerCase().includes(q)).map((place) => ({ type: 'place', label: place.label }))
  ];
  res.json(suggestions.slice(0, 8));
});

app.get('/dashboard', (_req, res) => {
  res.json({
    favoriteBuses: buses.filter((bus) => bus.favorite),
    tripHistory: [
      { id: 1, title: 'Centre Ville -> ENSA', date: 'Aujourd’hui', duration: 22 },
      { id: 2, title: 'Gare Routiere -> Centre Ville', date: 'Hier', duration: 14 }
    ],
    alerts: [
      { id: 1, text: 'B-204 est en retard sur la ligne L2', type: 'delay' },
      { id: 2, text: 'B-101 arrive bientôt à Place Al Massira', type: 'nearby' }
    ]
  });
});

app.use((error, _req, res, _next) => {
  console.error(error);
  res.status(500).json({
    error: 'internal_server_error',
    message: error.message,
  });
});

app.listen(port, () => {
  console.log(`SmartBus Node API running on http://localhost:${port}`);
  initDatabase()
    .then(seedDatabase)
    .then(() => {
      databaseReady = true;
      console.log('PostgreSQL/PostGIS connected and seeded.');
    })
    .catch((error) => {
      databaseReady = false;
      console.warn(
        'PostgreSQL unavailable, using in-memory fallback:',
        error.message
      );
    });
  startScheduler(sendToUser, tokenStore, getBuses);
  startProximityScheduler();
});

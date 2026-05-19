const express = require('express');
const { planTripFromPlace } = require('../services/places_route_service');

const router = express.Router();

router.post('/chatbot/plan-place', planTripFromPlace);

module.exports = router;

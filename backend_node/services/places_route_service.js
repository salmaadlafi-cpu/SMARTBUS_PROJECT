const { sequelize } = require('../config/database');

const NOMINATIM_USER_AGENT =
  process.env.NOMINATIM_USER_AGENT || 'SmartBusApp/1.0';
const BENI_MELLAL_VIEWBOX = '-6.45,32.42,-6.25,32.25';

const NEARBY_TYPES = {
  cafe: ['cafe', 'cafes', 'café', 'cafés'],
  restaurant: ['restaurant', 'restaurants'],
  parc: ['parc', 'jardin', 'park'],
  pharmacie: ['pharmacie', 'pharmacy'],
  hopital: ['hopital', 'hôpital', 'clinique'],
  banque: ['banque', 'bank'],
};

const LOCAL_PLACES = [
  {
    aliases: ['ensa', 'ensa beni mellal', 'ecole nationale des sciences appliquees'],
    name: 'ENSA Beni Mellal',
    address: 'ENSA Beni Mellal, Beni Mellal',
    lat: 32.376345,
    lng: -6.316441,
    placeId: 'local-ensa-beni-mellal',
  },
  {
    aliases: ['gare', 'gare routiere', 'gare routiere beni mellal'],
    name: 'Gare Routiere Beni Mellal',
    address: 'Gare Routiere, Beni Mellal',
    lat: 32.326368,
    lng: -6.378544,
    placeId: 'local-gare-routiere',
  },
  {
    aliases: ['centre ville', 'centre', 'downtown'],
    name: 'Centre Ville Beni Mellal',
    address: 'Centre Ville, Beni Mellal',
    lat: 32.337082,
    lng: -6.352516,
    placeId: 'local-centre-ville',
  },
  {
    aliases: ['ain asserdoun', 'ain asserdoune', 'source ain asserdoun'],
    name: 'Ain Asserdoun',
    address: 'Ain Asserdoun, Beni Mellal',
    lat: 32.341260,
    lng: -6.343546,
    placeId: 'local-ain-asserdoun',
  },
];

function normalizeText(text) {
  return String(text || '')
    .trim()
    .replace(/[?!.,;:]+$/g, '')
    .replace(/\s+/g, ' ');
}

function stripIntent(text) {
  return normalizeText(text)
    .replace(/^(comment\s+aller\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(amene-moi\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(amène-moi\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(je\s+veux\s+aller\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(emmene-moi\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(emmène-moi\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(itineraire\s+(vers|pour)\s+)/i, '')
    .replace(/^(itinéraire\s+(vers|pour)\s+)/i, '')
    .replace(/^(aller\s+(a|à|au|aux)\s+)/i, '')
    .replace(/^(l'|le\s+|la\s+|les\s+)/i, '')
    .trim();
}

function withoutAccents(text) {
  return normalizeText(text)
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
}

function localPlaceFor(placeText) {
  const normalized = withoutAccents(stripIntent(placeText));
  return (
    LOCAL_PLACES.find((place) =>
      place.aliases.some((alias) => normalized.includes(withoutAccents(alias)))
    ) || null
  );
}

function nearbyIntent(text) {
  const normalized = normalizeText(text).toLowerCase();
  if (!/(pres d'ici|près d'ici|proche|autour de moi|near me)/i.test(normalized)) {
    return null;
  }
  for (const [type, aliases] of Object.entries(NEARBY_TYPES)) {
    if (aliases.some((alias) => normalized.includes(alias))) {
      return type;
    }
  }
  return null;
}

function viewboxAround(lat, lng, delta = 0.025) {
  const latitude = Number(lat);
  const longitude = Number(lng);
  return [
    longitude - delta,
    latitude + delta,
    longitude + delta,
    latitude - delta,
  ].join(',');
}

function nominatimQueries(placeText) {
  const base = placeText.trim();
  const withAccent = base.replace(/\bcafe\b/i, 'café');
  return [
    `${base}, Beni Mellal, Morocco`,
    `${base}, Béni Mellal, Morocco`,
    `${base} Beni Mellal`,
    `${base} Béni Mellal`,
    withAccent !== base ? `${withAccent} Beni Mellal` : null,
    base,
  ].filter(Boolean);
}

async function searchNominatim(query) {
  const url = new URL('https://nominatim.openstreetmap.org/search');
  url.searchParams.set('q', query);
  url.searchParams.set('format', 'jsonv2');
  url.searchParams.set('limit', '1');
  url.searchParams.set('addressdetails', '1');
  url.searchParams.set('accept-language', 'fr');
  url.searchParams.set('countrycodes', 'ma');
  url.searchParams.set('viewbox', BENI_MELLAL_VIEWBOX);
  url.searchParams.set('bounded', '1');

  const response = await fetch(url, {
    headers: {
      'User-Agent': NOMINATIM_USER_AGENT,
      Accept: 'application/json',
    },
  });
  if (!response.ok) {
    throw new Error(`Nominatim error ${response.status}`);
  }

  const data = await response.json();
  return Array.isArray(data) ? data[0] : null;
}

async function searchNearbyType(type, latUser, lngUser) {
  const url = new URL('https://nominatim.openstreetmap.org/search');
  url.searchParams.set('q', `${type} Beni Mellal`);
  url.searchParams.set('format', 'jsonv2');
  url.searchParams.set('limit', '1');
  url.searchParams.set('addressdetails', '1');
  url.searchParams.set('accept-language', 'fr');
  url.searchParams.set('countrycodes', 'ma');
  url.searchParams.set('viewbox', viewboxAround(latUser, lngUser));
  url.searchParams.set('bounded', '1');

  const response = await fetch(url, {
    headers: {
      'User-Agent': NOMINATIM_USER_AGENT,
      Accept: 'application/json',
    },
  });
  if (!response.ok) {
    throw new Error(`Nominatim error ${response.status}`);
  }

  const data = await response.json();
  return Array.isArray(data) ? data[0] : null;
}

function nominatimResultToPlace(result, fallbackName) {
  if (!result?.lat || !result?.lon) return null;
  return {
    name: result.name || result.display_name?.split(',')[0] || fallbackName,
    address: result.display_name || '',
    lat: Number(result.lat),
    lng: Number(result.lon),
    placeId: String(result.place_id || result.osm_id || ''),
  };
}

async function geocodePlaceText(placeText, options = {}) {
  const localPlace = localPlaceFor(placeText);
  if (localPlace) return localPlace;

  const nearbyType = nearbyIntent(placeText);
  if (nearbyType && options.latUser != null && options.lngUser != null) {
    const nearby = await searchNearbyType(
      nearbyType,
      options.latUser,
      options.lngUser
    );
    const place = nominatimResultToPlace(nearby, nearbyType);
    if (place) return place;
  }

  const cleanedPlaceText = stripIntent(placeText);
  let first = null;
  for (const query of nominatimQueries(cleanedPlaceText)) {
    first = await searchNominatim(query);
    if (first?.lat && first?.lon) break;
  }

  return nominatimResultToPlace(first, cleanedPlaceText);
}

async function findBestBusRoute({ latUser, lngUser, latDest, lngDest }) {
  const [rows] = await sequelize.query(
    `
    WITH user_stop AS (
      SELECT
        id,
        name,
        line,
        ST_Distance(
          location,
          ST_SetSRID(ST_MakePoint(:lngUser, :latUser), 4326)::geography
        ) AS distance_from_user
      FROM bus_stops
      ORDER BY location <-> ST_SetSRID(ST_MakePoint(:lngUser, :latUser), 4326)::geography
      LIMIT 8
    ),
    dest_stop AS (
      SELECT
        id,
        name,
        line,
        ST_Distance(
          location,
          ST_SetSRID(ST_MakePoint(:lngDest, :latDest), 4326)::geography
        ) AS distance_from_destination
      FROM bus_stops
      ORDER BY location <-> ST_SetSRID(ST_MakePoint(:lngDest, :latDest), 4326)::geography
      LIMIT 8
    )
    SELECT
      us.id AS start_stop_id,
      us.name AS start_stop_name,
      ds.id AS end_stop_id,
      ds.name AS end_stop_name,
      us.line AS bus_line,
      us.distance_from_user,
      ds.distance_from_destination
    FROM user_stop us
    JOIN dest_stop ds ON ds.line = us.line
    ORDER BY us.distance_from_user + ds.distance_from_destination ASC
    LIMIT 1;
    `,
    {
      replacements: {
        latUser: Number(latUser),
        lngUser: Number(lngUser),
        latDest: Number(latDest),
        lngDest: Number(lngDest),
      },
    }
  );

  return rows[0] || null;
}

async function findActiveLineIssue(line) {
  const [rows] = await sequelize.query(
    `
    SELECT
      type,
      description,
      status,
      confirm_votes,
      created_at
    FROM reports
    WHERE line = :line
      AND status IN ('open', 'confirmed')
      AND created_at >= CURRENT_DATE
      AND (
        type IN ('delay', 'breakdown', 'door', 'other')
        OR lower(description) LIKE '%retard%'
        OR lower(description) LIKE '%panne%'
        OR lower(description) LIKE '%incident%'
      )
    ORDER BY
      CASE WHEN status = 'confirmed' THEN 0 ELSE 1 END,
      confirm_votes DESC,
      created_at DESC
    LIMIT 1;
    `,
    { replacements: { line } }
  );
  return rows[0] || null;
}

function issueReason(issue) {
  if (!issue) return '';
  if (issue.description) return issue.description;
  const labels = {
    delay: 'retard signale',
    breakdown: 'panne signalee',
    door: 'probleme de porte',
    other: 'incident signale',
  };
  return labels[issue.type] || 'incident signale';
}

function issueDelayMinutes(issue) {
  const text = String(issue?.description || '');
  const match = text.match(/(\d{1,2})\s*min/i);
  return match ? Number(match[1]) : 10;
}

function formatDistance(value) {
  const meters = Math.round(Number(value || 0));
  if (meters < 1000) return `${meters} m`;
  return `${(meters / 1000).toFixed(1)} km`;
}

function formatRouteReply(place, route, issue = null) {
  const startDistance = formatDistance(route.distance_from_user);
  const endDistance = formatDistance(route.distance_from_destination);
  const base =
    `Pour aller a ${place.name}, prends la ligne ${route.bus_line} ` +
    `a l'arret ${route.start_stop_name}, puis descends a l'arret ${route.end_stop_name}. ` +
    `L'arret de depart est a environ ${startDistance} de toi, ` +
    `et l'arret d'arrivee est a environ ${endDistance} de ta destination.`;

  if (!issue) return base;

  return (
    `${base} Mais attention, la communaute signale actuellement ` +
    `${issueDelayMinutes(issue)} min de retard sur cette ligne a cause de ${issueReason(issue)}.`
  );
}

async function planTripFromPlace(req, res, next) {
  try {
    const { message, place, latUser, lngUser } = req.body;
    const placeText = stripIntent(String(message || place || '').trim());
    if (!placeText || latUser == null || lngUser == null) {
      return res.status(400).json({
        error: 'message_latUser_lngUser_required',
        message: 'Envoyez message, latUser et lngUser.',
      });
    }

    const destination = await geocodePlaceText(placeText, { latUser, lngUser });
    if (!destination) {
      return res.json({
        reply: `Je n'ai pas trouve le lieu "${placeText}". Essaie avec un nom plus precis.`,
      });
    }

    const route = await findBestBusRoute({
      latUser: Number(latUser),
      lngUser: Number(lngUser),
      latDest: destination.lat,
      lngDest: destination.lng,
    });

    if (!route) {
      return res.json({
        reply: `J'ai trouve ${destination.name}, mais aucune ligne directe ne relie les arrets proches.`,
        place: destination,
      });
    }

    const issue = await findActiveLineIssue(route.bus_line);

    return res.json({
      reply: formatRouteReply(destination, route, issue),
      place: destination,
      route,
      issue,
    });
  } catch (error) {
    next(error);
  }
}

module.exports = {
  geocodePlaceText,
  findBestBusRoute,
  findActiveLineIssue,
  formatRouteReply,
  formatDistance,
  planTripFromPlace,
};

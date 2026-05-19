import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/smartbus_models.dart';

class PassengerPreferencesService {
  static const _favoriteStopsKey = 'smartbus_favorite_stop_ids';
  static const _alertLeadKey = 'smartbus_alert_lead_minutes';
  static const _languageKey = 'smartbus_language';
  static const _offlineStopsKey = 'smartbus_cached_stops';
  static const _offlineScheduleKey = 'smartbus_cached_schedule';
  static const _incidentsKey = 'smartbus_incidents';
  static const _userIdKey = 'smartbus_user_id';

  Future<String> userId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_userIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = 'local-${DateTime.now().millisecondsSinceEpoch}';
    await prefs.setString(_userIdKey, generated);
    return generated;
  }

  Future<Set<int>> favoriteStops() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_favoriteStopsKey) ?? const [])
        .map(int.parse)
        .toSet();
  }

  Future<void> toggleFavoriteStop(int stopId) async {
    final prefs = await SharedPreferences.getInstance();
    final next = await favoriteStops();
    next.contains(stopId) ? next.remove(stopId) : next.add(stopId);
    await prefs.setStringList(
        _favoriteStopsKey, next.map((id) => '$id').toList());
  }

  Future<int> alertLeadMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_alertLeadKey) ?? 7;
  }

  Future<void> setAlertLeadMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_alertLeadKey, minutes);
  }

  Future<String> languageCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_languageKey) ?? 'fr';
  }

  Future<void> setLanguageCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, code);
  }

  Future<void> cacheStops(List<BusStop> stops) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = stops
        .map((stop) => jsonEncode({
              'id': stop.id,
              'name': stop.name,
              'lat': stop.lat,
              'lng': stop.lng,
              'line': stop.line,
              'distance': stop.distance,
              'accessible': stop.accessible,
            }))
        .toList();
    await prefs.setStringList(_offlineStopsKey, encoded);
    await prefs.setString(
      _offlineScheduleKey,
      'L1 06:00-22:00 chaque 12 min | L2 06:20-21:40 chaque 15 min | L3 06:30-21:00 chaque 18 min',
    );
  }

  Future<List<BusStop>> cachedStops() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_offlineStopsKey) ?? const [])
        .map((item) =>
            BusStop.fromJson(jsonDecode(item) as Map<String, dynamic>))
        .toList();
  }

  Future<String> cachedScheduleSummary() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_offlineScheduleKey) ??
        'Cache horaires non initialise';
  }

  Future<void> saveIncident(IncidentReport report) async {
    final prefs = await SharedPreferences.getInstance();
    final incidents = prefs.getStringList(_incidentsKey) ?? const [];
    await prefs.setStringList(_incidentsKey,
        [jsonEncode(report.toJson()), ...incidents].take(20).toList());
  }
}

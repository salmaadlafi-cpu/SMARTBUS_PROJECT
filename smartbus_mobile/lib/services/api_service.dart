import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/smartbus_models.dart';

class ApiService {
  const ApiService(this.baseUrl);

  final String baseUrl;
  static final Map<String, _CacheEntry> _cache = {};

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('$baseUrl$path').replace(queryParameters: query);
  }

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final response =
        await http.get(_uri(path, query)).timeout(const Duration(seconds: 6));
    return _decode(response);
  }

  Future<dynamic> _cachedGet(
    String path, {
    Map<String, String>? query,
    Duration maxAge = const Duration(minutes: 5),
  }) async {
    final key = _uri(path, query).toString();
    final cached = _cache[key];
    if (cached != null &&
        DateTime.now().difference(cached.createdAt) < maxAge) {
      return cached.data;
    }
    try {
      final data = await _get(path, query);
      _cache[key] = _CacheEntry(data, DateTime.now());
      return data;
    } catch (_) {
      if (cached != null) return cached.data;
      rethrow;
    }
  }

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    final response = await http
        .post(
          _uri(path),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 8));
    return _decode(response);
  }

  Future<void> syncFavoriteStop({
    required String userId,
    required int stopId,
    required bool favorite,
  }) async {
    await _post('/api/users/$userId/favorite-stops', {
      'stopId': stopId,
      'favorite': favorite,
    });
  }

  dynamic _decode(http.Response response) {
    final decoded = jsonDecode(response.body.isEmpty ? '{}' : response.body);
    if (response.statusCode >= 400) {
      throw Exception('API error ${response.statusCode}');
    }
    return decoded;
  }

  Future<List<Bus>> getBuses() async {
    final data = await _get('/buses') as List<dynamic>;
    return data
        .map((item) => Bus.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<BusStop>> getStops() async {
    final data = await _cachedGet('/stops', maxAge: const Duration(hours: 6))
        as List<dynamic>;
    return data
        .map((item) => BusStop.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<EtaInfo> getEta({required int busId, required int stopId}) async {
    final data = await _get('/eta', {'busId': '$busId', 'stopId': '$stopId'})
        as Map<String, dynamic>;
    return EtaInfo.fromJson(data);
  }

  Future<Prediction> predict({required int distance, int? hour}) async {
    final data = await _get('/predict', {
      'distance': '$distance',
      'timeOfDay': '${hour ?? DateTime.now().hour}',
    }) as Map<String, dynamic>;
    return Prediction.fromJson(data);
  }

  Future<RoutePlan> planRoute(String start, String destination) async {
    final data = await _cachedGet(
      '/route',
      query: {'start': start, 'destination': destination},
      maxAge: const Duration(minutes: 2),
    ) as Map<String, dynamic>;
    return RoutePlan.fromJson(data);
  }

  Future<List<SearchSuggestion>> search(String query) async {
    final data = await _get('/search', {'q': query}) as List<dynamic>;
    return data
        .map((item) => SearchSuggestion.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<String> askChatbot(
    String message, {
    required double latUser,
    required double lngUser,
  }) async {
    final data = await _post('/chatbot/plan-place', {
      'message': message,
      'latUser': latUser,
      'lngUser': lngUser,
    }) as Map<String, dynamic>;
    return data['reply'] as String? ?? '';
  }

  Future<DashboardData> getDashboard() async {
    final data =
        await _cachedGet('/dashboard', maxAge: const Duration(minutes: 3))
            as Map<String, dynamic>;
    return DashboardData.fromJson(data);
  }

  Future<void> reportIncident(IncidentReport report) async {
    await _post('/incidents', report.toJson());
  }
}

class _CacheEntry {
  const _CacheEntry(this.data, this.createdAt);

  final dynamic data;
  final DateTime createdAt;
}

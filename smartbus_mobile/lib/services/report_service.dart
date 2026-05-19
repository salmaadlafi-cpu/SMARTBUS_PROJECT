import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/smartbus_models.dart';
import 'api_service.dart';

class ReportService {
  const ReportService(this.api);

  final ApiService api;

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('${api.baseUrl}$path').replace(queryParameters: query);
  }

  Future<Report> submitReport({
    required String userId,
    required int busId,
    required String line,
    required String type,
    required String description,
    String photoUrl = '',
  }) async {
    final data = await _post('/reports', {
      'userId': userId,
      'busId': busId,
      'line': line,
      'type': type,
      'description': description,
      'photoUrl': photoUrl,
    }) as Map<String, dynamic>;
    return Report.fromJson(data);
  }

  Future<List<Report>> getReportsForLine(String line) async {
    final data = await _get('/reports', {'line': line}) as List<dynamic>;
    return data
        .map((item) => Report.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<Report> vote({
    required String reportId,
    required String userId,
    required String vote,
  }) async {
    final data = await _post('/reports/$reportId/vote', {
      'userId': userId,
      'vote': vote,
    }) as Map<String, dynamic>;
    return Report.fromJson(data);
  }

  Future<UserScore> getUserScore(String userId) async {
    final data = await _get('/users/$userId/score') as Map<String, dynamic>;
    return UserScore.fromJson(data);
  }

  Future<LineReliability> getLineReliability(String line) async {
    final data = await _get('/lines/$line/reliability') as Map<String, dynamic>;
    return LineReliability.fromJson(data);
  }

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final response = await http.get(_uri(path, query));
    return _decode(response);
  }

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    final response = await http.post(
      _uri(path),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  dynamic _decode(http.Response response) {
    final data = jsonDecode(response.body.isEmpty ? '{}' : response.body);
    if (response.statusCode >= 400) {
      throw Exception('API error ${response.statusCode}');
    }
    return data;
  }
}

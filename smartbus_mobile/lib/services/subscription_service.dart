import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';

class SubscriptionService {
  const SubscriptionService(this.api);

  final ApiService api;

  Uri _uri(String path) => Uri.parse('${api.baseUrl}$path');

  Future<String> createSubscription(String email, String userId) async {
    final response = await http.post(
      _uri('/subscriptions/create'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'userId': userId}),
    );
    final data = _decode(response) as Map<String, dynamic>;
    return data['clientSecret'] as String? ?? '';
  }

  Future<String> createCheckoutSession(String email, String userId) async {
    final returnUrl = Uri.base.replace(queryParameters: {}).toString();
    final response = await http.post(
      _uri('/subscriptions/create-checkout'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'userId': userId,
        'successUrl': returnUrl,
        'cancelUrl': returnUrl,
      }),
    );
    final data = _decode(response) as Map<String, dynamic>;
    return data['url'] as String? ?? '';
  }

  Future<Map<String, dynamic>> syncCheckoutResult(String sessionId) async {
    final response = await http.post(
      _uri('/subscriptions/checkout-result'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'sessionId': sessionId}),
    );
    return _decode(response) as Map<String, dynamic>;
  }

  Future<bool> isActive(String userId) async {
    final response = await http.get(_uri('/subscriptions/status/$userId'));
    final data = _decode(response) as Map<String, dynamic>;
    return data['active'] as bool? ?? false;
  }

  Future<int> currentPeriodEnd(String userId) async {
    final response = await http.get(_uri('/subscriptions/status/$userId'));
    final data = _decode(response) as Map<String, dynamic>;
    return data['currentPeriodEnd'] as int? ?? 0;
  }

  Future<void> cancel(String userId) async {
    final response = await http.post(
      _uri('/subscriptions/cancel'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userId': userId}),
    );
    _decode(response);
  }

  dynamic _decode(http.Response response) {
    final data = jsonDecode(response.body.isEmpty ? '{}' : response.body);
    if (response.statusCode >= 400) {
      if (data is Map<String, dynamic> && data['message'] is String) {
        throw Exception(data['message']);
      }
      throw Exception('API error ${response.statusCode}');
    }
    return data;
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;

import '../main.dart';
import 'api_service.dart';

@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage msg) async {}

class PushNotificationService {
  PushNotificationService(this.api);

  final ApiService api;
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  Future<void> init(String userId) async {
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
    await _messaging.requestPermission(alert: true, badge: true, sound: true);
    final token = await _messaging.getToken();
    if (token != null) await _register(userId, token);

    _messaging.onTokenRefresh.listen((token) {
      _register(userId, token);
    });
    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_onTap);

    final initial = await _messaging.getInitialMessage();
    if (initial != null) _onTap(initial);
  }

  Future<void> _register(String userId, String fcmToken) async {
    await http.post(
      Uri.parse('${api.baseUrl}/notifications/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userId': userId, 'fcmToken': fcmToken}),
    );
  }

  void _onForeground(RemoteMessage msg) {
    final title = msg.notification?.title;
    if (title != null) debugPrint(title);
  }

  void _onTap(RemoteMessage message) {
    final route = switch (message.data['type']) {
      'bus_delay' => '/dashboard',
      'eta_alert' => '/stops',
      'subscription' => '/subscription',
      'report_confirmed' => '/reports',
      'daily_summary' => '/dashboard',
      _ => null,
    };
    if (route != null) navigatorKey.currentState?.pushNamed(route);
  }

  Future<void> sendSilentEtaUpdate(String userId) async {}
}

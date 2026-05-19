import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';

class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.userId,
    required this.token,
  });

  final String id;
  final String email;
  final String userId;
  final String token;
}

class AuthService {
  static const _sessionEmailKey = 'smartbus_auth_session_email';
  static const _userIdKey = 'smartbus_user_id';
  static const _tokenKey = 'smartbus_auth_token';
  static const _userDbIdKey = 'smartbus_auth_user_db_id';
  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    webOptions: WebOptions(
      dbName: 'smartbus_secure_storage',
      publicKey: 'smartbus_jwt_session_key',
    ),
  );

  Uri _uri(String path) => Uri.parse('${ApiConfig.defaultBaseUrl}$path');

  Future<AuthUser?> currentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final token =
        await _secureStorage.read(key: _tokenKey) ?? prefs.getString(_tokenKey);
    final email = prefs.getString(_sessionEmailKey);
    final userId = prefs.getString(_userIdKey);
    final id = prefs.getString(_userDbIdKey);
    if (token == null || email == null || userId == null || id == null) {
      return null;
    }

    try {
      final response = await http.get(
        _uri('/me'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 6));
      if (response.statusCode >= 400) {
        await logout();
        return null;
      }
    } catch (_) {
      await logout();
      return null;
    }

    return AuthUser(id: id, email: email, userId: userId, token: token);
  }

  Future<AuthUser> register({
    required String email,
    required String password,
  }) async {
    return _authenticate('/register', email: email, password: password);
  }

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    return _authenticate('/login', email: email, password: password);
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionEmailKey);
    await prefs.remove(_tokenKey);
    await prefs.remove(_userDbIdKey);
    await prefs.remove(_userIdKey);
    await _secureStorage.delete(key: _tokenKey);
  }

  Future<void> forgotPassword(String email) async {
    final response = await http
        .post(
          _uri('/auth/forgot-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim()}),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
  }

  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    final response = await http
        .post(
          _uri('/auth/reset-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'token': token,
            'new_password': newPassword,
          }),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
  }

  Future<AuthUser> _authenticate(
    String path, {
    required String email,
    required String password,
  }) async {
    final response = await http
        .post(
          _uri(path),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decode(response);
    final user = data['user'] as Map<String, dynamic>;
    final token = data['token'] as String;
    final id = user['id'] as String;
    final normalizedEmail = user['email'] as String;
    final userId = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionEmailKey, normalizedEmail);
    await prefs.setString(_userIdKey, userId);
    await prefs.setString(_userDbIdKey, id);
    await _secureStorage.write(key: _tokenKey, value: token);
    await prefs.remove(_tokenKey);
    return AuthUser(
      id: id,
      email: normalizedEmail,
      userId: userId,
      token: token,
    );
  }

  Map<String, dynamic> _decode(http.Response response) {
    final contentType = response.headers['content-type'] ?? '';
    if (!contentType.contains('application/json')) {
      throw Exception(
        'API auth indisponible. Verifiez que le backend est relance sur ${ApiConfig.defaultBaseUrl}.',
      );
    }
    final data = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 400) {
      throw Exception(data['message'] as String? ?? 'Erreur authentification.');
    }
    return data;
  }
}

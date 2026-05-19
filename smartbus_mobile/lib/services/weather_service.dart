import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/smartbus_models.dart';

class WeatherService {
  const WeatherService();

  static const _beniMellalLat = 32.3373;
  static const _beniMellalLng = -6.3498;

  Future<WeatherAlert> currentBeniMellalWeather() async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '$_beniMellalLat',
      'longitude': '$_beniMellalLng',
      'current': 'temperature_2m,weather_code',
      'timezone': 'Africa/Casablanca',
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 6));
    if (response.statusCode >= 400) {
      throw Exception('Weather API error ${response.statusCode}');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final current = json['current'] as Map<String, dynamic>? ?? {};
    final temperature = (current['temperature_2m'] as num?)?.round() ?? 0;
    final code = (current['weather_code'] as num?)?.round() ?? 0;
    return WeatherAlert(
      temperature: temperature,
      condition: _conditionFromCode(code),
      risk: _riskFromCode(code),
      updatedAt: DateTime.now(),
    );
  }

  String _conditionFromCode(int code) {
    if (code == 0) return 'Ciel clair';
    if ([1, 2, 3].contains(code)) return 'Partiellement nuageux';
    if ([45, 48].contains(code)) return 'Brouillard';
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
      return 'Pluie';
    }
    if (code >= 71 && code <= 77) return 'Neige';
    if (code >= 95) return 'Orage';
    return 'Temps variable';
  }

  String _riskFromCode(int code) {
    if (code >= 95) return 'storm';
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
      return 'rain';
    }
    return 'normal';
  }
}

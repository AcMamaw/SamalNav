import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class SamalCurrentWeather {
  const SamalCurrentWeather({
    required this.temperatureC,
    required this.code,
    required this.isDay,
  });

  final double temperatureC;
  final int code;
  final bool isDay;

  String get description => switch (code) {
    0 => 'Clear',
    1 => 'Mostly clear',
    2 => 'Partly cloudy',
    3 => 'Overcast',
    45 || 48 => 'Fog',
    51 || 53 || 55 || 56 || 57 => 'Drizzle',
    61 || 63 || 65 || 66 || 67 => 'Rain',
    71 || 73 || 75 || 77 || 85 || 86 => 'Snow',
    80 || 81 || 82 => 'Rain showers',
    95 || 96 || 99 => 'Thunderstorms',
    _ => 'Current conditions',
  };

  static Future<SamalCurrentWeather?>? _request;
  static DateTime? _expiresAt;

  static Future<SamalCurrentWeather?> getCurrent() {
    final now = DateTime.now();
    final cached = _request;
    if (cached != null && _expiresAt!.isAfter(now)) return cached;
    _expiresAt = now.add(const Duration(minutes: 10));
    return _request = _fetch();
  }

  static Future<SamalCurrentWeather?> _fetch() async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '7.085',
      'longitude': '125.730',
      'current': 'temperature_2m,weather_code,is_day',
    });
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data is! Map || data['current'] is! Map) return null;
      final current = data['current'] as Map;
      final temperature = current['temperature_2m'];
      final code = current['weather_code'];
      if (temperature is! num || !temperature.isFinite || code is! int) {
        return null;
      }
      return SamalCurrentWeather(
        temperatureC: temperature.toDouble(),
        code: code,
        isDay: current['is_day'] == 1,
      );
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    }
  }
}

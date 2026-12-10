import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

/// Samal and Talicud land outlines from OpenStreetMap coastline ways.
class SamalCoastline {
  static List<num> _main = const [];
  static List<num> _talicud = const [];

  static Future<void> load() async {
    if (_main.isNotEmpty) return;
    final json =
        jsonDecode(
              await rootBundle.loadString('assets/map/samal_coastline.json'),
            )
            as Map<String, dynamic>;
    _main = (json['samal'] as List).cast<num>();
    _talicud = (json['talicud'] as List).cast<num>();
  }

  static bool isMainIsland(LatLng point) => _contains(_main, point);
  static bool isTalicud(LatLng point) => _contains(_talicud, point);

  static bool isCoastalDestination(LatLng point) {
    if (point.latitude < 6.85 ||
        point.latitude > 7.25 ||
        point.longitude < 125.64 ||
        point.longitude > 125.87) {
      return false;
    }
    return isMainIsland(point) ||
        isTalicud(point) ||
        _nearShore(_main, point) ||
        _nearShore(_talicud, point);
  }

  static bool _contains(List<num> ring, LatLng point) {
    var inside = false;
    for (var i = 0; i < ring.length - 2; i += 2) {
      final ay = ring[i];
      final by = ring[i + 2];
      if ((ay > point.latitude) == (by > point.latitude)) continue;
      final ax = ring[i + 1];
      final bx = ring[i + 3];
      if (point.longitude <
          ax + (bx - ax) * (point.latitude - ay) / (by - ay)) {
        inside = !inside;
      }
    }
    return inside;
  }

  static bool _nearShore(List<num> ring, LatLng point) {
    final lonScale = 111195 * math.cos(point.latitude * math.pi / 180);
    const latScale = 111195;
    const toleranceSquared = 120 * 120;
    for (var i = 0; i < ring.length - 2; i += 2) {
      final ax = (ring[i + 1] - point.longitude) * lonScale;
      final ay = (ring[i] - point.latitude) * latScale;
      final bx = (ring[i + 3] - point.longitude) * lonScale;
      final by = (ring[i + 2] - point.latitude) * latScale;
      final dx = bx - ax;
      final dy = by - ay;
      final length = dx * dx + dy * dy;
      final t = length == 0
          ? 0.0
          : (-(ax * dx + ay * dy) / length).clamp(0.0, 1.0);
      final x = ax + t * dx;
      final y = ay + t * dy;
      if (x * x + y * y <= toleranceSquared) return true;
    }
    return false;
  }
}

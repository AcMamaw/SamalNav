import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Holds the route geometry and metadata returned by the OSRM engine.
class RouteResultData {
  final List<LatLng> points;
  final double distanceKm;
  final double durationMinutes;
  final List<LatLng> waypoints;
  final List<String> waypointNames;

  const RouteResultData({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.waypoints,
    this.waypointNames = const [],
  });
}

/// Service that queries the Open Source Routing Machine (OSRM) engine
/// (the exact same engine powering OpenStreetMap.org routing).
///
/// It returns real road, street, trail, and ferry coordinates
/// connecting multiple waypoints seamlessly.
class RoutingService {
  static const String _primaryBase = 'https://router.project-osrm.org/route/v1/driving/';
  static const String _fallbackBase = 'http://router.project-osrm.org/route/v1/driving/';
  static const String _osmDeBase = 'https://routing.openstreetmap.de/routed-car/route/v1/driving/';

  /// Fetches a detailed road/trail route connecting [waypoints] in order.
  static Future<RouteResultData?> getRoute({
    required List<LatLng> waypoints,
    List<String>? waypointNames,
  }) async {
    if (waypoints.length < 2) return null;

    // Build coordinates string: "lng1,lat1;lng2,lat2;..."
    final coordsString = waypoints
        .map((p) => '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}')
        .join(';');

    final endpoints = [
      '$_primaryBase$coordsString?overview=full&geometries=geojson',
      '$_fallbackBase$coordsString?overview=full&geometries=geojson',
      '$_osmDeBase$coordsString?overview=full&geometries=geojson',
    ];

    for (final urlStr in endpoints) {
      try {
        final uri = Uri.parse(urlStr);
        final response = await http
            .get(uri, headers: {'User-Agent': 'SamalNavApp/1.0'})
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          final data = json.decode(response.body) as Map<String, dynamic>;
          if (data['code'] == 'Ok' && data['routes'] != null) {
            final routes = data['routes'] as List;
            if (routes.isNotEmpty) {
              final route = routes[0] as Map<String, dynamic>;
              final geometry = route['geometry'] as Map<String, dynamic>;
              final rawCoords = geometry['coordinates'] as List;

              // GeoJSON coordinates are in [longitude, latitude] order
              final List<LatLng> detailedPoints = rawCoords.map<LatLng>((c) {
                final lon = (c[0] as num).toDouble();
                final lat = (c[1] as num).toDouble();
                return LatLng(lat, lon);
              }).toList();

              final distanceMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
              final durationSeconds = (route['duration'] as num?)?.toDouble() ?? 0.0;

              return RouteResultData(
                points: detailedPoints,
                distanceKm: distanceMeters / 1000.0,
                durationMinutes: durationSeconds / 60.0,
                waypoints: waypoints,
                waypointNames: waypointNames ?? [],
              );
            }
          }
        }
      } catch (e) {
        debugPrint('RoutingService endpoint error on $urlStr: $e');
        // Try next fallback endpoint
      }
    }

    // If all endpoints fail (offline), fallback safely to straight-line waypoints
    return RouteResultData(
      points: waypoints,
      distanceKm: 0,
      durationMinutes: 0,
      waypoints: waypoints,
      waypointNames: waypointNames ?? [],
    );
  }

  /// Convenience method that returns just the list of road coordinates.
  static Future<List<LatLng>> getDetailedPolyline(List<LatLng> waypoints) async {
    final result = await getRoute(waypoints: waypoints);
    return result?.points ?? waypoints;
  }
}

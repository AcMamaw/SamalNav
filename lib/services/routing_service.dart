import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'samal_coastline.dart';

/// Predefined port & barge locations for Samal Island and Davao City.
typedef FerryCrossing = ({
  LatLng davaoWharf,
  String davaoWharfName,
  LatLng samalPier,
  String samalPierName,
});

class PortLocations {
  /// Babak Pier (Samal Island side) - connected to DavSam Ferry Terminal (North/Km.11)
  static const babakPortDavSam = LatLng(7.1341361, 125.6840817);
  static const String babakPortName = 'Babak Pier (DavSam)';

  /// DavSam Ferry Terminal (Davao City side, North / Km.11) - connects to Babak Pier
  static const davSamDavaoWharf = LatLng(7.1461308, 125.6634009);
  static const String davSamDavaoName = 'DavSam Wharf (Davao)';

  /// Kinawitnon Pier (Samal Island side) - connected to Sasa Wharf
  static const kinawitnonPier = LatLng(7.1215336, 125.6727781);
  static const String kinawitnonPierName = 'Kinawitnon Pier (Sasa)';

  /// Sasa Wharf / Ferry Terminal (Davao City side, South) - connects to Kinawitnon Pier
  static const sasaWharf = LatLng(7.1317309, 125.6633880);
  static const String sasaWharfName = 'Sasa Wharf';

  /// Kaputian Pier (Samal side - departure for Talikud passenger boats)
  static const kaputianPort = LatLng(6.9661280, 125.7231532);
  static const String kaputianPortName = 'Kaputian Port';

  /// Sta. Cruz / Isla Reta Pier (Talikud Island boat arrival)
  static const talikudPort = LatLng(6.9386198, 125.7181845);
  static const String talikudPortName = 'Talikud Port (Sta. Cruz)';

  // Mapped RoRo terminals: OSM nodes 3399877783, 1131887455,
  // 534081984 and 353773466.
  static const channelCrossings = <FerryCrossing>[
    (
      davaoWharf: davSamDavaoWharf,
      davaoWharfName: davSamDavaoName,
      samalPier: babakPortDavSam,
      samalPierName: babakPortName,
    ),
    (
      davaoWharf: sasaWharf,
      davaoWharfName: sasaWharfName,
      samalPier: kinawitnonPier,
      samalPierName: kinawitnonPierName,
    ),
  ];

  /// Checks if coordinates are physically located on Samal or Talicud Island
  /// (east of Pakiputan Strait, excluding mainland Davao City).
  static bool isOnSamal(LatLng? point) {
    if (point == null) return false;
    return SamalCoastline.isMainIsland(point) ||
        SamalCoastline.isTalicud(point) ||
        [babakPortDavSam, kinawitnonPier, kaputianPort, talikudPort].any(
          (pier) => const Distance().as(LengthUnit.Meter, point, pier) <= 60,
        );
  }

  /// Checks if coordinates are located on Talicud Island.
  static bool isOnTalicud(LatLng? point) {
    return point != null &&
        (point == talikudPort || SamalCoastline.isTalicud(point));
  }

  static bool isRoutableDestination(LatLng point) =>
      SamalCoastline.isCoastalDestination(point);

  /// Picks the Davao <-> Samal pier pair based on [origin] (outside Samal)
  /// or [firstDestination] (when GPS is unavailable).
  /// - North / closer to DavSam -> DavSam Wharf <-> Babak Pier
  /// - South / closer to Sasa -> Sasa Wharf <-> Kinawitnon Pier
  static FerryCrossing getNearestChannelCrossing({
    LatLng? origin,
    LatLng? firstDestination,
  }) {
    final distCalc = const Distance();

    if (origin != null && !isOnSamal(origin)) {
      final dDavSam = distCalc.as(LengthUnit.Meter, origin, davSamDavaoWharf);
      final dSasa = distCalc.as(LengthUnit.Meter, origin, sasaWharf);
      if (dSasa < dDavSam) {
        return (
          davaoWharf: sasaWharf,
          davaoWharfName: sasaWharfName,
          samalPier: kinawitnonPier,
          samalPierName: kinawitnonPierName,
        );
      }
      return (
        davaoWharf: davSamDavaoWharf,
        davaoWharfName: davSamDavaoName,
        samalPier: babakPortDavSam,
        samalPierName: babakPortName,
      );
    }

    if (firstDestination != null) {
      final dBabak = distCalc.as(LengthUnit.Meter, babakPortDavSam, firstDestination);
      final dKinawitnon = distCalc.as(LengthUnit.Meter, kinawitnonPier, firstDestination);
      if (dKinawitnon < dBabak) {
        return (
          davaoWharf: sasaWharf,
          davaoWharfName: sasaWharfName,
          samalPier: kinawitnonPier,
          samalPierName: kinawitnonPierName,
        );
      }
    }

    return (
      davaoWharf: davSamDavaoWharf,
      davaoWharfName: davSamDavaoName,
      samalPier: babakPortDavSam,
      samalPierName: babakPortName,
    );
  }

  /// Determines the optimal starting point on Samal (or live GPS if on Samal).
  static ({LatLng point, String name}) getOptimalStartingPoint({
    LatLng? liveLocation,
    LatLng? firstDestination,
  }) {
    if (liveLocation != null && isOnSamal(liveLocation)) {
      return (point: liveLocation, name: 'My Location');
    }

    final crossing = getNearestChannelCrossing(
      origin: liveLocation,
      firstDestination: firstDestination,
    );
    return (point: crossing.samalPier, name: crossing.samalPierName);
  }
}

/// Holds the route geometry and metadata returned by the OSRM engine.
class RouteResultData {
  final List<LatLng> points;
  final double distanceKm;
  final double durationMinutes;
  final List<LatLng> waypoints;
  final List<String> waypointNames;

  /// Water/boat crossing segments (e.g. Kaputian Port ↔ Talikud Island)
  /// drawn as a dashed line ("cutted line") on the map.
  final List<List<LatLng>> boatSegments;
  final List<List<LatLng>> roadSegments;
  final int missingRoadLegs;

  const RouteResultData({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.waypoints,
    this.waypointNames = const [],
    this.boatSegments = const [],
    this.roadSegments = const [],
    this.missingRoadLegs = 0,
  });
}

/// Service that queries the Open Source Routing Machine (OSRM) engine
/// and seamlessly handles multi-island routes (Main Samal & Talicud Island boat crossing).
class RoutingService {
  static const String _primaryBase = 'https://router.project-osrm.org/route/v1/driving/';
  static const String _osmDeBase = 'https://routing.openstreetmap.de/routed-car/route/v1/driving/';

  /// Fetches a detailed route connecting [waypoints] in order.
  /// If any stop crosses between Main Samal and Talicud Island,
  /// it automatically routes to Kaputian Port, adds a boat crossing segment,
  /// and continues on the island.
  static Future<RouteResultData?> getRoute({
    required List<LatLng> waypoints,
    List<String>? waypointNames,
    bool allowMainlandCrossing = true,
  }) async {
    if (waypoints.length < 2) return null;

    final List<LatLng> allRoadPoints = [];
    final roadSegments = <List<LatLng>>[];
    final List<List<LatLng>> allBoatSegments = [];
    double totalDistanceKm = 0.0;
    double totalDurationMinutes = 0.0;
    var missingRoadLegs = 0;

    void addRoad(RouteResultData? road) {
      if (road == null) {
        missingRoadLegs++;
        return;
      }
      roadSegments.add(road.points);
      allRoadPoints.addAll(road.points);
      totalDistanceKm += road.distanceKm;
      totalDurationMinutes += road.durationMinutes;
    }

    // Process each consecutive leg between waypoints
    for (int i = 0; i < waypoints.length - 1; i++) {
      var pA = waypoints[i];
      final pB = waypoints[i + 1];

      // If pA is outside Samal (e.g., Davao City or outside Davao) and pB is on Samal/Talicud,
      // route first to the nearest Davao wharf (DavSam or Sasa), cross Pakiputan Strait by barge
      // (dashed line) to Babak Pier or Kinawitnon Pier, then continue on Samal!
      if (allowMainlandCrossing &&
          !PortLocations.isOnSamal(pA) &&
          pA != PortLocations.babakPortDavSam &&
          pA != PortLocations.kinawitnonPier &&
          PortLocations.isRoutableDestination(pB)) {
        final crossing = PortLocations.getNearestChannelCrossing(
          origin: pA,
          firstDestination: pB,
        );

        final distToWharf = const Distance().as(
          LengthUnit.Meter,
          pA,
          crossing.davaoWharf,
        );
        if (distToWharf > 150) {
          final davaoRoad = await _fetchSingleOsrmLeg(pA, crossing.davaoWharf);
          addRoad(davaoRoad);
        }

        // Barge crossing across Pakiputan Strait (dashed line)
        allBoatSegments.add([crossing.davaoWharf, crossing.samalPier]);
        totalDistanceKm += 2.2;
        totalDurationMinutes += 15.0;

        // Continue road routing on Samal from the connected Samal pier
        pA = crossing.samalPier;
      }

      final isAOnTalicud = PortLocations.isOnTalicud(pA);
      final isBOnTalicud = PortLocations.isOnTalicud(pB);

      // Check if crossing between Main Samal and Talicud Island
      if (!isAOnTalicud && isBOnTalicud) {
        // Leg 1: Drive on Main Samal to Kaputian Port
        final road1 = await _fetchSingleOsrmLeg(pA, PortLocations.kaputianPort);
        addRoad(road1);

        // Leg 2: Boat crossing across sea (dashed line)
        const boatCrossing = [PortLocations.kaputianPort, PortLocations.talikudPort];
        allBoatSegments.add(boatCrossing);
        totalDistanceKm += 3.8; // ~3.8 km sea distance
        totalDurationMinutes += 20.0; // ~20 minutes boat ride

        // Leg 3: Drive/walk on Talicud Island from Talikud Port to pB
        final road2 = await _fetchSingleOsrmLeg(PortLocations.talikudPort, pB);
        addRoad(road2);
      } else if (isAOnTalicud && !isBOnTalicud) {
        // Leg 1: Drive/walk on Talicud Island to Talikud Port
        final road1 = await _fetchSingleOsrmLeg(pA, PortLocations.talikudPort);
        addRoad(road1);

        // Leg 2: Boat crossing across sea back to Kaputian Port (dashed line)
        const boatCrossing = [PortLocations.talikudPort, PortLocations.kaputianPort];
        allBoatSegments.add(boatCrossing);
        totalDistanceKm += 3.8;
        totalDurationMinutes += 20.0;

        // Leg 3: Drive on Main Samal from Kaputian Port to pB
        final road2 = await _fetchSingleOsrmLeg(PortLocations.kaputianPort, pB);
        addRoad(road2);
      } else {
        // Direct road leg (both on Main Samal, or both on Talicud)
        final road = await _fetchSingleOsrmLeg(pA, pB);
        addRoad(road);
      }
    }

    return RouteResultData(
      points: allRoadPoints,
      distanceKm: totalDistanceKm,
      durationMinutes: totalDurationMinutes,
      waypoints: waypoints,
      waypointNames: waypointNames ?? [],
      boatSegments: allBoatSegments,
      roadSegments: roadSegments,
      missingRoadLegs: missingRoadLegs,
    );
  }

  static Future<RouteResultData?> getRoadRoute(LatLng from, LatLng to) =>
      _fetchSingleOsrmLeg(from, to);

  /// Queries OSRM for a road route between two points.
  static Future<RouteResultData?> _fetchSingleOsrmLeg(LatLng from, LatLng to) async {
    final coordsString = '${from.longitude.toStringAsFixed(6)},${from.latitude.toStringAsFixed(6)};${to.longitude.toStringAsFixed(6)},${to.latitude.toStringAsFixed(6)}';

    final endpoints = [
      '$_primaryBase$coordsString?overview=full&geometries=geojson&steps=true',
      '$_osmDeBase$coordsString?overview=full&geometries=geojson&steps=true',
    ];

    for (final urlStr in endpoints) {
      try {
        final uri = Uri.parse(urlStr);
        final response = await http
            .get(uri, headers: {'User-Agent': 'SamalNavApp/1.0'})
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = json.decode(response.body) as Map<String, dynamic>;
          if (data['code'] == 'Ok' && data['routes'] != null) {
            final routes = data['routes'] as List;
            if (routes.isNotEmpty) {
              final route = routes[0] as Map<String, dynamic>;
              final legs = route['legs'] as List;
              if (legs.any((leg) => (leg['steps'] as List).any(
                (step) => step['mode'] == 'ferry',
              ))) {
                continue;
              }
              final geometry = route['geometry'] as Map<String, dynamic>;
              final rawCoords = geometry['coordinates'] as List;

              final List<LatLng> detailedPoints = rawCoords.map<LatLng>((c) {
                final lon = (c[0] as num).toDouble();
                final lat = (c[1] as num).toDouble();
                return LatLng(lat, lon);
              }).toList();
              const distance = Distance();
              if (detailedPoints.length < 2 ||
                  distance.as(LengthUnit.Meter, from, detailedPoints.first) > 350 ||
                  distance.as(LengthUnit.Meter, to, detailedPoints.last) > 350) {
                continue;
              }

              final distanceMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
              final durationSeconds = (route['duration'] as num?)?.toDouble() ?? 0.0;

              return RouteResultData(
                points: detailedPoints,
                distanceKm: distanceMeters / 1000.0,
                durationMinutes: durationSeconds / 60.0,
                waypoints: [from, to],
              );
            }
          }
        }
      } catch (e) {
        debugPrint('OSRM leg failed on $urlStr: $e');
      }
    }

    return null;
  }

  /// Convenience method that returns just the list of road coordinates.
  static Future<List<LatLng>> getDetailedPolyline(List<LatLng> waypoints) async {
    final result = await getRoute(waypoints: waypoints);
    return result?.points ?? waypoints;
  }
}

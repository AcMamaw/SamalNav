import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:latlong2/latlong.dart';
import '../models/tour_navigation.dart';

/// Global state to share route data and navigation geometry between tabs.
class AppState {
  static TourNavigation? activeTour;
  static Box<String>? _tourStorage;
  static String? _tourOwner;

  static Future<void> initializeTourStorage(String? userId) async {
    _tourStorage = await Hive.openBox<String>('samal_nav_active_tours_v1');
    restoreTourFor(userId);
  }

  static void restoreTourFor(String? userId) {
    final owner = userId ?? 'guest';
    if (_tourOwner == owner) return;
    _tourOwner = owner;
    _resetRoute();
    final stored = _tourStorage?.get(owner);
    if (stored != null) {
      try {
        activeTour = TourNavigation.fromJson(jsonDecode(stored) as Map<String, dynamic>);
        hasActiveRoute = true;
      } catch (_) {
        debugPrint('Could not restore the saved active tour.');
      }
    }
    routeUpdateNotifier.value++;
  }

  static void saveTourProgress() {
    final box = _tourStorage;
    final owner = _tourOwner;
    if (box == null || owner == null) return;
    final tour = activeTour;
    final write = tour == null
        ? box.delete(owner)
        : box.put(owner, jsonEncode(tour.toJson()));
    unawaited(write.catchError((Object error) {
      debugPrint('Could not save active tour progress: $error');
    }));
  }

  static void startTour(TourNavigation tour) {
    _resetRoute();
    activeTour = tour;
    hasActiveRoute = true;
    saveTourProgress();
    routeUpdateNotifier.value++;
  }
  /// Notifier triggered whenever active route data or stop status changes.
  static final ValueNotifier<int> routeUpdateNotifier = ValueNotifier<int>(0);

  /// Detailed polyline coordinates along actual roads and trails (from OSRM).
  static List<LatLng>? activeRoutePolyline;

  /// Route segments for multi-stop journeys.
  static List<List<LatLng>> activeRouteSegments = [];

  /// Key stop waypoints (Index 0 = My Current Location, 1 = Stop 1, 2 = Stop 2, etc.).
  static List<LatLng>? activeRouteWaypoints;

  /// Labels for key waypoints (e.g., ['My Location', 'Stop 1: Hagimit Falls', 'Stop 2: Kaputian Beach']).
  static List<String>? activeRouteWaypointNames;

  /// Total calculated driving/trail distance in kilometers.
  static double? activeRouteDistanceKm;

  /// Total calculated travel duration in minutes.
  static double? activeRouteDurationMinutes;

  /// Index of the current active target stop (e.g. 1 = Stop 1).
  static int currentStopIndex = 1;

  /// Visited/reached status for each waypoint in activeRouteWaypoints.
  static List<bool> completedStops = [];

  /// Water / boat crossing segments (e.g. Kaputian Port ↔ Talikud Island)
  /// drawn as dashed "cutted lines" across open water.
  static List<List<LatLng>> boatCrossingSegments = [];

  static bool hasActiveRoute = false;
  static bool isLiveTourActive = false;

  /// Sets the active route with full road geometry and metadata.
  static void setActiveRoute({
    required List<LatLng> polyline,
    List<LatLng>? waypoints,
    List<String>? waypointNames,
    double? distanceKm,
    double? durationMinutes,
    List<List<LatLng>>? boatSegments,
  }) {
    activeTour = null;
    activeRoutePolyline = polyline;
    activeRouteSegments = [polyline];
    activeRouteWaypoints = waypoints ?? (polyline.length >= 2 ? [polyline.first, polyline.last] : null);
    activeRouteWaypointNames = waypointNames;
    activeRouteDistanceKm = distanceKm;
    activeRouteDurationMinutes = durationMinutes;
    boatCrossingSegments = boatSegments ?? [];
    hasActiveRoute = true;
    isLiveTourActive = true;
    currentStopIndex = 1;
    final totalWaypoints = activeRouteWaypoints?.length ?? 0;
    completedStops = List.filled(totalWaypoints, false);
    if (completedStops.isNotEmpty) {
      completedStops[0] = true; // Starting point is already reached
    }
    routeUpdateNotifier.value++;
  }

  static void setActiveRouteSegments(List<List<LatLng>> segments) {
    activeRouteSegments = segments.map((segment) => List<LatLng>.from(segment)).toList();
    activeRoutePolyline = activeRouteSegments.expand((segment) => segment).toList();
    hasActiveRoute = activeRoutePolyline!.isNotEmpty;
    routeUpdateNotifier.value++;
  }

  /// Marks a stop as visited when the user arrives via live geolocation.
  static void markStopReached(int stopIndex) {
    if (stopIndex < completedStops.length) {
      completedStops[stopIndex] = true;
    }
    if (currentStopIndex <= stopIndex && currentStopIndex < (activeRouteWaypoints?.length ?? 0) - 1) {
      currentStopIndex = stopIndex + 1;
    }
    routeUpdateNotifier.value++;
  }

  /// Backward-compatible setter
  static void setActivePolyline(List<LatLng> polyline) {
    setActiveRoute(polyline: polyline);
  }

  /// Clears the active route.
  static void clear() {
    _resetRoute();
    saveTourProgress();
    routeUpdateNotifier.value++;
  }

  static void _resetRoute() {
    activeTour = null;
    activeRoutePolyline = null;
    activeRouteSegments = [];
    activeRouteWaypoints = null;
    activeRouteWaypointNames = null;
    activeRouteDistanceKm = null;
    activeRouteDurationMinutes = null;
    boatCrossingSegments = [];
    hasActiveRoute = false;
    isLiveTourActive = false;
    currentStopIndex = 1;
    completedStops = [];
  }
}

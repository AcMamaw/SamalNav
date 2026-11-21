import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Global state to share route data and navigation geometry between tabs.
class AppState {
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

  static bool hasActiveRoute = false;
  static bool isLiveTourActive = false;

  /// Sets the active route with full road geometry and metadata.
  static void setActiveRoute({
    required List<LatLng> polyline,
    List<LatLng>? waypoints,
    List<String>? waypointNames,
    double? distanceKm,
    double? durationMinutes,
  }) {
    activeRoutePolyline = polyline;
    activeRouteSegments = [polyline];
    activeRouteWaypoints = waypoints ?? (polyline.length >= 2 ? [polyline.first, polyline.last] : null);
    activeRouteWaypointNames = waypointNames;
    activeRouteDistanceKm = distanceKm;
    activeRouteDurationMinutes = durationMinutes;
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
    activeRoutePolyline = null;
    activeRouteSegments = [];
    activeRouteWaypoints = null;
    activeRouteWaypointNames = null;
    activeRouteDistanceKm = null;
    activeRouteDurationMinutes = null;
    hasActiveRoute = false;
    isLiveTourActive = false;
    currentStopIndex = 1;
    completedStops = [];
    routeUpdateNotifier.value++;
  }
}

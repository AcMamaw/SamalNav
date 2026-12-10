// ignore_for_file: unused_field, unused_element
import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../../theme/palette.dart';
import '../../widgets/destination_photo.dart';
import '../../state/app_state.dart';
import '../../models/destination_record.dart';
import '../../models/samal_destination_pins.dart';
import '../../models/tour_navigation.dart';
import '../../services/destination_service.dart';
import '../../services/routing_service.dart';

typedef _P = AppPalette;

// ═══════════════════════════════════════════════════════════════════
//  DATA MODEL
// ═══════════════════════════════════════════════════════════════════

class MapPlace {
  final String name;
  final String location;  
  final double? rating;
  final String category;
  final LatLng coords;
  final List<Color> gradient;
  final bool isClosed;
  final bool isUnderMaintenance;
  final String imageUrl;
  final String? description;
  final double entranceFee;

  const MapPlace({
    required this.name,
    required this.location,
    required this.rating,
    required this.category,
    required this.coords,
    required this.gradient,
    this.isClosed = false,
    this.isUnderMaintenance = false,
    required this.imageUrl,
    this.description,
    this.entranceFee = 0,
  });

  factory MapPlace.fromRecord(DestinationRecord rec) {
    List<Color> grad;
    switch (rec.category) {
      case 'Beach':
        grad = [_P.skyBlue, _P.blue];
        break;
      case 'Falls':
        grad = [_P.blue, _P.navy];
        break;
      case 'Mountain':
        grad = [_P.navy, _P.deepNavy];
        break;
      case 'Resort':
        grad = [_P.skyBlue, _P.blue];
        break;
      case 'Island':
        grad = [_P.skyBlue, _P.navy];
        break;
      case 'Historical':
        grad = [_P.navy, _P.deepNavy];
        break;
      case 'Hotel':
        grad = [_P.skyBlue, _P.deepNavy];
        break;
      default:
        grad = [_P.blue, _P.navy];
    }
    return MapPlace(
      name: rec.name,
      location: rec.location,
      rating: rec.availableRating,
      category: rec.category,
      coords: LatLng(rec.lat, rec.lng),
      gradient: grad,
      isClosed: !rec.isActive,
      isUnderMaintenance: rec.isMaintenance,
      imageUrl: rec.primaryImageUrl,
      description: rec.description,
      entranceFee: rec.entranceFee ?? 0.0,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  CATEGORIES
// ═══════════════════════════════════════════════════════════════════

const _categories = <Map<String, dynamic>>[
  {'name': 'All', 'icon': Icons.explore_rounded, 'color': Color(0xFF0077B6)},
  {'name': 'Beach', 'icon': Icons.beach_access_rounded, 'color': Color(0xFF00897B)},
  {'name': 'Resort', 'icon': Icons.villa_rounded, 'color': Color(0xFFE91E63)},
  {'name': 'Falls', 'icon': Icons.water_drop_rounded, 'color': Color(0xFF7E57C2)},
  {'name': 'Mountain', 'icon': Icons.landscape_rounded, 'color': Color(0xFF2E7D32)},
  {'name': 'Island', 'icon': Icons.sailing_rounded, 'color': Color(0xFF0288D1)},
  {'name': 'Historical', 'icon': Icons.account_balance_rounded, 'color': Color(0xFF8D6E63)},
  {'name': 'Hotel', 'icon': Icons.hotel_rounded, 'color': Color(0xFFD81B60)},
];

// ═══════════════════════════════════════════════════════════════════
//  WORLD PAGE
// ═══════════════════════════════════════════════════════════════════

class MapPage extends StatefulWidget {
  const MapPage({super.key, this.active = true});

  final bool active;

  /// Broadcast whether the map is being actively touched/interacted with.
  /// [MainNavigation] listens to this to hide/show the navigation bar.
  static final ValueNotifier<bool> isInteracting = ValueNotifier<bool>(false);

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  String _selectedCategory = 'All';
  final TextEditingController _searchController = TextEditingController();
  final PageController _cardController = PageController(viewportFraction: 0.62);
  bool _isSatelliteMode = false;

  List<MapPlace> _allPlaces = [];
  bool _isLoadingPlaces = true;

  LatLng? _currentLocation;
  double? _locationAccuracy;
  DateTime? _lastLocationFix;
  Timer? _tourClock;
  TourNavigation? _renderedTour;
  int _tourRequest = 0;
  bool _tourRoadLoading = false;
  bool _tourRoadUnavailable = false;
  bool _previewingDay = false;
  List<List<LatLng>> _tourRoadSegments = [];
  bool _requestingLocation = false;
  List<LatLng> _routePolyline = [];
  List<List<LatLng>> _boatSegments = [];
  List<LatLng> _routeWaypoints = [];
  List<String> _routeWaypointNames = [];
  double? _routeDistanceKm;
  double? _routeDurationMinutes;
  bool _isCalculatingRoute = false;
  StreamSubscription<Position>? _locationSubscription;
  bool _isNotifyingArrival = false;
  bool _isFollowingUser = false;

  // Journey tracking
  bool _journeyStarted = false;
  int _completedStops = 0;

  late AnimationController _markerDropController;
  late AnimationController _carPulseController;
  double _cardPage = 0;
  int? _focusedPlaceIndex;

  Timer? _mapIdleTimer;

  @override
  void initState() {
    super.initState();
    _loadPlaces();
    if (widget.active) {
      _initLocation();
      _tourClock = Timer.periodic(const Duration(seconds: 1), (_) {
        _updateActiveTour();
      });
    }

    _markerDropController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _carPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _cardController.addListener(() {
      setState(() => _cardPage = _cardController.page ?? 0);
    });

    _searchController.addListener(() {
      setState(() {});
    });

    MapPage.isInteracting.addListener(_onInteractionChanged);
    AppState.routeUpdateNotifier.addListener(_onAppStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onAppStateChanged();
    });
  }

  void _onInteractionChanged() {
    if (mounted) setState(() {});
  }

  void _onAppStateChanged() {
    if (!mounted || !widget.active) return;
    if (AppState.activeTour != null) {
      _updateActiveTour(recalculate: true);
    } else {
      _tourRequest++;
      if (_renderedTour != null) {
        setState(() {
          _renderedTour = null;
          _tourRoadSegments = [];
          _boatSegments = [];
        });
      }
      _checkActiveRoute();
    }
  }

  Future<void> _loadPlaces() async {
    try {
      final records = await DestinationService.getAll();
      if (mounted) {
        setState(() {
          _allPlaces = records.map((r) => MapPlace.fromRecord(r)).toList();
          _isLoadingPlaces = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingPlaces = false);
      }
    }
  }

  Future<void> _initLocation() async {
    if (_requestingLocation || _locationSubscription != null) return;
    _requestingLocation = true;
    try {
      await _requestLocationUpdates();
    } catch (error) {
      debugPrint('Could not start location updates: $error');
    } finally {
      _requestingLocation = false;
    }
  }

  Future<void> _requestLocationUpdates() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    if (permission == LocationPermission.deniedForever) return;

    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );
      if (mounted) {
        _applyPosition(position);
      }
    } catch (_) {}

    // Continuously listen to location updates for live tracking
    if (!mounted) return;
    _locationSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3, // Live tracking updates every 3 meters of movement
      ),
    ).listen((Position position) {
      if (mounted) {
        _applyPosition(position);
        if (_isFollowingUser) {
          _mapController.move(_currentLocation!, _mapController.camera.zoom);
        }
      }
    }, onError: (Object _) {});
  }

  void _updateActiveTour({bool recalculate = false}) {
    final tour = AppState.activeTour;
    if (!mounted || !widget.active || tour == null) return;
    final oldStage = tour.stage;
    final oldDay = tour.day.number;
    final now = DateTime.now();
    final fresh = _lastLocationFix != null &&
        now.difference(_lastLocationFix!).abs() < const Duration(minutes: 2);
    final changed = tour.update(
      now: now,
      position: fresh ? _currentLocation : null,
      accuracy: _locationAccuracy,
    );
    if (changed) AppState.saveTourProgress();
    if (tour.stage == TourStage.waitingForGps &&
        (changed || !identical(_renderedTour, tour))) {
      _refreshTourLocation();
    }
    final needsGeometry = recalculate || !identical(_renderedTour, tour) ||
        tour.stage != oldStage || tour.day.number != oldDay;
    if (needsGeometry) {
      _renderTour(tour);
    } else if (changed) {
      setState(() {});
    }
  }

  Future<void> _renderTour(TourNavigation tour) async {
    final request = ++_tourRequest;
    final stage = tour.stage;
    final day = tour.day;
    final origin = stage == TourStage.toWharf
        ? _currentLocation ?? tour.stageOrigin
        : tour.stageOrigin;
    final needsRoad = stage == TourStage.toWharf ||
        stage == TourStage.destinations;

    setState(() {
      _renderedTour = tour;
      _tourRoadSegments = [];
      _routePolyline = [];
      _boatSegments = stage == TourStage.ferry
          ? [[tour.crossing!.davaoWharf, tour.crossing!.samalPier]]
          : [];
      _tourRoadLoading = needsRoad;
      _tourRoadUnavailable = false;
      _previewingDay = false;
    });

    bool stillCurrent() => mounted &&
        request == _tourRequest && identical(tour, AppState.activeTour);
    if (!needsRoad || origin == null) {
      if (_boatSegments.isNotEmpty) {
        _fitTourAfterFrame(_boatSegments.first, stillCurrent);
      } else if (stage == TourStage.waitingForGps) {
        _fitTourAfterFrame(day.stops.map((stop) => stop.point).toList(), stillCurrent);
      }
      return;
    }

    RouteResultData? route;
    if (stage == TourStage.toWharf) {
      if (tour.wharfSelectedByRoad) {
        route = await RoutingService.getRoadRoute(origin, tour.crossing!.davaoWharf);
      } else {
        final candidates = await Future.wait(
          PortLocations.channelCrossings.map((crossing) async => (
            crossing: crossing,
            route: await RoutingService.getRoadRoute(origin, crossing.davaoWharf),
          )),
        );
        if (!stillCurrent()) return;
        final reachable = candidates.where((candidate) => candidate.route != null).toList()
          ..sort((a, b) => a.route!.distanceKm.compareTo(b.route!.distanceKm));
        if (reachable.isNotEmpty) {
          tour.selectWharf(reachable.first.crossing);
          AppState.saveTourProgress();
          route = reachable.first.route;
        }
      }
    } else {
      route = await RoutingService.getRoute(
        waypoints: [origin, ...day.stops.map((stop) => stop.point)],
        allowMainlandCrossing: false,
      );
    }

    if (!stillCurrent()) return;
    final roads = stage == TourStage.toWharf
        ? [if (route != null) route.points]
        : route?.roadSegments ?? <List<LatLng>>[];
    final boats = route?.boatSegments ?? <List<LatLng>>[];
    setState(() {
      _tourRoadLoading = false;
      _tourRoadUnavailable = roads.isEmpty || (route?.missingRoadLegs ?? 0) > 0;
      _tourRoadSegments = roads;
      _boatSegments = boats;
    });
    final bounds = [...roads.expand((leg) => leg), ...boats.expand((leg) => leg)];
    if (bounds.isEmpty && tour.target != null) bounds.addAll([origin, tour.target!.point]);
    if (bounds.isNotEmpty) _fitTourAfterFrame(bounds, stillCurrent);
  }

  void _fitTourAfterFrame(List<LatLng> points, bool Function() stillCurrent) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (stillCurrent()) _fitRouteBounds(points);
    });
  }

  Future<void> _previewDayRoute(TourNavigation tour) async {
    final points = tour.day.stops.map((stop) => stop.point).toList();
    if (tour.stage != TourStage.waitingForGps || points.length < 2) return;
    final request = ++_tourRequest;
    setState(() {
      _previewingDay = true;
      _tourRoadLoading = true;
      _tourRoadUnavailable = false;
    });
    final route = await RoutingService.getRoute(
      waypoints: points,
      allowMainlandCrossing: false,
    );
    if (!mounted || request != _tourRequest ||
        !identical(tour, AppState.activeTour)) {
      return;
    }
    setState(() {
      _tourRoadLoading = false;
      _tourRoadSegments = route?.roadSegments ?? [];
      _boatSegments = route?.boatSegments ?? [];
      _tourRoadUnavailable = route == null || route.missingRoadLegs > 0;
    });
  }

  void _applyPosition(Position position) {
    setState(() {
      _currentLocation = LatLng(position.latitude, position.longitude);
      _locationAccuracy = position.accuracy;
      _lastLocationFix = position.timestamp;
    });
    if (AppState.activeTour != null) {
      _updateActiveTour();
    } else {
      _checkTourArrival(position);
    }
  }

  Future<void> _refreshTourLocation() async {
    if (_requestingLocation) return;
    if (_locationSubscription == null) {
      await _initLocation();
      return;
    }
    _requestingLocation = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );
      if (mounted) _applyPosition(position);
    } catch (error) {
      debugPrint('Could not refresh tour location: $error');
    } finally {
      _requestingLocation = false;
    }
  }


  void _checkTourArrival(Position position) {
    if (!AppState.hasActiveRoute || _routeWaypoints.length <= 1) return;

    final targetIdx = AppState.currentStopIndex;
    if (targetIdx >= _routeWaypoints.length) return;

    final targetStop = _routeWaypoints[targetIdx];
    final distMeters = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      targetStop.latitude,
      targetStop.longitude,
    );

    // If within 80 meters of the destination, mark reached!
    if (distMeters <= 80 && !_isNotifyingArrival) {
      _isNotifyingArrival = true;
      final stopName = targetIdx < _routeWaypointNames.length
          ? _routeWaypointNames[targetIdx]
          : 'Destination';

      AppState.markStopReached(targetIdx);
      setState(() {
        _completedStops = targetIdx;
      });

      _showArrivalNotice(stopName, targetIdx);

      Future.delayed(const Duration(seconds: 15), () {
        _isNotifyingArrival = false;
      });
    }
  }

  void _showArrivalNotice(String stopName, int stopIndex) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Arrived at $stopName!',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  if (stopIndex < _routeWaypoints.length - 1)
                    Text(
                      'Next: ${_routeWaypointNames[stopIndex + 1]}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    )
                  else
                    const Text(
                      '🏆 Tour complete! You reached all destinations!',
                      style: TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: _P.deepNavy,
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  void _checkActiveRoute() {
    if (AppState.hasActiveRoute && AppState.activeRoutePolyline != null && AppState.activeRoutePolyline!.isNotEmpty) {
      setState(() {
        _routePolyline = List.from(AppState.activeRoutePolyline!);
        _boatSegments = List.from(AppState.boatCrossingSegments);
        _routeWaypoints = List.from(AppState.activeRouteWaypoints ?? []);
        _routeWaypointNames = List.from(AppState.activeRouteWaypointNames ?? []);
        _routeDistanceKm = AppState.activeRouteDistanceKm;
        _routeDurationMinutes = AppState.activeRouteDurationMinutes;
      });

      if (_routePolyline.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _fitRouteBounds(_routePolyline);
        });
      }
    } else {
      if (_routePolyline.isNotEmpty || _boatSegments.isNotEmpty) {
        setState(() {
          _routePolyline = [];
          _boatSegments = [];
          _routeWaypoints = [];
          _routeWaypointNames = [];
          _routeDistanceKm = null;
          _routeDurationMinutes = null;
          _journeyStarted = false;
        });
      }
    }
  }

  List<Marker> _stagedMarkers(TourNavigation tour) {
    if (tour.stage == TourStage.destinations ||
        tour.stage == TourStage.waitingForGps) {
      return [
        for (final (index, stop) in tour.day.stops.indexed)
          Marker(
            point: stop.point,
            width: 124,
            height: 78,
            alignment: Alignment.topCenter,
            child: _RouteTourStopMarker(
              label: stop.name,
              stopIndex: index + 1,
              totalStops: tour.day.stops.length,
              isCompleted: tour.stage == TourStage.destinations &&
                  index < tour.stopIndex,
              isTarget: tour.stage == TourStage.destinations &&
                  index == tour.stopIndex,
              onTap: () => _flyTo(stop.point, zoom: 16),
            ),
          ),
      ];
    }
    final target = tour.target;
    if (target == null) return const [];
    return [
      if (tour.stage == TourStage.ferry)
        Marker(
          point: tour.crossing!.davaoWharf,
          width: 110,
          height: 70,
          alignment: Alignment.topCenter,
          child: _RouteStartMarker(label: tour.crossing!.davaoWharfName),
        ),
      Marker(
        point: target.point,
        width: 110,
        height: 70,
        alignment: Alignment.topCenter,
        child: _RouteEndMarker(label: target.name),
      ),
    ];
  }

  Widget _buildStagedSummary(TourNavigation tour) {
    final target = tour.target;
    final heading = switch (tour.stage) {
      TourStage.waitingForDay => 'Day ${tour.day.number} is pending',
      TourStage.waitingForGps => 'Day ${tour.day.number} preview',
      TourStage.toWharf => 'Go to ${target!.name}',
      TourStage.ferry => 'Ferry to ${target!.name}',
      TourStage.destinations => 'Next: ${target!.name}',
      TourStage.finished => 'Tour complete',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: _GlassPanel(
        borderRadius: 22,
        child: ListTile(
          leading: Icon(
            tour.stage == TourStage.ferry
                ? Icons.directions_boat_rounded
                : Icons.route_rounded,
            color: _P.blue,
          ),
          title: Text(
            heading,
            style: const TextStyle(color: _P.deepNavy, fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            tour.stage == TourStage.destinations
                ? 'Day ${tour.day.number} · Stop ${tour.stopIndex + 1} of ${tour.day.stops.length}'
                : 'Day ${tour.day.number}',
            style: const TextStyle(color: _P.inkSoft),
          ),
          trailing: IconButton(
            onPressed: AppState.clear,
            tooltip: 'Clear route',
            color: _P.navy,
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ),
    );
  }

  Widget _buildStagedDeck(TourNavigation tour, double bottomOffset) {
    final date = MaterialLocalizations.of(context).formatMediumDate(tour.dayDate);
    final accuracy = _locationAccuracy;
    final message = switch (tour.stage) {
      TourStage.waitingForDay => 'Starts $date at 12:00 AM, Samal time.',
      TourStage.waitingForGps =>
        'Today’s stops are shown. Live directions need a fresh location accurate to 100 m or better.',
      TourStage.toWharf => 'The ferry crossing appears when GPS confirms you reached the wharf.',
      TourStage.ferry => 'Follow the dashed ferry crossing. Island directions appear after you reach the pier.',
      TourStage.destinations => 'Showing Day ${tour.day.number} only. Stops are checked off as you reach them.',
      TourStage.finished => 'You reached all stops on the active day.',
    };
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 320),
      bottom: bottomOffset,
      left: 16,
      right: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _GlassPanel(
            borderRadius: 22,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: const TextStyle(color: _P.deepNavy)),
                  if (tour.stage == TourStage.waitingForGps &&
                      accuracy != null && accuracy.isFinite && accuracy > 100)
                    Text(
                      'Reported location accuracy: about ${accuracy.round()} m.',
                      style: const TextStyle(color: _P.inkSoft, fontSize: 12),
                    ),
                  if (tour.futureDays > 0)
                    Text(
                      '${tour.futureDays} later day(s) pending',
                      style: const TextStyle(color: _P.inkSoft, fontSize: 12),
                    ),
                  if (_tourRoadLoading)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: LinearProgressIndicator(),
                    ),
                  if (_tourRoadUnavailable)
                    TextButton.icon(
                      onPressed: () {
                        if (_previewingDay) {
                          _previewDayRoute(tour);
                        } else {
                          _updateActiveTour(recalculate: true);
                        }
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Some road directions are unavailable. Retry'),
                    ),
                  if (tour.stage == TourStage.waitingForGps)
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: _P.navy),
                          onPressed: _refreshTourLocation,
                          child: const Text('Check location'),
                        ),
                        if (tour.day.stops.length > 1 && !_previewingDay)
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: _P.navy),
                            onPressed: () => _previewDayRoute(tour),
                            child: const Text('Preview day route'),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _fitRouteBounds(List<LatLng> points) {
    if (points.isEmpty) return;
    try {
      final allPoints = List<LatLng>.from(points);
      for (final seg in _boatSegments) {
        allPoints.addAll(seg);
      }
      final bounds = LatLngBounds.fromPoints(allPoints);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(40, 130, 40, 240),
        ),
      );
    } catch (_) {
      _flyTo(points.first, zoom: 12.0);
    }
  }

  void _calculateRoute({
    required LatLng destination,
    required String destinationName,
  }) {
    if (hasKnownUnverifiedSamalPin(destinationName) ||
        !PortLocations.isRoutableDestination(destination)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Check the map pin for $destinationName before starting directions.')),
      );
      return;
    }
    AppState.startTour(TourNavigation(
      startDate: TourNavigation.samalDate(DateTime.now()),
      days: [TourDay(1, [(point: destination, name: destinationName)])],
    ));
    // GPS may have been denied or unavailable when the map first opened.
    if (_currentLocation == null) _initLocation();
  }


  Future<void> _recalculateFromCurrentLocation() async {
    if (_routeWaypoints.isEmpty) return;
    final liveStart = _currentLocation;
    if (liveStart == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot detect current GPS location. Please ensure location services are enabled.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final pendingIdx = AppState.currentStopIndex.clamp(1, _routeWaypoints.length - 1);
    final remainingWaypoints = <LatLng>[liveStart];
    final remainingNames = <String>['My Location'];

    for (int i = pendingIdx; i < _routeWaypoints.length; i++) {
      remainingWaypoints.add(_routeWaypoints[i]);
      remainingNames.add(_routeWaypointNames.length > i ? _routeWaypointNames[i] : 'Stop $i');
    }

    if (remainingWaypoints.length < 2) return;

    setState(() => _isCalculatingRoute = true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Recalculating route from your current live GPS position...')),
          ],
        ),
        duration: Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );

    final route = await RoutingService.getRoute(
      waypoints: remainingWaypoints,
      waypointNames: remainingNames,
    );

    if (mounted) {
      setState(() {
        _isCalculatingRoute = false;
        if (route != null && route.points.isNotEmpty) {
          _routePolyline = route.points;
          _boatSegments = route.boatSegments;
          _routeWaypoints = remainingWaypoints;
          _routeWaypointNames = remainingNames;
          _routeDistanceKm = route.distanceKm;
          _routeDurationMinutes = route.durationMinutes;

          AppState.setActiveRoute(
            polyline: route.points,
            waypoints: remainingWaypoints,
            waypointNames: remainingNames,
            distanceKm: route.distanceKm,
            durationMinutes: route.durationMinutes,
            boatSegments: route.boatSegments,
          );
        }
      });

      if (_routePolyline.isNotEmpty) {
        _fitRouteBounds(_routePolyline);
      }
    }
  }

  void _routeToNearestAttraction() {
    if (_allPlaces.isEmpty) return;
    final startInfo = PortLocations.getOptimalStartingPoint(liveLocation: _currentLocation);
    final start = startInfo.point;

    MapPlace? nearest;
    double minDistance = double.infinity;

    for (final place in _allPlaces) {
      if (hasKnownUnverifiedSamalPin(place.name) ||
          !PortLocations.isRoutableDestination(place.coords)) {
        continue;
      }
      final dist = Geolocator.distanceBetween(
        start.latitude,
        start.longitude,
        place.coords.latitude,
        place.coords.longitude,
      );
      if (dist < minDistance) {
        minDistance = dist;
        nearest = place;
      }
    }

    if (nearest != null) {
      _calculateRoute(
        destination: nearest.coords,
        destinationName: nearest.name,
      );
    }
  }

  List<MapPlace> get _filteredPlaces {
    final q = _searchController.text.trim().toLowerCase();
    return _allPlaces.where((p) {
      final matchesCategory = _selectedCategory == 'All' || p.category == _selectedCategory;
      final matchesQuery = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.location.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  // ── Animate camera to a location ──────────────────────────────────
  void _flyTo(LatLng target, {double zoom = 15.0}) {
    final camera = _mapController.camera;
    final startLat = camera.center.latitude;
    final startLng = camera.center.longitude;
    final startZoom = camera.zoom;

    final controller = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    final curvedAnimation = CurvedAnimation(
      parent: controller,
      curve: Curves.easeInOutCubic,
    );

    controller.addListener(() {
      final t = curvedAnimation.value;
      final lat = startLat + (target.latitude - startLat) * t;
      final lng = startLng + (target.longitude - startLng) * t;
      final z = startZoom + (zoom - startZoom) * t;
      _mapController.move(LatLng(lat, lng), z);
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  void _onSuggestionTap(int index, MapPlace place) {
    if (_focusedPlaceIndex == index) {
      _showMarkerDetail(place);
      return;
    }
    _cardController.animateToPage(
      index,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
    setState(() => _focusedPlaceIndex = index);
    _flyTo(place.coords);
  }

  @override
  void dispose() {
    _tourClock?.cancel();
    AppState.routeUpdateNotifier.removeListener(_onAppStateChanged);
    MapPage.isInteracting.removeListener(_onInteractionChanged);
    _mapIdleTimer?.cancel();
    MapPage.isInteracting.value = false;
    _locationSubscription?.cancel();
    _searchController.dispose();
    _mapController.dispose();
    _cardController.dispose();
    _markerDropController.dispose();
    _carPulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isInteracting = MapPage.isInteracting.value;
    final bottomOffset = isInteracting ? 16.0 : 88.0;
    final fabBaseOffset = isInteracting ? 180.0 : 252.0;
    final tour = AppState.activeTour;
    final bool hasActivePlan = tour != null || _routePolyline.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // ── Full-screen Map ──────────────────────────────────────
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(7.085, 125.730),
              initialZoom: 12.0,
              minZoom: 5,
              maxZoom: 18,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
              onMapEvent: (event) {
                // When the user is actively interacting (pan, zoom, fling)
                if (event is MapEventMove ||
                    event is MapEventRotate ||
                    event is MapEventFlingAnimation ||
                    event is MapEventDoubleTapZoom ||
                    event is MapEventScrollWheelZoom) {
                  MapPage.isInteracting.value = true;
                  _mapIdleTimer?.cancel();
                  // After the user stops touching for 1.5s, show nav again
                  _mapIdleTimer = Timer(const Duration(milliseconds: 1500), () {
                    MapPage.isInteracting.value = false;
                  });
                }
                // Explicit end-of-gesture events
                if (event is MapEventMoveEnd ||
                    event is MapEventRotateEnd ||
                    event is MapEventFlingAnimationEnd) {
                  _mapIdleTimer?.cancel();
                  _mapIdleTimer = Timer(const Duration(milliseconds: 1500), () {
                    MapPage.isInteracting.value = false;
                  });
                }
              },
            ),
            children: [
              TileLayer(
                key: ValueKey(_isSatelliteMode),
                urlTemplate: _isSatelliteMode
                    ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                    : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.samal.nav',
                maxZoom: 19,
              ),

              // ── Route Polylines (matching OpenStreetMap / Leaflet Routing) ──
              if (tour != null && _tourRoadSegments.isNotEmpty)
                PolylineLayer(polylines: [
                  for (final leg in _tourRoadSegments)
                    Polyline(
                      points: leg,
                      color: const Color(0xFF5B73F2),
                      strokeWidth: 5.5,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.5,
                    ),
                ]),
              if (tour == null && _routePolyline.length >= 2) ...[
                // Outer white casing for high contrast on roads/water
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePolyline,
                      color: Colors.white.withValues(alpha: 0.95),
                      strokeWidth: 8.5,
                    ),
                  ],
                ),
                // Inner slate blue line matching OpenStreetMap route styling
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePolyline,
                      color: const Color(0xFF5B73F2),
                      strokeWidth: 5.5,
                    ),
                  ],
                ),
              ],

              // ── Boat / Sea Crossing Dashed Polylines ("cutted line" across sea to Talicud Island) ──
              if (_boatSegments.isNotEmpty) ...[
                // Outer casing for high contrast on water
                PolylineLayer(
                  polylines: [
                    for (final seg in _boatSegments)
                      Polyline(
                        points: seg,
                        color: Colors.white.withValues(alpha: 0.95),
                        strokeWidth: 8.0,
                        pattern: StrokePattern.dashed(segments: const [12, 8]),
                      ),
                  ],
                ),
                // Inner dashed boat line (sea cyan blue)
                PolylineLayer(
                  polylines: [
                    for (final seg in _boatSegments)
                      Polyline(
                        points: seg,
                        color: const Color(0xFF0284C7),
                        strokeWidth: 5.0,
                        pattern: StrokePattern.dashed(segments: const [12, 8]),
                      ),
                  ],
                ),
              ],

              // ── Place & Route Markers ─────────────────────────────
              MarkerLayer(
                markers: [
                  // Multi-Stop Tour Waypoints
                  if (tour != null)
                    ..._stagedMarkers(tour)
                  else if (_routeWaypoints.length > 2) ...[
                    // Origin / My Location Start Marker
                    Marker(
                      point: _routeWaypoints.first,
                      width: 75,
                      height: 70,
                      alignment: Alignment.topCenter,
                      child: _RouteStartMarker(
                        label: _routeWaypointNames.isNotEmpty ? _routeWaypointNames.first : 'Start',
                      ),
                    ),
                    // Intermediate Stops & End Stop
                    for (int i = 1; i < _routeWaypoints.length; i++)
                      Marker(
                        point: _routeWaypoints[i],
                        width: 90,
                        height: 75,
                        alignment: Alignment.topCenter,
                        child: _RouteTourStopMarker(
                          stopIndex: i,
                          totalStops: _routeWaypoints.length - 1,
                          label: _routeWaypointNames.length > i ? _routeWaypointNames[i] : 'Stop $i',
                          isCompleted: i < AppState.currentStopIndex ||
                              (i < AppState.completedStops.length && AppState.completedStops[i]),
                          isTarget: i == AppState.currentStopIndex,
                          onTap: () {
                            _flyTo(_routeWaypoints[i], zoom: 15.0);
                          },
                        ),
                      ),
                  ] else if (_routeWaypoints.length == 2) ...[
                    // Simple 2-point route
                    Marker(
                      point: _routeWaypoints.first,
                      width: 75,
                      height: 70,
                      alignment: Alignment.topCenter,
                      child: _RouteStartMarker(
                        label: _routeWaypointNames.isNotEmpty ? _routeWaypointNames.first : 'Start',
                      ),
                    ),
                    Marker(
                      point: _routeWaypoints.last,
                      width: 75,
                      height: 70,
                      alignment: Alignment.topCenter,
                      child: _RouteEndMarker(
                        label: _routeWaypointNames.length > 1 ? _routeWaypointNames.last : 'Destination',
                      ),
                    ),
                  ],

                  // 3. Current Live Moving GPS location marker
                  if (_currentLocation != null)
                    Marker(
                      point: _currentLocation!,
                      width: 60,
                      height: 60,
                      alignment: Alignment.center,
                      child: _LiveLocationAvatarMarker(
                        isFollowing: _isFollowingUser,
                        onTap: () {
                          setState(() => _isFollowingUser = !_isFollowingUser);
                          _flyTo(_currentLocation!, zoom: 16.0);
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),

          // ── Top Overlay: Glass control deck OR Route Summary ─────
          SafeArea(
            child: Column(
              children: [
                if (!hasActivePlan)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: _GlassPanel(
                          borderRadius: 26,
                          child: Column(
                            children: [
                              // Search row
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                                child: Row(
                                  children: [
                                    const Icon(Icons.search_rounded, color: _P.navy, size: 21),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: TextField(
                                        controller: _searchController,
                                        style: const TextStyle(color: _P.deepNavy, fontSize: 15, fontWeight: FontWeight.w500),
                                        decoration: const InputDecoration(
                                          hintText: 'Search places in Samal…',
                                          hintStyle: TextStyle(color: _P.inkSoft, fontSize: 14, fontWeight: FontWeight.w500),
                                          border: InputBorder.none,
                                          isCollapsed: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(colors: [_P.blue, _P.deepNavy]),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(Icons.tune_rounded, color: Colors.white, size: 17),
                                    ),
                                  ],
                                ),
                              ),
                              Container(height: 1, color: _P.deepNavy.withValues(alpha: 0.06)),
                              // Category chips, inside the same glass panel
                              SizedBox(
                                height: 50,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                  itemCount: _categories.length,
                                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                                  itemBuilder: (_, i) {
                                    final cat = _categories[i];
                                    final name = cat['name'] as String;
                                    final icon = cat['icon'] as IconData;
                                    final color = (cat['color'] as Color?) ?? _P.blue;
                                    final selected = _selectedCategory == name;
                                    return GestureDetector(
                                      onTap: () => setState(() {
                                        _selectedCategory = name;
                                        _focusedPlaceIndex = null;
                                      }),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 250),
                                        curve: Curves.easeOutCubic,
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? color
                                              : _P.iceBlue.withValues(alpha: 0.7),
                                          borderRadius: BorderRadius.circular(50),
                                          boxShadow: selected
                                              ? [
                                                  BoxShadow(
                                                    color: color.withValues(alpha: 0.35),
                                                    blurRadius: 8,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(icon, color: selected ? Colors.white : color, size: 15),
                                            const SizedBox(width: 6),
                                            Text(
                                              name,
                                              style: TextStyle(
                                                color: selected ? Colors.white : _P.deepNavy,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: tour == null
                            ? _buildRouteSummaryCard()
                            : _buildStagedSummary(tour),
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5, right: 18),
                    child: Material(
                      color: const Color(0xEFFFFFFF),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => showAboutDialog(
                          context: context,
                          applicationName: 'Map sources',
                          children: [
                            const SelectableText(
                              '© OpenStreetMap contributors (ODbL)\n'
                              'https://www.openstreetmap.org/copyright',
                            ),
                            if (_isSatelliteMode)
                              const Padding(
                                padding: EdgeInsets.only(top: 12),
                                child: Text('Satellite imagery by Esri and its data providers.'),
                              ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          child: Text(
                            _isSatelliteMode
                                ? (hasActivePlan
                                    ? 'Esri · © OpenStreetMap contributors'
                                    : 'Esri')
                                : '© OpenStreetMap contributors',
                            style: const TextStyle(color: _P.deepNavy, fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Bottom Overlay: Suggestions (Explore) OR Tour Navigation Deck (Plan Active) ──
          if (!hasActivePlan)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              bottom: bottomOffset,
              left: 0,
              right: 0,
              child: SizedBox(
                height: 152,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _filteredPlaces.isEmpty
                        ? Center(
                            child: _GlassPanel(
                              borderRadius: 20,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                child: Text(_isLoadingPlaces ? 'Loading places in Samal…' : 'No places in this category yet',
                                    style: const TextStyle(color: _P.inkSoft, fontSize: 14, fontWeight: FontWeight.w600)),
                              ),
                            ),
                          )
                        : NotificationListener<ScrollNotification>(
                            onNotification: (notification) {
                              if (notification is ScrollStartNotification ||
                                  notification is ScrollUpdateNotification) {
                                MapPage.isInteracting.value = true;
                                _mapIdleTimer?.cancel();
                              } else if (notification is ScrollEndNotification) {
                                _mapIdleTimer?.cancel();
                                _mapIdleTimer = Timer(const Duration(milliseconds: 1500), () {
                                  MapPage.isInteracting.value = false;
                                });
                              }
                              return false;
                            },
                            child: PageView.builder(
                              controller: _cardController,
                              itemCount: _filteredPlaces.length,
                              padEnds: true,
                              onPageChanged: (i) => setState(() => _focusedPlaceIndex = i),
                              itemBuilder: (_, i) {
                                final delta = (_cardPage - i).abs().clamp(0.0, 1.0);
                                final scale = 1.0 - (delta * 0.12);
                                final opacity = 1.0 - (delta * 0.35);
                                return Transform.scale(
                                  scale: scale,
                                  child: Opacity(
                                    opacity: opacity,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 7),
                                      child: _buildSuggestionCard(_filteredPlaces[i], i),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                ),
              ),
            )
          else if (tour != null)
            _buildStagedDeck(tour, bottomOffset)
          else
            _buildTourNavigationDeck(bottomOffset),

          // ── Directions Route FAB (Only in Explore mode) ─────────
          if (!hasActivePlan)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              bottom: fabBaseOffset + 120,
              right: 18,
              child: _GlassFab(
                icon: Icons.alt_route_rounded,
                onTap: _showDirectionsModal,
              ),
            ),

          // ── Satellite Toggle FAB ────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            bottom: fabBaseOffset + 60,
            right: 18,
            child: Tooltip(
              message: _isSatelliteMode ? 'Show street map' : 'Show satellite',
              child: _GlassFab(
                icon: _isSatelliteMode
                    ? Icons.map_rounded
                    : Icons.satellite_alt_rounded,
                onTap: () => setState(() => _isSatelliteMode = !_isSatelliteMode),
              ),
            ),
          ),

          // ── My Location FAB ─────────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            bottom: fabBaseOffset,
            right: 18,
            child: _GlassFab(
              icon: Icons.my_location_rounded,
              onTap: () {
                if (_currentLocation != null) {
                  _flyTo(_currentLocation!, zoom: 15.0);
                } else {
                  _flyTo(const LatLng(7.085, 125.730), zoom: 12.0);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  SUGGESTION CARD
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildSuggestionCard(MapPlace place, int index) {
    return GestureDetector(
      onTap: () => _onSuggestionTap(index, place),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          image: DecorationImage(
            image: DestinationPhoto.provider(place.imageUrl),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(
              Colors.black.withValues(alpha: 0.38),
              BlendMode.srcOver,
            ),
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: -20,
              right: -20,
              child: Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        place.category,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, color: Color(0xFFFFA726), size: 12),
                              const SizedBox(width: 2),
                              Text(place.rating != null ? place.rating!.toStringAsFixed(1) : 'Unrated',
                                  style: const TextStyle(color: _P.deepNavy, fontSize: 11, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => _showMarkerDetail(place),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.info_outline_rounded, color: _P.deepNavy, size: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, color: Colors.white70, size: 12),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            place.location,
                            style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  MARKER DETAIL POPUP
  // ═══════════════════════════════════════════════════════════════════

  void _showMarkerDetail(MapPlace place) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: _P.deepNavy.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                 ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: DestinationPhoto(
                    place.imageUrl,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: place.gradient),
                      ),
                      child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(place.name,
                          style: const TextStyle(color: _P.deepNavy, fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(place.location,
                          style: const TextStyle(color: _P.inkSoft, fontSize: 13, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _P.iceBlue,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, color: Color(0xFFFFA726), size: 16),
                      const SizedBox(width: 4),
                      Text(place.rating != null ? place.rating!.toStringAsFixed(1) : 'Unrated',
                          style: const TextStyle(color: _P.deepNavy, fontSize: 14, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _detailChip(Icons.category_rounded, place.category),
                const SizedBox(width: 10),
                _detailChip(Icons.my_location_rounded,
                    '${place.coords.latitude.toStringAsFixed(4)}, ${place.coords.longitude.toStringAsFixed(4)}'),
              ],
            ),
            if (place.entranceFee > 0) ...[
              const SizedBox(height: 10),
              _detailChip(Icons.payments_outlined, '₱${place.entranceFee.toStringAsFixed(0)} Entrance Fee'),
            ],
            if (place.description != null && place.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'About Destination',
                style: TextStyle(color: _P.deepNavy, fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              Text(
                place.description!,
                style: const TextStyle(color: _P.inkSoft, fontSize: 13, height: 1.45, fontWeight: FontWeight.w500),
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      _calculateRoute(
                        destination: place.coords,
                        destinationName: place.name,
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_P.blue, _P.deepNavy]),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.navigation_rounded, color: Colors.white, size: 18),
                          SizedBox(width: 8),
                          Text('Navigate', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _P.iceBlue,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: const Icon(Icons.close_rounded, color: _P.deepNavy, size: 20),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _P.iceBlue,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _P.blue, size: 14),
          const SizedBox(width: 6),
          Text(text,
              style: const TextStyle(color: _P.deepNavy, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildRouteSummaryCard() {
    final isMultiStop = _routeWaypoints.length > 2;
    final currentIdx = AppState.currentStopIndex.clamp(1, _routeWaypoints.length - 1);
    final currentTargetName = _routeWaypointNames.length > currentIdx
        ? _routeWaypointNames[currentIdx]
        : 'Stop $currentIdx';

    final startName = _routeWaypointNames.isNotEmpty ? _routeWaypointNames.first : 'My Location';
    final endName = _routeWaypointNames.length > 1 ? _routeWaypointNames.last : 'Destination';

    double? distToCurrentTargetKm;
    if (_currentLocation != null && currentIdx < _routeWaypoints.length) {
      final target = _routeWaypoints[currentIdx];
      distToCurrentTargetKm = Geolocator.distanceBetween(
        _currentLocation!.latitude,
        _currentLocation!.longitude,
        target.latitude,
        target.longitude,
      ) / 1000.0;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _P.deepNavy.withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFF0077B6).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isMultiStop ? Icons.tour_rounded : Icons.route_rounded,
              color: const Color(0xFF0077B6),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isMultiStop
                            ? 'Next: $currentTargetName'
                            : '$startName → $endName',
                        style: const TextStyle(
                          color: _P.deepNavy,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (distToCurrentTargetKm != null) ...[
                      Text(
                        distToCurrentTargetKm < 1.0
                            ? '${(distToCurrentTargetKm * 1000).toStringAsFixed(0)} m away'
                            : '${distToCurrentTargetKm.toStringAsFixed(1)} km away',
                        style: const TextStyle(
                          color: Color(0xFF0077B6),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('•', style: TextStyle(color: _P.inkSoft, fontSize: 12)),
                      const SizedBox(width: 6),
                    ] else if (_routeDistanceKm != null && _routeDistanceKm! > 0) ...[
                      Text(
                        '${_routeDistanceKm!.toStringAsFixed(1)} km total',
                        style: const TextStyle(
                          color: Color(0xFF0077B6),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('•', style: TextStyle(color: _P.inkSoft, fontSize: 12)),
                      const SizedBox(width: 6),
                    ],
                    if (isMultiStop) ...[
                      Text(
                        'Stop $currentIdx of ${_routeWaypoints.length - 1}',
                        style: const TextStyle(
                          color: _P.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else if (_routeDurationMinutes != null && _routeDurationMinutes! > 0) ...[
                      Text(
                        '${_routeDurationMinutes!.toStringAsFixed(0)} mins',
                        style: const TextStyle(
                          color: _P.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (isMultiStop)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Color(0xFF0077B6), size: 20),
              tooltip: 'Reroute from Live GPS',
              onPressed: _recalculateFromCurrentLocation,
            ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: _P.inkSoft, size: 20),
            onPressed: () {
              setState(() {
                _routePolyline.clear();
                _boatSegments.clear();
                _routeWaypoints.clear();
                _routeWaypointNames.clear();
                _routeDistanceKm = null;
                _routeDurationMinutes = null;
                _journeyStarted = false;
                AppState.clear();
              });
            },
            tooltip: 'Clear Route',
          ),
        ],
      ),
    );
  }

  MapPlace? _findPlaceForStop(String stopLabel) {
    final cleanName = stopLabel.replaceFirst(RegExp(r'^Stop\s+\d+:\s*'), '').trim().toLowerCase();
    for (final p in _allPlaces) {
      final pName = p.name.trim().toLowerCase();
      if (pName == cleanName || pName.contains(cleanName) || cleanName.contains(pName)) {
        return p;
      }
    }
    return null;
  }

  Widget _buildTourNavigationDeck(double bottomOffset) {
    if (_routeWaypoints.isEmpty) return const SizedBox.shrink();

    final currentIdx = AppState.currentStopIndex.clamp(1, _routeWaypoints.length - 1);
    final rawTargetName = _routeWaypointNames.length > currentIdx
        ? _routeWaypointNames[currentIdx]
        : 'Stop $currentIdx';
    final targetName = rawTargetName.replaceFirst(RegExp(r'^Stop\s+\d+:\s*'), '');

    double? distToCurrentTargetKm;
    if (_currentLocation != null && currentIdx < _routeWaypoints.length) {
      final target = _routeWaypoints[currentIdx];
      distToCurrentTargetKm = Geolocator.distanceBetween(
        _currentLocation!.latitude,
        _currentLocation!.longitude,
        target.latitude,
        target.longitude,
      ) / 1000.0;
    }

    final matchingPlace = _findPlaceForStop(targetName);
    final isFinished = _journeyStarted && AppState.currentStopIndex >= _routeWaypoints.length;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      bottom: bottomOffset,
      left: 0,
      right: 0,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFFE8EEF5),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 22,
                  spreadRadius: -2,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: _P.deepNavy.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: Target stop details + Start/Arrive/Finish button
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_P.blue, _P.deepNavy]),
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: _P.blue.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.near_me_rounded, color: Colors.white, size: 17),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  isFinished ? 'Tour Completed 🎉' : 'Next: $targetName',
                                  style: const TextStyle(
                                    color: _P.deepNavy,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (matchingPlace != null) ...[
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () => _showMarkerDetail(matchingPlace),
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      color: _P.iceBlue,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.info_outline_rounded, color: _P.blue, size: 14),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isFinished
                                ? 'You reached all ${_routeWaypoints.length - 1} stops!'
                                : (distToCurrentTargetKm != null
                                    ? (distToCurrentTargetKm < 1.0
                                        ? '${(distToCurrentTargetKm * 1000).toStringAsFixed(0)} m away · Stop $currentIdx of ${_routeWaypoints.length - 1}'
                                        : '${distToCurrentTargetKm.toStringAsFixed(1)} km away · Stop $currentIdx of ${_routeWaypoints.length - 1}')
                                    : 'Stop $currentIdx of ${_routeWaypoints.length - 1}'),
                            style: const TextStyle(
                              color: Color(0xFF0077B6),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Action button
                    if (!_journeyStarted)
                      GestureDetector(
                        onTap: () => setState(() {
                          _journeyStarted = true;
                          _isFollowingUser = true;
                          if (_currentLocation != null) {
                            _flyTo(_currentLocation!, zoom: 16.0);
                          } else if (_routeWaypoints.isNotEmpty) {
                            _flyTo(_routeWaypoints.first, zoom: 15.0);
                          }
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFF4CAF50), Color(0xFF388E3C)]),
                            borderRadius: BorderRadius.circular(50),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF4CAF50).withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.play_arrow_rounded, color: Colors.white, size: 17),
                              SizedBox(width: 4),
                              Text('Start Tour', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      )
                    else if (_journeyStarted && AppState.currentStopIndex < _routeWaypoints.length)
                      GestureDetector(
                        onTap: () {
                          final curIdx = AppState.currentStopIndex;
                          final stopName = curIdx < _routeWaypointNames.length
                              ? _routeWaypointNames[curIdx]
                              : 'Stop $curIdx';

                          AppState.markStopReached(curIdx);
                          _showArrivalNotice(stopName, curIdx);

                          setState(() {});

                          if (AppState.currentStopIndex < _routeWaypoints.length) {
                            _flyTo(_routeWaypoints[AppState.currentStopIndex], zoom: 15.0);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFF0077B6), Color(0xFF03045E)]),
                            borderRadius: BorderRadius.circular(50),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0077B6).withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 15),
                              const SizedBox(width: 4),
                              Text(
                                'Arrived ✓',
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (isFinished)
                      GestureDetector(
                        onTap: () => setState(() {
                          _journeyStarted = false;
                          AppState.clear();
                          _routePolyline.clear();
                          _boatSegments.clear();
                          _routeWaypoints.clear();
                          _routeWaypointNames.clear();
                          _routeDistanceKm = null;
                          _routeDurationMinutes = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [_P.blue, _P.deepNavy]),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.done_all_rounded, color: Colors.greenAccent, size: 15),
                              SizedBox(width: 4),
                              Text('Finish 🎉', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 10),
                Container(height: 1, color: _P.deepNavy.withValues(alpha: 0.06)),
                const SizedBox(height: 8),

                // Stops Horizontal Stepper / Selector
                NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification is ScrollStartNotification || notification is ScrollUpdateNotification) {
                      MapPage.isInteracting.value = true;
                      _mapIdleTimer?.cancel();
                    } else if (notification is ScrollEndNotification) {
                      _mapIdleTimer?.cancel();
                      _mapIdleTimer = Timer(const Duration(milliseconds: 1500), () {
                        MapPage.isInteracting.value = false;
                      });
                    }
                    return false;
                  },
                  child: SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _routeWaypoints.length,
                      separatorBuilder: (_, _) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Center(
                          child: Icon(Icons.arrow_forward_ios_rounded, color: _P.inkSoft.withValues(alpha: 0.35), size: 11),
                        ),
                      ),
                      itemBuilder: (ctx, i) {
                        final isStart = i == 0;
                        final isTarget = i == AppState.currentStopIndex;
                        final isCompleted = i < AppState.currentStopIndex ||
                            (i < AppState.completedStops.length && AppState.completedStops[i]);

                        final rawName = _routeWaypointNames.length > i
                            ? _routeWaypointNames[i]
                            : (isStart ? 'Start' : 'Stop $i');
                        final displayName = rawName.replaceFirst(RegExp(r'^Stop\s+\d+:\s*'), '');

                        Color bgColor;
                        Color textColor;
                        Border? border;

                        if (isTarget) {
                          bgColor = const Color(0xFF0077B6).withValues(alpha: 0.12);
                          textColor = const Color(0xFF0077B6);
                          border = Border.all(color: const Color(0xFF0077B6), width: 1.5);
                        } else if (isCompleted) {
                          bgColor = const Color(0xFFE8F5E9);
                          textColor = const Color(0xFF2E7D32);
                          border = Border.all(color: const Color(0xFFA5D6A7), width: 1);
                        } else {
                          bgColor = _P.iceBlue.withValues(alpha: 0.65);
                          textColor = _P.deepNavy;
                          border = Border.all(color: Colors.transparent);
                        }

                        return GestureDetector(
                          onTap: () {
                            _flyTo(_routeWaypoints[i], zoom: 15.5);
                            final place = _findPlaceForStop(displayName);
                            if (place != null) {
                              _showMarkerDetail(place);
                            }
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(12),
                              border: border,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isCompleted)
                                  const Icon(Icons.check_circle_rounded, color: Color(0xFF2E7D32), size: 14)
                                else if (isTarget)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF0077B6),
                                      shape: BoxShape.circle,
                                    ),
                                  )
                                else
                                  Text(
                                    isStart ? '📍' : '$i',
                                    style: TextStyle(
                                      color: textColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                const SizedBox(width: 6),
                                Text(
                                  isStart ? displayName : '$i. $displayName',
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 12,
                                    fontWeight: isTarget ? FontWeight.w800 : FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDirectionsModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0077B6).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.alt_route_rounded, color: Color(0xFF0077B6), size: 22),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Navigation & Live Routing',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Real-time shortest road paths calculated from your live geolocation:',
              style: TextStyle(color: _P.inkSoft, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: const Color(0xFF0077B6).withValues(alpha: 0.3)),
              ),
              tileColor: const Color(0xFF0077B6).withValues(alpha: 0.05),
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF0077B6),
                child: Icon(Icons.my_location_rounded, color: Colors.white, size: 20),
              ),
              title: const Text(
                'Route to Nearest Attraction',
                style: TextStyle(color: _P.deepNavy, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              subtitle: Text(
                _currentLocation != null
                    ? 'Calculate shortest path from your live GPS coordinates'
                    : 'Center on Samal / Davao and route to nearest attraction',
                style: const TextStyle(color: _P.inkSoft, fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF0077B6)),
              onTap: () {
                Navigator.pop(ctx);
                _routeToNearestAttraction();
              },
            ),
            if (AppState.hasActiveRoute && _routeWaypoints.length > 2) ...[
              const SizedBox(height: 12),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.green.withValues(alpha: 0.3)),
                ),
                tileColor: Colors.green.withValues(alpha: 0.05),
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF2E7D32),
                  child: Icon(Icons.refresh_rounded, color: Colors.white, size: 20),
                ),
                title: const Text(
                  'Recalculate Active Tour from GPS',
                  style: TextStyle(color: _P.deepNavy, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: const Text(
                  'Update road path from your current position through remaining stops',
                  style: TextStyle(color: _P.inkSoft, fontSize: 12),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF2E7D32)),
                onTap: () {
                  Navigator.pop(ctx);
                  _recalculateFromCurrentLocation();
                },
              ),
            ],
            const SizedBox(height: 12),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.purple.withValues(alpha: 0.2)),
              ),
              tileColor: _P.iceBlue,
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF7E57C2),
                child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
              ),
              title: const Text(
                'Plan a Day Tour / Itinerary',
                style: TextStyle(color: _P.deepNavy, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              subtitle: const Text(
                'Select multiple stops and let MOGA optimize your tour from your live location',
                style: TextStyle(color: _P.inkSoft, fontSize: 12),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF7E57C2)),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushReplacementNamed(context, '/plan', arguments: {'isTabSwitch': true});
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  GLASS PANEL — frosted backdrop-blur container, the deck's material
// ═══════════════════════════════════════════════════════════════════

class _GlassPanel extends StatelessWidget {
  final Widget child;
  final double borderRadius;

  const _GlassPanel({required this.child, this.borderRadius = 22});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1),
            boxShadow: [
              BoxShadow(
                color: _P.deepNavy.withValues(alpha: 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _GlassFab extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _GlassFab({required this.icon, required this.onTap});

  @override
  State<_GlassFab> createState() => _GlassFabState();
}

class _GlassFabState extends State<_GlassFab> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_P.deepNavy, _P.navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: _P.navy.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
            ],
          ),
          child: Icon(widget.icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  CATEGORY STYLE (Google Maps matching colors & icons)
// ═══════════════════════════════════════════════════════════════════

class CategoryStyle {
  final Color color;
  final IconData icon;
  final String label;

  const CategoryStyle({
    required this.color,
    required this.icon,
    required this.label,
  });

  static CategoryStyle getStyle(String category) {
    switch (category.toLowerCase()) {
      case 'beach':
        return const CategoryStyle(
          color: Color(0xFF00897B), // Google Maps Teal / Emerald
          icon: Icons.beach_access_rounded,
          label: 'Beach',
        );
      case 'resort':
        return const CategoryStyle(
          color: Color(0xFFE91E63), // Google Maps Rose / Pink
          icon: Icons.villa_rounded,
          label: 'Resort',
        );
      case 'hotel':
        return const CategoryStyle(
          color: Color(0xFFD81B60), // Magenta / Coral
          icon: Icons.hotel_rounded,
          label: 'Hotel',
        );
      case 'falls':
        return const CategoryStyle(
          color: Color(0xFF7E57C2), // Purple for Waterfall / Natural attractions
          icon: Icons.water_drop_rounded,
          label: 'Falls',
        );
      case 'mountain':
        return const CategoryStyle(
          color: Color(0xFF2E7D32), // Forest Green for Mountain / Peak
          icon: Icons.landscape_rounded,
          label: 'Mountain',
        );
      case 'island':
        return const CategoryStyle(
          color: Color(0xFF0288D1), // Ocean Sky Blue
          icon: Icons.sailing_rounded,
          label: 'Island',
        );
      case 'historical':
      case 'cave':
        return const CategoryStyle(
          color: Color(0xFF8D6E63), // Warm Brown / Amber
          icon: Icons.account_balance_rounded,
          label: 'Historical',
        );
      case 'forest':
        return const CategoryStyle(
          color: Color(0xFF388E3C), // Pine Green
          icon: Icons.park_rounded,
          label: 'Forest',
        );
      default:
        return const CategoryStyle(
          color: Color(0xFF0077B6),
          icon: Icons.place_rounded,
          label: 'Attraction',
        );
    }
  }
}

// ═══════════════════════════════════════════════════════════════════
//  GOOGLE MAPS STYLE POI MARKER (Icon badge + Colored Label)
// ═══════════════════════════════════════════════════════════════════

class _GoogleMapPoiMarker extends StatelessWidget {
  final MapPlace place;
  final bool isFocused;
  final bool isSatelliteMode;

  const _GoogleMapPoiMarker({
    required this.place,
    required this.isFocused,
    required this.isSatelliteMode,
  });

  @override
  Widget build(BuildContext context) {
    final style = CategoryStyle.getStyle(place.category);
    final categoryColor = place.isClosed
        ? Colors.grey.shade600
        : place.isUnderMaintenance
            ? const Color(0xFFF57F17)
            : style.color;

    final iconData = place.isClosed
        ? Icons.lock_rounded
        : place.isUnderMaintenance
            ? Icons.construction_rounded
            : style.icon;

    return AnimatedScale(
      duration: const Duration(milliseconds: 200),
      scale: isFocused ? 1.12 : 1.0,
      curve: Curves.easeOutCubic,
      child: Container(
        width: isFocused ? 28 : 22,
        height: isFocused ? 28 : 22,
        decoration: BoxDecoration(
          color: categoryColor,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: categoryColor.withValues(alpha: 0.4),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: Icon(
            iconData,
            size: isFocused ? 14 : 11,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  DROPPING MARKER — staggered drop-in on first paint
// ═══════════════════════════════════════════════════════════════════

class _DroppingMarker extends StatelessWidget {
  final Widget child;
  final Duration delay;
  final AnimationController controller;

  const _DroppingMarker({required this.child, required this.delay, required this.controller});

  @override
  Widget build(BuildContext context) {
    final totalMs = controller.duration!.inMilliseconds;
    final delayMs = delay.inMilliseconds.clamp(0, totalMs - 1);
    final startT = delayMs / totalMs;
    final endT = (startT + 0.5).clamp(0.0, 1.0);

    final animation = CurvedAnimation(
      parent: controller,
      curve: Interval(startT, endT, curve: Curves.easeOutBack),
    );

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * -18),
            child: child,
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  CAR MARKER (animated vehicle icon on route)
// ═══════════════════════════════════════════════════════════════════

class _CarMarker extends StatelessWidget {
  final AnimationController pulseController;

  const _CarMarker({required this.pulseController});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulseController,
      builder: (_, _) {
        final scale = 1.0 + (pulseController.value * 0.12);
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.redAccent.withValues(alpha: 0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
              border: Border.all(color: Colors.redAccent, width: 3),
            ),
            child: const Center(
              child: Icon(
                Icons.location_on_rounded,
                color: Colors.redAccent,
                size: 24,
              ),
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  CURRENT LOCATION MARKER
// ═══════════════════════════════════════════════════════════════════

class _CurrentLocationMarker extends StatefulWidget {
  const _CurrentLocationMarker();

  @override
  State<_CurrentLocationMarker> createState() => _CurrentLocationMarkerState();
}

class _CurrentLocationMarkerState extends State<_CurrentLocationMarker> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _P.blue.withValues(alpha: 0.2 + (_controller.value * 0.3)),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: _P.blue.withValues(alpha: 0.4),
                blurRadius: 10 * _controller.value,
                spreadRadius: 2 * _controller.value,
              ),
            ],
          ),
          child: const Center(
            child: CircleAvatar(
              radius: 6,
              backgroundColor: _P.blue,
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  ROUTE START MARKER (Green Pin from OpenStreetMap style)
// ═══════════════════════════════════════════════════════════════════

class _RouteStartMarker extends StatelessWidget {
  final String label;
  const _RouteStartMarker({required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF2E7D32),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFF4CAF50),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4CAF50).withValues(alpha: 0.5),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const Center(
            child: Icon(
              Icons.near_me_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  ROUTE END MARKER (Red Flag Pin from OpenStreetMap style)
// ═══════════════════════════════════════════════════════════════════

class _RouteEndMarker extends StatelessWidget {
  final String label;
  const _RouteEndMarker({required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFFC62828),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFFE53935),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFE53935).withValues(alpha: 0.5),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const Center(
            child: Icon(
              Icons.flag_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  ROUTE TOUR STOP MARKER (Numbered Stop Pin for Multi-Stop Day Tours)
// ═══════════════════════════════════════════════════════════════════

class _RouteTourStopMarker extends StatelessWidget {
  final int stopIndex;
  final int totalStops;
  final String label;
  final bool isCompleted;
  final bool isTarget;
  final VoidCallback? onTap;

  const _RouteTourStopMarker({
    required this.stopIndex,
    required this.totalStops,
    required this.label,
    required this.isCompleted,
    required this.isTarget,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cleanLabel = label.startsWith('Stop ') ? label : 'Stop $stopIndex: $label';

    final Color badgeColor;
    final Color pinColor;

    if (isCompleted) {
      badgeColor = const Color(0xFF2E7D32);
      pinColor = const Color(0xFF4CAF50);
    } else if (isTarget) {
      badgeColor = const Color(0xFF0077B6);
      pinColor = const Color(0xFF0096C7);
    } else {
      badgeColor = const Color(0xFF37474F);
      pinColor = const Color(0xFF546E7A);
    }

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isTarget) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    cleanLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: pinColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: pinColor.withValues(alpha: 0.5),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: isCompleted
                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                  : Text(
                      '$stopIndex',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  LIVE LOCATION AVATAR MARKER (Real-time GPS Moving Location)
// ═══════════════════════════════════════════════════════════════════

class _LiveLocationAvatarMarker extends StatefulWidget {
  final bool isFollowing;
  final VoidCallback? onTap;

  const _LiveLocationAvatarMarker({this.isFollowing = false, this.onTap});

  @override
  State<_LiveLocationAvatarMarker> createState() => _LiveLocationAvatarMarkerState();
}

class _LiveLocationAvatarMarkerState extends State<_LiveLocationAvatarMarker>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Animated Pulse Ring
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final scale = 1.0 + (_pulseController.value * 0.9);
              final opacity = (1.0 - _pulseController.value).clamp(0.0, 1.0);
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF0077B6).withValues(alpha: opacity * 0.35),
                  ),
                ),
              );
            },
          ),
          // User Location Pin
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0096C7), Color(0xFF03045E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0077B6).withValues(alpha: 0.5),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.navigation_rounded,
                color: Colors.white,
                size: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}




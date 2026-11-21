import 'package:flutter/material.dart';
import '../../theme/palette.dart';
import '../../algorithms/moga_engine.dart';
import '../../state/app_state.dart';
import 'package:latlong2/latlong.dart';
import 'plan_results_page.dart';
import 'package:geolocator/geolocator.dart';
import '../../models/destination_record.dart';
import '../../services/destination_service.dart';
import '../../services/routing_service.dart';

typedef _P = AppPalette;

class PlanPage extends StatefulWidget {
  final String? package;
  final String? preselectedDestinationName;
  const PlanPage({super.key, this.package, this.preselectedDestinationName});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> with TickerProviderStateMixin {
  // Page
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // Page 1 - Preferences
  bool _isDayTour = true;
  int _numberOfDestinations = 3;
  int _numberOfDays = 2;
  DateTime _selectedDate = DateTime.now();
  late DateTime _endDate;
  final Set<String> _selectedCategories = {};

  // Page 2 - Selection
  bool _isGenerateMode = true;
  String _diySearchQuery = '';
  String _diyCategoryFilter = 'All';
  final Set<int> _selectedDestinations = {};

  // Destinations
  List<DestinationRecord> _records = [];
  List<Destination> _samalDestinations = [];
  bool _isLoadingDestinations = true;

  // MOGA
  bool _isOptimizing = false;
  RouteResult? _partialDayResult;
  ItineraryResult? _partialItineraryResult;
  bool _hasGeneratedResult = false;

  // Animation
  late AnimationController _pulseController;

  static const _allCategories = ['Beach', 'Resort', 'Falls', 'Mountain', 'Island', 'Historical'];

  int get _maxDestinations => _isDayTour ? _numberOfDestinations : (_numberOfDays * _numberOfDestinations);
  int get _tripDays => _isDayTour ? 1 : _numberOfDays;

  @override
  void initState() {
    super.initState();
    _endDate = DateTime.now().add(const Duration(days: 2));
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _loadDestinations();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadDestinations() async {
    try {
      final records = await DestinationService.getAll();
      if (mounted) {
        setState(() {
          _records = records;
          _samalDestinations = records.map((r) => Destination(
            name: r.name,
            location: r.location,
            lat: r.lat,
            lng: r.lng,
            visitHours: r.visitHours,
            category: r.category,
          )).toList();
          _isLoadingDestinations = false;
        });
        _handleInitialSelections();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingDestinations = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load destinations: $e')),
        );
      }
    }
  }

  void _handleInitialSelections() {
    if (widget.package != null) {
      if (widget.package!.toLowerCase().contains('day')) {
        _isDayTour = true;
        _numberOfDestinations = 4;
      } else {
        _isDayTour = false;
        _numberOfDays = 3;
        _numberOfDestinations = 3;
      }
      _isGenerateMode = false;
      // Just an example of pre-selection for packages
      for (int i = 0; i < _samalDestinations.length && _selectedDestinations.length < _maxDestinations; i++) {
        _selectedDestinations.add(i);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goToPage(1);
      });
    } else if (widget.preselectedDestinationName != null) {
      _isDayTour = true;
      _isGenerateMode = false;
      final idx = _samalDestinations.indexWhere((d) => d.name == widget.preselectedDestinationName);
      if (idx != -1) {
        _selectedDestinations.add(idx);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goToPage(1);
      });
    }
  }

  void _goToPage(int page) {
    if (page == 1 && _selectedDestinations.length > _maxDestinations) {
      // Trim if limit changed
      final list = _selectedDestinations.toList();
      _selectedDestinations.clear();
      _selectedDestinations.addAll(list.take(_maxDestinations));
    }
    
    setState(() {
      _currentPage = page;
      _hasGeneratedResult = false;
      _partialDayResult = null;
      _partialItineraryResult = null;
    });
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );

    if (page == 1 && _selectedDestinations.length == _maxDestinations) {
       _runMogaPreview();
    }
  }

  Future<void> _runMogaPreview() async {
    if (_selectedDestinations.length != _maxDestinations || _samalDestinations.isEmpty) return;
    
    setState(() {
      _isOptimizing = true;
      _partialDayResult = null;
      _partialItineraryResult = null;
    });

    // Run MOGA in background-ish
    await Future.delayed(const Duration(milliseconds: 100));

    try {
      final selectedIndices = _selectedDestinations.toList()..sort();
      final dests = selectedIndices.map((i) => _samalDestinations[i]).toList();
      
      final engine = MogaEngine(
        destinations: dests,
        tourHours: 9.0,
        avgSpeedKmh: 30.0,
        populationSize: 50,
        generations: 100,
      );

      if (_isDayTour) {
        final result = engine.optimizeDayTour();
        final mappedOrder = result.stopOrder.map((localIdx) => selectedIndices[localIdx]).toList();
        
        setState(() {
          _partialDayResult = RouteResult(
            stopOrder: mappedOrder,
            totalDistanceKm: result.totalDistanceKm,
            totalTimeHours: result.totalTimeHours,
            legDistances: result.legDistances,
            legTravelMins: result.legTravelMins,
          );
        });
      } else {
        final result = engine.optimizeItinerary(_tripDays);
        final mappedDays = result.days.map((day) {
           final mappedOrder = day.stopOrder.map((localIdx) => selectedIndices[localIdx]).toList();
           return DayPlan(
             dayNumber: day.dayNumber,
             stopOrder: mappedOrder,
             distanceKm: day.distanceKm,
             timeHours: day.timeHours,
             legDistances: day.legDistances,
             legTravelMins: day.legTravelMins,
           );
        }).toList();

        setState(() {
          _partialItineraryResult = ItineraryResult(
             days: mappedDays,
             totalDistanceKm: result.totalDistanceKm,
          );
        });
      }
    } catch (e) {
      debugPrint("MOGA Preview Error: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isOptimizing = false;
          _hasGeneratedResult = true;
        });
      }
    }
  }

  Future<void> _generateItinerary() async {
    setState(() {
      _isOptimizing = true;
      _hasGeneratedResult = false;
      _selectedDestinations.clear();
    });

    await Future.delayed(const Duration(milliseconds: 600));

    List<int> validIndices = [];
    for (int i = 0; i < _records.length; i++) {
      if (_selectedCategories.isEmpty || _selectedCategories.contains(_records[i].category)) {
        validIndices.add(i);
      }
    }

    if (validIndices.isEmpty) {
      validIndices = List.generate(_records.length, (i) => i);
    }

    validIndices.sort((a, b) => _records[b].rating.compareTo(_records[a].rating));
    
    final selectedIndices = validIndices.take(_maxDestinations).toSet();
    
    if (mounted) {
      setState(() {
        _selectedDestinations.addAll(selectedIndices);
      });
      await _runMogaPreview();
    }
  }

  Future<void> _confirmAndNavigate() async {
    if (_selectedDestinations.length != _maxDestinations) return;

    // Fetch user's actual current location
    LatLng startCoord;
    String startName;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (serviceEnabled && permission != LocationPermission.denied && permission != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 4),
        );
        startCoord = LatLng(pos.latitude, pos.longitude);
        startName = 'My Location';
      } else {
        // Babak Wharf (Standard entry port of Samal Island)
        startCoord = const LatLng(7.1260, 125.6880);
        startName = 'Babak Wharf';
      }
    } catch (_) {
      startCoord = const LatLng(7.1260, 125.6880);
      startName = 'Babak Wharf';
    }

    final List<LatLng> waypoints = [startCoord];
    final List<String> waypointNames = [startName];

    int stopNumber = 1;
    if (_isDayTour && _partialDayResult != null) {
      for (var idx in _partialDayResult!.stopOrder) {
        waypoints.add(LatLng(_samalDestinations[idx].lat, _samalDestinations[idx].lng));
        waypointNames.add('Stop $stopNumber: ${_samalDestinations[idx].name}');
        stopNumber++;
      }
    } else if (!_isDayTour && _partialItineraryResult != null) {
      for (var day in _partialItineraryResult!.days) {
        for (var idx in day.stopOrder) {
          final dest = _samalDestinations[idx];
          waypoints.add(LatLng(dest.lat, dest.lng));
          waypointNames.add('Stop $stopNumber: ${dest.name}');
          stopNumber++;
        }
      }
    }

    // Set fallback waypoints immediately so navigation is instant
    AppState.setActiveRoute(
      polyline: waypoints,
      waypoints: waypoints,
      waypointNames: waypointNames,
    );

    // Fetch detailed shortest real-road network from OSRM connecting live location -> stop 1 -> stop 2...
    if (waypoints.length >= 2) {
      RoutingService.getRoute(
        waypoints: waypoints,
        waypointNames: waypointNames,
      ).then((routeData) {
        if (routeData != null && routeData.points.isNotEmpty) {
          AppState.setActiveRoute(
            polyline: routeData.points,
            waypoints: waypoints,
            waypointNames: waypointNames,
            distanceKm: routeData.distanceKm,
            durationMinutes: routeData.durationMinutes,
          );
        }
      });
    }

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PlanResultsPage(
          destinations: _samalDestinations,
          dayResult: _partialDayResult,
          itineraryResult: _partialItineraryResult,
          tripStartDate: _selectedDate,
        ),
      ),
    );
  }

  Future<void> _pickDate(BuildContext context, bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _selectedDate : _endDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: _P.deepNavy,
              onPrimary: Colors.white,
              onSurface: _P.deepNavy,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          _selectedDate = picked;
          if (_endDate.isBefore(_selectedDate)) {
             _endDate = _selectedDate.add(const Duration(days: 1));
          }
        } else {
          _endDate = picked;
        }
      });
    }
  }

  Widget _buildPageIndicator() {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8, left: 16, right: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _currentPage > 0
              ? _Tappable(
                  onTap: () => _goToPage(_currentPage - 1),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: _P.iceBlue, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: _P.deepNavy.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: Icon(Icons.arrow_back_ios_new_rounded, color: _P.deepNavy, size: 18),
                  ),
                )
              : const SizedBox(width: 40),
          Row(
            children: List.generate(2, (index) {
              final isActive = _currentPage == index;
              final isDone = _currentPage > index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                height: 10,
                width: isActive ? 32 : 10,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(50),
                  gradient: isActive || isDone
                      ? LinearGradient(colors: [_P.blue, _P.deepNavy])
                      : null,
                  color: (!isActive && !isDone) ? _P.iceBlue : null,
                ),
              );
            }),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, {String? subtitle}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 6,
              height: 22,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(
                  colors: [_P.blue, _P.deepNavy],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _P.deepNavy,
              ),
            ),
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              subtitle,
              style: TextStyle(
                fontSize: 13,
                color: _P.inkSoft,
              ),
            ),
          ),
        ]
      ],
    );
  }

  // ============== PAGE 1 WIDGETS ==============

  Widget _buildTourTypeToggle() {
    return Row(
      children: [
        Expanded(
          child: _Tappable(
            onTap: () => setState(() => _isDayTour = true),
            child: _buildModeCard(
              title: "Day Escape",
              subtitle: "Single day adventure",
              icon: Icons.wb_sunny_rounded,
              isSelected: _isDayTour,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Tappable(
            onTap: () => setState(() => _isDayTour = false),
            child: _buildModeCard(
              title: "Itinerary Escape",
              subtitle: "Multi-day journey",
              icon: Icons.calendar_month_rounded,
              isSelected: !_isDayTour,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModeCard({required String title, required String subtitle, required IconData icon, required bool isSelected}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isSelected ? null : Colors.white,
        gradient: isSelected ? LinearGradient(
          colors: [_P.deepNavy, _P.navy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ) : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? Colors.transparent : _P.iceBlue,
          width: 1.5,
        ),
        boxShadow: [
          if (isSelected)
            BoxShadow(
              color: _P.deepNavy.withValues(alpha: 0.2),
              blurRadius: 12,
              offset: const Offset(0, 6),
            )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: isSelected ? Colors.white : _P.deepNavy, size: 28),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: isSelected ? Colors.white : _P.deepNavy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: isSelected ? Colors.white70 : _P.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepper(String label, int value, int min, int max, ValueChanged<int> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _P.deepNavy,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _P.iceBlue, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Tappable(
                onTap: value > min ? () => onChanged(value - 1) : null,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: value > min ? _P.iceBlue : Colors.grey[100],
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.remove_rounded, color: value > min ? _P.navy : Colors.grey[400], size: 20),
                ),
              ),
              Container(
                width: 48,
                alignment: Alignment.center,
                child: Text(
                  value.toString(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _P.deepNavy,
                  ),
                ),
              ),
              _Tappable(
                onTap: value < max ? () => onChanged(value + 1) : null,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: value < max ? _P.iceBlue : Colors.grey[100],
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_rounded, color: value < max ? _P.navy : Colors.grey[400], size: 20),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTripDetails() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("Trip Details"),
        const SizedBox(height: 16),
        if (_isDayTour)
          _buildStepper("Number of Destinations", _numberOfDestinations, 1, 10, (val) => setState(() => _numberOfDestinations = val))
        else
          Row(
            children: [
              _buildStepper("Number of Days", _numberOfDays, 2, 14, (val) => setState(() => _numberOfDays = val)),
              const SizedBox(width: 24),
              _buildStepper("Destinations / Day", _numberOfDestinations, 1, 8, (val) => setState(() => _numberOfDestinations = val)),
            ],
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _P.skyBlue.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _P.skyBlue.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, color: _P.blue, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isDayTour
                      ? "$_numberOfDestinations destination${_numberOfDestinations > 1 ? 's' : ''} in a single day"
                      : "$_numberOfDays days · $_numberOfDestinations per day · $_maxDestinations destinations total",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _P.deepNavy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDateSection() {
    String fmtDate(DateTime d) {
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${months[d.month - 1]} ${d.day}, ${d.year}';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("When are you going?"),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _Tappable(
                onTap: () => _pickDate(context, true),
                child: _buildDateChip(
                  label: _isDayTour ? "Tour date" : "Start date",
                  dateStr: fmtDate(_selectedDate),
                ),
              ),
            ),
            if (!_isDayTour) ...[
              const SizedBox(width: 12),
              Expanded(
                child: _Tappable(
                  onTap: () => _pickDate(context, false),
                  child: _buildDateChip(
                    label: "End date",
                    dateStr: fmtDate(_endDate),
                  ),
                ),
              ),
            ]
          ],
        )
      ],
    );
  }

  Widget _buildDateChip({required String label, required String dateStr}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _P.iceBlue, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _P.deepNavy.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_month_rounded, color: _P.blue, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _P.inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                dateStr,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _P.deepNavy,
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: _P.inkSoft, size: 20),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildPreferredCategories() {
    IconData getIcon(String cat) {
      switch (cat) {
        case 'Beach': return Icons.beach_access_rounded;
        case 'Resort': return Icons.villa_rounded;
        case 'Falls': return Icons.water_drop_rounded;
        case 'Mountain': return Icons.landscape_rounded;
        case 'Island': return Icons.sailing_rounded;
        case 'Historical': return Icons.account_balance_rounded;
        default: return Icons.place_rounded;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("Preferred Categories", subtitle: "Select what interests you (optional)"),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _allCategories.map((cat) {
            final isSelected = _selectedCategories.contains(cat);
            return _Tappable(
              onTap: () {
                setState(() {
                  if (isSelected) {
                    _selectedCategories.remove(cat);
                  } else {
                    _selectedCategories.add(cat);
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  gradient: isSelected ? LinearGradient(colors: [_P.blue, _P.deepNavy]) : null,
                  color: isSelected ? null : Colors.white,
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(
                    color: isSelected ? Colors.transparent : _P.iceBlue,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(getIcon(cat), color: isSelected ? Colors.white : _P.navy, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      cat,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : _P.navy,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildNextButton() {
    return _Tappable(
      onTap: () => _goToPage(1),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [_P.blue, _P.deepNavy]),
          borderRadius: BorderRadius.circular(50),
          boxShadow: [
            BoxShadow(
              color: _P.blue.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 6),
            )
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Text(
              "Next — Choose Destinations",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildPage1() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 32,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      colors: [_P.blue, _P.deepNavy],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Route Planner",
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        color: _P.deepNavy,
                        letterSpacing: -0.5,
                      ),
                    ),
                    Text(
                      "Plan your perfect Samal Island escape step by step.",
                      style: TextStyle(
                        fontSize: 13,
                        color: _P.inkSoft,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 32),
            _buildTourTypeToggle(),
            const SizedBox(height: 32),
            _buildTripDetails(),
            const SizedBox(height: 32),
            _buildDateSection(),
            const SizedBox(height: 32),
            _buildPreferredCategories(),
            const SizedBox(height: 48),
            _buildNextButton(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  // ============== PAGE 2 WIDGETS ==============

  Widget _buildGenerateDIYToggle() {
    return Row(
      children: [
        Expanded(
          child: _Tappable(
            onTap: () => setState(() => _isGenerateMode = true),
            child: _buildModeCard(
              title: "Generate",
              subtitle: "AI-powered itinerary",
              icon: Icons.auto_awesome_rounded,
              isSelected: _isGenerateMode,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Tappable(
            onTap: () => setState(() => _isGenerateMode = false),
            child: _buildModeCard(
              title: "DIY",
              subtitle: "Pick your own spots",
              icon: Icons.touch_app_rounded,
              isSelected: !_isGenerateMode,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGenerateModeContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "We'll select the best destinations based on your preferences and optimize the route.",
          style: TextStyle(fontSize: 14, color: _P.inkSoft),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _P.iceBlue, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: _P.deepNavy.withValues(alpha: 0.05),
                blurRadius: 18,
                offset: const Offset(0, 8),
              )
            ],
          ),
          child: Column(
            children: [
              Text(
                "Your Preferences",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _P.deepNavy),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildPrefItem(Icons.place_rounded, "$_maxDestinations Destinations"),
                  if (!_isDayTour) _buildPrefItem(Icons.calendar_today_rounded, "$_numberOfDays Days"),
                  _buildPrefItem(Icons.category_rounded, _selectedCategories.isEmpty ? "All Categories" : "${_selectedCategories.length} Categories"),
                ],
              )
            ],
          ),
        ),
        const SizedBox(height: 32),
        if (!_hasGeneratedResult && !_isOptimizing)
          _Tappable(
            onTap: _generateItinerary,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [_P.blue, _P.deepNavy]),
                borderRadius: BorderRadius.circular(50),
                boxShadow: [
                  BoxShadow(
                    color: _P.blue.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  )
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.auto_fix_high_rounded, color: Colors.white, size: 22),
                  SizedBox(width: 10),
                  Text(
                    "Generate Itinerary",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ],
              ),
            ),
          )
        else if (_isOptimizing)
          Center(
            child: Column(
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  "Optimizing route...",
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _P.deepNavy),
                )
              ],
            ),
          )
        else if (_hasGeneratedResult) ...[
          _buildPartialResultPreview(),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                flex: 1,
                child: _Tappable(
                  onTap: _generateItinerary,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: _P.iceBlue,
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(color: _P.blue.withValues(alpha: 0.3)),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.refresh_rounded, color: _P.blue),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: _Tappable(
                  onTap: _confirmAndNavigate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [_P.blue, _P.deepNavy]),
                      borderRadius: BorderRadius.circular(50),
                      boxShadow: [
                        BoxShadow(
                          color: _P.blue.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        )
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Text(
                          "Confirm & View Results",
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.check_rounded, color: Colors.white, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          )
        ]
      ],
    );
  }

  Widget _buildPrefItem(IconData icon, String text) {
    return Column(
      children: [
        Icon(icon, color: _P.blue, size: 24),
        const SizedBox(height: 6),
        Text(
          text,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _P.deepNavy),
        ),
      ],
    );
  }

  Widget _buildDIYModeContent() {
    List<DestinationRecord> filtered = _records.where((r) {
      final matchesSearch = _diySearchQuery.isEmpty || 
          r.name.toLowerCase().contains(_diySearchQuery.toLowerCase()) ||
          r.location.toLowerCase().contains(_diySearchQuery.toLowerCase());
      final matchesCategory = _diyCategoryFilter == 'All' || r.category == _diyCategoryFilter;
      return matchesSearch && matchesCategory;
    }).toList();
    
    filtered.sort((a, b) => b.rating.compareTo(a.rating));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                decoration: BoxDecoration(
                  color: _P.iceBlue,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: TextField(
                  onChanged: (val) => setState(() => _diySearchQuery = val),
                  decoration: InputDecoration(
                    icon: Icon(Icons.search_rounded, color: _P.inkSoft),
                    hintText: "Search tourist spots...",
                    hintStyle: TextStyle(color: _P.inkSoft, fontSize: 14),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: ['All', ..._allCategories].map((cat) {
              final isSel = _diyCategoryFilter == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _Tappable(
                  onTap: () => setState(() => _diyCategoryFilter = cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: isSel ? LinearGradient(colors: [_P.deepNavy, _P.navy]) : null,
                      color: isSel ? null : Colors.white,
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(
                        color: isSel ? Colors.transparent : _P.iceBlue,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (isSel) const Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
                        if (isSel) const SizedBox(width: 6),
                        if (cat == 'All' && !isSel) Icon(Icons.apps_rounded, color: _P.navy, size: 16),
                        if (cat == 'All' && !isSel) const SizedBox(width: 6),
                        Text(
                          cat,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isSel ? Colors.white : _P.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 24),
        _buildSectionTitle("Best Places in Samal"),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.72,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final rec = filtered[index];
            final globalIdx = _records.indexOf(rec);
            final isSelected = _selectedDestinations.contains(globalIdx);
            
            return _DestinationGridCard(
              record: rec,
              isSelected: isSelected,
              onTap: () {
                setState(() {
                  if (isSelected) {
                    _selectedDestinations.remove(globalIdx);
                    _hasGeneratedResult = false;
                  } else {
                    if (_selectedDestinations.length < _maxDestinations) {
                      _selectedDestinations.add(globalIdx);
                      if (_selectedDestinations.length == _maxDestinations) {
                        _runMogaPreview();
                      }
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Maximum $_maxDestinations destinations reached')),
                      );
                    }
                  }
                });
              },
            );
          },
        ),
        if (_hasGeneratedResult) ...[
          const SizedBox(height: 32),
          _buildPartialResultPreview(),
        ],
        const SizedBox(height: 32),
        _buildConfirmButton(),
      ],
    );
  }

  Widget _buildPartialResultPreview() {
    if (_isDayTour && _partialDayResult == null) return const SizedBox.shrink();
    if (!_isDayTour && _partialItineraryResult == null) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _P.iceBlue, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _P.deepNavy.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [_P.deepNavy, _P.navy]),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Route Preview",
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    Text(
                      "Optimized by MOGA",
                      style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
                    ),
                  ],
                )
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: _isDayTour 
                ? _buildDayPlanPreview(_partialDayResult!.stopOrder, _partialDayResult!.legTravelMins, _partialDayResult!.legDistances)
                : _buildItineraryPreview(),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _P.iceBlue.withValues(alpha: 0.5),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildPreviewSummaryItem(
                  Icons.map_rounded,
                  "${(_isDayTour ? _partialDayResult!.totalDistanceKm : _partialItineraryResult!.totalDistanceKm).toStringAsFixed(1)} km",
                ),
                _buildPreviewSummaryItem(
                  Icons.timer_rounded,
                  "${(_isDayTour ? _partialDayResult!.totalTimeHours : _partialItineraryResult!.days.fold<double>(0, (p, c) => p + c.timeHours)).toStringAsFixed(1)} hr",
                ),
                _buildPreviewSummaryItem(
                  Icons.place_rounded,
                  "$_maxDestinations stops",
                ),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildDayPlanPreview(List<int> stopOrder, List<double> travelMins, List<double> distances, {int startIndex = 0}) {
    return Column(
      children: List.generate(stopOrder.length, (idx) {
        final localIdx = stopOrder[idx];
        final dest = _samalDestinations[localIdx];
        
        return Column(
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [_P.blue, _P.deepNavy]),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    "${startIndex + idx + 1}",
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dest.name,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _P.deepNavy),
                      ),
                      Text(
                        dest.category,
                        style: TextStyle(fontSize: 12, color: _P.inkSoft),
                      )
                    ],
                  ),
                )
              ],
            ),
            if (idx < stopOrder.length - 1)
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 40,
                    alignment: Alignment.center,
                    child: Container(
                      width: 2,
                      color: _P.iceBlue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _P.iceBlue.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${distances[idx].toStringAsFixed(1)} km · ${travelMins[idx].toStringAsFixed(0)} min",
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _P.inkSoft),
                    ),
                  )
                ],
              )
          ],
        );
      }),
    );
  }

  Widget _buildItineraryPreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _partialItineraryResult!.days.map((day) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Day ${day.dayNumber}",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _P.blue),
              ),
              const SizedBox(height: 12),
              _buildDayPlanPreview(day.stopOrder, day.legTravelMins, day.legDistances, startIndex: 0),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPreviewSummaryItem(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _P.navy),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _P.deepNavy),
        )
      ],
    );
  }

  Widget _buildConfirmButton() {
    final isReady = _selectedDestinations.length == _maxDestinations && _hasGeneratedResult;

    return _Tappable(
      onTap: isReady ? _confirmAndNavigate : null,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: isReady ? null : _P.iceBlue,
              gradient: isReady ? LinearGradient(colors: [_P.blue, _P.deepNavy]) : null,
              borderRadius: BorderRadius.circular(50),
              boxShadow: isReady ? [
                BoxShadow(
                  color: _P.blue.withValues(alpha: 0.3 * (0.5 + 0.5 * _pulseController.value)),
                  blurRadius: 12 + 4 * _pulseController.value,
                  offset: const Offset(0, 6),
                )
              ] : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "Confirm & View Results",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: isReady ? Colors.white : _P.inkSoft,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, color: isReady ? Colors.white : _P.inkSoft, size: 20),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPage2() {
    final bool isFull = _selectedDestinations.length == _maxDestinations;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Choose Spots",
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                          color: _P.deepNavy,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: _P.inkSoft, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            "Select exactly $_maxDestinations destinations",
                            style: TextStyle(
                              fontSize: 13,
                              color: _P.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!_isGenerateMode)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isFull ? _P.blue.withValues(alpha: 0.1) : _P.iceBlue,
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(
                        color: isFull ? _P.blue : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (isFull) ...[
                           Icon(Icons.check_circle_rounded, color: _P.blue, size: 14),
                           const SizedBox(width: 4),
                        ],
                        Text(
                          "${_selectedDestinations.length} / $_maxDestinations",
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isFull ? _P.blue : _P.deepNavy,
                          ),
                        ),
                      ],
                    ),
                  )
              ],
            ),
            const SizedBox(height: 24),
            _buildGenerateDIYToggle(),
            const SizedBox(height: 32),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _isGenerateMode ? _buildGenerateModeContent() : _buildDIYModeContent(),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingDestinations) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: CircularProgressIndicator(color: _P.blue)),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            _buildPageIndicator(),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildPage1(),
                  _buildPage2(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============== SUPPORTING WIDGETS ==============

class _Tappable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Tappable({required this.child, required this.onTap});
  @override
  State<_Tappable> createState() => _TappableState();
}

class _TappableState extends State<_Tappable> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final disabled = widget.onTap == null;
    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
      onTapUp: disabled ? null : (_) => setState(() => _pressed = false),
      onTapCancel: disabled ? null : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _DestinationGridCard extends StatelessWidget {
  final DestinationRecord record;
  final bool isSelected;
  final VoidCallback onTap;

  const _DestinationGridCard({
    required this.record,
    required this.isSelected,
    required this.onTap,
  });

  String _getDestinationImageUrl(String name) {
    if (record.primaryImageUrl.isNotEmpty) {
      return record.primaryImageUrl;
    }
    switch (name) {
      case 'Pearl Farm Beach Resort':
        return 'https://images.unsplash.com/photo-1540541338287-41700207dee6?q=80&w=800&auto=format&fit=crop';
      case 'Secdea Beach Resort':
        return 'https://images.unsplash.com/photo-1582610116397-edb318620f90?q=80&w=800&auto=format&fit=crop';
      case 'Paradise Island Park & Beach Resort':
        return 'https://images.unsplash.com/photo-1519046904884-53103b34b206?q=80&w=800&auto=format&fit=crop';
      case 'Isla Reta Beach Resort':
        return 'https://images.unsplash.com/photo-1506929562872-bb421503ef21?q=80&w=800&auto=format&fit=crop';
      case 'Kaputian Beach Park':
        return 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?q=80&w=800&auto=format&fit=crop';
      case 'Costa Marina Beach Resort':
        return 'https://images.unsplash.com/photo-1602002418082-a4443e081dd1?q=80&w=800&auto=format&fit=crop';
      case 'Camp Holiday Resort':
        return 'https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?q=80&w=800&auto=format&fit=crop';
      case 'Hagimit Falls':
        return 'https://images.unsplash.com/photo-1432405972618-c60b024cb8cb?q=80&w=800&auto=format&fit=crop';
      case 'Maxima Aqua Fun':
        return 'https://images.unsplash.com/photo-1534015700256-4c4c81fa79e9?q=80&w=800&auto=format&fit=crop';
      case 'Monfort Bat Sanctuary':
        return 'https://images.unsplash.com/photo-1596704017254-9b121068fb31?q=80&w=800&auto=format&fit=crop';
      case 'Bluejaz Resort':
        return 'https://images.unsplash.com/photo-1583395973279-8dbcc6ec4f8c?q=80&w=800&auto=format&fit=crop';
      case 'Cavanico Il Mare':
        return 'https://images.unsplash.com/photo-1600566753190-17f0baa2a6c3?q=80&w=800&auto=format&fit=crop';
      case 'Chema\'s by the Sea':
        return 'https://images.unsplash.com/photo-1499793983690-e29da59ef1c2?q=80&w=800&auto=format&fit=crop';
      case 'Aundanao Oasis':
        return 'https://images.unsplash.com/photo-1520250497591-112f2f40a3f4?q=80&w=800&auto=format&fit=crop';
      case 'Sanipaan Shoal':
        return 'https://images.unsplash.com/photo-1621644788107-16474b5b47a9?q=80&w=800&auto=format&fit=crop';
      default:
        return 'https://images.unsplash.com/photo-1520250497591-112f2f40a3f4?q=80&w=800&auto=format&fit=crop';
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Tappable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? _P.blue : _P.iceBlue,
            width: isSelected ? 1.8 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected ? _P.blue.withValues(alpha: 0.2) : _P.deepNavy.withValues(alpha: 0.04),
              blurRadius: isSelected ? 12 : 8,
              offset: const Offset(0, 4),
            )
          ],
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: Image.network(
                    _getDestinationImageUrl(record.name),
                    height: 120,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        height: 120,
                        color: _P.iceBlue,
                        child: Icon(Icons.image_not_supported_rounded, color: _P.inkSoft),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _P.deepNavy,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.star_rounded, color: Colors.amber, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            record.rating.toStringAsFixed(1),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _P.inkSoft),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.location_on_rounded, color: _P.inkSoft, size: 11),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              record.location,
                              style: TextStyle(fontSize: 11, color: _P.inkSoft),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      )
                    ],
                  ),
                )
              ],
            ),
            Positioned(
              top: 8,
              right: 8,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isSelected ? _P.blue : Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? _P.blue : Colors.grey.shade300,
                  ),
                ),
                child: isSelected 
                    ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                    : null,
              ),
            )
          ],
        ),
      ),
    );
  }
}
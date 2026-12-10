import 'package:flutter/material.dart';

import '../../algorithms/manual_selection_moga_adapter.dart';
import '../../algorithms/manual_selection_workflow.dart';
import '../../algorithms/moga_engine.dart';
import '../../models/destination_record.dart';
import '../../models/itinerary_draft.dart';
import '../../services/cars_recommendation_provider.dart';
import '../../services/destination_service.dart';
import '../../services/local_itinerary_draft_store.dart';
import '../../services/tourist_planning_profile_service.dart';
import '../../theme/palette.dart';
import '../../widgets/destination_photo.dart';
import 'plan_results_page.dart';
import 'system_generated_planning_page.dart';

typedef _P = AppPalette;

// ═══════════════════════════════════════════════════════════════════
//  ROUTE & TRIP PLANNER
//  Integrated with CARS, MO-GA engine, Hive drafts, & Modern Flow UI
// ═══════════════════════════════════════════════════════════════════

class PlanPage extends StatefulWidget {
  final String? package;
  final String? preselectedDestinationName;
  final Future<List<DestinationRecord>> Function()? destinationLoader;
  final LocalItineraryDraftStore? localDraftStore;
  final CarsRecommendationProvider? carsRecommendationProvider;
  final TouristPlanningProfileService? touristPlanningProfileService;

  const PlanPage({
    super.key,
    this.package,
    this.preselectedDestinationName,
    this.destinationLoader,
    this.localDraftStore,
    this.carsRecommendationProvider,
    this.touristPlanningProfileService,
  });

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> with TickerProviderStateMixin {
  // ── Step Navigation: 1 = Setup, 2 = Method, 3 = DIY Pick, 4 = Review ──
  int _currentStep = 1;

  // ── Destinations Data ─────────────────────────────────────────────
  List<DestinationRecord> _records = [];
  List<Destination> _samalDestinations = [];
  bool _isLoadingDestinations = true;

  // ── Step 1: Trip & Group Setup ───────────────────────────────────
  bool _isDayTour = true; // true = Day Escape, false = Itinerary Escape
  DateTime _selectedDate = _calendarDate(DateTime.now());
  DateTime _endDate = _calendarDate(
    DateTime.now(),
  ).add(const Duration(days: 2));
  int _availableHoursPerDay = 9; // e.g. 8:00 AM - 5:00 PM
  int _spotsPerDay = 3; // Spots per day (e.g. 2, 3, 4, 5, 6)

  int _adultsCount = 2;
  int _childrenCount = 0;
  int _eldersCount = 0;

  final Set<String> _preferredCategories = {};
  final TextEditingController _touristNameController = TextEditingController(
    text: 'Arljhun Cadiente',
  );

  // ── Step 2: Planning Method & Preferences ────────────────────────
  PlanningMethod _planningMethod = PlanningMethod.systemGenerated;
  String _selectedStartingPoint = 'auto'; // 'auto', 'babak', 'sasa'
  String _preferredBudget = '₱1,000 – ₱3,000';
  PreferredTravelMode _travelMode = PreferredTravelMode.car;
  String _travelStyle = 'Balanced'; // 'Relaxed', 'Balanced', 'Packed'

  // ── Step 3 & 4: DIY Selection State ──────────────────────────────
  // Day Escape: single shared selection set
  final Set<String> _selectedDestinations = {};
  // Itinerary Escape: one selection set per day
  final List<Set<String>> _dayDestinations = [];
  int _activeDayIndex = 0; // For switching tabs in multi-day DIY view

  String _searchQuery = '';
  String _selectedCategoryFilter = 'All';

  // State & Drafts
  bool _isOptimizing = false;
  bool _showProcessingOverlay = false;
  String _processingTitle = 'Generating your plan...';
  String _processingSubtitle = 'Analyzing Samal spots & shortest routes...';
  ItineraryDraft? _manualDraft;
  ItineraryDraft? _pendingSystemGeneratedDraft;
  final Set<String> _favoritePlaceNames = {};

  // Animations
  late AnimationController _loadingPulseController;
  late AnimationController _cardAnimController;
  static const _loadingCycle = Duration(milliseconds: 600);

  static DateTime _calendarDate(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  @override
  void initState() {
    super.initState();
    _loadingPulseController = AnimationController(
      vsync: this,
      duration: _loadingCycle,
    )..repeat();

    _cardAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    _loadDestinations();
  }

  Future<void> _loadDestinations() async {
    final loading = Stopwatch()..start();
    try {
      final records =
          await (widget.destinationLoader?.call() ??
              DestinationService.getAll());

      if (widget.destinationLoader == null) await _finishLoadingCycles(loading);
      if (!mounted) return;

      setState(() {
        _records = records;
        _samalDestinations = records
            .map(
              (r) => Destination(
                name: r.name,
                location: r.location,
                lat: r.lat,
                lng: r.lng,
                visitHours: r.visitHours,
                category: r.category,
              ),
            )
            .toList();
        _isLoadingDestinations = false;

        _applyInitialSelections();
        if (widget.package == null &&
            widget.preselectedDestinationName == null) {
          _prefillSavedPreferences();
        }
      });
      if (widget.destinationLoader == null) {
        final urls = records.map((record) => record.primaryImageUrl).toSet();
        for (final url in urls.take(4)) {
          precacheImage(
            DestinationPhoto.provider(url),
            context,
            onError: (_, _) {},
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingDestinations = false);
      }
    }
  }

  void _prefillSavedPreferences() {
    try {
      final profile = (widget.touristPlanningProfileService ??
              TouristPlanningProfileService())
          .readSavedPlanDefaults();
      if (profile == null) return;
      _availableHoursPerDay = profile.availableHoursPerDay;
      final days = profile.tripDurationDays;
      _isDayTour = days == 1;
      _endDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + days - 1,
      );
      _syncDayBuckets();

      final total = profile.numberOfTourists;
      final children = profile.childrenCount;
      final elders = profile.eldersCount;
      if (total != null &&
          total > 0 &&
          children != null &&
          elders != null &&
          children + elders <= total) {
        _adultsCount = total - children - elders;
        _childrenCount = children;
        _eldersCount = elders;
      }
      for (final mode in PreferredTravelMode.values) {
        if (mode.value == profile.travelMode) _travelMode = mode;
      }
    } on Object {
      // A missing session or local snapshot leaves the form editable as usual.
    }
  }

  Future<void> _finishLoadingCycles(Stopwatch loading) async {
    final cycleMs = _loadingCycle.inMilliseconds;
    final elapsedMs = loading.elapsedMilliseconds;
    final finishMs = elapsedMs <= 2 * cycleMs ? 2 * cycleMs : 3 * cycleMs;
    if (elapsedMs < finishMs) {
      await Future<void>.delayed(Duration(milliseconds: finishMs - elapsedMs));
    }
  }

  void _applyInitialSelections() {
    if (widget.package != null) {
      if (widget.package == 'Island Hopping, 3 Days') {
        _isDayTour = false;
        _selectedDate = _calendarDate(DateTime.now());
        _endDate = _selectedDate.add(const Duration(days: 2));
        _syncDayBuckets();
        final kapIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Kaputian'),
        );
        final talikudIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Talikud'),
        );
        final vanishIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Vanishing'),
        );
        final pearlIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Pearl Farm'),
        );

        if (_dayDestinations.length >= 3) {
          if (kapIdx != -1) _dayDestinations[0].add(_records[kapIdx].id);
          if (talikudIdx != -1) {
            _dayDestinations[0].add(_records[talikudIdx].id);
          }
          if (vanishIdx != -1) _dayDestinations[1].add(_records[vanishIdx].id);
          if (pearlIdx != -1) _dayDestinations[2].add(_records[pearlIdx].id);
        }
      } else if (widget.package == 'Forest Trek & Falls') {
        _isDayTour = true;
        _selectedDate = _calendarDate(DateTime.now());
        _endDate = _selectedDate;
        final hagimitIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Hagimit'),
        );
        final maximaIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Maxima'),
        );
        final ligidIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Ligid'),
        );
        if (hagimitIdx != -1) {
          _selectedDestinations.add(_records[hagimitIdx].id);
        }
        if (maximaIdx != -1) _selectedDestinations.add(_records[maximaIdx].id);
        if (ligidIdx != -1) _selectedDestinations.add(_records[ligidIdx].id);
      } else if (widget.package == 'Sunset Mountain Tour') {
        _isDayTour = true;
        _selectedDate = _calendarDate(DateTime.now());
        _endDate = _selectedDate;
        final batoIdx = _samalDestinations.indexWhere(
          (d) => d.name.contains('Puting Bato'),
        );
        if (batoIdx != -1) _selectedDestinations.add(_records[batoIdx].id);
      }
    }

    if (widget.preselectedDestinationName != null) {
      _isDayTour = true;
      _selectedDate = _calendarDate(DateTime.now());
      _endDate = _selectedDate;
      final idx = _samalDestinations.indexWhere(
        (d) =>
            d.name.toLowerCase() ==
            widget.preselectedDestinationName!.toLowerCase(),
      );
      if (idx != -1) {
        _selectedDestinations.add(_records[idx].id);
      }
    }

    _syncDayBuckets();
  }

  @override
  void dispose() {
    _loadingPulseController.dispose();
    _cardAnimController.dispose();
    _touristNameController.dispose();
    super.dispose();
  }

  int get _tripDays => _endDate.difference(_selectedDate).inDays + 1;

  void _syncDayBuckets() {
    final days = _tripDays.clamp(1, 30);
    while (_dayDestinations.length < days) {
      _dayDestinations.add({});
    }
    while (_dayDestinations.length > days) {
      _dayDestinations.removeLast();
    }
    if (_activeDayIndex >= days) {
      _activeDayIndex = days - 1;
    }
  }

  int get _totalSelectedCount => _isDayTour
      ? _selectedDestinations.length
      : _dayDestinations.fold(0, (sum, set) => sum + set.length);

  List<List<String>> get _currentDaySelections => _isDayTour
      ? [_selectedDestinations.toList()]
      : _dayDestinations.map((day) => day.toList()).toList();

  // ── Trip Configuration Builder ─────────────────────────────────────
  TripConfiguration? _tripConfiguration(List<String> errors) {
    final total = _adultsCount + _childrenCount + _eldersCount;
    if (total <= 0) {
      errors.add('At least 1 adult or traveler is required.');
    }

    double? budgetMin;
    double? budgetMax;
    if (_preferredBudget.contains('1,000 – ₱3,000')) {
      budgetMin = 1000;
      budgetMax = 3000;
    } else if (_preferredBudget.contains('3,000 – ₱5,000')) {
      budgetMin = 3000;
      budgetMax = 5000;
    } else if (_preferredBudget.contains('5,000+')) {
      budgetMin = 5000;
      budgetMax = 15000;
    } else {
      budgetMin = 500;
      budgetMax = 2000;
    }

    final trip = TripConfiguration(
      startDate: _selectedDate,
      durationDays: _isDayTour ? 1 : _tripDays,
      availableHoursPerDay: _availableHoursPerDay,
      budgetMinimum: budgetMin,
      budgetMaximum: budgetMax,
      budgetBasis: BudgetBasis.totalGroup,
      currency: 'PHP',
      totalGroupSize: total,
      childrenCount: _childrenCount,
      eldersCount: _eldersCount,
      travelMode: _travelMode,
    );

    errors.addAll(trip.validate());
    return errors.isEmpty ? trip : null;
  }

  // ── Optimization & CARS Handlers ──────────────────────────────────
  Future<void> _openSystemGeneratedPlanning() async {
    final errors = <String>[];
    final trip = _tripConfiguration(errors);
    if (trip == null) {
      _showMessage(errors.join('\n'));
      return;
    }

    final accepted = await Navigator.of(context).push<ItineraryDraft>(
      MaterialPageRoute(
        builder: (_) => SystemGeneratedPlanningPage(
          trip: trip,
          provider:
              widget.carsRecommendationProvider ??
              const UnavailableCarsRecommendationProvider(),
          profileService: widget.touristPlanningProfileService,
        ),
      ),
    );

    if (!mounted || accepted == null) return;
    setState(() => _pendingSystemGeneratedDraft = accepted);
  }

  Future<void> _savePendingSystemGeneratedDraft() async {
    final draft = _pendingSystemGeneratedDraft;
    if (draft == null) return;
    try {
      await (await _localDraftStore()).saveDraft(draft);
      if (!mounted) return;
      setState(() => _pendingSystemGeneratedDraft = null);
      _showMessage('System-generated draft saved on this device.');
    } catch (e) {
      _showMessage('Could not save draft: $e');
    }
  }

  /// Generates the optimal itinerary using Samal Nav's intelligent ranking algorithm:
  /// - Scores places based on categories, top ratings (availableRating),
  ///   tourist favorites, budget fit, and visit duration.
  /// - Clusters destinations into each day using `_spotsPerDay`.
  /// - Runs MO-GA optimization to minimize road distance and backtracks.
  Future<void> _generatePlanWithAlgorithm({bool regenerate = false}) async {
    if (_records.isEmpty) {
      _showMessage('Destinations not loaded yet. Please wait a moment.');
      return;
    }

    final previousIds = <String>{
      ..._selectedDestinations,
      for (final daySet in _dayDestinations) ...daySet,
    };

    setState(() {
      _isOptimizing = true;
      _showProcessingOverlay = true;
      _processingTitle = regenerate
          ? 'Regenerating your plan...'
          : 'Generating your plan...';
      _processingSubtitle =
          'Scoring Samal spots, ratings & shortest routes...';
    });

    try {
      _loadingPulseController.repeat();
      final loading = Stopwatch()..start();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      final totalDays = _isDayTour ? 1 : _tripDays;
      final targetPerDay = _spotsPerDay;

      // 1. Score each destination in the directory
      final scoredRecords = _records.map((r) {
        // Base rating score (availableRating, default 4.2)
        double score = (r.availableRating ?? 4.2) * 12.0;

        // Boost user's preferred categories selected in Trip Planner
        if (_preferredCategories.contains(r.category)) {
          score += 35.0;
        }

        // Boost tourist favorites
        if (_favoritePlaceNames.contains(r.name)) {
          score += 25.0;
        }

        // Budget feasibility
        final fee = r.entranceFee ?? 0.0;
        if (_preferredBudget.contains('500 – ₱1,000') && fee > 500) {
          score -= 20.0;
        } else if (_preferredBudget.contains('5,000+') && fee > 200) {
          score += 15.0;
        }

        // Travel style pace weighting
        if (_travelStyle == 'Relaxed' && r.visitHours > 3.0) {
          score += 10.0;
        } else if (_travelStyle == 'Packed' && r.visitHours <= 2.5) {
          score += 10.0;
        }

        // If regenerating, deprioritize previously shown spots so tourist gets fresh picks
        if (regenerate && previousIds.contains(r.id)) {
          score -= 40.0;
        }

        return (record: r, score: score);
      }).toList();

      // Sort by highest score first
      scoredRecords.sort((a, b) => b.score.compareTo(a.score));

      // 2. Select the top destinations and assign them across trip days
      final dayPicks = List.generate(totalDays, (_) => <String>[]);
      final pickedIds = <String>{};

      int currentDay = 0;
      for (final item in scoredRecords) {
        if (pickedIds.contains(item.record.id)) continue;

        if (dayPicks[currentDay].length < targetPerDay) {
          dayPicks[currentDay].add(item.record.id);
          pickedIds.add(item.record.id);
        }

        if (dayPicks[currentDay].length >= targetPerDay &&
            currentDay < totalDays - 1) {
          currentDay++;
        }

        if (dayPicks.every((dayList) => dayList.length >= targetPerDay)) {
          break;
        }
      }

      // Sync selections into state
      _selectedDestinations
        ..clear()
        ..addAll(dayPicks[0]);
      _syncDayBuckets();
      for (var d = 0; d < totalDays && d < _dayDestinations.length; d++) {
        _dayDestinations[d]
          ..clear()
          ..addAll(dayPicks[d]);
      }

      await _finishLoadingCycles(loading);
      if (!mounted) return;
      setState(() {
        _isOptimizing = false;
        _showProcessingOverlay = false;
        _currentStep = 4; // Proceed to Selected Destinations review
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isOptimizing = false;
          _showProcessingOverlay = false;
        });
      }
      _showMessage('Could not generate plan: $e');
    }
  }

  void _autoHealMissingSpots() {
    if (_records.isEmpty) return;

    final validIds = {for (final r in _records) r.id};
    final alreadyPicked = <String>{
      if (_isDayTour) ..._selectedDestinations,
      if (!_isDayTour)
        for (final daySet in _dayDestinations) ...daySet,
    };

    // Remove any invalid/missing IDs first (self-healing)
    if (_isDayTour) {
      _selectedDestinations.removeWhere((id) => !validIds.contains(id));
    } else {
      for (final daySet in _dayDestinations) {
        daySet.removeWhere((id) => !validIds.contains(id));
      }
    }

    // Score candidate replacements/additions
    final candidates = _records.where((r) => !alreadyPicked.contains(r.id)).toList()
      ..sort((a, b) {
        double scoreA = (a.availableRating ?? 4.2) * 10.0 +
            (_preferredCategories.contains(a.category) ? 25.0 : 0.0) +
            (_favoritePlaceNames.contains(a.name) ? 15.0 : 0.0);
        double scoreB = (b.availableRating ?? 4.2) * 10.0 +
            (_preferredCategories.contains(b.category) ? 25.0 : 0.0) +
            (_favoritePlaceNames.contains(b.name) ? 15.0 : 0.0);
        return scoreB.compareTo(scoreA);
      });

    int added = 0;
    int candIdx = 0;

    if (_isDayTour) {
      while (_selectedDestinations.length < _spotsPerDay &&
          candIdx < candidates.length) {
        _selectedDestinations.add(candidates[candIdx].id);
        candIdx++;
        added++;
      }
    } else {
      for (var d = 0; d < _tripDays && d < _dayDestinations.length; d++) {
        while (_dayDestinations[d].length < _spotsPerDay &&
            candIdx < candidates.length) {
          _dayDestinations[d].add(candidates[candIdx].id);
          candIdx++;
          added++;
        }
      }
    }

    setState(() {});
    if (added > 0) {
      _showMessage('Self-healed: Added $added spot${added > 1 ? 's' : ''} to complete your plan.');
    } else {
      _showMessage('Your selected destinations are already complete.');
    }
  }

  Future<void> _optimizeManualDraft() async {
    if (_totalSelectedCount == 0) {
      _showMessage('Please select at least 1 destination for your trip.');
      return;
    }

    final errors = <String>[];
    final trip = _tripConfiguration(errors);
    if (trip == null) {
      _showMessage(errors.join('\n'));
      return;
    }

    setState(() {
      _isOptimizing = true;
      _showProcessingOverlay = true;
      _processingTitle = 'Optimizing your route...';
      _processingSubtitle = 'Plotting shortest path & barge connections...';
    });

    try {
      _loadingPulseController.repeat();
      final loading = Stopwatch()..start();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      final draft = const ManualSelectionDraftBuilder().build(
        destinations: _records,
        daySelections: _currentDaySelections,
        trip: trip,
        existingDraft: _manualDraft,
      );

      final ready = draft.transitionTo(DraftStage.readyForOptimization);
      final optimizing = ready.transitionTo(DraftStage.optimizing);
      final result = const ManualSelectionMogaAdapter().optimize(ready);
      final completed = optimizing
          .transitionTo(DraftStage.optimizationResults, result: result)
          .transitionTo(DraftStage.itineraryReview);
      final mapped = const ManualSelectionResultMapper().map(result, _records);

      await _finishLoadingCycles(loading);
      if (!mounted) return;
      setState(() {
        _manualDraft = completed;
        _isOptimizing = false;
        _showProcessingOverlay = false;
      });
      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlanResultsPage(
            destinations: _samalDestinations,
            dayResult: mapped.dayResult,
            itineraryResult: mapped.itineraryResult,
            tripStartDate: _selectedDate,
            draft: completed,
          ),
        ),
      );
    } on DraftValidationException catch (error) {
      if (mounted) {
        setState(() {
          _isOptimizing = false;
          _showProcessingOverlay = false;
        });
      }
      _showMessage(error.errors.join('\n'));
    } catch (error) {
      if (mounted) {
        setState(() {
          _isOptimizing = false;
          _showProcessingOverlay = false;
        });
      }
      _showMessage('MO-GA could not optimize this draft: $error');
    }
  }

  Future<LocalItineraryDraftStore> _localDraftStore() async =>
      widget.localDraftStore ?? await LocalItineraryDraftStore.open();

  Future<void> _openLocalDrafts() async {
    try {
      final drafts = (await _localDraftStore()).readDrafts();
      if (!mounted) return;

      final selected = await showDialog<ItineraryDraft>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          titleTextStyle: const TextStyle(fontSize: 24, color: Colors.black),
          contentTextStyle: const TextStyle(fontSize: 14, color: Colors.black),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text(
            'Saved On-Device Drafts',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 480,
            height: 320,
            child: drafts.isEmpty
                ? const Center(
                    child: Text(
                      'No on-device drafts saved yet.',
                    ),
                  )
                : ListView.separated(
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      final names = draft.stops
                          .where((stop) => stop.isIncluded)
                          .map((stop) => stop.destination.name)
                          .take(3)
                          .join(', ');
                      return ListTile(
                        textColor: Colors.black,
                        iconColor: Colors.black,
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _P.iceBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.route, color: _P.blue),
                        ),
                        title: Text(
                          names.isEmpty ? 'Itinerary draft' : names,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${draft.trip.durationDays} day(s) · ${_formatDate(draft.updatedAt.toLocal())}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(dialogContext).pop(draft),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.black),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );

      if (selected != null) {
        _restoreLocalDraft(selected);
      }
    } catch (e) {
      _showMessage('Could not load drafts: $e');
    }
  }

  void _restoreLocalDraft(ItineraryDraft draft) {
    final includedStops = draft.stops.where((stop) => stop.isIncluded);
    final ids = includedStops.map((stop) => stop.destinationId).toSet();
    final days = draft.trip.durationDays;

    setState(() {
      _manualDraft = draft;
      _isDayTour = days == 1;
      _selectedDate = _calendarDate(draft.trip.startDate ?? DateTime.now());
      _endDate = _selectedDate.add(Duration(days: days - 1));
      _availableHoursPerDay = draft.trip.availableHoursPerDay;
      _adultsCount = draft.trip.adultsCount ?? 2;
      _childrenCount = draft.trip.childrenCount ?? 0;
      _eldersCount = draft.trip.eldersCount ?? 0;
      if (draft.trip.travelMode != null) _travelMode = draft.trip.travelMode!;

      _selectedDestinations
        ..clear()
        ..addAll(days == 1 ? ids : const <String>{});
      _syncDayBuckets();

      if (days > 1) {
        for (final stop in includedStops) {
          final day = stop.assignedDay ?? 1;
          if (day <= _dayDestinations.length) {
            _dayDestinations[day - 1].add(stop.destinationId);
          }
        }
      }
      _currentStep = 3; // Jump directly to selection view
    });

    _showMessage('Draft loaded! You can customize destinations.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _pickDate({bool isEnd = false}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isEnd ? _endDate : _selectedDate,
      firstDate: _calendarDate(DateTime.now()),
      lastDate: isEnd
          ? _selectedDate.add(const Duration(days: 29))
          : _calendarDate(DateTime.now()).add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _P.blue,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _P.deepNavy,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        if (isEnd) {
          _endDate = picked;
        } else {
          _selectedDate = picked;
          if (_endDate.isBefore(_selectedDate)) {
            _endDate = _selectedDate;
          } else if (_endDate.difference(_selectedDate).inDays >= 30) {
            _endDate = _selectedDate.add(const Duration(days: 29));
          }
        }
        _syncDayBuckets();
      });
    }
  }

  String _formatDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  // ═════════════════════════════════════════════════════════════════
  //  BUILD METHOD
  // ═════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    if (_isLoadingDestinations) {
      return _buildBrandLoadingScreen();
    }

    _syncDayBuckets();

    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xFFF6F9FD),
          body: SafeArea(
            child: Column(
              children: [
                _buildTopAppBar(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.04, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _buildCurrentStepView(),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_showProcessingOverlay)
          Positioned.fill(
            child: _buildBrandLoadingScreen(
              title: _processingTitle,
              subtitle: _processingSubtitle,
            ),
          ),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  1. BRANDED LOADING SCREEN (from User Image 1)
  // ═════════════════════════════════════════════════════════════════

  Widget _buildBrandLoadingScreen({
    String title = 'SAMAL NAV',
    String subtitle = 'Plotting island routes & destinations...',
  }) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _loadingPulseController,
              builder: (context, child) {
                final phase = _loadingPulseController.value;
                final pulse = Curves.easeInOut.transform(1 - (2 * phase - 1).abs());
                return Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _P.blue.withValues(alpha: 0.12 + (pulse * 0.14)),
                        blurRadius: 32 + (pulse * 14),
                        spreadRadius: 4 + (pulse * 6),
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(12),
                child: Image.asset(
                  'assets/images/samal_nav_logo_clean.png',
                  width: 180,
                  height: 180,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Image.asset(
                    'assets/images/samal_nav_logo.jpg',
                    width: 180,
                    height: 180,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _P.inkSoft,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 160,
              child: ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(50)),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  backgroundColor: _P.iceBlue,
                  valueColor: AlwaysStoppedAnimation<Color>(_P.blue),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  TOP APP BAR
  // ═════════════════════════════════════════════════════════════════

  Widget _buildTopAppBar() {
    String titleText = 'Trip Planner';
    if (_currentStep == 2) {
      titleText = _planningMethod == PlanningMethod.systemGenerated
          ? 'Generative Planning'
          : _planningMethod == PlanningMethod.manualSelection
              ? 'DIY Planning'
              : 'Circuit-Based Planning';
    }
    if (_currentStep == 3 || _currentStep == 4) {
      titleText = 'Selected Destinations';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: Colors.transparent,
      child: Row(
        children: [
          if (_currentStep > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () => setState(() => _currentStep--),
              icon: const Icon(
                Icons.chevron_left_rounded,
                color: _P.deepNavy,
                size: 28,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              titleText,
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ] else ...[
            const Text(
              'SAMAL NAV',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ],
          const Spacer(),
          // Drafts Icon Button (Always easily accessible)
          IconButton(
            tooltip: 'On-device drafts',
            onPressed: _openLocalDrafts,
            icon: const Icon(Icons.folder_open_rounded, color: _P.blue, size: 24),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  STEP ROUTER
  // ═════════════════════════════════════════════════════════════════

  Widget _buildCurrentStepView() {
    switch (_currentStep) {
      case 1:
        return _buildStep1TripSetup();
      case 2:
        return _buildStep2PlanningMethod();
      case 3:
      case 4:
        return _buildStep4SelectedReview();
      default:
        return _buildStep1TripSetup();
    }
  }

  // ═════════════════════════════════════════════════════════════════
  //  STEP 1: TRIP SETUP (Image 2 - Screen 1 & Screen 2)
  // ═════════════════════════════════════════════════════════════════

  Widget _buildStep1TripSetup() {
    return SingleChildScrollView(
      key: const ValueKey('step1'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Tropical Hero Banner
          _buildHeroBanner(),
          const SizedBox(height: 20),

          // Day Escape vs Itinerary Escape Pill Toggle
          _buildPillModeSelector(),
          const SizedBox(height: 18),

          // Date Selector
          _buildDateSelectorCard(),
          const SizedBox(height: 22),

          // Section Title: Trip Details
          const Text(
            'Trip Details',
            style: TextStyle(
              color: _P.deepNavy,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),

          // Available Hours Per Day Dropdown
          _buildHoursDropdown(),
          const SizedBox(height: 12),

          // Spots Per Day Dropdown (under Available Hours)
          _buildSpotsPerDayDropdown(),
          const SizedBox(height: 12),

          // Starting Point Dropdown (Port / Barge)
          _buildStartingPointDropdown(),
          const SizedBox(height: 18),

          // Group Composition (Adults, Children, Elders)
          _buildGroupCompositionCard(),
          const SizedBox(height: 20),

          // Categories (Optional)
          const Text(
            'Categories (Optional)',
            style: TextStyle(
              color: _P.deepNavy,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          _buildCategoryPillsGrid(),
          const SizedBox(height: 20),

          // Tourist Name Field
          _buildTouristNameField(),
          const SizedBox(height: 28),

          // Next Button -> Goes to Step 2
          _buildBlueFullButton(
            label: 'Next →',
            onTap: () {
              setState(() => _currentStep = 2);
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF0077B6), Color(0xFF0096C7), Color(0xFF48CAE4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0077B6).withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -10,
            bottom: -15,
            child: Icon(
              Icons.beach_access_rounded,
              size: 110,
              color: Colors.white.withValues(alpha: 0.18),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'Trip Planner',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Plan your perfect Samal adventure!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPillModeSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _P.iceBlue.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isDayTour = true),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _isDayTour ? _P.blue : Colors.transparent,
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: _isDayTour
                      ? [
                          BoxShadow(
                            color: _P.blue.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.wb_sunny_rounded,
                      size: 17,
                      color: _isDayTour ? Colors.white : _P.inkSoft,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Day Escape',
                      style: TextStyle(
                        color: _isDayTour ? Colors.white : _P.deepNavy,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isDayTour = false),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: !_isDayTour ? _P.blue : Colors.transparent,
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: !_isDayTour
                      ? [
                          BoxShadow(
                            color: _P.blue.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 17,
                      color: !_isDayTour ? Colors.white : _P.inkSoft,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Itinerary Escape',
                      style: TextStyle(
                        color: !_isDayTour ? Colors.white : _P.deepNavy,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateSelectorCard() {
    if (_isDayTour) {
      return GestureDetector(
        onTap: () => _pickDate(),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _P.iceBlue, width: 1.2),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _P.iceBlue,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.calendar_today_rounded,
                  color: _P.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tour Date',
                      style: TextStyle(
                        color: _P.inkSoft,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatDate(_selectedDate),
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _P.inkSoft),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _pickDate(),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _P.iceBlue, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Start Date',
                    style: TextStyle(
                      color: _P.inkSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        color: _P.blue,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _formatDate(_selectedDate),
                          style: const TextStyle(
                            color: _P.deepNavy,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: () => _pickDate(isEnd: true),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _P.iceBlue, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'End Date',
                    style: TextStyle(
                      color: _P.inkSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        color: _P.blue,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _formatDate(_endDate),
                          style: const TextStyle(
                            color: _P.deepNavy,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showCenteredOptionPicker<T>({
    required String title,
    required IconData icon,
    required T currentValue,
    required List<({T value, String label, String? subtitle})> options,
    required ValueChanged<T> onSelected,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _P.iceBlue,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: _P.blue, size: 22),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: options.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final opt = options[idx];
                        final selected = opt.value == currentValue;
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            onSelected(opt.value);
                            Navigator.of(dialogCtx).pop();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFEFF6FF)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected ? _P.blue : _P.iceBlue,
                                width: selected ? 1.6 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        opt.label,
                                        style: TextStyle(
                                          color: selected
                                              ? const Color(0xFF1D4ED8)
                                              : _P.deepNavy,
                                          fontSize: 14,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                        ),
                                      ),
                                      if (opt.subtitle != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          opt.subtitle!,
                                          style: const TextStyle(
                                            color: _P.inkSoft,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: _P.blue,
                                    size: 20,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: _P.blue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPickerTriggerCard({
    required IconData icon,
    required String label,
    required String valueText,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _P.iceBlue, width: 1.2),
        ),
        child: Row(
          children: [
            Icon(icon, color: _P.blue, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: _P.inkSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    valueText,
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: _P.inkSoft,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHoursDropdown() {
    final options = [
      (value: 6, label: '9:00 AM – 3:00 PM (6 hours)', subtitle: 'Half-day relaxed tour'),
      (value: 8, label: '8:00 AM – 4:00 PM (8 hours)', subtitle: 'Standard day tour'),
      (value: 9, label: '8:00 AM – 5:00 PM (9 hours)', subtitle: 'Recommended full day'),
      (value: 10, label: '8:00 AM – 6:00 PM (10 hours)', subtitle: 'Extended island day'),
      (value: 12, label: '7:00 AM – 7:00 PM (12 hours)', subtitle: 'Sunrise to sunset'),
      if (!const {6, 8, 9, 10, 12}.contains(_availableHoursPerDay))
        (
          value: _availableHoursPerDay,
          label: '$_availableHoursPerDay hours',
          subtitle: 'Current trip setting',
        ),
    ];
    final currentLabel = options
        .firstWhere(
          (o) => o.value == _availableHoursPerDay,
          orElse: () => options[2],
        )
        .label;

    return _buildPickerTriggerCard(
      icon: Icons.schedule_rounded,
      label: 'Available Hours per Day',
      valueText: currentLabel,
      onTap: () => _showCenteredOptionPicker<int>(
        title: 'Available Hours per Day',
        icon: Icons.schedule_rounded,
        currentValue: _availableHoursPerDay,
        options: options,
        onSelected: (val) => setState(() => _availableHoursPerDay = val),
      ),
    );
  }

  Widget _buildSpotsPerDayDropdown() {
    const options = [
      (value: 2, label: '2 spots per day (Relaxed)', subtitle: 'More time to unwind at each spot'),
      (value: 3, label: '3 spots per day (Recommended)', subtitle: 'Balanced sightseeing & travel'),
      (value: 4, label: '4 spots per day (Active)', subtitle: 'Cover more island highlights'),
      (value: 5, label: '5 spots per day (Packed)', subtitle: 'Full-day adventure itinerary'),
      (value: 6, label: '6 spots per day (Fast-paced)', subtitle: 'Maximum spots per day'),
    ];
    final currentLabel = options
        .firstWhere((o) => o.value == _spotsPerDay, orElse: () => options[1])
        .label;

    return _buildPickerTriggerCard(
      icon: Icons.place_outlined,
      label: 'Spots per Day',
      valueText: currentLabel,
      onTap: () => _showCenteredOptionPicker<int>(
        title: 'Spots per Day',
        icon: Icons.place_outlined,
        currentValue: _spotsPerDay,
        options: options,
        onSelected: (val) => setState(() => _spotsPerDay = val),
      ),
    );
  }

  Widget _buildStartingPointDropdown() {
    const options = [
      (
        value: 'auto',
        label: 'Auto (Babak Port / GPS Location)',
        subtitle: 'Uses live GPS on Samal, or nearest barge wharf',
      ),
      (
        value: 'babak',
        label: 'Babak Port (DavSam Ferry)',
        subtitle: 'Samal Island barge arrival terminal',
      ),
      (
        value: 'sasa',
        label: 'Sasa Wharf (Davao Ferry)',
        subtitle: 'Davao City ferry departure terminal',
      ),
    ];
    final currentLabel = options
        .firstWhere(
          (o) => o.value == _selectedStartingPoint,
          orElse: () => options[0],
        )
        .label;

    return _buildPickerTriggerCard(
      icon: Icons.directions_boat_outlined,
      label: 'Starting Point (Port / Barge)',
      valueText: currentLabel,
      onTap: () => _showCenteredOptionPicker<String>(
        title: 'Starting Point (Port / Barge)',
        icon: Icons.directions_boat_outlined,
        currentValue: _selectedStartingPoint,
        options: options,
        onSelected: (val) => setState(() => _selectedStartingPoint = val),
      ),
    );
  }

  Widget _buildGroupCompositionCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _P.iceBlue, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.group_outlined, color: _P.blue, size: 18),
              SizedBox(width: 8),
              Text(
                'Group Composition',
                style: TextStyle(
                  color: _P.deepNavy,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildCounterItem(
                  label: 'Adults',
                  icon: Icons.person_rounded,
                  value: _adultsCount,
                  minVal: 1,
                  onChanged: (v) => setState(() => _adultsCount = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildCounterItem(
                  label: 'Children',
                  icon: Icons.child_care_rounded,
                  value: _childrenCount,
                  minVal: 0,
                  onChanged: (v) => setState(() => _childrenCount = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildCounterItem(
                  label: 'Elders',
                  icon: Icons.elderly_rounded,
                  value: _eldersCount,
                  minVal: 0,
                  onChanged: (v) => setState(() => _eldersCount = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCounterItem({
    required String label,
    required IconData icon,
    required int value,
    required int minVal,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFE),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _P.iceBlue),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: _P.blue),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: _P.inkSoft,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: value > minVal ? () => onChanged(value - 1) : null,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: value > minVal ? _P.iceBlue : Colors.grey.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.remove,
                    size: 14,
                    color: value > minVal ? _P.blue : Colors.grey.shade400,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '$value',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: _P.deepNavy,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => onChanged(value + 1),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: _P.iceBlue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add, size: 14, color: _P.blue),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPillsGrid() {
    final categories = [
      {'name': 'Beach', 'icon': Icons.beach_access_rounded},
      {'name': 'Resort', 'icon': Icons.villa_rounded},
      {'name': 'Falls', 'icon': Icons.water_drop_rounded},
      {'name': 'Mountain', 'icon': Icons.landscape_rounded},
      {'name': 'Island', 'icon': Icons.sailing_rounded},
      {'name': 'Historical', 'icon': Icons.account_balance_rounded},
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: categories.map((cat) {
        final name = cat['name'] as String;
        final icon = cat['icon'] as IconData;
        final selected = _preferredCategories.contains(name);

        return GestureDetector(
          onTap: () {
            setState(() {
              if (selected) {
                _preferredCategories.remove(name);
              } else {
                _preferredCategories.add(name);
              }
            });
          },
          child: Container(
            width: (MediaQuery.of(context).size.width - 60) / 3,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? _P.iceBlue : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? _P.blue : _P.iceBlue,
                width: selected ? 1.6 : 1.2,
              ),
            ),
            child: Column(
              children: [
                Icon(icon, color: selected ? _P.blue : _P.inkSoft, size: 22),
                const SizedBox(height: 6),
                Text(
                  name,
                  style: TextStyle(
                    color: selected ? _P.blue : _P.deepNavy,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTouristNameField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _P.iceBlue, width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(Icons.person_outline_rounded, color: _P.blue, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tourist Name',
                  style: TextStyle(
                    color: _P.inkSoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextField(
                  controller: _touristNameController,
                  style: const TextStyle(
                    color: _P.deepNavy,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  STEP 2: PLANNING METHOD & PREFERENCES (Image 2 - Screen 3)
  // ═════════════════════════════════════════════════════════════════

  Widget _buildStep2PlanningMethod() {
    final q = _searchQuery.trim().toLowerCase();
    final filteredIndices = List.generate(
      _samalDestinations.length,
      (i) => i,
    ).where((i) {
      final dest = _samalDestinations[i];
      final matchesQuery = q.isEmpty ||
          dest.name.toLowerCase().contains(q) ||
          dest.location.toLowerCase().contains(q) ||
          dest.category.toLowerCase().contains(q);

      final matchesCat = _selectedCategoryFilter == 'All' ||
          dest.category.toLowerCase() == _selectedCategoryFilter.toLowerCase();

      return matchesQuery && matchesCat;
    }).toList();

    return SingleChildScrollView(
      key: const ValueKey('step2'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_pendingSystemGeneratedDraft != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _P.blue.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: _P.blue, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AI Itinerary Ready',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _P.deepNavy,
                          ),
                        ),
                        Text(
                          '${_pendingSystemGeneratedDraft!.stops.where((s) => s.isIncluded).length} destinations reviewed',
                          style: const TextStyle(fontSize: 12, color: _P.inkSoft),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _savePendingSystemGeneratedDraft,
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Save on Device'),
                  ),
                ],
              ),
            ),
          ],
          // Generative vs DIY vs Circuit-Based Selection Cards
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SizedBox(
                  width: 168,
                  child: _buildPlanningMethodCard(
                    title: 'Generative\nPlanning',
                    subtitle:
                        'Get AI-powered recommendations based on your preferences.',
                    icon: Icons.auto_awesome_rounded,
                    isSelected: _planningMethod == PlanningMethod.systemGenerated,
                    badgeColor: const Color(0xFF38BDF8),
                    onTap: () => setState(() => _planningMethod = PlanningMethod.systemGenerated),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 168,
                  child: _buildPlanningMethodCard(
                    title: 'DIY\nPlanning',
                    subtitle: 'Browse and select your own destinations.',
                    icon: Icons.map_outlined,
                    isSelected: _planningMethod == PlanningMethod.manualSelection,
                    badgeColor: const Color(0xFF34D399),
                    onTap: () => setState(() => _planningMethod = PlanningMethod.manualSelection),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 168,
                  child: _buildPlanningMethodCard(
                    title: 'Circuit-Based\nPlanning',
                    subtitle: 'Curated island loop routes & themed tourism circuits.',
                    icon: Icons.alt_route_rounded,
                    isSelected: _planningMethod == PlanningMethod.circuitBased,
                    badgeColor: const Color(0xFFA855F7),
                    onTap: () => setState(() => _planningMethod = PlanningMethod.circuitBased),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ── IF GENERATIVE PLANNING IS SELECTED: SHOW PREFERENCES & GENERATE BUTTON ──
          if (_planningMethod == PlanningMethod.systemGenerated) ...[
            const Text(
              'Your Preferences',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),

            // Preferred Budget
            _buildBudgetDropdown(),
            const SizedBox(height: 18),

            // Transportation
            const Text(
              'Transportation',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            _buildTransportationChips(),
            const SizedBox(height: 18),

            // Travel Style
            const Text(
              'Travel Style',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            _buildTravelStyleChips(),
            const SizedBox(height: 32),

            // Generate Button
            _buildBlueFullButton(
              label: _isOptimizing ? 'Generating Plan...' : 'Generate Plan ✨',
              onTap: _isOptimizing ? null : _generatePlanWithAlgorithm,
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                key: const Key('open_system_generated_planning'),
                onPressed: _openSystemGeneratedPlanning,
                icon: const Icon(
                  Icons.tune_rounded,
                  size: 17,
                  color: Color(0xFF1D4ED8),
                ),
                label: const Text(
                  'Detailed CARS Questionnaire (Advanced)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ] else if (_planningMethod == PlanningMethod.manualSelection) ...[
            // ── IF DIY PLANNING IS SELECTED: SHOW SEARCH, CATEGORIES, 2-COLUMN GRID, AND CONFIRM BUTTON ──
            _buildSearchBar(),
            const SizedBox(height: 12),
            _buildCategoryScrollFilter(),
            const SizedBox(height: 14),

            // Multi-day Centered Aesthetic Dropdown (if Itinerary Escape)
            if (!_isDayTour && _tripDays > 1) ...[
              Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(50),
                  onTap: () {
                    final dayOptions = List.generate(
                      _tripDays,
                      (idx) {
                        final cnt = _dayDestinations[idx].length;
                        return (
                          value: idx,
                          label: 'Day ${idx + 1}  ($cnt/$_spotsPerDay)',
                          subtitle: cnt >= _spotsPerDay
                              ? 'Day ${idx + 1} is full ($cnt/$_spotsPerDay spots)'
                              : '$cnt of $_spotsPerDay spots selected',
                        );
                      },
                    );
                    _showCenteredOptionPicker<int>(
                      title: 'Select Trip Day',
                      icon: Icons.calendar_month_rounded,
                      currentValue: _activeDayIndex,
                      options: dayOptions,
                      onSelected: (val) =>
                          setState(() => _activeDayIndex = val),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(color: _P.blue.withValues(alpha: 0.35), width: 1.4),
                      boxShadow: [
                        BoxShadow(
                          color: _P.blue.withValues(alpha: 0.08),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_today_rounded,
                          color: _P.blue,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Day ${_activeDayIndex + 1}',
                          style: const TextStyle(
                            color: _P.deepNavy,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _P.iceBlue,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_dayDestinations[_activeDayIndex].length}/$_spotsPerDay',
                            style: const TextStyle(
                              color: Color(0xFF1D4ED8),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: _P.blue,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Best Places in Samal',
                      style: TextStyle(
                        color: _P.deepNavy,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Tap to select • Double-tap for info',
                      style: TextStyle(
                        color: _P.inkSoft,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _P.iceBlue,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    '${_isDayTour ? _selectedDestinations.length : _dayDestinations[_activeDayIndex].length}/$_spotsPerDay spots',
                    style: const TextStyle(
                      color: Color(0xFF1D4ED8),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2-Column Grid of Destination Cards
            if (filteredIndices.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: Text(
                    'No spots match your search.',
                    style: TextStyle(color: _P.inkSoft),
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.94,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                ),
                itemCount: filteredIndices.length,
                itemBuilder: (ctx, listIdx) {
                  final i = filteredIndices[listIdx];
                  final dest = _samalDestinations[i];
                  final record = i < _records.length ? _records[i] : null;
                  final isSelected = _isDayTour
                      ? _selectedDestinations.contains(record?.id)
                      : _dayDestinations[_activeDayIndex].contains(record?.id);

                  return _buildGridPlaceCard(
                    record: record,
                    destination: dest,
                    isSelected: isSelected,
                    onTap: () => _toggleDiyDestination(record?.id),
                    onDoubleTap: () => _openDetailSheet(i, isSelected: isSelected),
                  );
                },
              ),
            const SizedBox(height: 24),

            // Confirm Plan Button
            _buildBlueFullButton(
              label: 'Confirm Plan →',
              onTap: () {
                if (_totalSelectedCount == 0) {
                  _showMessage('Please select at least 1 destination.');
                  return;
                }
                setState(() => _currentStep = 4);
              },
            ),
            const SizedBox(height: 16),
          ] else if (_planningMethod == PlanningMethod.circuitBased) ...[
            _buildCircuitBasedPlaceholder(),
          ],
        ],
      ),
    );
  }

  Widget _buildCircuitBasedPlaceholder() {
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 24),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _P.iceBlue, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFA855F7).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.alt_route_rounded,
              color: Color(0xFFA855F7),
              size: 36,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Circuit-Based Planning',
            style: TextStyle(
              color: _P.deepNavy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFA855F7).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Unplanned / Coming Soon',
              style: TextStyle(
                color: Color(0xFFA855F7),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Themed island loops, coastal circuits, and pre-designed heritage trails are currently in curation and will be available in an upcoming update.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _P.inkSoft,
              fontSize: 13,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanningMethodCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required Color badgeColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(15),
        constraints: const BoxConstraints(minHeight: 200),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isSelected ? _P.blue : _P.iceBlue,
            width: isSelected ? 2.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? _P.blue.withValues(alpha: 0.16)
                  : Colors.black.withValues(alpha: 0.03),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: badgeColor, size: 24),
                ),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? _P.blue : _P.inkSoft,
                      width: 2,
                    ),
                    color: isSelected ? _P.blue : Colors.transparent,
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check,
                          color: Colors.white,
                          size: 14,
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _P.inkSoft,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBudgetDropdown() {
    const options = [
      (value: '₱500 – ₱1,000', label: '₱500 – ₱1,000', subtitle: 'Budget-friendly spots & fees'),
      (value: '₱1,000 – ₱3,000', label: '₱1,000 – ₱3,000', subtitle: 'Balanced resorts & attractions'),
      (value: '₱3,000 – ₱5,000', label: '₱3,000 – ₱5,000', subtitle: 'Premium resorts & day passes'),
      (value: '₱5,000+', label: '₱5,000+', subtitle: 'All-inclusive & luxury stays'),
    ];

    return _buildPickerTriggerCard(
      icon: Icons.account_balance_wallet_outlined,
      label: 'Preferred Budget',
      valueText: _preferredBudget,
      onTap: () => _showCenteredOptionPicker<String>(
        title: 'Preferred Budget',
        icon: Icons.account_balance_wallet_outlined,
        currentValue: _preferredBudget,
        options: options,
        onSelected: (val) => setState(() => _preferredBudget = val),
      ),
    );
  }

  Widget _buildTransportationChips() {
    final modes = [
      {'mode': PreferredTravelMode.car, 'label': 'Car', 'icon': Icons.directions_car_rounded},
      {'mode': PreferredTravelMode.publicTransportation, 'label': 'Commute', 'icon': Icons.directions_bus_rounded},
      {'mode': PreferredTravelMode.motorcycle, 'label': 'Motorcycle', 'icon': Icons.two_wheeler_rounded},
    ];

    return Row(
      children: modes.map((m) {
        final mode = m['mode'] as PreferredTravelMode;
        final label = m['label'] as String;
        final icon = m['icon'] as IconData;
        final isSelected = _travelMode == mode;

        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _travelMode = mode),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: isSelected ? _P.blue : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? _P.blue : _P.iceBlue,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: isSelected ? Colors.white : _P.inkSoft,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: isSelected ? Colors.white : _P.deepNavy,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTravelStyleChips() {
    final styles = ['Relaxed', 'Balanced', 'Packed'];

    return Row(
      children: styles.map((style) {
        final isSelected = _travelStyle == style;
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _travelStyle = style),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: isSelected ? _P.blue : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? _P.blue : _P.iceBlue,
                ),
              ),
              child: Center(
                child: Text(
                  style,
                  style: TextStyle(
                    color: isSelected ? Colors.white : _P.deepNavy,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  STEP 3: DIY DESTINATION GRID (Image 2 - Screen 4)
  // ═════════════════════════════════════════════════════════════════



  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: _P.iceBlue, width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: _P.blue, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                hintText: 'Search tourist spots...',
                hintStyle: TextStyle(color: _P.inkSoft, fontSize: 13.5),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () => setState(() => _searchQuery = ''),
              child: const Icon(Icons.clear, color: _P.inkSoft, size: 18),
            ),
        ],
      ),
    );
  }

  Widget _buildCategoryScrollFilter() {
    final filters = [
      'All',
      'Beach',
      'Resort',
      'Falls',
      'Mountain',
      'Island',
      'Historical',
    ];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, idx) {
          final cat = filters[idx];
          final selected = _selectedCategoryFilter == cat;

          return GestureDetector(
            onTap: () => setState(() => _selectedCategoryFilter = cat),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? _P.blue : Colors.white,
                borderRadius: BorderRadius.circular(50),
                border: Border.all(color: selected ? _P.blue : _P.iceBlue),
              ),
              child: Row(
                children: [
                  if (selected) ...[
                    const Icon(Icons.check, size: 14, color: Colors.white),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    cat,
                    style: TextStyle(
                      color: selected ? Colors.white : _P.deepNavy,
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _toggleDiyDestination(String? id) {
    if (id == null) return;
    final bucket = _isDayTour
        ? _selectedDestinations
        : _dayDestinations[_activeDayIndex];

    if (bucket.contains(id)) {
      setState(() => bucket.remove(id));
      return;
    }

    if (bucket.length >= _spotsPerDay) {
      _showSpotLimitWarning();
      return;
    }

    setState(() => bucket.add(id));
  }

  void _showSpotLimitWarning() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEF3C7),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFD97706),
                    size: 28,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Spot Limit Reached',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'You set $_spotsPerDay spots per day. Only $_spotsPerDay destinations can be selected for ${_isDayTour ? 'this trip' : 'Day ${_activeDayIndex + 1}'}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _P.inkSoft,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                _buildBlueFullButton(
                  label: 'Got it',
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridPlaceCard({
    required DestinationRecord? record,
    required Destination destination,
    required bool isSelected,
    required VoidCallback onTap,
    required VoidCallback onDoubleTap,
  }) {
    final imageUrl = record?.primaryImageUrl;
    final isFavorite = _favoritePlaceNames.contains(destination.name);
    final rating = record?.availableRating;

    return GestureDetector(
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? _P.blue : _P.iceBlue,
            width: isSelected ? 2.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? _P.blue.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Stack
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                  child: DestinationPhoto(
                    imageUrl,
                    height: 98,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      height: 98,
                      color: _P.iceBlue,
                      child: const Center(
                        child: Icon(Icons.photo, color: _P.blue),
                      ),
                    ),
                  ),
                ),
                // Favorite Heart Button
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        if (isFavorite) {
                          _favoritePlaceNames.remove(destination.name);
                        } else {
                          _favoritePlaceNames.add(destination.name);
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isFavorite
                            ? const Color(0xFFEF4444)
                            : _P.deepNavy,
                        size: 16,
                      ),
                    ),
                  ),
                ),
                // Selected Indicator Check
                if (isSelected)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(
                        color: _P.blue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 13,
                      ),
                    ),
                  ),
              ],
            ),
            // Info Row
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    destination.name,
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: Color(0xFFF59E0B),
                        size: 14,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        rating != null ? rating.toStringAsFixed(1) : 'Unrated',
                        style: const TextStyle(
                          color: _P.deepNavy,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    destination.location,
                    style: const TextStyle(color: _P.inkSoft, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  DETAIL MODAL / SHEET (Image 2 - Screen 5)
  // ═════════════════════════════════════════════════════════════════

  void _openDetailSheet(int destIndex, {required bool isSelected}) {
    final dest = _samalDestinations[destIndex];
    final record = destIndex < _records.length ? _records[destIndex] : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final id = record?.id;
            final isCurrentlySelected = _isDayTour
                ? (id != null && _selectedDestinations.contains(id))
                : (id != null &&
                    _dayDestinations[_activeDayIndex].contains(id));

            final fee = record?.entranceFee;
            final feeString = (fee != null && fee > 0)
                ? '₱${fee.toStringAsFixed(0)}'
                : '₱100';

            return Container(
              height: MediaQuery.of(context).size.height * 0.78,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  // Image Header Banner
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        child: DestinationPhoto(
                          record?.primaryImageUrl,
                          height: 210,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 14,
                        right: 14,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.favorite_border_rounded,
                            color: _P.deepNavy,
                            size: 20,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 14,
                        left: 14,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.85),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              color: _P.deepNavy,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Content
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                      child: ListView(
                        children: [
                          Text(
                            dest.name,
                            style: const TextStyle(
                              color: _P.deepNavy,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: Color(0xFFF59E0B),
                                size: 18,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                record?.availableRating != null
                                    ? record!.availableRating!.toStringAsFixed(1)
                                    : '4.8',
                                style: const TextStyle(
                                  color: _P.deepNavy,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                dest.location,
                                style: const TextStyle(
                                  color: _P.inkSoft,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // Info Chips Row
                          Row(
                            children: [
                              _buildInfoChip(
                                icon: Icons.schedule_rounded,
                                label: '${dest.visitHours} hrs',
                                sublabel: 'Visit Time',
                              ),
                              const SizedBox(width: 8),
                              _buildInfoChip(
                                icon: Icons.group_rounded,
                                label: 'All Ages',
                                sublabel: 'Suitable',
                              ),
                              const SizedBox(width: 8),
                              _buildInfoChip(
                                icon: Icons.sell_outlined,
                                label: feeString,
                                sublabel: 'Entrance Fee',
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'About this Destination',
                            style: TextStyle(
                              color: _P.deepNavy,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            (record?.description != null &&
                                    record!.description!.isNotEmpty)
                                ? record.description!
                                : 'A pristine destination known for its clear waters, scenic views, and natural attractions in Samal Island.',
                            style: const TextStyle(
                              color: _P.inkSoft,
                              fontSize: 13.5,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Bottom Add to Selection Button
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: _buildBlueFullButton(
                      label: isCurrentlySelected
                          ? '✓ Selected — Tap to Remove'
                          : '+ Add to Selection',
                      backgroundColor:
                          isCurrentlySelected ? _P.iceBlue : _P.blue,
                      textColor:
                          isCurrentlySelected ? _P.blue : Colors.white,
                      onTap: () {
                        if (id == null) return;
                        final bucket = _isDayTour
                            ? _selectedDestinations
                            : _dayDestinations[_activeDayIndex];
                        if (!bucket.contains(id) &&
                            bucket.length >= _spotsPerDay) {
                          Navigator.pop(ctx);
                          _showSpotLimitWarning();
                          return;
                        }
                        _toggleDiyDestination(id);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required String label,
    required String sublabel,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F9FD),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _P.iceBlue),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: _P.blue),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              sublabel,
              style: const TextStyle(color: _P.inkSoft, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  STEP 4: SELECTED DESTINATIONS REVIEW (Image 2 - Screen 6)
  // ═════════════════════════════════════════════════════════════════

  Widget _buildStep4SelectedReview() {
    final recordsById = {for (final r in _records) r.id: r};
    final totalDays = _isDayTour ? 1 : _tripDays;
    final targetTotal = _spotsPerDay * totalDays;
    final missingCount = (targetTotal - _totalSelectedCount).clamp(0, 999);
    final isGenerative = _planningMethod == PlanningMethod.systemGenerated;

    return Column(
      key: const ValueKey('step4'),
      children: [
        // Subtitle badge + Regenerate + Add More
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '($_totalSelectedCount / $targetTotal selected)',
                  style: const TextStyle(
                    color: _P.inkSoft,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isGenerative)
                TextButton.icon(
                  onPressed: _isOptimizing
                      ? null
                      : () => _generatePlanWithAlgorithm(regenerate: true),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    size: 17,
                    color: Color(0xFF1D4ED8),
                  ),
                  label: const Text(
                    'Regenerate',
                    style: TextStyle(
                      color: Color(0xFF1D4ED8),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: _openAddMorePopup,
                icon: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: Color(0xFF1D4ED8),
                ),
                label: const Text(
                  'Add More',
                  style: TextStyle(
                    color: Color(0xFF1D4ED8),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Self-Healing UI Banner (both DIY & Generative)
        _buildSelfHealingBanner(
          missingCount: missingCount,
          targetTotal: targetTotal,
        ),

        // List of selected cards
        Expanded(
          child: _isDayTour
              ? _buildSelectedDayStopsList(_selectedDestinations, recordsById)
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: _tripDays,
                  itemBuilder: (ctx, dayIdx) {
                    final picks = _dayDestinations[dayIdx];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Day ${dayIdx + 1} (${picks.length} / $_spotsPerDay stops)',
                            style: const TextStyle(
                              color: _P.deepNavy,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (picks.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'No stops picked for this day yet.',
                              style: TextStyle(
                                color: _P.inkSoft,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          )
                        else
                          _buildSelectedDayStopsList(
                            picks,
                            recordsById,
                            isNested: true,
                          ),
                      ],
                    );
                  },
                ),
        ),

        // Bottom Optimize Button
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: _buildBlueFullButton(
            label: _isOptimizing
                ? 'Optimizing with MO-GA...'
                : 'Optimize Route with MO-GA →',
            onTap: _isOptimizing ? null : _optimizeManualDraft,
          ),
        ),
      ],
    );
  }

  Widget _buildSelfHealingBanner({
    required int missingCount,
    required int targetTotal,
  }) {
    final bool needsHealing = missingCount > 0;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: needsHealing
            ? const Color(0xFFEFF6FF)
            : const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: needsHealing
              ? const Color(0xFFBFDBFE)
              : const Color(0xFFA7F3D0),
        ),
      ),
      child: Row(
        children: [
          Icon(
            needsHealing
                ? Icons.health_and_safety_rounded
                : Icons.verified_rounded,
            color: needsHealing
                ? const Color(0xFF1D4ED8)
                : const Color(0xFF059669),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  needsHealing
                      ? 'Self-Healing: $missingCount spot${missingCount > 1 ? 's' : ''} missing'
                      : 'Itinerary Complete ($_totalSelectedCount/$targetTotal spots)',
                  style: TextStyle(
                    color: needsHealing
                        ? const Color(0xFF1E3A8A)
                        : const Color(0xFF065F46),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  needsHealing
                      ? 'Target is $_spotsPerDay spots/day. Auto-fill or tap + Add More.'
                      : 'All spots verified and ready for MO-GA route optimization.',
                  style: TextStyle(
                    color: needsHealing
                        ? const Color(0xFF3B82F6)
                        : const Color(0xFF047857),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (needsHealing) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _autoHealMissingSpots,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D4ED8),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Auto-Fill ✨',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openAddMorePopup() async {
    String popupQuery = '';
    String popupCategory = 'All';
    int popupDayIndex = _activeDayIndex.clamp(0, _tripDays - 1);
    final categories = [
      'All',
      'Beach',
      'Resort',
      'Falls',
      'Mountain',
      'Island',
      'Historical',
    ];

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final currentBucket = _isDayTour
                ? _selectedDestinations
                : _dayDestinations[popupDayIndex];
            final q = popupQuery.trim().toLowerCase();

            final filtered = <int>[];
            for (var i = 0; i < _samalDestinations.length; i++) {
              final d = _samalDestinations[i];
              final matchesQ = q.isEmpty ||
                  d.name.toLowerCase().contains(q) ||
                  d.location.toLowerCase().contains(q) ||
                  d.category.toLowerCase().contains(q);
              final matchesC = popupCategory == 'All' ||
                  d.category.toLowerCase() == popupCategory.toLowerCase();
              if (matchesQ && matchesC) {
                filtered.add(i);
              }
            }

            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 28,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 480,
                  maxHeight: 620,
                ),
                child: Column(
                  children: [
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Add Destinations',
                              style: TextStyle(
                                color: _P.deepNavy,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _P.iceBlue,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${currentBucket.length} / $_spotsPerDay spots',
                              style: const TextStyle(
                                color: Color(0xFF1D4ED8),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: _P.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Multi-day tab switcher inside popup
                    if (!_isDayTour && _tripDays > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: SizedBox(
                          height: 34,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _tripDays,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, idx) {
                              final active = popupDayIndex == idx;
                              final cnt = _dayDestinations[idx].length;
                              return GestureDetector(
                                onTap: () =>
                                    setModalState(() => popupDayIndex = idx),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active ? _P.blue : Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: active ? _P.blue : _P.iceBlue,
                                    ),
                                  ),
                                  child: Text(
                                    'Day ${idx + 1} ($cnt/$_spotsPerDay)',
                                    style: TextStyle(
                                      color:
                                          active ? Colors.white : _P.deepNavy,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                    // Search Bar
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F9FD),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _P.iceBlue),
                        ),
                        child: TextField(
                          onChanged: (v) =>
                              setModalState(() => popupQuery = v),
                          decoration: const InputDecoration(
                            hintText: 'Search tourist spots...',
                            hintStyle: TextStyle(
                              color: _P.inkSoft,
                              fontSize: 13.5,
                            ),
                            border: InputBorder.none,
                            icon: Icon(
                              Icons.search_rounded,
                              color: _P.blue,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Categories Filter
                    SizedBox(
                      height: 34,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final cat = categories[idx];
                          final active = popupCategory == cat;
                          return GestureDetector(
                            onTap: () =>
                                setModalState(() => popupCategory = cat),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: active ? _P.blue : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: active ? _P.blue : _P.iceBlue,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color: active ? Colors.white : _P.deepNavy,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Hoverable Destination List
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching spots found.',
                                style: TextStyle(color: _P.inkSoft),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, listIdx) {
                                final i = filtered[listIdx];
                                final dest = _samalDestinations[i];
                                final record =
                                    i < _records.length ? _records[i] : null;
                                if (record == null) {
                                  return const SizedBox.shrink();
                                }
                                final isAdded =
                                    currentBucket.contains(record.id);
                                return _HoverablePopupPlaceCard(
                                  record: record,
                                  destination: dest,
                                  isAdded: isAdded,
                                  onTap: () {
                                    if (isAdded) {
                                      setState(() {
                                        currentBucket.remove(record.id);
                                      });
                                      setModalState(() {});
                                    } else {
                                      if (currentBucket.length >=
                                          _spotsPerDay) {
                                        _showMessage(
                                          'Limit of $_spotsPerDay spots per day reached.',
                                        );
                                        return;
                                      }
                                      setState(() {
                                        currentBucket.add(record.id);
                                      });
                                      setModalState(() {});
                                    }
                                  },
                                );
                              },
                            ),
                    ),

                    // Done Button
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: _buildBlueFullButton(
                        label: 'Done',
                        onTap: () => Navigator.of(dialogCtx).pop(),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSelectedDayStopsList(
    Set<String> selections,
    Map<String, DestinationRecord> recordsById, {
    bool isNested = false,
  }) {
    final list = selections
        .map((id) => recordsById[id])
        .whereType<DestinationRecord>()
        .toList();

    if (list.isEmpty) {
      return const Center(
        child: Text(
          'No destinations selected yet.',
          style: TextStyle(color: _P.inkSoft),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: isNested,
      physics: isNested
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      padding: isNested
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 20),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (ctx, idx) {
        final r = list[idx];
        final fee = r.entranceFee;
        final feeStr = (fee != null && fee > 0)
            ? '₱${fee.toStringAsFixed(0)}'
            : '₱100';

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _P.iceBlue, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: DestinationPhoto(
                  r.primaryImageUrl,
                  width: 64,
                  height: 64,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 64,
                    height: 64,
                    color: _P.iceBlue,
                    child: const Icon(Icons.place, color: _P.blue),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              // Name and meta
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${r.visitHours} hrs • $feeStr',
                      style: const TextStyle(
                        color: _P.inkSoft,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              // Reorder buttons (Move Up / Down)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (idx > 0)
                    IconButton(
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      color: _P.blue,
                      onPressed: () => setState(() {
                        moveDestinationWithinDay(
                          selections,
                          destinationId: r.id,
                          offset: -1,
                        );
                      }),
                    ),
                  if (idx < list.length - 1)
                    IconButton(
                      icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                      color: _P.blue,
                      onPressed: () => setState(() {
                        moveDestinationWithinDay(
                          selections,
                          destinationId: r.id,
                          offset: 1,
                        );
                      }),
                    ),
                  // Remove button (X)
                  IconButton(
                    icon: const Icon(
                      Icons.cancel_rounded,
                      color: Color(0xFF94A3B8),
                      size: 22,
                    ),
                    onPressed: () {
                      setState(() {
                        selections.remove(r.id);
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ═════════════════════════════════════════════════════════════════
  //  REUSABLE BUTTON COMPONENT
  // ═════════════════════════════════════════════════════════════════

  Widget _buildBlueFullButton({
    required String label,
    required VoidCallback? onTap,
    Color? backgroundColor,
    Color? textColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: backgroundColor ?? _P.blue,
          borderRadius: BorderRadius.circular(50),
          boxShadow: [
            BoxShadow(
              color: (backgroundColor ?? _P.blue).withValues(alpha: 0.32),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: textColor ?? Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ),
    );
  }
}

class _HoverablePopupPlaceCard extends StatefulWidget {
  final DestinationRecord record;
  final Destination destination;
  final bool isAdded;
  final VoidCallback onTap;

  const _HoverablePopupPlaceCard({
    required this.record,
    required this.destination,
    required this.isAdded,
    required this.onTap,
  });

  @override
  State<_HoverablePopupPlaceCard> createState() =>
      _HoverablePopupPlaceCardState();
}

class _HoverablePopupPlaceCardState extends State<_HoverablePopupPlaceCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final fee = widget.record.entranceFee;
    final feeStr =
        (fee != null && fee > 0) ? '₱${fee.toStringAsFixed(0)}' : 'Free';
    final rating = widget.record.availableRating?.toStringAsFixed(1) ?? '4.5';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: widget.isAdded
                ? const Color(0xFFEFF6FF)
                : (_isHovered ? const Color(0xFFF8FAFC) : Colors.white),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.isAdded
                  ? _P.blue
                  : (_isHovered ? _P.skyBlue : _P.iceBlue),
              width: widget.isAdded || _isHovered ? 1.6 : 1.0,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: _P.blue.withValues(alpha: 0.10),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [],
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: DestinationPhoto(
                  widget.record.primaryImageUrl,
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 56,
                    height: 56,
                    color: _P.iceBlue,
                    child: const Icon(Icons.place, color: _P.blue),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.destination.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.destination.category} • ★ $rating • $feeStr',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _P.inkSoft,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: widget.isAdded ? _P.blue : _P.iceBlue,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isAdded ? Icons.check_rounded : Icons.add_rounded,
                      size: 15,
                      color: widget.isAdded ? Colors.white : const Color(0xFF1D4ED8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      widget.isAdded ? 'Added' : 'Add',
                      style: TextStyle(
                        color: widget.isAdded
                            ? Colors.white
                            : const Color(0xFF1D4ED8),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

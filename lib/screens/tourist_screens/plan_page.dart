import 'package:flutter/material.dart';
import '../../theme/palette.dart';
import '../../algorithms/moga_engine.dart';
import '../../algorithms/qualified_moga_workflow_service.dart';
import '../../algorithms/dynamic_self_healing_recovery_orchestrator.dart';
import '../../algorithms/dynamic_self_healing_disruption_evidence.dart';
import '../../algorithms/manual_selection_workflow.dart';
import '../../models/review.dart';
import '../../models/destination_record.dart';
import '../../models/itinerary_draft.dart';
import '../../models/pre_booked_reservation.dart';
import '../../services/destination_service.dart';
import '../../services/local_itinerary_draft_store.dart';
import '../../services/cars_recommendation_provider.dart';
import '../../services/tourist_planning_profile_service.dart';
import '../../theme/tourist_planning_theme.dart';
import '../../services/establishment_directory_repository.dart';
import '../../widgets/destination_review_section.dart';
import 'system_generated_planning_page.dart';
import 'local_accepted_itinerary_review_page.dart';
import 'pre_booked_reservations_page.dart';
import 'establishment_directory_page.dart';
import 'circuit_based_planning_page.dart';
import 'system_generated_draft_review_page.dart';

typedef _P = AppPalette;

// ═══════════════════════════════════════════════════════════════════
//  ROUTE PAGE
// ═══════════════════════════════════════════════════════════════════

class PlanPage extends StatefulWidget {
  final String? package;
  final String? preselectedDestinationName; // NEW
  final Future<List<DestinationRecord>> Function()? destinationLoader;
  final LocalItineraryDraftStore? localDraftStore;
  final CarsRecommendationProvider? carsRecommendationProvider;
  final TouristPlanningProfileService? touristPlanningProfileService;
  final EstablishmentDirectoryRepository establishmentDirectoryRepository;
  final QualifiedMogaWorkflowService? qualifiedMogaWorkflow;
  final DshRecoveryOrchestrator? dshRecoveryOrchestrator;
  final DshRecoveryOptimizationPlanFactory? dshRecoveryOptimizationPlanFactory;
  final Future<bool> Function(
    DshRecoveryProposal proposal,
    DshAcceptedItineraryContext currentContext,
  )?
  revalidateDshProposal;
  final Future<DshRecoveryResult?> Function(
    DshAcceptedItineraryContext context,
  )?
  reassessWeather;
  final TripConfiguration? initialTrip;

  const PlanPage({
    super.key,
    this.package,
    this.preselectedDestinationName,
    this.destinationLoader,
    this.localDraftStore,
    this.carsRecommendationProvider,
    this.touristPlanningProfileService,
    this.establishmentDirectoryRepository =
        const UnconfiguredEstablishmentDirectoryRepository(),
    this.qualifiedMogaWorkflow,
    this.dshRecoveryOrchestrator,
    this.dshRecoveryOptimizationPlanFactory,
    this.revalidateDshProposal,
    this.reassessWeather,
    this.initialTrip,
  });

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> with TickerProviderStateMixin {
  // ── Destinations State ───────────────────────────────────────────
  List<DestinationRecord> _records = [];
  List<Destination> _samalDestinations = [];
  bool _isLoadingDestinations = true;

  // ── State ────────────────────────────────────────────────────────
  bool _isDayTour = true; // true = Day Escape, false = Itinerary Escape
  DateTime _selectedDate = _calendarDate(DateTime.now());
  DateTime _endDate = _calendarDate(
    DateTime.now(),
  ).add(const Duration(days: 2));
  int _availableHoursPerDay = 9;
  TimeOfDay? _dailyStartTime;
  final TextEditingController _dailyStartController = TextEditingController();
  final TextEditingController _budgetMaximumController =
      TextEditingController();
  final TextEditingController _budgetMinimumController =
      TextEditingController();
  final TextEditingController _budgetCurrencyController =
      TextEditingController();
  final TextEditingController _groupSizeController = TextEditingController();
  final TextEditingController _childrenController = TextEditingController();
  final TextEditingController _eldersController = TextEditingController();
  final TextEditingController _originLatitudeController =
      TextEditingController();
  final TextEditingController _originLongitudeController =
      TextEditingController();
  PreferredTravelMode? _travelMode;
  BudgetBasis? _budgetBasis;
  ItineraryDraft? _manualDraft;
  ItineraryDraft? _pendingSystemGeneratedDraft;

  // Day Escape: a single shared selection set.
  final Set<String> _selectedDestinations = {};
  String _daySearchQuery = '';
  bool _dayPickerExpanded =
      true; // NEW — collapsed view when arriving from "Add to Plan"

  // Itinerary Escape: one selection set + one search query PER day.
  final List<Set<String>> _dayDestinations = [];
  final List<String> _daySearchQueries = [];

  static DateTime _calendarDate(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  // Time scheduling: maps destIndex -> (arrival, departure)
  final Map<int, ({TimeOfDay? arrival, TimeOfDay? departure})> _timeSchedule =
      {};

  late AnimationController _pulseController; // idle "ready" breathing pulse
  late AnimationController
  _listController; // staggered entrance for destination list

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final initialTrip = widget.initialTrip;
    if (initialTrip != null) {
      _selectedDate = _calendarDate(initialTrip.startDate ?? DateTime.now());
      _endDate = _selectedDate.add(
        Duration(days: initialTrip.durationDays.clamp(1, 30) - 1),
      );
      _isDayTour = initialTrip.durationDays == 1;
      _availableHoursPerDay = initialTrip.availableHoursPerDay;
      _dailyStartTime = initialTrip.dailyStartMinute == null
          ? null
          : TimeOfDay(
              hour: initialTrip.dailyStartMinute! ~/ 60,
              minute: initialTrip.dailyStartMinute! % 60,
            );
      _dailyStartController.text = initialTrip.dailyStartMinute == null
          ? ''
          : '${(initialTrip.dailyStartMinute! ~/ 60).toString().padLeft(2, '0')}:${(initialTrip.dailyStartMinute! % 60).toString().padLeft(2, '0')}';
      _originLatitudeController.text =
          initialTrip.origin?.latitude.toString() ?? '';
      _originLongitudeController.text =
          initialTrip.origin?.longitude.toString() ?? '';
      _travelMode = initialTrip.travelMode;
      _budgetMaximumController.text =
          initialTrip.budgetMaximum?.toString() ?? '';
      _budgetMinimumController.text =
          initialTrip.budgetMinimum?.toString() ?? '';
      _budgetCurrencyController.text = initialTrip.currency ?? '';
      _budgetBasis = initialTrip.budgetBasis;
      _groupSizeController.text = initialTrip.totalGroupSize?.toString() ?? '';
      _childrenController.text = initialTrip.childrenCount?.toString() ?? '';
      _eldersController.text = initialTrip.eldersCount?.toString() ?? '';
    }
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _listController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _loadDestinations();
  }

  Future<void> _loadDestinations() async {
    try {
      final records =
          await (widget.destinationLoader?.call() ??
              DestinationService.getAll());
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

        // Apply package or preselected destination once loaded
        _applyInitialSelections();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingDestinations = false);
      }
    }
  }

  void _applyInitialSelections() {
    // Setup initial dates & destinations if navigating from a package card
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

    // Arriving from a place's "Add to Plan" button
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
        _dayPickerExpanded =
            false; // start collapsed — just this one card + Add more
      }
    }

    _syncDayBuckets();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _listController.dispose();
    _scrollController.dispose();
    _groupSizeController.dispose();
    _childrenController.dispose();
    _eldersController.dispose();
    _originLatitudeController.dispose();
    _originLongitudeController.dispose();
    _dailyStartController.dispose();
    _budgetMaximumController.dispose();
    _budgetMinimumController.dispose();
    _budgetCurrencyController.dispose();
    super.dispose();
  }

  int get _tripDays => _endDate.difference(_selectedDate).inDays + 1;

  /// Keeps _dayDestinations / _daySearchQueries sized to the current
  /// date range, preserving existing picks when the range grows/shrinks.
  void _syncDayBuckets() {
    final days = _tripDays.clamp(1, 30);
    while (_dayDestinations.length < days) {
      _dayDestinations.add({});
      _daySearchQueries.add('');
    }
    while (_dayDestinations.length > days) {
      _dayDestinations.removeLast();
      _daySearchQueries.removeLast();
    }
  }

  /// True if [destIndex] was already picked on an earlier day than [dayIndex].
  bool _isUsedOnEarlierDay(int destIndex, int dayIndex) {
    final id = _records[destIndex].id;
    for (var d = 0; d < dayIndex; d++) {
      if (_dayDestinations[d].contains(id)) return true;
    }
    return false;
  }

  // ── Icon for category ─────────────────────────────────────────
  IconData _catIcon(String cat) {
    switch (cat) {
      case 'Beach':
        return Icons.beach_access_rounded;
      case 'Falls':
        return Icons.water_drop_rounded;
      case 'Mountain':
        return Icons.landscape_rounded;
      case 'Resort':
        return Icons.villa_rounded;
      case 'Island':
        return Icons.sailing_rounded;
      case 'Historical':
        return Icons.account_balance_rounded;
      default:
        return Icons.place_rounded;
    }
  }

  List<Color> _catGradient(String cat) {
    switch (cat) {
      case 'Beach':
        return [_P.skyBlue, _P.blue];
      case 'Falls':
        return [_P.blue, _P.navy];
      case 'Mountain':
        return [_P.navy, _P.deepNavy];
      case 'Resort':
        return [_P.skyBlue, _P.blue];
      case 'Island':
        return [_P.skyBlue, _P.navy];
      case 'Historical':
        return [_P.navy, _P.deepNavy];
      default:
        return [_P.blue, _P.navy];
    }
  }

  // ── Run MOGA, then push the results page ───────────────────────
  Future<void> _optimize() => _reviewManualDraft();

  List<List<String>> get _currentDaySelections => _isDayTour
      ? [_selectedDestinations.toList()]
      : _dayDestinations.map((day) => day.toList()).toList();

  TripConfiguration? _tripConfiguration(List<String> errors) {
    int? parseCount(TextEditingController controller, String label) {
      final text = controller.text.trim();
      if (text.isEmpty) return null;
      final value = int.tryParse(text);
      if (value == null || value < 0) {
        errors.add('$label must be a nonnegative whole number.');
      }
      return value;
    }

    final groupSize = parseCount(_groupSizeController, 'Group size');
    final children = parseCount(_childrenController, 'Children count');
    final elders = parseCount(_eldersController, 'Elders count');
    final groupFields = [
      _groupSizeController,
      _childrenController,
      _eldersController,
    ];
    if (groupFields.any((controller) => controller.text.trim().isNotEmpty) &&
        groupFields.any((controller) => controller.text.trim().isEmpty)) {
      errors.add('Enter total group, children, and elders counts together.');
    }

    final latitudeText = _originLatitudeController.text.trim();
    final longitudeText = _originLongitudeController.text.trim();
    TripOrigin? origin;
    if (latitudeText.isNotEmpty || longitudeText.isNotEmpty) {
      final latitude = double.tryParse(latitudeText);
      final longitude = double.tryParse(longitudeText);
      if (latitude == null || longitude == null) {
        errors.add('Enter both starting-point coordinates as numbers.');
      } else {
        origin = TripOrigin(latitude: latitude, longitude: longitude);
      }
    }

    var dailyStartMinute = _dailyStartTime == null
        ? null
        : _dailyStartTime!.hour * 60 + _dailyStartTime!.minute;
    final dailyStartText = _dailyStartController.text.trim();
    if (dailyStartText.isNotEmpty) {
      final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(dailyStartText);
      final hour = match == null ? null : int.tryParse(match.group(1)!);
      final minute = match == null ? null : int.tryParse(match.group(2)!);
      if (hour == null || minute == null || hour > 23 || minute > 59) {
        errors.add('Daily start time must use 24-hour HH:mm format.');
      } else {
        dailyStartMinute = hour * 60 + minute;
      }
    }

    final existingTrip = _manualDraft?.trip;
    final minimumBudgetText = _budgetMinimumController.text.trim();
    final minimumBudget = minimumBudgetText.isEmpty
        ? existingTrip?.budgetMinimum
        : double.tryParse(minimumBudgetText);
    if (minimumBudgetText.isNotEmpty &&
        (minimumBudget == null ||
            !minimumBudget.isFinite ||
            minimumBudget < 0)) {
      errors.add('Minimum budget must be a finite nonnegative amount.');
    }
    final maximumBudgetText = _budgetMaximumController.text.trim();
    final maximumBudget = maximumBudgetText.isEmpty
        ? existingTrip?.budgetMaximum
        : double.tryParse(maximumBudgetText);
    if (maximumBudgetText.isNotEmpty &&
        (maximumBudget == null ||
            !maximumBudget.isFinite ||
            maximumBudget < 0)) {
      errors.add('Maximum budget must be a finite nonnegative amount.');
    }
    final currencyText = _budgetCurrencyController.text.trim();
    final currency = currencyText.isEmpty
        ? existingTrip?.currency
        : currencyText;
    final budgetBasis = _budgetBasis ?? existingTrip?.budgetBasis;
    if (maximumBudgetText.isNotEmpty &&
        (currency == null || currency.isEmpty || budgetBasis == null)) {
      errors.add('A budget currency and basis are required with a maximum.');
    }
    final trip = TripConfiguration(
      startDate: _selectedDate,
      durationDays: _isDayTour ? 1 : _tripDays,
      availableHoursPerDay: _availableHoursPerDay,
      dailyStartMinute: dailyStartMinute,
      budgetMinimum: minimumBudget,
      budgetMaximum: maximumBudget,
      budgetBasis: budgetBasis,
      currency: currency,
      totalGroupSize: groupSize,
      childrenCount: children,
      eldersCount: elders,
      origin: origin,
      travelMode: _travelMode,
      requiredTransfers: existingTrip?.requiredTransfers ?? const [],
    );
    errors.addAll(trip.validate());
    return errors.isEmpty ? trip : null;
  }

  Future<void> _reviewManualDraft() async {
    if (_currentDaySelections.every((day) => day.isEmpty)) return;
    final errors = <String>[];
    final trip = _tripConfiguration(errors);
    if (trip == null) {
      _showPlanningMessage(errors.join('\n'));
      return;
    }
    try {
      final draft = const ManualSelectionDraftBuilder().build(
        destinations: _records,
        daySelections: _currentDaySelections,
        trip: trip,
        existingDraft: _manualDraft,
      );
      if (!mounted) return;
      final reservations = await Navigator.of(context)
          .push<List<PreBookedReservation>>(
            MaterialPageRoute(
              builder: (_) => PreBookedReservationsPage(
                reservations: draft.preBookedReservations,
                destinations: _records,
                establishmentDirectoryRepository:
                    widget.establishmentDirectoryRepository,
              ),
            ),
          );
      if (!mounted || reservations == null) return;
      final reviewedDraft = draft.withPreBookedReservations(reservations);
      setState(() => _manualDraft = reviewedDraft);
      final shouldOptimize = await showDialog<bool>(
        context: context,
        builder: (dialogContext) =>
            _buildDraftReviewDialog(dialogContext, reviewedDraft),
      );
      if (shouldOptimize == true && mounted) {
        await _optimizeManualDraft(reviewedDraft);
      }
    } on Object catch (error) {
      _showPlanningMessage('Could not prepare this draft: $error');
    }
  }

  Future<void> _openEstablishmentDirectory() =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => EstablishmentDirectoryPage(
            repository: widget.establishmentDirectoryRepository,
          ),
        ),
      );

  Future<void> _openSystemGeneratedPlanning() async {
    final errors = <String>[];
    final trip = _tripConfiguration(errors);
    if (trip == null) {
      _showPlanningMessage(errors.join('\n'));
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
          destinations: _records,
          establishmentDirectoryRepository:
              widget.establishmentDirectoryRepository,
          qualifiedMogaWorkflow: widget.qualifiedMogaWorkflow,
          localDraftStore: widget.localDraftStore,
        ),
      ),
    );
    if (!mounted || accepted == null) return;
    setState(() => _pendingSystemGeneratedDraft = accepted);
  }

  Future<void> _openCircuitBasedPlanning({ItineraryDraft? initialDraft}) async {
    final errors = <String>[];
    final trip = initialDraft?.trip ?? _tripConfiguration(errors);
    if (trip == null) {
      _showPlanningMessage(errors.join('\n'));
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CircuitBasedPlanningPage(
          trip: trip,
          destinations: _records,
          localDraftStore: widget.localDraftStore,
          initialDraft: initialDraft,
          establishmentDirectoryRepository:
              widget.establishmentDirectoryRepository,
          qualifiedMogaWorkflow: widget.qualifiedMogaWorkflow,
        ),
      ),
    );
  }

  Future<void> _savePendingSystemGeneratedDraft() async {
    final draft = _pendingSystemGeneratedDraft;
    if (draft == null) return;
    try {
      await (await _localDraftStore()).saveDraft(draft);
      if (!mounted) return;
      setState(() => _pendingSystemGeneratedDraft = null);
      _showPlanningMessage(
        'System-generated draft saved on this device. It is not synced to your account.',
      );
    } on Object catch (error) {
      _showPlanningMessage('Could not save this local draft: $error');
    }
  }

  Widget _buildDraftReviewDialog(
    BuildContext dialogContext,
    ItineraryDraft draft,
  ) {
    final stopsByDay = <int, List<DraftStop>>{};
    final reservationSchedule = assessReservationOverlaps(
      draft.preBookedReservations,
    );
    for (final stop in draft.stops) {
      stopsByDay.putIfAbsent(stop.assignedDay ?? 1, () => []).add(stop);
    }
    return AlertDialog(
      title: const Text('Review your manual draft'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${draft.trip.durationDays} day(s) · ${draft.trip.availableHoursPerDay} available hours per day',
              ),
              Text(
                'Daily clock start: ${draft.trip.dailyStartMinute == null ? 'unavailable' : '${(draft.trip.dailyStartMinute! ~/ 60).toString().padLeft(2, '0')}:${(draft.trip.dailyStartMinute! % 60).toString().padLeft(2, '0')}'}',
              ),
              Text(
                'Dates: ${_formatDate(_selectedDate)} – ${_formatDate(_selectedDate.add(Duration(days: draft.trip.durationDays - 1)))}',
              ),
              if (draft.trip.adultsCount != null)
                Text(
                  'Group: ${draft.trip.totalGroupSize} people · ${draft.trip.adultsCount} adults, ${draft.trip.childrenCount} children, ${draft.trip.eldersCount} elders',
                ),
              if (draft.trip.origin != null)
                Text(
                  'Selected trip starting point: ${draft.trip.origin!.latitude}, ${draft.trip.origin!.longitude}',
                ),
              if (draft.trip.travelMode != null)
                Text('Travel mode: ${draft.trip.travelMode!.value}'),
              const SizedBox(height: 14),
              for (var day = 1; day <= draft.trip.durationDays; day++) ...[
                if (draft.trip.durationDays > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Text(
                      'Day $day',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                for (final stop in stopsByDay[day] ?? const <DraftStop>[])
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(stop.destination.name),
                    subtitle: Text(stop.destination.category),
                  ),
              ],
              const SizedBox(height: 10),
              const Text(
                'MO-GA requires active, verified database destinations with usable coordinates and visit duration. Ineligible records will be reported and will not be dropped silently.',
              ),
              const SizedBox(height: 8),
              if (draft.preBookedReservations.isNotEmpty) ...[
                const Text(
                  'Pre-Booked arrangements (tourist-reported; not externally verified)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final reservation in draft.preBookedReservations)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_note),
                    title: Text(reservation.nameSnapshot),
                    subtitle: Text(
                      '${preBookedReservationTypeLabel(reservation)} · ${preBookedScheduleLabel(reservation)}\n'
                      '${reservation.locationSnapshot ?? 'Location unresolved'}'
                      '${reservation.latitude == null ? ' · coordinates unresolved; route feasibility unknown' : ''}'
                      '${reservationSchedule.knownOverlaps.any((overlap) => overlap.firstReservationId == reservation.id || overlap.secondReservationId == reservation.id) ? ' · known schedule overlap' : ''}'
                      '${reservationSchedule.unassessedReservationIds.contains(reservation.id) ? ' · full timing unknown' : ''}',
                    ),
                    isThreeLine: true,
                  ),
                const SizedBox(height: 8),
                Text(
                  widget.qualifiedMogaWorkflow == null
                      ? 'Qualified optimization is unavailable until route and schedule evidence is configured. The arrangements remain in this draft.'
                      : 'The injected qualified workflow will assess these protected arrangements together with the selected destinations. Missing evidence remains explicit.',
                ),
                const SizedBox(height: 8),
              ],
              Text(
                widget.qualifiedMogaWorkflow == null
                    ? 'Qualified route evidence is not configured. No geometric route substitute will be used.'
                    : 'Route and schedule evidence will be prepared by the qualified workflow before optimization.',
              ),
              const SizedBox(height: 8),
              const Text(
                'This draft is held in this screen session. You can save an editable copy on this device; it will not sync to your account.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Keep draft'),
        ),
        TextButton.icon(
          key: const Key('save_local_draft'),
          onPressed: () => _saveLocalDraft(dialogContext, draft),
          icon: const Icon(Icons.save_outlined),
          label: const Text('Save on this device'),
        ),
        FilledButton.icon(
          onPressed:
              draft.preBookedReservations.isNotEmpty &&
                  widget.qualifiedMogaWorkflow == null
              ? null
              : () => Navigator.of(dialogContext).pop(true),
          icon: const Icon(Icons.auto_awesome),
          label: Text(
            draft.preBookedReservations.isNotEmpty &&
                    widget.qualifiedMogaWorkflow == null
                ? 'Optimization unavailable with reservations'
                : 'Optimize with MO-GA',
          ),
        ),
      ],
    );
  }

  Future<LocalItineraryDraftStore> _localDraftStore() async =>
      widget.localDraftStore ?? await LocalItineraryDraftStore.open();

  Future<void> _saveLocalDraft(
    BuildContext dialogContext,
    ItineraryDraft draft,
  ) async {
    try {
      await (await _localDraftStore()).saveDraft(draft);
      if (!mounted) return;
      Navigator.of(context).pop();
      _showPlanningMessage(
        'Draft saved on this device. It is not synced to your account.',
      );
    } on Object catch (error) {
      _showPlanningMessage('Could not save this local draft: $error');
    }
  }

  Future<void> _openLocalDrafts() async {
    try {
      final drafts = (await _localDraftStore()).readDrafts();
      if (!mounted) return;
      final selected = await showDialog<ItineraryDraft>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Drafts saved on this device'),
          content: SizedBox(
            width: 480,
            height: 320,
            child: drafts.isEmpty
                ? const Center(child: Text('No on-device drafts yet.'))
                : ListView.separated(
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      final names = draft.stops
                          .where((stop) => stop.isIncluded)
                          .map((stop) => stop.destination.name)
                          .take(2)
                          .join(', ');
                      return ListTile(
                        key: Key('local_draft_${draft.id}'),
                        title: Text(names.isEmpty ? 'Itinerary draft' : names),
                        subtitle: Text(
                          'Draft · saved only on this device · '
                          '${_formatDate(draft.updatedAt.toLocal())}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(dialogContext).pop(draft),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      if (selected != null) _restoreLocalDraft(selected);
    } on Object catch (error) {
      _showPlanningMessage('Could not open on-device drafts: $error');
    }
  }

  Future<void> _openAcceptedItineraries() async {
    try {
      final records = (await _localDraftStore()).readAcceptedItineraries();
      if (!mounted) return;
      final selected = await showDialog<LocalAcceptedItineraryRecord>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Accepted itineraries on this device'),
          content: SizedBox(
            width: 480,
            height: 320,
            child: records.isEmpty
                ? const Center(
                    child: Text('No accepted local itineraries yet.'),
                  )
                : ListView.separated(
                    itemCount: records.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final record = records[index];
                      final names = record.draft.stops
                          .where((stop) => stop.isIncluded)
                          .map((stop) => stop.destination.name)
                          .take(2)
                          .join(', ');
                      return ListTile(
                        key: Key('local_accepted_itinerary_${record.id}'),
                        title: Text(
                          names.isEmpty ? 'Accepted itinerary' : names,
                        ),
                        subtitle: Text(
                          'Accepted locally · historical evidence · ${record.acceptedAt.toLocal()}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(dialogContext).pop(record),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      if (selected != null && mounted) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => LocalAcceptedItineraryReviewPage(
              record: selected,
              qualifiedWorkflow: widget.qualifiedMogaWorkflow,
              localDraftStore: widget.localDraftStore,
              dshRecoveryOrchestrator: widget.dshRecoveryOrchestrator,
              dshRecoveryOptimizationPlanFactory:
                  widget.dshRecoveryOptimizationPlanFactory,
              revalidateDshProposal: widget.revalidateDshProposal,
              reassessWeather: widget.reassessWeather,
            ),
          ),
        );
      }
    } on Object catch (error) {
      _showPlanningMessage('Could not open accepted local itineraries: $error');
    }
  }

  void _restoreLocalDraft(ItineraryDraft draft) {
    if (draft.method == PlanningMethod.circuitBased) {
      _openCircuitBasedPlanning(initialDraft: draft);
      return;
    }
    if (draft.method != PlanningMethod.manualSelection) {
      _showPlanningMessage(
        'This planning method cannot be restored in the Manual Selection editor. The saved draft was left unchanged.',
      );
      return;
    }
    if (draft.stops.any((stop) => !stop.isIncluded)) {
      _showPlanningMessage(
        'This draft contains excluded destinations that this planner cannot '
        'safely restore yet. The saved copy was left unchanged.',
      );
      return;
    }
    final includedStops = draft.stops.where((stop) => stop.isIncluded);
    final ids = includedStops.map((stop) => stop.destinationId).toSet();
    final availableIds = _records.map((record) => record.id).toSet();
    if (!availableIds.containsAll(ids)) {
      _showPlanningMessage(
        'This draft includes destinations missing from the current directory. '
        'The saved copy was left unchanged.',
      );
      return;
    }

    final days = draft.trip.durationDays;
    if (days < 1 || days > 30) {
      _showPlanningMessage(
        'This draft has an unsupported trip duration. '
        'The saved copy was left unchanged.',
      );
      return;
    }
    final daySelections = List.generate(days, (_) => <String>{});
    if (days > 1) {
      for (final stop in includedStops) {
        final day = stop.assignedDay;
        if (day == null || day < 1 || day > days) {
          _showPlanningMessage(
            'This draft has an incomplete day assignment. '
            'The saved copy was left unchanged.',
          );
          return;
        }
        daySelections[day - 1].add(stop.destinationId);
      }
    }

    setState(() {
      _manualDraft = draft;
      _isDayTour = days == 1;
      _selectedDate = _calendarDate(draft.trip.startDate ?? DateTime.now());
      _endDate = _selectedDate.add(Duration(days: days - 1));
      _availableHoursPerDay = draft.trip.availableHoursPerDay;
      _dailyStartTime = draft.trip.dailyStartMinute == null
          ? null
          : TimeOfDay(
              hour: draft.trip.dailyStartMinute! ~/ 60,
              minute: draft.trip.dailyStartMinute! % 60,
            );
      _dailyStartController.text = draft.trip.dailyStartMinute == null
          ? ''
          : '${(draft.trip.dailyStartMinute! ~/ 60).toString().padLeft(2, '0')}:${(draft.trip.dailyStartMinute! % 60).toString().padLeft(2, '0')}';
      _groupSizeController.text = draft.trip.totalGroupSize?.toString() ?? '';
      _childrenController.text = draft.trip.childrenCount?.toString() ?? '';
      _eldersController.text = draft.trip.eldersCount?.toString() ?? '';
      _originLatitudeController.text =
          draft.trip.origin?.latitude.toString() ?? '';
      _originLongitudeController.text =
          draft.trip.origin?.longitude.toString() ?? '';
      _travelMode = draft.trip.travelMode;
      _budgetBasis = draft.trip.budgetBasis;
      _budgetMinimumController.text =
          draft.trip.budgetMinimum?.toString() ?? '';
      _budgetMaximumController.text =
          draft.trip.budgetMaximum?.toString() ?? '';
      _budgetCurrencyController.text = draft.trip.currency ?? '';
      _selectedDestinations
        ..clear()
        ..addAll(days == 1 ? ids : const <String>{});
      _syncDayBuckets();
      for (var day = 0; day < days; day++) {
        _dayDestinations[day]
          ..clear()
          ..addAll(daySelections[day]);
        _daySearchQueries[day] = '';
      }
    });
    _showPlanningMessage('Local draft reopened. Continue editing your plan.');
  }

  Future<void> _optimizeManualDraft(ItineraryDraft draft) async {
    final reviewed = await Navigator.of(context).push<ItineraryDraft>(
      MaterialPageRoute(
        builder: (_) => SystemGeneratedDraftReviewPage(
          draft: draft,
          qualifiedWorkflow: widget.qualifiedMogaWorkflow,
          localDraftStore: widget.localDraftStore,
          destinationsForReservations: _records,
          establishmentDirectoryRepository:
              widget.establishmentDirectoryRepository,
          onReservationsChanged: (items) {
            if (!mounted) return;
            setState(() {
              _manualDraft = _manualDraft?.withPreBookedReservations(items);
            });
          },
        ),
      ),
    );
    if (mounted && reviewed != null) {
      setState(() => _manualDraft = reviewed);
    }
  }

  void _showPlanningMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 5)),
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
              primary: _P.deepNavy,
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

  String _relativeDayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    return _formatDate(d);
  }

  // ── Detail sheet ────────────────────────────────────────────────
  void _openDetailSheet(
    int destIndex, {
    required bool isSelected,
    required VoidCallback onToggle,
  }) {
    final dest = _samalDestinations[destIndex];
    final record = destIndex < _records.length ? _records[destIndex] : null;
    final rating = record?.availableRating;
    final blurb =
        (record?.description != null && record!.description!.isNotEmpty)
        ? record.description!
        : 'A destination listed in the current directory.';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _DestinationDetailSheet(
        destination: dest,
        destinationId: record?.id,
        rating: rating,
        blurb: blurb,
        gradient: _catGradient(dest.category),
        icon: _catIcon(dest.category),
        isSelected: isSelected,
        onToggleSelect: () {
          onToggle();
          Navigator.pop(ctx);
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: TouristPlanningTheme.light,
      child: Builder(builder: _buildPage),
    );
  }

  Widget _buildPage(BuildContext context) {
    _syncDayBuckets();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 24),
                  _buildModeSelector(),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('open_establishment_directory'),
                      onPressed: _openEstablishmentDirectory,
                      icon: const Icon(Icons.storefront_outlined),
                      label: const Text('Establishment directory'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('open_circuit_based_planning'),
                      onPressed: _openCircuitBasedPlanning,
                      icon: const Icon(Icons.alt_route),
                      label: const Text('Circuit-based planning'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('open_system_generated_planning'),
                      onPressed: _openSystemGeneratedPlanning,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('System-generated planning with CARS'),
                    ),
                  ),
                  if (_pendingSystemGeneratedDraft != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      key: const Key('pending_system_generated_draft'),
                      child: ListTile(
                        leading: const Icon(Icons.route_outlined),
                        title: const Text(
                          'Reviewed system-generated itinerary',
                        ),
                        subtitle: Text(
                          '${_pendingSystemGeneratedDraft!.stops.where((stop) => stop.isIncluded).length} selected destinations. Not saved or synced yet.',
                        ),
                        trailing: TextButton.icon(
                          key: const Key('save_system_generated_draft'),
                          onPressed: _savePendingSystemGeneratedDraft,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Save on device'),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('open_local_drafts'),
                          onPressed: _openLocalDrafts,
                          icon: const Icon(Icons.folder_open_outlined),
                          label: const Text('On-device drafts'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('open_local_accepted_itineraries'),
                          onPressed: _openAcceptedItineraries,
                          icon: const Icon(Icons.task_alt_outlined),
                          label: const Text('Accepted itineraries'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_records.any(
                    (record) =>
                        record.source == DestinationRecordSource.fallback,
                  )) ...[
                    _buildFallbackDataNotice(),
                    const SizedBox(height: 16),
                  ],
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SizeTransition(sizeFactor: anim, child: child),
                    ),
                    child: _buildDateSection(),
                  ),
                  const SizedBox(height: 14),
                  _buildTripDetailsSection(),
                  const SizedBox(height: 28),

                  // ── Mode-specific content ──────────────────────
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _isDayTour
                        ? _buildDayEscapeSection()
                        : _buildItineraryEscapeSection(),
                  ),

                  const SizedBox(height: 26),
                  _buildOptimizeButton(),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackDataNotice() {
    final fallbackCount = _records
        .where((record) => record.source == DestinationRecordSource.fallback)
        .length;
    return Container(
      key: const Key('fallback_destination_notice'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFF7A4100)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Showing $fallbackCount bundled offline sample '
              '${fallbackCount == 1 ? 'destination' : 'destinations'}. '
              'They have not been checked against the current database, so '
              'their details may be out of date. These sample records do not '
              'have database destination IDs and cannot be optimized with MO-GA.',
              style: const TextStyle(
                color: Color(0xFF7A4100),
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  HEADER
  // ═══════════════════════════════════════════════════════════════

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    width: 6,
                    height: 26,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [_P.skyBlue, _P.blue],
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const Text(
                    'Route Planner',
                    style: TextStyle(
                      color: _P.deepNavy,
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.only(left: 16),
                child: Text(
                  'Build a trip from your settings, choose destinations, and review a qualified schedule proposal.',
                  style: TextStyle(
                    color: _P.inkSoft,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  TOUR MODE SELECTOR
  // ═══════════════════════════════════════════════════════════════

  Widget _buildModeSelector() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = [
          _modeCard(
            icon: Icons.wb_sunny_rounded,
            title: 'Day Escape',
            subtitle: 'Choose destinations for one day',
            isSelected: _isDayTour,
            onTap: () => setState(() => _isDayTour = true),
          ),
          _modeCard(
            icon: Icons.calendar_month_rounded,
            title: 'Itinerary Escape',
            subtitle: 'Multiple Destinations',
            isSelected: !_isDayTour,
            onTap: () => setState(() => _isDayTour = false),
          ),
        ];
        if (constraints.maxWidth < 600) {
          return Column(
            children: [
              for (var index = 0; index < cards.length; index++) ...[
                if (index > 0) const SizedBox(height: 12),
                SizedBox(width: double.infinity, child: cards[index]),
              ],
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        );
      },
    );
  }

  Widget _modeCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return _Tappable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [_P.deepNavy, _P.navy],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isSelected ? Colors.transparent : _P.iceBlue,
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? _P.navy.withValues(alpha: 0.28)
                  : _P.deepNavy.withValues(alpha: 0.04),
              blurRadius: isSelected ? 18 : 8,
              offset: const Offset(0, 6),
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
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.15)
                        : _P.iceBlue,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected ? _P.skyBlue : _P.blue,
                    size: 21,
                  ),
                ),
                if (isSelected)
                  Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: _P.deepNavy,
                      size: 14,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? Colors.white : _P.deepNavy,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                color: isSelected ? Colors.white70 : _P.inkSoft,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  DATE SECTION
  // ═══════════════════════════════════════════════════════════════

  Widget _buildDateSection() {
    if (_isDayTour) {
      return _dateChip(
        key: const ValueKey('day'),
        label: 'Tour date',
        date: _selectedDate,
        onTap: () => _pickDate(),
      );
    }
    return Row(
      key: const ValueKey('range'),
      children: [
        Expanded(
          child: _dateChip(
            label: 'Start date',
            date: _selectedDate,
            onTap: () => _pickDate(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _dateChip(
            label: 'End date',
            date: _endDate,
            onTap: () => _pickDate(isEnd: true),
          ),
        ),
      ],
    );
  }

  Widget _buildTripDetailsSection() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _P.iceBlue, width: 1.2),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: const Text(
            'Trip details',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '$_availableHoursPerDay hours per day${_travelMode == null ? '' : ' · ${_travelMode!.value}'}',
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            DropdownButtonFormField<int>(
              key: const Key('daily_capacity_hours'),
              initialValue: _availableHoursPerDay,
              decoration: const InputDecoration(
                labelText: 'Available hours per day',
              ),
              items: [
                for (var hours = 1; hours <= 24; hours++)
                  DropdownMenuItem(value: hours, child: Text('$hours hours')),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _availableHoursPerDay = value);
                }
              },
            ),
            const SizedBox(height: 8),
            ListTile(
              key: const Key('trip_daily_start_time'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Daily clock start (optional)'),
              subtitle: Text(
                _dailyStartTime == null
                    ? 'Not supplied; available hours do not imply a start time.'
                    : _dailyStartTime!.format(context),
              ),
              trailing: Wrap(
                children: [
                  if (_dailyStartTime != null)
                    IconButton(
                      key: const Key('clear_daily_start_time'),
                      tooltip: 'Clear daily start time',
                      onPressed: () => setState(() {
                        _dailyStartTime = null;
                        _dailyStartController.clear();
                      }),
                      icon: const Icon(Icons.clear),
                    ),
                  IconButton(
                    key: const Key('select_daily_start_time'),
                    tooltip: 'Select daily start time',
                    onPressed: () async {
                      final selected = await showTimePicker(
                        context: context,
                        initialTime: _dailyStartTime ?? TimeOfDay.now(),
                      );
                      if (selected != null && mounted) {
                        setState(() {
                          _dailyStartTime = selected;
                          _dailyStartController.text =
                              '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
                        });
                      }
                    },
                    icon: const Icon(Icons.schedule),
                  ),
                ],
              ),
            ),
            TextField(
              key: const Key('daily_start_time_input'),
              controller: _dailyStartController,
              keyboardType: TextInputType.datetime,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Daily start time (24-hour HH:mm, optional)',
                helperText:
                    'Leave blank if unknown. Available hours do not imply a clock time.',
              ),
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Group composition (optional)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _countField('Total people', _groupSizeController),
                ),
                const SizedBox(width: 8),
                Expanded(child: _countField('Children', _childrenController)),
                const SizedBox(width: 8),
                Expanded(child: _countField('Elders', _eldersController)),
              ],
            ),
            if (_groupSizeController.text.isNotEmpty &&
                _childrenController.text.isNotEmpty &&
                _eldersController.text.isNotEmpty)
              Builder(
                builder: (_) {
                  final total = int.tryParse(_groupSizeController.text);
                  final children = int.tryParse(_childrenController.text);
                  final elders = int.tryParse(_eldersController.text);
                  final adults =
                      total == null || children == null || elders == null
                      ? null
                      : total - children - elders;
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      adults == null || adults < 0
                          ? 'Check group counts'
                          : 'Adults: $adults',
                    ),
                  );
                },
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<PreferredTravelMode?>(
              key: const Key('trip_travel_mode'),
              initialValue: _travelMode,
              decoration: const InputDecoration(
                labelText: 'Preferred travel mode (optional)',
              ),
              items: [
                const DropdownMenuItem<PreferredTravelMode?>(
                  value: null,
                  child: Text('Not specified'),
                ),
                for (final mode in PreferredTravelMode.values)
                  DropdownMenuItem(value: mode, child: Text(mode.value)),
              ],
              onChanged: (value) => setState(() => _travelMode = value),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('trip_budget_minimum'),
              controller: _budgetMinimumController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Minimum budget (optional)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('trip_budget_maximum'),
              controller: _budgetMaximumController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Maximum budget (optional)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('trip_budget_currency'),
              controller: _budgetCurrencyController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Budget currency (required with maximum)',
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<BudgetBasis?>(
              key: const Key('trip_budget_basis'),
              initialValue: _budgetBasis,
              decoration: const InputDecoration(
                labelText: 'Budget basis (required with maximum)',
              ),
              items: const [
                DropdownMenuItem<BudgetBasis?>(
                  value: null,
                  child: Text('Not specified'),
                ),
                DropdownMenuItem(
                  value: BudgetBasis.totalGroup,
                  child: Text('Total group'),
                ),
                DropdownMenuItem(
                  value: BudgetBasis.perPerson,
                  child: Text('Per person'),
                ),
              ],
              onChanged: (value) => setState(() => _budgetBasis = value),
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Trip starting point (optional)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Enter the trip origin separately. Live GPS will not replace it.',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _coordinateField(
                    key: const Key('trip_origin_latitude'),
                    label: 'Latitude',
                    controller: _originLatitudeController,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _coordinateField(
                    key: const Key('trip_origin_longitude'),
                    label: 'Longitude',
                    controller: _originLongitudeController,
                  ),
                ),
                IconButton(
                  tooltip: 'Clear trip starting point',
                  onPressed: () => setState(() {
                    _originLatitudeController.clear();
                    _originLongitudeController.clear();
                  }),
                  icon: const Icon(Icons.clear),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _countField(String label, TextEditingController controller) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, isDense: true),
      );

  Widget _coordinateField({
    Key? key,
    required String label,
    required TextEditingController controller,
  }) => TextField(
    key: key,
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    decoration: InputDecoration(labelText: label, isDense: true),
  );

  Widget _dateChip({
    Key? key,
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return _Tappable(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _P.iceBlue, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: _P.deepNavy.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: _P.iceBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.calendar_today_rounded,
                color: _P.blue,
                size: 17,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: _P.inkSoft,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(date),
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: _P.inkSoft,
              size: 19,
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  DAY ESCAPE SECTION (single shared picker)
  // ═══════════════════════════════════════════════════════════════

  Widget _buildDayEscapeSection() {
    return Column(
      key: const ValueKey('dayEscape'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const title = Text(
              'Select destination',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            );
            final badge = _selectedCountBadge(_selectedDestinations.length);
            if (constraints.maxWidth < 380) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  Align(alignment: Alignment.centerRight, child: badge),
                ],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [title, badge],
            );
          },
        ),
        const SizedBox(height: 14),
        if (_dayPickerExpanded) ...[
          _searchField(
            hint: 'Search tourist spots…',
            onChanged: (v) => setState(() => _daySearchQuery = v),
          ),
          const SizedBox(height: 14),
          _buildPictureList(
            query: _daySearchQuery,
            isSelected: (i) => _selectedDestinations.contains(_records[i].id),
            dimmedIndices: const {},
            onToggle: (i) => setState(() {
              final id = _records[i].id;
              if (_selectedDestinations.contains(id)) {
                _selectedDestinations.remove(id);
                _timeSchedule.remove(i);
              } else {
                _selectedDestinations.add(id);
              }
            }),
            timeSchedule: _timeSchedule,
            onSetTime: _showTimeScheduleSheet,
          ),
        ] else ...[
          // Collapsed view — only the preselected destination(s) show here
          _buildPictureList(
            query: '',
            isSelected: (i) => _selectedDestinations.contains(_records[i].id),
            dimmedIndices: const {},
            onToggle: (i) => setState(() {
              final id = _records[i].id;
              if (_selectedDestinations.contains(id)) {
                _selectedDestinations.remove(id);
                _timeSchedule.remove(i);
              } else {
                _selectedDestinations.add(id);
              }
            }),
            timeSchedule: _timeSchedule,
            onSetTime: _showTimeScheduleSheet,
            onlyShowIndices: {
              for (var i = 0; i < _records.length; i++)
                if (_selectedDestinations.contains(_records[i].id)) i,
            },
          ),
          const SizedBox(height: 14),
          _addMoreDestinationsButton(),
        ],
        _buildSelectedDestinationOrder(_selectedDestinations),
      ],
    );
  }

  Widget _buildSelectedDestinationOrder(
    Set<String> selections, {
    int? dayNumber,
  }) {
    final recordsById = {for (final record in _records) record.id: record};
    final orderedRecords = selections
        .map((id) => recordsById[id])
        .whereType<DestinationRecord>()
        .toList();
    if (orderedRecords.isEmpty) return const SizedBox.shrink();

    final heading = dayNumber == null
        ? 'Itinerary order'
        : 'Day $dayNumber order';
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: const TextStyle(
              color: _P.deepNavy,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            dayNumber == null
                ? 'Use the arrows to arrange selected destinations.'
                : 'Move destinations within this day. Day assignments stay unchanged.',
            style: const TextStyle(color: _P.inkSoft, fontSize: 12),
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < orderedRecords.length; index++)
            Card(
              key: Key('ordered_stop_${orderedRecords[index].id}'),
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(radius: 15, child: Text('${index + 1}')),
                title: Text(orderedRecords[index].name),
                subtitle: Text(orderedRecords[index].location),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('reorder_up_${orderedRecords[index].id}'),
                      tooltip: 'Move ${orderedRecords[index].name} earlier',
                      onPressed: index == 0
                          ? null
                          : () => setState(
                              () => moveDestinationWithinDay(
                                selections,
                                destinationId: orderedRecords[index].id,
                                offset: -1,
                              ),
                            ),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      key: Key('reorder_down_${orderedRecords[index].id}'),
                      tooltip: 'Move ${orderedRecords[index].name} later',
                      onPressed: index == orderedRecords.length - 1
                          ? null
                          : () => setState(
                              () => moveDestinationWithinDay(
                                selections,
                                destinationId: orderedRecords[index].id,
                                offset: 1,
                              ),
                            ),
                      icon: const Icon(Icons.arrow_downward),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // NEW — pill button that reveals the full search + picker
  Widget _addMoreDestinationsButton() {
    return _Tappable(
      onTap: () => setState(() => _dayPickerExpanded = true),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: _P.iceBlue,
          borderRadius: BorderRadius.circular(50),
          border: Border.all(color: _P.blue.withValues(alpha: 0.3), width: 1.4),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_circle_outline_rounded, color: _P.blue, size: 20),
            SizedBox(width: 8),
            Text(
              'Add more destinations',
              style: TextStyle(
                color: _P.blue,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  ITINERARY ESCAPE SECTION (per-day pickers)
  // ═══════════════════════════════════════════════════════════════

  Widget _buildItineraryEscapeSection() {
    return Column(
      key: const ValueKey('itineraryEscape'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 6,
              height: 22,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_P.skyBlue, _P.blue],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Itinerary Escape',
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Text(
            'Multiple Destinations • $_tripDays Day Itinerary',
            style: const TextStyle(
              color: _P.inkSoft,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 18),
        ...List.generate(_tripDays, (dayIdx) => _buildDayBlock(dayIdx)),
      ],
    );
  }

  Widget _buildDayBlock(int dayIdx) {
    final date = _selectedDate.add(Duration(days: dayIdx));
    final picks = _dayDestinations[dayIdx];
    final isExpanded = picks.isNotEmpty || dayIdx == 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _P.iceBlue, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _P.deepNavy.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: isExpanded,
          tilePadding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: const RoundedRectangleBorder(side: BorderSide.none),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_P.deepNavy, _P.navy],
                  ),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  'Day ${dayIdx + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _relativeDayLabel(date),
                  style: const TextStyle(
                    color: _P.inkSoft,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _selectedCountBadge(picks.length),
            ],
          ),
          children: [
            _searchField(
              hint: 'Search tourist spots for this day…',
              onChanged: (v) => setState(() => _daySearchQueries[dayIdx] = v),
            ),
            const SizedBox(height: 12),
            _buildPictureList(
              query: _daySearchQueries[dayIdx],
              isSelected: (i) => picks.contains(_records[i].id),
              dimmedIndices: {
                for (var i = 0; i < _samalDestinations.length; i++)
                  if (_isUsedOnEarlierDay(i, dayIdx)) i,
              },
              onToggle: (i) => setState(() {
                final id = _records[i].id;
                if (picks.contains(id)) {
                  picks.remove(id);
                } else {
                  for (final day in _dayDestinations) {
                    day.remove(id);
                  }
                  picks.add(id);
                }
              }),
            ),
            _buildSelectedDestinationOrder(picks, dayNumber: dayIdx + 1),
          ],
        ),
      ),
    );
  }

  Widget _selectedCountBadge(int count) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Container(
        key: ValueKey(count),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: count == 0 ? _P.iceBlue : _P.blue.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          '$count selected',
          style: TextStyle(
            color: count == 0 ? _P.inkSoft : _P.blue,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  SEARCH FIELD
  // ═══════════════════════════════════════════════════════════════

  Widget _searchField({
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _P.iceBlue.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: _P.iceBlue, width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: _P.navy, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              style: const TextStyle(
                color: _P.deepNavy,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                  color: _P.inkSoft,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  PICTURE-CARD DESTINATION LIST (shared by both modes)
  // ═══════════════════════════════════════════════════════════════

  Widget _buildPictureList({
    required String query,
    required bool Function(int) isSelected,
    required Set<int> dimmedIndices,
    required void Function(int) onToggle,
    Map<int, ({TimeOfDay? arrival, TimeOfDay? departure})>? timeSchedule,
    void Function(int destIndex)? onSetTime,
    Set<int>? onlyShowIndices, // NEW
  }) {
    final q = query.trim().toLowerCase();
    final indices = List.generate(_samalDestinations.length, (i) => i).where((
      i,
    ) {
      if (onlyShowIndices != null && !onlyShowIndices.contains(i)) {
        return false; // NEW
      }
      if (q.isEmpty) return true;
      final d = _samalDestinations[i];
      return d.name.toLowerCase().contains(q) ||
          d.location.toLowerCase().contains(q) ||
          d.category.toLowerCase().contains(q);
    }).toList();

    if (indices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            _isLoadingDestinations
                ? 'Loading tourist spots across Samal Island…'
                : 'No spots match "$query"',
            style: const TextStyle(
              color: _P.inkSoft,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    Widget buildDestinationRow(int listIdx) {
      final i = indices[listIdx];
      final dest = _samalDestinations[i];
      final selected = isSelected(i);
      final dimmed = dimmedIndices.contains(i) && !selected;
      final gradient = _catGradient(dest.category);
      final schedule = timeSchedule?[i];
      final hasTime =
          schedule != null &&
          (schedule.arrival != null || schedule.departure != null);

      return AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: dimmed ? 0.45 : 1.0,
        child: Column(
          children: [
            _DestinationPictureCard(
              quickToggleKey: Key(
                'manual_destination_toggle_${_records[i].id}',
              ),
              name: dest.name,
              location: dest.location,
              visitHours: dest.visitHours,
              icon: _catIcon(dest.category),
              gradient: gradient,
              isSelected: selected,
              onTap: () => _openDetailSheet(
                i,
                isSelected: selected,
                onToggle: () => onToggle(i),
              ),
              onQuickToggle: () => onToggle(i),
              imageUrl: _getDestinationImageUrl(dest.name),
            ),
            // Time scheduling row — only shows when selected
            if (selected && onSetTime != null)
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                child: Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _P.iceBlue,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _P.blue.withValues(alpha: 0.15)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: _P.blue,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: hasTime
                            ? Text(
                                '${_formatTimeOfDay(schedule.arrival)} → ${_formatTimeOfDay(schedule.departure)}',
                                style: const TextStyle(
                                  color: _P.deepNavy,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : const Text(
                                'No time set yet',
                                style: TextStyle(
                                  color: _P.inkSoft,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                      GestureDetector(
                        onTap: () => onSetTime(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_P.blue, _P.deepNavy],
                            ),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            hasTime ? 'Edit' : 'Set Time',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: indices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, listIdx) => buildDestinationRow(listIdx),
    );
  }

  String _formatTimeOfDay(TimeOfDay? time) {
    if (time == null) return '--:--';
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  void _showTimeScheduleSheet(int destIndex) {
    final existing = _timeSchedule[destIndex];
    TimeOfDay arrival =
        existing?.arrival ?? const TimeOfDay(hour: 8, minute: 0);
    TimeOfDay departure =
        existing?.departure ?? const TimeOfDay(hour: 12, minute: 0);
    final dest = _samalDestinations[destIndex];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocalState) {
            String fmtTime(TimeOfDay t) {
              final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
              final m = t.minute.toString().padLeft(2, '0');
              final p = t.period == DayPeriod.am ? 'AM' : 'PM';
              return '$h:$m $p';
            }

            return Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: _P.deepNavy.withValues(alpha: 0.15),
                    blurRadius: 30,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_P.blue, _P.deepNavy],
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.schedule_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Set Visit Schedule',
                              style: TextStyle(
                                color: _P.deepNavy,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dest.name,
                              style: const TextStyle(
                                color: _P.inkSoft,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Arrival time picker
                  _timePickerRow(
                    label: 'Arrival Time',
                    icon: Icons.login_rounded,
                    color: const Color(0xFF4CAF50),
                    time: fmtTime(arrival),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: arrival,
                        builder: (context, child) {
                          return Theme(
                            data: Theme.of(context).copyWith(
                              colorScheme: const ColorScheme.light(
                                primary: _P.blue,
                                secondary: _P.skyBlue,
                              ),
                            ),
                            child: child!,
                          );
                        },
                      );
                      if (picked != null) setLocalState(() => arrival = picked);
                    },
                  ),
                  const SizedBox(height: 14),

                  // Departure time picker
                  _timePickerRow(
                    label: 'Departure Time',
                    icon: Icons.logout_rounded,
                    color: const Color(0xFFE53935),
                    time: fmtTime(departure),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: departure,
                        builder: (context, child) {
                          return Theme(
                            data: Theme.of(context).copyWith(
                              colorScheme: const ColorScheme.light(
                                primary: _P.blue,
                                secondary: _P.skyBlue,
                              ),
                            ),
                            child: child!,
                          );
                        },
                      );
                      if (picked != null) {
                        setLocalState(() => departure = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 20),

                  // Duration indicator
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _P.iceBlue,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.timelapse_rounded,
                          color: _P.blue,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Builder(
                          builder: (_) {
                            final startMins =
                                arrival.hour * 60 + arrival.minute;
                            final endMins =
                                departure.hour * 60 + departure.minute;
                            final diff = endMins - startMins;
                            if (diff <= 0) {
                              return const Text(
                                'Invalid time range',
                                style: TextStyle(
                                  color: Color(0xFFE53935),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              );
                            }
                            final hours = diff ~/ 60;
                            final mins = diff % 60;
                            return Text(
                              'Duration: ${hours}h ${mins > 0 ? '${mins}m' : ''}',
                              style: const TextStyle(
                                color: _P.deepNavy,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Save button
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _timeSchedule[destIndex] = (
                          arrival: arrival,
                          departure: departure,
                        );
                      });
                      Navigator.pop(ctx);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_P.blue, _P.deepNavy],
                        ),
                        borderRadius: BorderRadius.circular(50),
                        boxShadow: [
                          BoxShadow(
                            color: _P.deepNavy.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Text(
                          'Save Schedule',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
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

  Widget _timePickerRow({
    required String label,
    required IconData icon,
    required Color color,
    required String time,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _P.iceBlue, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: _P.deepNavy.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: _P.inkSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    time,
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _P.iceBlue,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.edit_rounded, color: _P.blue, size: 16),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  //  OPTIMIZE BUTTON
  // ═══════════════════════════════════════════════════════════════

  Widget _buildOptimizeButton() {
    final hasSelection = _isDayTour
        ? _selectedDestinations.isNotEmpty
        : _dayDestinations.any((s) => s.isNotEmpty);

    return _Tappable(
      key: const Key('review_manual_draft'),
      onTap: hasSelection ? _optimize : null,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          final pulse = hasSelection ? _pulseController.value : 0.0;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: hasSelection
                    ? const [_P.blue, Color(0xFF1E88E5)]
                    : [_P.iceBlue, _P.iceBlue],
              ),
              borderRadius: BorderRadius.circular(50),
              boxShadow: hasSelection
                  ? [
                      BoxShadow(
                        color: _P.blue.withValues(alpha: 0.28 + (pulse * 0.14)),
                        blurRadius: 18 + (pulse * 8),
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: child,
          );
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.auto_fix_high_rounded,
              color: hasSelection ? Colors.white : _P.inkSoft,
              size: 20,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'Review manual draft',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: hasSelection ? Colors.white : _P.inkSoft,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  DESTINATION PICTURE CARD — image-1 layout, image-2/3 banner styling
// ═══════════════════════════════════════════════════════════════════

class _DestinationPictureCard extends StatelessWidget {
  final Key? quickToggleKey;
  final String name;
  final String location;
  final double visitHours;
  final IconData icon;
  final List<Color> gradient;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onQuickToggle;
  final String imageUrl;

  const _DestinationPictureCard({
    this.quickToggleKey,
    required this.name,
    required this.location,
    required this.visitHours,
    required this.icon,
    required this.gradient,
    required this.isSelected,
    required this.onTap,
    required this.onQuickToggle,
    required this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return _Tappable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? _P.blue : _P.iceBlue,
            width: isSelected ? 1.8 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? _P.blue.withValues(alpha: 0.18)
                  : _P.deepNavy.withValues(alpha: 0.04),
              blurRadius: isSelected ? 16 : 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Destination photo banner with overlay indicators
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                  child: Image.network(
                    imageUrl,
                    height: 110,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      height: 110,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradient,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          size: 34,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: GestureDetector(
                    key: quickToggleKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: onQuickToggle,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _P.blue
                            : Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(
                            color: _P.deepNavy.withValues(alpha: 0.15),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        isSelected ? Icons.check_rounded : Icons.add_rounded,
                        color: isSelected ? Colors.white : _P.navy,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          color: _P.blue,
                          size: 12,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${visitHours}h',
                          style: const TextStyle(
                            color: _P.navy,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // Info row
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            color: _P.deepNavy,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              color: _P.inkSoft,
                              size: 12,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                location,
                                style: const TextStyle(
                                  color: _P.inkSoft,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: _P.inkSoft.withValues(alpha: 0.5),
                    size: 20,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  DESTINATION DETAIL SHEET — image-3 layout, Select instead of Book Now
// ═══════════════════════════════════════════════════════════════════

class _DestinationDetailSheet extends StatefulWidget {
  final Destination destination;
  final String? destinationId;
  final double? rating;
  final String blurb;
  final List<Color> gradient;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onToggleSelect;

  const _DestinationDetailSheet({
    required this.destination,
    this.destinationId,
    required this.rating,
    required this.blurb,
    required this.gradient,
    required this.icon,
    required this.isSelected,
    required this.onToggleSelect,
  });

  @override
  State<_DestinationDetailSheet> createState() =>
      _DestinationDetailSheetState();
}

class _DestinationDetailSheetState extends State<_DestinationDetailSheet> {
  int _tabIndex = 0;
  static const _tabs = ['Overview', 'Map', 'Tips'];

  @override
  Widget build(BuildContext context) {
    final dest = widget.destination;
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: scrollController,
            padding: EdgeInsets.zero,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Banner
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 160,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: widget.gradient,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -20,
                          bottom: -20,
                          child: Icon(
                            widget.icon,
                            size: 130,
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        Center(
                          child: Icon(
                            widget.icon,
                            size: 48,
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Title row + price-style duration chip (kept consistent with the rest of the app)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dest.name,
                            style: const TextStyle(
                              color: _P.deepNavy,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                color: _P.inkSoft,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                dest.location,
                                style: const TextStyle(
                                  color: _P.inkSoft,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _P.iceBlue,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            color: _P.blue,
                            size: 14,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${dest.visitHours}h',
                            style: const TextStyle(
                              color: _P.navy,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Rating row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  children: [
                    if (widget.rating case final rating?) ...[
                      Row(
                        children: List.generate(5, (i) {
                          final filled = i < rating.floor();
                          final half = !filled && i < rating;
                          return Icon(
                            half
                                ? Icons.star_half_rounded
                                : (filled
                                      ? Icons.star_rounded
                                      : Icons.star_border_rounded),
                            color: const Color(0xFFFFA726),
                            size: 17,
                          );
                        }),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        rating.toStringAsFixed(1),
                        style: const TextStyle(
                          color: _P.deepNavy,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ] else
                      const Text(
                        'Rating unavailable',
                        style: TextStyle(color: _P.inkSoft, fontSize: 13),
                      ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _P.iceBlue,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        dest.category,
                        style: const TextStyle(
                          color: _P.navy,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              Divider(height: 1, color: _P.iceBlue),
              const SizedBox(height: 16),

              // Reviews Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: _buildRatingSummary(dest.name, widget.rating),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: _buildRateThisSpot(dest.name),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: _buildReviewsSection(dest.name, widget.destinationId),
              ),
              const SizedBox(height: 30),

              // Tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  children: List.generate(_tabs.length, (i) {
                    final selected = _tabIndex == i;
                    return Padding(
                      padding: const EdgeInsets.only(right: 22),
                      child: GestureDetector(
                        onTap: () => setState(() => _tabIndex = i),
                        child: Column(
                          children: [
                            Text(
                              _tabs[i],
                              style: TextStyle(
                                color: selected ? _P.deepNavy : _P.inkSoft,
                                fontSize: 14,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: 3,
                              width: 28,
                              decoration: BoxDecoration(
                                color: selected ? _P.blue : Colors.transparent,
                                borderRadius: BorderRadius.circular(50),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
              Divider(height: 1, color: _P.iceBlue),
              const SizedBox(height: 16),

              // Tab content
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: _buildTabContent(dest),
              ),
              const SizedBox(height: 24),

              // Select button (replaces "Book Now!")
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
                child: _Tappable(
                  onTap: widget.onToggleSelect,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 17),
                    decoration: BoxDecoration(
                      gradient: widget.isSelected
                          ? null
                          : const LinearGradient(
                              colors: [_P.blue, _P.deepNavy],
                            ),
                      color: widget.isSelected ? _P.iceBlue : null,
                      borderRadius: BorderRadius.circular(50),
                      border: widget.isSelected
                          ? Border.all(color: _P.blue, width: 1.6)
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          widget.isSelected
                              ? Icons.check_circle_rounded
                              : Icons.add_circle_outline_rounded,
                          color: widget.isSelected ? _P.blue : Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 9),
                        Text(
                          widget.isSelected
                              ? 'Selected — tap to remove'
                              : 'Select this spot',
                          style: TextStyle(
                            color: widget.isSelected ? _P.blue : Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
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
      },
    );
  }

  Widget _buildTabContent(Destination dest) {
    switch (_tabIndex) {
      case 1: // Map
        return Container(
          height: 140,
          decoration: BoxDecoration(
            color: _P.iceBlue.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.map_rounded, color: _P.blue, size: 28),
              const SizedBox(height: 8),
              Text(
                '${dest.lat.toStringAsFixed(4)}, ${dest.lng.toStringAsFixed(4)}',
                style: const TextStyle(
                  color: _P.inkSoft,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Full map preview available after optimizing',
                style: TextStyle(
                  color: _P.inkSoft,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      case 2: // Tips
        return const Text(
          'Bring water and sun protection. Most Samal Island spots are best visited in the morning before the midday heat and weekend crowds.',
          style: TextStyle(
            color: _P.inkSoft,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            height: 1.5,
          ),
        );
      default: // Overview
        return Text(
          widget.blurb,
          style: const TextStyle(
            color: _P.inkSoft,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            height: 1.5,
          ),
        );
    }
  }

  // ── Rating Summary (Google Play Store Style) ──
  Widget _buildRatingSummary(String placeName, double? defaultRating) {
    final reviews = globalReviews[placeName] ?? [];
    final avgRating = defaultRating;
    final totalReviews = reviews.length;

    final Map<int, int> starCounts = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    for (var r in reviews) {
      final s = r.rating.round().clamp(1, 5);
      starCounts[s] = (starCounts[s] ?? 0) + 1;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Ratings and reviews',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            IconButton(
              onPressed: () => _showWriteReviewSheet(placeName),
              icon: const Icon(
                Icons.chevron_right_rounded,
                color: _P.blue,
                size: 28,
              ),
              style: IconButton.styleFrom(
                backgroundColor: _P.iceBlue,
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (reviews.isEmpty && avgRating == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'Rating unavailable. No reviews yet; be the first to review!',
                style: TextStyle(
                  color: _P.inkSoft,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          )
        else if (reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'No reviews yet. Be the first to review!',
                style: TextStyle(
                  color: _P.inkSoft,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          )
        else if (avgRating == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'Destination rating unavailable. Review entries do not provide a verified public average.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _P.inkSoft,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                children: [
                  Text(
                    avgRating.toStringAsFixed(1),
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: List.generate(5, (i) {
                      final filled = avgRating - i;
                      return Icon(
                        filled >= 0.75
                            ? Icons.star_rounded
                            : filled >= 0.25
                            ? Icons.star_half_rounded
                            : Icons.star_border_rounded,
                        color: _P.blue,
                        size: 16,
                      );
                    }),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$totalReviews reviews',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: List.generate(5, (i) {
                    final star = 5 - i;
                    final count = starCounts[star] ?? 0;
                    final pct = totalReviews > 0 ? count / totalReviews : 0.0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 12,
                            child: Text(
                              '$star',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 10,
                                backgroundColor: Colors.grey.shade200,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  _P.blue,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
      ],
    );
  }

  // ── Rate This Spot Section ──
  Widget _buildRateThisSpot(String placeName) {
    final reviews = globalReviews[placeName] ?? [];
    final myReviews = reviews.where((r) => r.authorName == 'You').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              const Text(
                'Rate this spot',
                style: TextStyle(
                  color: _P.deepNavy,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tell others what you think',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  return GestureDetector(
                    onTap: () =>
                        _showWriteReviewSheet(placeName, initialRating: i + 1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.star_border_rounded,
                        color: Colors.grey.shade400,
                        size: 36,
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        if (myReviews.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Your review history',
            style: TextStyle(
              color: _P.deepNavy,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: myReviews.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, idx) {
              final r = myReviews[idx];
              final diff = DateTime.now().difference(r.date);
              String dateStr = '${r.date.day}/${r.date.month}/${r.date.year}';
              if (diff.inDays == 0) dateStr = 'Today';
              if (diff.inDays == 1) dateStr = 'Yesterday';
              if (diff.inDays > 1 && diff.inDays < 30) {
                dateStr = '${diff.inDays} days ago';
              }

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _P.iceBlue.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: List.generate(5, (i) {
                            return Icon(
                              i < r.rating.round()
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: _P.blue,
                              size: 14,
                            );
                          }),
                        ),
                        Text(
                          dateStr,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      r.comment,
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  // ── Reviews List (Individual review cards with helpful buttons) ──
  Widget _buildReviewsSection(String placeName, String? destinationId) =>
      DestinationReviewSection(
        destinationName: placeName,
        destinationId: destinationId,
      );

  void _showWriteReviewSheet(String placeName, {int initialRating = 5}) {
    int selectedRating = initialRating;
    final textController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Write a Review',
                      style: TextStyle(
                        color: _P.deepNavy,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Rating',
                      style: TextStyle(
                        color: _P.inkSoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: List.generate(5, (index) {
                        return IconButton(
                          onPressed: () =>
                              setSheetState(() => selectedRating = index + 1),
                          icon: Icon(
                            index < selectedRating
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: index < selectedRating
                                ? _P.blue
                                : Colors.grey.shade300,
                            size: 32,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Comment',
                      style: TextStyle(
                        color: _P.inkSoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: textController,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Share your experience...',
                        hintStyle: const TextStyle(color: _P.inkSoft),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _P.blue,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () {
                          if (textController.text.trim().isEmpty) return;

                          final newReview = Review(
                            authorName: 'You',
                            rating: selectedRating.toDouble(),
                            comment: textController.text.trim(),
                            date: DateTime.now(),
                          );

                          setState(() {
                            if (globalReviews.containsKey(placeName)) {
                              globalReviews[placeName]!.insert(0, newReview);
                            } else {
                              globalReviews[placeName] = [newReview];
                            }
                          });

                          Navigator.pop(ctx);
                        },
                        child: const Text(
                          'Submit Review',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
}

// ═══════════════════════════════════════════════════════════════════
//  _Tappable — shared tactile press feedback (subtle scale, no bounce)
// ═══════════════════════════════════════════════════════════════════

class _Tappable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _Tappable({super.key, required this.child, required this.onTap});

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

// ── Helper to retrieve photo URLs for destinations ──
String _getDestinationImageUrl(String name) {
  // Synchronous static fallback map for instant UI
  switch (name) {
    case 'Kaputian Beach':
      return 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=400&q=80';
    case 'Pearl Farm Resort':
      return 'https://images.unsplash.com/photo-1544735716-392fe2489ffa?auto=format&fit=crop&w=400&q=80';
    case 'Hagimit Falls':
      return 'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=400&q=80';
    case 'Maxima Aquafun':
      return 'https://images.unsplash.com/photo-1538964173425-93884d739596?auto=format&fit=crop&w=400&q=80';
    case 'Monfort Bat Cave':
    case 'Monfort Bat Sanctuary':
      return 'https://images.unsplash.com/photo-1507163546605-a84d8ff1a3bb?auto=format&fit=crop&w=400&q=80';
    case 'Talikud Island':
      return 'https://images.unsplash.com/photo-1505118380757-91f5f5632de0?auto=format&fit=crop&w=400&q=80';
    case 'Vanishing Island':
      return 'https://images.unsplash.com/photo-1473116763269-255448993f66?auto=format&fit=crop&w=400&q=80';
    case 'Mt. Puting Bato':
      return 'https://images.unsplash.com/photo-1454496522488-7a8e488e8606?auto=format&fit=crop&w=400&q=80';
    case 'Secdea Beach Resort':
      return 'https://images.unsplash.com/photo-1520454974749-611b7248ffdb?auto=format&fit=crop&w=400&q=80';
    case 'Ligid Island Cave':
      return 'https://images.unsplash.com/photo-1510414842594-a61c69b5ae57?auto=format&fit=crop&w=400&q=80';
    case 'Tagbaobo Falls':
      return 'https://images.unsplash.com/photo-1559494007-9f5847c49d94?auto=format&fit=crop&w=400&q=80';
    case 'Cavanico Bella Beach Resort':
      return 'https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=400&q=80';
    case 'Club Samal Resort':
      return 'https://images.unsplash.com/photo-1544735716-392fe2489ffa?auto=format&fit=crop&w=400&q=80';
    case "Chema's by the Sea":
      return 'https://images.unsplash.com/photo-1506929562872-bb421503ef21?auto=format&fit=crop&w=400&q=80';
    case 'Hof Gorei Beach Resort':
      return 'https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=400&q=80';
    case 'Coral Garden':
      return 'https://images.unsplash.com/photo-1546026423-cc4642628d2b?auto=format&fit=crop&w=400&q=80';
    default:
      return 'https://images.unsplash.com/photo-1506929562872-bb421503ef21?auto=format&fit=crop&w=400&q=80';
  }
}

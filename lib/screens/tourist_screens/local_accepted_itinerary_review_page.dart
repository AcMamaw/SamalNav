import 'dart:async';

import 'package:flutter/material.dart';

import '../../algorithms/qualified_moga_workflow_service.dart';
import '../../models/itinerary_draft.dart';
import '../../models/pre_booked_reservation.dart';
import '../../services/local_itinerary_draft_store.dart';
import '../../services/tourist_account_lifecycle.dart';
import '../../theme/tourist_planning_theme.dart';
import '../../widgets/planning_content_frame.dart';
import 'system_generated_draft_review_page.dart';

/// Read-only view of a locally restored historical qualification snapshot.
/// It deliberately does not represent the old evidence as current.
class LocalAcceptedItineraryReviewPage extends StatefulWidget {
  final LocalAcceptedItineraryRecord record;
  final QualifiedMogaWorkflowService? qualifiedWorkflow;
  final LocalItineraryDraftRepository? localDraftStore;
  final TouristAccountLifecycle? accountLifecycle;

  const LocalAcceptedItineraryReviewPage({
    super.key,
    required this.record,
    this.qualifiedWorkflow,
    this.localDraftStore,
    this.accountLifecycle,
  });

  @override
  State<LocalAcceptedItineraryReviewPage> createState() =>
      _LocalAcceptedItineraryReviewPageState();
}

class _LocalAcceptedItineraryReviewPageState
    extends State<LocalAcceptedItineraryReviewPage> {
  late LocalAcceptedItineraryRecord _record;
  final TextEditingController _startedController = TextEditingController();
  final TextEditingController _completedController = TextEditingController();
  bool _isPreparingReassessment = false;
  TouristAccountLifecycle? _accountLifecycle;
  StreamSubscription<void>? _accountSubscription;
  String? _boundAccountId;
  int _accountGeneration = 0;
  int _operationGeneration = 0;
  bool _accountContextValid = true;

  LocalAcceptedItineraryRecord get record => _record;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
    _accountLifecycle =
        widget.accountLifecycle ?? TouristAccountLifecycle.trySupabase();
    _boundAccountId =
        _accountLifecycle?.accountId ?? widget.localDraftStore?.ownerId;
    final storeOwner = widget.localDraftStore?.ownerId;
    if (_accountLifecycle != null &&
        storeOwner != null &&
        storeOwner != _accountLifecycle!.accountId) {
      _accountContextValid = false;
    }
    if (_accountLifecycle != null) {
      _accountSubscription = _accountLifecycle!.changes.listen(
        (_) => _handleAccountLifecycleChange(),
      );
    }
  }

  @override
  void dispose() {
    _startedController.dispose();
    _completedController.dispose();
    _accountSubscription?.cancel();
    super.dispose();
  }

  bool _isAccountCurrent() {
    if (!_accountContextValid) return false;
    final lifecycle = _accountLifecycle;
    if (lifecycle == null) return true;
    if (lifecycle.accountId != _boundAccountId) return false;
    final storeOwner = widget.localDraftStore?.ownerId;
    return storeOwner == null || storeOwner == _boundAccountId;
  }

  bool _isOperationCurrent({
    required int operation,
    required int accountGeneration,
    required String acceptedRecordId,
    required String acceptedRevision,
  }) =>
      mounted &&
      _accountContextValid &&
      operation == _operationGeneration &&
      accountGeneration == _accountGeneration &&
      _isAccountCurrent() &&
      record.id == acceptedRecordId &&
      record.revision == acceptedRevision;

  void _handleAccountLifecycleChange() {
    _accountGeneration++;
    _operationGeneration++;
    if (!mounted) return;
    setState(() {
      _accountContextValid = false;
      _isPreparingReassessment = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: TouristPlanningTheme.light,
      child: Builder(builder: _buildPage),
    );
  }

  Widget _buildPage(BuildContext context) {
    if (!_isAccountCurrent()) {
      if (_accountContextValid) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _handleAccountLifecycleChange();
        });
      }
      return Scaffold(
        appBar: AppBar(title: Text('Itinerary access paused')),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Your account session changed. This accepted itinerary is hidden. Sign in again to reopen your own saved itineraries.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final result = record.qualifiedResult;
    final candidate = _map(result['selectedCandidate']);
    final objectives = _map(candidate['objectives']);
    final days = _list(candidate['days']);
    return Scaffold(
      appBar: AppBar(title: const Text('Accepted itinerary')),
      body: SafeArea(
        child: PlanningContentFrame(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                key: const Key('historical_qualification_notice'),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Restored historical result. Its evidence has not been requalified for current execution.',
                  ),
                ),
              ),
              Text('Approval state: Accepted locally'),
              Text('Approved at: ${record.acceptedAt.toLocal()}'),
              Text('Revision: ${record.revision}'),
              Text('Planning method: ${result['planningMethod']}'),
              Text(
                'Trip starts: ${record.draft.trip.startDate ?? 'Unavailable'}',
              ),
              Text('Trip duration: ${record.draft.trip.durationDays} day(s)'),
              Text(
                'Selected destinations: ${record.draft.stops.where((s) => s.isIncluded).length}',
              ),
              Text(
                'Pre-Booked arrangements: ${record.draft.preBookedReservations.length}',
              ),
              Text(
                'Explicit origin: ${record.draft.trip.origin?.label ?? (record.draft.trip.origin == null ? 'Unavailable' : '${record.draft.trip.origin!.latitude}, ${record.draft.trip.origin!.longitude}')}',
              ),
              Text(
                'Travel mode: ${record.draft.trip.travelMode?.name ?? 'Unavailable'}',
              ),
              Text(
                'Daily start: ${record.draft.trip.dailyStartMinute == null ? 'Unavailable' : _clock(record.draft.trip.dailyStartMinute)}',
              ),
              Text('Feasibility when accepted: ${result['feasibility']}'),
              Text(
                'Total qualified distance: ${_number(objectives['totalDistanceKm'], 'km')}',
              ),
              Text(
                'Total qualified travel: ${_number(objectives['totalTravelMinutes'], 'min')}',
              ),
              Text(
                'Historical mandatory cost: ${_number(candidate['qualifiedMandatoryCostTotal'], result['mandatoryCostCurrency']?.toString() ?? '')}',
              ),
              Text(
                'Maximum budget: ${_number(candidate['effectiveMaximumBudget'], candidate['mandatoryCostCurrency']?.toString() ?? '')}',
              ),
              Text('Remaining budget: ${_remainingBudget(candidate)}'),
              Text(
                'Route source: ${result['routeProviderIdentifier'] ?? 'Unavailable'}',
              ),
              Text('Selection policy: ${result['selectionPolicy']}'),
              if (widget.qualifiedWorkflow != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'To report a timing change, open a review copy and first prepare current qualified evidence. The accepted local revision remains preserved while you review a proposal.',
                    ),
                    OutlinedButton.icon(
                      key: const Key('reassess_accepted_itinerary'),
                      onPressed: _isPreparingReassessment
                          ? null
                          : _openReassessment,
                      icon: _isPreparingReassessment
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(
                        _isPreparingReassessment
                            ? 'Preparing current evidence…'
                            : 'Reassess or report an arrangement update',
                      ),
                    ),
                  ],
                ),
              for (final reservation in record.draft.preBookedReservations)
                ListTile(
                  title: Text(reservation.nameSnapshot),
                  subtitle: Text(
                    'Arrangement ${reservation.id} · ${reservation.type.name} · ${reservation.extensionHistory.length} reported revision(s) · ${reservation.appointmentTime == null ? 'No appointment interval' : '${reservation.appointmentTime!.startsAt.toLocal()} to ${reservation.appointmentTime!.intervalEnd?.toLocal() ?? 'end unavailable'}'}${reservation.accommodationStay == null ? '' : ' · occupancy ${reservation.accommodationStay!.checkInDate}–${reservation.accommodationStay!.checkOutDate}'}',
                  ),
                ),
              for (final stop in record.draft.stops.where(
                (stop) => stop.isIncluded,
              ))
                Text(
                  'Selected ${stop.destination.name} · ${stop.destinationId} · Day ${stop.assignedDay ?? 'unassigned'}',
                ),
              for (final stop in record.draft.stops.where(
                (stop) => stop.isIncluded,
              ))
                ListTile(
                  key: Key('completion_action_${stop.destinationId}'),
                  title: Text('Visit progress: ${stop.destination.name}'),
                  subtitle: Text(
                    record.draft.completedStops.any(
                          (item) => item.destinationId == stop.destinationId,
                        )
                        ? 'Completed (tourist reported)'
                        : 'Not reported complete · Day ${_assignedDay(stop) ?? 'unassigned'}',
                  ),
                  trailing:
                      record.draft.completedStops.any(
                        (item) => item.destinationId == stop.destinationId,
                      )
                      ? const Icon(
                          Icons.check_circle,
                          key: Key('completion_saved'),
                        )
                      : IconButton(
                          key: Key('mark_completed_${stop.destinationId}'),
                          tooltip: 'Report visit completed',
                          icon: const Icon(Icons.check_circle_outline),
                          onPressed: _assignedDay(stop) == null
                              ? null
                              : () => _confirmCompletion(stop.destinationId),
                        ),
                ),
              for (final day in days)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Day ${day['dayNumber']} · ${day['itineraryDate'] ?? 'Date unavailable'}',
                        ),
                        Text(
                          'Workload: ${_number(day['scheduledWorkloadMinutes'], 'min')}',
                        ),
                        Text(
                          'Capacity: ${_number(day['availableCapacityMinutes'], 'min')}',
                        ),
                        Text(
                          'Remaining: ${_number(day['remainingCapacityMinutes'], 'min')}',
                        ),
                        for (final stop in _list(day['stops']))
                          Text(
                            'Stop ${_destinationLabel(record, stop['destinationId']?.toString())} (${stop['destinationId']}): arrive ${_clock(stop['arrivalMinute'])}, scheduled start ${_clock(stop['visitStartMinute'])}, complete/depart ${_clock(stop['visitEndMinute'])} · stay ${_number(stop['visitMinutes'], 'min')}',
                          ),
                        for (final leg in _list(day['routeLegs']))
                          Text(
                            'Route ${leg['from']} → ${leg['to']}: ${_number(leg['distanceKm'], 'km')}, ${_number(leg['durationMinutes'], 'min')} · ${leg['status']} · ${leg['providerIdentifier'] ?? leg['reason']}',
                          ),
                        for (final event in _list(day['protectedCommitments']))
                          Text(
                            'Protected ${event['arrangementId']}: ${event['endpointIdentity']} · ${_clock(event['fixedStartMinute'])}–${_clock(event['fixedEndMinute'])} · wait ${_number(event['requiredWaitingMinutes'], 'min')}',
                          ),
                        for (final event in _list(day['accommodationEvents']))
                          Text(
                            'Accommodation ${event['reservationId']} ${event['kind']}: ${event['semantics']} · arrive ${_clock(event['arrivalMinute'])} · service ${_clock(event['serviceStartMinute'])}–${_clock(event['completionMinute'])}',
                          ),
                        for (final event in _list(day['overnightMovements']))
                          Text(
                            'Overnight movement ${event['fromEndpointIdentity']} → ${event['toEndpointIdentity']}: ${_number(event['distanceKm'], 'km')}, ${_number(event['durationMinutes'], 'min')}',
                          ),
                        for (final diagnostic in _list(day['diagnostics']))
                          Text(
                            '${diagnostic['identity']}: ${diagnostic['explanation']}',
                          ),
                      ],
                    ),
                  ),
                ),
              for (final diagnostic in _list(candidate['constraints']))
                ListTile(
                  title: Text(
                    '${diagnostic['identity']} · ${diagnostic['status']}',
                  ),
                  subtitle: Text('${diagnostic['explanation']}'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openReassessment() async {
    final workflow = widget.qualifiedWorkflow;
    if (!_isAccountCurrent() || workflow == null || _isPreparingReassessment) {
      return;
    }
    final operation = ++_operationGeneration;
    final accountGeneration = _accountGeneration;
    final acceptedRecordId = record.id;
    final acceptedRevision = record.revision;
    final navigator = Navigator.of(context);
    final accepted = record.draft;
    final locallyReported = widget.localDraftStore?.readDraft(accepted.id);
    final saved = locallyReported == null
        ? accepted
        : _carryForwardExtensionHistory(accepted, locallyReported);
    final completedIds = saved.completedStops
        .map((item) => item.destinationId)
        .toSet();
    final editable = ItineraryDraft(
      id: saved.id,
      method: saved.method,
      stage: DraftStage.draftReview,
      createdAt: saved.createdAt,
      updatedAt: saved.updatedAt,
      trip: saved.trip,
      stops: saved.stops
          .map(
            (stop) => completedIds.contains(stop.destinationId)
                ? DraftStop(
                    destinationId: stop.destinationId,
                    destination: stop.destination,
                    selectionOrder: stop.selectionOrder,
                    assignedDay: stop.assignedDay,
                    provenance: stop.provenance,
                    selectedActivityIds: stop.selectedActivityIds,
                    isIncluded: false,
                  )
                : stop,
          )
          .toList(),
      selectedCircuits: saved.selectedCircuits,
      preBookedReservations: saved.preBookedReservations,
      completedStops: saved.completedStops,
      carsRunReference: saved.carsRunReference,
    );
    setState(() => _isPreparingReassessment = true);
    try {
      // A completion report changes the flexible destination set. Prepare
      // fresh qualified evidence for the remaining stops before an extension
      // proposal can be requested; cached evidence from the accepted schedule
      // may still contain a now-protected completed visit.
      final result = await workflow.optimize(editable);
      final reviewDraft = ItineraryDraft(
        id: editable.id,
        method: editable.method,
        stage: editable.stage,
        createdAt: editable.createdAt,
        updatedAt: editable.updatedAt,
        trip: editable.trip,
        stops: editable.stops,
        selectedCircuits: editable.selectedCircuits,
        preBookedReservations: editable.preBookedReservations,
        completedStops: editable.completedStops,
        carsRunReference: editable.carsRunReference,
        optimizationResult: result,
      );
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        acceptedRecordId: acceptedRecordId,
        acceptedRevision: acceptedRevision,
      )) {
        return;
      }
      await navigator.push<ItineraryDraft>(
        MaterialPageRoute<ItineraryDraft>(
          builder: (_) => SystemGeneratedDraftReviewPage(
            draft: reviewDraft,
            qualifiedWorkflow: workflow,
            localDraftStore: widget.localDraftStore,
            sourceAcceptedRevision: acceptedRevision,
            accountLifecycle: _accountLifecycle,
          ),
        ),
      );
    } on Object catch (error) {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        acceptedRecordId: acceptedRecordId,
        acceptedRevision: acceptedRevision,
      )) {
        _showMessage(
          'Current itinerary evidence could not be prepared: $error',
        );
      }
    } finally {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        acceptedRecordId: acceptedRecordId,
        acceptedRevision: acceptedRevision,
      )) {
        setState(() => _isPreparingReassessment = false);
      }
    }
  }

  Future<void> _confirmCompletion(String destinationId) async {
    if (!_isAccountCurrent()) return;
    final operation = ++_operationGeneration;
    final accountGeneration = _accountGeneration;
    final acceptedRecordId = record.id;
    final acceptedRevision = record.revision;
    final stop = record.draft.stops.firstWhere(
      (item) => item.destinationId == destinationId,
    );
    final day = _assignedDay(stop);
    final tripStart = record.draft.trip.startDate;
    if (day == null || tripStart == null) {
      _showMessage('The visit day or trip date is unavailable.');
      return;
    }
    _startedController.clear();
    _completedController.clear();
    final reportedTimes = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Report ${stop.destination.name} completed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter the actual times you report. Planned schedule times are not copied.',
            ),
            TextField(
              key: const Key('actual_visit_started_at'),
              controller: _startedController,
              decoration: const InputDecoration(
                labelText: 'Actual start (HH:mm)',
              ),
            ),
            TextField(
              key: const Key('actual_visit_completed_at'),
              controller: _completedController,
              decoration: const InputDecoration(
                labelText: 'Actual completion (HH:mm)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_tourist_reported_completion'),
            onPressed: () => Navigator.pop(dialogContext, (
              _startedController.text.trim(),
              _completedController.text.trim(),
            )),
            child: const Text('Confirm completion report'),
          ),
        ],
      ),
    );
    if (reportedTimes == null ||
        !_isOperationCurrent(
          operation: operation,
          accountGeneration: accountGeneration,
          acceptedRecordId: acceptedRecordId,
          acceptedRevision: acceptedRevision,
        )) {
      return;
    }
    final started = _reportedInstant(tripStart, day, reportedTimes.$1);
    final completed = _reportedInstant(tripStart, day, reportedTimes.$2);
    if (started == null || completed == null || completed.isBefore(started)) {
      _showMessage('Enter valid actual times in HH:mm order.');
      return;
    }
    try {
      final store =
          widget.localDraftStore ?? await LocalItineraryDraftStore.open();
      if (!_isOperationCurrent(
            operation: operation,
            accountGeneration: accountGeneration,
            acceptedRecordId: acceptedRecordId,
            acceptedRevision: acceptedRevision,
          ) ||
          (store.ownerId != null && store.ownerId != _boundAccountId)) {
        return;
      }
      final updated = await store.recordAcceptedStopCompletion(
        acceptedRecordId: record.id,
        destinationId: stop.destinationId,
        assignedDay: day,
        actualStartedAt: started,
        actualCompletedAt: completed,
      );
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        acceptedRecordId: acceptedRecordId,
        acceptedRevision: acceptedRevision,
      )) {
        setState(() => _record = updated);
      }
    } on Object catch (error) {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        acceptedRecordId: acceptedRecordId,
        acceptedRevision: acceptedRevision,
      )) {
        _showMessage('Could not save completion report: $error');
      }
    }
  }

  ItineraryDraft _carryForwardExtensionHistory(
    ItineraryDraft accepted,
    ItineraryDraft local,
  ) {
    if (local.id != accepted.id) return accepted;
    final localById = {
      for (final item in local.preBookedReservations) item.id: item,
    };
    final reservations = accepted.preBookedReservations.map((item) {
      final historical = localById[item.id];
      if (historical == null ||
          historical.extensionHistory.length < item.extensionHistory.length ||
          !item.extensionHistory.asMap().entries.every(
            (entry) =>
                historical.extensionHistory[entry.key].revisionId ==
                entry.value.revisionId,
          )) {
        return item;
      }
      return PreBookedReservation(
        id: item.id,
        type: item.type,
        nameSnapshot: item.nameSnapshot,
        otherDescription: item.otherDescription,
        establishmentId: item.establishmentId,
        destinationId: item.destinationId,
        locationSnapshot: item.locationSnapshot,
        latitude: item.latitude,
        longitude: item.longitude,
        locationSource: item.locationSource,
        appointmentTime: item.appointmentTime,
        accommodationStay: item.accommodationStay,
        notes: item.notes,
        createdAt: item.createdAt,
        updatedAt: item.updatedAt,
        extensionHistory: historical.extensionHistory,
      );
    }).toList();
    return ItineraryDraft(
      id: accepted.id,
      method: accepted.method,
      stage: accepted.stage,
      createdAt: accepted.createdAt,
      updatedAt: accepted.updatedAt,
      trip: accepted.trip,
      stops: accepted.stops,
      selectedCircuits: accepted.selectedCircuits,
      preBookedReservations: reservations,
      completedStops: accepted.completedStops,
      carsRunReference: accepted.carsRunReference,
      optimizationResult: accepted.optimizationResult,
    );
  }

  DateTime? _reportedInstant(DateTime tripStart, int day, String text) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text);
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return null;
    }
    final localDay = DateTime.utc(
      tripStart.year,
      tripStart.month,
      tripStart.day,
    ).add(Duration(days: day - 1));
    // The accepted schedule uses Asia/Manila (UTC+08:00).
    return DateTime.utc(
      localDay.year,
      localDay.month,
      localDay.day,
      hour - 8,
      minute,
    );
  }

  int? _assignedDay(DraftStop stop) {
    if (stop.assignedDay != null) return stop.assignedDay;
    if (record.draft.trip.durationDays == 1) return 1;
    final candidate = _map(record.qualifiedResult['selectedCandidate']);
    final byDay = _map(candidate['destinationIdsByDay']);
    for (final entry in byDay.entries) {
      if (entry.value is List &&
          (entry.value as List).contains(stop.destinationId)) {
        return int.tryParse(entry.key);
      }
    }
    return null;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  static Map<String, dynamic> _map(Object? value) =>
      value is Map<String, dynamic> ? value : const {};

  static List<Map<String, dynamic>> _list(Object? value) => value is List
      ? value.whereType<Map<String, dynamic>>().toList()
      : const [];

  static String _number(Object? value, String unit) =>
      value is num && value.isFinite
      ? '${value.toStringAsFixed(1)} $unit'
      : 'Unavailable';

  static String _clock(Object? value) {
    if (value is! num || !value.isFinite) return 'Unavailable';
    final minute = value.round();
    return '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  }

  static String _remainingBudget(Map<String, dynamic> candidate) {
    final maximum = candidate['effectiveMaximumBudget'];
    final cost = candidate['qualifiedMandatoryCostTotal'];
    if (maximum is! num ||
        cost is! num ||
        !maximum.isFinite ||
        !cost.isFinite) {
      return 'Unavailable';
    }
    return '${(maximum - cost).toStringAsFixed(2)} ${candidate['mandatoryCostCurrency'] ?? ''}';
  }

  static String _destinationLabel(
    LocalAcceptedItineraryRecord record,
    String? id,
  ) =>
      record.draft.stops
          .where((stop) => stop.destinationId == id)
          .firstOrNull
          ?.destination
          .name ??
      'Unknown destination';
}

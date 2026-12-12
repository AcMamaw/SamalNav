import 'dart:async';

import 'package:flutter/material.dart';

import '../../algorithms/qualified_moga_workflow_service.dart';
import '../../algorithms/dynamic_self_healing_disruption_evidence.dart';
import '../../algorithms/dynamic_self_healing_assessments.dart';
import '../../algorithms/dynamic_self_healing_recovery_orchestrator.dart';
import '../../algorithms/qualified_moga_optimizer.dart';
import '../../models/itinerary_draft.dart';
import '../../models/dsh_local_notification.dart';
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

  const LocalAcceptedItineraryReviewPage({
    super.key,
    required this.record,
    this.qualifiedWorkflow,
    this.localDraftStore,
    this.accountLifecycle,
    this.dshRecoveryOrchestrator,
    this.dshRecoveryOptimizationPlanFactory,
    this.revalidateDshProposal,
    this.reassessWeather,
  });

  @override
  State<LocalAcceptedItineraryReviewPage> createState() =>
      _LocalAcceptedItineraryReviewPageState();
}

class _LocalAcceptedItineraryReviewPageState
    extends State<LocalAcceptedItineraryReviewPage>
    with WidgetsBindingObserver {
  late LocalAcceptedItineraryRecord _record;
  final TextEditingController _startedController = TextEditingController();
  final TextEditingController _completedController = TextEditingController();
  final TextEditingController _dshActualElapsedController =
      TextEditingController();
  final TextEditingController _dshRemainingTravelController =
      TextEditingController();
  bool _isPreparingReassessment = false;
  TouristAccountLifecycle? _accountLifecycle;
  StreamSubscription<void>? _accountSubscription;
  String? _boundAccountId;
  int _accountGeneration = 0;
  int _operationGeneration = 0;
  bool _accountContextValid = true;
  DshRecoveryResult? _dshResult;
  DshRecoveryProposal? _pendingDshProposal;
  bool _dshBusy = false;
  final Set<String> _confirmedDshAuthorizations = {};

  LocalAcceptedItineraryRecord get record => _record;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.removeObserver(this);
    _startedController.dispose();
    _completedController.dispose();
    _dshActualElapsedController.dispose();
    _dshRemainingTravelController.dispose();
    _accountSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.reassessWeather != null &&
        !_dshBusy &&
        _isAccountCurrent()) {
      unawaited(_reassessWeather());
    }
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

  DshRecoveryOrchestrator _orchestratorFor(
    LocalItineraryDraftRepository store,
  ) =>
      widget.dshRecoveryOrchestrator ??
      DshRecoveryOrchestrator(
        currentStateReader: _ReviewPageDshStateReader(
          store: store,
          itineraryId: record.draft.id,
          activeAccountId: () => _accountLifecycle?.accountId ?? store.ownerId,
        ),
        qualifiedMogaWorkflow: widget.qualifiedWorkflow,
        optimizationPlanFactory: widget.dshRecoveryOptimizationPlanFactory,
      );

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
              _dshEntryControls(),
              if (_pendingDshProposal != null)
                _dshProposalReview(_pendingDshProposal!),
              if (_dshResult != null) _dshAssessmentSummary(_dshResult!),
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

  Widget _dshEntryControls() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Report or reassess a disruption'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('report_travel_delay'),
              onPressed: _dshBusy ? null : _reportTravelDelay,
              icon: const Icon(Icons.schedule),
              label: const Text('Report travel delay'),
            ),
            OutlinedButton.icon(
              key: const Key('reassess_weather'),
              onPressed: widget.reassessWeather == null || _dshBusy
                  ? null
                  : _reassessWeather,
              icon: const Icon(Icons.cloud_outlined),
              label: Text(
                widget.reassessWeather == null
                    ? 'Weather reassessment unavailable: no qualified policy/provider'
                    : 'Reassess weather',
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _qualifiedRouteLegs() {
    final candidate = _map(record.qualifiedResult['selectedCandidate']);
    return [
      for (final day in _list(candidate['days']))
        for (final leg in _list(day['routeLegs']))
          if (leg['status'] == 'qualified' &&
              leg['identity'] is String &&
              leg['from'] is String &&
              leg['to'] is String &&
              leg['durationMinutes'] is num &&
              (leg['durationMinutes'] as num).isFinite &&
              (leg['durationMinutes'] as num) >= 0)
            leg,
    ];
  }

  Future<void> _reportTravelDelay() async {
    final routeLegs = _qualifiedRouteLegs();
    if (routeLegs.isEmpty || !_isAccountCurrent()) {
      _showMessage(
        'A qualified directed route segment and active account are required to report a delay.',
      );
      return;
    }
    _dshActualElapsedController.clear();
    _dshRemainingTravelController.clear();
    String? selectedIdentity = routeLegs.first['identity'] as String;
    bool remainingExcludesStopsAndWaits = false;
    final input = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: const Text('Report travel delay'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'This report is tourist-provided and is not GPS-verified. Use one timing reference for actual and planned elapsed travel.',
                ),
                DropdownButtonFormField<String>(
                  key: const Key('dsh_delay_segment'),
                  initialValue: selectedIdentity,
                  items: [
                    for (final leg in routeLegs)
                      DropdownMenuItem(
                        value: leg['identity'] as String,
                        child: Text('${leg['from']} → ${leg['to']}'),
                      ),
                  ],
                  onChanged: (value) =>
                      updateDialog(() => selectedIdentity = value),
                  decoration: const InputDecoration(labelText: 'Route segment'),
                ),
                TextField(
                  key: const Key('dsh_actual_elapsed_minutes'),
                  controller: _dshActualElapsedController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tourist-reported actual elapsed minutes',
                  ),
                ),
                TextField(
                  key: const Key('dsh_remaining_travel_minutes'),
                  controller: _dshRemainingTravelController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Remaining planned travel minutes',
                  ),
                ),
                CheckboxListTile(
                  key: const Key('dsh_remaining_basis_confirmed'),
                  contentPadding: EdgeInsets.zero,
                  value: remainingExcludesStopsAndWaits,
                  onChanged: (value) => updateDialog(
                    () => remainingExcludesStopsAndWaits = value ?? false,
                  ),
                  title: const Text(
                    'Remaining value excludes visits and waiting',
                  ),
                ),
                const Text(
                  'Planned elapsed time comes from the accepted qualified route. The remaining-time value is entered explicitly; it is not inferred from the trip duration.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('submit_tourist_delay'),
              onPressed: () => Navigator.pop(dialogContext, {
                'segment': selectedIdentity,
                'actual': _dshActualElapsedController.text.trim(),
                'remaining': _dshRemainingTravelController.text.trim(),
                'excludes': remainingExcludesStopsAndWaits,
              }),
              child: const Text('Assess report'),
            ),
          ],
        ),
      ),
    );
    if (input == null || !_isAccountCurrent()) return;
    final actualMinutes = double.tryParse(input['actual']! as String);
    final remainingMinutes = double.tryParse(input['remaining']! as String);
    final segmentId = input['segment'] as String?;
    Map<String, dynamic>? leg;
    for (final item in routeLegs) {
      if (item['identity'] == segmentId) {
        leg = item;
        break;
      }
    }
    if (leg == null ||
        actualMinutes == null ||
        remainingMinutes == null ||
        !actualMinutes.isFinite ||
        !remainingMinutes.isFinite ||
        actualMinutes < 0 ||
        remainingMinutes < 0) {
      _showMessage('Enter finite, nonnegative travel times.');
      return;
    }
    final accountId = _boundAccountId;
    if (accountId == null || accountId.trim().isEmpty) {
      _showMessage('An authenticated tourist account is required.');
      return;
    }
    final store =
        widget.localDraftStore ?? await LocalItineraryDraftStore.open();
    if (!_isAccountCurrent() || store.ownerId != accountId) {
      _showMessage('The active local itinerary account changed.');
      return;
    }
    final reportedAt = DateTime.now().toUtc();
    final disruptionId = 'delay:${leg['identity']}';
    final priorVersions = <int>[
      ...record.recoveryHistory
          .where((event) => event['disruptionId'] == disruptionId)
          .map((event) => event['version'])
          .whereType<int>(),
      ...store
          .readDshNotifications()
          .where((item) => item.disruptionId == disruptionId)
          .map((item) => item.disruptionVersion),
    ];
    final version = priorVersions.isEmpty
        ? 1
        : priorVersions.reduce((a, b) => a > b ? a : b) + 1;
    final timingReference = 'accepted-route:${leg['identity']}';
    final identity = DshDisruptionIdentity(
      kind: DshDisruptionKind.touristReportedDelay,
      disruptionId: disruptionId,
      version: version,
      accountId: accountId,
      itineraryId: record.draft.id,
      itineraryRevision: record.revision,
      source: 'Tourist-reported; not externally verified',
      sourceReference: timingReference,
      payloadFingerprint:
          '$actualMinutes|${leg['durationMinutes']}|$remainingMinutes',
      reportedAt: reportedAt,
      observedAt: reportedAt,
    );
    final recoveryContext = DshAcceptedItineraryContext(
      accountId: accountId,
      record: record,
    );
    final delayEvidence = DshDelayEvidence(
      identity: identity,
      affectedStopId: segmentId!,
      fromEndpointIdentity: leg['from'] as String,
      toEndpointIdentity: leg['to'] as String,
      actualReferencePoint: timingReference,
      plannedReferencePoint: timingReference,
      remainingReferencePoint: timingReference,
      remainingBasisExcludesStopsAndWaits: input['excludes'] == true,
      actualElapsed: Duration(microseconds: (actualMinutes * 60000000).round()),
      plannedElapsed: Duration(
        microseconds: (((leg['durationMinutes'] as num).toDouble()) * 60000000)
            .round(),
      ),
      remainingPlannedTravel: Duration(
        microseconds: (remainingMinutes * 60000000).round(),
      ),
      timingSource: 'Tourist-entered timing report',
      timingReference: timingReference,
    );
    final assessment = delayEvidence.assess(context: recoveryContext);
    final impact = const DshAcceptedItineraryImpactAssessor().assess(
      context: recoveryContext,
      identity: identity,
      affectedStopOrSegmentId: segmentId,
      targetQualificationComplete: true,
    );
    final signal = DshRecoverySignal(
      identity: identity,
      impact: impact,
      evidenceFingerprints: [identity.fingerprint],
      delayAssessment: assessment,
      affectedSegmentIds: [segmentId],
    );
    if (!_isAccountCurrent() || store.ownerId != accountId) {
      _showMessage('The active local itinerary account changed.');
      return;
    }
    final orchestrator = _orchestratorFor(store);
    setState(() => _dshBusy = true);
    try {
      final requestId =
          'tourist-delay:$version:${reportedAt.microsecondsSinceEpoch}';
      final result = await orchestrator.assess(
        DshRecoveryRequest(
          requestId: requestId,
          context: recoveryContext,
          signals: [signal],
        ),
      );
      if (!_isAccountCurrent() || !mounted) return;
      setState(() {
        _dshResult = result;
        _pendingDshProposal = result.proposal;
        _confirmedDshAuthorizations.clear();
      });
      await _recordDshResultNotifications(result);
      if (result.proposal == null) {
        await _persistDshDecision(
          proposalId: 'dsh-assessment:${identity.versionKey}',
          status: 'advisory',
          identity: identity,
          findings: result.assessments.map((item) => item.reason).toList(),
          extra: {
            'score': assessment.disruptionScore,
            'band': assessment.band?.name,
            'evidenceProvenance': assessment.provenance
                .map(_provenanceJson)
                .toList(),
          },
        );
      }
    } on Object catch (error) {
      if (mounted && _isAccountCurrent()) {
        _showMessage('Recovery assessment failed: $error');
      }
    } finally {
      if (mounted) setState(() => _dshBusy = false);
    }
  }

  Future<void> _reassessWeather() async {
    final callback = widget.reassessWeather;
    final accountId = _boundAccountId;
    if (callback == null || accountId == null || !_isAccountCurrent()) return;
    final context = DshAcceptedItineraryContext(
      accountId: accountId,
      record: record,
    );
    setState(() => _dshBusy = true);
    final expectedRevision = record.revision;
    final expectedItineraryId = record.draft.id;
    try {
      final result = await callback(context);
      if (!mounted ||
          !_isAccountCurrent() ||
          record.revision != expectedRevision ||
          record.draft.id != expectedItineraryId) {
        return;
      }
      if (result == null) {
        _showMessage(
          'Weather reassessment returned no current qualified result.',
        );
        return;
      }
      final qualified =
          result.assessments.isNotEmpty &&
          result.assessments.every(
            (assessment) =>
                assessment.identity.isValid &&
                assessment.identity.kind ==
                    DshDisruptionKind.qualifiedWeather &&
                DshAcceptedItineraryContext(
                  accountId: accountId,
                  record: record,
                ).matches(assessment.identity) &&
                assessment.evidenceProvenance.isNotEmpty,
          );
      if (!qualified) {
        _showMessage(
          result.diagnostics.isEmpty
              ? 'Weather reassessment returned no qualified, current evidence.'
              : 'Weather reassessment unavailable: ${result.diagnostics.join(' ')}',
        );
        return;
      }
      setState(() {
        _dshResult = result;
        _pendingDshProposal = result.proposal;
        _confirmedDshAuthorizations.clear();
      });
      await _recordDshResultNotifications(result);
      if (result.proposal == null) {
        _showMessage(result.diagnostics.join(' '));
      }
    } on Object catch (error) {
      if (mounted && _isAccountCurrent()) {
        _showMessage('Weather evidence is unavailable: $error');
      }
    } finally {
      if (mounted) setState(() => _dshBusy = false);
    }
  }

  Widget _dshAssessmentSummary(DshRecoveryResult result) => Card(
    key: const Key('dsh_assessment_result'),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Recovery assessment: ${result.status.name}'),
          for (final item in result.assessments)
            Text(
              '${item.action.name}: ${item.reason}'
              '${item.reportedDelay == null ? '' : ' · reported delay ${item.reportedDelay!.inMinutes} min'}',
            ),
          for (final item in result.assessments)
            for (final evidence in item.evidenceProvenance)
              Text('Evidence: ${evidence.source} · ${evidence.reference}'),
          for (final item in result.diagnostics) Text(item),
          if (result.proposal == null &&
              result.unavailableCapabilities.isNotEmpty)
            Text('Unavailable: ${result.unavailableCapabilities.join(', ')}'),
        ],
      ),
    ),
  );

  Widget _dshProposalReview(DshRecoveryProposal proposal) {
    final mayApprove =
        proposal.eligibleForLaterApproval &&
        proposal.feasibility == MogaFeasibility.feasible &&
        proposal.missingEvidence.isEmpty &&
        proposal.protectedConflictIds.isEmpty &&
        widget.revalidateDshProposal != null &&
        proposal.requiredTouristAuthorizations.every(
          _confirmedDshAuthorizations.contains,
        );
    return Card(
      key: const Key('dsh_recovery_proposal_review'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Review proposed recovery'),
            Text('Proposal: ${proposal.proposalId}'),
            Text('Source accepted revision: ${proposal.sourceRevision}'),
            Text('Feasibility: ${proposal.feasibility.name}'),
            Text('Affected days: ${proposal.affectedDays.join(', ')}'),
            Text('Affected stops: ${proposal.affectedStopIds.join(', ')}'),
            Text(
              'Disruption versions: ${proposal.disruptionVersionKeys.join(', ')}',
            ),
            for (final evidence in proposal.evidenceProvenance)
              Text(
                'Evidence: ${evidence.source} · ${evidence.reference} · ${evidence.observedAt?.toLocal() ?? 'time unavailable'}',
              ),
            for (final reason in proposal.reasons) Text('Reason: $reason'),
            for (final change in proposal.proposedChanges)
              Text('Change: $change'),
            Text(
              'Original travel: ${_number(proposal.originalTotals.travelMinutes, 'min')}',
            ),
            Text(
              'Proposed travel: ${_number(proposal.proposedTotals.travelMinutes, 'min')}',
            ),
            Text(
              'Original distance: ${_number(proposal.originalTotals.distanceKm, 'km')}',
            ),
            Text(
              'Proposed distance: ${_number(proposal.proposedTotals.distanceKm, 'km')}',
            ),
            Text(
              'Original stay: ${_number(proposal.originalTotals.visitMinutes, 'min')}',
            ),
            Text(
              'Proposed stay: ${_number(proposal.proposedTotals.visitMinutes, 'min')}',
            ),
            Text(
              'Original waiting: ${_number(proposal.originalTotals.waitingMinutes, 'min')}',
            ),
            Text(
              'Proposed waiting: ${_number(proposal.proposedTotals.waitingMinutes, 'min')}',
            ),
            Text(
              'Original cost: ${_number(proposal.originalTotals.mandatoryCost, proposal.originalTotals.currency ?? '')}',
            ),
            Text(
              'Proposed cost: ${_number(proposal.proposedTotals.mandatoryCost, proposal.proposedTotals.currency ?? '')}',
            ),
            Text(
              'Protected commitments: ${proposal.protectedArrangementIds.join(', ')}',
            ),
            for (final reservation in proposal.protectedCommitments)
              Text(
                'Protected externally booked item: ${reservation.nameSnapshot} · ${reservation.type.name} · unchanged by this proposal',
              ),
            if (proposal.protectedConflictIds.isNotEmpty)
              Text('Conflicts: ${proposal.protectedConflictIds.join(', ')}'),
            for (final day in _list(proposal.originalSchedule['days']))
              Text(
                'Original Day ${day['dayNumber']}: ${_list(day['stops']).map((stop) => stop['destinationId']).join(', ')}',
              ),
            for (final day in proposal.proposedSchedule)
              Text(
                'Proposed Day ${day.dayNumber}: ${day.destinationIds.join(', ')}',
              ),
            for (final missing in proposal.missingEvidence)
              Text('Missing evidence: $missing'),
            for (final authorization in proposal.requiredTouristAuthorizations)
              CheckboxListTile(
                key: Key('dsh_authorize_${authorization.hashCode}'),
                contentPadding: EdgeInsets.zero,
                value: _confirmedDshAuthorizations.contains(authorization),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _confirmedDshAuthorizations.add(authorization);
                  } else {
                    _confirmedDshAuthorizations.remove(authorization);
                  }
                }),
                title: Text(authorization),
              ),
            if (widget.revalidateDshProposal == null)
              const Text(
                'Approval unavailable: no current-evidence revalidator is configured.',
              ),
            Row(
              children: [
                FilledButton(
                  key: const Key('approve_dsh_recovery'),
                  onPressed: mayApprove && !_dshBusy
                      ? () => _decideDsh(proposal, approve: true)
                      : null,
                  child: const Text('Approve proposed changes'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('reject_dsh_recovery'),
                  onPressed: _dshBusy
                      ? null
                      : () => _decideDsh(proposal, approve: false),
                  child: const Text('Reject proposal'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decideDsh(
    DshRecoveryProposal proposal, {
    required bool approve,
  }) async {
    final store =
        widget.localDraftStore ?? await LocalItineraryDraftStore.open();
    final accountId = _boundAccountId;
    if (accountId == null || !_isAccountCurrent()) {
      _showMessage('Local approval storage or account context is unavailable.');
      return;
    }
    final orchestrator = _orchestratorFor(store);
    setState(() => _dshBusy = true);
    final generation = _accountGeneration;
    final operation = ++_operationGeneration;
    final sourceRecordId = record.id;
    try {
      final currentContext = await orchestrator.currentStateReader
          .readCurrentAcceptedContext();
      if (generation != _accountGeneration ||
          !_isOperationCurrent(
            operation: operation,
            accountGeneration: generation,
            acceptedRecordId: sourceRecordId,
            acceptedRevision: proposal.sourceRevision,
          ) ||
          currentContext == null ||
          currentContext.accountId != accountId ||
          currentContext.itineraryId != proposal.itineraryId ||
          currentContext.revision != proposal.sourceRevision ||
          proposal.accountId != accountId) {
        throw StateError(
          'The proposal is stale or belongs to another account or itinerary.',
        );
      }
      if (approve) {
        if (!proposal.eligibleForLaterApproval ||
            proposal.feasibility != MogaFeasibility.feasible ||
            proposal.missingEvidence.isNotEmpty ||
            proposal.protectedConflictIds.isNotEmpty) {
          throw StateError(
            'Only a current, fully qualified Feasible proposal can be approved.',
          );
        }
        if (!proposal.requiredTouristAuthorizations.every(
          _confirmedDshAuthorizations.contains,
        )) {
          throw StateError(
            'Confirm each listed authorization before approval.',
          );
        }
        final validator = widget.revalidateDshProposal;
        if (validator == null || !await validator(proposal, currentContext)) {
          throw StateError(
            'Current proposal evidence could not be requalified.',
          );
        }
      }
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: generation,
        acceptedRecordId: sourceRecordId,
        acceptedRevision: proposal.sourceRevision,
      )) {
        throw StateError('The tourist account or accepted revision changed.');
      }
      final decidedAt = DateTime.now().toUtc();
      final updated = await store.recordDshRecoveryDecision(
        acceptedRecordId: sourceRecordId,
        expectedCurrentRevision: proposal.sourceRevision,
        proposalId: proposal.proposalId,
        decision: _proposalDecisionJson(
          proposal,
          status: approve ? 'approved' : 'rejected',
          decidedAt: decidedAt,
          evidenceRevalidated: approve,
          authorizationConfirmed: approve,
        ),
        decidedAt: decidedAt,
        approvedDraft: approve ? proposal.proposedDraft : null,
      );
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: generation,
        acceptedRecordId: sourceRecordId,
        acceptedRevision: proposal.sourceRevision,
      )) {
        return;
      }
      setState(() {
        _record = updated;
        _pendingDshProposal = null;
      });
      await _recordProposalDecisionNotification(
        proposal,
        approved: approve,
        createdAt: decidedAt,
      );
      _showMessage(
        approve
            ? 'Reviewed proposal applied as a new local accepted revision.'
            : 'Proposal rejected; accepted itinerary retained.',
      );
    } on Object catch (error) {
      if (mounted && _isAccountCurrent()) {
        await _recordProposalFailureNotification(proposal, error);
        _showMessage(
          'Could not ${approve ? 'approve' : 'reject'} proposal: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _dshBusy = false);
    }
  }

  Future<void> _persistDshDecision({
    required String proposalId,
    required String status,
    required DshDisruptionIdentity identity,
    required List<String> findings,
    Map<String, Object?> extra = const {},
  }) async {
    final store =
        widget.localDraftStore ?? await LocalItineraryDraftStore.open();
    final accountId = _boundAccountId;
    if (accountId == null || !_isAccountCurrent()) return;
    try {
      final now = DateTime.now().toUtc();
      final updated = await store.recordDshRecoveryDecision(
        acceptedRecordId: record.id,
        expectedCurrentRevision: record.revision,
        proposalId: proposalId,
        decidedAt: now,
        decision: {
          'proposalId': proposalId,
          'status': status,
          'accountId': accountId,
          'itineraryId': record.draft.id,
          'sourceRevision': record.revision,
          'disruptionId': identity.disruptionId,
          'version': identity.version,
          'disruptionVersionKeys': [identity.versionKey],
          'evidenceFingerprints': [identity.fingerprint],
          'findings': findings,
          'decidedAt': now.toIso8601String(),
          ...extra,
        },
      );
      if (mounted && _isAccountCurrent()) setState(() => _record = updated);
    } on Object catch (error) {
      if (mounted && _isAccountCurrent()) {
        _showMessage('Assessment history could not be saved locally: $error');
      }
    }
  }

  Future<void> _recordDshResultNotifications(DshRecoveryResult result) async {
    final accountId = _boundAccountId;
    if (accountId == null || !_isAccountCurrent()) return;
    final store =
        widget.localDraftStore ?? await LocalItineraryDraftStore.open();
    if (store.ownerId != accountId || !_isAccountCurrent()) return;
    final now = DateTime.now().toUtc();
    final knownVersions = store.readDshNotifications();
    for (final assessment in result.assessments) {
      final identity = assessment.identity;
      if (!identity.isValid ||
          identity.accountId != accountId ||
          identity.itineraryId != record.draft.id ||
          identity.itineraryRevision != record.revision) {
        continue;
      }
      if (result.status == DshRecoveryRequestStatus.duplicate) continue;
      final latestKnownVersion = knownVersions
          .where((item) => item.disruptionId == identity.disruptionId)
          .map((item) => item.disruptionVersion)
          .fold<int>(0, (latest, value) => value > latest ? value : latest);
      final proposalMatches =
          result.proposal == null ||
          (result.proposal!.accountId == accountId &&
              result.proposal!.itineraryId == record.draft.id &&
              result.proposal!.sourceRevision == record.revision);
      final kind = identity.version < latestKnownVersion
          ? DshLocalNotificationKind.superseded
          : result.proposal != null && proposalMatches
          ? DshLocalNotificationKind.proposalAvailable
          : switch (result.status) {
              DshRecoveryRequestStatus.superseded ||
              DshRecoveryRequestStatus.stale =>
                DshLocalNotificationKind.superseded,
              DshRecoveryRequestStatus.unavailable ||
              DshRecoveryRequestStatus.conflicting =>
                DshLocalNotificationKind.proposalUnavailable,
              _ => DshLocalNotificationKind.reassessment,
            };
      final details = <String>[
        assessment.reason,
        ...assessment.diagnostics,
        ...result.diagnostics,
      ].where((value) => value.trim().isNotEmpty).toSet().join(' ');
      final message = switch (kind) {
        DshLocalNotificationKind.proposalAvailable =>
          'A recovery proposal is available in the current review session. $details',
        DshLocalNotificationKind.superseded =>
          'This reassessment was superseded or is stale. $details',
        DshLocalNotificationKind.proposalUnavailable =>
          'A current recovery proposal is unavailable. $details',
        _ => details.isEmpty ? 'Reassessment completed.' : details,
      };
      final proposal = result.proposal;
      final notification = DshLocalNotification(
        id: DshLocalNotification.stableId(
          accountId: accountId,
          itineraryId: record.draft.id,
          itineraryRevision: identity.itineraryRevision,
          disruptionId: identity.disruptionId,
          disruptionVersion: identity.version,
          kind: kind,
          proposalId: proposal?.proposalId,
        ),
        accountId: accountId,
        itineraryId: record.draft.id,
        itineraryRevision: identity.itineraryRevision,
        disruptionId: identity.disruptionId,
        disruptionVersion: identity.version,
        evidenceFingerprint: identity.fingerprint,
        kind: kind,
        title: switch (kind) {
          DshLocalNotificationKind.proposalAvailable =>
            'Recovery proposal available',
          DshLocalNotificationKind.superseded =>
            'Reassessment is no longer current',
          DshLocalNotificationKind.proposalUnavailable =>
            'Recovery proposal unavailable',
          _ => 'Disruption reassessment completed',
        },
        message: message,
        source: identity.source,
        createdAt: now,
        proposalId: proposal?.proposalId,
      );
      try {
        await store.saveDshNotification(notification);
      } on Object catch (error) {
        if (mounted && _isAccountCurrent()) {
          _showMessage(
            'The assessment is available, but its local notification could not be saved: $error',
          );
        }
      }
      if (!_isAccountCurrent()) return;
    }
  }

  Future<void> _recordProposalDecisionNotification(
    DshRecoveryProposal proposal, {
    required bool approved,
    required DateTime createdAt,
  }) async {
    final accountId = _boundAccountId;
    if (accountId == null || !_isAccountCurrent()) return;
    final store =
        widget.localDraftStore ?? await LocalItineraryDraftStore.open();
    if (store.ownerId != accountId || !_isAccountCurrent()) return;
    final kind = approved
        ? DshLocalNotificationKind.approved
        : DshLocalNotificationKind.rejected;
    for (final versionKey in proposal.disruptionVersionKeys) {
      final parts = versionKey.split(':');
      if (parts.length < 3 || int.tryParse(parts.last) == null) continue;
      final disruptionId = parts.sublist(1, parts.length - 1).join(':');
      final version = int.parse(parts.last);
      if (disruptionId.isEmpty || version < 1) continue;
      final notification = DshLocalNotification(
        id: DshLocalNotification.stableId(
          accountId: accountId,
          itineraryId: proposal.itineraryId,
          itineraryRevision: proposal.sourceRevision,
          disruptionId: disruptionId,
          disruptionVersion: version,
          kind: kind,
          proposalId: proposal.proposalId,
        ),
        accountId: accountId,
        itineraryId: proposal.itineraryId,
        itineraryRevision: proposal.sourceRevision,
        disruptionId: disruptionId,
        disruptionVersion: version,
        evidenceFingerprint: proposal.evidenceFingerprints.join('|'),
        kind: kind,
        title: approved ? 'Recovery approved' : 'Recovery rejected',
        message: approved
            ? 'The reviewed feasible proposal was applied as a new local itinerary revision.'
            : 'The proposal was rejected. The accepted itinerary remains unchanged.',
        source: 'Tourist review of qualified MO-GA recovery proposal',
        createdAt: createdAt.toUtc(),
        proposalId: proposal.proposalId,
      );
      try {
        await store.saveDshNotification(notification);
      } on Object catch (error) {
        if (mounted && _isAccountCurrent()) {
          _showMessage(
            'The decision was saved, but its local notification could not be saved: $error',
          );
        }
      }
      if (!_isAccountCurrent()) return;
    }
  }

  Future<void> _recordProposalFailureNotification(
    DshRecoveryProposal proposal,
    Object error,
  ) async {
    final accountId = _boundAccountId;
    if (accountId == null || !_isAccountCurrent()) return;
    final store =
        widget.localDraftStore ?? await LocalItineraryDraftStore.open();
    if (store.ownerId != accountId || !_isAccountCurrent()) return;
    final detail = error.toString();
    final stale =
        detail.toLowerCase().contains('stale') ||
        detail.toLowerCase().contains('revision') ||
        detail.toLowerCase().contains('supersed');
    final kind = stale
        ? DshLocalNotificationKind.superseded
        : DshLocalNotificationKind.proposalUnavailable;
    for (final versionKey in proposal.disruptionVersionKeys) {
      final parts = versionKey.split(':');
      if (parts.length < 3 || int.tryParse(parts.last) == null) continue;
      final disruptionId = parts.sublist(1, parts.length - 1).join(':');
      final version = int.parse(parts.last);
      if (disruptionId.isEmpty || version < 1) continue;
      final notification = DshLocalNotification(
        id: DshLocalNotification.stableId(
          accountId: accountId,
          itineraryId: proposal.itineraryId,
          itineraryRevision: proposal.sourceRevision,
          disruptionId: disruptionId,
          disruptionVersion: version,
          kind: kind,
          proposalId: proposal.proposalId,
        ),
        accountId: accountId,
        itineraryId: proposal.itineraryId,
        itineraryRevision: proposal.sourceRevision,
        disruptionId: disruptionId,
        disruptionVersion: version,
        evidenceFingerprint: proposal.evidenceFingerprints.join('|'),
        kind: kind,
        title: stale
            ? 'Recovery proposal superseded'
            : 'Recovery proposal unavailable',
        message: 'The proposal was not applied: $detail',
        source: proposal.evidenceProvenance.isEmpty
            ? 'Qualified recovery proposal review'
            : proposal.evidenceProvenance.first.source,
        createdAt: DateTime.now().toUtc(),
        proposalId: proposal.proposalId,
      );
      try {
        await store.saveDshNotification(notification);
      } on Object {
        // The review page still reports the failure; notification storage is
        // a separate best-effort local presentation path.
      }
      if (!_isAccountCurrent()) return;
    }
  }

  Map<String, Object?> _proposalDecisionJson(
    DshRecoveryProposal proposal, {
    required String status,
    required DateTime decidedAt,
    required bool evidenceRevalidated,
    required bool authorizationConfirmed,
  }) => {
    'proposalId': proposal.proposalId,
    'status': status,
    'accountId': proposal.accountId,
    'itineraryId': proposal.itineraryId,
    'sourceRevision': proposal.sourceRevision,
    'disruptionVersionKeys': proposal.disruptionVersionKeys,
    'evidenceFingerprints': proposal.evidenceFingerprints,
    'evidenceProvenance': proposal.evidenceProvenance
        .map(_provenanceJson)
        .toList(),
    'affectedStopIds': proposal.affectedStopIds,
    'affectedSegmentIds': proposal.affectedSegmentIds,
    'affectedDays': proposal.affectedDays,
    'protectedArrangementIds': proposal.protectedArrangementIds,
    'protectedConflictIds': proposal.protectedConflictIds,
    'completedStopIds': proposal.completedStopIds,
    'feasibility': proposal.feasibility.name,
    'eligibleForApproval': proposal.eligibleForLaterApproval,
    'evidenceRevalidated': evidenceRevalidated,
    'authorizationConfirmed': authorizationConfirmed,
    'originalSchedule': proposal.originalSchedule,
    'proposedSchedule': proposal.proposedSchedule
        .map(
          (day) => {
            'dayNumber': day.dayNumber,
            'date': day.date?.toIso8601String(),
            'destinationIds': day.destinationIds,
            'travelKm': day.travelKm,
            'travelMinutes': day.travelMinutes,
            'visitMinutes': day.visitMinutes,
            'waitingMinutes': day.waitingMinutes,
            'workloadMinutes': day.scheduledWorkloadMinutes,
            'remainingCapacityMinutes': day.remainingCapacityMinutes,
            'routeEvidenceReferences': day.routeEvidenceReferences,
            'stops': day.stops
                .map(
                  (stop) => {
                    'destinationId': stop.destinationId,
                    'arrivalMinute': stop.arrivalMinute,
                    'visitStartMinute': stop.visitStartMinute,
                    'visitEndMinute': stop.visitEndMinute,
                    'travelMinutes': stop.travelMinutes,
                    'visitMinutes': stop.visitMinutes,
                    'waitingMinutes': stop.waitingMinutes,
                  },
                )
                .toList(),
          },
        )
        .toList(),
    'originalTotals': _totalsJson(proposal.originalTotals),
    'proposedTotals': _totalsJson(proposal.proposedTotals),
    'reasons': proposal.reasons,
    'diagnostics': proposal.diagnostics,
    'missingEvidence': proposal.missingEvidence,
    'requiredTouristAuthorizations': proposal.requiredTouristAuthorizations,
    'planningMethod': proposal.planningMethod.name,
    'carsRunReference': proposal.carsRunReference,
    'createdAt': proposal.createdAt.toIso8601String(),
    'decidedAt': decidedAt.toIso8601String(),
    'candidateQualificationPolicyId': proposal.candidateQualificationPolicyId,
    'candidateEvidenceFingerprints': proposal.candidateEvidenceFingerprints,
    'optimizationContextPolicyId': proposal.optimizationContextPolicyId,
    'optimizationContextEvidenceFingerprints':
        proposal.optimizationContextEvidenceFingerprints,
    'proposedChanges': proposal.proposedChanges,
  };

  Map<String, Object?> _provenanceJson(DshEvidenceProvenance item) => {
    'source': item.source,
    'reference': item.reference,
    'observedAt': item.observedAt?.toUtc().toIso8601String(),
  };

  Map<String, Object?> _totalsJson(DshRecoveryTotals totals) => {
    'distanceKm': totals.distanceKm,
    'travelMinutes': totals.travelMinutes,
    'visitMinutes': totals.visitMinutes,
    'waitingMinutes': totals.waitingMinutes,
    'mandatoryCost': totals.mandatoryCost,
    'currency': totals.currency,
  };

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

  static Map<String, dynamic> _map(Object? value) => value is Map
      ? Map<String, dynamic>.from(
          value.map((key, item) => MapEntry(key.toString(), item)),
        )
      : const {};

  static List<Map<String, dynamic>> _list(Object? value) => value is List
      ? value
            .whereType<Map>()
            .map(
              (item) => Map<String, dynamic>.from(
                item.map((key, entry) => MapEntry(key.toString(), entry)),
              ),
            )
            .toList()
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

class _ReviewPageDshStateReader implements DshRecoveryCurrentStateReader {
  _ReviewPageDshStateReader({
    required this.store,
    required this.itineraryId,
    required String? Function() activeAccountId,
  }) : _activeAccountId = activeAccountId;

  final LocalItineraryDraftRepository store;
  final String itineraryId;
  final String? Function() _activeAccountId;

  @override
  String? get activeAccountId => _activeAccountId();

  @override
  Future<DshAcceptedItineraryContext?> readCurrentAcceptedContext() async {
    final accountId = activeAccountId;
    if (accountId == null || accountId.isEmpty || store.ownerId != accountId) {
      return null;
    }
    final current =
        store
            .readAcceptedItineraries()
            .where((item) => item.draft.id == itineraryId)
            .toList()
          ..sort((a, b) => b.acceptedAt.compareTo(a.acceptedAt));
    if (current.isEmpty) return null;
    return DshAcceptedItineraryContext(
      accountId: accountId,
      record: current.first,
    );
  }
}

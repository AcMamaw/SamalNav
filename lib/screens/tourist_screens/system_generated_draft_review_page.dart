import 'dart:async';

import 'package:flutter/material.dart';

import '../../algorithms/manual_selection_moga_adapter.dart';
import '../../algorithms/qualified_moga_workflow_service.dart';
import '../../algorithms/qualified_moga_optimizer.dart';
import '../../algorithms/pre_booked_extension_reassessment.dart';
import '../../config/routes.dart';
import '../../models/itinerary_draft.dart';
import '../../models/destination_record.dart';
import '../../models/pre_booked_reservation.dart';
import '../../services/establishment_directory_repository.dart';
import '../../services/local_itinerary_draft_store.dart';
import '../../services/tourist_account_lifecycle.dart';
import '../../theme/tourist_planning_theme.dart';
import '../../widgets/planning_content_frame.dart';
import 'pre_booked_reservations_page.dart';

typedef SystemDraftOptimizer =
    FutureOr<DraftOptimizationResult> Function(ItineraryDraft readyDraft);

/// Reviews a tourist-selected CARS draft and runs MO-GA only on explicit ask.
class SystemGeneratedDraftReviewPage extends StatefulWidget {
  final ItineraryDraft draft;
  final SystemDraftOptimizer? optimizer;
  final QualifiedMogaWorkflowService? qualifiedWorkflow;
  final LocalItineraryDraftRepository? localDraftStore;
  final String? sourceAcceptedRevision;
  final TouristAccountLifecycle? accountLifecycle;
  final List<DestinationRecord> destinationsForReservations;
  final ValueChanged<List<PreBookedReservation>>? onReservationsChanged;
  final EstablishmentDirectoryRepository establishmentDirectoryRepository;

  const SystemGeneratedDraftReviewPage({
    super.key,
    required this.draft,
    this.optimizer,
    this.qualifiedWorkflow,
    this.localDraftStore,
    this.sourceAcceptedRevision,
    this.accountLifecycle,
    this.destinationsForReservations = const [],
    this.onReservationsChanged,
    this.establishmentDirectoryRepository =
        const UnconfiguredEstablishmentDirectoryRepository(),
  });

  @override
  State<SystemGeneratedDraftReviewPage> createState() =>
      _SystemGeneratedDraftReviewPageState();
}

class _SystemGeneratedDraftReviewPageState
    extends State<SystemGeneratedDraftReviewPage> {
  late ItineraryDraft _draft = widget.draft;
  bool _isOptimizing = false;
  bool _isReassessingExtension = false;
  bool _isSavingAccepted = false;
  String? _acceptedSaveMessage;
  String? _error;
  PreBookedExtensionReassessmentProposal? _extensionProposal;
  ItineraryDraft? _extensionAssessmentSource;
  TouristAccountLifecycle? _accountLifecycle;
  StreamSubscription<void>? _accountSubscription;
  String? _boundAccountId;
  int _accountGeneration = 0;
  int _operationGeneration = 0;
  bool _accountContextValid = true;

  @override
  void initState() {
    super.initState();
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
    _accountSubscription?.cancel();
    super.dispose();
  }

  int _beginOperation() => ++_operationGeneration;

  bool _isAccountCurrent() {
    final lifecycle = _accountLifecycle;
    if (!_accountContextValid || lifecycle == null) {
      return _accountContextValid;
    }
    if (lifecycle.accountId != _boundAccountId) return false;
    final storeOwner = widget.localDraftStore?.ownerId;
    return storeOwner == null || storeOwner == _boundAccountId;
  }

  bool _isOperationCurrent({
    required int operation,
    required int accountGeneration,
    required String itineraryId,
  }) =>
      mounted &&
      operation == _operationGeneration &&
      accountGeneration == _accountGeneration &&
      _isAccountCurrent() &&
      _draft.id == itineraryId;

  void _handleAccountLifecycleChange() {
    _accountGeneration++;
    _operationGeneration++;
    if (!mounted) return;
    setState(() {
      _accountContextValid = false;
      _isOptimizing = false;
      _isReassessingExtension = false;
      _isSavingAccepted = false;
      _extensionProposal = null;
      _extensionAssessmentSource = null;
      _error =
          'Your account session changed. Reopen this itinerary after signing in again.';
    });
  }

  Future<bool> _saveReportedExtensionHistory({
    required int operation,
    required int accountGeneration,
    required String itineraryId,
  }) async {
    try {
      final store =
          widget.localDraftStore ?? await LocalItineraryDraftStore.open();
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return false;
      }
      if (store.ownerId != null && store.ownerId != _boundAccountId) {
        throw StateError('The local itinerary belongs to another account.');
      }
      await store.saveDraft(_draft);
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        setState(() => _error = 'Extension history saved on this device.');
      }
      return _isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      );
    } on Object catch (error) {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        setState(() => _error = 'Could not save extension history: $error');
      }
      return false;
    }
  }

  Future<void> _saveReportedExtensionHistoryFromButton() async {
    if (!_isAccountCurrent()) return;
    final operation = _beginOperation();
    await _saveReportedExtensionHistory(
      operation: operation,
      accountGeneration: _accountGeneration,
      itineraryId: _draft.id,
    );
  }

  Future<void> _manageReservations() async {
    if (!_isAccountCurrent()) return;
    final operation = _beginOperation();
    final accountGeneration = _accountGeneration;
    final itineraryId = _draft.id;
    final updated = await Navigator.of(context)
        .push<List<PreBookedReservation>>(
          MaterialPageRoute(
            builder: (_) => PreBookedReservationsPage(
              reservations: _draft.preBookedReservations,
              destinations: widget.destinationsForReservations,
              establishmentDirectoryRepository:
                  widget.establishmentDirectoryRepository,
            ),
          ),
        );
    if (_isOperationCurrent(
          operation: operation,
          accountGeneration: accountGeneration,
          itineraryId: itineraryId,
        ) &&
        updated != null) {
      setState(() => _draft = _draft.withPreBookedReservations(updated));
      widget.onReservationsChanged?.call(updated);
    }
  }

  Future<void> _reportAppointmentExtension(
    PreBookedReservation reservation,
  ) async {
    if (!_isAccountCurrent() || _isReassessingExtension || _isOptimizing) {
      return;
    }
    final operation = _beginOperation();
    final accountGeneration = _accountGeneration;
    final itineraryId = _draft.id;
    final report = await _showExtensionDialog(reservation);
    if (report == null ||
        !_isOperationCurrent(
          operation: operation,
          accountGeneration: accountGeneration,
          itineraryId: itineraryId,
        )) {
      return;
    }
    final acceptedDraft = _draft;
    final reportedAt = DateTime.now().toUtc();
    final revisionId =
        'extension-${reservation.id}-${reportedAt.microsecondsSinceEpoch}';
    final reportedDraft = acceptedDraft.recordPreBookedExtension(
      reservationId: reservation.id,
      kind: report.kind,
      reportedTiming: report.timing,
      reportedAt: reportedAt,
      revisionId: revisionId,
    );
    setState(() {
      _draft = reportedDraft;
      _extensionProposal = null;
      _extensionAssessmentSource = null;
      _isReassessingExtension = true;
      _error =
          'Extension report retained locally. The external arrangement was not changed.';
    });
    widget.onReservationsChanged?.call(reportedDraft.preBookedReservations);

    final historySaved = await _saveReportedExtensionHistory(
      operation: operation,
      accountGeneration: accountGeneration,
      itineraryId: itineraryId,
    );
    if (!historySaved) {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        setState(() {
          _isReassessingExtension = false;
          _error =
              'The reported timing remains visible in this session but could not be saved. Retry saving before reassessment.';
        });
      }
      return;
    }
    if (_isOperationCurrent(
      operation: operation,
      accountGeneration: accountGeneration,
      itineraryId: itineraryId,
    )) {
      setState(() => _extensionAssessmentSource = acceptedDraft);
    } else {
      return;
    }

    final workflow = widget.qualifiedWorkflow;
    if (workflow == null) {
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      setState(() {
        _isReassessingExtension = false;
        _error =
            'Extension report retained. Route evidence refresh is unavailable because qualified planning is not configured.';
      });
      return;
    }
    try {
      final proposal = await workflow.reassessExtension(
        acceptedDraft: acceptedDraft,
        reservationId: reservation.id,
        kind: report.kind,
        reportedTiming: report.timing,
        reportedAt: reportedAt,
        extensionRevisionId: revisionId,
      );
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      if (proposal.extensionRevisionId != revisionId ||
          !_proposalMatchesCurrentDraft(proposal)) {
        throw const QualifiedMogaWorkflowException(
          'The reassessment proposal does not match the reported extension revision.',
        );
      }
      setState(() {
        _extensionProposal = proposal;
        _extensionAssessmentSource =
            proposal.optimization.feasibility == MogaFeasibility.indeterminate
            ? acceptedDraft
            : null;
        _isReassessingExtension = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      setState(() {
        _isReassessingExtension = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _retryExtensionReassessment() async {
    if (!_isAccountCurrent() || _isReassessingExtension || _isOptimizing) {
      return;
    }
    final source = _extensionAssessmentSource;
    final workflow = widget.qualifiedWorkflow;
    if (source == null || workflow == null) return;
    final operation = _beginOperation();
    final accountGeneration = _accountGeneration;
    final itineraryId = _draft.id;
    final revisions = _draft.preBookedReservations
        .expand((reservation) => reservation.extensionHistory)
        .where((revision) => revision.itineraryDraftId == source.id)
        .toList();
    if (revisions.isEmpty) return;
    final latestRevision = revisions.last;

    setState(() {
      _isReassessingExtension = true;
      _error = null;
    });
    try {
      final proposal = await workflow.reassessExtension(
        acceptedDraft: source,
        reservationId: _draft.preBookedReservations
            .firstWhere(
              (reservation) => reservation.extensionHistory.any(
                (revision) => revision.revisionId == latestRevision.revisionId,
              ),
            )
            .id,
        kind: latestRevision.kind,
        reportedTiming: latestRevision.reportedTiming,
        reportedAt: latestRevision.reportedAt,
        extensionRevisionId: latestRevision.revisionId,
        reason: latestRevision.reason,
      );
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      if (proposal.extensionRevisionId != latestRevision.revisionId ||
          !_proposalMatchesCurrentDraft(proposal)) {
        throw const QualifiedMogaWorkflowException(
          'The reassessment proposal does not match the retained extension revision.',
        );
      }
      setState(() {
        _extensionProposal = proposal;
        _extensionAssessmentSource =
            proposal.optimization.feasibility == MogaFeasibility.indeterminate
            ? source
            : null;
        _isReassessingExtension = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      setState(() {
        _isReassessingExtension = false;
        _error = error.toString();
      });
    }
  }

  Future<_ExtensionReport?> _showExtensionDialog(
    PreBookedReservation reservation,
  ) async {
    final effective = reservation.effectiveReportedTiming.appointmentTime;
    final localStart = effective?.startsAt.add(const Duration(hours: 8));
    var startDateValue = localStart == null
        ? ''
        : '${localStart.year.toString().padLeft(4, '0')}-${localStart.month.toString().padLeft(2, '0')}-${localStart.day.toString().padLeft(2, '0')}';
    var startTimeValue = localStart == null
        ? ''
        : '${localStart.hour.toString().padLeft(2, '0')}:${localStart.minute.toString().padLeft(2, '0')}';
    final end = effective?.intervalEnd?.add(const Duration(hours: 8));
    var endDateValue = end == null
        ? ''
        : '${end.year.toString().padLeft(4, '0')}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
    var endTimeValue = end == null
        ? ''
        : '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
    final formKey = GlobalKey<FormState>();
    var kind = ReservationExtensionKind.planned;
    final value = await showDialog<_ExtensionReport>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Report updated arrangement timing'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Enter the tourist-reported Asia/Manila time. SAMAL NAV does not contact or change the external provider.',
                  ),
                  DropdownButtonFormField<ReservationExtensionKind>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'Report type'),
                    items: const [
                      DropdownMenuItem(
                        value: ReservationExtensionKind.planned,
                        child: Text('Planned update'),
                      ),
                      DropdownMenuItem(
                        value: ReservationExtensionKind.actual,
                        child: Text('Actual update'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => kind = value);
                    },
                  ),
                  TextFormField(
                    initialValue: startDateValue,
                    decoration: const InputDecoration(
                      labelText: 'Updated local date (YYYY-MM-DD)',
                    ),
                    validator: (value) =>
                        _validLocalDate(value) ? null : 'Enter a valid date.',
                    onSaved: (value) => startDateValue = value!.trim(),
                  ),
                  TextFormField(
                    initialValue: startTimeValue,
                    decoration: const InputDecoration(
                      labelText: 'Updated start time (HH:mm)',
                    ),
                    validator: (value) => _validLocalTime(value)
                        ? null
                        : 'Enter a valid 24-hour time.',
                    onSaved: (value) => startTimeValue = value!.trim(),
                  ),
                  TextFormField(
                    initialValue: endDateValue,
                    decoration: const InputDecoration(
                      labelText: 'Updated end date (YYYY-MM-DD)',
                    ),
                    validator: (value) =>
                        _validLocalDate(value) ? null : 'Enter a valid date.',
                    onSaved: (value) => endDateValue = value!.trim(),
                  ),
                  TextFormField(
                    initialValue: endTimeValue,
                    decoration: const InputDecoration(
                      labelText: 'Updated end time (HH:mm)',
                    ),
                    validator: (value) => _validLocalTime(value)
                        ? null
                        : 'Enter a valid 24-hour time.',
                    onSaved: (value) => endTimeValue = value!.trim(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                formKey.currentState!.save();
                try {
                  final start = _manilaWallTimeToUtc(
                    startDateValue,
                    startTimeValue,
                  );
                  final endInstant = _manilaWallTimeToUtc(
                    endDateValue,
                    endTimeValue,
                  );
                  final timing = ReservationTimingSnapshot(
                    appointmentTime: ReservationAppointmentTime(
                      startsAt: start,
                      suppliedAs: AppointmentTimeInputKind.endTime,
                      suppliedEndsAt: endInstant,
                    ),
                  );
                  Navigator.pop(
                    dialogContext,
                    _ExtensionReport(kind: kind, timing: timing),
                  );
                } on Object catch (error) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Invalid reported timing: $error')),
                  );
                }
              },
              child: const Text('Retain report and reassess'),
            ),
          ],
        ),
      ),
    );
    return value;
  }

  Future<void> _acceptExtensionProposal() async {
    if (!_isAccountCurrent() || _isSavingAccepted) return;
    final operation = _beginOperation();
    final accountGeneration = _accountGeneration;
    final itineraryId = _draft.id;
    final proposal = _extensionProposal;
    if (proposal != null) {
      final store = widget.localDraftStore;
      if (store != null) {
        final latest = store
            .readAcceptedItineraries()
            .where((record) => record.draft.id == _draft.id)
            .firstOrNull;
        if ((widget.sourceAcceptedRevision != null &&
                latest?.revision != widget.sourceAcceptedRevision) ||
            (latest != null && !_sameCompletionState(latest.draft, _draft))) {
          setState(() {
            _extensionProposal = null;
            _error =
                'This proposal is stale because the accepted itinerary revision or completed-stop state changed. Reassess the current itinerary before approval.';
          });
          return;
        }
      }
    }
    if (proposal == null ||
        proposal.optimization.feasibility != MogaFeasibility.feasible ||
        !_proposalMatchesCurrentDraft(proposal) ||
        !proposal.canApplyTo(_draft, touristApproved: true)) {
      setState(
        () => _error =
            'This proposal is stale or is not Feasible and cannot be applied.',
      );
      return;
    }
    final candidate = proposal.optimization.selectedFeasibleCandidate!;
    final ordered = <DraftStop>[];
    for (final day
        in candidate.destinationIdsByDay.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key))) {
      for (final id in day.value) {
        final stop = _draft.stops.where((item) => item.destinationId == id);
        if (stop.isEmpty) continue;
        ordered.add(_copyStop(stop.first, selectionOrder: ordered.length));
      }
    }
    final source = proposal.reportedArrangementDraftSnapshot;
    final completedIds = source.completedStops
        .map((stop) => stop.destinationId)
        .toSet();
    for (final stop in _draft.stops.where(
      (item) => completedIds.contains(item.destinationId),
    )) {
      ordered.add(
        DraftStop(
          destinationId: stop.destinationId,
          destination: stop.destination,
          selectionOrder: stop.selectionOrder,
          assignedDay: stop.assignedDay,
          provenance: stop.provenance,
          selectedActivityIds: stop.selectedActivityIds,
          isIncluded: true,
        ),
      );
    }
    ordered.addAll(
      _draft.stops.where(
        (stop) =>
            !stop.isIncluded && !completedIds.contains(stop.destinationId),
      ),
    );
    final applied = ItineraryDraft(
      id: source.id,
      method: source.method,
      stage: DraftStage.itineraryReview,
      createdAt: source.createdAt,
      updatedAt: DateTime.now().toUtc(),
      trip: source.trip,
      stops: ordered,
      selectedCircuits: source.selectedCircuits,
      preBookedReservations: source.preBookedReservations,
      completedStops: source.completedStops,
      carsRunReference: source.carsRunReference,
      optimizationResult: proposal.optimization,
    );
    final navigator = Navigator.of(context);
    try {
      final store =
          widget.localDraftStore ?? await LocalItineraryDraftStore.open();
      if (!_isOperationCurrent(
            operation: operation,
            accountGeneration: accountGeneration,
            itineraryId: itineraryId,
          ) ||
          (store.ownerId != null && store.ownerId != _boundAccountId)) {
        return;
      }
      await store.saveAcceptedItinerary(
        applied,
        expectedCurrentRevision: widget.sourceAcceptedRevision,
      );
    } on Object catch (error) {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        setState(
          () => _error = 'Could not save the approved revision locally: $error',
        );
      }
      return;
    }
    if (!_isOperationCurrent(
      operation: operation,
      accountGeneration: accountGeneration,
      itineraryId: itineraryId,
    )) {
      return;
    }
    navigator.pop(applied);
  }

  Future<void> _saveAcceptedItineraryLocally() async {
    if (!_isAccountCurrent()) return;
    final result = _draft.optimizationResult;
    if (_isSavingAccepted ||
        result is! QualifiedMogaOptimizationResult ||
        result.feasibility != MogaFeasibility.feasible) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _isSavingAccepted = true;
      _acceptedSaveMessage = null;
      _error = null;
    });
    final operation = _beginOperation();
    final accountGeneration = _accountGeneration;
    final itineraryId = _draft.id;
    try {
      final accepted = _draft.stage == DraftStage.itineraryReview
          ? _draft
          : _draft.transitionTo(DraftStage.itineraryReview);
      final store =
          widget.localDraftStore ?? await LocalItineraryDraftStore.open();
      if (!_isOperationCurrent(
            operation: operation,
            accountGeneration: accountGeneration,
            itineraryId: itineraryId,
          ) ||
          (store.ownerId != null && store.ownerId != _boundAccountId)) {
        return;
      }
      await store.saveAcceptedItinerary(accepted);
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      const message =
          'Accepted itinerary saved on this device. Its qualification is historical and has not been refreshed.';
      setState(() => _acceptedSaveMessage = message);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(message, key: Key('accepted_itinerary_saved_notice')),
        ),
      );
    } on Object catch (error) {
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      setState(() => _error = 'Could not save the accepted itinerary: $error');
    } finally {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        setState(() => _isSavingAccepted = false);
      }
    }
  }

  bool _proposalMatchesCurrentDraft(
    PreBookedExtensionReassessmentProposal proposal,
  ) {
    if (proposal.sourceDraftId != _draft.id ||
        proposal.sourceDraftUpdatedAt != _draft.updatedAt) {
      return false;
    }
    for (final item in _draft.preBookedReservations) {
      if (item.id == proposal.arrangementId) {
        return item.extensionHistory.isNotEmpty &&
            item.extensionHistory.last.revisionId ==
                proposal.extensionRevisionId;
      }
    }
    return false;
  }

  bool _sameCompletionState(ItineraryDraft left, ItineraryDraft right) {
    if (left.completedStops.length != right.completedStops.length) {
      return false;
    }
    return left.completedStops.every(
      (item) => right.completedStops.any((other) => item.sameAs(other)),
    );
  }

  List<MogaConstraintDiagnostic> _infeasibleDiagnostics(
    QualifiedMogaOptimizationResult result,
  ) {
    final diagnostics = <String, MogaConstraintDiagnostic>{};
    for (final candidate in result.evaluatedCandidates.where(
      (item) => item.feasibility == MogaFeasibility.infeasible,
    )) {
      for (final diagnostic in candidate.constraints.where(
        (item) => item.status == MogaConstraintStatus.violated,
      )) {
        diagnostics.putIfAbsent(
          '${diagnostic.identity}:${diagnostic.explanation}',
          () => diagnostic,
        );
      }
    }
    return diagnostics.values.toList(growable: false);
  }

  Future<void> _optimize() async {
    if (!_isAccountCurrent() || _isOptimizing || _isReassessingExtension) {
      return;
    }
    final operation = _beginOperation();
    final accountGeneration = _accountGeneration;
    final itineraryId = _draft.id;
    final sourceDraftUpdatedAt = _draft.updatedAt;
    setState(() {
      _isOptimizing = true;
      _error = null;
    });
    try {
      final ready = _draft.transitionTo(DraftStage.readyForOptimization);
      final optimizing = ready.transitionTo(DraftStage.optimizing);
      final result = widget.qualifiedWorkflow != null
          ? await widget.qualifiedWorkflow!.optimize(ready)
          : widget.optimizer != null
          ? await widget.optimizer!(ready)
          : throw const QualifiedMogaWorkflowException(
              'Qualified routing and scheduling evidence is not configured. Your draft is unchanged; retry when evidence is available.',
            );
      final expected = ready.stops
          .where((stop) => stop.isIncluded)
          .map((stop) => stop.destinationId)
          .toSet();
      final returned = _resultIds(result);
      if (returned.length != expected.length ||
          returned.toSet().length != expected.length ||
          returned.toSet().difference(expected).isNotEmpty ||
          expected.difference(returned.toSet()).isNotEmpty) {
        throw const DraftOptimizationException(
          'MO-GA returned an incomplete or inconsistent route. Your selected destinations remain in the draft.',
        );
      }
      if (!_isOperationCurrent(
            operation: operation,
            accountGeneration: accountGeneration,
            itineraryId: itineraryId,
          ) ||
          _draft.id != ready.id ||
          _draft.updatedAt != sourceDraftUpdatedAt ||
          !_sameSelectedIds(_draft, ready)) {
        throw const QualifiedMogaWorkflowException(
          'This assessment became stale while evidence was being prepared. Your current draft remains unchanged; retry it.',
        );
      }
      final withResults = optimizing.transitionTo(
        DraftStage.optimizationResults,
        result: result,
      );
      final reordered = _orderedForResult(withResults, result);
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      setState(() => _draft = reordered);
    } on Object catch (error) {
      if (!_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        return;
      }
      setState(() {
        _error = error.toString().replaceFirst(
          'Draft optimization failed: ',
          '',
        );
      });
    } finally {
      if (_isOperationCurrent(
        operation: operation,
        accountGeneration: accountGeneration,
        itineraryId: itineraryId,
      )) {
        setState(() => _isOptimizing = false);
      }
    }
  }

  void _accept() {
    if (!_isAccountCurrent()) return;
    try {
      final result = _draft.optimizationResult;
      if (result is QualifiedMogaOptimizationResult &&
          result.feasibility != MogaFeasibility.feasible) {
        setState(
          () => _error =
              'Only a Feasible qualified assessment can be accepted as an itinerary. The reviewable draft remains available.',
        );
        return;
      }
      final accepted = _draft.transitionTo(DraftStage.itineraryReview);
      Navigator.of(context).pop(accepted);
    } on Object catch (error) {
      setState(() => _error = error.toString());
    }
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
        appBar: AppBar(title: const Text('Itinerary access paused')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Your account session changed. This itinerary and any pending proposal are hidden. Sign in again to reopen your own saved itineraries.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pushNamedAndRemoveUntil(AppRoutes.landing, (_) => false),
                  child: const Text('Return to SAMAL NAV'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final result = _draft.optimizationResult;
    final reservationSchedule = assessReservationOverlaps(
      _draft.preBookedReservations,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _draft.method == PlanningMethod.circuitBased
              ? 'Review circuit-based itinerary'
              : _draft.method == PlanningMethod.manualSelection
              ? 'Review manual itinerary'
              : 'Review system-generated itinerary',
        ),
      ),
      body: SafeArea(
        child: PlanningContentFrame(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildTripSummary(),
              if (_draft.selectedCircuits.isNotEmpty)
                Card(
                  key: const Key('review_selected_circuits'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Selected tourism circuits (geographic groupings)',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final circuit in _draft.selectedCircuits)
                          Text('${circuit.name} · ${circuit.id}'),
                      ],
                    ),
                  ),
                ),
              Card(
                child: ListTile(
                  key: const Key('manage_review_prebooked'),
                  leading: const Icon(Icons.event_note),
                  title: const Text('Pre-Booked arrangements'),
                  subtitle: Text(
                    _draft.preBookedReservations.isEmpty
                        ? 'Optional · none added'
                        : '${_draft.preBookedReservations.length} tourist-reported arrangement(s)',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      result == null &&
                          !_isOptimizing &&
                          !_isReassessingExtension
                      ? _manageReservations
                      : null,
                ),
              ),
              for (final reservation in _draft.preBookedReservations)
                ListTile(
                  key: Key('review_prebooked_${reservation.id}'),
                  leading: const Icon(Icons.event_note),
                  title: Text(reservation.nameSnapshot),
                  subtitle: Text(
                    '${preBookedReservationTypeLabel(reservation)} · ${preBookedScheduleLabel(reservation)}\n'
                    '${reservation.locationSnapshot ?? 'Location unresolved'}'
                    '${reservation.latitude == null ? ' · coordinates unresolved; route feasibility unknown' : ''}'
                    '${reservationSchedule.knownOverlaps.any((overlap) => overlap.firstReservationId == reservation.id || overlap.secondReservationId == reservation.id) ? ' · known schedule overlap' : ''}'
                    '${reservationSchedule.unassessedReservationIds.contains(reservation.id) ? ' · full timing unknown' : ''}\n'
                    '$reservationVerificationLabel',
                  ),
                  isThreeLine: true,
                ),
              for (final reservation in _draft.preBookedReservations)
                if (reservation.type == PreBookedReservationType.accommodation)
                  const Padding(
                    padding: EdgeInsets.only(left: 16, bottom: 8),
                    child: Text(
                      'Accommodation timing extension entry requires check-in/check-out revision input, which is not available in this form.',
                    ),
                  )
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: Key('report_extension_${reservation.id}'),
                      onPressed: _isOptimizing || _isReassessingExtension
                          ? null
                          : () => _reportAppointmentExtension(reservation),
                      icon: const Icon(Icons.update),
                      label: Text(
                        'Report updated timing for ${reservation.nameSnapshot}',
                      ),
                    ),
                  ),
              for (final reservation in _draft.preBookedReservations)
                for (final revision in reservation.extensionHistory)
                  ListTile(
                    key: Key('extension_history_${revision.revisionId}'),
                    leading: const Icon(Icons.history),
                    title: Text(
                      '${reservation.nameSnapshot} · ${revision.kind.name} extension #${revision.sequence}',
                    ),
                    subtitle: Text(
                      'Original: ${_timingLabel(revision.originalTiming)}\n'
                      'Previous: ${_timingLabel(revision.previousEffectiveTiming)}\n'
                      'Tourist reported: ${_timingLabel(revision.reportedTiming)}\n'
                      'Reported ${revision.reportedAt.toLocal()}. External arrangement unchanged.',
                    ),
                    isThreeLine: true,
                  ),
              if (_draft.optimizationResult == null &&
                  _draft.preBookedReservations.any(
                    (item) => item.extensionHistory.isNotEmpty,
                  ))
                OutlinedButton.icon(
                  key: const Key('save_extension_history_locally'),
                  onPressed: _isReassessingExtension
                      ? null
                      : _saveReportedExtensionHistoryFromButton,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text(
                    'Save reported extension history on this device',
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                'Selected destinations',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              for (final stop in ([
                ..._draft.stops,
              ]..sort((a, b) => a.selectionOrder.compareTo(b.selectionOrder))))
                ListTile(
                  key: Key('system_draft_stop_${stop.destinationId}'),
                  leading: Icon(
                    stop.isIncluded
                        ? Icons.place_outlined
                        : Icons.remove_circle_outline,
                  ),
                  title: Text(stop.destination.name),
                  subtitle: Text(
                    '${stop.isIncluded ? 'Selected' : 'Not included'}'
                    '${_draft.trip.durationDays > 1 ? ' · Assigned day ${stop.assignedDay}' : ''}',
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        key: const Key('system_draft_optimization_error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      if (_extensionAssessmentSource != null &&
                          widget.qualifiedWorkflow != null)
                        TextButton(
                          key: const Key('retry_extension_reassessment'),
                          onPressed: _isReassessingExtension
                              ? null
                              : _retryExtensionReassessment,
                          child: Text(
                            _isReassessingExtension
                                ? 'Retrying reassessment…'
                                : 'Retry reassessment',
                          ),
                        ),
                    ],
                  ),
                ),
              if (_extensionProposal case final proposal?)
                Card(
                  key: const Key('extension_schedule_proposal'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Separate proposed revision: ${proposal.optimization.feasibility.name}',
                        ),
                        Text(
                          'Accepted itinerary remains unchanged until approval.',
                        ),
                        Text(
                          'Source itinerary: ${proposal.sourceDraftId} · revision ${proposal.sourceDraftUpdatedAt.toIso8601String()}',
                        ),
                        if (_draft.preBookedReservations
                                .where(
                                  (item) => item.id == proposal.arrangementId,
                                )
                                .firstOrNull
                            case final reservation?)
                          Text(
                            'Arrangement ${reservation.nameSnapshot}: original ${_timingLabel(reservation.extensionHistory.last.originalTiming)} · previous ${_timingLabel(reservation.extensionHistory.last.previousEffectiveTiming)} · reported ${_timingLabel(reservation.extensionHistory.last.reportedTiming)}',
                          ),
                        Text(
                          'Affected days: ${proposal.affectedDayNumbers.toList()..sort()}',
                        ),
                        Text(
                          'Protected completed stops: ${proposal.optimization.preservedCompletedStops.length}',
                        ),
                        if (proposal.optimization.selectedFeasibleCandidate
                            case final selected?) ...[
                          Text(
                            'Proposed distance: ${selected.objectives.totalDistanceKm?.toStringAsFixed(2) ?? 'Unavailable'} km · travel: ${selected.objectives.totalTravelMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                          ),
                          Text(
                            'Proposed mandatory cost: ${selected.qualifiedMandatoryCostTotal?.toStringAsFixed(2) ?? 'Unavailable'} ${selected.mandatoryCostCurrency ?? ''}',
                          ),
                          for (final day in selected.days.where(
                            (day) => proposal.affectedDayNumbers.contains(
                              day.dayNumber,
                            ),
                          ))
                            Text(
                              'Day ${day.dayNumber}: workload ${day.scheduledWorkloadMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · remaining ${day.remainingCapacityMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · visits ${day.destinationIds.map(_destinationName).join(', ')}',
                            ),
                          for (final leg
                              in selected.days
                                  .where(
                                    (day) => proposal.affectedDayNumbers
                                        .contains(day.dayNumber),
                                  )
                                  .expand((day) => day.routeLegs))
                            Text(
                              'Proposed segment ${leg.from.identity} → ${leg.to.identity}: ${leg.isQualified ? '${leg.distanceKm!.toStringAsFixed(2)} km · ${leg.durationMinutes!.toStringAsFixed(0)} min' : 'Unavailable (${leg.reason})'}',
                            ),
                        ],
                        if (proposal
                                .optimization
                                .reviewableIndeterminateCandidate
                            case final uncertain?)
                          Text(
                            'Proposed result is Indeterminate; no confirmed feasible itinerary can be created from it. Affected days: ${uncertain.days.where((day) => proposal.affectedDayNumbers.contains(day.dayNumber)).map((day) => day.dayNumber).join(', ')}.',
                          ),
                        if (proposal.optimization.feasibility ==
                            MogaFeasibility.infeasible) ...[
                          const Text(
                            'No candidate in this search satisfies the protected schedule constraints. The result does not claim global infeasibility.',
                          ),
                          for (final diagnostic in _infeasibleDiagnostics(
                            proposal.optimization,
                          ))
                            Text(
                              diagnostic.explanation,
                              key: Key(
                                'infeasible_extension_diagnostic_${diagnostic.identity}',
                              ),
                            ),
                        ],
                        for (final candidate in [
                          proposal.optimization.selectedFeasibleCandidate,
                          proposal
                              .optimization
                              .reviewableIndeterminateCandidate,
                        ].whereType<QualifiedMogaCandidate>())
                          for (final diagnostic in candidate.constraints)
                            Text(diagnostic.explanation),
                        if (proposal.optimization.feasibility ==
                                MogaFeasibility.indeterminate &&
                            _extensionAssessmentSource != null)
                          TextButton(
                            key: const Key('retry_extension_reassessment'),
                            onPressed: _isReassessingExtension
                                ? null
                                : _retryExtensionReassessment,
                            child: Text(
                              _isReassessingExtension
                                  ? 'Retrying reassessment…'
                                  : 'Retry reassessment',
                            ),
                          ),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton(
                              key: const Key(
                                'accept_extension_schedule_proposal',
                              ),
                              onPressed:
                                  proposal.optimization.feasibility ==
                                          MogaFeasibility.feasible &&
                                      _proposalMatchesCurrentDraft(proposal)
                                  ? _acceptExtensionProposal
                                  : null,
                              child: const Text('Approve proposed schedule'),
                            ),
                            TextButton(
                              key: const Key(
                                'reject_extension_schedule_proposal',
                              ),
                              onPressed: () => setState(() {
                                _extensionProposal = null;
                                _extensionAssessmentSource = null;
                                _error =
                                    'Schedule proposal rejected. The reported arrangement revision remains saved in this draft history.';
                              }),
                              child: const Text('Reject proposal'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (result == null) ...[
                if (_draft.preBookedReservations.isNotEmpty &&
                    widget.qualifiedWorkflow == null)
                  const Card(
                    key: Key('reservation_optimization_guard'),
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Optimization is unavailable for this draft because the current MO-GA does not account for Pre-Booked schedules. Your reservations and destinations remain in this review.',
                      ),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'This is an unoptimized draft. Qualified route and schedule evidence is prepared only when you choose the action below. Missing origins or route legs remain unavailable; no geometric substitute is used.',
                  ),
                ),
                if (_draft.method == PlanningMethod.systemGenerated)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'CARS scores are not recalculated during route optimization.',
                    ),
                  ),
                FilledButton.icon(
                  key: const Key('optimize_system_draft'),
                  onPressed:
                      _isOptimizing ||
                          _isReassessingExtension ||
                          (_draft.preBookedReservations.isNotEmpty &&
                              widget.qualifiedWorkflow == null)
                      ? null
                      : _optimize,
                  icon: _isOptimizing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.route),
                  label: Text(
                    _draft.preBookedReservations.isNotEmpty &&
                            widget.qualifiedWorkflow == null
                        ? 'Optimization unavailable with reservations'
                        : widget.qualifiedWorkflow == null &&
                              widget.optimizer == null
                        ? 'Qualified optimization unavailable'
                        : _isOptimizing
                        ? 'Optimizing…'
                        : _draft.method == PlanningMethod.circuitBased
                        ? 'Optimize circuit destinations with MO-GA'
                        : 'Optimize with MO-GA',
                  ),
                ),
              ] else ...[
                _buildOptimizationResult(result),
                const SizedBox(height: 16),
                const Text(
                  'Review the proposed route. Accepting returns this itinerary to the caller as an in-memory review result; it is not saved or marked completed.',
                ),
                if (_acceptedSaveMessage case final message?)
                  Text(
                    message,
                    key: const Key('accepted_itinerary_saved_inline_notice'),
                  ),
                if (result is QualifiedMogaOptimizationResult &&
                    result.feasibility == MogaFeasibility.feasible)
                  OutlinedButton.icon(
                    key: const Key('approve_and_save_accepted_itinerary'),
                    onPressed: _isSavingAccepted
                        ? null
                        : _saveAcceptedItineraryLocally,
                    icon: _isSavingAccepted
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _isSavingAccepted
                          ? 'Saving accepted itinerary'
                          : 'Approve and save on this device',
                    ),
                  ),
                FilledButton.icon(
                  key: const Key('accept_system_optimized_itinerary'),
                  onPressed:
                      result is QualifiedMogaOptimizationResult &&
                          result.feasibility != MogaFeasibility.feasible
                      ? null
                      : _accept,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Accept itinerary for review'),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _draft = _draft.transitionTo(
                      _draft.method == PlanningMethod.systemGenerated
                          ? DraftStage.recommendationReview
                          : DraftStage.draftReview,
                    );
                    _error = null;
                  }),
                  child: const Text('Discard optimization and return to draft'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTripSummary() {
    final trip = _draft.trip;
    final origin = trip.origin;
    return Card(
      child: ListTile(
        key: const Key('system_draft_trip_summary'),
        leading: const Icon(Icons.tune),
        title: Text(
          '${trip.startDate == null ? 'Dates unavailable' : '${trip.startDate!.year}-${trip.startDate!.month.toString().padLeft(2, '0')}-${trip.startDate!.day.toString().padLeft(2, '0')}'} · ${trip.durationDays} day(s), ${trip.availableHoursPerDay} available hours per day',
        ),
        subtitle: Text(
          '${_draft.method.name} · Travel mode: ${trip.travelMode?.value ?? 'Unavailable'}\n'
          '${_draft.method == PlanningMethod.systemGenerated ? 'CARS run: ${_draft.carsRunReference?.id ?? 'Unavailable'}\n' : ''}'
          '${origin == null
              ? 'No starting point supplied; the first travel leg cannot be estimated.'
              : !origin.hasValidCoordinates
              ? 'The supplied starting point has invalid coordinates; Trip origin coordinates are invalid. Qualified optimization cannot run.'
              : 'Tourist-selected starting point: ${origin.label ?? '${origin.latitude}, ${origin.longitude}'}'}',
        ),
      ),
    );
  }

  Widget _buildOptimizationResult(DraftOptimizationResult result) {
    if (result is QualifiedMogaOptimizationResult) {
      return _buildQualifiedResult(result);
    }
    if (result is! ManualMogaResult) {
      return const Text('The optimizer returned an unsupported result type.');
    }
    if (result.oneDay case final day?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _originEstimateNote(),
          _buildDay(
            dayNumber: 1,
            ids: day.destinationIdsInRouteOrder,
            feasible: day.feasibility.isFeasible,
            requiredHours: day.feasibility.requiredHours,
            availableHours: day.feasibility.availableHours,
            distanceKm: day.totalDistanceKm,
          ),
        ],
      );
    }
    final itinerary = result.multiDay;
    if (itinerary == null) {
      return const Text('MO-GA returned no itinerary result.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _originEstimateNote(),
        for (final day in itinerary.days)
          _buildDay(
            dayNumber: day.dayNumber,
            ids: day.destinationIdsInRouteOrder,
            feasible: day.feasibility.isFeasible,
            requiredHours: day.timeHours,
            availableHours: _draft.trip.availableHoursPerDay.toDouble(),
            distanceKm: day.distanceKm,
          ),
        if (itinerary.violations.isNotEmpty)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Some assigned days exceed the available time. All selected destinations remain listed; review these conflicts before accepting.',
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildQualifiedResult(QualifiedMogaOptimizationResult result) {
    final candidate =
        result.selectedFeasibleCandidate ??
        result.reviewableIndeterminateCandidate;
    final label = switch (result.feasibility) {
      MogaFeasibility.feasible => 'Feasible',
      MogaFeasibility.infeasible => 'Infeasible',
      MogaFeasibility.indeterminate => 'Indeterminate',
    };
    if (candidate == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Assessment: $label'),
          Text(result.searchLimitation),
          for (final assessed in result.evaluatedCandidates)
            for (final diagnostic in assessed.constraints)
              Text(diagnostic.explanation),
        ],
      );
    }
    final objective = candidate.objectives;
    final visitComplete = candidate.days.every(
      (day) => day.visitMinutes != null,
    );
    final waitComplete = candidate.days.every(
      (day) => day.requiredWaitingMinutes != null,
    );
    final totalVisitMinutes = visitComplete
        ? candidate.days.fold<double>(0, (sum, day) => sum + day.visitMinutes!)
        : null;
    final totalWaitingMinutes = waitComplete
        ? candidate.days.fold<double>(
            0,
            (sum, day) => sum + day.requiredWaitingMinutes!,
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          key: const Key('qualified_moga_feasibility'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Qualified assessment: $label'),
                Text(
                  'Travel distance: ${objective.totalDistanceKm?.toStringAsFixed(2) ?? 'Unavailable'} km',
                ),
                Text(
                  'Travel time: ${objective.totalTravelMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                ),
                Text(
                  'Planned visit time: ${totalVisitMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                ),
                Text(
                  'Protected service: ${_sumKnown(candidate.days.map((day) => day.protectedServiceMinutes))?.toStringAsFixed(0) ?? 'Unavailable'} min',
                ),
                Text(
                  'Required waiting: ${totalWaitingMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                ),
                Text(
                  'Selected destinations: ${result.selectedDestinationIds.length}',
                ),
                Text(
                  'Pre-Booked arrangements: ${result.preservedPreBookedSnapshots.length}',
                ),
                if (result.preservedPreBookedSnapshots.isNotEmpty)
                  for (final reservation in result.preservedPreBookedSnapshots)
                    Text(
                      'Arrangement ${reservation.id}: ${reservation.nameSnapshot} · ${preBookedReservationTypeLabel(reservation)} · ${preBookedScheduleLabel(reservation)}',
                    ),
                Text(
                  'Mandatory cost: ${candidate.qualifiedMandatoryCostTotal?.toStringAsFixed(2) ?? 'Unavailable'} ${candidate.mandatoryCostCurrency ?? ''}',
                ),
                Text(
                  'Budget maximum: ${candidate.effectiveMaximumBudget?.toStringAsFixed(2) ?? 'Unavailable'} ${candidate.mandatoryCostCurrency ?? ''}',
                ),
                Text('Remaining budget: ${_remainingBudget(candidate)}'),
                if (result.routeProviderIdentifier != null)
                  Text(
                    'Qualified route legs: ${result.preparedRouteCount ?? 0}',
                  ),
                if (result.feasibility == MogaFeasibility.feasible)
                  const Text(
                    'All evaluated mandatory constraints are satisfied under the supplied evidence; real-world execution is not guaranteed.',
                  ),
                if (result.feasibility == MogaFeasibility.indeterminate)
                  const Text(
                    'Required evidence is incomplete. This is a reviewable draft, not a confirmed feasible itinerary.',
                  ),
                if (result.feasibility == MogaFeasibility.infeasible)
                  const Text(
                    'The evaluated candidate is Infeasible. A finite search does not prove that no feasible itinerary exists.',
                  ),
                Text(result.searchLimitation),
                Text(
                  'Route source: ${result.routeProviderIdentifier ?? 'Unavailable'}',
                ),
              ],
            ),
          ),
        ),
        for (final day in candidate.days)
          Card(
            key: Key('qualified_moga_day_${day.dayNumber}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Day ${day.dayNumber}${day.itineraryDate == null ? '' : ' · ${day.itineraryDate!.toLocal().toString().split(' ').first}'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text('Stops: ${day.destinationIds.length}'),
                  Text(
                    'Daily origin: ${day.routeLegs.isEmpty ? 'Unavailable' : day.routeLegs.first.from.identity}',
                  ),
                  Text(
                    'Daily start: ${_draft.trip.dailyStartMinute == null ? 'Unavailable' : _formatMinute(_draft.trip.dailyStartMinute!.toDouble())}',
                  ),
                  Text(
                    'Daily capacity: ${day.availableCapacityMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                  ),
                  Text(
                    'Travel distance: ${day.travelDistanceKm?.toStringAsFixed(2) ?? 'Unavailable'} km',
                  ),
                  Text(
                    'Qualified travel: ${day.travelMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                  ),
                  Text(
                    'Flexible visits: ${day.flexibleVisitMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                  ),
                  Text(
                    'Protected service: ${day.protectedServiceMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                  ),
                  Text(
                    'Required waiting: ${day.requiredWaitingMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                  ),
                  Text(
                    'Combined visit and protected service total (accommodation service is included in protected service): ${day.visitMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                  ),
                  Text(
                    'Scheduled workload: ${day.scheduledWorkloadMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · Remaining: ${day.remainingCapacityMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · Utilization: ${_formatUtilization(day.utilization)}',
                  ),
                  for (final stop in day.stops)
                    Text(
                      '${_destinationName(stop.destinationId)} (Day ${stop.dayNumber}): arrive ${_formatMinute(stop.arrivalMinute)}, scheduled start ${_formatMinute(stop.visitStartMinute)}, complete/depart ${_formatMinute(stop.visitEndMinute)} · stay ${stop.visitMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                    ),
                  for (final commitment in day.protectedCommitments)
                    Text(
                      'Protected ${_reservationName(commitment.arrangementId)} (${commitment.arrangementId}): arrive ${_formatMinute(commitment.arrivalMinute)}, fixed service ${_formatMinute(commitment.fixedStartMinute)}–${_formatMinute(commitment.fixedEndMinute)} · duration ${commitment.durationMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · wait ${commitment.requiredWaitingMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                    ),
                  for (final event in day.accommodationEvents)
                    Text(
                      'Accommodation ${event.kind.name} ${_reservationName(event.reservationId)} (${event.reservationId}): arrive ${_formatMinute(event.arrivalMinute)}, actual scheduled service ${_formatMinute(event.serviceStartMinute)}–${_formatMinute(event.completionMinute)} · service duration ${event.serviceMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · wait ${event.requiredWaitingMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min · ${event.semantics.name} boundary ${_formatMinute(event.boundaryMinute)} · ${event.evidenceSource ?? 'evidence unavailable'}',
                    ),
                  for (final movement in day.overnightMovements)
                    Text(
                      'Overnight movement ${movement.movementId}: ${movement.fromEndpointIdentity} → ${movement.toEndpointIdentity} · ${movement.distanceKm?.toStringAsFixed(2) ?? 'Unavailable'} km, ${movement.durationMinutes?.toStringAsFixed(0) ?? 'Unavailable'} min',
                    ),
                  for (final leg in day.routeLegs)
                    Text(
                      'Route ${leg.from.identity} → ${leg.to.identity} · ${leg.mode.value}: ${leg.isQualified ? '${leg.distanceKm!.toStringAsFixed(2)} km, ${leg.durationMinutes!.toStringAsFixed(0)} min · qualified' : 'Unavailable (${leg.reason})'}',
                    ),
                  if (day.overnightMovements.isNotEmpty)
                    const Text(
                      'Overnight movements above are separate qualified transfers; they are not ordinary daytime occupancy.',
                    ),
                  for (final diagnostic in day.diagnostics)
                    Text(diagnostic.explanation),
                ],
              ),
            ),
          ),
        for (final diagnostic in candidate.constraints)
          ListTile(
            dense: true,
            title: Text(diagnostic.identity),
            subtitle: Text(diagnostic.explanation),
            trailing: Text(diagnostic.status.name),
          ),
      ],
    );
  }

  String _destinationName(String id) {
    for (final stop in _draft.stops) {
      if (stop.destinationId == id) return stop.destination.name;
    }
    return id;
  }

  String _reservationName(String id) =>
      _draft.preBookedReservations
          .where((reservation) => reservation.id == id)
          .firstOrNull
          ?.nameSnapshot ??
      id;

  static double? _sumKnown(Iterable<double?> values) {
    var sum = 0.0;
    for (final value in values) {
      if (value == null || !value.isFinite) return null;
      sum += value;
    }
    return sum;
  }

  static String _remainingBudget(QualifiedMogaCandidate candidate) {
    final maximum = candidate.effectiveMaximumBudget;
    final cost = candidate.qualifiedMandatoryCostTotal;
    if (maximum == null ||
        cost == null ||
        !maximum.isFinite ||
        !cost.isFinite) {
      return 'Unavailable';
    }
    return '${(maximum - cost).toStringAsFixed(2)} ${candidate.mandatoryCostCurrency ?? ''}';
  }

  Widget _buildDay({
    required int dayNumber,
    required List<String> ids,
    required bool feasible,
    required double requiredHours,
    required double availableHours,
    required double distanceKm,
  }) {
    final names = {
      for (final stop in _draft.stops)
        stop.destinationId: stop.destination.name,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Day $dayNumber route',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            for (var index = 0; index < ids.length; index++)
              Text('${index + 1}. ${names[ids[index]] ?? ids[index]}'),
            Text('Distance estimate: ${distanceKm.toStringAsFixed(2)} km'),
            Text(
              'Visit and travel time: ${requiredHours.toStringAsFixed(2)} / ${availableHours.toStringAsFixed(2)} hours',
            ),
            Text(
              feasible ? 'Within daily time limit' : 'Exceeds daily time limit',
            ),
            if (!feasible)
              const Text(
                'The selected destinations were retained; MO-GA reports this day as infeasible.',
              ),
          ],
        ),
      ),
    );
  }

  Widget _originEstimateNote() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 8),
    child: Text(
      'MO-GA uses the existing Haversine times 1.3 distance approximation at 30 km/h. A valid supplied origin is used for the first non-empty assigned day only. Later days have no verified overnight start location in this draft, so no base location is assumed. If origin coordinates are missing, the inbound leg is omitted. No road routing or traffic data is used.',
    ),
  );
}

String _formatMinute(double? minute) {
  if (minute == null || !minute.isFinite) return 'Unavailable';
  final hours = (minute ~/ 60).toString().padLeft(2, '0');
  final minutes = (minute.toInt() % 60).toString().padLeft(2, '0');
  return '$hours:$minutes';
}

String _formatUtilization(double? utilization) => utilization == null
    ? 'Unavailable'
    : '${(utilization * 100).toStringAsFixed(1)}%';

List<String> _resultIds(DraftOptimizationResult result) {
  if (result is QualifiedMogaOptimizationResult) {
    final candidate =
        result.selectedFeasibleCandidate ??
        result.reviewableIndeterminateCandidate;
    if (candidate == null) return result.selectedDestinationIds;
    return [
      for (final day
          in candidate.destinationIdsByDay.entries.toList()
            ..sort((a, b) => a.key.compareTo(b.key)))
        ...day.value,
    ];
  }
  if (result is! ManualMogaResult) return const [];
  if (result.oneDay case final day?) return day.destinationIdsInRouteOrder;
  return result.multiDay?.days
          .expand((day) => day.destinationIdsInRouteOrder)
          .toList() ??
      const [];
}

ItineraryDraft _orderedForResult(
  ItineraryDraft draft,
  DraftOptimizationResult result,
) {
  final order = _resultIds(result);
  final included = {
    for (final stop in draft.stops.where((stop) => stop.isIncluded))
      stop.destinationId: stop,
  };
  final reordered = <DraftStop>[
    for (var index = 0; index < order.length; index++)
      _copyStop(included[order[index]]!, selectionOrder: index),
    ...draft.stops.where((stop) => !stop.isIncluded),
  ];
  return ItineraryDraft(
    id: draft.id,
    method: draft.method,
    stage: draft.stage,
    createdAt: draft.createdAt,
    updatedAt: draft.updatedAt,
    trip: draft.trip,
    stops: reordered,
    selectedCircuits: draft.selectedCircuits,
    preBookedReservations: draft.preBookedReservations,
    carsRunReference: draft.carsRunReference,
    optimizationResult: draft.optimizationResult,
  );
}

DraftStop _copyStop(DraftStop stop, {required int selectionOrder}) => DraftStop(
  destinationId: stop.destinationId,
  destination: stop.destination,
  selectionOrder: selectionOrder,
  assignedDay: stop.assignedDay,
  provenance: stop.provenance,
  selectedActivityIds: stop.selectedActivityIds,
  isIncluded: stop.isIncluded,
);

class _ExtensionReport {
  final ReservationExtensionKind kind;
  final ReservationTimingSnapshot timing;

  const _ExtensionReport({required this.kind, required this.timing});
}

bool _validLocalDate(String? value) {
  if (value == null) return false;
  try {
    ReservationLocalDate.parse(value.trim());
    return true;
  } on FormatException {
    return false;
  }
}

bool _sameSelectedIds(ItineraryDraft left, ItineraryDraft right) {
  final leftIds = left.stops
      .where((stop) => stop.isIncluded)
      .map((stop) => stop.destinationId)
      .toSet();
  final rightIds = right.stops
      .where((stop) => stop.isIncluded)
      .map((stop) => stop.destinationId)
      .toSet();
  return leftIds.length == rightIds.length && leftIds.containsAll(rightIds);
}

String _timingLabel(ReservationTimingSnapshot timing) {
  final appointment = timing.appointmentTime;
  if (appointment != null) {
    final start = appointment.startsAt.add(const Duration(hours: 8));
    final end = appointment.intervalEnd?.add(const Duration(hours: 8));
    return '${start.toIso8601String()}${end == null ? ' (end unavailable)' : ' – ${end.toIso8601String()}'} Asia/Manila';
  }
  final stay = timing.accommodationStay;
  if (stay != null) {
    return '${stay.checkInDate.toIso8601String()} ${stay.checkInTime ?? 'time unavailable'} through ${stay.checkOutDate.toIso8601String()} ${stay.checkOutTime ?? 'time unavailable'}';
  }
  return 'Timing unavailable';
}

bool _validLocalTime(String? value) =>
    value != null && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value);

DateTime _manilaWallTimeToUtc(String date, String time) {
  final localDate = ReservationLocalDate.parse(date);
  final parts = time.split(':').map(int.parse).toList();
  // Reservation timestamps are UTC instants; schedule walls are Asia/Manila
  // (UTC+08:00). No device timezone or live-location setting is involved.
  return DateTime.utc(
    localDate.year,
    localDate.month,
    localDate.day,
    parts[0],
    parts[1],
  ).subtract(const Duration(hours: 8));
}

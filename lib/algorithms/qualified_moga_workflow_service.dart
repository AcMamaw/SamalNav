import '../models/itinerary_draft.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import 'reservation_aware_moga_scheduler.dart';
import 'pre_booked_extension_reassessment.dart';
import '../models/pre_booked_reservation.dart';
import 'qualified_moga_extension_route_refresher.dart';

/// All provider work and evidence qualification happens here, before MO-GA.
/// Implementations may use PreparedRouteMatrixBuilder and must not make
/// provider calls from the optimizer or its candidate evaluators.
/// When a draft contains tourist-reported completed stops, preparation must
/// retain their route endpoints so the latest completed stop can be used as
/// the remaining-itinerary execution origin without selecting it as a flexible
/// destination again.
abstract interface class QualifiedMogaAssessmentPreparer {
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft);
}

/// The injected implementation must prepare or refresh only the route and
/// schedule evidence invalidated by this reported revision, then return a
/// separate review proposal. It must not apply the proposal.
abstract interface class QualifiedMogaExtensionReassessmentHandler {
  Future<PreBookedExtensionReassessmentProposal> reassess({
    required ItineraryDraft acceptedDraft,
    required String reservationId,
    required ReservationExtensionKind kind,
    required ReservationTimingSnapshot reportedTiming,
    required DateTime reportedAt,
    required String extensionRevisionId,
    String? reason,
  });
}

/// Explicit production-safe implementation until qualified configuration is
/// supplied by the application composition root.
class UnavailableQualifiedMogaAssessmentPreparer
    implements QualifiedMogaAssessmentPreparer {
  const UnavailableQualifiedMogaAssessmentPreparer();

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(
    ItineraryDraft draft,
  ) => Future.error(
    const QualifiedMogaWorkflowException(
      'Qualified route and schedule evidence is not configured. Your draft is unchanged; retry when qualified evidence is available.',
    ),
  );
}

class PreparedQualifiedMogaAssessment {
  final PreparedMogaOptimizationInput input;
  final QualifiedMogaScheduleInputs scheduleInputs;
  final ReservationAwareMogaContext? reservationContext;

  const PreparedQualifiedMogaAssessment({
    required this.input,
    required this.scheduleInputs,
    this.reservationContext,
  });
}

class QualifiedMogaWorkflowException implements Exception {
  final String message;
  const QualifiedMogaWorkflowException(this.message);

  @override
  String toString() => message;
}

/// Shared dependency-injected workflow for Manual, Circuit-Based, and
/// System-Generated planning. CARS is not invoked here; a system-generated
/// draft retains its existing CARS run reference as provenance only.
class QualifiedMogaWorkflowService {
  final QualifiedMogaAssessmentPreparer assessmentPreparer;
  final QualifiedMogaExtensionReassessmentHandler? extensionReassessment;
  final QualifiedMogaExtensionRouteRefresher? extensionRouteRefresher;
  final QualifiedMogaOptimizer optimizer;
  final Map<
    String,
    ({DateTime draftUpdatedAt, PreparedQualifiedMogaAssessment assessment})
  >
  _preparedByDraftId = {};
  final Map<String, String> _latestExtensionRevisionByDraftId = {};

  QualifiedMogaWorkflowService({
    required this.assessmentPreparer,
    this.extensionReassessment,
    this.extensionRouteRefresher,
    QualifiedMogaOptimizer? optimizer,
  }) : optimizer = optimizer ?? QualifiedMogaOptimizer();

  Future<PreBookedExtensionReassessmentProposal> reassessExtension({
    required ItineraryDraft acceptedDraft,
    required String reservationId,
    required ReservationExtensionKind kind,
    required ReservationTimingSnapshot reportedTiming,
    required DateTime reportedAt,
    required String extensionRevisionId,
    String? reason,
  }) async {
    final handler = extensionReassessment;
    if (handler != null) {
      return handler.reassess(
        acceptedDraft: acceptedDraft,
        reservationId: reservationId,
        kind: kind,
        reportedTiming: reportedTiming,
        reportedAt: reportedAt,
        extensionRevisionId: extensionRevisionId,
        reason: reason,
      );
    }
    final refresher = extensionRouteRefresher;
    final cached = _preparedByDraftId[acceptedDraft.id];
    if (refresher == null || cached == null) {
      throw const QualifiedMogaWorkflowException(
        'Extension route reassessment requires the current prepared assessment and an injected qualified routing provider. The tourist report remains in local history.',
      );
    }
    if (!_assessmentMatchesCurrentDraft(acceptedDraft, cached.assessment)) {
      throw const QualifiedMogaWorkflowException(
        'Extension route reassessment evidence no longer matches the accepted itinerary, assigned days, destinations, or arrangement revisions. Requalify the itinerary before reporting another change.',
      );
    }
    _latestExtensionRevisionByDraftId[acceptedDraft.id] = extensionRevisionId;
    return refresher.reassess(
      acceptedDraft: acceptedDraft,
      previousAssessment: cached.assessment,
      reservationId: reservationId,
      kind: kind,
      reportedTiming: reportedTiming,
      reportedAt: reportedAt,
      extensionRevisionId: extensionRevisionId,
      proposalId: 'extension-proposal:$extensionRevisionId',
      reason: reason,
      optimizer: optimizer,
      isCurrent: () =>
          _latestExtensionRevisionByDraftId[acceptedDraft.id] ==
          extensionRevisionId,
    );
  }

  Future<QualifiedMogaOptimizationResult> optimize(ItineraryDraft draft) async {
    final structuralErrors = draft.validate().errors;
    if (structuralErrors.isNotEmpty) {
      throw QualifiedMogaWorkflowException(structuralErrors.join(' '));
    }
    if (draft.method == PlanningMethod.systemGenerated &&
        draft.carsRunReference == null) {
      throw const QualifiedMogaWorkflowException(
        'System-Generated Planning requires the existing CARS run reference.',
      );
    }
    if (draft.method != PlanningMethod.systemGenerated &&
        draft.carsRunReference != null) {
      throw const QualifiedMogaWorkflowException(
        'Manual and Circuit-Based Planning must not carry CARS run provenance.',
      );
    }

    _preparedByDraftId.remove(draft.id);
    final prepared = await assessmentPreparer.prepare(draft);
    final completedStops = draft.completedStops
        .map(
          (stop) => CompletedStopExecutionSnapshot(
            destinationId: stop.destinationId,
            actualStartedAt: stop.actualStartedAt,
            actualCompletedAt: stop.actualCompletedAt,
            executionOriginEndpointIdentity: null,
            sourceReference: stop.sourceReference,
          ),
        )
        .toList();
    final latestTouristCompletion = draft.completedStops.isEmpty
        ? null
        : draft.completedStops.reduce(
            (current, candidate) =>
                candidate.actualCompletedAt.isAfter(current.actualCompletedAt)
                ? candidate
                : current,
          );
    if (latestTouristCompletion != null &&
        !prepared.input.destinationEndpoints.containsKey(
          latestTouristCompletion.destinationId,
        )) {
      throw const QualifiedMogaWorkflowException(
        'The latest tourist-reported completed stop lacks a qualified endpoint for remaining-route reassessment.',
      );
    }
    final selectedIds = _selectedIds(draft).toSet();
    if (completedStops.any(
      (stop) => selectedIds.contains(stop.destinationId),
    )) {
      throw const QualifiedMogaWorkflowException(
        'Completed visits must be removed from the flexible destination set before reassessment.',
      );
    }
    final existingContext = prepared.reservationContext;
    final Map<String, CompletedStopExecutionSnapshot> mergedCompletedStops = {
      for (final stop in existingContext?.completedStops ?? const [])
        stop.destinationId: stop,
    };
    if (mergedCompletedStops.length !=
        (existingContext?.completedStops.length ?? 0)) {
      throw const QualifiedMogaWorkflowException(
        'Prepared completed-stop identities must be unique.',
      );
    }
    for (final stop in completedStops) {
      final existing = mergedCompletedStops[stop.destinationId];
      if (existing != null &&
          (existing.actualStartedAt != stop.actualStartedAt ||
              existing.actualCompletedAt != stop.actualCompletedAt ||
              existing.sourceReference != stop.sourceReference)) {
        throw const QualifiedMogaWorkflowException(
          'Prepared and tourist-reported completed-stop evidence conflict for the same destination.',
        );
      }
      mergedCompletedStops[stop.destinationId] = existing ?? stop;
    }
    final assessment = completedStops.isEmpty
        ? prepared
        : PreparedQualifiedMogaAssessment(
            input: prepared.input,
            scheduleInputs: prepared.scheduleInputs,
            reservationContext: ReservationAwareMogaContext(
              commitments: existingContext?.commitments ?? const [],
              appointmentToDestinationId:
                  existingContext?.appointmentToDestinationId ?? const {},
              ambiguousAssociationArrangementIds:
                  existingContext?.ambiguousAssociationArrangementIds ??
                  const {},
              completedStops: mergedCompletedStops.values.toList(),
              accommodationOriginReservationIdByDay:
                  existingContext?.accommodationOriginReservationIdByDay ??
                  const {},
              accommodationClockEvidenceByReservationId:
                  existingContext?.accommodationClockEvidenceByReservationId ??
                  const {},
              accommodationEvents:
                  existingContext?.accommodationEvents ?? const [],
              overnightMovements:
                  existingContext?.overnightMovements ?? const [],
              unresolvedOvernightContinuities:
                  existingContext?.unresolvedOvernightContinuities ?? const [],
              sameLocationOvernightContinuities:
                  existingContext?.sameLocationOvernightContinuities ??
                  const [],
              executionOriginEndpointIdentity:
                  latestTouristCompletion?.destinationId ??
                  existingContext?.executionOriginEndpointIdentity,
              executionAssessmentAt:
                  latestTouristCompletion?.actualCompletedAt ??
                  existingContext?.executionAssessmentAt,
              executionDayNumber:
                  latestTouristCompletion?.assignedDay ??
                  existingContext?.executionDayNumber,
            ),
          );
    _validateAssessmentIdentity(draft, assessment.input);
    if (assessment.scheduleInputs.assessedAt.toUtc() !=
        assessment.input.routeMatrix.assessedAt.toUtc()) {
      throw const QualifiedMogaWorkflowException(
        'Route and schedule evidence were assessed at different times.',
      );
    }
    final result = optimizer.optimize(
      input: assessment.input,
      scheduleInputs: assessment.scheduleInputs,
      reservationContext: assessment.reservationContext,
    );
    if (result.itineraryDraftId != draft.id ||
        result.planningMethod != draft.method ||
        !_sameIds(result.selectedDestinationIds, _selectedIds(draft))) {
      throw const QualifiedMogaWorkflowException(
        'Qualified MO-GA returned a result for a different draft or destination set.',
      );
    }
    _preparedByDraftId[draft.id] = (
      draftUpdatedAt: draft.updatedAt,
      assessment: assessment,
    );
    return result;
  }

  /// Returns the exact prepared evidence used for this unchanged draft.
  /// The assessment is cached only after successful preparation/optimization;
  /// a different draft revision cannot read it as current evidence.
  PreparedQualifiedMogaAssessment? preparedAssessmentFor(ItineraryDraft draft) {
    final cached = _preparedByDraftId[draft.id];
    if (cached == null || cached.draftUpdatedAt != draft.updatedAt) {
      return null;
    }
    return cached.assessment;
  }

  static void _validateAssessmentIdentity(
    ItineraryDraft draft,
    PreparedMogaOptimizationInput input,
  ) {
    if (input.itineraryDraftId != draft.id ||
        input.planningMethod != draft.method ||
        !_sameIds(input.selectedDestinationUuids, _selectedIds(draft)) ||
        !_sameTrip(draft.trip, input.tripConfiguration)) {
      throw const QualifiedMogaWorkflowException(
        'Prepared evidence does not match this draft, planning method, and selected destination set.',
      );
    }
    final expectedReservations = draft.preBookedReservations
        .map((item) => item.id)
        .toSet();
    final preparedReservations = input.preBookedSnapshots
        .map((item) => item.id)
        .toSet();
    if (!_sameIds(expectedReservations, preparedReservations)) {
      throw const QualifiedMogaWorkflowException(
        'Prepared evidence does not preserve every Pre-Booked arrangement identity.',
      );
    }
    for (final original in draft.preBookedReservations) {
      final prepared = input.preBookedSnapshots.firstWhere(
        (item) => item.id == original.id,
      );
      if (original.type != prepared.type ||
          original.createdAt != prepared.createdAt ||
          original.updatedAt != prepared.updatedAt ||
          original.establishmentId != prepared.establishmentId ||
          original.destinationId != prepared.destinationId ||
          original.locationSnapshot != prepared.locationSnapshot ||
          original.latitude != prepared.latitude ||
          original.longitude != prepared.longitude ||
          !original.effectiveReportedTiming.sameAs(
            prepared.effectiveReportedTiming,
          ) ||
          !_sameRevisionIds(original, prepared)) {
        throw const QualifiedMogaWorkflowException(
          'Prepared evidence contains a stale or altered Pre-Booked snapshot.',
        );
      }
    }
    final expectedByDay = <int, Set<String>>{};
    for (final stop in draft.stops.where((item) => item.isIncluded)) {
      final day = stop.assignedDay ?? (draft.trip.durationDays == 1 ? 1 : null);
      if (day != null) {
        expectedByDay.putIfAbsent(day, () => {}).add(stop.destinationId);
      }
    }
    final preparedByDay = {
      for (final day in input.assignedDays)
        day.dayNumber: day.destinationIds.toSet(),
    };
    for (final entry in expectedByDay.entries) {
      if (!preparedByDay.containsKey(entry.key) ||
          !_sameIds(entry.value, preparedByDay[entry.key]!)) {
        throw const QualifiedMogaWorkflowException(
          'Prepared evidence changed an explicit destination day assignment.',
        );
      }
    }
  }

  /// Allows lifecycle-only changes (optimizing/result/accepted stage and a
  /// result-derived stop order) while rejecting any changed planning input.
  /// This lets the preparation done before MO-GA remain available for a
  /// tourist-initiated extension without trusting an obsolete draft timestamp.
  static bool _assessmentMatchesCurrentDraft(
    ItineraryDraft draft,
    PreparedQualifiedMogaAssessment assessment,
  ) {
    try {
      _validateAssessmentIdentity(draft, assessment.input);
    } on QualifiedMogaWorkflowException {
      return false;
    }
    if (assessment.input.travelMode != draft.trip.travelMode) return false;
    final currentDays = <int, Set<String>>{};
    for (final stop in draft.stops.where((item) => item.isIncluded)) {
      final day = stop.assignedDay ?? (draft.trip.durationDays == 1 ? 1 : null);
      if (day == null) return false;
      currentDays.putIfAbsent(day, () => {}).add(stop.destinationId);
      final endpoint =
          assessment.input.destinationEndpoints[stop.destinationId];
      if (endpoint == null ||
          endpoint.coordinates.latitude != stop.destination.latitude ||
          endpoint.coordinates.longitude != stop.destination.longitude) {
        return false;
      }
    }
    final preparedDays = {
      for (final day in assessment.input.assignedDays)
        day.dayNumber: day.destinationIds.toSet(),
    };
    if (currentDays.length != preparedDays.length) return false;
    for (final entry in currentDays.entries) {
      if (!preparedDays.containsKey(entry.key) ||
          !_sameIds(entry.value, preparedDays[entry.key]!)) {
        return false;
      }
    }
    return true;
  }

  static bool _sameRevisionIds(
    PreBookedReservation left,
    PreBookedReservation right,
  ) {
    if (left.extensionHistory.length != right.extensionHistory.length) {
      return false;
    }
    for (var index = 0; index < left.extensionHistory.length; index++) {
      if (left.extensionHistory[index].revisionId !=
          right.extensionHistory[index].revisionId) {
        return false;
      }
    }
    return true;
  }

  static bool _sameTrip(TripConfiguration left, TripConfiguration right) =>
      left.startDate == right.startDate &&
      left.durationDays == right.durationDays &&
      left.availableHoursPerDay == right.availableHoursPerDay &&
      left.dailyStartMinute == right.dailyStartMinute &&
      left.budgetMinimum == right.budgetMinimum &&
      left.budgetMaximum == right.budgetMaximum &&
      left.budgetBasis == right.budgetBasis &&
      left.currency == right.currency &&
      left.totalGroupSize == right.totalGroupSize &&
      left.childrenCount == right.childrenCount &&
      left.eldersCount == right.eldersCount &&
      left.origin?.latitude == right.origin?.latitude &&
      left.origin?.longitude == right.origin?.longitude &&
      left.origin?.label == right.origin?.label &&
      left.travelMode == right.travelMode &&
      left.requiredTransfers.length == right.requiredTransfers.length &&
      List.generate(left.requiredTransfers.length, (index) {
        final a = left.requiredTransfers[index];
        final b = right.requiredTransfers[index];
        return a.fromDestinationId == b.fromDestinationId &&
            a.toDestinationId == b.toDestinationId &&
            a.kind == b.kind;
      }).every((value) => value);

  static List<String> _selectedIds(ItineraryDraft draft) => draft.stops
      .where((stop) => stop.isIncluded)
      .map((stop) => stop.destinationId)
      .toList();

  static bool _sameIds(Iterable<String> left, Iterable<String> right) {
    final a = left.toSet();
    final b = right.toSet();
    return a.length == left.length &&
        b.length == right.length &&
        a.length == b.length &&
        a.containsAll(b);
  }
}

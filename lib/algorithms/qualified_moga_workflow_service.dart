import '../models/itinerary_draft.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import 'reservation_aware_moga_scheduler.dart';
import 'pre_booked_extension_reassessment.dart';
import '../models/pre_booked_reservation.dart';

/// All provider work and evidence qualification happens here, before MO-GA.
/// Implementations may use PreparedRouteMatrixBuilder and must not make
/// provider calls from the optimizer or its candidate evaluators.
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
  final QualifiedMogaOptimizer optimizer;

  QualifiedMogaWorkflowService({
    required this.assessmentPreparer,
    this.extensionReassessment,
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
  }) {
    final handler = extensionReassessment;
    if (handler == null) {
      throw const QualifiedMogaWorkflowException(
        'Extension route reassessment is unavailable until a qualified extension evidence handler is configured. The tourist report remains in the local arrangement history.',
      );
    }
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

    final assessment = await assessmentPreparer.prepare(draft);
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
    return result;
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

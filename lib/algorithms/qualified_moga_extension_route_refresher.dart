import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import 'pre_booked_extension_reassessment.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import 'qualified_moga_workflow_service.dart';
import 'reservation_aware_moga_scheduler.dart';

typedef QualifiedMogaRouteContextFactory =
    PreparedRouteContext Function(DateTime itineraryDate, DateTime assessedAt);

/// Rebuilds the required route matrix for a reported arrangement revision,
/// reusing only routes that the configured provider freshness policy accepts.
/// Route requests finish before the synchronous optimizer is invoked.
class QualifiedMogaExtensionRouteRefresher {
  final PreparedRouteMatrixBuilder routeMatrixBuilder;
  final QualifiedMogaRouteContextFactory routeContextFor;
  final DateTime Function() clock;

  QualifiedMogaExtensionRouteRefresher({
    required this.routeMatrixBuilder,
    required this.routeContextFor,
    DateTime Function()? clock,
  }) : clock = clock ?? _qualifiedMogaUtcNow;

  Future<PreBookedExtensionReassessmentProposal> reassess({
    required ItineraryDraft acceptedDraft,
    required PreparedQualifiedMogaAssessment previousAssessment,
    required String reservationId,
    required ReservationExtensionKind kind,
    required ReservationTimingSnapshot reportedTiming,
    required DateTime reportedAt,
    required String extensionRevisionId,
    required String proposalId,
    String? reason,
    required QualifiedMogaOptimizer optimizer,
    required bool Function() isCurrent,
  }) async {
    final originalInput = previousAssessment.input;
    if (originalInput.itineraryDraftId != acceptedDraft.id) {
      throw const QualifiedMogaWorkflowException(
        'The prepared route assessment does not belong to this itinerary.',
      );
    }
    final reservation = acceptedDraft.preBookedReservations
        .where((item) => item.id == reservationId)
        .firstOrNull;
    if (reservation == null ||
        !originalInput.preBookedSnapshots.any(
          (item) => item.id == reservationId,
        )) {
      throw const QualifiedMogaWorkflowException(
        'The arrangement revision does not match the prepared itinerary evidence.',
      );
    }
    if (previousAssessment.reservationContext == null) {
      throw const QualifiedMogaWorkflowException(
        'Extension route reassessment requires the accepted protected-commitment schedule context.',
      );
    }
    final reportSnapshot = acceptedDraft.recordPreBookedExtension(
      reservationId: reservationId,
      kind: kind,
      reportedTiming: reportedTiming,
      reportedAt: reportedAt,
      reason: reason,
      revisionId: extensionRevisionId,
    );
    final revisedReservation = reportSnapshot.preBookedReservations.firstWhere(
      (item) => item.id == reservationId,
    );
    final revisedContext = _replaceReservation(
      previousAssessment.reservationContext,
      revisedReservation,
    );
    final assessedAt = clock().toUtc();
    final revisedDays = originalInput.assignedDays;
    final requiredByDay = <int, List<RequiredDirectedRouteLeg>>{};
    for (final day in revisedDays) {
      final date = day.itineraryDate;
      if (date == null) continue;
      final executionOriginIdentity =
          revisedContext?.executionDayNumber == day.dayNumber
          ? revisedContext?.executionOriginEndpointIdentity
          : null;
      final executionOrigin = executionOriginIdentity == null
          ? null
          : originalInput.destinationEndpoints[executionOriginIdentity] ??
                originalInput.commitmentEndpoints
                    .where(
                      (endpoint) =>
                          endpoint.identity == executionOriginIdentity,
                    )
                    .firstOrNull ??
                originalInput.suppliedOrigins
                    .where(
                      (endpoint) =>
                          endpoint.identity == executionOriginIdentity,
                    )
                    .firstOrNull;
      if (executionOriginIdentity != null && executionOrigin == null) {
        throw const QualifiedMogaWorkflowException(
          'The latest completed-stop execution origin has no prepared route endpoint.',
        );
      }
      final refreshDay = PreparedOptimizerDay(
        dayNumber: day.dayNumber,
        itineraryDate: date,
        destinationIds: day.destinationIds,
        suppliedOrigin: executionOrigin ?? day.suppliedOrigin,
      );
      final legs = requiredRouteLegsForAssignedDays(
        days: [refreshDay],
        originsByDay: const {},
        destinationEndpoints: originalInput.destinationEndpoints,
      ).toList();
      final origin = refreshDay.suppliedOrigin;
      final stops = <String, OptimizerRouteEndpoint>{
        for (final endpoint
            in day.destinationIds
                .map((id) => originalInput.destinationEndpoints[id])
                .nonNulls)
          endpoint.identity: endpoint,
      };
      for (final placement in revisedContext?.commitments ?? const []) {
        final clockEvidence =
            revisedContext?.accommodationClockEvidenceByReservationId[placement
                .reservation
                .id];
        final checkInKey = clockEvidence?.checkInRouteKey;
        if (checkInKey != null && _sameDate(checkInKey.itineraryDate, date)) {
          final from = origin?.identity == checkInKey.fromIdentity
              ? origin
              : originalInput.suppliedOrigins
                        .where(
                          (item) => item.identity == checkInKey.fromIdentity,
                        )
                        .firstOrNull ??
                    originalInput.commitmentEndpoints
                        .where(
                          (item) => item.identity == checkInKey.fromIdentity,
                        )
                        .firstOrNull;
          final to = originalInput.commitmentEndpoints
              .where((item) => item.identity == checkInKey.toIdentity)
              .firstOrNull;
          if (from != null && to != null && from.isValid && to.isValid) {
            legs.add(
              RequiredDirectedRouteLeg(from: from, to: to, itineraryDate: date),
            );
          }
        }

        final appointment =
            placement.reservation.effectiveReportedTiming.appointmentTime;
        if (appointment == null ||
            _appointmentDay(appointment, acceptedDraft) != day.dayNumber) {
          continue;
        }
        final endpoint = originalInput.commitmentEndpoints
            .where((item) => item.identity == placement.endpointIdentity)
            .firstOrNull;
        if (endpoint != null && endpoint.isValid) {
          stops[endpoint.identity] = endpoint;
        }
      }
      for (final event in revisedContext?.accommodationEvents ?? const []) {
        if (event.dayNumber != day.dayNumber) continue;
        final endpoint = originalInput.commitmentEndpoints
            .where((item) => item.identity == event.endpointIdentity)
            .firstOrNull;
        if (endpoint != null && endpoint.isValid) {
          stops[endpoint.identity] = endpoint;
        }
      }
      if (origin != null) {
        for (final endpoint in stops.values) {
          legs.add(
            RequiredDirectedRouteLeg(
              from: origin,
              to: endpoint,
              itineraryDate: date,
            ),
          );
        }
      }
      final routeEndpoints = stops.values.toList();
      for (final from in routeEndpoints) {
        for (final to in routeEndpoints) {
          if (from.identity == to.identity) continue;
          legs.add(
            RequiredDirectedRouteLeg(from: from, to: to, itineraryDate: date),
          );
        }
      }
      requiredByDay[day.dayNumber] = legs;
    }

    final matrices = <PreparedRouteMatrix>[];
    String? assessmentContextId;
    for (final day in revisedDays) {
      final date = day.itineraryDate;
      if (date == null) continue;
      final routeContext = routeContextFor(date, assessedAt);
      if (routeContext.mode != originalInput.travelMode ||
          !_sameDate(routeContext.itineraryDate, date)) {
        throw const QualifiedMogaWorkflowException(
          'The refreshed route context does not match the assigned day and travel mode.',
        );
      }
      assessmentContextId ??= routeContext.assessmentContextId;
      if (routeContext.assessmentContextId != assessmentContextId) {
        throw const QualifiedMogaWorkflowException(
          'All refreshed daily route contexts must share one assessment identity.',
        );
      }
      matrices.add(
        await routeMatrixBuilder.prepare(
          requiredLegs: requiredByDay[day.dayNumber] ?? const [],
          context: routeContext,
          assessedAt: assessedAt,
          requiredTransfers: originalInput.requiredTransfers,
          previousMatrix: originalInput.routeMatrix,
        ),
      );
      if (!isCurrent()) {
        throw const QualifiedMogaWorkflowException(
          'A newer arrangement revision superseded this route refresh.',
        );
      }
    }
    final contextId = assessmentContextId ?? originalInput.assessmentContextId;
    final routeEntries = <DirectedRouteKey, PreparedRouteEvidence>{};
    for (final matrix in matrices) {
      routeEntries.addAll(matrix.entries);
    }
    final matrix = PreparedRouteMatrix(
      entries: routeEntries,
      assessmentContextId: contextId,
      assessedAt: assessedAt,
    );
    final revisedInput = _copyInput(
      originalInput,
      routeMatrix: matrix,
      assessmentContextId: contextId,
      preBookedSnapshots: originalInput.preBookedSnapshots
          .map((item) => item.id == reservationId ? revisedReservation : item)
          .toList(),
    );
    final scheduleInputs = QualifiedMogaScheduleInputs(
      assessedAt: assessedAt,
      dailyCapacityMinutes:
          previousAssessment.scheduleInputs.dailyCapacityMinutes,
      dailyStartMinute: previousAssessment.scheduleInputs.dailyStartMinute,
      operatingHours: previousAssessment.scheduleInputs.operatingHours,
      destinationEligibility:
          previousAssessment.scheduleInputs.destinationEligibility,
    );
    final result = optimizer.optimize(
      input: revisedInput,
      scheduleInputs: scheduleInputs,
      reservationContext: revisedContext,
    );
    if (!isCurrent()) {
      throw const QualifiedMogaWorkflowException(
        'A newer arrangement revision superseded this optimization proposal.',
      );
    }
    return PreBookedExtensionReassessmentProposal(
      proposalId: proposalId,
      sourceDraftId: acceptedDraft.id,
      sourceDraftUpdatedAt: reportSnapshot.updatedAt,
      arrangementId: reservationId,
      extensionRevisionId: extensionRevisionId,
      reportedArrangementDraftSnapshot: reportSnapshot,
      optimization: result,
      affectedDayNumbers: _affectedDays(
        acceptedDraft,
        revisedReservation.effectiveReportedTiming,
        revisedDays,
      ),
    );
  }

  ReservationAwareMogaContext? _replaceReservation(
    ReservationAwareMogaContext? context,
    PreBookedReservation replacement,
  ) {
    if (context == null) return null;
    return ReservationAwareMogaContext(
      commitments: context.commitments
          .map(
            (item) => item.reservation.id == replacement.id
                ? ProtectedCommitmentPlacement(
                    reservation: replacement,
                    endpointIdentity: item.endpointIdentity,
                    dayNumber: item.dayNumber,
                  )
                : item,
          )
          .toList(),
      appointmentToDestinationId: context.appointmentToDestinationId,
      ambiguousAssociationArrangementIds:
          context.ambiguousAssociationArrangementIds,
      completedStops: context.completedStops,
      accommodationOriginReservationIdByDay:
          context.accommodationOriginReservationIdByDay,
      accommodationClockEvidenceByReservationId:
          context.accommodationClockEvidenceByReservationId,
      accommodationEvents: context.accommodationEvents,
      overnightMovements: context.overnightMovements,
      unresolvedOvernightContinuities: context.unresolvedOvernightContinuities,
      sameLocationOvernightContinuities:
          context.sameLocationOvernightContinuities,
      executionOriginEndpointIdentity: context.executionOriginEndpointIdentity,
      executionAssessmentAt: context.executionAssessmentAt,
      executionDayNumber: context.executionDayNumber,
    );
  }

  Set<int> _affectedDays(
    ItineraryDraft draft,
    ReservationTimingSnapshot timing,
    List<PreparedOptimizerDay> days,
  ) {
    final appointment = timing.appointmentTime;
    final changedStart = appointment?.startsAt.toUtc().add(
      const Duration(hours: 8),
    );
    final stayStart = timing.accommodationStay?.checkInDate;
    final start = draft.trip.startDate;
    final changedDay = changedStart != null && start != null
        ? DateTime.utc(changedStart.year, changedStart.month, changedStart.day)
                  .difference(DateTime.utc(start.year, start.month, start.day))
                  .inDays +
              1
        : stayStart != null && start != null
        ? DateTime.utc(stayStart.year, stayStart.month, stayStart.day)
                  .difference(DateTime.utc(start.year, start.month, start.day))
                  .inDays +
              1
        : 1;
    return {
      for (final day in days)
        if (day.dayNumber >= changedDay) day.dayNumber,
    };
  }

  int? _appointmentDay(ReservationAppointmentTime time, ItineraryDraft draft) {
    final start = draft.trip.startDate;
    if (start == null) return null;
    final local = time.startsAt.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(
          local.year,
          local.month,
          local.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
        1;
  }

  static PreparedMogaOptimizationInput _copyInput(
    PreparedMogaOptimizationInput input, {
    required PreparedRouteMatrix routeMatrix,
    required String assessmentContextId,
    required List<PreBookedReservation> preBookedSnapshots,
  }) => PreparedMogaOptimizationInput(
    itineraryDraftId: input.itineraryDraftId,
    planningMethod: input.planningMethod,
    selectedDestinationUuids: input.selectedDestinationUuids,
    destinationEndpoints: input.destinationEndpoints,
    tripConfiguration: input.tripConfiguration,
    assignedDays: input.assignedDays,
    suppliedOrigins: input.suppliedOrigins,
    commitmentEndpoints: input.commitmentEndpoints,
    travelMode: input.travelMode,
    routeMatrix: routeMatrix,
    visitDurationEvidence: input.visitDurationEvidence,
    mandatoryCostEvidence: input.mandatoryCostEvidence,
    mandatoryArrangementCostEvidence: input.mandatoryArrangementCostEvidence,
    explicitlyLinkedCostItemIds: input.explicitlyLinkedCostItemIds,
    preBookedSnapshots: preBookedSnapshots,
    requiredTransfers: input.requiredTransfers,
    assessmentContextId: assessmentContextId,
    diagnostics: input.diagnostics,
  );

  bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

DateTime _qualifiedMogaUtcNow() => DateTime.now().toUtc();

extension _ExtensionFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}

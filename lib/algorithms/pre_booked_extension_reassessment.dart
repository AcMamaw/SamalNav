import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import 'reservation_aware_moga_scheduler.dart';

/// A review-only result of reassessing a tourist-reported arrangement change.
/// The accepted draft is never mutated or replaced by this operation.
class PreBookedExtensionReassessmentProposal {
  final String proposalId;
  final String sourceDraftId;
  final DateTime sourceDraftUpdatedAt;
  final String arrangementId;
  final String extensionRevisionId;
  final ItineraryDraft reportedArrangementDraftSnapshot;
  final QualifiedMogaOptimizationResult optimization;
  final Set<int> affectedDayNumbers;

  PreBookedExtensionReassessmentProposal({
    required this.proposalId,
    required this.sourceDraftId,
    required this.sourceDraftUpdatedAt,
    required this.arrangementId,
    required this.extensionRevisionId,
    required this.reportedArrangementDraftSnapshot,
    required this.optimization,
    required Set<int> affectedDayNumbers,
  }) : affectedDayNumbers = Set.unmodifiable(affectedDayNumbers);

  /// Applying a proposal requires explicit approval and an unchanged source
  /// draft version. This value object deliberately provides no apply method.
  bool canApplyTo(
    ItineraryDraft currentDraft, {
    required bool touristApproved,
  }) =>
      touristApproved &&
      currentDraft.id == sourceDraftId &&
      currentDraft.updatedAt == sourceDraftUpdatedAt &&
      currentDraft.preBookedReservations
              .where((item) => item.id == arrangementId)
              .firstOrNull
              ?.extensionHistory
              .lastOrNull
              ?.revisionId ==
          extensionRevisionId;
}

/// Pure local reassessment over prepared evidence. No provider or persistence
/// calls occur here; callers persist the tourist report separately and present
/// the resulting itinerary proposal for approval.
class PreBookedExtensionReassessment {
  const PreBookedExtensionReassessment();

  PreBookedExtensionReassessmentProposal createProposal({
    required ItineraryDraft acceptedDraft,
    required PreparedMogaOptimizationInput preparedInput,
    required QualifiedMogaScheduleInputs scheduleInputs,
    required ReservationAwareMogaContext reservationContext,
    required String reservationId,
    required ReservationExtensionKind kind,
    required ReservationTimingSnapshot reportedTiming,
    required DateTime reportedAt,
    required String proposalId,
    required String extensionRevisionId,
    String? reason,
    required QualifiedMogaOptimizer optimizer,
  }) {
    if (preparedInput.itineraryDraftId != acceptedDraft.id ||
        reservationId.trim().isEmpty ||
        proposalId.trim().isEmpty ||
        extensionRevisionId.trim().isEmpty) {
      throw ArgumentError(
        'Draft, arrangement, and proposal identities must match and be nonempty.',
      );
    }
    final accepted = acceptedDraft.preBookedReservations
        .where((item) => item.id == reservationId)
        .firstOrNull;
    if (accepted == null ||
        !preparedInput.preBookedSnapshots.any(
          (item) => item.id == reservationId,
        )) {
      throw ArgumentError(
        'The arrangement must exist in both draft and prepared input.',
      );
    }
    final placement = reservationContext.commitments
        .where((item) => item.reservation.id == reservationId)
        .firstOrNull;
    if (placement == null) {
      throw ArgumentError(
        'Protected scheduling context is missing the arrangement.',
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
    final revised = reportSnapshot.preBookedReservations.firstWhere(
      (item) => item.id == reservationId,
    );
    final revisedInput = PreparedMogaOptimizationInput(
      itineraryDraftId: preparedInput.itineraryDraftId,
      planningMethod: preparedInput.planningMethod,
      selectedDestinationUuids: preparedInput.selectedDestinationUuids,
      destinationEndpoints: preparedInput.destinationEndpoints,
      tripConfiguration: preparedInput.tripConfiguration,
      assignedDays: preparedInput.assignedDays,
      suppliedOrigins: preparedInput.suppliedOrigins,
      commitmentEndpoints: preparedInput.commitmentEndpoints,
      travelMode: preparedInput.travelMode,
      routeMatrix: preparedInput.routeMatrix,
      visitDurationEvidence: preparedInput.visitDurationEvidence,
      mandatoryCostEvidence: preparedInput.mandatoryCostEvidence,
      mandatoryArrangementCostEvidence:
          preparedInput.mandatoryArrangementCostEvidence,
      explicitlyLinkedCostItemIds: preparedInput.explicitlyLinkedCostItemIds,
      preBookedSnapshots: preparedInput.preBookedSnapshots
          .map((item) => item.id == reservationId ? revised : item)
          .toList(),
      requiredTransfers: preparedInput.requiredTransfers,
      assessmentContextId: preparedInput.assessmentContextId,
      diagnostics: preparedInput.diagnostics,
    );
    final revisedContext = ReservationAwareMogaContext(
      commitments: reservationContext.commitments
          .map(
            (item) => item.reservation.id == reservationId
                ? ProtectedCommitmentPlacement(
                    reservation: revised,
                    endpointIdentity: item.endpointIdentity,
                    dayNumber: item.dayNumber,
                  )
                : item,
          )
          .toList(),
      appointmentToDestinationId: reservationContext.appointmentToDestinationId,
      ambiguousAssociationArrangementIds:
          reservationContext.ambiguousAssociationArrangementIds,
      completedStops: reservationContext.completedStops,
      accommodationOriginReservationIdByDay:
          reservationContext.accommodationOriginReservationIdByDay,
      accommodationClockEvidenceByReservationId:
          reservationContext.accommodationClockEvidenceByReservationId,
      executionOriginEndpointIdentity:
          reservationContext.executionOriginEndpointIdentity,
      executionAssessmentAt: reservationContext.executionAssessmentAt,
      executionDayNumber: reservationContext.executionDayNumber,
    );
    final result = optimizer.optimize(
      input: revisedInput,
      scheduleInputs: scheduleInputs,
      reservationContext: revisedContext,
    );
    final timing = revised.effectiveReportedTiming;
    final changedDate = timing.appointmentTime?.startsAt.toUtc().add(
      const Duration(hours: 8),
    );
    final stayDate = timing.accommodationStay?.checkInDate;
    final tripStart = acceptedDraft.trip.startDate;
    final changedDay = changedDate != null && tripStart != null
        ? DateTime.utc(changedDate.year, changedDate.month, changedDate.day)
                  .difference(
                    DateTime.utc(
                      tripStart.year,
                      tripStart.month,
                      tripStart.day,
                    ),
                  )
                  .inDays +
              1
        : stayDate != null && tripStart != null
        ? DateTime.utc(stayDate.year, stayDate.month, stayDate.day)
                  .difference(
                    DateTime.utc(
                      tripStart.year,
                      tripStart.month,
                      tripStart.day,
                    ),
                  )
                  .inDays +
              1
        : 1;
    return PreBookedExtensionReassessmentProposal(
      proposalId: proposalId,
      sourceDraftId: acceptedDraft.id,
      sourceDraftUpdatedAt: reportSnapshot.updatedAt,
      arrangementId: reservationId,
      extensionRevisionId: extensionRevisionId,
      reportedArrangementDraftSnapshot: reportSnapshot,
      optimization: result,
      affectedDayNumbers: {
        for (final day in preparedInput.assignedDays)
          if (day.dayNumber >= changedDay) day.dayNumber,
      },
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }

  T? get lastOrNull {
    final iterator = this.iterator;
    T? last;
    while (iterator.moveNext()) {
      last = iterator.current;
    }
    return last;
  }
}

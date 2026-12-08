import 'dart:math';

import 'cars_available_time_evidence.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import '../models/pre_booked_reservation.dart';

const protectedCommitmentGenePrefix = '\u0000protected-commitment:';

String protectedCommitmentGene(String arrangementId) =>
    '$protectedCommitmentGenePrefix$arrangementId';

bool isProtectedCommitmentGene(String gene) =>
    gene.startsWith(protectedCommitmentGenePrefix);

String? arrangementIdFromProtectedGene(String gene) =>
    isProtectedCommitmentGene(gene)
    ? gene.substring(protectedCommitmentGenePrefix.length)
    : null;

/// Explicit location and day context for a tourist-reported arrangement.
/// Endpoint identities must already exist in the prepared route input.
class ProtectedCommitmentPlacement {
  final PreBookedReservation reservation;
  final String endpointIdentity;
  final int? dayNumber;

  const ProtectedCommitmentPlacement({
    required this.reservation,
    required this.endpointIdentity,
    this.dayNumber,
  });
}

/// Historical execution evidence supplied by a caller. Completed work is
/// carried in results but is never introduced into the mutable chromosome.
class CompletedStopExecutionSnapshot {
  final String destinationId;
  final DateTime? actualStartedAt;
  final DateTime? actualCompletedAt;
  final String? executionOriginEndpointIdentity;
  final String? sourceReference;

  const CompletedStopExecutionSnapshot({
    required this.destinationId,
    required this.actualStartedAt,
    required this.actualCompletedAt,
    required this.executionOriginEndpointIdentity,
    required this.sourceReference,
  });
}

/// Inputs needed to enable the qualified reservation-aware path. Associations
/// are explicit and one-to-one; there is no name/coordinate-based merging.
class ReservationAwareMogaContext {
  final List<ProtectedCommitmentPlacement> commitments;
  final Map<String, String> appointmentToDestinationId;
  final Set<String> ambiguousAssociationArrangementIds;
  final List<CompletedStopExecutionSnapshot> completedStops;
  final Map<int, String> accommodationOriginReservationIdByDay;
  final String? executionOriginEndpointIdentity;
  final DateTime? executionAssessmentAt;
  final int? executionDayNumber;

  ReservationAwareMogaContext({
    required List<ProtectedCommitmentPlacement> commitments,
    Map<String, String> appointmentToDestinationId = const {},
    Set<String> ambiguousAssociationArrangementIds = const {},
    List<CompletedStopExecutionSnapshot> completedStops = const [],
    Map<int, String> accommodationOriginReservationIdByDay = const {},
    this.executionOriginEndpointIdentity,
    this.executionAssessmentAt,
    this.executionDayNumber,
  }) : commitments = List.unmodifiable(commitments),
       appointmentToDestinationId = Map.unmodifiable(
         appointmentToDestinationId,
       ),
       ambiguousAssociationArrangementIds = Set.unmodifiable(
         ambiguousAssociationArrangementIds,
       ),
       completedStops = List.unmodifiable(completedStops),
       accommodationOriginReservationIdByDay = Map.unmodifiable(
         accommodationOriginReservationIdByDay,
       );
}

class ProtectedCommitmentSchedule {
  final String arrangementId;
  final PreBookedReservationType type;
  final int dayNumber;
  final String endpointIdentity;
  final double? arrivalMinute;
  final double? fixedStartMinute;
  final double? fixedEndMinute;
  final double? durationMinutes;
  final double? requiredWaitingMinutes;
  final List<MogaConstraintDiagnostic> diagnostics;

  ProtectedCommitmentSchedule({
    required this.arrangementId,
    required this.type,
    required this.dayNumber,
    required this.endpointIdentity,
    required this.arrivalMinute,
    required this.fixedStartMinute,
    required this.fixedEndMinute,
    required this.durationMinutes,
    required this.requiredWaitingMinutes,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) : diagnostics = List.unmodifiable(diagnostics);
}

class ReservationAwareDayEvaluation {
  final int dayNumber;
  final double? travelDistanceKm;
  final double? travelMinutes;
  final double? flexibleVisitMinutes;
  final double? commitmentMinutes;
  final double? requiredWaitingMinutes;
  final double? workloadMinutes;
  final double? remainingCapacityMinutes;
  final double? utilization;
  final List<ProtectedCommitmentSchedule> commitments;
  final List<QualifiedMogaStopSchedule> stops;
  final List<PreparedRouteEvidence> routeLegs;
  final Map<String, QualifiedOperatingHoursEvidence> operatingHoursEvidence;
  final List<MogaConstraintDiagnostic> diagnostics;

  ReservationAwareDayEvaluation({
    required this.dayNumber,
    required this.travelDistanceKm,
    required this.travelMinutes,
    required this.flexibleVisitMinutes,
    required this.commitmentMinutes,
    required this.requiredWaitingMinutes,
    required this.workloadMinutes,
    required this.remainingCapacityMinutes,
    required this.utilization,
    required List<ProtectedCommitmentSchedule> commitments,
    required List<QualifiedMogaStopSchedule> stops,
    required List<PreparedRouteEvidence> routeLegs,
    required Map<String, QualifiedOperatingHoursEvidence>
    operatingHoursEvidence,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) : commitments = List.unmodifiable(commitments),
       stops = List.unmodifiable(stops),
       routeLegs = List.unmodifiable(routeLegs),
       operatingHoursEvidence = Map.unmodifiable(operatingHoursEvidence),
       diagnostics = List.unmodifiable(diagnostics);
}

/// Synchronous schedule evaluator over prepared evidence only. It neither
/// calls a provider nor mutates reservations, drafts, or commitment timing.
class ReservationAwareMogaScheduler {
  const ReservationAwareMogaScheduler();

  ReservationAwareDayEvaluation evaluateDay({
    required PreparedMogaOptimizationInput input,
    required QualifiedMogaScheduleInputs scheduleInputs,
    required ReservationAwareMogaContext context,
    required PreparedOptimizerDay day,
    required List<String> scheduleGenes,
  }) {
    final diagnostics = <MogaConstraintDiagnostic>[];
    final date = day.itineraryDate;
    final mode = input.travelMode;
    final capacity = scheduleInputs.dailyCapacityMinutes[day.dayNumber];
    final reservations = _appointmentsForDay(
      context: context,
      dayNumber: day.dayNumber,
      tripStartDate: input.tripConfiguration.startDate,
      tripDays: input.tripConfiguration.durationDays,
      diagnostics: diagnostics,
    );
    for (final appointment in reservations) {
      final endpoint = input.commitmentEndpoints
          .where(
            (item) => item.identity == appointment.placement.endpointIdentity,
          )
          .firstOrNull;
      if (endpoint == null || !endpoint.isValid) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-location',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: appointment.placement.reservation.id,
            explanation:
                'Protected arrangement identity is retained, but no valid qualified endpoint/location evidence is prepared.',
          ),
        );
      }
    }
    _assessAccommodation(
      input: input,
      context: context,
      day: day,
      diagnostics: diagnostics,
    );
    _assessOverlaps(reservations, diagnostics, day.dayNumber);

    final linkedDestinations = <String>{};
    for (final entry in context.appointmentToDestinationId.entries) {
      if (entry.value.trim().isEmpty) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'visit-arrangement-association',
            status: MogaConstraintStatus.unknown,
            routeIdentity: entry.key,
            explanation: 'Explicit linked destination identity is empty.',
          ),
        );
      } else if (!linkedDestinations.add(entry.value)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'visit-arrangement-association',
            status: MogaConstraintStatus.unknown,
            destinationId: entry.value,
            explanation:
                'Multiple arrangement records point to one destination; visit duration and cost association is ambiguous.',
          ),
        );
      }
    }
    for (final reservationId in context.ambiguousAssociationArrangementIds) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'visit-arrangement-association',
          status: MogaConstraintStatus.unknown,
          routeIdentity: reservationId,
          explanation:
              'A possible visit-to-arrangement link is ambiguous; both records are preserved as distinct schedule records.',
        ),
      );
    }
    final linkedForDay = context.appointmentToDestinationId.values.toSet();
    for (final entry in context.appointmentToDestinationId.entries) {
      final placement = context.commitments
          .where((item) => item.reservation.id == entry.key)
          .firstOrNull;
      final appointment =
          placement?.reservation.effectiveReportedTiming.appointmentTime;
      final assignedDays = input.assignedDays
          .where((item) => item.destinationIds.contains(entry.value))
          .map((item) => item.dayNumber)
          .toSet();
      final appointmentDay =
          placement?.dayNumber ??
          (appointment == null || input.tripConfiguration.startDate == null
              ? null
              : DateTime.utc(
                          appointment.startsAt
                              .toUtc()
                              .add(const Duration(hours: 8))
                              .year,
                          appointment.startsAt
                              .toUtc()
                              .add(const Duration(hours: 8))
                              .month,
                          appointment.startsAt
                              .toUtc()
                              .add(const Duration(hours: 8))
                              .day,
                        )
                        .difference(
                          DateTime.utc(
                            input.tripConfiguration.startDate!.year,
                            input.tripConfiguration.startDate!.month,
                            input.tripConfiguration.startDate!.day,
                          ),
                        )
                        .inDays +
                    1);
      if (appointmentDay != null &&
          assignedDays.isNotEmpty &&
          !assignedDays.contains(appointmentDay)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'visit-arrangement-association-day',
            status: MogaConstraintStatus.violated,
            dayNumber: appointmentDay,
            destinationId: entry.value,
            routeIdentity: entry.key,
            explanation:
                'The explicitly linked selected visit is assigned to a different day than its protected arrangement; neither record is moved or removed.',
          ),
        );
      }
    }
    final routeEvidence = <PreparedRouteEvidence>[];
    var routeKm = 0.0;
    var routeMinutes = 0.0;
    var routeComplete = date != null && mode != null;
    var visitTotal = 0.0;
    var visitsComplete = true;
    var commitmentTotal = 0.0;
    var commitmentsComplete = true;
    var requiredWaiting = 0.0;
    final useExecutionOrigin =
        context.executionDayNumber == day.dayNumber &&
        context.executionOriginEndpointIdentity != null;
    var timeCursor = useExecutionOrigin
        ? _manilaMinuteOfDay(context.executionAssessmentAt)
        : scheduleInputs.dailyStartMinute[day.dayNumber];
    var currentEndpoint = useExecutionOrigin
        ? context.executionOriginEndpointIdentity
        : day.suppliedOrigin?.identity;
    final anchorPositions = <String, int>{};
    for (var index = 0; index < scheduleGenes.length; index++) {
      final id = arrangementIdFromProtectedGene(scheduleGenes[index]);
      if (id == null) continue;
      if (anchorPositions.containsKey(id)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-anchor-identity',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: id,
            explanation: 'A protected commitment anchor is duplicated.',
          ),
        );
      } else {
        anchorPositions[id] = index;
      }
    }
    var consumedGenePosition = -1;
    final commitmentSchedules = <ProtectedCommitmentSchedule>[];
    final stopSchedules = <QualifiedMogaStopSchedule>[];

    PreparedRouteEvidence? route(String? from, String to) {
      if (from == null || from.isEmpty || date == null || mode == null) {
        return null;
      }
      return input.routeMatrix[DirectedRouteKey(
        from,
        to,
        itineraryDate: date,
        mode: mode,
      )];
    }

    double? addRoute(String? from, String to, {String? arrangementId}) {
      final evidence = route(from, to);
      if (evidence == null ||
          !evidence.isQualified ||
          evidence.key.fromIdentity != from ||
          evidence.key.toIdentity != to ||
          evidence.from.identity != from ||
          evidence.to.identity != to ||
          evidence.mode != mode ||
          date == null ||
          !_sameDate(evidence.itineraryDate, date) ||
          evidence.assessedAt != input.routeMatrix.assessedAt ||
          evidence.retrievedAt == null ||
          evidence.retrievedAt!.isAfter(input.routeMatrix.assessedAt) ||
          evidence.providerIdentifier?.trim().isNotEmpty != true ||
          evidence.routingProfile?.trim().isNotEmpty != true ||
          evidence.qualificationPolicyId?.trim().isNotEmpty != true ||
          evidence.source?.trim().isNotEmpty != true ||
          evidence.distanceKm == null ||
          evidence.durationMinutes == null ||
          !evidence.distanceKm!.isFinite ||
          evidence.distanceKm! < 0 ||
          !evidence.durationMinutes!.isFinite ||
          evidence.durationMinutes! < 0) {
        routeComplete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'protected-required-route',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: '${from ?? '(unknown-origin)'}->$to',
            explanation:
                'Qualified prepared directional route evidence is missing or invalid; no geometric, speed, or zero-time fallback was used.',
          ),
        );
        if (arrangementId != null) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'commitment-route',
              status: MogaConstraintStatus.unknown,
              dayNumber: day.dayNumber,
              routeIdentity: '$from->$to',
              explanation:
                  'Required route to arrangement $arrangementId is unknown.',
            ),
          );
        }
        return null;
      }
      routeEvidence.add(evidence);
      routeKm += evidence.distanceKm!;
      routeMinutes += evidence.durationMinutes!;
      return evidence.durationMinutes;
    }

    double? visitDuration(String id) {
      final evidence = input.visitDurationEvidence[id];
      if (evidence == null ||
          evidence.candidateDestinationIdentifier != id ||
          evidence.availability != CarsTimeEvidenceAvailability.available ||
          evidence.qualification != CarsTimeEvidenceQualification.verified ||
          evidence.sourceReference.trim().isEmpty ||
          evidence.retrievedAt == null ||
          evidence.retrievedAt!.isAfter(input.routeMatrix.assessedAt) ||
          evidence.validUntil == null ||
          evidence.validUntil!.isBefore(input.routeMatrix.assessedAt) ||
          !evidence.duration.isFinite ||
          evidence.duration < 0) {
        return null;
      }
      final minutes = evidence.durationUnit.toMinutes(evidence.duration);
      return minutes.isFinite && minutes >= 0 ? minutes : null;
    }

    double? scheduleFlexible(String id) {
      final duration = visitDuration(id);
      if (duration == null) {
        visitsComplete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'flexible-visit-duration',
            status: MogaConstraintStatus.unknown,
            destinationId: id,
            dayNumber: day.dayNumber,
            explanation:
                'Qualified planned visit duration is unavailable for protected scheduling.',
          ),
        );
        return null;
      }
      final legDuration = addRoute(currentEndpoint, id);
      if (legDuration == null || timeCursor == null) {
        visitsComplete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'flexible-clock-schedule',
            status: MogaConstraintStatus.unknown,
            destinationId: id,
            dayNumber: day.dayNumber,
            explanation:
                'Absolute flexible-visit timing depends on a supplied start or established preceding end.',
          ),
        );
        return null;
      }
      final arrival = timeCursor! + legDuration;
      var start = arrival;
      final hours = scheduleInputs.operatingHours[day.dayNumber]?[id];
      if (hours == null ||
          date == null ||
          hours.destinationId != id ||
          hours.dayNumber != day.dayNumber ||
          !_sameDate(hours.itineraryDate, date) ||
          !_qualifiedHours(hours, input.routeMatrix.assessedAt)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'flexible-operating-hours',
            status: MogaConstraintStatus.unknown,
            destinationId: id,
            dayNumber: day.dayNumber,
            explanation:
                'Applicable operating-hour evidence is missing or unqualified.',
          ),
        );
      } else if (hours.status == OperatingHoursEvidenceStatus.qualified) {
        final window = hours.intervals
            .where((interval) => interval.isValid)
            .where(
              (interval) =>
                  max(arrival, interval.opensAtMinute) + duration <=
                  interval.closesAtMinute,
            )
            .firstOrNull;
        if (window == null) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'flexible-operating-hours-fit',
              status: MogaConstraintStatus.violated,
              destinationId: id,
              dayNumber: day.dayNumber,
              explanation:
                  'Visit cannot fit in any qualified operating interval.',
            ),
          );
          return null;
        }
        start = max(arrival, window.opensAtMinute);
      }
      final finish = start + duration;
      timeCursor = finish;
      currentEndpoint = id;
      visitTotal += duration;
      requiredWaiting += start - arrival;
      stopSchedules.add(
        QualifiedMogaStopSchedule(
          destinationId: id,
          dayNumber: day.dayNumber,
          arrivalMinute: arrival,
          visitStartMinute: start,
          visitEndMinute: finish,
          travelMinutes: legDuration,
          visitMinutes: duration,
          requiredWaitingMinutes: start - arrival,
        ),
      );
      return finish;
    }

    for (final appointment in reservations) {
      final reservation = appointment.placement.reservation;
      final endpointId = appointment.placement.endpointIdentity;
      final anchorPosition = anchorPositions[reservation.id];
      if (anchorPosition == null) {
        commitmentsComplete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-anchor-missing',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: reservation.id,
            explanation:
                'The protected arrangement is retained, but its appointment anchor is absent from the candidate chromosome.',
          ),
        );
      } else {
        if (anchorPosition <= consumedGenePosition) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'commitment-anchor-order',
              status: MogaConstraintStatus.violated,
              dayNumber: day.dayNumber,
              routeIdentity: reservation.id,
              explanation:
                  'Protected appointment anchors must retain their chronological order.',
            ),
          );
        }
        final upper = anchorPosition.clamp(0, scheduleGenes.length);
        final lower = (consumedGenePosition + 1).clamp(0, upper);
        for (final gene in scheduleGenes.sublist(lower, upper)) {
          if (isProtectedCommitmentGene(gene)) {
            diagnostics.add(
              MogaConstraintDiagnostic(
                identity: 'commitment-anchor-order',
                status: MogaConstraintStatus.violated,
                dayNumber: day.dayNumber,
                routeIdentity: gene,
                explanation:
                    'Protected appointment anchors must retain their chronological order.',
              ),
            );
            continue;
          }
          if (!linkedForDay.contains(gene)) scheduleFlexible(gene);
        }
        consumedGenePosition = upper;
      }
      final start = appointment.startMinute;
      if (start == null) {
        commitmentsComplete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-timing',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: reservation.id,
            explanation:
                'Tourist-reported appointment date or start time is unavailable.',
          ),
        );
        continue;
      }
      final travel = addRoute(
        currentEndpoint,
        endpointId,
        arrangementId: reservation.id,
      );
      final arrival = timeCursor == null || travel == null
          ? null
          : timeCursor! + travel;
      final appointmentEnd = appointment.endMinute;
      final scheduleDiagnostics = <MogaConstraintDiagnostic>[];
      if (arrival == null) {
        commitmentsComplete = false;
        final diagnostic = MogaConstraintDiagnostic(
          identity: 'commitment-arrival',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          routeIdentity: reservation.id,
          explanation:
              'Arrival cannot be established from the supplied clock and qualified preceding route evidence.',
        );
        diagnostics.add(diagnostic);
        scheduleDiagnostics.add(diagnostic);
      } else if (arrival > start) {
        final diagnostic = MogaConstraintDiagnostic(
          identity: 'commitment-late-arrival',
          status: MogaConstraintStatus.violated,
          dayNumber: day.dayNumber,
          routeIdentity: reservation.id,
          explanation:
              'Arrival is later than the tourist-reported fixed start.',
          observedValue: arrival,
          limit: start,
        );
        diagnostics.add(diagnostic);
        scheduleDiagnostics.add(diagnostic);
      } else {
        final wait = start - arrival;
        requiredWaiting += wait;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-arrival',
            status: MogaConstraintStatus.satisfied,
            dayNumber: day.dayNumber,
            routeIdentity: reservation.id,
            explanation:
                'Arrival meets the supplied fixed appointment start without an added buffer.',
            observedValue: arrival,
            limit: start,
          ),
        );
      }
      final duration = appointment.endMinute == null
          ? null
          : appointment.endMinute! - start;
      if (duration == null) {
        commitmentsComplete = false;
        final diagnostic = MogaConstraintDiagnostic(
          identity: 'commitment-duration',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          routeIdentity: reservation.id,
          explanation: appointmentEnd == null
              ? 'Start-only commitment has no supplied end or duration; downstream absolute timing is unknown.'
              : 'The supplied commitment end is on another local date; cross-day clock scheduling remains unknown.',
        );
        diagnostics.add(diagnostic);
        scheduleDiagnostics.add(diagnostic);
      } else if (duration <= 0 || !duration.isFinite) {
        commitmentsComplete = false;
        final diagnostic = MogaConstraintDiagnostic(
          identity: 'commitment-duration',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          routeIdentity: reservation.id,
          explanation: 'Commitment duration is invalid.',
        );
        diagnostics.add(diagnostic);
        scheduleDiagnostics.add(diagnostic);
      } else {
        commitmentTotal += duration;
      }
      commitmentSchedules.add(
        ProtectedCommitmentSchedule(
          arrangementId: reservation.id,
          type: reservation.type,
          dayNumber: day.dayNumber,
          endpointIdentity: endpointId,
          arrivalMinute: arrival,
          fixedStartMinute: start,
          fixedEndMinute: appointmentEnd,
          durationMinutes: duration,
          requiredWaitingMinutes: arrival == null || arrival > start
              ? null
              : start - arrival,
          diagnostics: scheduleDiagnostics,
        ),
      );
      currentEndpoint = endpointId;
      timeCursor = appointmentEnd;
      if (appointmentEnd == null) commitmentsComplete = false;
    }

    for (
      var index = consumedGenePosition + 1;
      index < scheduleGenes.length;
      index++
    ) {
      final gene = scheduleGenes[index];
      if (isProtectedCommitmentGene(gene)) {
        final id = arrangementIdFromProtectedGene(gene)!;
        if (!anchorPositions.containsKey(id)) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'commitment-anchor-unknown',
              status: MogaConstraintStatus.unknown,
              dayNumber: day.dayNumber,
              routeIdentity: id,
              explanation:
                  'Candidate contains an anchor that is not an applicable appointment for this day.',
            ),
          );
        }
        continue;
      }
      if (!linkedForDay.contains(gene) && scheduleFlexible(gene) == null) {
        visitsComplete = false;
      }
    }

    final representedDestinationIds = scheduleGenes
        .where((gene) => !isProtectedCommitmentGene(gene))
        .toSet();
    for (final id in representedDestinationIds) {
      final eligibility = scheduleInputs.destinationEligibility[id];
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'destination-eligibility',
          status: eligibility == true
              ? MogaConstraintStatus.satisfied
              : eligibility == false
              ? MogaConstraintStatus.violated
              : MogaConstraintStatus.unknown,
          destinationId: id,
          dayNumber: day.dayNumber,
          explanation: eligibility == true
              ? 'Destination eligibility is established.'
              : eligibility == false
              ? 'Destination is ineligible under supplied evidence.'
              : 'Destination eligibility is unknown.',
        ),
      );
    }
    if (!routeComplete || date == null || mode == null) {
      routeKm = double.nan;
      routeMinutes = double.nan;
    }
    final completeWorkload =
        routeComplete &&
        visitsComplete &&
        commitmentsComplete &&
        capacity != null &&
        capacity >= 0;
    final workload = completeWorkload
        ? routeMinutes + visitTotal + commitmentTotal + requiredWaiting
        : null;
    if (workload != null && workload.isFinite) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-time-capacity',
          status: workload <= capacity!
              ? MogaConstraintStatus.satisfied
              : MogaConstraintStatus.violated,
          dayNumber: day.dayNumber,
          explanation: workload <= capacity
              ? 'Protected schedule workload is within supplied daily capacity.'
              : 'Protected schedule workload exceeds supplied daily capacity.',
          observedValue: workload,
          limit: capacity,
        ),
      );
    } else {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'daily-time-capacity',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          explanation: 'Protected schedule workload or capacity is incomplete.',
        ),
      );
    }
    return ReservationAwareDayEvaluation(
      dayNumber: day.dayNumber,
      travelDistanceKm: routeComplete ? routeKm : null,
      travelMinutes: routeComplete ? routeMinutes : null,
      flexibleVisitMinutes: visitsComplete ? visitTotal : null,
      commitmentMinutes: commitmentsComplete ? commitmentTotal : null,
      requiredWaitingMinutes: visitsComplete && commitmentsComplete
          ? requiredWaiting
          : null,
      workloadMinutes: workload,
      remainingCapacityMinutes: workload == null || capacity == null
          ? null
          : capacity - workload,
      utilization: workload == null || capacity == null || capacity <= 0
          ? null
          : workload / capacity,
      commitments: commitmentSchedules,
      stops: stopSchedules,
      routeLegs: routeEvidence,
      operatingHoursEvidence:
          scheduleInputs.operatingHours[day.dayNumber] ?? const {},
      diagnostics: diagnostics,
    );
  }

  List<_TimedAppointment> _appointmentsForDay({
    required ReservationAwareMogaContext context,
    required int dayNumber,
    required DateTime? tripStartDate,
    required int tripDays,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) {
    final result = <_TimedAppointment>[];
    for (final placement in context.commitments) {
      final reservation = placement.reservation;
      final timing = reservation.effectiveReportedTiming.appointmentTime;
      if (timing == null) {
        if (reservation.type != PreBookedReservationType.accommodation) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'commitment-timing',
              status: MogaConstraintStatus.unknown,
              dayNumber: placement.dayNumber,
              routeIdentity: reservation.id,
              explanation:
                  'The tourist-reported arrangement has no appointment date/start evidence; it remains protected but cannot be placed on a timed schedule.',
            ),
          );
        }
        continue;
      }
      final local = timing.startsAt.toUtc().add(const Duration(hours: 8));
      final localDate = DateTime.utc(local.year, local.month, local.day);
      final startDate = tripStartDate == null
          ? null
          : DateTime.utc(
              tripStartDate.year,
              tripStartDate.month,
              tripStartDate.day,
            );
      if (startDate == null) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-trip-date',
            status: MogaConstraintStatus.unknown,
            routeIdentity: reservation.id,
            explanation:
                'Trip start date is unavailable for appointment assignment.',
          ),
        );
        continue;
      }
      final day = localDate.difference(startDate).inDays + 1;
      if (day < 1 || day > tripDays) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-trip-date',
            status: MogaConstraintStatus.violated,
            routeIdentity: reservation.id,
            explanation:
                'Tourist-reported appointment date lies outside the configured trip; the arrangement is retained.',
          ),
        );
        continue;
      }
      if (placement.dayNumber != null && placement.dayNumber != day) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-day-assignment',
            status: MogaConstraintStatus.violated,
            dayNumber: placement.dayNumber,
            routeIdentity: reservation.id,
            explanation:
                'Explicit appointment day conflicts with its supplied local appointment date.',
          ),
        );
      }
      if (day != dayNumber) continue;
      final startMinute =
          local.hour * 60 +
          local.minute +
          (local.second + local.millisecond / 1000) / 60;
      final end = timing.intervalEnd;
      final endLocal = end?.toUtc().add(const Duration(hours: 8));
      final tripEndLocal = tripStartDate == null
          ? null
          : DateTime.utc(
              tripStartDate.year,
              tripStartDate.month,
              tripStartDate.day,
            ).add(Duration(days: tripDays));
      final endLocalWall = endLocal == null
          ? null
          : DateTime.utc(
              endLocal.year,
              endLocal.month,
              endLocal.day,
              endLocal.hour,
              endLocal.minute,
              endLocal.second,
              endLocal.millisecond,
            );
      if (endLocalWall != null &&
          tripEndLocal != null &&
          endLocalWall.isAfter(tripEndLocal)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-trip-date',
            status: MogaConstraintStatus.violated,
            dayNumber: day,
            routeIdentity: reservation.id,
            explanation:
                'The supplied appointment interval extends beyond the configured trip boundary and is not truncated.',
          ),
        );
      }
      final endMinute =
          endLocal != null &&
              endLocal.year == local.year &&
              endLocal.month == local.month &&
              endLocal.day == local.day
          ? endLocal.hour * 60 +
                endLocal.minute +
                (endLocal.second + endLocal.millisecond / 1000) / 60
          : null;
      result.add(
        _TimedAppointment(
          placement: placement,
          localStart: timing.startsAt,
          startMinute: startMinute,
          endMinute: endMinute,
        ),
      );
    }
    result.sort((a, b) {
      final comparison = (a.startMinute ?? double.infinity).compareTo(
        b.startMinute ?? double.infinity,
      );
      return comparison != 0
          ? comparison
          : a.placement.reservation.id.compareTo(b.placement.reservation.id);
    });
    return result;
  }

  void _assessOverlaps(
    List<_TimedAppointment> appointments,
    List<MogaConstraintDiagnostic> diagnostics,
    int dayNumber,
  ) {
    for (var i = 0; i < appointments.length; i++) {
      final first = appointments[i];
      for (var j = i + 1; j < appointments.length; j++) {
        final second = appointments[j];
        final firstEnd = first
            .placement
            .reservation
            .effectiveReportedTiming
            .appointmentTime
            ?.intervalEnd;
        final secondEnd = second
            .placement
            .reservation
            .effectiveReportedTiming
            .appointmentTime
            ?.intervalEnd;
        if (firstEnd == null || secondEnd == null) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'commitment-overlap',
              status: MogaConstraintStatus.unknown,
              dayNumber: dayNumber,
              routeIdentity:
                  '${first.placement.reservation.id}|${second.placement.reservation.id}',
              explanation:
                  'Start-only arrangement prevents a complete interval-overlap check.',
            ),
          );
          continue;
        }
        if (first.localStart.isBefore(secondEnd) &&
            second.localStart.isBefore(firstEnd)) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'commitment-overlap',
              status: MogaConstraintStatus.violated,
              dayNumber: dayNumber,
              routeIdentity:
                  '${first.placement.reservation.id}|${second.placement.reservation.id}',
              explanation:
                  'Required fixed appointments overlap under half-open interval semantics.',
            ),
          );
        }
      }
    }
  }

  void _assessAccommodation({
    required PreparedMogaOptimizationInput input,
    required ReservationAwareMogaContext context,
    required PreparedOptimizerDay day,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) {
    final date = day.itineraryDate;
    if (date == null) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'accommodation-date',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          explanation: 'Trip day has no date for accommodation assessment.',
        ),
      );
      return;
    }
    final dayValue = DateTime.utc(date.year, date.month, date.day);
    for (final placement in context.commitments.where(
      (item) =>
          item.reservation.type == PreBookedReservationType.accommodation &&
          item.reservation.effectiveReportedTiming.accommodationStay == null,
    )) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'accommodation-timing',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          routeIdentity: placement.reservation.id,
          explanation:
              'Accommodation identity is retained, but check-in/check-out date evidence is incomplete.',
        ),
      );
    }
    final stays = context.commitments
        .where(
          (placement) =>
              placement.reservation.type ==
                  PreBookedReservationType.accommodation &&
              placement.reservation.effectiveReportedTiming.accommodationStay !=
                  null,
        )
        .toList();
    final applicable = <ProtectedCommitmentPlacement>[];
    for (final placement in stays) {
      final stay =
          placement.reservation.effectiveReportedTiming.accommodationStay!;
      final checkIn = DateTime.utc(
        stay.checkInDate.year,
        stay.checkInDate.month,
        stay.checkInDate.day,
      );
      final checkOut = DateTime.utc(
        stay.checkOutDate.year,
        stay.checkOutDate.month,
        stay.checkOutDate.day,
      );
      if (stay.checkOutTime != null && dayValue == checkOut) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-clock-requirement',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: placement.reservation.id,
            explanation:
                'Supplied check-out time is retained, but no qualified dated transfer/time anchor is available.',
          ),
        );
      }
      final configuredTripStart = input.tripConfiguration.startDate;
      final tripStart = configuredTripStart == null
          ? null
          : DateTime.utc(
              configuredTripStart.year,
              configuredTripStart.month,
              configuredTripStart.day,
            );
      final tripEnd = tripStart?.add(
        Duration(days: input.tripConfiguration.durationDays),
      );
      if (tripStart == null || tripEnd == null) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-trip-date',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: placement.reservation.id,
            explanation:
                'Accommodation date range cannot be compared with an incomplete trip date range.',
          ),
        );
      } else if (!checkOut.isAfter(tripStart) || !checkIn.isBefore(tripEnd)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-trip-date',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: placement.reservation.id,
            explanation:
                'The tourist-reported accommodation stay does not intersect the configured trip period; it is preserved and not truncated.',
          ),
        );
      }
      if (dayValue.isBefore(checkIn) || !dayValue.isBefore(checkOut)) continue;
      applicable.add(placement);
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'continuous-accommodation',
          status: MogaConstraintStatus.satisfied,
          dayNumber: day.dayNumber,
          routeIdentity: placement.reservation.id,
          explanation:
              'Continuous tourist-reported accommodation stay intersects this day; occupancy is not counted as sightseeing workload.',
        ),
      );
      if (stay.checkInTime != null && dayValue == checkIn) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-clock-requirement',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: placement.reservation.id,
            explanation:
                'Supplied accommodation clock time requires a qualified dated check-in/out anchor and endpoint route context.',
          ),
        );
      }
    }
    for (var i = 0; i < applicable.length; i++) {
      for (var j = i + 1; j < applicable.length; j++) {
        final first = applicable[i];
        final second = applicable[j];
        if (first.endpointIdentity != second.endpointIdentity) {
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'accommodation-continuity-conflict',
              status: MogaConstraintStatus.violated,
              dayNumber: day.dayNumber,
              routeIdentity: '${first.reservation.id}|${second.reservation.id}',
              explanation:
                  'Overlapping required stays at distinct supplied endpoint identities conflict; both arrangements are preserved.',
            ),
          );
        }
      }
    }
    final originReservationId =
        context.accommodationOriginReservationIdByDay[day.dayNumber];
    if (originReservationId != null) {
      final originPlacement = stays
          .where((placement) => placement.reservation.id == originReservationId)
          .firstOrNull;
      final actualOriginIdentity =
          context.executionDayNumber == day.dayNumber &&
              context.executionOriginEndpointIdentity != null
          ? context.executionOriginEndpointIdentity
          : day.suppliedOrigin?.identity;
      if (originPlacement == null ||
          !applicable.contains(originPlacement) ||
          actualOriginIdentity != originPlacement.endpointIdentity) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-daily-origin',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: originReservationId,
            explanation:
                'Accommodation may serve as a daily origin only when an applicable stay and matching prepared supplied-origin endpoint are both established.',
          ),
        );
      }
    }
    if (stays.isEmpty &&
        context.accommodationOriginReservationIdByDay.containsKey(
          day.dayNumber,
        )) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'accommodation-daily-origin',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          explanation:
              'Daily accommodation origin has no supplied stay record.',
        ),
      );
    }
  }
}

double? _manilaMinuteOfDay(DateTime? utcInstant) {
  if (utcInstant == null || !utcInstant.isUtc) return null;
  final local = utcInstant.add(const Duration(hours: 8));
  return local.hour * 60 +
      local.minute +
      (local.second + local.millisecond / 1000) / 60;
}

class _TimedAppointment {
  final ProtectedCommitmentPlacement placement;
  final DateTime localStart;
  final double? startMinute;
  final double? endMinute;

  const _TimedAppointment({
    required this.placement,
    required this.localStart,
    required this.startMinute,
    required this.endMinute,
  });
}

bool _qualifiedHours(
  QualifiedOperatingHoursEvidence hours,
  DateTime assessedAt,
) {
  if (hours.status == OperatingHoursEvidenceStatus.notApplicable) {
    return hours.source != null &&
        hours.source!.trim().isNotEmpty &&
        hours.retrievedAt != null &&
        hours.freshUntil != null &&
        !hours.retrievedAt!.isAfter(assessedAt) &&
        !hours.freshUntil!.isBefore(assessedAt);
  }
  return hours.status == OperatingHoursEvidenceStatus.qualified &&
      hours.source != null &&
      hours.source!.trim().isNotEmpty &&
      hours.retrievedAt != null &&
      hours.freshUntil != null &&
      !hours.retrievedAt!.isAfter(assessedAt) &&
      !hours.freshUntil!.isBefore(assessedAt) &&
      hours.intervals.every((interval) => interval.isValid);
}

bool _sameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

extension _ReservationFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}

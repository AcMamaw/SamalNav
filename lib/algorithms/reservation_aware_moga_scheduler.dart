import 'dart:math';

import 'cars_available_time_evidence.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import '../models/pre_booked_reservation.dart';

const protectedCommitmentGenePrefix = '\u0000protected-commitment:';
const protectedAccommodationEventGenePrefix =
    '\u0000protected-accommodation-event:';

String protectedCommitmentGene(String arrangementId) =>
    '$protectedCommitmentGenePrefix$arrangementId';

bool isProtectedCommitmentGene(String gene) =>
    gene.startsWith(protectedCommitmentGenePrefix) ||
    gene.startsWith(protectedAccommodationEventGenePrefix);

String? arrangementIdFromProtectedGene(String gene) =>
    isProtectedCommitmentGene(gene)
    ? gene.startsWith(protectedCommitmentGenePrefix)
          ? gene.substring(protectedCommitmentGenePrefix.length)
          : null
    : null;

String protectedAccommodationEventGene(String eventId) =>
    '$protectedAccommodationEventGenePrefix$eventId';

String? accommodationEventIdFromProtectedGene(String gene) =>
    gene.startsWith(protectedAccommodationEventGenePrefix)
    ? gene.substring(protectedAccommodationEventGenePrefix.length)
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

enum AccommodationClockSemantics {
  fixedAppointment,
  earliestAllowed,
  latestRequired,
}

enum AccommodationPhysicalEventKind { checkIn, checkOut }

/// A required physical service event at an accommodation. This is separate
/// from continuous stay occupancy and is tied to the tourist's arrangement.
/// Caller-supplied semantics and service duration are never inferred.
class ProtectedAccommodationEvent {
  final String eventId;
  final String reservationId;
  final int dayNumber;
  final AccommodationPhysicalEventKind kind;
  final String endpointIdentity;
  final AccommodationClockSemantics semantics;
  final double boundaryMinute;
  final double? serviceMinutes;
  final String? source;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;

  const ProtectedAccommodationEvent({
    required this.eventId,
    required this.reservationId,
    required this.dayNumber,
    required this.kind,
    required this.endpointIdentity,
    required this.semantics,
    required this.boundaryMinute,
    required this.serviceMinutes,
    required this.source,
    required this.retrievedAt,
    required this.freshUntil,
  });

  bool isCurrentAt(DateTime assessedAt) =>
      eventId.trim().isNotEmpty &&
      reservationId.trim().isNotEmpty &&
      dayNumber > 0 &&
      endpointIdentity.trim().isNotEmpty &&
      boundaryMinute.isFinite &&
      boundaryMinute >= 0 &&
      boundaryMinute <= 1440 &&
      source?.trim().isNotEmpty == true &&
      retrievedAt != null &&
      retrievedAt!.isUtc &&
      !retrievedAt!.isAfter(assessedAt) &&
      freshUntil != null &&
      freshUntil!.isUtc &&
      !freshUntil!.isBefore(assessedAt);
}

/// Explicit cross-day movement. `dayNumber` owns its route workload, and the
/// following day's supplied origin must equal `toEndpointIdentity`.
class QualifiedOvernightMovement {
  final String movementId;
  final int dayNumber;
  final String fromEndpointIdentity;
  final String toEndpointIdentity;
  final double? departureMinute;

  const QualifiedOvernightMovement({
    required this.movementId,
    required this.dayNumber,
    required this.fromEndpointIdentity,
    required this.toEndpointIdentity,
    required this.departureMinute,
  });
}

/// Marker for a required overnight relationship whose route/location facts
/// have not been established. It preserves an explicit Indeterminate reason.
class UnresolvedOvernightContinuity {
  final String relationshipId;
  final int dayNumber;

  const UnresolvedOvernightContinuity({
    required this.relationshipId,
    required this.dayNumber,
  });
}

/// Evidence that consecutive days remain at one explicitly identified place.
/// It adds no travel leg and is Feasible only when both schedule endpoints
/// match the same supplied endpoint identity.
class QualifiedSameLocationOvernightContinuity {
  final String relationshipId;
  final int dayNumber;
  final String endpointIdentity;
  final String? source;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;

  const QualifiedSameLocationOvernightContinuity({
    required this.relationshipId,
    required this.dayNumber,
    required this.endpointIdentity,
    required this.source,
    required this.retrievedAt,
    required this.freshUntil,
  });

  bool isCurrentAt(DateTime assessedAt) =>
      relationshipId.trim().isNotEmpty &&
      dayNumber > 0 &&
      endpointIdentity.trim().isNotEmpty &&
      source?.trim().isNotEmpty == true &&
      retrievedAt != null &&
      retrievedAt!.isUtc &&
      !retrievedAt!.isAfter(assessedAt) &&
      freshUntil != null &&
      freshUntil!.isUtc &&
      !freshUntil!.isBefore(assessedAt);
}

/// Qualified operational meaning for a tourist-reported accommodation clock
/// value. The stay keeps the original HH:mm text; this separate evidence says
/// what that text means and supplies only qualified service/arrival facts.
class QualifiedAccommodationClockEvidence {
  final String reservationId;
  final int dayNumber;
  final AccommodationClockSemantics? checkInSemantics;
  final double? checkInArrivalMinute;
  final double? checkInServiceMinutes;
  final DirectedRouteKey? checkInRouteKey;
  final AccommodationClockSemantics? checkOutSemantics;
  final double? checkOutArrivalMinute;
  final double? checkOutServiceMinutes;
  final String? source;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;

  const QualifiedAccommodationClockEvidence({
    required this.reservationId,
    required this.dayNumber,
    required this.checkInSemantics,
    required this.checkInArrivalMinute,
    required this.checkInServiceMinutes,
    required this.checkInRouteKey,
    required this.checkOutSemantics,
    required this.checkOutArrivalMinute,
    required this.checkOutServiceMinutes,
    required this.source,
    required this.retrievedAt,
    required this.freshUntil,
  });

  bool isCurrentAt(DateTime assessedAt) =>
      reservationId.trim().isNotEmpty &&
      dayNumber > 0 &&
      source?.trim().isNotEmpty == true &&
      retrievedAt != null &&
      retrievedAt!.isUtc &&
      !retrievedAt!.isAfter(assessedAt) &&
      freshUntil != null &&
      freshUntil!.isUtc &&
      !freshUntil!.isBefore(assessedAt);
}

/// Inputs needed to enable the qualified reservation-aware path. Associations
/// are explicit and one-to-one; there is no name/coordinate-based merging.
class ReservationAwareMogaContext {
  final List<ProtectedCommitmentPlacement> commitments;
  final Map<String, String> appointmentToDestinationId;
  final Set<String> ambiguousAssociationArrangementIds;
  final List<CompletedStopExecutionSnapshot> completedStops;
  final Map<int, String> accommodationOriginReservationIdByDay;
  final Map<String, QualifiedAccommodationClockEvidence>
  accommodationClockEvidenceByReservationId;
  final List<ProtectedAccommodationEvent> accommodationEvents;
  final List<QualifiedOvernightMovement> overnightMovements;
  final List<UnresolvedOvernightContinuity> unresolvedOvernightContinuities;
  final List<QualifiedSameLocationOvernightContinuity>
  sameLocationOvernightContinuities;
  final String? executionOriginEndpointIdentity;
  final DateTime? executionAssessmentAt;
  final int? executionDayNumber;

  ReservationAwareMogaContext({
    required List<ProtectedCommitmentPlacement> commitments,
    Map<String, String> appointmentToDestinationId = const {},
    Set<String> ambiguousAssociationArrangementIds = const {},
    List<CompletedStopExecutionSnapshot> completedStops = const [],
    Map<int, String> accommodationOriginReservationIdByDay = const {},
    Map<String, QualifiedAccommodationClockEvidence>
        accommodationClockEvidenceByReservationId =
        const {},
    List<ProtectedAccommodationEvent> accommodationEvents = const [],
    List<QualifiedOvernightMovement> overnightMovements = const [],
    List<UnresolvedOvernightContinuity> unresolvedOvernightContinuities =
        const [],
    List<QualifiedSameLocationOvernightContinuity>
        sameLocationOvernightContinuities =
        const [],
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
       ),
       accommodationClockEvidenceByReservationId = Map.unmodifiable(
         accommodationClockEvidenceByReservationId,
       ),
       accommodationEvents = List.unmodifiable(accommodationEvents),
       overnightMovements = List.unmodifiable(overnightMovements),
       unresolvedOvernightContinuities = List.unmodifiable(
         unresolvedOvernightContinuities,
       ),
       sameLocationOvernightContinuities = List.unmodifiable(
         sameLocationOvernightContinuities,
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

class ProtectedAccommodationEventSchedule {
  final String eventId;
  final String reservationId;
  final AccommodationPhysicalEventKind kind;
  final int dayNumber;
  final String endpointIdentity;
  final double? arrivalMinute;
  final double? serviceStartMinute;
  final double? completionMinute;
  final double? serviceMinutes;
  final double? requiredWaitingMinutes;
  final AccommodationClockSemantics semantics;
  final double boundaryMinute;
  final String? evidenceSource;
  final DateTime? evidenceRetrievedAt;
  final DateTime? evidenceFreshUntil;
  final List<MogaConstraintDiagnostic> diagnostics;

  ProtectedAccommodationEventSchedule({
    required this.eventId,
    required this.reservationId,
    required this.kind,
    required this.dayNumber,
    required this.endpointIdentity,
    required this.arrivalMinute,
    required this.serviceStartMinute,
    required this.completionMinute,
    required this.serviceMinutes,
    required this.requiredWaitingMinutes,
    required this.semantics,
    required this.boundaryMinute,
    required this.evidenceSource,
    required this.evidenceRetrievedAt,
    required this.evidenceFreshUntil,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) : diagnostics = List.unmodifiable(diagnostics);
}

class OvernightMovementSchedule {
  final String movementId;
  final int dayNumber;
  final String fromEndpointIdentity;
  final String toEndpointIdentity;
  final double? departureMinute;
  final double? arrivalMinute;
  final double? distanceKm;
  final double? durationMinutes;
  final PreparedRouteEvidence? routeEvidence;

  const OvernightMovementSchedule({
    required this.movementId,
    required this.dayNumber,
    required this.fromEndpointIdentity,
    required this.toEndpointIdentity,
    required this.departureMinute,
    required this.arrivalMinute,
    required this.distanceKm,
    required this.durationMinutes,
    required this.routeEvidence,
  });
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
  final List<ProtectedAccommodationEventSchedule> accommodationEvents;
  final List<OvernightMovementSchedule> overnightMovements;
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
    List<ProtectedAccommodationEventSchedule> accommodationEvents = const [],
    List<OvernightMovementSchedule> overnightMovements = const [],
    required Map<String, QualifiedOperatingHoursEvidence>
    operatingHoursEvidence,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) : commitments = List.unmodifiable(commitments),
       stops = List.unmodifiable(stops),
       routeLegs = List.unmodifiable(routeLegs),
       accommodationEvents = List.unmodifiable(accommodationEvents),
       overnightMovements = List.unmodifiable(overnightMovements),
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
    final accommodationClock = _assessAccommodationClock(
      input: input,
      scheduleInputs: scheduleInputs,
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
    final routeEvidence = <PreparedRouteEvidence>[
      ...accommodationClock.routeLegs,
    ];
    var routeKm = accommodationClock.travelDistanceKm;
    var routeMinutes = accommodationClock.travelMinutes;
    var routeComplete =
        date != null && mode != null && accommodationClock.routeComplete;
    var visitTotal = 0.0;
    var visitsComplete = true;
    var commitmentTotal = accommodationClock.serviceMinutes;
    var commitmentsComplete = accommodationClock.complete;
    var requiredWaiting = accommodationClock.waitingMinutes;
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
    final accommodationEventPositions = <String, int>{};
    for (var index = 0; index < scheduleGenes.length; index++) {
      final id = arrangementIdFromProtectedGene(scheduleGenes[index]);
      final eventId = accommodationEventIdFromProtectedGene(
        scheduleGenes[index],
      );
      if (id != null && anchorPositions.containsKey(id)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'commitment-anchor-identity',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: id,
            explanation: 'A protected commitment anchor is duplicated.',
          ),
        );
      } else if (id != null) {
        anchorPositions[id] = index;
      } else if (eventId != null &&
          accommodationEventPositions.containsKey(eventId)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-event-identity',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: eventId,
            explanation: 'A protected accommodation event is duplicated.',
          ),
        );
      } else if (eventId != null) {
        accommodationEventPositions[eventId] = index;
      }
    }
    var consumedGenePosition = -1;
    final commitmentSchedules = <ProtectedCommitmentSchedule>[];
    final accommodationEventSchedules = <ProtectedAccommodationEventSchedule>[];
    final overnightMovementSchedules = <OvernightMovementSchedule>[];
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
      if (!routeEvidence.any((item) => item.key == evidence.key)) {
        routeEvidence.add(evidence);
      }
      // Route facts are cached once, but every scheduled directed traversal is
      // workload and objective distance exactly once, even if the same route
      // identity is traversed again later in the itinerary.
      routeKm += evidence.distanceKm!;
      routeMinutes += evidence.durationMinutes!;
      return evidence.durationMinutes;
    }

    final processedAccommodationEvents = <String>{};
    void scheduleAccommodationEvent(ProtectedAccommodationEvent event) {
      if (!processedAccommodationEvents.add(event.eventId)) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-event-identity',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: event.eventId,
            explanation: 'A protected accommodation event is duplicated.',
          ),
        );
        return;
      }
      final eventDiagnostics = <MogaConstraintDiagnostic>[];
      void addEventDiagnostic(MogaConstraintDiagnostic diagnostic) {
        diagnostics.add(diagnostic);
        eventDiagnostics.add(diagnostic);
      }

      final placement = context.commitments
          .where((item) => item.reservation.id == event.reservationId)
          .firstOrNull;
      final stay =
          placement?.reservation.effectiveReportedTiming.accommodationStay;
      final appliesToStay =
          stay != null &&
          placement!.reservation.type ==
              PreBookedReservationType.accommodation &&
          placement.endpointIdentity == event.endpointIdentity &&
          (event.kind != AccommodationPhysicalEventKind.checkOut ||
              context.accommodationOriginReservationIdByDay[day.dayNumber] ==
                  event.reservationId) &&
          ((event.kind == AccommodationPhysicalEventKind.checkIn &&
                  stay.checkInDate.year == date?.year &&
                  stay.checkInDate.month == date?.month &&
                  stay.checkInDate.day == date?.day &&
                  _minuteOfDay(stay.checkInTime) == event.boundaryMinute) ||
              (event.kind == AccommodationPhysicalEventKind.checkOut &&
                  stay.checkOutDate.year == date?.year &&
                  stay.checkOutDate.month == date?.month &&
                  stay.checkOutDate.day == date?.day &&
                  _minuteOfDay(stay.checkOutTime) == event.boundaryMinute));
      final validSemantics = switch (event.kind) {
        AccommodationPhysicalEventKind.checkIn =>
          event.semantics != AccommodationClockSemantics.latestRequired,
        AccommodationPhysicalEventKind.checkOut =>
          event.semantics != AccommodationClockSemantics.earliestAllowed,
      };
      final valid =
          event.dayNumber == day.dayNumber &&
          event.isCurrentAt(input.routeMatrix.assessedAt) &&
          appliesToStay &&
          validSemantics;
      if (!valid) {
        commitmentsComplete = false;
        addEventDiagnostic(
          MogaConstraintDiagnostic(
            identity: 'accommodation-event-evidence',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: event.eventId,
            explanation:
                'The protected accommodation event lacks current provenance, matching tourist-reported timing, or a compatible explicit timing meaning.',
          ),
        );
        accommodationEventSchedules.add(
          ProtectedAccommodationEventSchedule(
            eventId: event.eventId,
            reservationId: event.reservationId,
            kind: event.kind,
            dayNumber: day.dayNumber,
            endpointIdentity: event.endpointIdentity,
            arrivalMinute: null,
            serviceStartMinute: null,
            completionMinute: null,
            serviceMinutes: null,
            requiredWaitingMinutes: null,
            semantics: event.semantics,
            boundaryMinute: event.boundaryMinute,
            evidenceSource: event.source,
            evidenceRetrievedAt: event.retrievedAt,
            evidenceFreshUntil: event.freshUntil,
            diagnostics: eventDiagnostics,
          ),
        );
        return;
      }
      final duration = event.serviceMinutes;
      if (duration == null || !duration.isFinite || duration < 0) {
        commitmentsComplete = false;
        addEventDiagnostic(
          MogaConstraintDiagnostic(
            identity: 'accommodation-event-duration',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: event.eventId,
            explanation:
                'Required physical accommodation service duration is unavailable or invalid.',
          ),
        );
      }
      final travel = currentEndpoint == event.endpointIdentity
          ? 0.0
          : addRoute(
              currentEndpoint,
              event.endpointIdentity,
              arrangementId: event.reservationId,
            );
      final arrival = timeCursor == null || travel == null
          ? null
          : timeCursor! + travel;
      if (arrival == null) {
        commitmentsComplete = false;
        addEventDiagnostic(
          MogaConstraintDiagnostic(
            identity: 'accommodation-event-arrival',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: event.eventId,
            explanation:
                'Arrival at the required accommodation event cannot be established from the prior schedule and qualified directed route evidence.',
          ),
        );
      }
      final boundary = event.boundaryMinute;
      final isCheckIn = event.kind == AccommodationPhysicalEventKind.checkIn;
      final fixed =
          event.semantics == AccommodationClockSemantics.fixedAppointment;
      final lateFixed = fixed && arrival != null && arrival > boundary;
      final serviceStart = arrival == null
          ? null
          : fixed
          ? (arrival < boundary ? boundary : arrival)
          : isCheckIn
          ? (arrival < boundary ? boundary : arrival)
          : arrival;
      final wait = arrival == null || serviceStart == null
          ? null
          : serviceStart - arrival;
      final completion =
          serviceStart == null ||
              duration == null ||
              !duration.isFinite ||
              duration < 0
          ? null
          : serviceStart + duration;
      if (wait != null) requiredWaiting += wait;
      if (duration != null && duration.isFinite && duration >= 0) {
        commitmentTotal += duration;
      }
      if (arrival != null && completion != null) {
        final checkoutMiss =
            !isCheckIn &&
            event.semantics == AccommodationClockSemantics.latestRequired &&
            completion > boundary;
        final status = lateFixed || checkoutMiss
            ? MogaConstraintStatus.violated
            : MogaConstraintStatus.satisfied;
        addEventDiagnostic(
          MogaConstraintDiagnostic(
            identity: isCheckIn
                ? 'accommodation-check-in'
                : 'accommodation-check-out',
            status: status,
            dayNumber: day.dayNumber,
            routeIdentity: event.eventId,
            explanation: status == MogaConstraintStatus.satisfied
                ? isCheckIn
                      ? 'Required check-in movement and service are scheduled using the supplied timing semantics.'
                      : 'Required checkout service completes within the supplied deadline or appointment semantics.'
                : lateFixed
                ? 'Arrival is later than the explicitly fixed accommodation appointment; the event remains protected.'
                : 'Checkout service completes after its supplied latest-required deadline; the event remains protected.',
            observedValue: isCheckIn ? arrival : completion,
            limit: boundary,
          ),
        );
      }
      accommodationEventSchedules.add(
        ProtectedAccommodationEventSchedule(
          eventId: event.eventId,
          reservationId: event.reservationId,
          kind: event.kind,
          dayNumber: day.dayNumber,
          endpointIdentity: event.endpointIdentity,
          arrivalMinute: arrival,
          serviceStartMinute: serviceStart,
          completionMinute: completion,
          serviceMinutes: duration,
          requiredWaitingMinutes: wait,
          semantics: event.semantics,
          boundaryMinute: event.boundaryMinute,
          evidenceSource: event.source,
          evidenceRetrievedAt: event.retrievedAt,
          evidenceFreshUntil: event.freshUntil,
          diagnostics: eventDiagnostics,
        ),
      );
      currentEndpoint = event.endpointIdentity;
      timeCursor = completion;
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
          final accommodationEventId = accommodationEventIdFromProtectedGene(
            gene,
          );
          if (accommodationEventId != null) {
            final event = context.accommodationEvents
                .where((item) => item.eventId == accommodationEventId)
                .firstOrNull;
            if (event == null || event.dayNumber != day.dayNumber) {
              commitmentsComplete = false;
              diagnostics.add(
                MogaConstraintDiagnostic(
                  identity: 'accommodation-event-anchor',
                  status: MogaConstraintStatus.unknown,
                  dayNumber: day.dayNumber,
                  routeIdentity: accommodationEventId,
                  explanation:
                      'Protected chromosome anchor does not identify an applicable accommodation event for this day.',
                ),
              );
            } else {
              scheduleAccommodationEvent(event);
            }
            continue;
          }
          if (arrangementIdFromProtectedGene(gene) != null) {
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
      final accommodationEventId = accommodationEventIdFromProtectedGene(gene);
      if (accommodationEventId != null) {
        final event = context.accommodationEvents
            .where((item) => item.eventId == accommodationEventId)
            .firstOrNull;
        if (event == null || event.dayNumber != day.dayNumber) {
          commitmentsComplete = false;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'accommodation-event-anchor',
              status: MogaConstraintStatus.unknown,
              dayNumber: day.dayNumber,
              routeIdentity: accommodationEventId,
              explanation:
                  'Protected chromosome anchor does not identify an applicable accommodation event for this day.',
            ),
          );
        } else {
          scheduleAccommodationEvent(event);
        }
        continue;
      }
      if (arrangementIdFromProtectedGene(gene) != null) {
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

    for (final event in context.accommodationEvents.where(
      (item) => item.dayNumber == day.dayNumber,
    )) {
      if (!processedAccommodationEvents.contains(event.eventId)) {
        commitmentsComplete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-event-anchor-missing',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: event.eventId,
            explanation:
                'The required accommodation event remains protected but is absent from the candidate schedule sequence.',
          ),
        );
      }
    }

    for (final unresolved in context.unresolvedOvernightContinuities.where(
      (item) => item.dayNumber == day.dayNumber,
    )) {
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'overnight-continuity',
          status: MogaConstraintStatus.unknown,
          dayNumber: day.dayNumber,
          routeIdentity: unresolved.relationshipId,
          explanation:
              'A required overnight relationship is explicit, but its location or movement evidence is unresolved.',
        ),
      );
    }
    for (final continuity in context.sameLocationOvernightContinuities.where(
      (item) => item.dayNumber == day.dayNumber,
    )) {
      final nextDay = input.assignedDays
          .where((item) => item.dayNumber == continuity.dayNumber + 1)
          .firstOrNull;
      final established =
          continuity.isCurrentAt(input.routeMatrix.assessedAt) &&
          nextDay != null &&
          nextDay.suppliedOrigin?.identity == continuity.endpointIdentity;
      final matches =
          established && currentEndpoint == continuity.endpointIdentity;
      diagnostics.add(
        MogaConstraintDiagnostic(
          identity: 'overnight-same-location-continuity',
          status: !established
              ? MogaConstraintStatus.unknown
              : matches
              ? MogaConstraintStatus.satisfied
              : MogaConstraintStatus.violated,
          dayNumber: day.dayNumber,
          routeIdentity: continuity.relationshipId,
          explanation: !established
              ? 'Same-location overnight continuity lacks a valid endpoint or matching supplied next-day origin.'
              : matches
              ? 'The explicitly established same-location overnight relationship is preserved without an invented travel leg.'
              : 'The scheduled day endpoint conflicts with explicitly established same-location overnight continuity.',
        ),
      );
    }
    for (final movement in context.overnightMovements.where(
      (item) => item.dayNumber == day.dayNumber,
    )) {
      final movementDiagnostics = <MogaConstraintDiagnostic>[];
      void addMovementDiagnostic(MogaConstraintDiagnostic diagnostic) {
        diagnostics.add(diagnostic);
        movementDiagnostics.add(diagnostic);
      }

      final nextDay = input.assignedDays
          .where((item) => item.dayNumber == movement.dayNumber + 1)
          .firstOrNull;
      if (movement.movementId.trim().isEmpty ||
          movement.fromEndpointIdentity.trim().isEmpty ||
          movement.toEndpointIdentity.trim().isEmpty ||
          movement.fromEndpointIdentity == movement.toEndpointIdentity ||
          movement.dayNumber < 1 ||
          nextDay == null ||
          nextDay.suppliedOrigin?.identity != movement.toEndpointIdentity) {
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'overnight-continuity',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: movement.movementId,
            explanation:
                'The required overnight movement lacks valid endpoints or does not establish the supplied next-day origin.',
          ),
        );
        routeComplete = false;
        continue;
      }
      if (currentEndpoint != movement.fromEndpointIdentity) {
        routeComplete = false;
        addMovementDiagnostic(
          MogaConstraintDiagnostic(
            identity: 'overnight-movement-endpoint',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: movement.movementId,
            explanation:
                'The scheduled day endpoint does not match the explicitly required overnight movement origin.',
          ),
        );
      }
      final routeDuration = addRoute(
        movement.fromEndpointIdentity,
        movement.toEndpointIdentity,
      );
      final departure = movement.departureMinute ?? timeCursor;
      if (movement.departureMinute != null &&
          (!movement.departureMinute!.isFinite ||
              movement.departureMinute! < 0 ||
              timeCursor != null && movement.departureMinute! < timeCursor!)) {
        addMovementDiagnostic(
          MogaConstraintDiagnostic(
            identity: 'overnight-movement-timing',
            status: MogaConstraintStatus.violated,
            dayNumber: day.dayNumber,
            routeIdentity: movement.movementId,
            explanation:
                'The required overnight movement departure conflicts with the preceding schedule or is invalid.',
            observedValue: timeCursor,
            limit: movement.departureMinute,
          ),
        );
      }
      if (routeDuration == null) {
        routeComplete = false;
      }
      final arrival = departure == null || routeDuration == null
          ? null
          : departure + routeDuration;
      final movementRouteKey = date == null || mode == null
          ? null
          : DirectedRouteKey(
              movement.fromEndpointIdentity,
              movement.toEndpointIdentity,
              itineraryDate: date,
              mode: mode,
            );
      final movementRouteEvidence = movementRouteKey == null
          ? null
          : input.routeMatrix[movementRouteKey];
      overnightMovementSchedules.add(
        OvernightMovementSchedule(
          movementId: movement.movementId,
          dayNumber: movement.dayNumber,
          fromEndpointIdentity: movement.fromEndpointIdentity,
          toEndpointIdentity: movement.toEndpointIdentity,
          departureMinute: departure,
          arrivalMinute: arrival,
          distanceKm: movementRouteEvidence?.isQualified == true
              ? movementRouteEvidence!.distanceKm
              : null,
          durationMinutes: routeDuration,
          routeEvidence: movementRouteEvidence?.isQualified == true
              ? movementRouteEvidence
              : null,
        ),
      );
      if (routeDuration != null && departure != null) {
        if (movement.departureMinute != null &&
            timeCursor != null &&
            movement.departureMinute! > timeCursor!) {
          requiredWaiting += movement.departureMinute! - timeCursor!;
        }
        timeCursor = arrival;
      }
      if (!diagnostics.any(
        (item) =>
            item.identity == 'overnight-continuity' &&
            item.routeIdentity == movement.movementId,
      )) {
        addMovementDiagnostic(
          MogaConstraintDiagnostic(
            identity: 'overnight-continuity',
            status: routeDuration == null
                ? MogaConstraintStatus.unknown
                : MogaConstraintStatus.satisfied,
            dayNumber: day.dayNumber,
            routeIdentity: movement.movementId,
            explanation: routeDuration == null
                ? 'Qualified directed overnight route evidence is unavailable.'
                : 'The directed overnight movement is counted on its explicitly assigned day and establishes the next-day origin.',
          ),
        );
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
      accommodationEvents: accommodationEventSchedules,
      overnightMovements: overnightMovementSchedules,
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
      final intersectsOccupancy =
          !dayValue.isBefore(checkIn) && dayValue.isBefore(checkOut);
      final explicitCheckoutDayOrigin =
          dayValue == checkOut &&
          context.accommodationOriginReservationIdByDay[day.dayNumber] ==
              placement.reservation.id;
      if (!intersectsOccupancy && !explicitCheckoutDayOrigin) continue;
      applicable.add(placement);
      if (intersectsOccupancy) {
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

  _AccommodationClockTotals _assessAccommodationClock({
    required PreparedMogaOptimizationInput input,
    required QualifiedMogaScheduleInputs scheduleInputs,
    required ReservationAwareMogaContext context,
    required PreparedOptimizerDay day,
    required List<MogaConstraintDiagnostic> diagnostics,
  }) {
    var complete = true;
    var routeComplete = true;
    var serviceMinutes = 0.0;
    var waitingMinutes = 0.0;
    var travelDistanceKm = 0.0;
    var travelMinutes = 0.0;
    final routeLegs = <PreparedRouteEvidence>[];
    final date = day.itineraryDate;
    for (final placement in context.commitments.where(
      (item) => item.reservation.type == PreBookedReservationType.accommodation,
    )) {
      final stay =
          placement.reservation.effectiveReportedTiming.accommodationStay;
      if (stay == null || date == null) continue;
      final localDate = DateTime.utc(date.year, date.month, date.day);
      final checkInDate = DateTime.utc(
        stay.checkInDate.year,
        stay.checkInDate.month,
        stay.checkInDate.day,
      );
      final checkOutDate = DateTime.utc(
        stay.checkOutDate.year,
        stay.checkOutDate.month,
        stay.checkOutDate.day,
      );
      final hasIntegratedCheckIn = context.accommodationEvents.any(
        (event) =>
            event.reservationId == placement.reservation.id &&
            event.kind == AccommodationPhysicalEventKind.checkIn &&
            event.dayNumber == day.dayNumber,
      );
      final hasIntegratedCheckOut = context.accommodationEvents.any(
        (event) =>
            event.reservationId == placement.reservation.id &&
            event.kind == AccommodationPhysicalEventKind.checkOut &&
            event.dayNumber == day.dayNumber,
      );
      final checkInApplies =
          stay.checkInTime != null &&
          localDate == checkInDate &&
          !hasIntegratedCheckIn;
      final checkOutApplies =
          stay.checkOutTime != null &&
          localDate == checkOutDate &&
          !hasIntegratedCheckOut;
      if (!checkInApplies && !checkOutApplies) continue;
      final evidence = context
          .accommodationClockEvidenceByReservationId[placement.reservation.id];
      if (evidence == null ||
          evidence.dayNumber != day.dayNumber ||
          !evidence.isCurrentAt(input.routeMatrix.assessedAt)) {
        complete = false;
        diagnostics.add(
          MogaConstraintDiagnostic(
            identity: 'accommodation-clock-evidence',
            status: MogaConstraintStatus.unknown,
            dayNumber: day.dayNumber,
            routeIdentity: placement.reservation.id,
            explanation:
                'A supplied accommodation clock time lacks current qualified semantics, service duration, or provenance.',
          ),
        );
        continue;
      }

      if (checkInApplies) {
        final rule = evidence.checkInSemantics;
        final arrival = evidence.checkInArrivalMinute;
        final service = evidence.checkInServiceMinutes;
        final boundary = _minuteOfDay(stay.checkInTime);
        var valid =
            rule != null &&
            rule != AccommodationClockSemantics.latestRequired &&
            arrival != null &&
            arrival.isFinite &&
            arrival >= 0 &&
            arrival <= 1440 &&
            service != null &&
            service.isFinite &&
            service >= 0 &&
            boundary != null;
        final routeKey = evidence.checkInRouteKey;
        if (routeKey == null) {
          if (day.suppliedOrigin?.identity != placement.endpointIdentity) {
            valid = false;
            routeComplete = false;
          } else {
            final startMinute = context.executionDayNumber == day.dayNumber
                ? _manilaMinuteOfDay(context.executionAssessmentAt)
                : scheduleInputs.dailyStartMinute[day.dayNumber];
            if (startMinute == null ||
                arrival == null ||
                (arrival - startMinute).abs() > 1e-6) {
              valid = false;
            }
          }
        } else {
          final route = input.routeMatrix[routeKey];
          final origin = day.suppliedOrigin;
          if (route == null ||
              !route.isQualified ||
              route.key.fromIdentity != routeKey.fromIdentity ||
              route.key.toIdentity != placement.endpointIdentity ||
              route.key.mode != input.travelMode ||
              !_sameDate(route.key.itineraryDate, date) ||
              route.from.identity != routeKey.fromIdentity ||
              route.to.identity != placement.endpointIdentity ||
              route.assessedAt != input.routeMatrix.assessedAt ||
              route.distanceKm == null ||
              route.durationMinutes == null ||
              !route.distanceKm!.isFinite ||
              route.distanceKm! < 0 ||
              !route.durationMinutes!.isFinite ||
              route.durationMinutes! < 0 ||
              origin == null ||
              origin.identity != routeKey.fromIdentity) {
            valid = false;
            routeComplete = false;
          } else {
            routeLegs.add(route);
            travelDistanceKm += route.distanceKm!;
            travelMinutes += route.durationMinutes!;
            final scheduledStart = context.executionDayNumber == day.dayNumber
                ? _manilaMinuteOfDay(context.executionAssessmentAt)
                : scheduleInputs.dailyStartMinute[day.dayNumber];
            if (scheduledStart != null &&
                arrival != null &&
                (scheduledStart + route.durationMinutes! - arrival).abs() >
                    1e-6) {
              valid = false;
            }
            if (scheduledStart == null) {
              valid = false;
            }
          }
        }
        if (!valid) {
          complete = false;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'accommodation-check-in',
              status: MogaConstraintStatus.unknown,
              dayNumber: day.dayNumber,
              routeIdentity: placement.reservation.id,
              explanation:
                  'Check-in cannot be evaluated without a qualified arrival movement, explicit timing semantics, and service duration.',
            ),
          );
        } else {
          final start = arrival! < boundary! ? boundary : arrival;
          final wait = start - arrival;
          waitingMinutes += wait;
          serviceMinutes += service!;
          final status =
              rule == AccommodationClockSemantics.fixedAppointment &&
                  arrival > boundary
              ? MogaConstraintStatus.violated
              : MogaConstraintStatus.satisfied;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'accommodation-check-in',
              status: status,
              dayNumber: day.dayNumber,
              routeIdentity: placement.reservation.id,
              explanation: status == MogaConstraintStatus.satisfied
                  ? 'Qualified check-in timing is satisfied; only route, required wait, and service time contribute to workload.'
                  : 'Arrival is later than the fixed check-in appointment; the protected arrangement is retained.',
              observedValue: arrival + wait + service,
              limit: boundary,
            ),
          );
        }
      }

      if (checkOutApplies) {
        final rule = evidence.checkOutSemantics;
        final arrival = evidence.checkOutArrivalMinute;
        final service = evidence.checkOutServiceMinutes;
        final boundary = _minuteOfDay(stay.checkOutTime);
        final valid =
            rule != null &&
            rule != AccommodationClockSemantics.earliestAllowed &&
            arrival != null &&
            arrival.isFinite &&
            arrival >= 0 &&
            arrival <= 1440 &&
            service != null &&
            service.isFinite &&
            service >= 0 &&
            boundary != null &&
            context.accommodationOriginReservationIdByDay[day.dayNumber] ==
                placement.reservation.id &&
            day.suppliedOrigin?.identity == placement.endpointIdentity;
        if (!valid) {
          complete = false;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'accommodation-check-out',
              status: MogaConstraintStatus.unknown,
              dayNumber: day.dayNumber,
              routeIdentity: placement.reservation.id,
              explanation:
                  'Checkout cannot be evaluated without qualified timing semantics, service duration, and an explicitly established accommodation departure context.',
            ),
          );
        } else {
          final fixed = rule == AccommodationClockSemantics.fixedAppointment;
          final start = fixed && arrival < boundary ? boundary : arrival;
          final wait = start - arrival;
          final completion = start + service;
          waitingMinutes += wait;
          serviceMinutes += service;
          final satisfied = fixed
              ? arrival <= boundary
              : completion <= boundary;
          diagnostics.add(
            MogaConstraintDiagnostic(
              identity: 'accommodation-check-out',
              status: satisfied
                  ? MogaConstraintStatus.satisfied
                  : MogaConstraintStatus.violated,
              dayNumber: day.dayNumber,
              routeIdentity: placement.reservation.id,
              explanation: satisfied
                  ? 'Qualified checkout service meets the supplied timing requirement.'
                  : 'Qualified checkout service misses the supplied timing requirement; the accommodation stay remains protected.',
              observedValue: completion,
              limit: boundary,
            ),
          );
        }
      }
    }
    return _AccommodationClockTotals(
      complete: complete,
      routeComplete: routeComplete,
      serviceMinutes: serviceMinutes,
      waitingMinutes: waitingMinutes,
      travelDistanceKm: travelDistanceKm,
      travelMinutes: travelMinutes,
      routeLegs: routeLegs,
    );
  }
}

double? _manilaMinuteOfDay(DateTime? utcInstant) {
  if (utcInstant == null || !utcInstant.isUtc) return null;
  final local = utcInstant.add(const Duration(hours: 8));
  return local.hour * 60 +
      local.minute +
      (local.second + local.millisecond / 1000) / 60;
}

double? _minuteOfDay(String? value) {
  if (value == null || !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value)) {
    return null;
  }
  final pieces = value.split(':');
  return (int.parse(pieces[0]) * 60 + int.parse(pieces[1])).toDouble();
}

class _AccommodationClockTotals {
  final bool complete;
  final bool routeComplete;
  final double serviceMinutes;
  final double waitingMinutes;
  final double travelDistanceKm;
  final double travelMinutes;
  final List<PreparedRouteEvidence> routeLegs;

  _AccommodationClockTotals({
    required this.complete,
    required this.routeComplete,
    required this.serviceMinutes,
    required this.waitingMinutes,
    required this.travelDistanceKm,
    required this.travelMinutes,
    required List<PreparedRouteEvidence> routeLegs,
  }) : routeLegs = List.unmodifiable(routeLegs);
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

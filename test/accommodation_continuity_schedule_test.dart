import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_rating_budget_time_recommendation_adapter.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/cars_weather_osrm_evidence_adapter.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/reservation_aware_moga_scheduler.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';

void main() {
  final assessedAt = DateTime.utc(2026, 12, 9, 1);
  final day1 = DateTime.utc(2026, 12, 10);
  final day2 = DateTime.utc(2026, 12, 11);

  test(
    'check-in and checkout events join protected candidate order and totals',
    () {
      final fixture = _fixture(assessedAt, day1, day2);
      final result = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        protectedScheduleGenesByDay: {
          1: ['A', 'B', protectedAccommodationEventGene('hotel-checkin')],
          2: [protectedAccommodationEventGene('hotel-checkout'), 'C'],
        },
        reservationContext: fixture.context,
      );

      expect(result.feasibility, MogaFeasibility.feasible);
      expect(result.objectives.values![0], closeTo(26, 1e-12));
      expect(result.objectives.values![1], closeTo(105, 1e-12));
      expect(
        result.objectives.values![2],
        closeTo((205 / 480) * (205 / 480) / 4, 1e-12),
      );
      expect(result.qualifiedMandatoryCostTotal, 130);
      expect(result.days[0].travelDistanceKm, 20);
      expect(result.days[0].travelMinutes, 80);
      expect(result.days[0].flexibleVisitMinutes, 240);
      expect(result.days[0].protectedServiceMinutes, 10);
      expect(result.days[0].requiredWaitingMinutes, 0);
      expect(result.days[0].scheduledWorkloadMinutes, 330);
      expect(result.days[0].remainingCapacityMinutes, 150);
      expect(result.days[1].travelDistanceKm, 6);
      expect(result.days[1].travelMinutes, 25);
      expect(result.days[1].flexibleVisitMinutes, 90);
      expect(result.days[1].protectedServiceMinutes, 10);
      expect(result.days[1].requiredWaitingMinutes, 0);
      expect(result.days[1].scheduledWorkloadMinutes, 125);
      expect(result.days[1].remainingCapacityMinutes, 355);
      expect(
        result.days[0].accommodationEvents.single.eventId,
        'hotel-checkin',
      );
      expect(
        result.days[0].accommodationEvents.single.reservationId,
        'arr-hotel',
      );
      expect(result.days[0].accommodationEvents.single.arrivalMinute, 860);
      expect(result.days[0].accommodationEvents.single.serviceStartMinute, 860);
      expect(result.days[0].accommodationEvents.single.completionMinute, 870);
      expect(
        result.days[1].accommodationEvents.single.eventId,
        'hotel-checkout',
      );
      expect(result.days[1].accommodationEvents.single.serviceStartMinute, 540);
      expect(result.days[1].accommodationEvents.single.completionMinute, 550);
      expect(result.days[1].stops.single.arrivalMinute, 575);
      expect(result.days[1].stops.single.visitEndMinute, 665);
      expect(
        result.protectedScheduleGenesByDay[1],
        contains(protectedAccommodationEventGene('hotel-checkin')),
      );
      expect(
        result.protectedScheduleGenesByDay[2]!.first,
        protectedAccommodationEventGene('hotel-checkout'),
      );
    },
  );

  test(
    'integrated check-in allows early arrival waiting and permits later arrival',
    () {
      final fixture = _fixture(assessedAt, day1, day2);
      final checkin = fixture.context.accommodationEvents.first;
      final early = _copyFixture(
        fixture,
        event: _copyEvent(
          checkin,
          semantics: AccommodationClockSemantics.earliestAllowed,
        ),
        routeValues: const {'B->HOTEL': (7, 0)},
      );
      final earlyResult = _evaluateDay1(early);
      expect(earlyResult.accommodationEvents.single.arrivalMinute, 830);
      expect(earlyResult.accommodationEvents.single.serviceStartMinute, 840);
      expect(earlyResult.accommodationEvents.single.requiredWaitingMinutes, 10);

      final laterResult = _evaluateDay1(fixture);
      expect(laterResult.accommodationEvents.single.arrivalMinute, 860);
      expect(laterResult.accommodationEvents.single.serviceStartMinute, 860);
    },
  );

  test('fixed check-in distinguishes exact and late arrival', () {
    final fixture = _fixture(assessedAt, day1, day2);
    final exact = _copyFixture(
      fixture,
      event: _copyEvent(
        fixture.context.accommodationEvents.first,
        semantics: AccommodationClockSemantics.fixedAppointment,
      ),
      routeValues: const {'B->HOTEL': (7, 10)},
    );
    final exactResult = _evaluateDay1(exact);
    expect(exactResult.accommodationEvents.single.arrivalMinute, 840);
    expect(
      exactResult.diagnostics.where(
        (item) =>
            item.identity == 'accommodation-check-in' &&
            item.status == MogaConstraintStatus.violated,
      ),
      isEmpty,
    );

    final late = _copyFixture(
      fixture,
      event: _copyEvent(
        fixture.context.accommodationEvents.first,
        semantics: AccommodationClockSemantics.fixedAppointment,
      ),
      routeValues: const {'B->HOTEL': (7, 50)},
    );
    final lateResult = _evaluateDay1(late);
    expect(
      lateResult.diagnostics
          .singleWhere((item) => item.identity == 'accommodation-check-in')
          .status,
      MogaConstraintStatus.violated,
    );
  });

  test('missing required accommodation route stays indeterminate', () {
    final fixture = _fixture(
      assessedAt,
      day1,
      day2,
      includeOvernightRoute: false,
    );
    final result = _evaluateDay1(fixture);
    expect(result.workloadMinutes, isNull);
    expect(
      result.diagnostics.any(
        (item) =>
            item.identity == 'commitment-route' &&
            item.routeIdentity == 'B->HOTEL' &&
            item.status == MogaConstraintStatus.unknown,
      ),
      isTrue,
    );
  });

  test(
    'missing event service duration and date-only occupancy remain indeterminate without invented time',
    () {
      final fixture = _fixture(assessedAt, day1, day2);
      final missingService = _copyFixture(
        fixture,
        event: _copyEvent(
          fixture.context.accommodationEvents.first,
          serviceMinutes: null,
        ),
      );
      final result = _evaluateDay1(missingService);
      expect(result.workloadMinutes, isNull);
      expect(
        result.diagnostics
            .singleWhere(
              (item) => item.identity == 'accommodation-event-duration',
            )
            .status,
        MogaConstraintStatus.unknown,
      );

      final dateOnly = _fixture(assessedAt, day1, day2, withClockTimes: false);
      final dateOnlyResult = QualifiedMogaOptimizer().evaluateCandidate(
        input: dateOnly.input,
        scheduleInputs: dateOnly.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        reservationContext: dateOnly.context,
      );
      expect(
        dateOnlyResult.days.expand((item) => item.accommodationEvents),
        isEmpty,
      );
      expect(
        dateOnlyResult.constraints.where(
          (item) => item.identity.startsWith('accommodation-check'),
        ),
        isEmpty,
      );
    },
  );

  test(
    'checkout completion at deadline passes and after deadline violates',
    () {
      final fixture = _fixture(assessedAt, day1, day2);
      final checkout = fixture.context.accommodationEvents.last;
      final exact = _copyFixture(
        fixture,
        event: _copyEvent(checkout, serviceMinutes: 120),
      );
      final exactResult = QualifiedMogaOptimizer().evaluateCandidate(
        input: exact.input,
        scheduleInputs: exact.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        protectedScheduleGenesByDay: {
          1: ['A', 'B', protectedAccommodationEventGene('hotel-checkin')],
          2: [protectedAccommodationEventGene('hotel-checkout'), 'C'],
        },
        reservationContext: exact.context,
      );
      expect(
        exactResult.days[1].accommodationEvents.single.completionMinute,
        660,
      );
      expect(
        exactResult.constraints.where(
          (item) =>
              item.identity == 'accommodation-check-out' &&
              item.status == MogaConstraintStatus.violated,
        ),
        isEmpty,
      );

      final late = _copyFixture(
        fixture,
        event: _copyEvent(checkout, serviceMinutes: 121),
      );
      final lateResult = QualifiedMogaOptimizer().evaluateCandidate(
        input: late.input,
        scheduleInputs: late.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        protectedScheduleGenesByDay: {
          1: ['A', 'B', protectedAccommodationEventGene('hotel-checkin')],
          2: [protectedAccommodationEventGene('hotel-checkout'), 'C'],
        },
        reservationContext: late.context,
      );
      expect(
        lateResult.constraints
            .singleWhere((item) => item.identity == 'accommodation-check-out')
            .status,
        MogaConstraintStatus.violated,
      );
    },
  );

  test('fixed checkout appointment preserves its supplied start', () {
    final fixture = _fixture(assessedAt, day1, day2);
    final checkout = _copyEvent(
      fixture.context.accommodationEvents.last,
      semantics: AccommodationClockSemantics.fixedAppointment,
    );
    final fixed = _copyFixture(fixture, event: checkout);
    final result = QualifiedMogaOptimizer().evaluateCandidate(
      input: fixed.input,
      scheduleInputs: fixed.schedule,
      destinationIdsByDay: const {
        1: ['A', 'B'],
        2: ['C'],
      },
      protectedScheduleGenesByDay: {
        1: ['A', 'B', protectedAccommodationEventGene('hotel-checkin')],
        2: [protectedAccommodationEventGene('hotel-checkout'), 'C'],
      },
      reservationContext: fixed.context,
    );
    final event = result.days[1].accommodationEvents.single;
    expect(event.semantics, AccommodationClockSemantics.fixedAppointment);
    expect(event.serviceStartMinute, 660);
    expect(event.completionMinute, 670);
    expect(event.requiredWaitingMinutes, 120);
    expect(
      event.diagnostics
          .singleWhere(
            (diagnostic) => diagnostic.identity == 'accommodation-check-out',
          )
          .status,
      MogaConstraintStatus.satisfied,
    );
  });

  test('other fixed commitments remain ordered around a check-in event', () {
    final fixture = _fixture(assessedAt, day1, day2);
    PreBookedReservation appointment(
      String id,
      int startHour,
      int startMinute,
      int endHour,
      int endMinute,
    ) => PreBookedReservation(
      id: id,
      type: PreBookedReservationType.activity,
      nameSnapshot: 'Synthetic protected commitment $id',
      locationSnapshot: 'Synthetic endpoint',
      appointmentTime: ReservationAppointmentTime(
        startsAt: DateTime.utc(2026, 12, 10, startHour, startMinute),
        suppliedAs: AppointmentTimeInputKind.endTime,
        suppliedEndsAt: DateTime.utc(2026, 12, 10, endHour, endMinute),
      ),
    );
    final before = appointment('before-hotel', 6, 5, 6, 15);
    final after = appointment('after-hotel', 7, 0, 7, 10);
    final context = ReservationAwareMogaContext(
      commitments: [
        ...fixture.context.commitments,
        ProtectedCommitmentPlacement(
          reservation: before,
          endpointIdentity: 'A',
          dayNumber: 1,
        ),
        ProtectedCommitmentPlacement(
          reservation: after,
          endpointIdentity: 'B',
          dayNumber: 1,
        ),
      ],
      accommodationEvents: fixture.context.accommodationEvents,
    );
    final result = const ReservationAwareMogaScheduler().evaluateDay(
      input: fixture.input,
      scheduleInputs: fixture.schedule,
      context: context,
      day: fixture.input.assignedDays.first,
      scheduleGenes: [
        'A',
        'B',
        protectedCommitmentGene('before-hotel'),
        protectedAccommodationEventGene('hotel-checkin'),
        protectedCommitmentGene('after-hotel'),
      ],
    );
    expect(
      result.diagnostics.where(
        (item) => item.status == MogaConstraintStatus.violated,
      ),
      isEmpty,
    );
    expect(result.accommodationEvents.single.arrivalMinute, 870);
    expect(result.accommodationEvents.single.completionMinute, 880);
    expect(result.commitments.map((item) => item.arrangementId), [
      'before-hotel',
      'after-hotel',
    ]);
    expect(result.commitments.first.arrivalMinute, 845);
    expect(result.commitments.first.fixedEndMinute, 855);
    expect(result.commitments.last.arrivalMinute, 895);
    expect(result.commitments.last.fixedEndMinute, 910);
    expect(result.workloadMinutes, 370);
  });

  test(
    'explicit overnight movement is counted once and establishes next-day origin',
    () {
      final fixture = _fixture(
        assessedAt,
        day1,
        day2,
        withAccommodationEvents: false,
        withReservation: false,
      );
      final context = ReservationAwareMogaContext(
        commitments: const [],
        overnightMovements: const [
          QualifiedOvernightMovement(
            movementId: 'overnight-1',
            dayNumber: 1,
            fromEndpointIdentity: 'B',
            toEndpointIdentity: 'HOTEL',
            departureMinute: 830,
          ),
        ],
      );
      final result = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        reservationContext: context,
      );
      expect(
        result.days.first.overnightMovements.single.movementId,
        'overnight-1',
      );
      expect(result.days.first.overnightMovements.single.distanceKm, 7);
      expect(result.days.first.overnightMovements.single.durationMinutes, 30);
      expect(
        result.days.first.routeLegs.where(
          (route) =>
              route.key.fromIdentity == 'B' && route.key.toIdentity == 'HOTEL',
        ),
        hasLength(1),
      );
      expect(result.days.first.travelDistanceKm, 20);
      expect(result.days.first.travelMinutes, 80);
      expect(
        result.days[1].routeLegs.where(
          (route) =>
              route.key.fromIdentity == 'HOTEL' && route.key.toIdentity == 'C',
        ),
        hasLength(1),
      );
      expect(result.feasibility, MogaFeasibility.feasible);
    },
  );

  test('same-location overnight continuity is explicit and adds no travel', () {
    final fixture = _fixture(
      assessedAt,
      day1,
      day2,
      withAccommodationEvents: false,
      withReservation: false,
    );
    final input = _withDayTwoOrigin(
      fixture.input,
      fixture.input.destinationEndpoints['B']!,
    );
    final context = ReservationAwareMogaContext(
      commitments: [],
      sameLocationOvernightContinuities: [
        QualifiedSameLocationOvernightContinuity(
          relationshipId: 'same-place-overnight',
          dayNumber: 1,
          endpointIdentity: 'B',
          source: 'synthetic continuity evidence',
          retrievedAt: assessedAt,
          freshUntil: assessedAt.add(const Duration(days: 1)),
        ),
      ],
    );
    final result = QualifiedMogaOptimizer().evaluateCandidate(
      input: input,
      scheduleInputs: fixture.schedule,
      destinationIdsByDay: const {
        1: ['A', 'B'],
        2: ['C'],
      },
      reservationContext: context,
    );
    expect(
      result.constraints
          .singleWhere(
            (item) => item.identity == 'overnight-same-location-continuity',
          )
          .status,
      MogaConstraintStatus.satisfied,
    );
    expect(result.days.first.overnightMovements, isEmpty);
  });

  test(
    'missing overnight route and unresolved continuity remain indeterminate',
    () {
      final fixture = _fixture(
        assessedAt,
        day1,
        day2,
        withAccommodationEvents: false,
        withReservation: false,
        includeOvernightRoute: false,
      );
      final movementContext = ReservationAwareMogaContext(
        commitments: const [],
        overnightMovements: const [
          QualifiedOvernightMovement(
            movementId: 'overnight-missing',
            dayNumber: 1,
            fromEndpointIdentity: 'B',
            toEndpointIdentity: 'HOTEL',
            departureMinute: 830,
          ),
        ],
      );
      final missing = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        reservationContext: movementContext,
      );
      expect(missing.feasibility, MogaFeasibility.indeterminate);
      expect(
        missing.constraints.any(
          (item) =>
              item.identity == 'protected-required-route' &&
              item.routeIdentity == 'B->HOTEL',
        ),
        isTrue,
      );

      final unresolved = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        reservationContext: ReservationAwareMogaContext(
          commitments: [],
          unresolvedOvernightContinuities: [
            UnresolvedOvernightContinuity(
              relationshipId: 'unknown-night',
              dayNumber: 1,
            ),
          ],
        ),
      );
      expect(unresolved.feasibility, MogaFeasibility.indeterminate);
      expect(
        unresolved.constraints
            .singleWhere((item) => item.identity == 'overnight-continuity')
            .status,
        MogaConstraintStatus.unknown,
      );
    },
  );

  test('route preparation includes directed protected-event endpoints', () {
    final fixture = _fixture(assessedAt, day1, day2);
    final legs = requiredRouteLegsForAssignedDays(
      days: fixture.input.assignedDays,
      originsByDay: const {},
      destinationEndpoints: fixture.input.destinationEndpoints,
      protectedEndpointsByDay: {
        1: [fixture.input.commitmentEndpoints.single],
        2: [fixture.input.commitmentEndpoints.single],
      },
    );
    expect(
      legs.any((leg) => leg.from.identity == 'B' && leg.to.identity == 'HOTEL'),
      isTrue,
    );
    expect(
      legs.any((leg) => leg.from.identity == 'HOTEL' && leg.to.identity == 'B'),
      isTrue,
    );
    expect(legs.where((leg) => leg.from.identity == leg.to.identity), isEmpty);
  });

  test(
    'route provider is called during preparation and never during optimization',
    () async {
      final fixture = _fixture(assessedAt, day1, day2);
      final hotel = fixture.input.commitmentEndpoints.single;
      final originByDay = {1: fixture.input.suppliedOrigins.first, 2: hotel};
      final requiredLegs = requiredRouteLegsForAssignedDays(
        days: fixture.input.assignedDays,
        originsByDay: originByDay,
        destinationEndpoints: fixture.input.destinationEndpoints,
        protectedEndpointsByDay: {
          1: [hotel],
          2: [hotel],
        },
      );
      final provider = _CountingRoutingProvider(assessedAt);
      final endpoint = Uri.parse('https://routes.example');
      final matrix = await PreparedRouteMatrixBuilder(provider: provider)
          .prepare(
            requiredLegs: requiredLegs,
            context: PreparedRouteContext(
              assessmentContextId: fixture.input.assessmentContextId,
              itineraryDate: day1,
              mode: PreferredTravelMode.car,
              expectedProviderIdentifier: 'synthetic-counting-provider',
              expectedProviderEndpoint: endpoint,
              expectedRoutingProfile: 'synthetic-car',
              freshnessPolicy: _CountingFreshnessPolicy(),
            ),
            assessedAt: assessedAt,
          );
      expect(provider.calls, greaterThan(0));
      final expectedKeys = requiredLegs
          .map(
            (leg) => DirectedRouteKey(
              leg.from.identity,
              leg.to.identity,
              itineraryDate: leg.itineraryDate ?? day1,
              mode: PreferredTravelMode.car,
            ),
          )
          .toSet();
      expect(
        matrix.entries.keys.toSet(),
        expectedKeys,
        reason: 'Every requested directed leg must be prepared.',
      );
      expect(
        matrix.entries.values.every((route) => route.isQualified),
        isTrue,
        reason: matrix.entries.values
            .where((route) => !route.isQualified)
            .map((route) => '${route.key}: ${route.status} ${route.reason}')
            .join('\n'),
      );
      final callsAfterPreparation = provider.calls;
      final input = _withRouteMatrix(fixture.input, matrix);
      final optimizer = QualifiedMogaOptimizer(
        populationSize: 8,
        generations: 2,
        randomSeed: 23,
      );
      optimizer.evaluateCandidate(
        input: input,
        scheduleInputs: fixture.schedule,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: ['C'],
        },
        protectedScheduleGenesByDay: {
          1: ['A', 'B', protectedAccommodationEventGene('hotel-checkin')],
          2: [protectedAccommodationEventGene('hotel-checkout'), 'C'],
        },
        reservationContext: fixture.context,
      );
      expect(provider.calls, callsAfterPreparation);
      final result = optimizer.optimize(
        input: input,
        scheduleInputs: fixture.schedule,
        reservationContext: fixture.context,
      );
      expect(result.evaluatedCandidates, isNotEmpty);
      expect(provider.calls, callsAfterPreparation);
    },
  );

  test(
    'genetic candidates retain every protected accommodation event exactly once',
    () {
      final fixture = _fixture(assessedAt, day1, day2);
      final result =
          QualifiedMogaOptimizer(
            populationSize: 8,
            generations: 2,
            randomSeed: 17,
          ).optimize(
            input: fixture.input,
            scheduleInputs: fixture.schedule,
            reservationContext: fixture.context,
          );
      expect(result.evaluatedCandidates, isNotEmpty);
      for (final candidate in result.evaluatedCandidates) {
        expect(
          candidate.protectedScheduleGenesByDay[1]!.where(
            (gene) =>
                accommodationEventIdFromProtectedGene(gene) == 'hotel-checkin',
          ),
          hasLength(1),
        );
        expect(
          candidate.protectedScheduleGenesByDay[2]!.where(
            (gene) =>
                accommodationEventIdFromProtectedGene(gene) == 'hotel-checkout',
          ),
          hasLength(1),
        );
        expect(
          candidate.protectedScheduleGenesByDay[1]!.where(
            (gene) =>
                accommodationEventIdFromProtectedGene(gene) == 'hotel-checkout',
          ),
          isEmpty,
        );
        expect(
          candidate.protectedScheduleGenesByDay[2]!.where(
            (gene) =>
                accommodationEventIdFromProtectedGene(gene) == 'hotel-checkin',
          ),
          isEmpty,
        );
      }
    },
  );
}

class _Fixture {
  final PreparedMogaOptimizationInput input;
  final QualifiedMogaScheduleInputs schedule;
  final ReservationAwareMogaContext context;
  const _Fixture(this.input, this.schedule, this.context);
}

class _CountingRoutingProvider implements TravelRoutingProvider {
  final DateTime retrievedAt;
  int calls = 0;

  _CountingRoutingProvider(this.retrievedAt);

  @override
  bool supports(PreferredTravelMode mode) => mode == PreferredTravelMode.car;

  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    calls++;
    final endpoint = Uri.parse('https://routes.example');
    return TravelRouteResult(
      status: TravelRouteResultStatus.available,
      request: request,
      providerIdentifier: 'synthetic-counting-provider',
      endpoint: endpoint,
      routingProfile: 'synthetic-car',
      estimate: TravelRouteEstimate(
        mode: request.mode,
        routeDistanceKm: 1,
        durationMinutes: 1,
        source: 'synthetic counted route evidence',
        retrievedAt: retrievedAt,
        freshUntil: retrievedAt.add(const Duration(days: 1)),
        providerIdentifier: 'synthetic-counting-provider',
        endpoint: endpoint,
        routingProfile: 'synthetic-car',
        candidateDestinationIdentifier: request.candidateDestinationIdentifier,
        itineraryDate: request.itineraryDate,
        requestedFrom: request.from,
        requestedTo: request.to,
      ),
    );
  }
}

class _CountingFreshnessPolicy
    implements CarsRouteFreshnessQualificationPolicy {
  @override
  String get policyId => 'synthetic-counting-freshness';

  @override
  bool qualifies(TravelRouteEstimate estimate, DateTime assessedAt) =>
      estimate.freshUntil?.isBefore(assessedAt) != true;
}

PreparedMogaOptimizationInput _withRouteMatrix(
  PreparedMogaOptimizationInput input,
  PreparedRouteMatrix routeMatrix,
) => PreparedMogaOptimizationInput(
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
  preBookedSnapshots: input.preBookedSnapshots,
  requiredTransfers: input.requiredTransfers,
  assessmentContextId: input.assessmentContextId,
  diagnostics: input.diagnostics,
);

_Fixture _fixture(
  DateTime assessedAt,
  DateTime day1,
  DateTime day2, {
  bool withAccommodationEvents = true,
  bool withClockTimes = true,
  bool withReservation = true,
  bool includeOvernightRoute = true,
}) {
  final origin = _endpoint('ORIGIN', OptimizerEndpointKind.suppliedDailyOrigin);
  final hotel = _endpoint('HOTEL', OptimizerEndpointKind.commitment);
  final endpoints = {
    for (final id in ['A', 'B', 'C'])
      id: _endpoint(id, OptimizerEndpointKind.destination, uuid: id),
  };
  final stay = ReservationAccommodationStay(
    checkInDate: ReservationLocalDate(year: 2026, month: 12, day: 10),
    checkOutDate: ReservationLocalDate(year: 2026, month: 12, day: 11),
    checkInTime: withClockTimes ? '14:00' : null,
    checkOutTime: withClockTimes ? '11:00' : null,
    overnightLocationSnapshot: 'Synthetic lodging',
  );
  final reservation = PreBookedReservation(
    id: 'arr-hotel',
    type: PreBookedReservationType.accommodation,
    nameSnapshot: 'Synthetic accommodation',
    locationSnapshot: 'Synthetic accommodation location',
    latitude: 7.4,
    longitude: 125.4,
    locationSource: ReservationLocationSource.touristEntered,
    accommodationStay: stay,
    createdAt: assessedAt,
    updatedAt: assessedAt,
  );
  final routeEndpoints = <String, OptimizerRouteEndpoint>{
    origin.identity: origin,
    hotel.identity: hotel,
    ...endpoints,
  };
  final routes = <DirectedRouteKey, PreparedRouteEvidence>{};
  void put(String from, String to, double km, double minutes, DateTime date) {
    final key = DirectedRouteKey(
      from,
      to,
      itineraryDate: date,
      mode: PreferredTravelMode.car,
    );
    routes[key] = PreparedRouteEvidence(
      key: key,
      from: routeEndpoints[from]!,
      to: routeEndpoints[to]!,
      status: PreparedRouteStatus.qualified,
      distanceKm: km,
      durationMinutes: minutes,
      providerIdentifier: 'synthetic-router',
      providerEndpoint: Uri.parse('https://routes.example/fixture'),
      routingProfile: 'synthetic-car',
      mode: PreferredTravelMode.car,
      itineraryDate: date,
      assessedAt: assessedAt,
      retrievedAt: assessedAt,
      qualificationPolicyId: 'synthetic-fixture-policy',
      source: 'synthetic test evidence',
      reason: 'Synthetic, independent test fixture only.',
    );
  }

  put('ORIGIN', 'A', 8, 30, day1);
  put('A', 'B', 5, 20, day1);
  put('B', 'HOTEL', 7, 30, day1);
  if (includeOvernightRoute) put('B', 'HOTEL', 7, 30, day1);
  put('HOTEL', 'C', 6, 25, day2);
  put('B', 'C', 1, 15, day2);
  // Other directed legs let the route matrix remain usable if a test mutates
  // the explicit flexible ordering. They are never silently substituted.
  for (final from in routeEndpoints.keys) {
    for (final to in routeEndpoints.keys) {
      if (from == to) continue;
      final date = from == 'HOTEL' && to == 'C' || from == 'C' && to == 'HOTEL'
          ? day2
          : day1;
      if (routes.containsKey(
        DirectedRouteKey(
          from,
          to,
          itineraryDate: date,
          mode: PreferredTravelMode.car,
        ),
      )) {
        continue;
      }
      put(from, to, 1, 15, date);
    }
  }
  if (!includeOvernightRoute) {
    routes.remove(
      DirectedRouteKey(
        'B',
        'HOTEL',
        itineraryDate: day1,
        mode: PreferredTravelMode.car,
      ),
    );
  }
  final matrix = PreparedRouteMatrix(
    entries: routes,
    assessmentContextId: 'accommodation-fixture',
    assessedAt: assessedAt,
  );
  final trip = TripConfiguration(
    startDate: day1,
    durationDays: 2,
    availableHoursPerDay: 8,
    budgetMaximum: 1000,
    budgetBasis: BudgetBasis.totalGroup,
    currency: 'PHP',
    travelMode: PreferredTravelMode.car,
  );
  CarsBudgetVisitEvidenceInput costEvidence(String id, double amount) =>
      CarsBudgetVisitEvidenceInput(
        trip: trip,
        perPersonBudget: null,
        currency: 'PHP',
        sourceReference: 'synthetic budget evidence only',
        retrievedAt: assessedAt,
        freshUntil: assessedAt.add(const Duration(days: 1)),
        costs: [
          BudgetCostItem(
            id: 'synthetic-cost-$id',
            component: BudgetCostComponent.entrance,
            amount: amount,
            currency: 'PHP',
            pricingUnit: BudgetPricingUnit.perGroup,
            verification: BudgetPriceVerification.verified,
            source: 'synthetic test fixture',
            retrievedAt: assessedAt,
            freshUntil: assessedAt.add(const Duration(days: 1)),
            mandatory: true,
          ),
        ],
        coverage: {
          for (final component in BudgetCostComponent.values)
            component: BudgetComponentCoverage(
              disposition: component == BudgetCostComponent.entrance
                  ? BudgetComponentDisposition.complete
                  : BudgetComponentDisposition.notRequired,
              verified: true,
              source: 'synthetic test coverage',
              retrievedAt: assessedAt,
              freshUntil: assessedAt.add(const Duration(days: 1)),
            ),
        },
        verifiedFreeEvidence: false,
        destinationIdentifier: id,
      );
  final input = PreparedMogaOptimizationInput(
    itineraryDraftId: 'synthetic-draft',
    planningMethod: PlanningMethod.manualSelection,
    selectedDestinationUuids: const ['A', 'B', 'C'],
    destinationEndpoints: endpoints,
    tripConfiguration: trip,
    assignedDays: [
      PreparedOptimizerDay(
        dayNumber: 1,
        itineraryDate: day1,
        destinationIds: const ['A', 'B'],
        suppliedOrigin: origin,
      ),
      PreparedOptimizerDay(
        dayNumber: 2,
        itineraryDate: day2,
        destinationIds: const ['C'],
        suppliedOrigin: hotel,
      ),
    ],
    suppliedOrigins: [origin, hotel],
    commitmentEndpoints: [hotel],
    travelMode: PreferredTravelMode.car,
    routeMatrix: matrix,
    visitDurationEvidence: {
      for (final item in const {'A': 120.0, 'B': 120.0, 'C': 90.0}.entries)
        item.key: CarsCandidateVisitDurationEvidence(
          candidateDestinationIdentifier: item.key,
          duration: item.value,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'synthetic duration',
          availability: CarsTimeEvidenceAvailability.available,
          qualification: CarsTimeEvidenceQualification.verified,
          evidenceAt: assessedAt,
          retrievedAt: assessedAt,
          validUntil: assessedAt.add(const Duration(days: 1)),
        ),
    },
    mandatoryCostEvidence: {
      for (final id in const ['A', 'B', 'C']) id: costEvidence(id, 10),
    },
    mandatoryArrangementCostEvidence: withReservation
        ? {reservation.id: costEvidence(reservation.id, 100)}
        : const {},
    preBookedSnapshots: withReservation ? [reservation] : const [],
    requiredTransfers: const [],
    assessmentContextId: matrix.assessmentContextId,
    diagnostics: const [],
  );
  final operating = <int, Map<String, QualifiedOperatingHoursEvidence>>{};
  for (final day in [1, 2]) {
    final date = day == 1 ? day1 : day2;
    final ids = day == 1 ? ['A', 'B'] : ['C'];
    operating[day] = {
      for (final id in ids)
        id: QualifiedOperatingHoursEvidence(
          destinationId: id,
          dayNumber: day,
          itineraryDate: date,
          status: OperatingHoursEvidenceStatus.qualified,
          intervals: const [
            QualifiedOperatingInterval(opensAtMinute: 0, closesAtMinute: 1440),
          ],
          source: 'synthetic operating-hours evidence',
          retrievedAt: assessedAt,
          freshUntil: assessedAt.add(const Duration(days: 1)),
        ),
    };
  }
  final schedule = QualifiedMogaScheduleInputs(
    assessedAt: assessedAt,
    dailyCapacityMinutes: const {1: 480, 2: 480},
    dailyStartMinute: const {1: 540, 2: 540},
    operatingHours: operating,
    destinationEligibility: const {'A': true, 'B': true, 'C': true},
  );
  final events = withAccommodationEvents && withClockTimes
      ? [
          ProtectedAccommodationEvent(
            eventId: 'hotel-checkin',
            reservationId: reservation.id,
            dayNumber: 1,
            kind: AccommodationPhysicalEventKind.checkIn,
            endpointIdentity: hotel.identity,
            semantics: AccommodationClockSemantics.earliestAllowed,
            boundaryMinute: 840,
            serviceMinutes: 10,
            source: 'synthetic event fixture',
            retrievedAt: assessedAt,
            freshUntil: assessedAt.add(const Duration(days: 1)),
          ),
          ProtectedAccommodationEvent(
            eventId: 'hotel-checkout',
            reservationId: reservation.id,
            dayNumber: 2,
            kind: AccommodationPhysicalEventKind.checkOut,
            endpointIdentity: hotel.identity,
            semantics: AccommodationClockSemantics.latestRequired,
            boundaryMinute: 660,
            serviceMinutes: 10,
            source: 'synthetic event fixture',
            retrievedAt: assessedAt,
            freshUntil: assessedAt.add(const Duration(days: 1)),
          ),
        ]
      : const <ProtectedAccommodationEvent>[];
  final context = ReservationAwareMogaContext(
    commitments: withReservation
        ? [
            ProtectedCommitmentPlacement(
              reservation: reservation,
              endpointIdentity: hotel.identity,
              dayNumber: 1,
            ),
          ]
        : const [],
    accommodationOriginReservationIdByDay: withReservation
        ? const {2: 'arr-hotel'}
        : const {},
    accommodationEvents: events,
  );
  return _Fixture(input, schedule, context);
}

ReservationAwareDayEvaluation _evaluateDay1(_Fixture fixture) =>
    const ReservationAwareMogaScheduler().evaluateDay(
      input: fixture.input,
      scheduleInputs: fixture.schedule,
      context: fixture.context,
      day: fixture.input.assignedDays.first,
      scheduleGenes: [
        'A',
        'B',
        protectedAccommodationEventGene('hotel-checkin'),
      ],
    );

_Fixture _copyFixture(
  _Fixture fixture, {
  ProtectedAccommodationEvent? event,
  Map<String, (double, double)> routeValues = const {},
}) {
  final routes = Map<DirectedRouteKey, PreparedRouteEvidence>.from(
    fixture.input.routeMatrix.entries,
  );
  for (final entry in routeValues.entries) {
    final parts = entry.key.split('->');
    final date = fixture.input.assignedDays.first.itineraryDate!;
    final from = _endpointById(fixture.input, parts[0]);
    final to = _endpointById(fixture.input, parts[1]);
    final key = DirectedRouteKey(
      parts[0],
      parts[1],
      itineraryDate: date,
      mode: PreferredTravelMode.car,
    );
    routes[key] = PreparedRouteEvidence(
      key: key,
      from: from,
      to: to,
      status: PreparedRouteStatus.qualified,
      distanceKm: entry.value.$1,
      durationMinutes: entry.value.$2,
      providerIdentifier: 'synthetic-router',
      providerEndpoint: Uri.parse('https://routes.example/fixture'),
      routingProfile: 'synthetic-car',
      mode: PreferredTravelMode.car,
      itineraryDate: date,
      assessedAt: fixture.input.routeMatrix.assessedAt,
      retrievedAt: fixture.input.routeMatrix.assessedAt,
      qualificationPolicyId: 'synthetic-fixture-policy',
      source: 'synthetic test evidence',
      reason: 'Synthetic route override.',
    );
  }
  final matrix = PreparedRouteMatrix(
    entries: routes,
    assessmentContextId: fixture.input.assessmentContextId,
    assessedAt: fixture.input.routeMatrix.assessedAt,
  );
  final input = PreparedMogaOptimizationInput(
    itineraryDraftId: fixture.input.itineraryDraftId,
    planningMethod: fixture.input.planningMethod,
    selectedDestinationUuids: fixture.input.selectedDestinationUuids,
    destinationEndpoints: fixture.input.destinationEndpoints,
    tripConfiguration: fixture.input.tripConfiguration,
    assignedDays: fixture.input.assignedDays,
    suppliedOrigins: fixture.input.suppliedOrigins,
    commitmentEndpoints: fixture.input.commitmentEndpoints,
    travelMode: fixture.input.travelMode,
    routeMatrix: matrix,
    visitDurationEvidence: fixture.input.visitDurationEvidence,
    mandatoryCostEvidence: fixture.input.mandatoryCostEvidence,
    mandatoryArrangementCostEvidence:
        fixture.input.mandatoryArrangementCostEvidence,
    explicitlyLinkedCostItemIds: fixture.input.explicitlyLinkedCostItemIds,
    preBookedSnapshots: fixture.input.preBookedSnapshots,
    requiredTransfers: fixture.input.requiredTransfers,
    assessmentContextId: matrix.assessmentContextId,
    diagnostics: fixture.input.diagnostics,
  );
  final events = event == null
      ? fixture.context.accommodationEvents
      : fixture.context.accommodationEvents
            .map(
              (existing) =>
                  existing.eventId == event.eventId ? event : existing,
            )
            .toList();
  final context = ReservationAwareMogaContext(
    commitments: fixture.context.commitments,
    accommodationOriginReservationIdByDay:
        fixture.context.accommodationOriginReservationIdByDay,
    accommodationEvents: events,
  );
  return _Fixture(input, fixture.schedule, context);
}

PreparedMogaOptimizationInput _withDayTwoOrigin(
  PreparedMogaOptimizationInput input,
  OptimizerRouteEndpoint origin,
) => PreparedMogaOptimizationInput(
  itineraryDraftId: input.itineraryDraftId,
  planningMethod: input.planningMethod,
  selectedDestinationUuids: input.selectedDestinationUuids,
  destinationEndpoints: input.destinationEndpoints,
  tripConfiguration: input.tripConfiguration,
  assignedDays: [
    input.assignedDays.first,
    PreparedOptimizerDay(
      dayNumber: 2,
      itineraryDate: input.assignedDays.last.itineraryDate,
      destinationIds: input.assignedDays.last.destinationIds,
      suppliedOrigin: origin,
    ),
  ],
  suppliedOrigins: [...input.suppliedOrigins, origin],
  commitmentEndpoints: input.commitmentEndpoints,
  travelMode: input.travelMode,
  routeMatrix: input.routeMatrix,
  visitDurationEvidence: input.visitDurationEvidence,
  mandatoryCostEvidence: input.mandatoryCostEvidence,
  mandatoryArrangementCostEvidence: input.mandatoryArrangementCostEvidence,
  explicitlyLinkedCostItemIds: input.explicitlyLinkedCostItemIds,
  preBookedSnapshots: input.preBookedSnapshots,
  requiredTransfers: input.requiredTransfers,
  assessmentContextId: input.assessmentContextId,
  diagnostics: input.diagnostics,
);

ProtectedAccommodationEvent _copyEvent(
  ProtectedAccommodationEvent source, {
  AccommodationClockSemantics? semantics,
  double? serviceMinutes = 10,
}) => ProtectedAccommodationEvent(
  eventId: source.eventId,
  reservationId: source.reservationId,
  dayNumber: source.dayNumber,
  kind: source.kind,
  endpointIdentity: source.endpointIdentity,
  semantics: semantics ?? source.semantics,
  boundaryMinute: source.boundaryMinute,
  serviceMinutes: serviceMinutes,
  source: source.source,
  retrievedAt: source.retrievedAt,
  freshUntil: source.freshUntil,
);

OptimizerRouteEndpoint _endpointById(
  PreparedMogaOptimizationInput input,
  String id,
) {
  final destination = input.destinationEndpoints[id];
  if (destination != null) return destination;
  for (final endpoint in [
    ...input.commitmentEndpoints,
    ...input.suppliedOrigins,
  ]) {
    if (endpoint.identity == id) return endpoint;
  }
  throw StateError('Unknown synthetic endpoint $id.');
}

OptimizerRouteEndpoint _endpoint(
  String id,
  OptimizerEndpointKind kind, {
  String? uuid,
}) => OptimizerRouteEndpoint(
  identity: id,
  kind: kind,
  coordinates: const TravelCoordinate(7.4, 125.4),
  destinationUuid: uuid,
);

import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/pre_booked_extension_reassessment.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/reservation_aware_moga_scheduler.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';

void main() {
  final assessedAt = DateTime.utc(2026, 12, 8, 4);
  final date = DateTime.utc(2026, 12, 10);

  test('fixed appointment anchors preserve X-R-Y workload independently', () {
    final fixture = _fixture(assessedAt, date);
    final reservation = _appointment(
      'R',
      start: DateTime.utc(2026, 12, 10, 2),
      end: DateTime.utc(2026, 12, 10, 3),
    );
    final input = _withAppointments(
      fixture.input,
      [reservation],
      {'R': (OptimizerEndpointKind.commitment, 7.3, 125.3)},
      {
        'X->R': (1.0, 10.0),
        'R->Y': (1.5, 15.0),
        'Y->R': (2.0, 20.0),
        'R->X': (1.0, 10.0),
      },
    );
    final context = _context([reservation], {'R': 'R'});
    const scheduler = ReservationAwareMogaScheduler();
    final evaluation = scheduler.evaluateDay(
      input: input,
      scheduleInputs: fixture.scheduleInputs,
      context: context,
      day: input.assignedDays.single,
      scheduleGenes: ['X', protectedCommitmentGene('R'), 'Y'],
    );

    expect(
      evaluation.diagnostics.where(
        (d) => d.status == MogaConstraintStatus.violated,
      ),
      isEmpty,
    );
    expect(evaluation.travelMinutes, 45);
    expect(evaluation.flexibleVisitMinutes, 55);
    expect(evaluation.commitmentMinutes, 60);
    expect(evaluation.requiredWaitingMinutes, 5);
    expect(evaluation.workloadMinutes, 165);
    expect(evaluation.remainingCapacityMinutes, 15);
    expect(evaluation.commitments.single.fixedStartMinute, 600);
    expect(evaluation.commitments.single.fixedEndMinute, 660);
    expect(
      reservation.appointmentTime!.startsAt,
      DateTime.utc(2026, 12, 10, 2),
    );

    final reverse = scheduler.evaluateDay(
      input: input,
      scheduleInputs: fixture.scheduleInputs,
      context: context,
      day: input.assignedDays.single,
      scheduleGenes: ['Y', protectedCommitmentGene('R'), 'X'],
    );
    final late = reverse.diagnostics.singleWhere(
      (d) => d.identity == 'commitment-late-arrival',
    );
    expect(late.status, MogaConstraintStatus.violated);
    expect(late.observedValue, 615);
    expect(late.limit, 600);
    expect(
      reservation.appointmentTime!.intervalEnd,
      DateTime.utc(2026, 12, 10, 3),
    );
  });

  test('adjacent appointments require qualified transfer even at boundary', () {
    final fixture = _emptyFixture(assessedAt, date);
    final first = _appointment(
      'A',
      start: DateTime.utc(2026, 12, 10, 2),
      end: DateTime.utc(2026, 12, 10, 3),
    );
    final second = _appointment(
      'B',
      start: DateTime.utc(2026, 12, 10, 3),
      end: DateTime.utc(2026, 12, 10, 4),
    );
    final zeroInput = _withAppointments(
      fixture.input,
      [first, second],
      {
        'A': (OptimizerEndpointKind.commitment, 7.2, 125.2),
        'B': (OptimizerEndpointKind.commitment, 7.4, 125.4),
      },
      {
        'O1->A': (1.0, 20.0),
        'A->B': (0.0, 0.0),
        'O1->B': (1.0, 20.0),
        'B->A': (0.0, 0.0),
      },
    );
    final result = const ReservationAwareMogaScheduler().evaluateDay(
      input: zeroInput,
      scheduleInputs: fixture.scheduleInputs,
      context: _context([first, second], {'A': 'A', 'B': 'B'}),
      day: zeroInput.assignedDays.single,
      scheduleGenes: [
        protectedCommitmentGene('A'),
        protectedCommitmentGene('B'),
      ],
    );
    expect(
      result.diagnostics.where(
        (d) =>
            d.identity == 'commitment-overlap' &&
            d.status == MogaConstraintStatus.violated,
      ),
      isEmpty,
    );
    expect(
      result.diagnostics.where(
        (d) =>
            d.identity == 'commitment-late-arrival' &&
            d.status == MogaConstraintStatus.violated,
      ),
      isEmpty,
    );
    expect(result.commitments.map((item) => item.arrangementId), ['A', 'B']);

    final longInput = _withAppointments(
      fixture.input,
      [first, second],
      {
        'A': (OptimizerEndpointKind.commitment, 7.2, 125.2),
        'B': (OptimizerEndpointKind.commitment, 7.4, 125.4),
      },
      {
        'O1->A': (1.0, 20.0),
        'A->B': (1.0, 15.0),
        'O1->B': (1.0, 20.0),
        'B->A': (1.0, 15.0),
      },
    );
    final longResult = const ReservationAwareMogaScheduler().evaluateDay(
      input: longInput,
      scheduleInputs: fixture.scheduleInputs,
      context: _context([first, second], {'A': 'A', 'B': 'B'}),
      day: longInput.assignedDays.single,
      scheduleGenes: [
        protectedCommitmentGene('A'),
        protectedCommitmentGene('B'),
      ],
    );
    expect(
      longResult.diagnostics.any(
        (d) =>
            d.identity == 'commitment-late-arrival' &&
            d.status == MogaConstraintStatus.violated,
      ),
      isTrue,
    );
  });

  test(
    'start-only appointment waits but leaves duration and downstream unknown',
    () {
      final fixture = _emptyFixture(assessedAt, date);
      final startOnly = _appointment('S', start: DateTime.utc(2026, 12, 10, 2));
      final input = _withAppointments(
        fixture.input,
        [startOnly],
        {'S': (OptimizerEndpointKind.commitment, 7.3, 125.3)},
        {'O1->S': (1.0, 50.0)},
      );
      final result = const ReservationAwareMogaScheduler().evaluateDay(
        input: input,
        scheduleInputs: fixture.scheduleInputs,
        context: _context([startOnly], {'S': 'S'}),
        day: input.assignedDays.single,
        scheduleGenes: [protectedCommitmentGene('S')],
      );
      expect(result.commitments.single.arrivalMinute, 590);
      expect(result.commitments.single.requiredWaitingMinutes, 10);
      expect(result.commitments.single.durationMinutes, isNull);
      expect(
        result.diagnostics.any(
          (d) =>
              d.identity == 'commitment-duration' &&
              d.status == MogaConstraintStatus.unknown,
        ),
        isTrue,
      );
      expect(result.workloadMinutes, isNull);
    },
  );

  test(
    'date-only accommodation coexists with sightseeing without workload',
    () {
      final fixture = _fixture(assessedAt, date);
      final accommodation = PreBookedReservation(
        id: 'stay',
        type: PreBookedReservationType.accommodation,
        nameSnapshot: 'Tourist reported stay',
        locationSnapshot: 'Stay location snapshot',
        accommodationStay: ReservationAccommodationStay(
          checkInDate: ReservationLocalDate(year: 2026, month: 12, day: 10),
          checkOutDate: ReservationLocalDate(year: 2026, month: 12, day: 12),
        ),
      );
      final input = _withAppointments(
        fixture.input,
        [accommodation],
        {'STAY': (OptimizerEndpointKind.commitment, 7.4, 125.4)},
        const {},
      );
      final context = ReservationAwareMogaContext(
        commitments: [
          ProtectedCommitmentPlacement(
            reservation: accommodation,
            endpointIdentity: 'STAY',
          ),
        ],
      );
      final result = const ReservationAwareMogaScheduler().evaluateDay(
        input: input,
        scheduleInputs: fixture.scheduleInputs,
        context: context,
        day: input.assignedDays.single,
        scheduleGenes: ['X', 'Y'],
      );
      expect(result.commitments, isEmpty);
      expect(result.flexibleVisitMinutes, 55);
      expect(
        result.diagnostics.any(
          (d) =>
              d.identity == 'continuous-accommodation' &&
              d.status == MogaConstraintStatus.satisfied,
        ),
        isTrue,
      );
      expect(result.commitmentMinutes, 0);
    },
  );

  test(
    'qualified genetic search preserves every selected visit and fixed anchor',
    () {
      final fixture = _fixture(assessedAt, date);
      final reservation = _appointment(
        'R',
        start: DateTime.utc(2026, 12, 10, 2),
        end: DateTime.utc(2026, 12, 10, 3),
      );
      final input = _withAppointments(
        fixture.input,
        [reservation],
        {'R': (OptimizerEndpointKind.commitment, 7.3, 125.3)},
        {
          'X->R': (1.0, 10.0),
          'R->Y': (1.5, 15.0),
          'Y->R': (2.0, 20.0),
          'R->X': (1.0, 10.0),
        },
      );
      final result =
          QualifiedMogaOptimizer(
            populationSize: 18,
            generations: 3,
            randomSeed: 2042,
          ).optimize(
            input: input,
            scheduleInputs: fixture.scheduleInputs,
            reservationContext: _context([reservation], {'R': 'R'}),
          );

      expect(result.preservedPreBookedSnapshots.single.id, 'R');
      expect(result.evaluatedCandidates, isNotEmpty);
      for (final candidate in result.evaluatedCandidates) {
        final genes = candidate.protectedScheduleGenesByDay[1]!;
        expect(
          genes.where((gene) => gene == protectedCommitmentGene('R')),
          hasLength(1),
        );
        expect(genes.where(isProtectedCommitmentGene), [
          protectedCommitmentGene('R'),
        ]);
        expect(candidate.destinationIdsByDay[1]!.toSet(), {'X', 'Y'});
        expect(candidate.destinationIdsByDay[1], hasLength(2));
      }
    },
  );

  test(
    'extension reassessment returns a review-only proposal and preserves source draft',
    () {
      final fixture = _fixture(assessedAt, date);
      final reservation = _appointment(
        'R',
        start: DateTime.utc(2026, 12, 10, 2),
        end: DateTime.utc(2026, 12, 10, 3),
      );
      final input = _withAppointments(
        fixture.input,
        [reservation],
        {'R': (OptimizerEndpointKind.commitment, 7.3, 125.3)},
        {
          'X->R': (1.0, 10.0),
          'R->Y': (1.5, 15.0),
          'Y->R': (2.0, 20.0),
          'R->X': (1.0, 10.0),
        },
      );
      final accepted = ItineraryDraft(
        id: input.itineraryDraftId,
        method: PlanningMethod.manualSelection,
        stage: DraftStage.draftReview,
        createdAt: assessedAt,
        updatedAt: assessedAt,
        trip: input.tripConfiguration,
        stops: const [],
        preBookedReservations: [reservation],
      );
      final completed = CompletedStopExecutionSnapshot(
        destinationId: 'completed-before-trip',
        actualStartedAt: DateTime.utc(2026, 12, 9, 1),
        actualCompletedAt: DateTime.utc(2026, 12, 9, 2),
        executionOriginEndpointIdentity: 'prior-origin',
        sourceReference: 'tourist execution record',
      );
      final context = ReservationAwareMogaContext(
        commitments: [
          ProtectedCommitmentPlacement(
            reservation: reservation,
            endpointIdentity: 'R',
            dayNumber: 1,
          ),
        ],
        completedStops: [completed],
      );
      final proposedEnd = DateTime.utc(2026, 12, 10, 3, 30);
      final proposal = const PreBookedExtensionReassessment().createProposal(
        acceptedDraft: accepted,
        preparedInput: input,
        scheduleInputs: fixture.scheduleInputs,
        reservationContext: context,
        reservationId: reservation.id,
        kind: ReservationExtensionKind.planned,
        reportedTiming: ReservationTimingSnapshot(
          appointmentTime: ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 12, 10, 2),
            suppliedAs: AppointmentTimeInputKind.endTime,
            suppliedEndsAt: proposedEnd,
          ),
        ),
        reportedAt: DateTime.utc(2026, 12, 8, 5),
        proposalId: 'proposal-1',
        extensionRevisionId: 'revision-1',
        optimizer: QualifiedMogaOptimizer(
          populationSize: 8,
          generations: 0,
          randomSeed: 17,
        ),
      );

      expect(accepted.updatedAt, assessedAt);
      expect(accepted.preBookedReservations.single.extensionHistory, isEmpty);
      expect(
        accepted.preBookedReservations.single.appointmentTime!.intervalEnd,
        DateTime.utc(2026, 12, 10, 3),
      );
      final recorded = proposal
          .reportedArrangementDraftSnapshot
          .preBookedReservations
          .single;
      expect(recorded.extensionHistory, hasLength(1));
      expect(recorded.extensionHistory.single.revisionId, 'revision-1');
      expect(
        recorded.appointmentTime!.intervalEnd,
        DateTime.utc(2026, 12, 10, 3),
      );
      expect(
        recorded.effectiveReportedTiming.appointmentTime!.intervalEnd,
        proposedEnd,
      );
      expect(proposal.affectedDayNumbers, {1});
      expect(
        proposal.optimization.preservedCompletedStops.single.destinationId,
        completed.destinationId,
      );
      expect(proposal.canApplyTo(accepted, touristApproved: false), isFalse);
      expect(proposal.canApplyTo(accepted, touristApproved: true), isFalse);
      expect(
        proposal.canApplyTo(
          proposal.reportedArrangementDraftSnapshot,
          touristApproved: false,
        ),
        isFalse,
      );
      expect(
        proposal.canApplyTo(
          proposal.reportedArrangementDraftSnapshot,
          touristApproved: true,
        ),
        isTrue,
      );
      final changedSource = accepted.recordPreBookedExtension(
        reservationId: reservation.id,
        kind: ReservationExtensionKind.planned,
        reportedTiming: ReservationTimingSnapshot(
          appointmentTime: reservation.appointmentTime,
        ),
        reportedAt: DateTime.utc(2026, 12, 8, 6),
        revisionId: 'newer-revision',
      );
      expect(
        proposal.canApplyTo(changedSource, touristApproved: true),
        isFalse,
      );
    },
  );

  test(
    'qualified path preserves all four arrangement types as separate records',
    () {
      final fixture = _fixture(assessedAt, date);
      final activity = _appointment(
        'activity',
        start: DateTime.utc(2026, 12, 10, 2),
        end: DateTime.utc(2026, 12, 10, 2, 30),
      );
      final dining = PreBookedReservation(
        id: 'dining',
        type: PreBookedReservationType.dining,
        nameSnapshot: 'Dinner',
        locationSnapshot: 'Dining location',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 3),
          suppliedAs: AppointmentTimeInputKind.endTime,
          suppliedEndsAt: DateTime.utc(2026, 12, 10, 4),
        ),
      );
      final other = PreBookedReservation(
        id: 'other',
        type: PreBookedReservationType.other,
        nameSnapshot: 'Other',
        otherDescription: 'Tourist supplied description',
        locationSnapshot: 'Other location',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 4),
          suppliedAs: AppointmentTimeInputKind.duration,
          suppliedDurationSeconds: 1800,
        ),
      );
      final stay = PreBookedReservation(
        id: 'stay',
        type: PreBookedReservationType.accommodation,
        nameSnapshot: 'Stay',
        locationSnapshot: 'Stay location',
        accommodationStay: ReservationAccommodationStay(
          checkInDate: ReservationLocalDate(year: 2026, month: 12, day: 10),
          checkOutDate: ReservationLocalDate(year: 2026, month: 12, day: 12),
        ),
      );
      final arrangements = [activity, dining, other, stay];
      final input = _withAppointments(
        fixture.input,
        arrangements,
        {
          'activity': (OptimizerEndpointKind.commitment, 7.2, 125.2),
          'dining': (OptimizerEndpointKind.commitment, 7.3, 125.3),
          'other': (OptimizerEndpointKind.offDirectory, 7.4, 125.4),
          'stay': (OptimizerEndpointKind.commitment, 7.5, 125.5),
        },
        {
          'O1->activity': (1, 10),
          'activity->dining': (1, 10),
          'dining->other': (1, 10),
          'other->stay': (1, 10),
        },
      );
      final context = ReservationAwareMogaContext(
        commitments: [
          for (final item in arrangements)
            ProtectedCommitmentPlacement(
              reservation: item,
              endpointIdentity: item.id,
              dayNumber: 1,
            ),
        ],
      );
      final result =
          QualifiedMogaOptimizer(
            populationSize: 2,
            generations: 0,
            randomSeed: 1,
          ).optimize(
            input: input,
            scheduleInputs: fixture.scheduleInputs,
            reservationContext: context,
          );
      expect(
        result.preservedPreBookedSnapshots.map((item) => item.type).toSet(),
        PreBookedReservationType.values.toSet(),
      );
      expect(
        result.preservedPreBookedSnapshots.map((item) => item.id).toSet(),
        {'activity', 'dining', 'other', 'stay'},
      );
      expect(
        result.evaluatedCandidates.every(
          (candidate) =>
              candidate.protectedScheduleGenesByDay[1]!
                  .where(isProtectedCommitmentGene)
                  .length ==
              3,
        ),
        isTrue,
      );
    },
  );
}

PreBookedReservation _appointment(
  String id, {
  required DateTime start,
  DateTime? end,
}) => PreBookedReservation(
  id: id,
  type: PreBookedReservationType.activity,
  nameSnapshot: 'Arrangement $id',
  locationSnapshot: 'Tourist-entered location $id',
  locationSource: ReservationLocationSource.touristEntered,
  appointmentTime: ReservationAppointmentTime(
    startsAt: start,
    suppliedAs: end == null
        ? AppointmentTimeInputKind.startOnly
        : AppointmentTimeInputKind.endTime,
    suppliedEndsAt: end,
  ),
);

ReservationAwareMogaContext _context(
  List<PreBookedReservation> reservations,
  Map<String, String> endpoints,
) => ReservationAwareMogaContext(
  commitments: [
    for (final reservation in reservations)
      ProtectedCommitmentPlacement(
        reservation: reservation,
        endpointIdentity: endpoints[reservation.id]!,
        dayNumber: 1,
      ),
  ],
);

_Fixture _fixture(DateTime at, DateTime date) {
  final input = _emptyInput(at, date, ['X', 'Y']);
  final hours = QualifiedMogaScheduleInputs(
    assessedAt: at,
    dailyCapacityMinutes: const {1: 180},
    dailyStartMinute: const {1: 540},
    destinationEligibility: const {'X': true, 'Y': true},
    operatingHours: {
      1: {
        for (final id in ['X', 'Y'])
          id: QualifiedOperatingHoursEvidence(
            destinationId: id,
            dayNumber: 1,
            itineraryDate: date,
            status: OperatingHoursEvidenceStatus.notApplicable,
            intervals: const [],
            source: 'synthetic hours evidence',
            retrievedAt: at,
            freshUntil: at.add(const Duration(days: 1)),
          ),
      },
    },
  );
  return _Fixture(input, hours);
}

_Fixture _emptyFixture(DateTime at, DateTime date) => _Fixture(
  _emptyInput(at, date, const []),
  QualifiedMogaScheduleInputs(
    assessedAt: at,
    dailyCapacityMinutes: const {1: 180},
    dailyStartMinute: const {1: 540},
    destinationEligibility: const {},
  ),
);

PreparedMogaOptimizationInput _emptyInput(
  DateTime at,
  DateTime date,
  List<String> ids,
) {
  final origin = OptimizerRouteEndpoint(
    identity: 'O1',
    kind: OptimizerEndpointKind.suppliedDailyOrigin,
    coordinates: const TravelCoordinate(7.0, 125.0),
  );
  final destinations = <String, OptimizerRouteEndpoint>{
    for (var index = 0; index < ids.length; index++)
      ids[index]: OptimizerRouteEndpoint(
        identity: ids[index],
        kind: OptimizerEndpointKind.destination,
        coordinates: TravelCoordinate(7.1 + index / 10, 125.1 + index / 10),
        destinationUuid: ids[index],
      ),
  };
  final routes = <DirectedRouteKey, PreparedRouteEvidence>{};
  final pairs = <(String, String)>[
    for (final id in ids) ('O1', id),
    for (final a in ids)
      for (final b in ids)
        if (a != b) (a, b),
  ];
  for (final pair in pairs) {
    final distances = <String, (double, double)>{
      'O1->X': (1, 20),
      'X->Y': (1, 10),
      'Y->X': (1, 10),
      'O1->Y': (1, 25),
    };
    final data = distances['${pair.$1}->${pair.$2}']!;
    routes.addAll(
      _route(
        at,
        date,
        pair.$1,
        pair.$2,
        data.$1,
        data.$2,
        origin,
        destinations,
      ),
    );
  }
  final matrix = PreparedRouteMatrix(
    entries: routes,
    assessmentContextId: 'reservation-test',
    assessedAt: at,
  );
  return PreparedMogaOptimizationInput(
    itineraryDraftId: 'draft-reservation-test',
    planningMethod: PlanningMethod.manualSelection,
    selectedDestinationUuids: ids,
    destinationEndpoints: destinations,
    tripConfiguration: TripConfiguration(
      startDate: date,
      durationDays: 1,
      availableHoursPerDay: 3,
      travelMode: PreferredTravelMode.car,
    ),
    assignedDays: [
      PreparedOptimizerDay(
        dayNumber: 1,
        itineraryDate: date,
        destinationIds: ids,
        suppliedOrigin: origin,
      ),
    ],
    suppliedOrigins: [origin],
    travelMode: PreferredTravelMode.car,
    routeMatrix: matrix,
    visitDurationEvidence: {
      for (final item in {'X': 25.0, 'Y': 30.0}.entries)
        item.key: CarsCandidateVisitDurationEvidence(
          candidateDestinationIdentifier: item.key,
          duration: item.value,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'synthetic visit duration',
          availability: CarsTimeEvidenceAvailability.available,
          qualification: CarsTimeEvidenceQualification.verified,
          evidenceAt: at,
          retrievedAt: at,
          validUntil: at.add(const Duration(days: 1)),
        ),
    },
    mandatoryCostEvidence: const {},
    preBookedSnapshots: const [],
    requiredTransfers: const [],
    assessmentContextId: matrix.assessmentContextId,
    diagnostics: const [],
  );
}

PreparedMogaOptimizationInput _withAppointments(
  PreparedMogaOptimizationInput input,
  List<PreBookedReservation> reservations,
  Map<String, (OptimizerEndpointKind, double, double)> endpointData,
  Map<String, (double, double)> routeValues,
) {
  final endpoints = <String, OptimizerRouteEndpoint>{};
  for (final entry in endpointData.entries) {
    endpoints[entry.key] = OptimizerRouteEndpoint(
      identity: entry.key,
      kind: entry.value.$1,
      coordinates: TravelCoordinate(entry.value.$2, entry.value.$3),
    );
  }
  final origin = input.assignedDays.single.suppliedOrigin!;
  final allEndpoints = <String, OptimizerRouteEndpoint>{
    ...input.destinationEndpoints,
    ...endpoints,
    origin.identity: origin,
  };
  final routes = Map<DirectedRouteKey, PreparedRouteEvidence>.from(
    input.routeMatrix.entries,
  );
  for (final entry in routeValues.entries) {
    final pieces = entry.key.split('->');
    routes.addAll(
      _route(
        input.routeMatrix.assessedAt,
        input.assignedDays.single.itineraryDate!,
        pieces[0],
        pieces[1],
        entry.value.$1,
        entry.value.$2,
        origin,
        allEndpoints,
      ),
    );
  }
  final matrix = PreparedRouteMatrix(
    entries: routes,
    assessmentContextId: input.assessmentContextId,
    assessedAt: input.routeMatrix.assessedAt,
  );
  return PreparedMogaOptimizationInput(
    itineraryDraftId: input.itineraryDraftId,
    planningMethod: input.planningMethod,
    selectedDestinationUuids: input.selectedDestinationUuids,
    destinationEndpoints: input.destinationEndpoints,
    tripConfiguration: input.tripConfiguration,
    assignedDays: input.assignedDays,
    suppliedOrigins: input.suppliedOrigins,
    commitmentEndpoints: endpoints.values.toList(),
    travelMode: input.travelMode,
    routeMatrix: matrix,
    visitDurationEvidence: input.visitDurationEvidence,
    mandatoryCostEvidence: input.mandatoryCostEvidence,
    preBookedSnapshots: reservations,
    requiredTransfers: input.requiredTransfers,
    assessmentContextId: input.assessmentContextId,
    diagnostics: input.diagnostics,
  );
}

Map<DirectedRouteKey, PreparedRouteEvidence> _route(
  DateTime at,
  DateTime date,
  String from,
  String to,
  double km,
  double minutes,
  OptimizerRouteEndpoint origin,
  Map<String, OptimizerRouteEndpoint> endpoints,
) {
  final source = from == origin.identity ? origin : endpoints[from]!;
  final target = to == origin.identity ? origin : endpoints[to]!;
  final key = DirectedRouteKey(
    from,
    to,
    itineraryDate: date,
    mode: PreferredTravelMode.car,
  );
  return {
    key: PreparedRouteEvidence(
      key: key,
      from: source,
      to: target,
      status: PreparedRouteStatus.qualified,
      distanceKm: km,
      durationMinutes: minutes,
      providerIdentifier: 'synthetic-router',
      providerEndpoint: Uri.parse('https://routes.example/fixture'),
      routingProfile: 'synthetic-car',
      mode: PreferredTravelMode.car,
      itineraryDate: date,
      assessedAt: at,
      retrievedAt: at,
      qualificationPolicyId: 'synthetic-fixture-policy',
      source: 'independent synthetic route fixture',
      reason: 'Explicit fixture evidence.',
    ),
  };
}

class _Fixture {
  final PreparedMogaOptimizationInput input;
  final QualifiedMogaScheduleInputs scheduleInputs;
  const _Fixture(this.input, this.scheduleInputs);
}

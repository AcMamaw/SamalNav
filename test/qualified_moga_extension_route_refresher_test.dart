import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/cars_weather_osrm_evidence_adapter.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/qualified_moga_extension_route_refresher.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/qualified_moga_workflow_service.dart';
import 'package:samal_nav/algorithms/reservation_aware_moga_scheduler.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/price_info.dart';

void main() {
  final at = DateTime.utc(2026, 12, 9, 4);
  final tripDate = DateTime.utc(2026, 12, 10);

  test(
    'extension refresh reuses still-qualified routes without provider calls',
    () async {
      final now = _Clock(at);
      final provider = _Provider(now);
      final setup = await _setup(at, tripDate, provider);
      final workflow = QualifiedMogaWorkflowService(
        assessmentPreparer: setup.preparer,
        extensionRouteRefresher: QualifiedMogaExtensionRouteRefresher(
          routeMatrixBuilder: setup.builder,
          routeContextFor: (date, assessedAt) =>
              _context(date, assessedAt, 'revision'),
          clock: now.call,
        ),
        optimizer: QualifiedMogaOptimizer(
          populationSize: 3,
          generations: 1,
          randomSeed: 4,
        ),
      );
      final initial = await workflow.optimize(setup.draft);
      expect(
        initial.feasibility,
        MogaFeasibility.feasible,
        reason: initial.reviewableIndeterminateCandidate?.constraints
            .map((item) => '${item.identity}: ${item.explanation}')
            .join('\n'),
      );
      expect(
        provider.calls,
        4,
        reason: 'No route requests occur during optimizer evaluation.',
      );

      now.value = at.add(const Duration(hours: 1));
      final proposal = await workflow.reassessExtension(
        acceptedDraft: setup.draft,
        reservationId: setup.reservation.id,
        kind: ReservationExtensionKind.planned,
        reportedTiming: ReservationTimingSnapshot(
          appointmentTime: ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 12, 10, 4),
            suppliedAs: AppointmentTimeInputKind.duration,
            suppliedDurationSeconds: 5400,
          ),
        ),
        reportedAt: now.value,
        extensionRevisionId: 'revision-still-fresh',
      );
      expect(provider.calls, 4);
      expect(proposal.optimization.preparedRouteCount, 4);
      expect(
        proposal.optimization.selectedFeasibleCandidate?.days.single.routeLegs,
        isNotEmpty,
      );
      expect(
        setup.draft.preBookedReservations.single.extensionHistory,
        isEmpty,
      );
      expect(
        proposal
            .reportedArrangementDraftSnapshot
            .preBookedReservations
            .single
            .extensionHistory,
        hasLength(1),
      );
    },
  );

  test(
    'stale required route requests are refreshed before optimization',
    () async {
      final now = _Clock(at);
      final provider = _Provider(now);
      final setup = await _setup(at, tripDate, provider);
      final workflow = QualifiedMogaWorkflowService(
        assessmentPreparer: setup.preparer,
        extensionRouteRefresher: QualifiedMogaExtensionRouteRefresher(
          routeMatrixBuilder: setup.builder,
          routeContextFor: (date, assessedAt) =>
              _context(date, assessedAt, 'revision'),
          clock: now.call,
        ),
        optimizer: QualifiedMogaOptimizer(populationSize: 2, generations: 0),
      );
      await workflow.optimize(setup.draft);
      expect(provider.calls, 4);

      now.value = at.add(const Duration(days: 2));
      final proposal = await workflow.reassessExtension(
        acceptedDraft: setup.draft,
        reservationId: setup.reservation.id,
        kind: ReservationExtensionKind.actual,
        reportedTiming: ReservationTimingSnapshot(
          appointmentTime: ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 12, 10, 4),
            suppliedAs: AppointmentTimeInputKind.duration,
            suppliedDurationSeconds: 3600,
          ),
        ),
        reportedAt: now.value,
        extensionRevisionId: 'revision-stale-refresh',
      );
      expect(provider.calls, 8);
      expect(proposal.optimization.preparedRouteCount, 4);
      expect(proposal.optimization.feasibility, MogaFeasibility.feasible);
      expect(
        proposal.canApplyTo(
          proposal.reportedArrangementDraftSnapshot,
          touristApproved: true,
        ),
        isTrue,
      );
    },
  );

  test(
    'failed extension refresh leaves required route explicitly unknown',
    () async {
      final now = _Clock(at);
      final provider = _Provider(now);
      final setup = await _setup(at, tripDate, provider);
      final workflow = QualifiedMogaWorkflowService(
        assessmentPreparer: setup.preparer,
        extensionRouteRefresher: QualifiedMogaExtensionRouteRefresher(
          routeMatrixBuilder: setup.builder,
          routeContextFor: (date, assessedAt) =>
              _context(date, assessedAt, 'revision'),
          clock: now.call,
        ),
        optimizer: QualifiedMogaOptimizer(populationSize: 2, generations: 0),
      );
      await workflow.optimize(setup.draft);
      provider.fail = true;
      now.value = at.add(const Duration(days: 2));

      final proposal = await workflow.reassessExtension(
        acceptedDraft: setup.draft,
        reservationId: setup.reservation.id,
        kind: ReservationExtensionKind.actual,
        reportedTiming: ReservationTimingSnapshot(
          appointmentTime: ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 12, 10, 4),
            suppliedAs: AppointmentTimeInputKind.duration,
            suppliedDurationSeconds: 3600,
          ),
        ),
        reportedAt: now.value,
        extensionRevisionId: 'revision-provider-failure',
      );

      expect(provider.calls, 8);
      expect(proposal.optimization.feasibility, MogaFeasibility.indeterminate);
      expect(
        proposal.optimization.reviewableIndeterminateCandidate?.constraints.any(
          (item) =>
              item.identity == 'protected-required-route' &&
              item.status == MogaConstraintStatus.unknown,
        ),
        isTrue,
      );
      expect(
        setup.draft.preBookedReservations.single.extensionHistory,
        isEmpty,
      );
      expect(
        proposal
            .reportedArrangementDraftSnapshot
            .preBookedReservations
            .single
            .extensionHistory,
        hasLength(1),
      );
    },
  );
}

Future<_Setup> _setup(
  DateTime at,
  DateTime tripDate,
  _Provider provider,
) async {
  final origin = OptimizerRouteEndpoint(
    identity: 'trip-origin:draft-extension-refresh',
    kind: OptimizerEndpointKind.suppliedDailyOrigin,
    coordinates: const TravelCoordinate(7, 125),
  );
  final destination = OptimizerRouteEndpoint(
    identity: '123e4567-e89b-42d3-a456-426614174000',
    kind: OptimizerEndpointKind.destination,
    coordinates: const TravelCoordinate(7.1, 125.1),
    destinationUuid: '123e4567-e89b-42d3-a456-426614174000',
  );
  final commitment = OptimizerRouteEndpoint(
    identity: 'arrangement-r',
    kind: OptimizerEndpointKind.commitment,
    coordinates: const TravelCoordinate(7.2, 125.2),
  );
  final reservation = PreBookedReservation(
    id: 'arrangement-r',
    type: PreBookedReservationType.activity,
    nameSnapshot: 'Synthetic appointment',
    appointmentTime: ReservationAppointmentTime(
      startsAt: DateTime.utc(2026, 12, 10, 4),
      suppliedAs: AppointmentTimeInputKind.duration,
      suppliedDurationSeconds: 1800,
    ),
  );
  final snapshot = DestinationDisplaySnapshot(
    id: '123e4567-e89b-42d3-a456-426614174000',
    name: 'Synthetic destination',
    location: 'Synthetic location',
    category: 'Synthetic',
    categoryId: null,
    latitude: 7.1,
    longitude: 125.1,
    visitDurationMinutes: 30,
    entrancePrice: PriceInfo.fromRaw(null),
    recordSource: DestinationRecordSource.database,
    isActive: true,
    isVerified: true,
    hasUsableCoordinates: true,
    hasUsableVisitDuration: true,
  );
  final draft = ItineraryDraft(
    id: 'draft-extension-refresh',
    method: PlanningMethod.manualSelection,
    stage: DraftStage.readyForOptimization,
    createdAt: at,
    updatedAt: at,
    trip: TripConfiguration(
      startDate: tripDate,
      durationDays: 1,
      availableHoursPerDay: 8,
      origin: const TripOrigin(latitude: 7, longitude: 125),
      travelMode: PreferredTravelMode.car,
    ),
    stops: [
      DraftStop(
        destinationId: '123e4567-e89b-42d3-a456-426614174000',
        destination: snapshot,
        selectionOrder: 0,
        assignedDay: 1,
        provenance: {const StopProvenance.manual()},
      ),
    ],
    preBookedReservations: [reservation],
  );
  final builder = PreparedRouteMatrixBuilder(provider: provider);
  final endpoints = {'123e4567-e89b-42d3-a456-426614174000': destination};
  final legs = [
    RequiredDirectedRouteLeg(
      from: origin,
      to: destination,
      itineraryDate: tripDate,
    ),
    RequiredDirectedRouteLeg(
      from: origin,
      to: commitment,
      itineraryDate: tripDate,
    ),
    RequiredDirectedRouteLeg(
      from: destination,
      to: commitment,
      itineraryDate: tripDate,
    ),
    RequiredDirectedRouteLeg(
      from: commitment,
      to: destination,
      itineraryDate: tripDate,
    ),
  ];
  final matrix = await builder.prepare(
    requiredLegs: legs,
    context: _context(tripDate, at, 'initial'),
    assessedAt: at,
  );
  final input = PreparedMogaOptimizationInput.fromDraft(
    draft: draft,
    routeMatrix: matrix,
    destinationEndpoints: endpoints,
    commitmentEndpoints: [commitment],
    visitDurationEvidence: {
      '123e4567-e89b-42d3-a456-426614174000':
          CarsCandidateVisitDurationEvidence(
            candidateDestinationIdentifier:
                '123e4567-e89b-42d3-a456-426614174000',
            duration: 30,
            durationUnit: CarsTimeDurationUnit.minutes,
            sourceReference: 'synthetic qualified visit evidence',
            availability: CarsTimeEvidenceAvailability.available,
            qualification: CarsTimeEvidenceQualification.verified,
            evidenceAt: at,
            retrievedAt: at,
            validUntil: at.add(const Duration(days: 4)),
          ),
    },
  );
  final schedule = QualifiedMogaScheduleInputs(
    assessedAt: at,
    dailyCapacityMinutes: const {1: 480},
    dailyStartMinute: const {1: 540},
    operatingHours: {
      1: {
        '123e4567-e89b-42d3-a456-426614174000': QualifiedOperatingHoursEvidence(
          destinationId: '123e4567-e89b-42d3-a456-426614174000',
          dayNumber: 1,
          itineraryDate: tripDate,
          status: OperatingHoursEvidenceStatus.notApplicable,
          intervals: const [],
          source: 'synthetic qualified hours',
          retrievedAt: at,
          freshUntil: at.add(const Duration(days: 4)),
        ),
      },
    },
    destinationEligibility: const {
      '123e4567-e89b-42d3-a456-426614174000': true,
    },
  );
  final context = ReservationAwareMogaContext(
    commitments: [
      ProtectedCommitmentPlacement(
        reservation: reservation,
        endpointIdentity: commitment.identity,
        dayNumber: 1,
      ),
    ],
  );
  return _Setup(
    draft,
    reservation,
    builder,
    _FixedPreparer(
      PreparedQualifiedMogaAssessment(
        input: input,
        scheduleInputs: schedule,
        reservationContext: context,
      ),
    ),
  );
}

PreparedRouteContext _context(DateTime date, DateTime assessedAt, String id) =>
    PreparedRouteContext(
      assessmentContextId: id,
      itineraryDate: date,
      mode: PreferredTravelMode.car,
      expectedProviderIdentifier: 'synthetic-route-provider',
      expectedProviderEndpoint: Uri.parse('https://routes.example/api'),
      expectedRoutingProfile: 'car-profile',
      freshnessPolicy: const _FreshnessPolicy(),
    );

class _FreshnessPolicy implements CarsRouteFreshnessQualificationPolicy {
  const _FreshnessPolicy();
  @override
  String get policyId => 'synthetic-current-policy';
  @override
  bool qualifies(TravelRouteEstimate estimate, DateTime assessedAt) =>
      estimate.freshUntil?.isBefore(assessedAt) != true;
}

class _Clock {
  DateTime value;
  _Clock(this.value);
  DateTime call() => value;
}

class _Provider implements TravelRoutingProvider {
  final _Clock clock;
  int calls = 0;
  bool fail = false;
  _Provider(this.clock);
  @override
  bool supports(PreferredTravelMode mode) => mode == PreferredTravelMode.car;
  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    calls++;
    final endpoint = Uri.parse('https://routes.example/api/route');
    if (fail) {
      return TravelRouteResult(
        status: TravelRouteResultStatus.noRoute,
        message: 'Synthetic provider failure for refresh test.',
        request: request,
        providerIdentifier: 'synthetic-route-provider',
        endpoint: endpoint,
        routingProfile: 'car-profile',
      );
    }
    return TravelRouteResult(
      status: TravelRouteResultStatus.available,
      request: request,
      providerIdentifier: 'synthetic-route-provider',
      endpoint: endpoint,
      routingProfile: 'car-profile',
      estimate: TravelRouteEstimate(
        mode: request.mode,
        routeDistanceKm: 2,
        durationMinutes: 10,
        source: 'explicit synthetic test route',
        retrievedAt: clock.value,
        freshUntil: clock.value.add(const Duration(days: 1)),
        providerIdentifier: 'synthetic-route-provider',
        endpoint: endpoint,
        routingProfile: 'car-profile',
        candidateDestinationIdentifier: request.candidateDestinationIdentifier,
        itineraryDate: request.itineraryDate,
        requestedFrom: request.from,
        requestedTo: request.to,
      ),
    );
  }
}

class _FixedPreparer implements QualifiedMogaAssessmentPreparer {
  final PreparedQualifiedMogaAssessment assessment;
  _FixedPreparer(this.assessment);
  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async =>
      assessment;
}

class _Setup {
  final ItineraryDraft draft;
  final PreBookedReservation reservation;
  final PreparedRouteMatrixBuilder builder;
  final _FixedPreparer preparer;
  const _Setup(this.draft, this.reservation, this.builder, this.preparer);
}

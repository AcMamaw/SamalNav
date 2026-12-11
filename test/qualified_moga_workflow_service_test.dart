import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/qualified_moga_workflow_service.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/price_info.dart';

void main() {
  group('QualifiedMogaWorkflowService', () {
    final now = DateTime.utc(2026, 12, 9, 4);

    for (final method in PlanningMethod.values) {
      test('uses the shared qualified boundary for $method', () async {
        final draft = ItineraryDraft(
          id: 'draft-${method.name}',
          method: method,
          stage: method == PlanningMethod.systemGenerated
              ? DraftStage.recommendationReview
              : DraftStage.draftReview,
          createdAt: now,
          updatedAt: now,
          trip: TripConfiguration(
            startDate: now,
            durationDays: 1,
            availableHoursPerDay: 8,
          ),
          stops: const [],
          selectedCircuits: method == PlanningMethod.circuitBased
              ? const [CircuitReference(id: 'circuit-a', name: 'Circuit A')]
              : const [],
          carsRunReference: method == PlanningMethod.systemGenerated
              ? const CarsRunReference('cars-run-1')
              : null,
        );
        final preparer = _SyntheticPreparer(now);
        final service = QualifiedMogaWorkflowService(
          assessmentPreparer: preparer,
          optimizer: QualifiedMogaOptimizer(
            populationSize: 2,
            generations: 0,
            randomSeed: 7,
          ),
        );

        final result = await service.optimize(draft);

        expect(preparer.calls, 1);
        expect(preparer.lastDraftId, draft.id);
        expect(result.itineraryDraftId, draft.id);
        expect(result.planningMethod, method);
        expect(result.selectedDestinationIds, isEmpty);
        expect(result.feasibility, isNot(MogaFeasibility.feasible));
      });

      test(
        'executes qualified optimization with a selected visit for $method',
        () async {
          final draft = _selectedDraft(method, now);
          final service = QualifiedMogaWorkflowService(
            assessmentPreparer: _FeasiblePreparer(now),
            optimizer: QualifiedMogaOptimizer(
              populationSize: 3,
              generations: 1,
              randomSeed: 7,
            ),
          );

          final result = await service.optimize(draft);

          expect(result.feasibility, MogaFeasibility.feasible);
          expect(result.planningMethod, method);
          expect(result.selectedDestinationIds, [
            '11111111-1111-4111-8111-111111111111',
          ]);
          expect(result.selectedFeasibleCandidate?.objectives.values, [1, 10]);
          expect(result.selectedFeasibleCandidate?.destinationIdsByDay, {
            1: ['11111111-1111-4111-8111-111111111111'],
          });
        },
      );
    }

    test('unavailable evidence fails explicitly without fallback', () async {
      final draft = ItineraryDraft.newManual(
        trip: TripConfiguration(durationDays: 1, availableHoursPerDay: 8),
        now: now,
      );
      final service = QualifiedMogaWorkflowService(
        assessmentPreparer: const UnavailableQualifiedMogaAssessmentPreparer(),
      );

      await expectLater(
        service.optimize(draft),
        throwsA(
          isA<QualifiedMogaWorkflowException>().having(
            (error) => error.message,
            'message',
            contains('not configured'),
          ),
        ),
      );
      expect(draft.optimizationResult, isNull);
    });

    test(
      'explicitly completed visits enter the protected result history',
      () async {
        const destinationId = '11111111-1111-4111-8111-111111111111';
        final base = _selectedDraft(PlanningMethod.manualSelection, now);
        final completed = TouristCompletedStop(
          destinationId: destinationId,
          assignedDay: 1,
          actualStartedAt: DateTime.utc(2026, 12, 10, 1, 20),
          actualCompletedAt: DateTime.utc(2026, 12, 10, 1, 45),
          sourceReference: 'tourist-reported completion',
        );
        final reassessmentDraft = ItineraryDraft(
          id: base.id,
          method: base.method,
          stage: base.stage,
          createdAt: base.createdAt,
          updatedAt: base.updatedAt,
          trip: base.trip,
          stops: [
            DraftStop(
              destinationId: destinationId,
              destination: base.stops.single.destination,
              selectionOrder: 0,
              assignedDay: 1,
              provenance: base.stops.single.provenance,
              isIncluded: false,
            ),
          ],
          completedStops: [completed],
        );
        final result = await QualifiedMogaWorkflowService(
          assessmentPreparer: _SyntheticPreparer(now),
          optimizer: QualifiedMogaOptimizer(
            populationSize: 2,
            generations: 0,
            randomSeed: 7,
          ),
        ).optimize(reassessmentDraft);

        expect(result.selectedDestinationIds, isNot(contains(destinationId)));
        expect(result.preservedCompletedStops, hasLength(1));
        expect(
          result.preservedCompletedStops.single.destinationId,
          destinationId,
        );
        expect(
          result.preservedCompletedStops.single.actualCompletedAt,
          completed.actualCompletedAt,
        );
        expect(
          result.preservedCompletedStops.single.sourceReference,
          'tourist-reported completion',
        );
      },
    );

    test('rejects prepared evidence belonging to another method', () async {
      final draft = ItineraryDraft.newManual(
        trip: TripConfiguration(durationDays: 1, availableHoursPerDay: 8),
        now: now,
      );
      final other = ItineraryDraft(
        id: draft.id,
        method: PlanningMethod.circuitBased,
        stage: DraftStage.draftReview,
        createdAt: now,
        updatedAt: now,
        trip: draft.trip,
        stops: const [],
        selectedCircuits: const [
          CircuitReference(id: 'circuit-a', name: 'Circuit A'),
        ],
      );

      await expectLater(
        QualifiedMogaWorkflowService(
          assessmentPreparer: _SyntheticPreparer(now, preparedDraft: other),
        ).optimize(draft),
        throwsA(isA<QualifiedMogaWorkflowException>()),
      );
    });
  });
}

ItineraryDraft _selectedDraft(PlanningMethod method, DateTime now) {
  const destinationId = '11111111-1111-4111-8111-111111111111';
  final snapshot = DestinationDisplaySnapshot(
    id: destinationId,
    name: 'Synthetic selected destination',
    location: 'Synthetic location',
    category: 'Synthetic category',
    categoryId: null,
    latitude: 7.1,
    longitude: 125.1,
    visitDurationMinutes: 10,
    entrancePrice: PriceInfo.fromRaw(null),
    recordSource: DestinationRecordSource.database,
    isActive: true,
    isVerified: true,
    hasUsableCoordinates: true,
    hasUsableVisitDuration: true,
  );
  return ItineraryDraft(
    id: 'qualified-${method.name}',
    method: method,
    stage: method == PlanningMethod.systemGenerated
        ? DraftStage.recommendationReview
        : DraftStage.draftReview,
    createdAt: now,
    updatedAt: now,
    trip: TripConfiguration(
      startDate: DateTime.utc(now.year, now.month, now.day + 2),
      durationDays: 1,
      availableHoursPerDay: 8,
      origin: const TripOrigin(latitude: 7, longitude: 125),
      travelMode: PreferredTravelMode.car,
    ),
    stops: [
      DraftStop(
        destinationId: destinationId,
        destination: snapshot,
        selectionOrder: 0,
        assignedDay: 1,
        provenance: {
          switch (method) {
            PlanningMethod.manualSelection => const StopProvenance.manual(),
            PlanningMethod.circuitBased => const StopProvenance(
              kind: StopProvenanceKind.circuit,
              sourceId: 'circuit-synthetic',
              sourceName: 'Synthetic circuit',
            ),
            PlanningMethod.systemGenerated => const StopProvenance(
              kind: StopProvenanceKind.carsRecommendation,
              sourceId: 'cars-run-synthetic',
            ),
          },
        },
      ),
    ],
    selectedCircuits: method == PlanningMethod.circuitBased
        ? const [
            CircuitReference(
              id: 'circuit-synthetic',
              name: 'Synthetic circuit',
            ),
          ]
        : const [],
    carsRunReference: method == PlanningMethod.systemGenerated
        ? const CarsRunReference('cars-run-synthetic')
        : null,
  );
}

class _SyntheticPreparer implements QualifiedMogaAssessmentPreparer {
  final DateTime now;
  final ItineraryDraft? preparedDraft;
  int calls = 0;
  String? lastDraftId;

  _SyntheticPreparer(this.now, {this.preparedDraft});

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async {
    calls++;
    lastDraftId = draft.id;
    final source = preparedDraft ?? draft;
    final matrix = PreparedRouteMatrix(
      entries: const {},
      assessmentContextId: 'synthetic-${source.id}',
      assessedAt: now,
    );
    return PreparedQualifiedMogaAssessment(
      input: PreparedMogaOptimizationInput.fromDraft(
        draft: source,
        routeMatrix: matrix,
        destinationEndpoints: {
          for (final completed in source.completedStops)
            completed.destinationId: OptimizerRouteEndpoint(
              identity: completed.destinationId,
              kind: OptimizerEndpointKind.destination,
              coordinates: TravelCoordinate(
                source.stops
                    .singleWhere(
                      (stop) => stop.destinationId == completed.destinationId,
                    )
                    .destination
                    .latitude,
                source.stops
                    .singleWhere(
                      (stop) => stop.destinationId == completed.destinationId,
                    )
                    .destination
                    .longitude,
              ),
              destinationUuid: completed.destinationId,
            ),
        },
      ),
      scheduleInputs: QualifiedMogaScheduleInputs(
        assessedAt: now,
        dailyCapacityMinutes: const {1: 480},
        destinationEligibility: const {},
      ),
    );
  }
}

class _FeasiblePreparer implements QualifiedMogaAssessmentPreparer {
  final DateTime now;
  const _FeasiblePreparer(this.now);

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async {
    final tripDate = draft.trip.startDate!;
    final origin = OptimizerRouteEndpoint(
      identity: 'trip-origin:${draft.id}',
      kind: OptimizerEndpointKind.tripOrigin,
      coordinates: const TravelCoordinate(7, 125),
    );
    final id = draft.stops.single.destinationId;
    final destination = OptimizerRouteEndpoint(
      identity: id,
      kind: OptimizerEndpointKind.destination,
      coordinates: const TravelCoordinate(7.1, 125.1),
      destinationUuid: id,
    );
    final key = DirectedRouteKey(
      origin.identity,
      destination.identity,
      itineraryDate: tripDate,
      mode: PreferredTravelMode.car,
    );
    final matrix = PreparedRouteMatrix(
      entries: {
        key: PreparedRouteEvidence(
          key: key,
          from: origin,
          to: destination,
          status: PreparedRouteStatus.qualified,
          distanceKm: 1,
          durationMinutes: 10,
          providerIdentifier: 'synthetic-provider',
          providerEndpoint: Uri.parse('https://routes.example/api'),
          routingProfile: 'synthetic-car',
          mode: PreferredTravelMode.car,
          itineraryDate: tripDate,
          assessedAt: now,
          retrievedAt: now,
          qualificationPolicyId: 'synthetic-policy',
          source: 'synthetic qualified route fixture',
          reason: 'Independent synthetic fixture.',
        ),
      },
      assessmentContextId: 'synthetic-${draft.id}',
      assessedAt: now,
    );
    final input = PreparedMogaOptimizationInput.fromDraft(
      draft: draft,
      routeMatrix: matrix,
      destinationEndpoints: {id: destination},
      visitDurationEvidence: {
        id: CarsCandidateVisitDurationEvidence(
          candidateDestinationIdentifier: id,
          duration: 10,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'synthetic qualified visit duration',
          availability: CarsTimeEvidenceAvailability.available,
          qualification: CarsTimeEvidenceQualification.verified,
          evidenceAt: now,
          retrievedAt: now,
          validUntil: now.add(const Duration(days: 1)),
        ),
      },
    );
    return PreparedQualifiedMogaAssessment(
      input: input,
      scheduleInputs: QualifiedMogaScheduleInputs(
        assessedAt: now,
        dailyCapacityMinutes: const {1: 480},
        dailyStartMinute: const {1: 540},
        operatingHours: {
          1: {
            id: QualifiedOperatingHoursEvidence(
              destinationId: id,
              dayNumber: 1,
              itineraryDate: tripDate,
              status: OperatingHoursEvidenceStatus.notApplicable,
              intervals: const [],
              source: 'synthetic operating-hours evidence',
              retrievedAt: now,
              freshUntil: now.add(const Duration(days: 1)),
            ),
          },
        },
        destinationEligibility: {id: true},
      ),
    );
  }
}

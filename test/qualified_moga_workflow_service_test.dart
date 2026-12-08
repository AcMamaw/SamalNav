import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/qualified_moga_workflow_service.dart';
import 'package:samal_nav/models/itinerary_draft.dart';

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
        destinationEndpoints: const {},
      ),
      scheduleInputs: QualifiedMogaScheduleInputs(
        assessedAt: now,
        dailyCapacityMinutes: const {1: 480},
        destinationEligibility: const {},
      ),
    );
  }
}

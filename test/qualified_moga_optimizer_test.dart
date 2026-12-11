import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_rating_budget_time_recommendation_adapter.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';

void main() {
  final assessedAt = DateTime.utc(2026, 12, 8, 4);
  final day1 = DateTime.utc(2026, 12, 10);

  group('qualified MO-GA objective and schedule evaluation', () {
    test(
      'evaluates six directed orders, exact Pareto front, and time-first choice',
      () {
        final fixture = _fixture(assessedAt: assessedAt, dates: [day1]);
        final optimizer = QualifiedMogaOptimizer(
          populationSize: 6,
          generations: 0,
        );
        const orders = <List<String>>[
          ['A', 'B', 'C'],
          ['A', 'C', 'B'],
          ['B', 'A', 'C'],
          ['B', 'C', 'A'],
          ['C', 'A', 'B'],
          ['C', 'B', 'A'],
        ];
        const expected = <(double, double, double)>[
          (9, 45, 180),
          (14, 80, 215),
          (17, 100, 235),
          (14, 85, 220),
          (14, 80, 215),
          (12, 60, 195),
        ];
        final evaluated = <QualifiedMogaCandidate>[];
        for (var i = 0; i < orders.length; i++) {
          final candidate = optimizer.evaluateCandidate(
            input: fixture.input,
            scheduleInputs: fixture.scheduleInputs,
            destinationIdsByDay: {1: orders[i]},
          );
          evaluated.add(candidate);
          expect(candidate.feasibility, MogaFeasibility.feasible);
          expect(candidate.objectives.totalDistanceKm, expected[i].$1);
          expect(candidate.objectives.totalTravelMinutes, expected[i].$2);
          expect(candidate.objectives.workloadVarianceApplicable, isFalse);
          expect(candidate.objectives.values, [expected[i].$1, expected[i].$2]);
          expect(
            candidate.days.single.scheduledWorkloadMinutes,
            expected[i].$3,
          );
          expect(candidate.days.single.routeLegs, hasLength(3));
        }
        expect(
          QualifiedMogaOptimizer.firstNonDominatedFront(
            evaluated,
          ).map((candidate) => candidate.stableIdentity),
          ['1:A,B,C'],
        );
        expect(
          QualifiedMogaOptimizer.selectFinalFeasible(evaluated)?.stableIdentity,
          '1:A,B,C',
        );
      },
    );

    test(
      'feasibility takes precedence over shorter but over-capacity route',
      () {
        final fixture = _fixture(assessedAt: assessedAt, dates: [day1]);
        final optimizer = QualifiedMogaOptimizer();
        final within = optimizer.evaluateCandidate(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        final tightInputs = _scheduleInputs(
          assessedAt: fixture.input.routeMatrix.assessedAt,
          date: day1,
          ids: ['A', 'B', 'C'],
          capacity: 30,
          eligibility: const {'A': true, 'B': true, 'C': true},
        );
        final over = optimizer.evaluateCandidate(
          input: fixture.input,
          scheduleInputs: tightInputs,
          destinationIdsByDay: const {
            1: ['A', 'B', 'C'],
          },
        );
        expect(within.feasibility, MogaFeasibility.feasible);
        expect(over.objectives.totalTravelMinutes, 45);
        expect(over.feasibility, MogaFeasibility.infeasible);
        final result = optimizer.optimize(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
        );
        expect(
          result.selectedFeasibleCandidate?.feasibility,
          MogaFeasibility.feasible,
        );
      },
    );

    test(
      'explicit daily origins produce complete multi-day objective vector',
      () {
        final dates = [day1, day1.add(const Duration(days: 1))];
        final fixture = _fixture(
          assessedAt: assessedAt,
          dates: dates,
          ids: const ['A', 'B', 'C'],
          dayAssignments: const {
            1: ['A', 'B'],
            2: ['C'],
          },
          routeValues: const {
            'O1->A': (4, 20),
            'A->B': (8, 40),
            'O2->C': (18, 90),
          },
          visitMinutes: const {'A': 120, 'B': 120, 'C': 270},
          dailyCapacity: 480,
        );
        final candidate = QualifiedMogaOptimizer().evaluateCandidate(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A', 'B'],
            2: ['C'],
          },
        );
        expect(candidate.feasibility, MogaFeasibility.feasible);
        expect(candidate.objectives.values, [30, 150, 0.00390625]);
        expect(candidate.days.map((day) => day.scheduledWorkloadMinutes), [
          300,
          360,
        ]);
        expect(candidate.days.map((day) => day.utilization), [0.625, 0.75]);

        final missingContinuity = PreparedMogaOptimizationInput(
          itineraryDraftId: fixture.input.itineraryDraftId,
          planningMethod: fixture.input.planningMethod,
          selectedDestinationUuids: fixture.input.selectedDestinationUuids,
          destinationEndpoints: fixture.input.destinationEndpoints,
          tripConfiguration: fixture.input.tripConfiguration,
          assignedDays: [
            fixture.input.assignedDays.first,
            PreparedOptimizerDay(
              dayNumber: 2,
              itineraryDate: dates[1],
              destinationIds: const ['C'],
              suppliedOrigin: null,
            ),
          ],
          suppliedOrigins: fixture.input.suppliedOrigins,
          travelMode: fixture.input.travelMode,
          routeMatrix: fixture.input.routeMatrix,
          visitDurationEvidence: fixture.input.visitDurationEvidence,
          mandatoryCostEvidence: fixture.input.mandatoryCostEvidence,
          preBookedSnapshots: fixture.input.preBookedSnapshots,
          requiredTransfers: fixture.input.requiredTransfers,
          assessmentContextId: fixture.input.assessmentContextId,
          diagnostics: fixture.input.diagnostics,
        );
        final unresolved = QualifiedMogaOptimizer().evaluateCandidate(
          input: missingContinuity,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A', 'B'],
            2: ['C'],
          },
        );
        expect(unresolved.feasibility, MogaFeasibility.indeterminate);
      },
    );

    test('omits workload variance when fixed day assignments cannot vary', () {
      final dates = [
        day1,
        day1.add(const Duration(days: 1)),
        day1.add(const Duration(days: 2)),
      ];
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: dates,
        ids: const ['A', 'B'],
        dayAssignments: const {
          1: ['A'],
          2: ['B'],
          3: [],
        },
        routeValues: const {'O1->A': (4, 20), 'O2->B': (6, 30)},
        visitMinutes: const {'A': 60, 'B': 120},
        dailyCapacity: 480,
      );
      final optimizer = QualifiedMogaOptimizer(
        populationSize: 8,
        generations: 2,
        randomSeed: 902,
      );

      final candidate = optimizer.evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
        destinationIdsByDay: const {
          1: ['A'],
          2: ['B'],
          3: [],
        },
      );
      expect(candidate.feasibility, MogaFeasibility.feasible);
      expect(candidate.objectives.workloadVarianceApplicable, isFalse);
      expect(candidate.objectives.dailyWorkloadUtilizationVariance, isNull);
      expect(candidate.objectives.values, [10, 50]);
      expect(candidate.days.map((day) => day.scheduledWorkloadMinutes), [
        80,
        150,
        0,
      ]);

      final result = optimizer.optimize(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
      );
      expect(
        result.evaluatedCandidates.every(
          (item) =>
              !item.objectives.workloadVarianceApplicable &&
              item.objectives.values?.length == 2,
        ),
        isTrue,
      );
    });

    test('missing route and missing eligibility remain Indeterminate', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        omitRoute: 'O1->A',
      );
      final result = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
        destinationIdsByDay: const {
          1: ['A'],
        },
      );
      expect(result.feasibility, MogaFeasibility.indeterminate);
      expect(result.objectives.totalDistanceKm, isNull);
      expect(result.objectives.totalTravelMinutes, isNull);
      expect(
        result.constraints.any((c) => c.status == MogaConstraintStatus.unknown),
        isTrue,
      );
    });

    test(
      'does not add a return leg or require clock times when hours do not apply',
      () {
        final fixture = _fixture(
          assessedAt: assessedAt,
          dates: [day1],
          ids: ['A'],
        );
        final candidate = QualifiedMogaOptimizer().evaluateCandidate(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        expect(candidate.days.single.routeLegs, hasLength(1));
        expect(candidate.objectives.totalDistanceKm, 4);
        expect(candidate.objectives.totalTravelMinutes, 20);
        expect(candidate.days.single.scheduledWorkloadMinutes, 80);
        expect(candidate.feasibility, MogaFeasibility.feasible);
      },
    );

    test('uses earliest opening fit and counts only required waiting', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        ids: ['A'],
        routeValues: const {'O->A': (4, 20)},
        visitMinutes: const {'A': 60},
        startMinute: 9 * 60,
        operatingIntervals: const {
          'A': [
            QualifiedOperatingInterval(opensAtMinute: 600, closesAtMinute: 720),
          ],
        },
      );
      final candidate = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
        destinationIdsByDay: const {
          1: ['A'],
        },
      );
      final stop = candidate.days.single.stops.single;
      expect(stop.arrivalMinute, 560);
      expect(stop.visitStartMinute, 600);
      expect(stop.visitEndMinute, 660);
      expect(stop.requiredWaitingMinutes, 40);
      expect(candidate.days.single.scheduledWorkloadMinutes, 120);
      expect(candidate.feasibility, MogaFeasibility.feasible);
    });

    test(
      'missing operating hours or missing clock time remains Indeterminate',
      () {
        final fixture = _fixture(
          assessedAt: assessedAt,
          dates: [day1],
          ids: ['A'],
          operatingIntervals: const {
            'A': [
              QualifiedOperatingInterval(
                opensAtMinute: 600,
                closesAtMinute: 720,
              ),
            ],
          },
        );
        final noHours = QualifiedMogaScheduleInputs(
          assessedAt: assessedAt,
          dailyCapacityMinutes: const {1: 240},
          destinationEligibility: const {'A': true},
        );
        final noHoursCandidate = QualifiedMogaOptimizer().evaluateCandidate(
          input: fixture.input,
          scheduleInputs: noHours,
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        expect(noHoursCandidate.feasibility, MogaFeasibility.indeterminate);

        final noClockCandidate = QualifiedMogaOptimizer().evaluateCandidate(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        expect(noClockCandidate.feasibility, MogaFeasibility.indeterminate);
        expect(noClockCandidate.days.single.stops.single.arrivalMinute, isNull);
      },
    );

    test('does not fabricate a clock schedule across midnight', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        ids: ['A'],
        routeValues: const {'O->A': (4, 20)},
        visitMinutes: const {'A': 60},
        startMinute: 1430,
      );
      final candidate = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
        destinationIdsByDay: const {
          1: ['A'],
        },
      );
      expect(candidate.feasibility, MogaFeasibility.indeterminate);
      expect(candidate.days.single.stops.single.arrivalMinute, isNull);
      expect(
        candidate.constraints.any(
          (diagnostic) =>
              diagnostic.identity == 'unsupported-cross-day-schedule',
        ),
        isTrue,
      );
    });

    test('a visit that cannot fit before close is Infeasible', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        ids: ['A'],
        routeValues: const {'O->A': (4, 20)},
        visitMinutes: const {'A': 60},
        startMinute: 9 * 60,
        operatingIntervals: const {
          'A': [
            QualifiedOperatingInterval(opensAtMinute: 570, closesAtMinute: 620),
          ],
        },
      );
      final candidate = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
        destinationIdsByDay: const {
          1: ['A'],
        },
      );
      expect(candidate.feasibility, MogaFeasibility.infeasible);
      expect(
        candidate.constraints.any(
          (c) =>
              c.identity == 'operating-hours-fit' &&
              c.status == MogaConstraintStatus.violated,
        ),
        isTrue,
      );
    });

    test('three-day workload variance includes empty days', () {
      final dates = [
        day1,
        day1.add(const Duration(days: 1)),
        day1.add(const Duration(days: 2)),
      ];
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: dates,
        ids: ['A', 'B'],
        routeValues: const {
          'O1->A': (1, 20),
          'A->B': (1, 20),
          'O1->B': (1, 20),
          'B->A': (1, 20),
        },
        visitMinutes: const {'A': 30, 'B': 30},
        dayAssignments: const {
          1: ['A', 'B'],
          2: [],
          3: [],
        },
        dailyCapacity: 480,
      );
      final candidate = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: fixture.scheduleInputs,
        destinationIdsByDay: const {
          1: ['A', 'B'],
          2: [],
          3: [],
        },
      );
      expect(candidate.objectives.workloadVarianceApplicable, isTrue);
      expect(candidate.days, hasLength(3));
      expect(candidate.days[1].scheduledWorkloadMinutes, 0);
      expect(candidate.days[2].scheduledWorkloadMinutes, 0);
      expect(candidate.feasibility, MogaFeasibility.feasible);
      expect(
        candidate.objectives.dailyWorkloadUtilizationVariance,
        closeTo(0.009645061728395062, 1e-12),
      );
    });

    test(
      'independent workload fixture uses population variance over all days',
      () {
        final dates = [
          day1,
          day1.add(const Duration(days: 1)),
          day1.add(const Duration(days: 2)),
        ];
        final fixture = _fixture(
          assessedAt: assessedAt,
          dates: dates,
          ids: ['A', 'B', 'C', 'D'],
          dayAssignments: const {
            1: ['A', 'B'],
            2: ['C'],
            3: ['D'],
          },
          routeValues: const {
            'O1->A': (1, 20),
            'A->B': (1, 20),
            'O1->B': (1, 25),
            'B->A': (1, 20),
            'O2->C': (1, 60),
            'O3->D': (1, 60),
          },
          visitMinutes: const {'A': 160, 'B': 160, 'C': 180, 'D': 240},
          dailyCapacity: 480,
        );
        final candidate = QualifiedMogaOptimizer().evaluateCandidate(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A', 'B'],
            2: ['C'],
            3: ['D'],
          },
        );
        expect(candidate.days.map((day) => day.scheduledWorkloadMinutes), [
          360,
          240,
          300,
        ]);
        expect(candidate.days.map((day) => day.utilization), [
          0.75,
          0.5,
          0.625,
        ]);
        expect(
          candidate.objectives.dailyWorkloadUtilizationVariance,
          closeTo(0.010416666666666666, 1e-12),
        );
        expect(
          candidate.days.every(
            (day) =>
                day.stops.every((stop) => stop.requiredWaitingMinutes == 0),
          ),
          isTrue,
        );

        final balancedFixture = _fixture(
          assessedAt: assessedAt,
          dates: dates,
          ids: ['A', 'B', 'C', 'D'],
          dayAssignments: const {
            1: ['A', 'B'],
            2: ['C'],
            3: ['D'],
          },
          routeValues: const {
            'O1->A': (1, 30),
            'A->B': (1, 30),
            'O1->B': (1, 35),
            'B->A': (1, 30),
            'O2->C': (1, 60),
            'O3->D': (1, 60),
          },
          visitMinutes: const {'A': 120, 'B': 120, 'C': 240, 'D': 240},
          dailyCapacity: 480,
        );
        final balanced = QualifiedMogaOptimizer().evaluateCandidate(
          input: balancedFixture.input,
          scheduleInputs: balancedFixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A', 'B'],
            2: ['C'],
            3: ['D'],
          },
        );
        expect(balanced.days.map((day) => day.scheduledWorkloadMinutes), [
          300,
          300,
          300,
        ]);
        expect(balanced.objectives.dailyWorkloadUtilizationVariance, 0);
        expect(
          balanced.days.every(
            (day) =>
                day.stops.every((stop) => stop.requiredWaitingMinutes == 0),
          ),
          isTrue,
        );
      },
    );

    test(
      'single-day workload equal to capacity is allowed without tolerance',
      () {
        final fixture = _fixture(
          assessedAt: assessedAt,
          dates: [day1],
          ids: ['A'],
          routeValues: const {'O->A': (1, 20)},
          visitMinutes: const {'A': 60},
        );
        final optimizer = QualifiedMogaOptimizer();
        final atLimit = optimizer.evaluateCandidate(
          input: fixture.input,
          scheduleInputs: _scheduleInputs(
            assessedAt: assessedAt,
            date: day1,
            ids: ['A'],
            capacity: 80,
            eligibility: const {'A': true},
          ),
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        final over = optimizer.evaluateCandidate(
          input: fixture.input,
          scheduleInputs: _scheduleInputs(
            assessedAt: assessedAt,
            date: day1,
            ids: ['A'],
            capacity: 79.999,
            eligibility: const {'A': true},
          ),
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        expect(atLimit.feasibility, MogaFeasibility.feasible);
        expect(over.feasibility, MogaFeasibility.infeasible);
      },
    );

    test('zero daily capacity is not replaced with a positive value', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        ids: ['A'],
        routeValues: const {'O->A': (0, 0)},
        visitMinutes: const {'A': 0},
      );
      final candidate = QualifiedMogaOptimizer().evaluateCandidate(
        input: fixture.input,
        scheduleInputs: _scheduleInputs(
          assessedAt: assessedAt,
          date: day1,
          ids: ['A'],
          capacity: 0,
          eligibility: const {'A': true},
        ),
        destinationIdsByDay: const {
          1: ['A'],
        },
      );
      expect(candidate.feasibility, MogaFeasibility.feasible);
      expect(candidate.days.single.availableCapacityMinutes, 0);
      expect(candidate.days.single.utilization, isNull);
    });

    test(
      'Pareto trade-off fixture keeps A and B, and final time-first choice is B',
      () {
        QualifiedMogaCandidate candidate(
          String id,
          double distance,
          double minutes,
        ) => QualifiedMogaCandidate(
          destinationIdsByDay: {
            1: [id],
          },
          objectives: MogaObjectiveVector(
            totalDistanceKm: distance,
            totalTravelMinutes: minutes,
            dailyWorkloadUtilizationVariance: null,
            workloadVarianceApplicable: false,
          ),
          feasibility: MogaFeasibility.feasible,
          days: const [],
          constraints: const [],
          paretoFront: null,
        );
        final a = candidate('A', 10, 35);
        final b = candidate('B', 13, 20);
        final c = candidate('C', 15, 40);
        expect(QualifiedMogaOptimizer.firstNonDominatedFront([a, b, c]), [
          a,
          b,
        ]);
        expect(
          QualifiedMogaOptimizer.selectFinalFeasible([a, b, c])?.stableIdentity,
          '1:B',
        );
      },
    );

    test(
      'missing maximum-budget cost evidence is not treated as free at zero cap',
      () {
        final fixture = _fixture(
          assessedAt: assessedAt,
          dates: [day1],
          ids: ['A'],
          budgetMaximum: 0,
        );
        final candidate = QualifiedMogaOptimizer().evaluateCandidate(
          input: fixture.input,
          scheduleInputs: fixture.scheduleInputs,
          destinationIdsByDay: const {
            1: ['A'],
          },
        );
        expect(candidate.feasibility, MogaFeasibility.indeterminate);
        expect(
          candidate.constraints.any(
            (c) =>
                c.identity == 'maximum-budget' &&
                c.status == MogaConstraintStatus.unknown,
          ),
          isTrue,
        );
      },
    );

    test('verified zero cost meets zero cap and positive cost exceeds it', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        ids: ['A'],
        budgetMaximum: 0,
      );
      final optimizer = QualifiedMogaOptimizer();
      QualifiedMogaCandidate evaluate(double amount) =>
          optimizer.evaluateCandidate(
            input: _withBudgetEvidence(
              fixture.input,
              id: 'A',
              now: assessedAt,
              amount: amount,
            ),
            scheduleInputs: fixture.scheduleInputs,
            destinationIdsByDay: const {
              1: ['A'],
            },
          );

      final zero = evaluate(0);
      expect(zero.feasibility, MogaFeasibility.feasible);
      expect(
        zero.constraints
            .firstWhere((c) => c.identity == 'maximum-budget')
            .status,
        MogaConstraintStatus.satisfied,
      );
      expect(zero.qualifiedMandatoryCostTotal, 0);
      expect(zero.mandatoryCostCurrency, 'PHP');
      expect(zero.effectiveMaximumBudget, 0);
      expect(
        zero.qualifiedMandatoryCostItems.single.source,
        'synthetic cost source',
      );

      final charge = evaluate(0.01);
      expect(charge.feasibility, MogaFeasibility.infeasible);
      expect(
        charge.constraints
            .firstWhere((c) => c.identity == 'maximum-budget')
            .status,
        MogaConstraintStatus.violated,
      );
    });

    test('Pre-Booked input stays behind the reservation-bearing guard', () {
      final fixture = _fixture(
        assessedAt: assessedAt,
        dates: [day1],
        ids: ['A'],
      );
      final guardedInput = PreparedMogaOptimizationInput(
        itineraryDraftId: fixture.input.itineraryDraftId,
        planningMethod: fixture.input.planningMethod,
        selectedDestinationUuids: fixture.input.selectedDestinationUuids,
        destinationEndpoints: fixture.input.destinationEndpoints,
        tripConfiguration: fixture.input.tripConfiguration,
        assignedDays: fixture.input.assignedDays,
        suppliedOrigins: fixture.input.suppliedOrigins,
        travelMode: fixture.input.travelMode,
        routeMatrix: fixture.input.routeMatrix,
        visitDurationEvidence: fixture.input.visitDurationEvidence,
        mandatoryCostEvidence: fixture.input.mandatoryCostEvidence,
        preBookedSnapshots: [
          PreBookedReservation(
            type: PreBookedReservationType.activity,
            nameSnapshot: 'External appointment',
          ),
        ],
        requiredTransfers: fixture.input.requiredTransfers,
        assessmentContextId: fixture.input.assessmentContextId,
        diagnostics: fixture.input.diagnostics,
      );
      final result = QualifiedMogaOptimizer().optimize(
        input: guardedInput,
        scheduleInputs: fixture.scheduleInputs,
      );
      expect(result.selectedFeasibleCandidate, isNull);
      expect(result.feasibility, MogaFeasibility.indeterminate);
      expect(result.selectedDestinationIds, ['A']);
      expect(result.preservedPreBookedSnapshots, hasLength(1));
      expect(
        result.reviewableIndeterminateCandidate!.constraints.any(
          (c) => c.explanation.contains('qualified protected-schedule path'),
        ),
        isTrue,
      );
    });

    test(
      'same seed produces the same candidate population and selected result',
      () {
        final fixture = _fixture(assessedAt: assessedAt, dates: [day1]);
        QualifiedMogaOptimizationResult run() =>
            QualifiedMogaOptimizer(
              populationSize: 24,
              generations: 5,
              randomSeed: 4242,
            ).optimize(
              input: fixture.input,
              scheduleInputs: fixture.scheduleInputs,
            );
        final first = run();
        final second = run();
        expect(
          first.evaluatedCandidates.map((c) => c.stableIdentity),
          second.evaluatedCandidates.map((c) => c.stableIdentity),
        );
        expect(
          first.selectedFeasibleCandidate?.stableIdentity,
          second.selectedFeasibleCandidate?.stableIdentity,
        );
        expect(
          first.evaluatedCandidates.every(
            (candidate) =>
                candidate.destinationIdsByDay[1]!.toSet().length == 3,
          ),
          isTrue,
        );
      },
    );
  });
}

_Fixture _fixture({
  required DateTime assessedAt,
  required List<DateTime> dates,
  List<String> ids = const ['A', 'B', 'C'],
  Map<String, (double, double)>? routeValues,
  Map<String, int>? visitMinutes,
  Map<int, List<String>>? dayAssignments,
  Map<String, List<QualifiedOperatingInterval>> operatingIntervals = const {},
  int? startMinute,
  double? budgetMaximum,
  String? omitRoute,
  double dailyCapacity = 240,
}) {
  final suppliedRoutes = routeValues == null
      ? null
      : {
          for (final entry in routeValues.entries)
            (entry.key.startsWith('O->')
                    ? entry.key.replaceFirst('O->', 'O1->')
                    : entry.key):
                entry.value,
        };
  final fullRoutes =
      suppliedRoutes ??
      const {
        'O1->A': (4.0, 20.0),
        'O1->B': (6.0, 35.0),
        'O1->C': (5.0, 25.0),
        'A->B': (3.0, 15.0),
        'A->C': (7.0, 45.0),
        'B->A': (4.0, 20.0),
        'B->C': (2.0, 10.0),
        'C->A': (6.0, 40.0),
        'C->B': (3.0, 15.0),
      };
  final assignments = dayAssignments ?? {1: ids};
  final endpointIds = {...ids};
  final endpoints = <String, OptimizerRouteEndpoint>{
    for (var dayIndex = 0; dayIndex < dates.length; dayIndex++)
      'O${dayIndex + 1}': OptimizerRouteEndpoint(
        identity: 'O${dayIndex + 1}',
        kind: OptimizerEndpointKind.suppliedDailyOrigin,
        coordinates: TravelCoordinate(7, 125),
      ),
    for (final id in endpointIds)
      id: OptimizerRouteEndpoint(
        identity: id,
        kind: OptimizerEndpointKind.destination,
        coordinates: TravelCoordinate(
          7 + ids.indexOf(id) / 10,
          125 + ids.indexOf(id) / 10,
        ),
        destinationUuid: id,
      ),
  };
  final matrixEntries = <DirectedRouteKey, PreparedRouteEvidence>{};
  for (var dayIndex = 0; dayIndex < dates.length; dayIndex++) {
    final date = dates[dayIndex];
    final dayIds = assignments[dayIndex + 1] ?? const <String>[];
    final required = <(String, String)>[];
    for (final id in dayIds) {
      required.add(('O${dayIndex + 1}', id));
    }
    for (final from in dayIds) {
      for (final to in dayIds) {
        if (from != to) required.add((from, to));
      }
    }
    for (final pair in required) {
      if (omitRoute == '${pair.$1}->${pair.$2}') continue;
      final value = fullRoutes['${pair.$1}->${pair.$2}'];
      if (value == null) continue;
      final from = endpoints[pair.$1]!;
      final to = endpoints[pair.$2]!;
      final key = DirectedRouteKey(
        pair.$1,
        pair.$2,
        itineraryDate: date,
        mode: PreferredTravelMode.car,
      );
      matrixEntries[key] = PreparedRouteEvidence(
        key: key,
        from: from,
        to: to,
        status: PreparedRouteStatus.qualified,
        distanceKm: value.$1,
        durationMinutes: value.$2,
        providerIdentifier: 'synthetic-router',
        providerEndpoint: Uri.parse('https://routes.example/api'),
        routingProfile: 'car-profile',
        mode: PreferredTravelMode.car,
        itineraryDate: date,
        assessedAt: assessedAt,
        retrievedAt: assessedAt,
        qualificationPolicyId: 'synthetic-freshness',
        source: 'synthetic qualified directed fixture',
        reason: 'Qualified synthetic route fixture.',
      );
    }
  }
  final matrix = PreparedRouteMatrix(
    entries: matrixEntries,
    assessmentContextId: 'assessment-102c',
    assessedAt: assessedAt,
  );
  final trip = TripConfiguration(
    startDate: dates.first,
    durationDays: dates.length,
    availableHoursPerDay: 4,
    budgetMaximum: budgetMaximum,
    budgetBasis: budgetMaximum == null ? null : BudgetBasis.totalGroup,
    currency: budgetMaximum == null ? null : 'PHP',
    travelMode: PreferredTravelMode.car,
  );
  final days = <PreparedOptimizerDay>[
    for (var index = 0; index < dates.length; index++)
      PreparedOptimizerDay(
        dayNumber: index + 1,
        itineraryDate: dates[index],
        destinationIds: assignments[index + 1] ?? const [],
        suppliedOrigin: endpoints['O${index + 1}'],
      ),
  ];
  final input = PreparedMogaOptimizationInput(
    itineraryDraftId: 'draft-102c',
    planningMethod: PlanningMethod.manualSelection,
    selectedDestinationUuids: ids,
    destinationEndpoints: endpoints,
    tripConfiguration: trip,
    assignedDays: days,
    suppliedOrigins: endpoints.values
        .where((e) => e.kind == OptimizerEndpointKind.suppliedDailyOrigin)
        .toList(),
    travelMode: PreferredTravelMode.car,
    routeMatrix: matrix,
    visitDurationEvidence: {
      for (final id in ids)
        id: _visit(
          id,
          (visitMinutes ?? const {'A': 60, 'B': 45, 'C': 30})[id]!,
          assessedAt,
        ),
    },
    mandatoryCostEvidence: const {},
    preBookedSnapshots: const [],
    requiredTransfers: const [],
    assessmentContextId: matrix.assessmentContextId,
    diagnostics: const [],
  );
  final hours = <int, Map<String, QualifiedOperatingHoursEvidence>>{};
  for (var dayIndex = 0; dayIndex < dates.length; dayIndex++) {
    final dayHours = <String, QualifiedOperatingHoursEvidence>{};
    for (final id in assignments[dayIndex + 1] ?? const <String>[]) {
      dayHours[id] = QualifiedOperatingHoursEvidence(
        destinationId: id,
        dayNumber: dayIndex + 1,
        itineraryDate: dates[dayIndex],
        status: operatingIntervals.containsKey(id)
            ? OperatingHoursEvidenceStatus.qualified
            : OperatingHoursEvidenceStatus.notApplicable,
        intervals: operatingIntervals[id] ?? const [],
        source: 'synthetic-hours-evidence',
        retrievedAt: assessedAt,
        freshUntil: assessedAt.add(const Duration(days: 1)),
      );
    }
    hours[dayIndex + 1] = dayHours;
  }
  final scheduleInputs = QualifiedMogaScheduleInputs(
    assessedAt: assessedAt,
    dailyCapacityMinutes: {
      for (var i = 0; i < dates.length; i++) i + 1: dailyCapacity,
    },
    dailyStartMinute: startMinute == null
        ? const {}
        : {1: startMinute.toDouble()},
    operatingHours: hours,
    destinationEligibility: {for (final id in ids) id: true},
  );
  return _Fixture(input, scheduleInputs);
}

CarsCandidateVisitDurationEvidence _visit(
  String id,
  int minutes,
  DateTime at,
) => CarsCandidateVisitDurationEvidence(
  candidateDestinationIdentifier: id,
  duration: minutes.toDouble(),
  durationUnit: CarsTimeDurationUnit.minutes,
  sourceReference: 'synthetic verified visit fixture',
  availability: CarsTimeEvidenceAvailability.available,
  qualification: CarsTimeEvidenceQualification.verified,
  evidenceAt: at,
  retrievedAt: at,
  validUntil: at.add(const Duration(days: 1)),
);

QualifiedMogaScheduleInputs _scheduleInputs({
  required DateTime assessedAt,
  required DateTime date,
  required List<String> ids,
  required double capacity,
  required Map<String, bool?> eligibility,
}) => QualifiedMogaScheduleInputs(
  assessedAt: assessedAt,
  dailyCapacityMinutes: {1: capacity},
  destinationEligibility: eligibility,
  operatingHours: {
    1: {
      for (final id in ids)
        id: QualifiedOperatingHoursEvidence(
          destinationId: id,
          dayNumber: 1,
          itineraryDate: date,
          status: OperatingHoursEvidenceStatus.notApplicable,
          intervals: const [],
          source: 'synthetic-hours-evidence',
          retrievedAt: assessedAt,
          freshUntil: assessedAt.add(const Duration(days: 1)),
        ),
    },
  },
);

class _Fixture {
  final PreparedMogaOptimizationInput input;
  final QualifiedMogaScheduleInputs scheduleInputs;
  const _Fixture(this.input, this.scheduleInputs);
}

PreparedMogaOptimizationInput _withBudgetEvidence(
  PreparedMogaOptimizationInput input, {
  required String id,
  required DateTime now,
  required double amount,
}) {
  final evidence = CarsBudgetVisitEvidenceInput(
    trip: input.tripConfiguration,
    perPersonBudget: null,
    currency: 'PHP',
    sourceReference: 'synthetic budget fixture',
    retrievedAt: now,
    freshUntil: now.add(const Duration(days: 1)),
    costs: [
      BudgetCostItem(
        id: 'entrance-$id',
        component: BudgetCostComponent.entrance,
        amount: amount,
        currency: 'PHP',
        pricingUnit: BudgetPricingUnit.perGroup,
        verification: BudgetPriceVerification.verified,
        source: 'synthetic cost source',
        retrievedAt: now,
        freshUntil: now.add(const Duration(days: 1)),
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
          source: 'synthetic coverage source',
          retrievedAt: now,
          freshUntil: now.add(const Duration(days: 1)),
        ),
    },
    verifiedFreeEvidence: amount == 0,
    destinationIdentifier: id,
  );
  return PreparedMogaOptimizationInput(
    itineraryDraftId: input.itineraryDraftId,
    planningMethod: input.planningMethod,
    selectedDestinationUuids: input.selectedDestinationUuids,
    destinationEndpoints: input.destinationEndpoints,
    tripConfiguration: input.tripConfiguration,
    assignedDays: input.assignedDays,
    suppliedOrigins: input.suppliedOrigins,
    commitmentEndpoints: input.commitmentEndpoints,
    travelMode: input.travelMode,
    routeMatrix: input.routeMatrix,
    visitDurationEvidence: input.visitDurationEvidence,
    mandatoryCostEvidence: {id: evidence},
    preBookedSnapshots: input.preBookedSnapshots,
    requiredTransfers: input.requiredTransfers,
    assessmentContextId: input.assessmentContextId,
    diagnostics: input.diagnostics,
  );
}

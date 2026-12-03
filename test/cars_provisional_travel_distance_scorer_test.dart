import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_provisional_travel_distance_scorer.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/models/cars_models.dart';

void main() {
  const scorer = CarsProvisionalTravelDistanceScorer();
  const threshold = CarsDistanceThreshold(
    value: 10,
    unit: CarsDistanceUnit.kilometers,
  );
  final assessedAt = DateTime.utc(2026, 11, 28, 4);

  TravelLegAssessment leg({
    double? routeDistanceKm = 50,
    double? straightLineKm = 40,
    double? estimatedTravelMinutes = 30,
    TravelEstimateState state = TravelEstimateState.available,
    TravelLegKind kind = TravelLegKind.originToFirstStop,
    String? fromDestinationId,
    String toDestinationId = 'destination-a',
    String? source = 'test route provider',
    DateTime? retrievedAt,
    bool includeRetrievedAt = true,
  }) => TravelLegAssessment(
    fromDestinationId: fromDestinationId,
    toDestinationId: toDestinationId,
    kind: kind,
    straightLineKm: straightLineKm,
    routeDistanceKm: routeDistanceKm,
    estimatedTravelMinutes: estimatedTravelMinutes,
    state: state,
    explanation: 'test route evidence',
    source: source,
    retrievedAt: includeRetrievedAt
        ? retrievedAt ?? DateTime.utc(2026, 11, 28, 3)
        : null,
  );

  CarsPreparedCriterionInput prepare(
    TravelLegAssessment routeLeg, {
    CarsAssessmentInputStatus inputStatus = CarsAssessmentInputStatus.available,
  }) {
    final assessment = CarsTravelAssessment(
      days: [
        TravelDayAssessment(
          dayNumber: 1,
          itineraryDate: DateTime.utc(2026, 11, 28),
          availableMinutes: 240,
          totalStraightLineKm: routeLeg.straightLineKm,
          totalRouteDistanceKm: routeLeg.routeDistanceKm,
          totalEstimatedTravelMinutes: routeLeg.estimatedTravelMinutes,
          timeCompatibility: AvailableTimeCompatibility.withinAvailableTime,
          legs: [routeLeg],
          limitations: const [],
        ),
      ],
      limitations: const [],
    );
    return CarsPreparedCriterionInput(
      criterion: CarsCriterion.travelDistanceSuitability,
      inputStatus: inputStatus,
      evidence: assessment,
      explanation: 'test fixture',
      approvedRuleReference: null,
      scoreStatus: CarsScorePreparationStatus.noApprovedRule,
      criterionScore: null,
    );
  }

  CarsProvisionalTravelDistanceScore score({
    TravelLegAssessment? routeLeg,
    CarsPreparedCriterionInput? prepared,
    CarsDistanceThreshold dMax = threshold,
    DateTime? evaluatedAt,
  }) {
    final selectedLeg = routeLeg ?? leg();
    return scorer.score(
      prepared: prepared ?? prepare(selectedLeg),
      routeLeg: selectedLeg,
      dMax: dMax,
      assessedAt: evaluatedAt ?? assessedAt,
    );
  }

  group('CarsProvisionalTravelDistanceScorer', () {
    test('zero road distance maps to 1.0 and remains a genuine score', () {
      final result = score(routeLeg: leg(routeDistanceKm: 0));

      expect(result.status, CarsTravelDistanceScoreStatus.scored);
      expect(result.score, 1.0);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
      expect(result.isProvisional, isTrue);
    });

    test('distance equal to D_max maps to zero', () {
      final result = score(routeLeg: leg(routeDistanceKm: 10));

      expect(result.status, CarsTravelDistanceScoreStatus.scored);
      expect(result.score, 0.0);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
    });

    test('half of D_max maps to 0.5', () {
      final result = score(routeLeg: leg(routeDistanceKm: 5));

      expect(result.status, CarsTravelDistanceScoreStatus.scored);
      expect(result.score, 0.5);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
    });

    test(
      'distance below D_max follows the normalized road-distance formula',
      () {
        final result = score(routeLeg: leg(routeDistanceKm: 2));

        expect(result.status, CarsTravelDistanceScoreStatus.scored);
        expect(result.score, 0.8);
        expect(CarsScoreContract.accepts(result.score!), isTrue);
      },
    );

    test('distance above D_max maps to zero', () {
      final result = score(routeLeg: leg(routeDistanceKm: 12));

      expect(result.status, CarsTravelDistanceScoreStatus.scored);
      expect(result.score, 0.0);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
    });

    test('zero, negative, and non-finite D_max are rejected', () {
      for (final value in [
        0.0,
        -1.0,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final result = score(
          dMax: CarsDistanceThreshold(
            value: value,
            unit: CarsDistanceUnit.kilometers,
          ),
        );
        expect(result.status, CarsTravelDistanceScoreStatus.invalidThreshold);
        expect(result.score, isNull);
      }
    });

    test('negative and non-finite road distances are rejected', () {
      for (final value in [
        -1.0,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final result = score(routeLeg: leg(routeDistanceKm: value));
        expect(result.status, CarsTravelDistanceScoreStatus.invalidEvidence);
        expect(result.score, isNull);
      }
    });

    test('missing route distance is unavailable, not zero', () {
      final routeLeg = leg(routeDistanceKm: null);
      final result = score(
        routeLeg: routeLeg,
        prepared: prepare(
          routeLeg,
          inputStatus: CarsAssessmentInputStatus.unavailable,
        ),
      );

      expect(result.status, CarsTravelDistanceScoreStatus.unavailableEvidence);
      expect(result.score, isNull);
    });

    test('straight-line geometry is never substituted for route distance', () {
      final routeLeg = leg(routeDistanceKm: null, straightLineKm: 40);
      final result = score(
        routeLeg: routeLeg,
        prepared: prepare(
          routeLeg,
          inputStatus: CarsAssessmentInputStatus.unavailable,
        ),
      );

      expect(result.routeDistanceKm, isNull);
      expect(result.status, CarsTravelDistanceScoreStatus.unavailableEvidence);
      expect(result.score, isNull);
    });

    test('a non-kilometer threshold is rejected as incompatible', () {
      final result = score(
        dMax: const CarsDistanceThreshold(
          value: 100,
          unit: CarsDistanceUnit.miles,
        ),
      );

      expect(result.status, CarsTravelDistanceScoreStatus.incompatibleUnits);
      expect(result.score, isNull);
    });

    test('stale route evidence is not scored', () {
      final routeLeg = leg(state: TravelEstimateState.stale);
      final result = score(
        routeLeg: routeLeg,
        prepared: prepare(
          routeLeg,
          inputStatus: CarsAssessmentInputStatus.stale,
        ),
      );

      expect(result.status, CarsTravelDistanceScoreStatus.staleEvidence);
      expect(result.score, isNull);
    });

    test('non-origin or incomplete route legs are not scored', () {
      final betweenStops = score(
        routeLeg: leg(
          routeDistanceKm: 2,
          kind: TravelLegKind.betweenStops,
          fromDestinationId: 'previous-stop',
        ),
      );
      final namedOrigin = score(
        routeLeg: leg(routeDistanceKm: 2, fromDestinationId: 'other-origin'),
      );
      final missingDuration = score(
        routeLeg: leg(routeDistanceKm: 2, estimatedTravelMinutes: null),
      );
      final missingDestination = score(
        routeLeg: leg(routeDistanceKm: 2, toDestinationId: '  '),
      );

      for (final result in [
        betweenStops,
        namedOrigin,
        missingDuration,
        missingDestination,
      ]) {
        expect(
          result.status,
          CarsTravelDistanceScoreStatus.insufficientEvidence,
        );
        expect(result.score, isNull);
      }
    });

    test('unverified or incomplete prepared route evidence is not scored', () {
      final routeLeg = leg();
      final result = score(
        routeLeg: routeLeg,
        prepared: prepare(
          routeLeg,
          inputStatus: CarsAssessmentInputStatus.insufficientData,
        ),
      );

      expect(result.status, CarsTravelDistanceScoreStatus.insufficientEvidence);
      expect(result.score, isNull);
    });

    test('route source and retrieval provenance are required', () {
      final missingSource = score(routeLeg: leg(source: '  '));
      final missingRetrieval = score(routeLeg: leg(includeRetrievedAt: false));
      final futureRetrieval = score(
        routeLeg: leg(retrievedAt: assessedAt.add(const Duration(seconds: 1))),
      );

      expect(
        missingSource.status,
        CarsTravelDistanceScoreStatus.invalidEvidence,
      );
      expect(
        missingRetrieval.status,
        CarsTravelDistanceScoreStatus.invalidEvidence,
      );
      expect(
        futureRetrieval.status,
        CarsTravelDistanceScoreStatus.invalidEvidence,
      );
      expect(missingSource.score, isNull);
      expect(missingRetrieval.score, isNull);
      expect(futureRetrieval.score, isNull);
    });

    test('only route legs from the prepared assessment can be scored', () {
      final prepared = prepare(leg());
      final result = score(prepared: prepared, routeLeg: leg());

      expect(
        result.status,
        CarsTravelDistanceScoreStatus.routeLegNotInPreparedAssessment,
      );
      expect(result.score, isNull);
    });

    test('valid result retains provider source and retrieval time', () {
      final routeLeg = leg(routeDistanceKm: 2.5);
      final result = score(routeLeg: routeLeg);

      expect(result.score, 0.75);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
      expect(result.routeDistanceKm, 2.5);
      expect(result.threshold, threshold);
      expect(result.evidenceSource, 'test route provider');
      expect(result.evidenceRetrievedAt, routeLeg.retrievedAt);
      expect(result.routeEvidence, same(routeLeg));
      expect(result.routeEvidence.fromDestinationId, isNull);
      expect(result.routeEvidence.toDestinationId, 'destination-a');
      expect(result.routeEvidence.kind, TravelLegKind.originToFirstStop);
      expect(result.routeEvidence.estimatedTravelMinutes, 30);
    });
  });
}

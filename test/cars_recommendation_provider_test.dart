import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_engine.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/services/cars_recommendation_provider.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

final _now = DateTime.utc(2026, 11, 18, 4);
const _id = 'destination-test';
const _testWeights = <CarsCriterion, double>{
  CarsCriterion.interestActivityMatch: 1 / 6,
  CarsCriterion.publicDestinationRating: 1 / 6,
  CarsCriterion.weatherSuitability: 1 / 6,
  CarsCriterion.budgetCompatibility: 1 / 6,
  CarsCriterion.travelDistanceSuitability: 1 / 6,
  CarsCriterion.availableTravelTimeCompatibility: 1 / 6,
};

DestinationRecord _destination({
  String id = _id,
  String name = 'Test destination',
  DestinationRatingDataState ratingState = DestinationRatingDataState.available,
  DestinationRatingVerification verification =
      DestinationRatingVerification.verified,
  double? rating = 4,
  DestinationRecordSource source = DestinationRecordSource.database,
}) => DestinationRecord(
  id: id,
  name: name,
  location: 'Test location',
  lat: 10,
  lng: 10,
  category: 'Test',
  rating: rating,
  ratingDataState: ratingState,
  ratingVerification: verification,
  ratingSource: 'approved rating source',
  ratingRetrievedAt: DateTime.utc(2026, 11, 17),
  ratingFreshUntil: DateTime.utc(2026, 11, 20),
  status: 'active',
  isVerified: true,
  source: source,
  hasUsableCoordinates: true,
  hasUsableVisitDuration: true,
);

WeatherForecastResult _weather(WeatherForecastCoverage coverage) =>
    WeatherForecastResult(
      requestedLocation: const WeatherLocation(latitude: 10, longitude: 10),
      providerLatitude: 10,
      providerLongitude: 10,
      providerLocationName: 'Test location',
      providerCountryCode: 'PH',
      providerTimezoneOffsetSeconds: 28800,
      requestedStartDate: DateTime.utc(2026, 11, 18),
      requestedEndDate: DateTime.utc(2026, 11, 18),
      units: WeatherUnits.metric,
      retrievedAt: _now,
      points: const [],
      coverage: coverage,
      uncoveredDates: const [],
    );

CarsBudgetAssessment _budget({bool complete = true}) => CarsBudgetAssessment(
  status: complete
      ? BudgetAssessmentStatus.withinBudget
      : BudgetAssessmentStatus.insufficientData,
  currency: complete ? 'PHP' : null,
  knownSubtotal: complete ? 100 : null,
  totalCost: complete ? 100 : null,
  effectiveBudgetMaximum: complete ? 500 : null,
  groupSize: 1,
  adults: 1,
  children: 0,
  elders: 0,
  missingInformation: complete ? const [] : const ['Cost data is incomplete.'],
  costBreakdown: const {},
);

CarsTravelAssessment _travel({bool complete = true, String candidateId = _id}) {
  final leg = TravelLegAssessment(
    fromDestinationId: null,
    toDestinationId: candidateId,
    kind: TravelLegKind.originToFirstStop,
    straightLineKm: 9,
    routeDistanceKm: complete ? 11 : null,
    estimatedTravelMinutes: complete ? 20 : null,
    state: complete
        ? TravelEstimateState.available
        : TravelEstimateState.unavailable,
    explanation: complete ? 'Fresh route.' : 'Route unavailable.',
    source: 'test route provider',
    retrievedAt: _now,
  );
  return CarsTravelAssessment(
    days: [
      TravelDayAssessment(
        dayNumber: 1,
        itineraryDate: DateTime(2026, 11, 18),
        availableMinutes: 240,
        totalStraightLineKm: 9,
        totalRouteDistanceKm: complete ? 11 : null,
        totalEstimatedTravelMinutes: complete ? 20 : null,
        timeCompatibility: complete
            ? AvailableTimeCompatibility.withinAvailableTime
            : AvailableTimeCompatibility.unknown,
        legs: [leg],
        limitations: complete ? const [] : const ['No route.'],
      ),
    ],
    limitations: const [],
  );
}

CarsAssessmentPreparationInput _input({
  DestinationRecord? destination,
  CarsInterestActivityMatchAssessment? interest,
  bool preferencesConfirmed = true,
  WeatherForecastCoverage weatherCoverage = WeatherForecastCoverage.available,
  bool withBudget = true,
  bool budgetComplete = true,
  bool withTravel = true,
  bool travelComplete = true,
  bool withCandidateTimeEvidence = true,
}) {
  final candidate = destination ?? _destination();
  return CarsAssessmentPreparationInput(
    destination: candidate,
    interestActivityMatch:
        interest ??
        CarsInterestActivityMatchAssessment(
          status: CarsInterestActivityMatchStatus.matched,
          matchedPreferenceIdentifiers: const {'interest'},
          matchedActivityIdentifiers: const {'activity'},
        ),
    preferencesConfirmed: preferencesConfirmed,
    weather: _weather(weatherCoverage),
    budget: withBudget ? _budget(complete: budgetComplete) : null,
    travel: withTravel
        ? _travel(complete: travelComplete, candidateId: candidate.id)
        : null,
    availableTimeEvidence: withCandidateTimeEvidence
        ? _availableTimeEvidence(candidateId: candidate.id)
        : null,
    assessedAt: _now,
  );
}

CarsAvailableTimeEvidence _availableTimeEvidence({String candidateId = _id}) {
  const origin = TripOrigin(latitude: 9, longitude: 9);
  const destination = TravelCoordinate(10, 10);
  final day = DateTime.utc(2026, 11, 18);
  return CarsAvailableTimeEvidence(
    candidateDestinationIdentifier: candidateId,
    selectedOrigin: origin,
    candidateDestinationCoordinates: destination,
    selectedTravelMode: PreferredTravelMode.car,
    tripStartDate: day,
    tripEndDate: day,
    tripDurationDays: 1,
    intendedVisitDayNumber: 1,
    intendedVisitDate: day,
    dailyAllocations: [
      CarsDailyAvailableTimeEvidence(
        dayNumber: 1,
        date: day,
        availableDuration: 240,
        durationUnit: CarsTimeDurationUnit.minutes,
        sourceReference: 'fixture:explicit-day-allocation',
        recordedAt: DateTime.utc(2026, 11, 28),
      ),
    ],
    routeEvidence: CarsCandidateRouteDurationEvidence(
      candidateDestinationIdentifier: candidateId,
      originCoordinates: const TravelCoordinate(9, 9),
      destinationCoordinates: destination,
      travelMode: PreferredTravelMode.car,
      duration: 20,
      durationUnit: CarsTimeDurationUnit.minutes,
      providerIdentifier: 'test route provider',
      sourceReference: 'fixture:route',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.verified,
      retrievedAt: _now,
      validUntil: null,
    ),
    visitDurationEvidence: CarsCandidateVisitDurationEvidence(
      candidateDestinationIdentifier: candidateId,
      duration: 60,
      durationUnit: CarsTimeDurationUnit.minutes,
      sourceReference: 'fixture:visit',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.verified,
      evidenceAt: _now,
      retrievedAt: _now,
      validUntil: null,
    ),
    assessedAt: _now,
  );
}

CarsRecommendationAssessmentRecord _record(
  CarsAssessmentPreparationInput input, {
  CarsRecommendationEligibilityInput? eligibility,
}) => CarsRecommendationAssessmentRecord(
  assessmentInput: input,
  eligibility:
      eligibility ??
      CarsRecommendationEligibilityInput(
        existsInDataset: true,
        approvalStatus: 'approved',
        accreditationStatus: 'accredited',
      ),
);

class _AssessmentSource implements CarsRecommendationAssessmentSource {
  final List<CarsRecommendationAssessmentRecord> records;
  TripConfiguration? receivedTrip;

  _AssessmentSource(this.records);

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async {
    receivedTrip = trip;
    return records;
  }
}

class _FailingAssessmentSource implements CarsRecommendationAssessmentSource {
  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) => Future.error(StateError('synthetic source failure'));
}

class _TestPolicy implements CarsApprovedCriterionScoringPolicy {
  final Map<CarsCriterion, double?> scores;
  final Map<CarsCriterion, String?> references;
  final Set<CarsCriterion> invoked = {};

  _TestPolicy({
    Map<CarsCriterion, double?>? scores,
    Map<CarsCriterion, String?>? references,
  }) : scores =
           scores ??
           {for (final criterion in CarsCriterion.values) criterion: 0.8},
       references =
           references ??
           {
             for (final criterion in CarsCriterion.values)
               criterion: 'test-only-approved-rule',
           };

  @override
  String? approvedRuleReferenceFor(CarsCriterion criterion) =>
      references[criterion];

  @override
  double? scoreFor({
    required CarsCriterion criterion,
    required Object evidence,
  }) {
    invoked.add(criterion);
    return scores[criterion];
  }
}

class _SequentialPolicy implements CarsApprovedCriterionScoringPolicy {
  final List<Map<CarsCriterion, double>> candidateScores;
  int _calls = 0;

  _SequentialPolicy(this.candidateScores);

  @override
  String? approvedRuleReferenceFor(CarsCriterion criterion) =>
      'synthetic-test-only:${criterion.name}';

  @override
  double? scoreFor({
    required CarsCriterion criterion,
    required Object evidence,
  }) {
    final candidateIndex = _calls ~/ CarsCriterion.values.length;
    _calls++;
    return candidateScores[candidateIndex][criterion];
  }
}

class _OneCandidateFailingPolicy implements CarsApprovedCriterionScoringPolicy {
  bool _hasFailed = false;

  @override
  String? approvedRuleReferenceFor(CarsCriterion criterion) =>
      'synthetic-test-only:${criterion.name}';

  @override
  double? scoreFor({
    required CarsCriterion criterion,
    required Object evidence,
  }) {
    if (!_hasFailed) {
      _hasFailed = true;
      throw StateError('synthetic candidate scoring failure');
    }
    return 0.8;
  }
}

PreparedCarsRecommendationProvider _provider({
  required CarsRecommendationAssessmentSource source,
  CarsApprovedCriterionScoringPolicy? policy,
  Map<CarsCriterion, double>? weights,
}) => PreparedCarsRecommendationProvider(
  source: source,
  engine: CarsRecommendationEngine(
    weights: weights ?? _testWeights,
    eligibilityEvaluator: CarsEligibilityEvaluator(
      CarsEligibilityPolicy(
        approvedStatuses: {'approved'},
        accreditedStatuses: {'accredited'},
      ),
    ),
  ),
  scoringPolicy: policy,
  createRunId: () => 'test-run-id',
);

TripConfiguration _trip() => TripConfiguration(
  startDate: DateTime(2026, 11, 18),
  durationDays: 1,
  availableHoursPerDay: 4,
  origin: const TripOrigin(latitude: 9, longitude: 9),
  travelMode: PreferredTravelMode.car,
);

void main() {
  group('PreparedCarsRecommendationProvider', () {
    test(
      'evidence assembly preserves exactly six criteria without imputation',
      () {
        final prepared = const CarsRecommendationEvidenceAssembly().assemble(
          _input(),
          scoringPolicy: null,
        );

        expect(prepared.criteria.keys.toSet(), CarsCriterion.values.toSet());
        expect(
          prepared.criterionScores.keys.toSet(),
          CarsCriterion.values.toSet(),
        );
        expect(prepared.criterionScores.values, everyElement(isNull));
        expect(prepared.hasAllCriterionScores, isFalse);
      },
    );

    test(
      'prepares evidence and preserves the trip without inventing scores',
      () async {
        final input = _input();
        final source = _AssessmentSource([_record(input)]);
        final trip = _trip();
        final package = await _provider(source: source).recommend(trip);

        expect(source.receivedTrip, same(trip));
        expect(source.receivedTrip!.origin!.latitude, 9);
        expect(source.receivedTrip!.origin!.longitude, 9);
        expect(source.receivedTrip!.durationDays, 1);
        expect(package.assessmentInputs.keys, [_id]);
        expect(package.assessmentInputs[_id]!.criteria.length, 6);
        expect(
          package
              .assessmentInputs[_id]!
              .criteria[CarsCriterion.publicDestinationRating]!
              .evidence,
          same(input.destination),
        );
        expect(
          package
              .assessmentInputs[_id]!
              .criteria[CarsCriterion.publicDestinationRating]!
              .inputStatus,
          CarsAssessmentInputStatus.available,
        );
        expect(package.ranking.ranked, isEmpty);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(
          package.status,
          CarsRecommendationRunStatus.missingConfiguration,
        );
        expect(package.ranking.excluded.single.recommendationScore, isNull);
        expect(
          package.assessmentInputs[_id]!.criterionScores.values,
          everyElement(isNull),
        );
        expect(package.runReference.id, 'test-run-id');
      },
    );

    test(
      'interest activity provenance reaches the provider review package',
      () async {
        final retrievedAt = DateTime.utc(2026, 11, 17);
        final assessment = CarsInterestActivityMatchAssessment(
          status: CarsInterestActivityMatchStatus.matched,
          matchedPreferenceIdentifiers: const {'interest-id'},
          matchedActivityIdentifiers: const {'activity-category-id'},
          mappingSourceReference: 'synthetic mapping fixture',
          mappingVersion: 'test-v1',
          activitySourceReference: 'synthetic activity fixture',
          activityRetrievedAt: retrievedAt,
          activityFreshUntil: DateTime.utc(2026, 11, 20),
        );
        final package = await _provider(
          source: _AssessmentSource([_record(_input(interest: assessment))]),
        ).recommend(_trip());

        final evidence =
            package
                    .assessmentInputs[_id]!
                    .criteria[CarsCriterion.interestActivityMatch]!
                    .evidence
                as CarsInterestActivityMatchAssessment;
        expect(evidence.mappingVersion, 'test-v1');
        expect(evidence.activitySourceReference, 'synthetic activity fixture');
        expect(evidence.activityRetrievedAt, retrievedAt);
        expect(evidence.matchedPreferenceIdentifiers, {'interest-id'});
        expect(evidence.matchedActivityIdentifiers, {'activity-category-id'});
        expect(
          package.assessmentInputs[_id]!.criterionScores[CarsCriterion
              .interestActivityMatch],
          isNull,
        );
        expect(package.ranking.ranked, isEmpty);
      },
    );

    test(
      'all-unavailable assessments produce no ranked recommendations',
      () async {
        final input = _input(
          destination: _destination(
            ratingState: DestinationRatingDataState.missing,
            verification: DestinationRatingVerification.unknown,
            rating: null,
          ),
          interest: CarsInterestActivityMatchAssessment(
            status: CarsInterestActivityMatchStatus.mappingUnavailable,
          ),
          weatherCoverage: WeatherForecastCoverage.unavailable,
          withBudget: false,
          withTravel: false,
        );
        final package = await _provider(
          source: _AssessmentSource([_record(input)]),
        ).recommend(_trip());

        expect(package.ranking.ranked, isEmpty);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(package.ranking.excluded.single.missingCriteria, hasLength(6));
        expect(
          package.assessmentInputs[_id]!.criterionScores.values,
          everyElement(isNull),
        );
      },
    );

    test(
      'empty source result stays empty and source failure is surfaced',
      () async {
        final empty = await _provider(
          source: _AssessmentSource(const []),
        ).recommend(_trip());
        expect(empty.destinations, isEmpty);
        expect(empty.ranking.ranked, isEmpty);
        expect(empty.ranking.excluded, isEmpty);
        await expectLater(
          _provider(source: _FailingAssessmentSource()).recommend(_trip()),
          throwsA(isA<CarsRecommendationProviderFailureException>()),
        );
      },
    );

    test(
      'partial evidence without policy stays excluded and evidence is retained',
      () async {
        final input = _input(
          weatherCoverage: WeatherForecastCoverage.partial,
          budgetComplete: false,
          travelComplete: false,
        );
        final package = await _provider(
          source: _AssessmentSource([_record(input)]),
        ).recommend(_trip());
        final prepared = package.assessmentInputs[_id]!;

        expect(package.ranking.ranked, isEmpty);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(
          prepared.criteria[CarsCriterion.weatherSuitability]!.evidence,
          same(input.weather),
        );
        expect(
          prepared.criteria[CarsCriterion.budgetCompatibility]!.evidence,
          same(input.budget),
        );
        expect(
          prepared.criteria[CarsCriterion.travelDistanceSuitability]!.evidence,
          same(input.travel),
        );
        expect(prepared.criterionScores.values, everyElement(isNull));
      },
    );

    test(
      'valid injected test policy supplies all six inputs to the existing engine',
      () async {
        final source = _AssessmentSource([_record(_input())]);
        final policy = _TestPolicy();
        final package = await _provider(
          source: source,
          policy: policy,
        ).recommend(_trip());

        expect(package.ranking.ranked, hasLength(1));
        expect(package.ranking.excluded, isEmpty);
        expect(
          package.ranking.ranked.single.recommendationScore,
          closeTo(0.8, 1e-8),
        );
        expect(policy.invoked, CarsCriterion.values.toSet());
        expect(package.assessmentInputs[_id]!.hasAllCriterionScores, isTrue);
      },
    );

    test(
      'stale, invalid, unsupported, and missing evidence is never passed to policy',
      () async {
        final input = _input(
          destination: _destination(
            ratingState: DestinationRatingDataState.available,
            rating: 9,
          ),
          interest: CarsInterestActivityMatchAssessment(
            status: CarsInterestActivityMatchStatus
                .unsupportedPreferenceIdentifiers,
          ),
          weatherCoverage: WeatherForecastCoverage.stale,
          withBudget: false,
          withTravel: false,
          withCandidateTimeEvidence: false,
        );
        final policy = _TestPolicy();
        final package = await _provider(
          source: _AssessmentSource([_record(input)]),
          policy: policy,
        ).recommend(_trip());
        final criteria = package.assessmentInputs[_id]!.criteria;

        expect(policy.invoked, isEmpty);
        expect(
          criteria[CarsCriterion.publicDestinationRating]!.inputStatus,
          CarsAssessmentInputStatus.invalid,
        );
        expect(
          criteria[CarsCriterion.interestActivityMatch]!.inputStatus,
          CarsAssessmentInputStatus.unsupported,
        );
        expect(
          criteria[CarsCriterion.weatherSuitability]!.inputStatus,
          CarsAssessmentInputStatus.stale,
        );
        expect(package.ranking.ranked, isEmpty);
      },
    );

    test('invalid scores and missing policy references remain null', () async {
      for (final invalidScore in [
        -0.1,
        1.1,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final scorePolicy = _TestPolicy(
          scores: {
            for (final criterion in CarsCriterion.values)
              criterion: invalidScore,
          },
        );
        final invalidPackage = await _provider(
          source: _AssessmentSource([_record(_input())]),
          policy: scorePolicy,
        ).recommend(_trip());
        expect(invalidPackage.ranking.ranked, isEmpty);
        expect(
          invalidPackage.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(
          invalidPackage.assessmentInputs[_id]!.criterionScores.values,
          everyElement(isNull),
        );
      }

      final noReference = _TestPolicy(
        references: {
          for (final criterion in CarsCriterion.values) criterion: null,
        },
      );
      final noReferencePackage = await _provider(
        source: _AssessmentSource([_record(_input())]),
        policy: noReference,
      ).recommend(_trip());
      expect(noReference.invoked, isEmpty);
      expect(noReferencePackage.ranking.ranked, isEmpty);
      expect(
        noReferencePackage.assessmentInputs[_id]!.criterionScores.values,
        everyElement(isNull),
      );
    });

    test(
      'operational weights rank synthetic candidates and retain contributions',
      () async {
        const firstId = '10000000-0000-4000-8000-000000000001';
        const secondId = '20000000-0000-4000-8000-000000000002';
        final firstScores = <CarsCriterion, double>{
          CarsCriterion.interestActivityMatch: 1,
          CarsCriterion.publicDestinationRating: 0.5,
          CarsCriterion.weatherSuitability: 0,
          CarsCriterion.budgetCompatibility: 0.8,
          CarsCriterion.travelDistanceSuitability: 0.25,
          CarsCriterion.availableTravelTimeCompatibility: 0.5,
        };
        final secondScores = {
          for (final criterion in CarsCriterion.values) criterion: 0.7,
        };
        final profile = CarsWeightProfile.operationalOwnerApproved;
        final package = await _provider(
          source: _AssessmentSource([
            _record(
              _input(
                destination: _destination(id: firstId, name: 'A'),
              ),
            ),
            _record(
              _input(
                destination: _destination(id: secondId, name: 'B'),
              ),
            ),
          ]),
          weights: profile.weights,
          policy: _SequentialPolicy([firstScores, secondScores]),
        ).recommend(_trip());

        expect(profile.weights.values.fold<double>(0, (a, b) => a + b), 1.0);
        expect(package.ranking.ranked.map((item) => item.destinationId), [
          secondId,
          firstId,
        ]);
        final first = package.ranking.ranked.last;
        expect(first.recommendationScore, closeTo(0.505525, 1e-12));
        expect(first.criterionScores, firstScores);
        expect(
          first.weightedContributions![CarsCriterion.interestActivityMatch],
          0.1548,
        );
        expect(
          first.weightedContributions![CarsCriterion.publicDestinationRating],
          0.0859,
        );
        expect(
          first.weightedContributions![CarsCriterion.weatherSuitability],
          0.0,
        );
        expect(
          first.weightedContributions![CarsCriterion.budgetCompatibility],
          0.1428,
        );
        expect(
          first.weightedContributions![CarsCriterion.travelDistanceSuitability],
          closeTo(0.040675, 1e-12),
        );
        expect(
          first.weightedContributions![CarsCriterion
              .availableTravelTimeCompatibility],
          0.08135,
        );
        expect(package.destinations.map((item) => item.id).toSet(), {
          firstId,
          secondId,
        });
        expect(
          package.status,
          CarsRecommendationRunStatus.recommendationsAvailable,
        );
      },
    );

    test(
      'a genuine zero criterion score is retained as a qualified contribution',
      () async {
        final scores = {
          for (final criterion in CarsCriterion.values) criterion: 1.0,
          CarsCriterion.weatherSuitability: 0.0,
        };
        final package = await _provider(
          source: _AssessmentSource([_record(_input())]),
          policy: _TestPolicy(scores: scores),
          weights: CarsWeightProfile.operationalOwnerApproved.weights,
        ).recommend(_trip());

        final result = package.ranking.ranked.single;
        expect(result.criterionScores![CarsCriterion.weatherSuitability], 0.0);
        expect(
          result.weightedContributions![CarsCriterion.weatherSuitability],
          0.0,
        );
        expect(result.recommendationScore, closeTo(1 - 0.1695, 1e-12));
      },
    );

    test(
      'unconfirmed preferences remain distinguishable from no preference',
      () async {
        final input = _input(
          preferencesConfirmed: false,
          interest: CarsInterestActivityMatchAssessment(
            status: CarsInterestActivityMatchStatus
                .preferenceConfirmationUnavailable,
            preferencesConfirmed: false,
          ),
        );
        final package = await _provider(
          source: _AssessmentSource([_record(input)]),
          policy: _TestPolicy(),
        ).recommend(_trip());

        expect(
          package.status,
          CarsRecommendationRunStatus.unconfirmedPreferences,
        );
        expect(package.ranking.ranked, isEmpty);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(
          package.assessmentInputs[_id]!.criterionScores[CarsCriterion
              .interestActivityMatch],
          isNull,
        );
      },
    );

    test(
      'confirmed no-preference state is passed to an injected policy, never imputed',
      () async {
        final noPreference = CarsInterestActivityMatchAssessment(
          status: CarsInterestActivityMatchStatus.noPreferenceSelected,
          preferencesConfirmed: true,
          preferencesConfirmedAt: _now.subtract(const Duration(minutes: 1)),
          assessedAt: _now,
        );
        final policy = _TestPolicy();
        final package = await _provider(
          source: _AssessmentSource([_record(_input(interest: noPreference))]),
          policy: policy,
        ).recommend(_trip());

        expect(policy.invoked, CarsCriterion.values.toSet());
        expect(
          package.ranking.ranked.single.criterionScores![CarsCriterion
              .interestActivityMatch],
          0.8,
        );
        expect(
          package
              .assessmentInputs[_id]!
              .criteria[CarsCriterion.interestActivityMatch]!
              .inputStatus,
          CarsAssessmentInputStatus.notApplicable,
        );
      },
    );

    test(
      'one incomplete candidate is reported while a complete candidate ranks',
      () async {
        const completeId = '30000000-0000-4000-8000-000000000003';
        const partialId = '40000000-0000-4000-8000-000000000004';
        final package = await _provider(
          source: _AssessmentSource([
            _record(_input(destination: _destination(id: completeId))),
            _record(
              _input(
                destination: _destination(id: partialId),
                withBudget: false,
                withTravel: false,
                withCandidateTimeEvidence: false,
                weatherCoverage: WeatherForecastCoverage.unavailable,
                interest: CarsInterestActivityMatchAssessment(
                  status: CarsInterestActivityMatchStatus
                      .unmappedActivityCategoryIdentifiers,
                ),
              ),
            ),
          ]),
          policy: _TestPolicy(),
        ).recommend(_trip());

        expect(package.ranking.ranked.map((item) => item.destinationId), [
          completeId,
        ]);
        expect(package.ranking.excluded.single.destinationId, partialId);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(
          package.ranking.excluded.single.missingCriteria,
          containsAll([
            CarsCriterion.interestActivityMatch.name,
            CarsCriterion.weatherSuitability.name,
            CarsCriterion.budgetCompatibility.name,
            CarsCriterion.travelDistanceSuitability.name,
            CarsCriterion.availableTravelTimeCompatibility.name,
          ]),
        );
        expect(package.status, CarsRecommendationRunStatus.partialEvidence);
        expect(
          package.diagnostics.any((item) => item.destinationId == partialId),
          isTrue,
        );
      },
    );

    test(
      'one candidate scoring failure does not fabricate or block another',
      () async {
        const failedId = '50000000-0000-4000-8000-000000000005';
        const validId = '60000000-0000-4000-8000-000000000006';
        final package = await _provider(
          source: _AssessmentSource([
            _record(_input(destination: _destination(id: failedId))),
            _record(_input(destination: _destination(id: validId))),
          ]),
          policy: _OneCandidateFailingPolicy(),
        ).recommend(_trip());

        expect(package.ranking.ranked.map((item) => item.destinationId), [
          validId,
        ]);
        expect(package.ranking.excluded.single.destinationId, failedId);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(
          package.assessmentInputs[failedId]!.criterionScores.values,
          everyElement(isNull),
        );
        expect(
          package.diagnostics.any(
            (item) =>
                item.code == 'candidate_assessment_failed' &&
                item.destinationId == failedId,
          ),
          isTrue,
        );
        expect(package.status, CarsRecommendationRunStatus.partialEvidence);
      },
    );

    test(
      'no eligible destinations differs from eligible candidates lacking evidence',
      () async {
        final policy = _TestPolicy();
        final package = await _provider(
          source: _AssessmentSource([
            _record(
              _input(),
              eligibility: CarsRecommendationEligibilityInput(
                existsInDataset: true,
                approvalStatus: 'pending',
                accreditationStatus: 'accredited',
              ),
            ),
          ]),
          policy: policy,
        ).recommend(_trip());

        expect(
          package.status,
          CarsRecommendationRunStatus.noEligibleDestinations,
        );
        expect(package.ranking.ranked, isEmpty);
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.ineligible,
        );
        expect(package.diagnostics.single.code, 'destination_ineligible');
        expect(policy.invoked, isEmpty);
      },
    );

    test(
      'an empty source is not reported as zero eligible destinations',
      () async {
        final package = await _provider(
          source: _AssessmentSource(const []),
          policy: _TestPolicy(),
        ).recommend(_trip());

        expect(package.ranking.ranked, isEmpty);
        expect(package.ranking.excluded, isEmpty);
        expect(
          package.status,
          CarsRecommendationRunStatus.insufficientEvidence,
        );
      },
    );

    test(
      'invalid trip configuration and source failure have distinct provider errors',
      () async {
        final provider = _provider(
          source: _FailingAssessmentSource(),
          policy: _TestPolicy(),
        );
        await expectLater(
          provider.recommend(
            TripConfiguration(durationDays: 0, availableHoursPerDay: 0),
          ),
          throwsA(isA<CarsRecommendationConfigurationException>()),
        );
        await expectLater(
          provider.recommend(_trip()),
          throwsA(isA<CarsRecommendationProviderFailureException>()),
        );
      },
    );

    test(
      'production default remains unavailable and yields no fabricated package',
      () async {
        await expectLater(
          const UnavailableCarsRecommendationProvider().recommend(_trip()),
          throwsA(isA<CarsRecommendationUnavailableException>()),
        );
      },
    );
  });
}

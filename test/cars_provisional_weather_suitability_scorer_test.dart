import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_provisional_weather_suitability_scorer.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

void main() {
  const scorer = CarsProvisionalWeatherSuitabilityScorer();
  const destinationLocation = WeatherLocation(
    latitude: 7.1,
    longitude: 125.6,
    label: 'Destination',
  );
  final assessedAt = DateTime.utc(2026, 11, 28, 4);
  final intendedVisitAt = DateTime.utc(2026, 11, 28, 6);

  WeatherForecastPoint point({
    DateTime? forecastAt,
    String condition = 'Rain',
  }) => WeatherForecastPoint(
    forecastAtUtc: forecastAt ?? DateTime.utc(2026, 11, 28, 6),
    temperature: 27.5,
    conditionId: 500,
    conditionMain: condition,
    description: 'light rain',
  );

  WeatherForecastResult forecast({
    WeatherForecastCoverage coverage = WeatherForecastCoverage.available,
    List<WeatherForecastPoint>? points,
    WeatherLocation requestedLocation = destinationLocation,
    DateTime? retrievedAt,
    DateTime? startDate,
    DateTime? endDate,
  }) => WeatherForecastResult(
    requestedLocation: requestedLocation,
    providerLatitude: 7.1,
    providerLongitude: 125.6,
    providerLocationName: 'Samal',
    providerCountryCode: 'PH',
    providerTimezoneOffsetSeconds: 28800,
    requestedStartDate: startDate ?? DateTime.utc(2026, 11, 28),
    requestedEndDate: endDate ?? DateTime.utc(2026, 11, 28),
    units: WeatherUnits.metric,
    retrievedAt: retrievedAt ?? assessedAt.subtract(const Duration(hours: 1)),
    points: points ?? [point()],
    coverage: coverage,
    uncoveredDates: const [],
  );

  CarsPreparedCriterionInput prepared(
    WeatherForecastResult? weather, {
    CarsAssessmentInputStatus? status,
  }) => CarsPreparedCriterionInput(
    criterion: CarsCriterion.weatherSuitability,
    inputStatus:
        status ??
        (weather == null
            ? CarsAssessmentInputStatus.unavailable
            : switch (weather.coverage) {
                WeatherForecastCoverage.available =>
                  CarsAssessmentInputStatus.available,
                WeatherForecastCoverage.partial =>
                  CarsAssessmentInputStatus.insufficientData,
                WeatherForecastCoverage.stale =>
                  CarsAssessmentInputStatus.stale,
                WeatherForecastCoverage.unavailable =>
                  CarsAssessmentInputStatus.unavailable,
              }),
    evidence: weather,
    explanation: 'test forecast evidence',
    approvedRuleReference: null,
    scoreStatus: CarsScorePreparationStatus.noApprovedRule,
    criterionScore: null,
  );

  List<CarsWeatherActivityRequirementEvidence> requirements({
    List<String> activityIds = const ['activity-beach'],
    Object? requirement = 'activity-specific requirement',
    String source = 'reviewed activity source',
    DateTime? retrievedAt,
    DateTime? freshUntil,
  }) => [
    for (final activityId in activityIds)
      CarsWeatherActivityRequirementEvidence(
        activityIdentifier: activityId,
        requirement: requirement ?? const Object(),
        sourceReference: source,
        retrievedAt:
            retrievedAt ?? assessedAt.subtract(const Duration(days: 1)),
        freshUntil: freshUntil ?? assessedAt.add(const Duration(days: 1)),
      ),
  ];

  CarsProvisionalWeatherSuitabilityScore score({
    WeatherForecastResult? weather,
    CarsAssessmentInputStatus? inputStatus,
    List<CarsWeatherActivityRequirementEvidence>? activityRequirements,
    bool useDefaultRequirements = true,
    CarsWeatherSuitabilityScoringPolicy? policy,
    WeatherLocation expectedLocation = destinationLocation,
    DateTime? visitAt,
  }) => scorer.score(
    prepared: prepared(weather, status: inputStatus),
    expectedDestinationLocation: expectedLocation,
    activityRequirements: useDefaultRequirements
        ? activityRequirements ?? requirements()
        : activityRequirements,
    intendedVisitAt: visitAt ?? intendedVisitAt,
    assessedAt: assessedAt,
    policy: policy,
  );

  test('qualified forecast yields no score without an explicit policy', () {
    final result = score(weather: forecast());

    expect(result.status, CarsWeatherSuitabilityScoreStatus.noScoringPolicy);
    expect(result.score, isNull);
    expect(result.isProvisional, isTrue);
    expect(result.evidence!.forecast.points.single.conditionMain, 'Rain');
    expect(result.evidence!.intendedVisitAt, intendedVisitAt);
    expect(
      result.evidence!.activityRequirements.single.activityIdentifier,
      'activity-beach',
    );
  });

  test('missing forecast is unavailable, not unsuitable weather', () {
    final result = score(weather: null);

    expect(
      result.status,
      CarsWeatherSuitabilityScoreStatus.unavailableForecast,
    );
    expect(result.score, isNull);
  });

  test('stale and incomplete forecast coverage remain distinct', () {
    final stale = score(
      weather: forecast(coverage: WeatherForecastCoverage.stale),
    );
    final partial = score(
      weather: forecast(coverage: WeatherForecastCoverage.partial),
    );

    expect(stale.status, CarsWeatherSuitabilityScoreStatus.staleForecast);
    expect(
      partial.status,
      CarsWeatherSuitabilityScoreStatus.incompleteForecast,
    );
  });

  test('forecast that elapsed after preparation is stale', () {
    final elapsed = score(
      weather: forecast(
        points: [
          point(forecastAt: assessedAt.subtract(const Duration(minutes: 1))),
        ],
      ),
    );

    expect(elapsed.status, CarsWeatherSuitabilityScoreStatus.staleForecast);
  });

  test('visit date outside forecast coverage is unavailable', () {
    final result = score(
      weather: forecast(),
      visitAt: DateTime.utc(2026, 11, 29, 6),
    );

    expect(result.status, CarsWeatherSuitabilityScoreStatus.incompleteForecast);
    expect(result.score, isNull);
  });

  test(
    'origin or unrelated-location forecast cannot score destination weather',
    () {
      final result = score(
        weather: forecast(
          requestedLocation: const WeatherLocation(
            latitude: 7.0,
            longitude: 125.5,
            label: 'Trip origin',
          ),
        ),
      );

      expect(
        result.status,
        CarsWeatherSuitabilityScoreStatus.destinationLocationMismatch,
      );
    },
  );

  test('missing activity weather requirements cannot produce a score', () {
    final result = score(
      weather: forecast(),
      activityRequirements: const [],
      useDefaultRequirements: false,
    );

    expect(
      result.status,
      CarsWeatherSuitabilityScoreStatus.activityRequirementsUnavailable,
    );
    expect(result.score, isNull);
  });

  test('stale activity requirements remain unavailable for scoring', () {
    final result = score(
      weather: forecast(),
      activityRequirements: requirements(
        freshUntil: assessedAt.subtract(const Duration(seconds: 1)),
      ),
    );

    expect(
      result.status,
      CarsWeatherSuitabilityScoreStatus.staleActivityRequirements,
    );
  });

  test('approved suitability categories map to 1, 0.5, and 0', () {
    final cases = {
      CarsProvisionalWeatherSuitabilityScorer.suitableScore: 1.0,
      CarsProvisionalWeatherSuitabilityScorer.cautionScore: 0.5,
      CarsProvisionalWeatherSuitabilityScorer.unsuitableScore: 0.0,
    };

    for (final entry in cases.entries) {
      final result = score(
        weather: forecast(),
        policy: _TestPolicy(scoresByActivity: {'activity-beach': entry.key}),
      );

      expect(result.status, CarsWeatherSuitabilityScoreStatus.scored);
      expect(result.score, entry.value);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
    }
  });

  test('multiple relevant published activities are averaged', () {
    final policy = _TestPolicy(
      scoresByActivity: {'activity-beach': 1.0, 'activity-hike': 0.0},
    );
    final result = score(
      weather: forecast(),
      activityRequirements: requirements(
        activityIds: const ['activity-beach', 'activity-hike'],
      ),
      policy: policy,
    );

    expect(result.status, CarsWeatherSuitabilityScoreStatus.scored);
    expect(result.score, 0.5);
    expect(policy.received!.activityRequirements, hasLength(2));
    expect(policy.received!.intendedVisitAt, intendedVisitAt);
  });

  test('incomplete activity-to-weather mapping produces no score', () {
    final result = score(
      weather: forecast(),
      activityRequirements: requirements(
        activityIds: const ['activity-beach', 'activity-hike'],
      ),
      policy: _TestPolicy(scoresByActivity: {'activity-beach': 1.0}),
    );

    expect(
      result.status,
      CarsWeatherSuitabilityScoreStatus.incompleteActivityMapping,
    );
    expect(result.score, isNull);
  });

  test(
    'invalid, non-category, NaN, and infinite policy values are rejected',
    () {
      for (final value in [1.01, 0.25, double.nan, double.infinity]) {
        final result = score(
          weather: forecast(),
          policy: _TestPolicy(scoresByActivity: {'activity-beach': value}),
        );

        expect(
          result.status,
          CarsWeatherSuitabilityScoreStatus.invalidPolicyOutput,
        );
        expect(result.score, isNull);
      }
    },
  );

  test('unavailable policy classification is distinct from genuine zero', () {
    final unavailable = score(
      weather: forecast(),
      policy: _TestPolicy(scoresByActivity: null),
    );
    final unsuitable = score(
      weather: forecast(),
      policy: _TestPolicy(scoresByActivity: {'activity-beach': 0.0}),
    );

    expect(
      unavailable.status,
      CarsWeatherSuitabilityScoreStatus.insufficientEvidence,
    );
    expect(unavailable.score, isNull);
    expect(unsuitable.status, CarsWeatherSuitabilityScoreStatus.scored);
    expect(unsuitable.score, 0.0);
  });

  test('valid result preserves forecast and requirement provenance', () {
    final sourceForecast = forecast();
    final policy = _TestPolicy(scoresByActivity: {'activity-beach': 0.5});
    final result = score(weather: sourceForecast, policy: policy);

    expect(result.status, CarsWeatherSuitabilityScoreStatus.scored);
    expect(result.score, 0.5);
    expect(result.policyId, 'test-weather-policy');
    expect(policy.received!.forecast, same(sourceForecast));
    expect(policy.received!.forecast.retrievedAt, sourceForecast.retrievedAt);
    expect(
      policy.received!.forecast.requestedLocation.latitude,
      destinationLocation.latitude,
    );
    expect(
      policy.received!.activityRequirements.single.sourceReference,
      'reviewed activity source',
    );
    expect(
      policy.received!.activityRequirements.single.retrievedAt,
      assessedAt.subtract(const Duration(days: 1)),
    );
  });
}

class _TestPolicy implements CarsWeatherSuitabilityScoringPolicy {
  final Map<String, double>? scoresByActivity;
  CarsWeatherSuitabilityEvidence? received;

  _TestPolicy({required this.scoresByActivity});

  @override
  String get policyId => 'test-weather-policy';

  @override
  Map<String, double>? scoreByActivity(
    CarsWeatherSuitabilityEvidence evidence,
  ) {
    received = evidence;
    return scoresByActivity;
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_provisional_available_time_scorer.dart';
import 'package:samal_nav/algorithms/cars_provisional_travel_distance_scorer.dart';
import 'package:samal_nav/algorithms/cars_provisional_weather_suitability_scorer.dart';
import 'package:samal_nav/algorithms/cars_rating_budget_time_recommendation_adapter.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/cars_destination_weather_evidence_adapter.dart';
import 'package:samal_nav/algorithms/cars_weather_osrm_evidence_adapter.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/services/cars_recommendation_provider.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

void main() {
  final assessedAt = DateTime.utc(2026, 12, 1);
  const destination = DestinationRecord(
    id: 'destination-uuid',
    name: 'Synthetic destination',
    location: 'Samal',
    lat: 7.1,
    lng: 125.7,
    category: 'Synthetic',
    rating: null,
    status: 'active',
    isVerified: true,
    source: DestinationRecordSource.database,
    hasUsableCoordinates: true,
  );
  final trip = TripConfiguration(
    startDate: DateTime.utc(2026, 12, 3),
    durationDays: 1,
    availableHoursPerDay: 8,
    budgetMinimum: 0,
    budgetMaximum: 100,
    budgetBasis: BudgetBasis.perPerson,
    currency: 'PHP',
    totalGroupSize: 1,
    childrenCount: 0,
    eldersCount: 0,
    origin: const TripOrigin(latitude: 7, longitude: 125.5),
    travelMode: PreferredTravelMode.car,
  );

  CarsAvailableTimeEvidence availableTime([
    String candidateIdentifier = 'destination-uuid',
  ]) => CarsAvailableTimeEvidence(
    candidateDestinationIdentifier: candidateIdentifier,
    selectedOrigin: trip.origin,
    candidateDestinationCoordinates: const TravelCoordinate(7.1, 125.7),
    selectedTravelMode: PreferredTravelMode.car,
    tripStartDate: DateTime.utc(2026, 12, 3),
    tripEndDate: DateTime.utc(2026, 12, 3),
    tripDurationDays: 1,
    intendedVisitDayNumber: 1,
    intendedVisitDate: DateTime.utc(2026, 12, 3),
    dailyAllocations: [
      CarsDailyAvailableTimeEvidence(
        dayNumber: 1,
        date: DateTime.utc(2026, 12, 3),
        availableDuration: 240,
        durationUnit: CarsTimeDurationUnit.minutes,
        sourceReference: 'synthetic:tourist-allocation',
        recordedAt: DateTime.utc(2026, 12, 1),
      ),
    ],
    routeEvidence: null,
    visitDurationEvidence: CarsCandidateVisitDurationEvidence(
      candidateDestinationIdentifier: candidateIdentifier,
      duration: 45,
      durationUnit: CarsTimeDurationUnit.minutes,
      sourceReference: 'synthetic:verified-visit-duration',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.verified,
      evidenceAt: DateTime.utc(2026, 11, 30),
      retrievedAt: DateTime.utc(2026, 11, 30),
      validUntil: null,
    ),
    assessedAt: assessedAt,
  );

  test(
    'weather adapter preserves destination and approved activity evidence',
    () async {
      final response = {
        'cod': '200',
        'city': {
          'coord': {'lat': 7.1, 'lon': 125.7},
          'timezone': 0,
          'name': 'Synthetic provider place',
          'country': 'PH',
        },
        'list': [
          {
            'dt':
                DateTime.utc(2026, 12, 3, 4, 30).millisecondsSinceEpoch ~/ 1000,
            'main': {'temp': 28.0},
            'weather': [
              {'id': 800, 'main': 'Clear', 'description': 'clear'},
            ],
          },
        ],
      };
      final service = OpenWeatherMapService(
        apiKey: 'synthetic-test-key',
        clock: () => assessedAt,
        client: MockClient(
          (_) async => http.Response(jsonEncode(response), 200),
        ),
      );
      addTearDown(service.close);
      final adapter = CarsWeatherEvidenceAdapter(
        forecastAdapter: CarsDestinationWeatherEvidenceAdapter(
          service: service,
        ),
        activityCatalog: _ActivityCatalog(),
        visitWindowSource: _VisitWindow(),
        forecastQualification: const _ForecastQualification(),
      );
      final result = await adapter.load(
        destination: destination,
        trip: trip,
        interest: CarsInterestActivityMatchAssessment(
          status: CarsInterestActivityMatchStatus.noPreferenceSelected,
          preferencesConfirmed: true,
          preferencesConfirmedAt: DateTime.utc(2026, 11, 30),
          assessedAt: assessedAt,
        ),
        assessedAt: assessedAt,
      );

      expect(result.status, CarsAssessmentInputStatus.available);
      expect(
        result.evidence!.assessment.forecast.requestedLocation.latitude,
        7.1,
      );
      expect(
        result
            .evidence!
            .assessment
            .activityRequirements
            .single
            .activityIdentifier,
        'activity-uuid',
      );
      expect(
        result.evidence!.assessment.activityRequirements.single.sourceReference,
        'synthetic:weather-requirement@v1',
      );
      expect(
        result.evidence!.assessment.assessmentWindowStart,
        DateTime.utc(2026, 12, 3, 4),
      );
    },
  );

  test('missing activity-specific weather requirement fails closed', () async {
    final service = OpenWeatherMapService(
      apiKey: 'synthetic-test-key',
      clock: () => assessedAt,
      client: MockClient(
        (_) async => throw StateError('forecast should not be requested'),
      ),
    );
    addTearDown(service.close);
    final result =
        await CarsWeatherEvidenceAdapter(
          forecastAdapter: CarsDestinationWeatherEvidenceAdapter(
            service: service,
          ),
          activityCatalog: _ActivityCatalog(requirement: null),
          visitWindowSource: _VisitWindow(),
          forecastQualification: const _ForecastQualification(),
        ).load(
          destination: destination,
          trip: trip,
          interest: CarsInterestActivityMatchAssessment(
            status: CarsInterestActivityMatchStatus.noPreferenceSelected,
            preferencesConfirmed: true,
            preferencesConfirmedAt: DateTime.utc(2026, 11, 30),
            assessedAt: assessedAt,
          ),
          assessedAt: assessedAt,
        );
    expect(result.status, CarsAssessmentInputStatus.insufficientData);
    expect(result.evidence, isNull);
    expect(result.reason, contains('approved, current weather requirement'));
  });

  test(
    'one qualified OSRM result is shared by distance and available time',
    () async {
      final provider = _RouteProvider(assessedAt);
      final adapter = CarsOsrmCandidateRouteEvidenceAdapter(
        provider: provider,
        freshnessPolicy: _FreshRoutePolicy(),
        profileForMode: (mode) =>
            mode == PreferredTravelMode.car ? 'car' : null,
        thresholdFor: (_, _) => const CarsDistanceThreshold(
          value: 10,
          unit: CarsDistanceUnit.kilometers,
        ),
      );
      final result = await adapter.load(
        destination: destination,
        trip: trip,
        availableTime: availableTime(),
        assessedAt: assessedAt,
      );

      expect(provider.calls, 1);
      expect(provider.lastRequest!.from.latitude, 7);
      expect(provider.lastRequest!.to.longitude, 125.7);
      expect(
        provider.lastRequest!.candidateDestinationIdentifier,
        destination.id,
      );
      expect(result.routeLeg.routeDistanceKm, 4.5);
      expect(result.status, CarsOsrmCandidateRouteEvidenceStatus.qualified);
      expect(result.routeLeg.estimatedTravelMinutes, 20);
      expect(result.routeLeg.straightLineKm, isNull);
      expect(result.availableTimeEvidence!.routeEvidence!.duration, 20);
      expect(
        result.availableTimeEvidence!.routeEvidence!.qualification,
        CarsTimeEvidenceQualification.verified,
      );
      expect(
        identical(
          result.travelAssessment.days.single.legs.single,
          result.routeLeg,
        ),
        isTrue,
      );
      expect(result.threshold!.value, 10);
    },
  );

  test(
    'routing failure leaves distance and time route evidence unavailable',
    () async {
      final result =
          await CarsOsrmCandidateRouteEvidenceAdapter(
            provider: _RouteProvider(
              assessedAt,
              status: TravelRouteResultStatus.noRoute,
            ),
            freshnessPolicy: _FreshRoutePolicy(),
            profileForMode: (mode) =>
                mode == PreferredTravelMode.car ? 'car' : null,
            thresholdFor: (_, _) => null,
          ).load(
            destination: destination,
            trip: trip,
            availableTime: availableTime(),
            assessedAt: assessedAt,
          );
      expect(result.routeLeg.state, TravelEstimateState.unavailable);
      expect(result.routeLeg.routeDistanceKm, isNull);
      expect(result.availableTimeEvidence!.routeEvidence, isNull);
      expect(result.result.status, TravelRouteResultStatus.noRoute);
      expect(result.status, CarsOsrmCandidateRouteEvidenceStatus.noRoute);
    },
  );

  test(
    'assessment source attaches weather and shares the route for distance and time',
    () async {
      final service = OpenWeatherMapService(
        apiKey: 'synthetic-test-key',
        clock: () => assessedAt,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'cod': '200',
              'city': {
                'coord': {'lat': 7.1, 'lon': 125.7},
                'timezone': 0,
                'name': 'Synthetic provider place',
                'country': 'PH',
              },
              'list': [
                {
                  'dt':
                      DateTime.utc(2026, 12, 3, 4, 30).millisecondsSinceEpoch ~/
                      1000,
                  'main': {'temp': 28.0},
                  'weather': [
                    {'id': 800, 'main': 'Clear', 'description': 'clear'},
                  ],
                },
              ],
            }),
            200,
          ),
        ),
      );
      addTearDown(service.close);
      final routeProvider = _RouteProvider(assessedAt);
      final base = _StaticAssessmentSource(
        CarsRecommendationAssessmentRecord(
          assessmentInput: CarsAssessmentPreparationInput(
            destination: destination,
            interestActivityMatch: CarsInterestActivityMatchAssessment(
              status: CarsInterestActivityMatchStatus.noPreferenceSelected,
              preferencesConfirmed: true,
              preferencesConfirmedAt: DateTime.utc(2026, 11, 30),
              assessedAt: assessedAt,
            ),
            preferencesConfirmed: true,
            weather: null,
            budget: null,
            travel: null,
            availableTimeEvidence: availableTime(),
            assessedAt: assessedAt,
          ),
          eligibility: CarsRecommendationEligibilityInput(
            existsInDataset: true,
            approvalStatus: 'approved',
            accreditationStatus: null,
            accreditationRequired: false,
            supportedSuitabilityCodes: const {},
            requiredSuitabilityCodes: const {},
          ),
        ),
      );
      final source = CarsWeatherOsrmRecommendationAssessmentSource(
        baseSource: base,
        weatherAdapter: CarsWeatherEvidenceAdapter(
          forecastAdapter: CarsDestinationWeatherEvidenceAdapter(
            service: service,
          ),
          activityCatalog: _ActivityCatalog(),
          visitWindowSource: _VisitWindow(),
          forecastQualification: const _ForecastQualification(),
        ),
        routeAdapter: CarsOsrmCandidateRouteEvidenceAdapter(
          provider: routeProvider,
          freshnessPolicy: _FreshRoutePolicy(),
          profileForMode: (mode) =>
              mode == PreferredTravelMode.car ? 'car' : null,
          thresholdFor: (_, _) => const CarsDistanceThreshold(
            value: 10,
            unit: CarsDistanceUnit.kilometers,
          ),
        ),
        clock: () => assessedAt,
      );

      final record = (await source.loadAssessments(trip)).single;
      final input = record.assessmentInput;
      expect(routeProvider.calls, 1);
      expect(record.eligibility, same(base.record.eligibility));
      expect(input.weatherSuitabilityEvidence, isNotNull);
      expect(
        input.distanceEvidence!.routeEstimate,
        same(input.availableTimeEvidence!.routeEvidence!.sourceEstimate),
      );
      expect(input.distanceEvidence!.routeEstimate!.providerIdentifier, 'osrm');

      final prepared = const CarsAssessmentInputPreparer().prepare(input);
      final distanceInput =
          prepared.criteria[CarsCriterion.travelDistanceSuitability]!;
      final distanceTravelInput = CarsPreparedCriterionInput(
        criterion: CarsCriterion.travelDistanceSuitability,
        inputStatus: distanceInput.inputStatus,
        evidence: input.distanceEvidence!.travel,
        explanation: distanceInput.explanation,
        approvedRuleReference: null,
        scoreStatus: distanceInput.scoreStatus,
        criterionScore: null,
      );
      final distance = const CarsProvisionalTravelDistanceScorer().score(
        prepared: distanceTravelInput,
        routeLeg: input.distanceEvidence!.routeLeg,
        dMax: input.distanceEvidence!.threshold,
        assessedAt: assessedAt,
      );
      expect(distance.score, closeTo(0.55, 1e-12));

      final timeInput =
          prepared.criteria[CarsCriterion.availableTravelTimeCompatibility]!;
      final time = const CarsProvisionalAvailableTimeScorer().score(
        prepared: timeInput,
        assessedAt: assessedAt,
      );
      expect(time.score, 1);

      final weatherInput = prepared.criteria[CarsCriterion.weatherSuitability]!;
      final weather = const CarsProvisionalWeatherSuitabilityScorer().score(
        prepared: weatherInput,
        expectedDestinationLocation: const WeatherLocation(
          latitude: 7.1,
          longitude: 125.7,
        ),
        activityRequirements:
            input.weatherSuitabilityEvidence!.assessment.activityRequirements,
        intendedVisitAt:
            input.weatherSuitabilityEvidence!.assessment.intendedVisitAt,
        assessedAt: assessedAt,
        policy: const _CautionWeatherPolicy(),
      );
      expect(weather.score, 0.5);
      expect(
        weather.evidence!.activityRequirements.single.approvalReference,
        'synthetic:approval',
      );
    },
  );

  test(
    'complete synthetic CARS run ranks only the candidate with all evidence',
    () async {
      const candidateA = '123e4567-e89b-42d3-a456-426614174000';
      const candidateB = '123e4567-e89b-42d3-a456-426614174001';
      final eligibleDestination = _ratedDestination(candidateA, 4);
      final missingWeatherDestination = _ratedDestination(candidateB, 5);
      CarsInterestActivityMatchAssessment noPreference() =>
          CarsInterestActivityMatchAssessment(
            status: CarsInterestActivityMatchStatus.noPreferenceSelected,
            preferencesConfirmed: true,
            preferencesConfirmedAt: DateTime.utc(2026, 11, 30),
            assessedAt: assessedAt,
          );
      CarsRecommendationAssessmentRecord recordFor(DestinationRecord item) {
        return CarsRecommendationAssessmentRecord(
          assessmentInput: CarsAssessmentPreparationInput(
            destination: item,
            interestActivityMatch: noPreference(),
            preferencesConfirmed: true,
            weather: null,
            budget: null,
            budgetVisitEvidence: _budgetEvidence(item.id),
            travel: null,
            availableTimeEvidence: availableTime(item.id),
            assessedAt: assessedAt,
          ),
          eligibility: CarsRecommendationEligibilityInput(
            existsInDataset: true,
            approvalStatus: 'approved',
            accreditationStatus: null,
            accreditationRequired: false,
            supportedSuitabilityCodes: const {},
            requiredSuitabilityCodes: const {},
          ),
        );
      }

      final weather = OpenWeatherMapService(
        apiKey: 'synthetic-test-key',
        clock: () => assessedAt,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'cod': '200',
              'city': {
                'coord': {'lat': 7.1, 'lon': 125.7},
                'timezone': 0,
                'name': 'Synthetic provider place',
                'country': 'PH',
              },
              'list': [
                {
                  'dt':
                      DateTime.utc(2026, 12, 3, 4, 30).millisecondsSinceEpoch ~/
                      1000,
                  'main': {'temp': 28.0},
                  'weather': [
                    {'id': 800, 'main': 'Clear', 'description': 'clear'},
                  ],
                },
              ],
            }),
            200,
          ),
        ),
      );
      addTearDown(weather.close);
      final routeProvider = _RouteProvider(assessedAt);
      final source = CarsWeatherOsrmRecommendationAssessmentSource(
        baseSource: _ListAssessmentSource([
          recordFor(eligibleDestination),
          recordFor(missingWeatherDestination),
        ]),
        weatherAdapter: CarsWeatherEvidenceAdapter(
          forecastAdapter: CarsDestinationWeatherEvidenceAdapter(
            service: weather,
          ),
          activityCatalog: _ActivityCatalog(missingRequirementFor: candidateB),
          visitWindowSource: _VisitWindow(),
          forecastQualification: const _ForecastQualification(),
        ),
        routeAdapter: CarsOsrmCandidateRouteEvidenceAdapter(
          provider: routeProvider,
          freshnessPolicy: _FreshRoutePolicy(),
          profileForMode: (mode) =>
              mode == PreferredTravelMode.car ? 'car' : null,
          thresholdFor: (_, _) => const CarsDistanceThreshold(
            value: 10,
            unit: CarsDistanceUnit.kilometers,
            sourceReference: 'synthetic:explicit-dmax',
            version: 'fixture-v1',
          ),
        ),
        clock: () => assessedAt,
      );
      final provider =
          PreparedCarsRecommendationProvider.withOperationalWeights(
            source: source,
            eligibilityPolicy: CarsEligibilityPolicy(
              approvedStatuses: const {'approved'},
              accreditedStatuses: const {'accredited'},
            ),
            scoringPolicy: const CarsOwnerOperationalScoringPolicy(
              authoritativeRatingSource: 'synthetic:verified-rating-source',
              weatherPolicy: _CautionWeatherPolicy(),
            ),
            createRunId: () => 'synthetic-task-101d-run',
          );

      final package = await provider.recommend(trip);
      final timeDiagnostic = const CarsProvisionalAvailableTimeScorer().score(
        prepared: package
            .assessmentInputs[candidateA]!
            .criteria[CarsCriterion.availableTravelTimeCompatibility]!,
        assessedAt: assessedAt,
      );
      expect(
        package.ranking.ranked,
        hasLength(1),
        reason:
            '${package.ranking.excluded.map((item) => '${item.destinationId}: ${item.missingCriteria} ${item.explanation}').join(' | ')} | time-score=${timeDiagnostic.explanation}',
      );
      final ranked = package.ranking.ranked.single;
      expect(ranked.destinationId, candidateA);
      expect(ranked.criterionScores, {
        CarsCriterion.interestActivityMatch: 1.0,
        CarsCriterion.publicDestinationRating: 0.8,
        CarsCriterion.weatherSuitability: 0.5,
        CarsCriterion.budgetCompatibility: 1.0,
        CarsCriterion.travelDistanceSuitability: 0.55,
        CarsCriterion.availableTravelTimeCompatibility: 1.0,
      });
      expect(ranked.weightedContributions, {
        CarsCriterion.interestActivityMatch: closeTo(0.1548, 1e-12),
        CarsCriterion.publicDestinationRating: closeTo(0.13744, 1e-12),
        CarsCriterion.weatherSuitability: closeTo(0.08475, 1e-12),
        CarsCriterion.budgetCompatibility: closeTo(0.1785, 1e-12),
        CarsCriterion.travelDistanceSuitability: closeTo(0.089485, 1e-12),
        CarsCriterion.availableTravelTimeCompatibility: closeTo(0.1627, 1e-12),
      });
      expect(ranked.recommendationScore, closeTo(0.807675, 1e-12));
      expect(package.ranking.excluded.single.destinationId, candidateB);
      expect(
        package.ranking.excluded.single.outcome,
        CarsCandidateOutcome.insufficientData,
      );
      expect(routeProvider.calls, 2);
    },
  );
}

class _ActivityCatalog implements CarsWeatherActivityCatalogSource {
  final Object? requirement;
  final String? missingRequirementFor;
  _ActivityCatalog({
    this.requirement = 'activity weather requirements',
    this.missingRequirementFor,
  });

  @override
  Future<CarsWeatherActivityCatalogSnapshot> loadForDestination(
    String id,
  ) async => CarsWeatherActivityCatalogSnapshot(
    destinationIdentifier: id,
    sourceReference: 'synthetic:activity-catalog',
    retrievedAt: DateTime.utc(2026, 12, 1),
    freshUntil: DateTime.utc(2026, 12, 4),
    retrievalComplete: true,
    paginationComplete: true,
    activities: [
      CarsWeatherActivityRequirementRecord(
        activityIdentifier: 'activity-uuid',
        destinationIdentifier: id,
        requirement: id == missingRequirementFor ? null : requirement,
        isActive: true,
        isPublished: true,
        sourceReference: 'synthetic:weather-requirement',
        version: 'v1',
        approvalStatus: 'approved',
        approvalReference: 'synthetic:approval',
        retrievedAt: DateTime.utc(2026, 12, 1),
        freshUntil: DateTime.utc(2026, 12, 4),
      ),
    ],
  );
}

class _VisitWindow implements CarsWeatherVisitWindowSource {
  @override
  Future<CarsWeatherVisitWindow?> loadWindow({
    required DestinationRecord destination,
    required TripConfiguration trip,
  }) async => CarsWeatherVisitWindow(
    start: DateTime.utc(2026, 12, 3, 4),
    end: DateTime.utc(2026, 12, 3, 5),
    intendedVisitAt: DateTime.utc(2026, 12, 3, 4, 30),
  );
}

class _ForecastQualification implements CarsWeatherForecastQualificationPolicy {
  const _ForecastQualification();

  @override
  String get policyId => 'synthetic-weather-qualification-v1';

  @override
  bool qualifiesLocation({
    required WeatherForecastResult forecast,
    required DestinationRecord destination,
  }) =>
      forecast.providerLatitude == destination.lat &&
      forecast.providerLongitude == destination.lng;

  @override
  bool coversWindow({
    required WeatherForecastResult forecast,
    required CarsWeatherVisitWindow window,
  }) =>
      forecast.coverage == WeatherForecastCoverage.available &&
      forecast.points.any(
        (point) =>
            !point.forecastAtUtc.isBefore(window.start) &&
            point.forecastAtUtc.isBefore(window.end),
      );
}

class _FreshRoutePolicy implements CarsRouteFreshnessQualificationPolicy {
  @override
  String get policyId => 'synthetic-route-freshness-v1';

  @override
  bool qualifies(TravelRouteEstimate estimate, DateTime assessedAt) =>
      estimate.freshUntil != null && estimate.freshUntil!.isAfter(assessedAt);
}

class _RouteProvider implements TravelRoutingProvider {
  final DateTime now;
  final TravelRouteResultStatus status;
  int calls = 0;
  TravelRouteRequest? lastRequest;

  _RouteProvider(this.now, {this.status = TravelRouteResultStatus.available});

  @override
  bool supports(PreferredTravelMode mode) => mode == PreferredTravelMode.car;

  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    calls++;
    lastRequest = request;
    if (status != TravelRouteResultStatus.available) {
      return TravelRouteResult(
        status: status,
        request: request,
        message: 'no route',
      );
    }
    return TravelRouteResult(
      status: status,
      request: request,
      estimate: TravelRouteEstimate(
        mode: request.mode,
        routeDistanceKm: 4.5,
        durationMinutes: 20,
        source: 'synthetic OSRM route service',
        retrievedAt: now,
        freshUntil: now.add(const Duration(hours: 1)),
        providerIdentifier: 'osrm',
        endpoint: Uri.parse('https://example.invalid/route'),
        routingProfile: 'car',
        candidateDestinationIdentifier: request.candidateDestinationIdentifier,
        itineraryDate: request.itineraryDate,
        requestedFrom: request.from,
        requestedTo: request.to,
        providerDistanceMeters: 4500,
        providerDurationSeconds: 1200,
      ),
    );
  }
}

class _StaticAssessmentSource implements CarsRecommendationAssessmentSource {
  final CarsRecommendationAssessmentRecord record;

  _StaticAssessmentSource(this.record);

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async => [record];
}

class _ListAssessmentSource implements CarsRecommendationAssessmentSource {
  final List<CarsRecommendationAssessmentRecord> records;
  _ListAssessmentSource(this.records);

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async => records;
}

DestinationRecord _ratedDestination(String id, double rating) =>
    DestinationRecord(
      id: id,
      name: id,
      location: 'Synthetic Samal destination',
      lat: 7.1,
      lng: 125.7,
      category: 'Synthetic',
      rating: rating,
      ratingDataState: DestinationRatingDataState.available,
      ratingVerification: DestinationRatingVerification.verified,
      ratingSource: 'synthetic:verified-rating-source',
      ratingRetrievedAt: DateTime.utc(2026, 11, 30),
      ratingFreshUntil: DateTime.utc(2026, 12, 10),
      status: 'active',
      isVerified: true,
      source: DestinationRecordSource.database,
      hasUsableCoordinates: true,
    );

CarsBudgetVisitEvidenceInput _budgetEvidence(String id) =>
    CarsBudgetVisitEvidenceInput(
      trip: TripConfiguration(
        startDate: DateTime.utc(2026, 12, 3),
        durationDays: 1,
        availableHoursPerDay: 8,
        budgetMinimum: 0,
        budgetMaximum: 100,
        budgetBasis: BudgetBasis.perPerson,
        currency: 'PHP',
        totalGroupSize: 1,
        childrenCount: 0,
        eldersCount: 0,
        origin: const TripOrigin(latitude: 7, longitude: 125.5),
        travelMode: PreferredTravelMode.car,
      ),
      perPersonBudget: 100,
      currency: 'PHP',
      sourceReference: 'synthetic:tourist-budget-input',
      retrievedAt: DateTime.utc(2026, 12, 1),
      freshUntil: DateTime.utc(2026, 12, 4),
      costs: [
        BudgetCostItem(
          id: 'mandatory-cost-$id',
          component: BudgetCostComponent.entrance,
          amount: 50,
          currency: 'PHP',
          pricingUnit: BudgetPricingUnit.perPerson,
          verification: BudgetPriceVerification.verified,
          source: 'synthetic:verified-price-list',
          retrievedAt: DateTime.utc(2026, 11, 30),
          freshUntil: DateTime.utc(2026, 12, 4),
          mandatory: true,
        ),
      ],
      coverage: {
        BudgetCostComponent.entrance: BudgetComponentCoverage(
          disposition: BudgetComponentDisposition.complete,
          verified: true,
          source: 'synthetic:cost-coverage',
          retrievedAt: DateTime.utc(2026, 11, 30),
          freshUntil: DateTime.utc(2026, 12, 4),
        ),
        BudgetCostComponent.activity: BudgetComponentCoverage(
          disposition: BudgetComponentDisposition.notRequired,
          verified: true,
          source: 'synthetic:cost-coverage',
          retrievedAt: DateTime.utc(2026, 11, 30),
          freshUntil: DateTime.utc(2026, 12, 4),
        ),
      },
      verifiedFreeEvidence: false,
      destinationIdentifier: id,
    );

class _CautionWeatherPolicy implements CarsWeatherSuitabilityScoringPolicy {
  const _CautionWeatherPolicy();

  @override
  String get policyId => 'synthetic-weather-policy-v1';

  @override
  Map<String, double>? scoreByActivity(
    CarsWeatherSuitabilityEvidence evidence,
  ) => {
    for (final item in evidence.activityRequirements)
      item.activityIdentifier: 0.5,
  };
}

/// This source must never be called in the missing-requirement test.

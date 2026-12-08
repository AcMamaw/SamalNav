import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_provisional_weather_suitability_scorer.dart';
import 'package:samal_nav/algorithms/cars_provisional_travel_distance_scorer.dart';
import 'package:samal_nav/algorithms/cars_rating_budget_time_recommendation_adapter.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/services/cars_recommendation_provider.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

void main() {
  final now = DateTime.utc(2026, 11, 28, 4);
  const origin = TripOrigin(latitude: 7, longitude: 125.5);
  const destinationLocation = WeatherLocation(
    latitude: 7.1,
    longitude: 125.6,
    label: 'Synthetic destination',
  );

  TripConfiguration trip() => TripConfiguration(
    startDate: DateTime.utc(2026, 11, 28),
    durationDays: 1,
    availableHoursPerDay: 8,
    budgetMaximum: 1000,
    budgetBasis: BudgetBasis.totalGroup,
    currency: 'PHP',
    totalGroupSize: 2,
    childrenCount: 0,
    eldersCount: 0,
    origin: origin,
    travelMode: PreferredTravelMode.car,
  );

  DestinationRecord destination(String id, double? rating) => DestinationRecord(
    id: id,
    name: id,
    location: 'Samal',
    lat: destinationLocation.latitude,
    lng: destinationLocation.longitude,
    category: 'Beach',
    rating: rating,
    ratingDataState: rating == null
        ? DestinationRatingDataState.missing
        : DestinationRatingDataState.available,
    ratingVerification: rating == null
        ? DestinationRatingVerification.unknown
        : DestinationRatingVerification.verified,
    ratingSource: rating == null ? null : 'configured-rating-source',
    ratingRetrievedAt: rating == null
        ? null
        : now.subtract(const Duration(days: 1)),
    ratingFreshUntil: rating == null ? null : now.add(const Duration(days: 20)),
    status: 'active',
    isVerified: true,
    source: DestinationRecordSource.database,
    hasUsableCoordinates: true,
  );

  TravelLegAssessment leg(String id, double distanceKm) => TravelLegAssessment(
    fromDestinationId: null,
    toDestinationId: id,
    kind: TravelLegKind.originToFirstStop,
    straightLineKm: 12,
    routeDistanceKm: distanceKm,
    estimatedTravelMinutes: 30,
    state: TravelEstimateState.available,
    explanation: 'Synthetic provider route evidence.',
    source: 'synthetic-osrm-provider',
    retrievedAt: now.subtract(const Duration(minutes: 2)),
  );

  CarsTravelAssessment travelAssessment(TravelLegAssessment routeLeg) =>
      CarsTravelAssessment(
        days: [
          TravelDayAssessment(
            dayNumber: 1,
            itineraryDate: now,
            availableMinutes: 480,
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

  WeatherForecastResult forecast(String id) => WeatherForecastResult(
    requestedLocation: destinationLocation,
    providerLatitude: destinationLocation.latitude,
    providerLongitude: destinationLocation.longitude,
    providerLocationName: id,
    providerCountryCode: 'PH',
    providerTimezoneOffsetSeconds: 0,
    requestedStartDate: DateTime.utc(2026, 11, 28),
    requestedEndDate: DateTime.utc(2026, 11, 28),
    units: WeatherUnits.metric,
    retrievedAt: now.subtract(const Duration(minutes: 1)),
    points: [
      WeatherForecastPoint(
        forecastAtUtc: DateTime.utc(2026, 11, 28, 6),
        temperature: 27,
        conditionId: 800,
        conditionMain: 'Clear',
        description: 'clear',
      ),
    ],
    coverage: WeatherForecastCoverage.available,
    uncoveredDates: const [],
  );

  CarsAvailableTimeEvidence availableTime(String id, double available) {
    final destinationCoordinates = TravelCoordinate(
      destinationLocation.latitude,
      destinationLocation.longitude,
    );
    return CarsAvailableTimeEvidence(
      candidateDestinationIdentifier: id,
      selectedOrigin: origin,
      candidateDestinationCoordinates: destinationCoordinates,
      selectedTravelMode: PreferredTravelMode.car,
      tripStartDate: DateTime.utc(2026, 11, 28),
      tripEndDate: DateTime.utc(2026, 11, 28),
      tripDurationDays: 1,
      intendedVisitDayNumber: 1,
      intendedVisitDate: DateTime.utc(2026, 11, 28),
      dailyAllocations: [
        CarsDailyAvailableTimeEvidence(
          dayNumber: 1,
          date: DateTime.utc(2026, 11, 28),
          availableDuration: available,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'synthetic:tourist-day-allocation',
          recordedAt: now,
        ),
      ],
      routeEvidence: CarsCandidateRouteDurationEvidence(
        candidateDestinationIdentifier: id,
        originCoordinates: const TravelCoordinate(7, 125.5),
        destinationCoordinates: destinationCoordinates,
        travelMode: PreferredTravelMode.car,
        duration: 30,
        durationUnit: CarsTimeDurationUnit.minutes,
        providerIdentifier: 'synthetic-osrm-provider',
        sourceReference: 'synthetic:route:$id',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        retrievedAt: now.subtract(const Duration(minutes: 2)),
        validUntil: null,
      ),
      visitDurationEvidence: CarsCandidateVisitDurationEvidence(
        candidateDestinationIdentifier: id,
        duration: 30,
        durationUnit: CarsTimeDurationUnit.minutes,
        sourceReference: 'synthetic:verified-visit-duration',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        evidenceAt: now.subtract(const Duration(days: 1)),
        retrievedAt: now.subtract(const Duration(days: 1)),
        validUntil: null,
      ),
      assessedAt: now,
    );
  }

  CarsBudgetVisitEvidenceInput budget(String id, double perPersonBudget) =>
      CarsBudgetVisitEvidenceInput(
        destinationIdentifier: id,
        trip: trip(),
        perPersonBudget: perPersonBudget,
        currency: 'PHP',
        sourceReference: 'synthetic:per-person-budget-input',
        retrievedAt: now.subtract(const Duration(minutes: 1)),
        freshUntil: now.add(const Duration(hours: 1)),
        costs: [
          BudgetCostItem(
            id: 'mandatory-package-$id',
            component: BudgetCostComponent.entrance,
            amount: 100,
            currency: 'PHP',
            pricingUnit: BudgetPricingUnit.perGroup,
            verification: BudgetPriceVerification.verified,
            source: 'synthetic:verified-price-list',
            retrievedAt: now.subtract(const Duration(hours: 1)),
            freshUntil: now.add(const Duration(days: 2)),
            mandatory: true,
          ),
        ],
        coverage: {
          for (final component in [
            BudgetCostComponent.entrance,
            BudgetCostComponent.activity,
          ])
            component: BudgetComponentCoverage(
              disposition: component == BudgetCostComponent.entrance
                  ? BudgetComponentDisposition.complete
                  : BudgetComponentDisposition.notRequired,
              verified: true,
              source: 'synthetic:mandatory-cost-completeness',
              retrievedAt: now.subtract(const Duration(hours: 1)),
              freshUntil: now.add(const Duration(days: 2)),
            ),
        },
        verifiedFreeEvidence: false,
      );

  CarsInterestActivityMatchAssessment interestActivity(String id) =>
      CarsInterestActivityMatchAssessment(
        status: CarsInterestActivityMatchStatus.matched,
        preferenceIdentifiers: const {'123e4567-e89b-12d3-a456-426614174000'},
        matchedPreferenceIdentifiers: const {
          '123e4567-e89b-12d3-a456-426614174000',
        },
        matchedActivityIdentifiers: {'activity-$id'},
        preferencesConfirmed: true,
        preferencesConfirmedAt: now.subtract(const Duration(days: 1)),
        mappingSourceReference: 'synthetic:reviewed-crosswalk',
        mappingVersion: 'fixture-v1',
        mappingWasAuthoritative: true,
        mappingEffectiveAt: now.subtract(const Duration(days: 10)),
        mappingApprovalStatus: 'approved',
        mappingApprovalReference: 'synthetic:approval-record',
        activityDestinationIdentifier: id,
        activitySourceReference: 'synthetic:published-activity-source',
        activityRecords: [
          CarsInterestActivityRecordEvidence(
            activityIdentifier: 'activity-$id',
            destinationIdentifier: id,
            categoryIdentifier: 'water_sport',
            isActive: true,
            isPublished: true,
          ),
        ],
        activityRetrievedAt: now.subtract(const Duration(hours: 1)),
        activityFreshUntil: now.add(const Duration(days: 1)),
        activityRetrievalComplete: true,
        activityPaginationComplete: true,
        assessedAt: now,
      );

  test(
    'Task 101C adapters feed all six qualified criteria through the existing provider',
    () async {
      final ids = ['destination-a', 'destination-b', 'destination-no-rating'];
      final destinations = {
        'destination-a': destination('destination-a', 4),
        'destination-b': destination('destination-b', 5),
        'destination-no-rating': destination('destination-no-rating', null),
      };
      final legs = {
        'destination-a': leg('destination-a', 5),
        'destination-b': leg('destination-b', 2),
        'destination-no-rating': leg('destination-no-rating', 3),
      };
      final records = [
        for (final id in ids)
          CarsRecommendationAssessmentRecord(
            assessmentInput: CarsAssessmentPreparationInput(
              destination: destinations[id]!,
              interestActivityMatch: interestActivity(id),
              preferencesConfirmed: true,
              weather: forecast(id),
              budget: null,
              travel: travelAssessment(legs[id]!),
              assessedAt: now,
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
      ];
      final baseSource = _FixedAssessmentSource(records);
      final supplemental = _SyntheticEvidenceSource(
        budget: budget,
        time: availableTime,
        forecast: forecast,
        routeLegs: legs,
        travel: travelAssessment,
        now: now,
      );
      final source = CarsRatingBudgetTimeRecommendationAssessmentSource(
        destinationEvidenceSource: baseSource,
        evidenceSource: supplemental,
        clock: () => now,
      );
      final provider =
          PreparedCarsRecommendationProvider.withOperationalWeights(
            source: source,
            eligibilityPolicy: CarsEligibilityPolicy(
              approvedStatuses: const {'approved'},
              accreditedStatuses: const {'accredited'},
            ),
            scoringPolicy: CarsOwnerOperationalScoringPolicy(
              authoritativeRatingSource: 'configured-rating-source',
              weatherPolicy: const _SyntheticWeatherPolicy(),
            ),
            createRunId: () => 'synthetic-run-id',
          );

      final package = await provider.recommend(trip());

      expect(package.ranking.ranked.map((item) => item.destinationId), [
        'destination-b',
        'destination-a',
      ]);
      expect(
        package.ranking.ranked.first.recommendationScore,
        closeTo(0.96746, 1e-12),
      );
      expect(
        package.ranking.ranked.last.recommendationScore,
        closeTo(0.54419, 1e-12),
      );
      expect(
        package.ranking.ranked.last.criterionScores![CarsCriterion
            .weatherSuitability],
        0,
      );
      expect(
        package.ranking.ranked.last.weightedContributions![CarsCriterion
            .publicDestinationRating],
        closeTo(0.13744, 1e-12),
      );
      expect(
        package.ranking.excluded.single.destinationId,
        'destination-no-rating',
      );
      expect(
        package.ranking.excluded.single.outcome,
        CarsCandidateOutcome.insufficientData,
      );
      expect(package.assessmentInputs['destination-a']!.criteria, hasLength(6));
      final ratingAssessment =
          CarsPublicRatingEvidenceAdapter(
            authoritativeSourceIdentifier: 'configured-rating-source',
          ).assess(
            prepared: package
                .assessmentInputs['destination-a']!
                .criteria[CarsCriterion.publicDestinationRating]!,
            assessedAt: now,
            weight: 0.1718,
          );
      expect(ratingAssessment.destinationIdentifier, 'destination-a');
      expect(ratingAssessment.rawRating, 4);
      expect(ratingAssessment.sourceIdentifier, 'configured-rating-source');
      expect(
        ratingAssessment.sourceRetrievedAt,
        now.subtract(const Duration(days: 1)),
      );
      expect(ratingAssessment.normalizedScore, 0.8);
      expect(ratingAssessment.weightedContribution, closeTo(0.13744, 1e-12));
      expect(
        package
            .assessmentInputs['destination-a']!
            .criteria[CarsCriterion.availableTravelTimeCompatibility]!
            .evidence,
        isA<CarsAvailableTimeEvidence>(),
      );
    },
  );
}

class _FixedAssessmentSource implements CarsRecommendationAssessmentSource {
  final List<CarsRecommendationAssessmentRecord> records;

  const _FixedAssessmentSource(this.records);

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async => records;
}

class _SyntheticEvidenceSource implements CarsRatingBudgetTimeEvidenceSource {
  final CarsBudgetVisitEvidenceInput Function(String, double) budget;
  final CarsAvailableTimeEvidence Function(String, double) time;
  final WeatherForecastResult Function(String) forecast;
  final Map<String, TravelLegAssessment> routeLegs;
  final CarsTravelAssessment Function(TravelLegAssessment) travel;
  final DateTime now;

  const _SyntheticEvidenceSource({
    required this.budget,
    required this.time,
    required this.forecast,
    required this.routeLegs,
    required this.travel,
    required this.now,
  });

  @override
  Future<CarsRatingBudgetTimeCandidateEvidence> loadForDestination({
    required DestinationRecord destination,
    required TripConfiguration trip,
    required DateTime assessedAt,
  }) async {
    final id = destination.id;
    return CarsRatingBudgetTimeCandidateEvidence(
      budget: budget(id, id == 'destination-a' ? 25 : 100),
      availableTime: time(id, id == 'destination-a' ? 30 : 60),
      weather: CarsWeatherCandidateEvidence(
        assessment: CarsWeatherSuitabilityEvidence(
          forecast: forecast(id),
          intendedVisitAt: DateTime.utc(2026, 11, 28, 6),
          activityRequirements: [
            CarsWeatherActivityRequirementEvidence(
              activityIdentifier: 'activity-$id',
              requirement: id == 'destination-a' ? 'unsuitable' : 'suitable',
              sourceReference: 'synthetic:activity-weather-requirement',
              retrievedAt: now.subtract(const Duration(days: 1)),
              freshUntil: now.add(const Duration(days: 1)),
            ),
          ],
        ),
        destinationLocation: const WeatherLocation(
          latitude: 7.1,
          longitude: 125.6,
        ),
      ),
      distance: CarsTravelDistanceCandidateEvidence(
        destinationIdentifier: id,
        travel: travel(routeLegs[id]!),
        routeLeg: routeLegs[id]!,
        threshold: const CarsDistanceThreshold(
          value: 10,
          unit: CarsDistanceUnit.kilometers,
        ),
      ),
    );
  }
}

class _SyntheticWeatherPolicy implements CarsWeatherSuitabilityScoringPolicy {
  const _SyntheticWeatherPolicy();

  @override
  String get policyId => 'synthetic-test-weather-policy';

  @override
  Map<String, double>? scoreByActivity(
    CarsWeatherSuitabilityEvidence evidence,
  ) => {
    for (final requirement in evidence.activityRequirements)
      requirement.activityIdentifier: requirement.requirement == 'unsuitable'
          ? 0
          : 1,
  };
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/screens/tourist_screens/cars_recommendation_review_page.dart';
import 'package:samal_nav/screens/tourist_screens/system_generated_draft_review_page.dart';
import 'package:samal_nav/screens/tourist_screens/system_generated_planning_page.dart';
import 'package:samal_nav/services/cars_recommendation_provider.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';
import 'package:samal_nav/services/tourist_planning_profile_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _destinationId = '11111111-1111-4111-8111-111111111111';
const _runId = 'synthetic-task-101e-run';

void main() {
  testWidgets('late result is discarded after trip context changes', (
    tester,
  ) async {
    final firstTrip = TripConfiguration(
      startDate: DateTime(2026, 12, 10),
      durationDays: 1,
      availableHoursPerDay: 7,
      origin: const TripOrigin(latitude: 7.1, longitude: 125.7),
      travelMode: PreferredTravelMode.car,
    );
    final changedTrip = TripConfiguration(
      startDate: firstTrip.startDate,
      durationDays: 1,
      availableHoursPerDay: 7,
      origin: const TripOrigin(latitude: 7.2, longitude: 125.8),
      travelMode: PreferredTravelMode.car,
    );
    final provider = _DeferredProvider();
    const screenKey = ValueKey('system-generated-screen');

    await tester.pumpWidget(
      MaterialApp(
        home: SystemGeneratedPlanningPage(
          key: screenKey,
          trip: firstTrip,
          provider: provider,
          profileService: _ProfileService(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('generate_cars_recommendations')));
    await tester.pump();
    expect(provider.calls, 1);

    await tester.pumpWidget(
      MaterialApp(
        home: SystemGeneratedPlanningPage(
          key: screenKey,
          trip: changedTrip,
          provider: provider,
          profileService: _ProfileService(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    provider.completer.complete(
      CarsRecommendationPackage(
        ranking: CarsRankingResult(ranked: const [], excluded: const []),
        destinations: const [],
        runReference: const CarsRunReference('stale-run'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CarsRecommendationReviewPage), findsNothing);
    expect(find.byKey(const Key('cars_provider_empty')), findsNothing);
    expect(
      find.byKey(const Key('generate_cars_recommendations')),
      findsOneWidget,
    );
    expect(find.textContaining('7.2, 125.8'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'injected integrated CARS pipeline reaches the shared itinerary review',
    (tester) async {
      final now = DateTime.now().toUtc();
      final trip = TripConfiguration(
        startDate: DateTime(now.year, now.month, now.day + 2),
        durationDays: 1,
        availableHoursPerDay: 7,
        budgetMinimum: 1000,
        budgetMaximum: 2000,
        budgetBasis: BudgetBasis.totalGroup,
        currency: 'PHP',
        totalGroupSize: 2,
        childrenCount: 0,
        eldersCount: 0,
        origin: const TripOrigin(
          latitude: 7.1,
          longitude: 125.7,
          label: 'Tourist selected port',
        ),
        travelMode: PreferredTravelMode.car,
      );
      final provider =
          PreparedCarsRecommendationProvider.withOperationalWeights(
            source: _SyntheticAssessmentSource(trip: trip, assessedAt: now),
            eligibilityPolicy: CarsEligibilityPolicy(
              approvedStatuses: const {'approved'},
              accreditedStatuses: const {'accredited'},
            ),
            scoringPolicy: const _SyntheticScoringPolicy(),
            createRunId: () => _runId,
          );

      await tester.pumpWidget(
        MaterialApp(
          home: SystemGeneratedPlanningPage(
            trip: trip,
            provider: provider,
            profileService: _ProfileService(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('generate_cars_recommendations')));
      await tester.pumpAndSettle();

      expect(find.byType(CarsRecommendationReviewPage), findsOneWidget);
      expect(find.textContaining('CARS score 74.89%'), findsOneWidget);
      expect(
        find.textContaining('Starting point: Tourist selected port'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Public destination rating 4.5/5 (separate from CARS suitability).',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Available travel time compatibility: 50.0%'),
        findsOneWidget,
      );

      final selectFinder = find.byKey(const Key('cars_select_$_destinationId'));
      await tester.ensureVisible(selectFinder);
      await tester.tap(selectFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(selectFinder).value, isTrue);
      await tester.scrollUntilVisible(
        find.byKey(const Key('continue_cars_draft_review')),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('continue_cars_draft_review')));
      await tester.pumpAndSettle();

      expect(find.byType(SystemGeneratedDraftReviewPage), findsOneWidget);
      final draftReview = tester.widget<SystemGeneratedDraftReviewPage>(
        find.byType(SystemGeneratedDraftReviewPage),
      );
      expect(draftReview.draft.method, PlanningMethod.systemGenerated);
      expect(draftReview.draft.carsRunReference?.id, _runId);
      expect(draftReview.draft.trip, same(trip));
      expect(draftReview.draft.preBookedReservations, isEmpty);
      expect(draftReview.draft.stops.single.destinationId, _destinationId);
      expect(
        find.byKey(const Key('system_draft_stop_$_destinationId')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('optimize_system_draft')), findsOneWidget);
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('optimize_system_draft')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsNothing,
      );
      expect(
        find.textContaining(
          'Qualified routing and scheduling evidence is not configured',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _ProfileService extends TouristPlanningProfileService {
  _ProfileService()
    : super(
        client: SupabaseClient(
          'http://127.0.0.1:54321',
          'test-anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  Future<TouristPlanningProfileSnapshot?> fetchCurrent() async => null;
}

class _DeferredProvider implements CarsRecommendationProvider {
  final Completer<CarsRecommendationPackage> completer =
      Completer<CarsRecommendationPackage>();
  int calls = 0;

  @override
  Future<CarsRecommendationPackage> recommend(TripConfiguration trip) {
    calls++;
    return completer.future;
  }
}

class _SyntheticAssessmentSource implements CarsRecommendationAssessmentSource {
  final TripConfiguration trip;
  final DateTime assessedAt;

  const _SyntheticAssessmentSource({
    required this.trip,
    required this.assessedAt,
  });

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration requestedTrip,
  ) async {
    expect(requestedTrip.startDate, trip.startDate);
    final destination = DestinationRecord(
      id: _destinationId,
      name: 'Synthetic Verified Beach',
      location: 'Samal Island',
      lat: 7.2,
      lng: 125.8,
      category: 'Beach',
      rating: 4.5,
      ratingVerification: DestinationRatingVerification.verified,
      ratingSource: 'synthetic:public-rating-source',
      ratingRetrievedAt: assessedAt,
      ratingFreshUntil: assessedAt.add(const Duration(hours: 1)),
      status: 'active',
      isVerified: true,
      source: DestinationRecordSource.database,
      hasUsableCoordinates: true,
      hasUsableVisitDuration: true,
    );
    final visitDate = DateTime(
      trip.startDate!.year,
      trip.startDate!.month,
      trip.startDate!.day,
    );
    final routeLeg = TravelLegAssessment(
      fromDestinationId: null,
      toDestinationId: destination.id,
      kind: TravelLegKind.originToFirstStop,
      straightLineKm: 4.2,
      routeDistanceKm: 6.1,
      estimatedTravelMinutes: 28,
      state: TravelEstimateState.available,
      explanation: 'Synthetic provider-backed route fixture.',
      source: 'synthetic:route-provider-v1',
      retrievedAt: assessedAt,
    );
    final travel = CarsTravelAssessment(
      days: [
        TravelDayAssessment(
          dayNumber: 1,
          itineraryDate: visitDate,
          availableMinutes: 420,
          totalStraightLineKm: 4.2,
          totalRouteDistanceKm: 6.1,
          totalEstimatedTravelMinutes: 28,
          timeCompatibility: AvailableTimeCompatibility.withinAvailableTime,
          legs: [routeLeg],
          limitations: const [],
        ),
      ],
      limitations: const [],
    );
    final coordinates = TravelCoordinate(destination.lat, destination.lng);
    final timeEvidence = CarsAvailableTimeEvidence(
      candidateDestinationIdentifier: destination.id,
      selectedOrigin: trip.origin,
      candidateDestinationCoordinates: coordinates,
      selectedTravelMode: trip.travelMode,
      tripStartDate: visitDate,
      tripEndDate: visitDate,
      tripDurationDays: 1,
      intendedVisitDayNumber: 1,
      intendedVisitDate: visitDate,
      dailyAllocations: [
        CarsDailyAvailableTimeEvidence(
          dayNumber: 1,
          date: visitDate,
          availableDuration: 7,
          durationUnit: CarsTimeDurationUnit.hours,
          sourceReference: 'synthetic:tourist-time-allocation',
          recordedAt: assessedAt,
        ),
      ],
      routeEvidence: CarsCandidateRouteDurationEvidence(
        candidateDestinationIdentifier: destination.id,
        originCoordinates: TravelCoordinate(
          trip.origin!.latitude,
          trip.origin!.longitude,
        ),
        destinationCoordinates: coordinates,
        travelMode: trip.travelMode!,
        duration: 28,
        durationUnit: CarsTimeDurationUnit.minutes,
        providerIdentifier: 'synthetic-route-provider',
        sourceReference: 'synthetic:route-provider-v1',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        retrievedAt: assessedAt,
        validUntil: assessedAt.add(const Duration(hours: 1)),
      ),
      visitDurationEvidence: CarsCandidateVisitDurationEvidence(
        candidateDestinationIdentifier: destination.id,
        duration: 60,
        durationUnit: CarsTimeDurationUnit.minutes,
        sourceReference: 'synthetic:visit-duration-catalog-v1',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        evidenceAt: assessedAt,
        retrievedAt: assessedAt,
        validUntil: assessedAt.add(const Duration(days: 1)),
      ),
      assessedAt: assessedAt,
    );
    final weather = WeatherForecastResult(
      requestedLocation: WeatherLocation(
        latitude: destination.lat,
        longitude: destination.lng,
        label: destination.name,
      ),
      providerLatitude: destination.lat,
      providerLongitude: destination.lng,
      providerLocationName: 'Synthetic Samal',
      providerCountryCode: 'PH',
      providerTimezoneOffsetSeconds: 0,
      requestedStartDate: visitDate,
      requestedEndDate: visitDate,
      units: WeatherUnits.metric,
      retrievedAt: assessedAt,
      points: [
        WeatherForecastPoint(
          forecastAtUtc: visitDate.toUtc().add(const Duration(hours: 6)),
          temperature: 28,
          conditionId: 800,
          conditionMain: 'Clear',
          description: 'synthetic clear forecast',
        ),
      ],
      coverage: WeatherForecastCoverage.available,
      uncoveredDates: const [],
    );
    final assessment = CarsAssessmentPreparationInput(
      destination: destination,
      interestActivityMatch: CarsInterestActivityMatchAssessment(
        status: CarsInterestActivityMatchStatus.noPreferenceSelected,
        preferenceIdentifiers: const [],
        preferencesConfirmed: true,
        preferencesConfirmedAt: assessedAt,
        assessedAt: assessedAt,
      ),
      preferencesConfirmed: true,
      weather: weather,
      budget: CarsBudgetAssessment(
        status: BudgetAssessmentStatus.withinBudget,
        currency: 'PHP',
        knownSubtotal: 500,
        totalCost: 500,
        effectiveBudgetMaximum: 2000,
        groupSize: 2,
        adults: 2,
        children: 0,
        elders: 0,
        missingInformation: const [],
        costBreakdown: const {BudgetCostComponent.entrance: 500},
      ),
      travel: travel,
      availableTimeEvidence: timeEvidence,
      assessedAt: assessedAt,
    );
    return [
      CarsRecommendationAssessmentRecord(
        assessmentInput: assessment,
        eligibility: CarsRecommendationEligibilityInput(
          existsInDataset: true,
          approvalStatus: 'approved',
          accreditationStatus: null,
          accreditationRequired: false,
        ),
      ),
    ];
  }
}

class _SyntheticScoringPolicy implements CarsApprovedCriterionScoringPolicy {
  const _SyntheticScoringPolicy();

  static const _scores = <CarsCriterion, double>{
    CarsCriterion.interestActivityMatch: 1.0,
    CarsCriterion.publicDestinationRating: 0.9,
    CarsCriterion.weatherSuitability: 0.8,
    CarsCriterion.budgetCompatibility: 0.7,
    CarsCriterion.travelDistanceSuitability: 0.6,
    CarsCriterion.availableTravelTimeCompatibility: 0.5,
  };

  @override
  String? approvedRuleReferenceFor(CarsCriterion criterion) =>
      'synthetic:task-101e:${criterion.name}';

  @override
  double? scoreFor({
    required CarsCriterion criterion,
    required Object evidence,
  }) {
    if (criterion == CarsCriterion.interestActivityMatch) {
      expect(evidence, isA<CarsInterestActivityMatchAssessment>());
      final interest = evidence as CarsInterestActivityMatchAssessment;
      expect(
        interest.status,
        CarsInterestActivityMatchStatus.noPreferenceSelected,
      );
      expect(interest.preferencesConfirmed, isTrue);
    }
    return _scores[criterion];
  }
}

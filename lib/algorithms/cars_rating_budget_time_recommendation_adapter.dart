import '../models/destination_record.dart';
import '../models/cars_models.dart';
import '../models/itinerary_draft.dart';
import '../services/cars_recommendation_provider.dart';
import 'cars_assessment_input_preparer.dart';
import 'cars_available_time_evidence.dart';
import 'cars_budget_assessment.dart';
import 'cars_interest_activity_scorer.dart';
import 'cars_provisional_available_time_scorer.dart';
import 'cars_provisional_budget_compatibility_scorer.dart';
import 'cars_provisional_public_rating_scorer.dart';
import 'cars_provisional_travel_distance_scorer.dart';
import 'cars_provisional_weather_suitability_scorer.dart';
import 'cars_travel_assessment.dart';

/// Explicit destination-level per-person visit budget evidence. Whole-trip
/// TripConfiguration budgets are deliberately not promoted to this contract.
class CarsBudgetVisitEvidenceInput {
  final TripConfiguration trip;
  final double? perPersonBudget;
  final String? currency;
  final String? sourceReference;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;
  final List<BudgetCostItem> costs;
  final Map<BudgetCostComponent, BudgetComponentCoverage> coverage;
  final bool verifiedFreeEvidence;
  final String destinationIdentifier;

  CarsBudgetVisitEvidenceInput({
    required this.trip,
    required this.perPersonBudget,
    required this.currency,
    required this.sourceReference,
    required this.retrievedAt,
    required this.freshUntil,
    required List<BudgetCostItem> costs,
    required Map<BudgetCostComponent, BudgetComponentCoverage> coverage,
    required this.verifiedFreeEvidence,
    required this.destinationIdentifier,
  }) : costs = List.unmodifiable(costs),
       coverage = Map.unmodifiable(coverage);
}

/// Route leg and Dmax are candidate-specific. The route leg must also occur
/// in the prepared travel assessment; the existing scorer checks that link.
class CarsTravelDistanceCandidateEvidence {
  final String destinationIdentifier;
  final CarsTravelAssessment travel;
  final TravelLegAssessment routeLeg;
  final CarsDistanceThreshold threshold;
  final TravelRouteEstimate? routeEstimate;

  const CarsTravelDistanceCandidateEvidence({
    required this.destinationIdentifier,
    required this.travel,
    required this.routeLeg,
    required this.threshold,
    this.routeEstimate,
  });
}

/// Supplemental evidence is supplied by an injected repository/source. A
/// source can return null fields when evidence is unavailable; no defaults are
/// synthesized here.
class CarsRatingBudgetTimeCandidateEvidence {
  final CarsBudgetVisitEvidenceInput? budget;
  final CarsAvailableTimeEvidence? availableTime;
  final CarsWeatherCandidateEvidence? weather;
  final CarsTravelDistanceCandidateEvidence? distance;

  const CarsRatingBudgetTimeCandidateEvidence({
    required this.budget,
    required this.availableTime,
    required this.weather,
    required this.distance,
  });
}

abstract interface class CarsRatingBudgetTimeEvidenceSource {
  Future<CarsRatingBudgetTimeCandidateEvidence> loadForDestination({
    required DestinationRecord destination,
    required TripConfiguration trip,
    required DateTime assessedAt,
  });
}

/// Adds qualified rating/cost/time evidence to the existing assessment source
/// while retaining the Task 101B interest/activity decoration and eligibility.
class CarsRatingBudgetTimeRecommendationAssessmentSource
    implements CarsRecommendationAssessmentSource {
  final CarsRecommendationAssessmentSource destinationEvidenceSource;
  final CarsRatingBudgetTimeEvidenceSource evidenceSource;
  final DateTime Function() _clock;

  CarsRatingBudgetTimeRecommendationAssessmentSource({
    required this.destinationEvidenceSource,
    required this.evidenceSource,
    DateTime Function()? clock,
  }) : _clock = clock ?? _utcNow;

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async {
    final records = await destinationEvidenceSource.loadAssessments(trip);
    final assessedAt = _clock().toUtc();
    final output = <CarsRecommendationAssessmentRecord>[];
    for (final record in records) {
      final original = record.assessmentInput;
      CarsRatingBudgetTimeCandidateEvidence? candidateEvidence;
      try {
        candidateEvidence = await evidenceSource.loadForDestination(
          destination: original.destination,
          trip: trip,
          assessedAt: assessedAt,
        );
      } catch (_) {
        candidateEvidence = null;
      }
      output.add(
        CarsRecommendationAssessmentRecord(
          assessmentInput: CarsAssessmentPreparationInput(
            destination: original.destination,
            interestActivityMatch: original.interestActivityMatch,
            preferencesConfirmed: original.preferencesConfirmed,
            weather: original.weather,
            budget: original.budget,
            budgetVisitEvidence:
                candidateEvidence?.budget ?? original.budgetVisitEvidence,
            travel: original.travel,
            availableTimeEvidence:
                candidateEvidence?.availableTime ??
                original.availableTimeEvidence,
            weatherSuitabilityEvidence:
                candidateEvidence?.weather ??
                original.weatherSuitabilityEvidence,
            distanceThreshold:
                candidateEvidence?.distance?.threshold ??
                original.distanceThreshold,
            distanceEvidence: candidateEvidence?.distance == null
                ? original.distanceEvidence
                : CarsTravelDistanceCandidateEvidence(
                    destinationIdentifier:
                        candidateEvidence!.distance!.destinationIdentifier,
                    travel:
                        original.travel ?? candidateEvidence.distance!.travel,
                    routeLeg: candidateEvidence.distance!.routeLeg,
                    threshold: candidateEvidence.distance!.threshold,
                  ),
            assessedAt: assessedAt,
          ),
          eligibility: record.eligibility,
        ),
      );
    }
    return List.unmodifiable(output);
  }

  static DateTime _utcNow() => DateTime.now().toUtc();
}

/// Requalifies rating evidence against the configured single source and
/// preserves the raw evidence beside its normalized score. The provider still
/// calculates weighted contributions from its validated weight profile.
class CarsPublicRatingEvidenceAssessment {
  final CarsAssessmentInputStatus evidenceStatus;
  final DestinationRecord? destination;
  final DateTime assessedAt;
  final double? normalizedScore;
  final double? weightedContribution;
  final String explanation;

  const CarsPublicRatingEvidenceAssessment({
    required this.evidenceStatus,
    required this.destination,
    required this.assessedAt,
    required this.normalizedScore,
    required this.weightedContribution,
    required this.explanation,
  });

  String? get destinationIdentifier => destination?.id;
  double? get rawRating => destination?.rating;
  String? get sourceIdentifier => destination?.ratingSource;
  DestinationRatingVerification? get verification =>
      destination?.ratingVerification;
  DateTime? get sourceRetrievedAt => destination?.ratingRetrievedAt;
  DateTime? get sourceFreshUntil => destination?.ratingFreshUntil;
}

class CarsPublicRatingEvidenceAdapter {
  final CarsProvisionalPublicRatingScorer scorer;
  final String authoritativeSourceIdentifier;

  const CarsPublicRatingEvidenceAdapter({
    required this.authoritativeSourceIdentifier,
    this.scorer = const CarsProvisionalPublicRatingScorer(),
  });

  CarsPublicRatingEvidenceAssessment assess({
    required CarsPreparedCriterionInput prepared,
    required DateTime assessedAt,
    double? weight,
  }) {
    final destination = prepared.evidence is DestinationRecord
        ? prepared.evidence! as DestinationRecord
        : null;
    final score = destination == null
        ? null
        : scorer.score(
            prepared,
            assessedAt: assessedAt,
            authoritativeSourceIdentifier: authoritativeSourceIdentifier,
          );
    final validWeight =
        weight != null && weight.isFinite && weight >= 0 && weight <= 1;
    return CarsPublicRatingEvidenceAssessment(
      evidenceStatus: score == null
          ? prepared.inputStatus == CarsAssessmentInputStatus.available
                ? CarsAssessmentInputStatus.unsupported
                : prepared.inputStatus
          : CarsAssessmentInputStatus.available,
      destination: destination,
      assessedAt: assessedAt,
      normalizedScore: score?.value,
      weightedContribution: score != null && validWeight
          ? score.value * weight
          : null,
      explanation: score == null
          ? 'Configured source, verification, range, or freshness did not qualify.'
          : 'Qualified rating normalized as rating / 5.',
    );
  }
}

/// Adapter around the candidate/day-bound time scorer. It creates no route,
/// duration, or daily-allocation evidence itself.
class CarsAvailableTimeEvidenceAdapter {
  final CarsProvisionalAvailableTimeScorer scorer;

  const CarsAvailableTimeEvidenceAdapter({
    this.scorer = const CarsProvisionalAvailableTimeScorer(),
  });

  CarsProvisionalAvailableTimeScore assess({
    required CarsPreparedCriterionInput prepared,
    required DateTime assessedAt,
  }) => scorer.score(prepared: prepared, assessedAt: assessedAt);
}

/// Implements the Task 64 owner-approved operational rules using the existing
/// criterion scorers. It must be explicitly injected; there is no default
/// instance or production source configuration.
class CarsOwnerOperationalScoringPolicy
    implements CarsContextualCriterionScoringPolicy {
  final String authoritativeRatingSource;
  final CarsWeatherSuitabilityScoringPolicy weatherPolicy;
  final CarsProvisionalPublicRatingScorer ratingScorer;
  final CarsProvisionalBudgetCompatibilityScorer budgetScorer;
  final CarsAvailableTimeEvidenceAdapter availableTimeAdapter;
  final CarsProvisionalTravelDistanceScorer distanceScorer;
  final CarsProvisionalWeatherSuitabilityScorer weatherScorer;
  final CarsInterestActivityScorer interestActivityScorer;

  const CarsOwnerOperationalScoringPolicy({
    required this.authoritativeRatingSource,
    required this.weatherPolicy,
    this.ratingScorer = const CarsProvisionalPublicRatingScorer(),
    this.budgetScorer = const CarsProvisionalBudgetCompatibilityScorer(),
    this.availableTimeAdapter = const CarsAvailableTimeEvidenceAdapter(),
    this.distanceScorer = const CarsProvisionalTravelDistanceScorer(),
    this.weatherScorer = const CarsProvisionalWeatherSuitabilityScorer(),
    this.interestActivityScorer = const CarsInterestActivityScorer(),
  });

  @override
  String? approvedRuleReferenceFor(CarsCriterion criterion) {
    if (authoritativeRatingSource.trim().isEmpty) return null;
    return switch (criterion) {
      CarsCriterion.interestActivityMatch =>
        CarsInterestActivityScorer.ruleReference,
      CarsCriterion.publicDestinationRating =>
        'task-64-owner-approved-rating-divide-by-five-v1',
      CarsCriterion.weatherSuitability =>
        'task-64-owner-approved-activity-weather-average-v1',
      CarsCriterion.budgetCompatibility =>
        'task-64-owner-approved-mandatory-visit-budget-ratio-v1',
      CarsCriterion.travelDistanceSuitability =>
        'task-64-owner-approved-road-distance-dmax-v1',
      CarsCriterion.availableTravelTimeCompatibility =>
        'task-64-owner-approved-one-way-route-plus-visit-duration-v1',
    };
  }

  @override
  double? scoreFor({
    required CarsCriterion criterion,
    required Object evidence,
  }) => null;

  @override
  double? scorePrepared({
    required CarsPreparedCriterionInput prepared,
    required DateTime assessedAt,
  }) {
    final criterion = prepared.criterion;
    final evidence = prepared.evidence;
    return switch (criterion) {
      CarsCriterion.interestActivityMatch =>
        interestActivityScorer.score(prepared).score,
      CarsCriterion.publicDestinationRating => CarsPublicRatingEvidenceAdapter(
        authoritativeSourceIdentifier: authoritativeRatingSource,
        scorer: ratingScorer,
      ).assess(prepared: prepared, assessedAt: assessedAt).normalizedScore,
      CarsCriterion.weatherSuitability => _scoreWeather(
        prepared,
        evidence,
        assessedAt,
      ),
      CarsCriterion.budgetCompatibility => _scoreBudget(
        evidence,
        prepared,
        assessedAt,
      ),
      CarsCriterion.travelDistanceSuitability => _scoreDistance(
        prepared,
        evidence,
        assessedAt,
      ),
      CarsCriterion.availableTravelTimeCompatibility =>
        evidence is CarsAvailableTimeEvidence
            ? availableTimeAdapter
                  .assess(prepared: prepared, assessedAt: assessedAt)
                  .score
            : null,
    };
  }

  double? _scoreBudget(
    Object? evidence,
    CarsPreparedCriterionInput prepared,
    DateTime assessedAt,
  ) {
    if (evidence is! CarsBudgetVisitEvidenceInput ||
        prepared.inputStatus != CarsAssessmentInputStatus.available ||
        !_budgetInputIsQualified(evidence, assessedAt)) {
      return null;
    }
    final result = budgetScorer.score(
      trip: evidence.trip,
      perPersonDestinationVisitBudget: evidence.perPersonBudget,
      costs: evidence.costs,
      coverage: evidence.coverage,
      assessedAt: assessedAt,
      verifiedFreeEvidence: evidence.verifiedFreeEvidence,
    );
    return result.status == CarsBudgetCompatibilityScoreStatus.scored
        ? result.score
        : null;
  }

  bool _budgetInputIsQualified(
    CarsBudgetVisitEvidenceInput evidence,
    DateTime assessedAt,
  ) =>
      evidence.destinationIdentifier.trim().isNotEmpty &&
      evidence.perPersonBudget != null &&
      evidence.perPersonBudget!.isFinite &&
      evidence.perPersonBudget! >= 0 &&
      evidence.currency?.trim().toUpperCase() == 'PHP' &&
      evidence.sourceReference?.trim().isNotEmpty == true &&
      evidence.retrievedAt != null &&
      !evidence.retrievedAt!.isAfter(assessedAt) &&
      evidence.freshUntil != null &&
      evidence.freshUntil!.isAfter(assessedAt) &&
      (evidence.costs.every((item) => item.mandatory != null)) &&
      (evidence.verifiedFreeEvidence || evidence.costs.isNotEmpty);

  double? _scoreWeather(
    CarsPreparedCriterionInput prepared,
    Object? evidence,
    DateTime assessedAt,
  ) {
    if (evidence is! CarsWeatherCandidateEvidence) return null;
    final score = weatherScorer.score(
      prepared: prepared,
      expectedDestinationLocation: evidence.destinationLocation,
      activityRequirements: evidence.assessment.activityRequirements,
      intendedVisitAt: evidence.assessment.intendedVisitAt,
      assessedAt: assessedAt,
      policy: weatherPolicy,
    );
    return score.score;
  }

  double? _scoreDistance(
    CarsPreparedCriterionInput prepared,
    Object? evidence,
    DateTime assessedAt,
  ) {
    if (evidence is! CarsTravelDistanceCandidateEvidence ||
        evidence.destinationIdentifier.trim().isEmpty) {
      return null;
    }
    // The source supplied the exact travel assessment in the evidence
    // envelope; the route's destination identity is checked before scoring.
    final travel = evidence.travel;
    if (evidence.routeLeg.toDestinationId != evidence.destinationIdentifier) {
      return null;
    }
    final travelPrepared = CarsPreparedCriterionInput(
      criterion: CarsCriterion.travelDistanceSuitability,
      inputStatus: prepared.inputStatus,
      evidence: travel,
      explanation: prepared.explanation,
      approvedRuleReference: null,
      scoreStatus: prepared.scoreStatus,
      criterionScore: null,
    );
    return distanceScorer
        .score(
          prepared: travelPrepared,
          routeLeg: evidence.routeLeg,
          dMax: evidence.threshold,
          assessedAt: assessedAt,
        )
        .score;
  }
}

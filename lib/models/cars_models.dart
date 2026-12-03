import 'price_info.dart';

/// The six approved CARS criteria. Their order is stable for explanations and
/// deterministic weighted-score accumulation.
enum CarsCriterion {
  interestActivityMatch,
  publicDestinationRating,
  weatherSuitability,
  budgetCompatibility,
  travelDistanceSuitability,
  availableTravelTimeCompatibility,
}

/// A weight set explicitly marked provisional rather than approved for
/// production scoring. The available constructor intentionally creates only
/// provisional profiles; production approval must be established separately.
class CarsWeightProfile {
  static const double sumTolerance = 1e-9;

  final String id;
  final Map<CarsCriterion, double> weights;
  final bool isProvisional;
  final bool isOperationallyApproved;
  final bool academicValidationPending;

  CarsWeightProfile._({
    required this.id,
    required Map<CarsCriterion, double> weights,
    required this.isProvisional,
    required this.isOperationallyApproved,
    required this.academicValidationPending,
  }) : weights = Map.unmodifiable(weights);

  factory CarsWeightProfile.provisional({
    required String id,
    required Map<CarsCriterion, double> weights,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Must not be empty.');
    }
    return CarsWeightProfile._(
      id: id,
      weights: validateWeights(weights),
      isProvisional: true,
      isOperationallyApproved: false,
      academicValidationPending: true,
    );
  }

  /// Owner-approved operational configuration for the reported survey vector.
  /// Academic revalidation of the underlying survey is still pending, and this
  /// profile is not connected to the default recommendation path.
  static final CarsWeightProfile operationalOwnerApproved = CarsWeightProfile._(
    id: 'task-64-owner-approved-operational-weights',
    weights: validateWeights(const {
      CarsCriterion.interestActivityMatch: 0.1548,
      CarsCriterion.publicDestinationRating: 0.1718,
      CarsCriterion.weatherSuitability: 0.1695,
      CarsCriterion.budgetCompatibility: 0.1785,
      CarsCriterion.travelDistanceSuitability: 0.1627,
      CarsCriterion.availableTravelTimeCompatibility: 0.1627,
    }),
    isProvisional: false,
    isOperationallyApproved: true,
    academicValidationPending: true,
  );

  /// Historical alias retained for tests and callers that explicitly want an
  /// unapproved provisional copy of the reported survey weights.
  static final CarsWeightProfile provisionalSurvey =
      CarsWeightProfile.provisional(
        id: 'survey-derived-provisional',
        weights: operationalOwnerApproved.weights,
      );

  static Map<CarsCriterion, double> validateWeights(
    Map<CarsCriterion, double> input,
  ) {
    if (input.length != CarsCriterion.values.length ||
        !CarsCriterion.values.every(input.containsKey)) {
      throw ArgumentError.value(
        input,
        'weights',
        'Exactly one weight for each of the six approved criteria is required.',
      );
    }
    for (final criterion in CarsCriterion.values) {
      final weight = input[criterion]!;
      if (!weight.isFinite || weight < 0) {
        throw ArgumentError.value(
          weight,
          criterion.name,
          'Weight must be finite and nonnegative.',
        );
      }
    }
    final sum = CarsCriterion.values.fold<double>(
      0,
      (total, criterion) => total + input[criterion]!,
    );
    if ((sum - 1).abs() > sumTolerance) {
      throw ArgumentError.value(
        sum,
        'weights',
        'Weights must sum to 1 within $sumTolerance.',
      );
    }
    return Map.unmodifiable({
      for (final criterion in CarsCriterion.values)
        criterion: input[criterion]!,
    });
  }
}

/// Shared CARS engine and assessment-input score scale.
///
/// `[0,1]` is the operational contract recorded in Task 65. It does not, by
/// itself, resolve academic validation of the manuscript's scoring model.
abstract final class CarsScoreContract {
  static const double minimum = 0;
  static const double maximum = 1;

  static bool accepts(double score) =>
      score.isFinite && score >= minimum && score <= maximum;
}

/// Legacy range used only by isolated provisional criterion scorers.
///
/// These scorers remain disconnected from the shared `[0,1]` CARS contract and
/// require a separate migration before they can produce engine inputs.
abstract final class CarsIsolatedProvisionalScoreContract {
  static const double minimum = 0;
  static const double maximum = 100;

  static bool accepts(double score) =>
      score.isFinite && score >= minimum && score <= maximum;
}

/// Raw contextual inputs are kept separate from normalized criterion scores.
/// These values are descriptive only; CARS does not infer score formulas from
/// them. A separately approved scoring policy must produce scores accepted by
/// [CarsScoreContract].
class CarsRawContext {
  final Set<String> touristInterestCodes;
  final Set<String> destinationActivityCodes;
  final double? publicRating;
  final String? publicRatingSource;
  final DateTime? publicRatingRetrievedAt;
  final DateTime? publicRatingFreshUntil;
  final double? touristBudget;

  /// Price provenance is retained; unverified amounts are not scoring inputs.
  final PriceInfo? estimatedDestinationCost;
  final double? routeDistanceKm;
  final double? estimatedRequiredMinutes;
  final double? availableMinutes;
  final Map<String, Object?>? weatherObservation;

  CarsRawContext({
    Set<String> touristInterestCodes = const {},
    Set<String> destinationActivityCodes = const {},
    this.publicRating,
    this.publicRatingSource,
    this.publicRatingRetrievedAt,
    this.publicRatingFreshUntil,
    this.touristBudget,
    this.estimatedDestinationCost,
    this.routeDistanceKm,
    this.estimatedRequiredMinutes,
    this.availableMinutes,
    Map<String, Object?>? weatherObservation,
  }) : touristInterestCodes = Set.unmodifiable(touristInterestCodes),
       destinationActivityCodes = Set.unmodifiable(destinationActivityCodes),
       weatherObservation = weatherObservation == null
           ? null
           : Map.unmodifiable(weatherObservation);
}

/// Candidate data supplied by an approved destination repository and a
/// separately defined score provider. No Supabase schema is assumed here.
class CarsCandidate {
  final String destinationId;
  final String destinationName;
  final bool existsInDataset;
  final String? approvalStatus;
  final String? accreditationStatus;
  final bool accreditationRequired;
  final Set<String> supportedSuitabilityCodes;
  final Set<String> requiredSuitabilityCodes;
  final Map<CarsCriterion, double?> criterionScores;
  final CarsRawContext? rawContext;

  CarsCandidate({
    required this.destinationId,
    required this.destinationName,
    required this.existsInDataset,
    required this.approvalStatus,
    required this.accreditationStatus,
    this.accreditationRequired = true,
    Set<String> supportedSuitabilityCodes = const {},
    Set<String> requiredSuitabilityCodes = const {},
    required Map<CarsCriterion, double?> criterionScores,
    this.rawContext,
  }) : supportedSuitabilityCodes = Set.unmodifiable(supportedSuitabilityCodes),
       requiredSuitabilityCodes = Set.unmodifiable(requiredSuitabilityCodes),
       criterionScores = Map.unmodifiable(criterionScores);
}

/// Configurable accepted states. The project has not approved canonical
/// accreditation/status values, so callers must supply them explicitly.
class CarsEligibilityPolicy {
  final Set<String> approvedStatuses;
  final Set<String> accreditedStatuses;

  CarsEligibilityPolicy({
    required Set<String> approvedStatuses,
    required Set<String> accreditedStatuses,
  }) : approvedStatuses = Set.unmodifiable(
         approvedStatuses.map((value) => value.trim().toLowerCase()),
       ),
       accreditedStatuses = Set.unmodifiable(
         accreditedStatuses.map((value) => value.trim().toLowerCase()),
       ) {
    if (this.approvedStatuses.isEmpty) {
      throw ArgumentError.value(
        approvedStatuses,
        'approvedStatuses',
        'Must not be empty.',
      );
    }
    if (this.accreditedStatuses.isEmpty) {
      throw ArgumentError.value(
        accreditedStatuses,
        'accreditedStatuses',
        'Must not be empty.',
      );
    }
  }
}

class CarsEligibilityResult {
  final bool isEligible;
  final List<String> reasons;

  CarsEligibilityResult({
    required this.isEligible,
    required List<String> reasons,
  }) : reasons = List.unmodifiable(reasons);
}

enum CarsCandidateOutcome { ranked, ineligible, insufficientData }

class CarsCandidateResult {
  final String destinationId;
  final String destinationName;
  final CarsCandidateOutcome outcome;
  final double? recommendationScore;
  final Map<CarsCriterion, double>? criterionScores;
  final Map<CarsCriterion, double>? weightedContributions;
  final CarsEligibilityResult eligibility;
  final List<String> missingCriteria;
  final String explanation;

  CarsCandidateResult({
    required this.destinationId,
    required this.destinationName,
    required this.outcome,
    required this.recommendationScore,
    required Map<CarsCriterion, double>? criterionScores,
    required Map<CarsCriterion, double>? weightedContributions,
    required this.eligibility,
    required List<String> missingCriteria,
    required this.explanation,
  }) : criterionScores = criterionScores == null
           ? null
           : Map.unmodifiable(criterionScores),
       weightedContributions = weightedContributions == null
           ? null
           : Map.unmodifiable(weightedContributions),
       missingCriteria = List.unmodifiable(missingCriteria);
}

class CarsRankingResult {
  final List<CarsCandidateResult> ranked;
  final List<CarsCandidateResult> excluded;

  CarsRankingResult({
    required List<CarsCandidateResult> ranked,
    required List<CarsCandidateResult> excluded,
  }) : ranked = List.unmodifiable(ranked),
       excluded = List.unmodifiable(excluded);
}

import 'dart:math';

import '../algorithms/cars_assessment_input_preparer.dart';
import '../algorithms/cars_engine.dart';
import '../algorithms/cars_interest_activity_matcher.dart';
import '../models/cars_models.dart';
import '../models/destination_record.dart';
import '../models/itinerary_draft.dart';

/// Complete output required before the existing CARS review page can open.
/// Implementations must supply real destination records and all six approved
/// criterion scores using an approved scoring and eligibility policy.
class CarsRecommendationPackage {
  final CarsRankingResult ranking;
  final List<DestinationRecord> destinations;
  final CarsRunReference runReference;
  final Map<String, CarsPreparedAssessmentInputs> assessmentInputs;
  final CarsRecommendationRunStatus status;
  final List<CarsRecommendationDiagnostic> diagnostics;

  CarsRecommendationPackage({
    required this.ranking,
    required List<DestinationRecord> destinations,
    required this.runReference,
    Map<String, CarsPreparedAssessmentInputs> assessmentInputs = const {},
    CarsRecommendationRunStatus? status,
    List<CarsRecommendationDiagnostic> diagnostics = const [],
  }) : status = status ?? _statusForRanking(ranking),
       destinations = List.unmodifiable(destinations),
       assessmentInputs = Map.unmodifiable(assessmentInputs),
       diagnostics = List.unmodifiable(diagnostics);
}

CarsRecommendationRunStatus _statusForRanking(CarsRankingResult ranking) {
  if (ranking.ranked.isNotEmpty) {
    return CarsRecommendationRunStatus.recommendationsAvailable;
  }
  if (ranking.excluded.isNotEmpty &&
      ranking.excluded.every(
        (result) => result.outcome == CarsCandidateOutcome.ineligible,
      )) {
    return CarsRecommendationRunStatus.noEligibleDestinations;
  }
  return CarsRecommendationRunStatus.insufficientEvidence;
}

enum CarsRecommendationRunStatus {
  recommendationsAvailable,
  partialEvidence,
  noEligibleDestinations,
  insufficientEvidence,
  unconfirmedPreferences,
  missingConfiguration,
  providerFailure,
}

extension CarsRecommendationRunStatusPresentation
    on CarsRecommendationRunStatus {
  String get summary => switch (this) {
    CarsRecommendationRunStatus.recommendationsAvailable =>
      'Qualified destinations are ranked for your review.',
    CarsRecommendationRunStatus.partialEvidence =>
      'Some candidates were excluded because required evidence was incomplete. Qualified results are shown separately.',
    CarsRecommendationRunStatus.noEligibleDestinations =>
      'No destinations met the configured eligibility requirements.',
    CarsRecommendationRunStatus.insufficientEvidence =>
      'No destination was returned with complete qualified evidence for all six criteria. No score was imputed.',
    CarsRecommendationRunStatus.unconfirmedPreferences =>
      'Preference evidence is unconfirmed or unavailable. It was not treated as a negative preference.',
    CarsRecommendationRunStatus.missingConfiguration =>
      'A required scoring policy or provider configuration is unavailable. No substitute score was generated.',
    CarsRecommendationRunStatus.providerFailure =>
      'Recommendation evidence could not be loaded. Review your settings or retry.',
  };
}

class CarsRecommendationDiagnostic {
  final String code;
  final String message;
  final String? destinationId;

  const CarsRecommendationDiagnostic({
    required this.code,
    required this.message,
    this.destinationId,
  });
}

abstract interface class CarsRecommendationProvider {
  Future<CarsRecommendationPackage> recommend(TripConfiguration trip);
}

/// Production default until verified source adapters and an approved CARS
/// scoring/weight policy are connected. It deliberately returns no scores.
class UnavailableCarsRecommendationProvider
    implements CarsRecommendationProvider {
  const UnavailableCarsRecommendationProvider();

  @override
  Future<CarsRecommendationPackage> recommend(TripConfiguration trip) async {
    throw const CarsRecommendationUnavailableException(
      'System-generated recommendations are unavailable. The app does not yet '
      'have a verified provider for all six CARS criteria and an approved '
      'scoring/weight configuration. No substitute scores were generated.',
    );
  }
}

/// Input assembled by source adapters. Eligibility facts remain separate from
/// the six criterion assessments and are evaluated by the CARS engine.
class CarsRecommendationEligibilityInput {
  final bool existsInDataset;
  final String? approvalStatus;
  final String? accreditationStatus;
  final bool accreditationRequired;
  final Set<String> supportedSuitabilityCodes;
  final Set<String> requiredSuitabilityCodes;

  CarsRecommendationEligibilityInput({
    required this.existsInDataset,
    required this.approvalStatus,
    required this.accreditationStatus,
    this.accreditationRequired = true,
    Set<String> supportedSuitabilityCodes = const {},
    Set<String> requiredSuitabilityCodes = const {},
  }) : supportedSuitabilityCodes = Set.unmodifiable(supportedSuitabilityCodes),
       requiredSuitabilityCodes = Set.unmodifiable(requiredSuitabilityCodes);
}

class CarsRecommendationAssessmentRecord {
  final CarsAssessmentPreparationInput assessmentInput;
  final CarsRecommendationEligibilityInput eligibility;

  const CarsRecommendationAssessmentRecord({
    required this.assessmentInput,
    required this.eligibility,
  });
}

/// Injectable source boundary for verified destination records and the
/// existing six typed criterion assessments. This adapter performs no data
/// fetching itself and contains no production scoring policy or weights.
abstract interface class CarsRecommendationAssessmentSource {
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  );
}

/// Reusable boundary from criterion evidence to the fixed six-key CARS input.
/// It keeps unavailable criteria present with null scores and rejects malformed
/// score/status combinations before the ranker can receive them.
class CarsRecommendationEvidenceAssembly {
  final CarsAssessmentInputPreparer preparer;
  final CarsCriterionScoringPolicyApplier scoringPolicyApplier;

  const CarsRecommendationEvidenceAssembly({
    this.preparer = const CarsAssessmentInputPreparer(),
    this.scoringPolicyApplier = const CarsCriterionScoringPolicyApplier(),
  });

  CarsPreparedAssessmentInputs assemble(
    CarsAssessmentPreparationInput input, {
    required CarsApprovedCriterionScoringPolicy? scoringPolicy,
  }) {
    final prepared = scoringPolicyApplier.apply(
      preparer.prepare(input),
      policy: scoringPolicy,
    );
    if (prepared.destinationId != input.destination.id ||
        prepared.criteria.length != CarsCriterion.values.length ||
        !CarsCriterion.values.every(prepared.criteria.containsKey)) {
      throw const CarsRecommendationUnavailableException(
        'The evidence assembly did not produce exactly one input for every '
        'approved CARS criterion and destination.',
      );
    }
    for (final criterion in CarsCriterion.values) {
      final item = prepared.criteria[criterion]!;
      final confirmedNoPreference =
          criterion == CarsCriterion.interestActivityMatch &&
          item.inputStatus == CarsAssessmentInputStatus.notApplicable &&
          item.evidence is CarsInterestActivityMatchAssessment &&
          _isConfirmedNoPreference(
            item.evidence! as CarsInterestActivityMatchAssessment,
          );
      if (item.criterion != criterion ||
          (item.criterionScore != null &&
              (!(item.inputStatus == CarsAssessmentInputStatus.available ||
                      confirmedNoPreference) ||
                  item.scoreStatus != CarsScorePreparationStatus.available ||
                  item.approvedRuleReference?.trim().isNotEmpty != true ||
                  !CarsScoreContract.accepts(item.criterionScore!))) ||
          (item.scoreStatus == CarsScorePreparationStatus.available &&
              item.criterionScore == null)) {
        throw CarsRecommendationUnavailableException(
          'The ${criterion.name} evidence result violates the score assembly contract.',
        );
      }
    }
    return prepared;
  }

  bool _isConfirmedNoPreference(CarsInterestActivityMatchAssessment evidence) =>
      evidence.status == CarsInterestActivityMatchStatus.noPreferenceSelected &&
      evidence.preferencesConfirmed == true &&
      evidence.preferenceIdentifiers.isEmpty &&
      evidence.preferencesConfirmedAt != null &&
      evidence.assessedAt != null &&
      !evidence.preferencesConfirmedAt!.isAfter(evidence.assessedAt!);
}

/// Connects assessment-source output -> evidence preparation -> optional
/// approved scoring policy -> eligibility and existing CARS ranker. With no
/// policy, every numeric criterion score remains null, so eligible candidates
/// are returned by the existing engine as insufficientData and none rank.
class PreparedCarsRecommendationProvider implements CarsRecommendationProvider {
  final CarsRecommendationAssessmentSource source;
  final CarsRecommendationEngine engine;
  final CarsAssessmentInputPreparer preparer;
  final CarsCriterionScoringPolicyApplier scoringPolicyApplier;
  final CarsRecommendationEvidenceAssembly evidenceAssembly;
  final CarsApprovedCriterionScoringPolicy? scoringPolicy;
  final String Function() createRunId;

  PreparedCarsRecommendationProvider({
    required this.source,
    required this.engine,
    this.preparer = const CarsAssessmentInputPreparer(),
    this.scoringPolicyApplier = const CarsCriterionScoringPolicyApplier(),
    this.scoringPolicy,
    String Function()? createRunId,
  }) : evidenceAssembly = CarsRecommendationEvidenceAssembly(
         preparer: preparer,
         scoringPolicyApplier: scoringPolicyApplier,
       ),
       createRunId = createRunId ?? _newUuid;

  /// Explicitly opts this injected provider into the owner-approved operational
  /// weight vector. This is not the application default and does not supply a
  /// criterion scoring policy.
  factory PreparedCarsRecommendationProvider.withOperationalWeights({
    required CarsRecommendationAssessmentSource source,
    required CarsEligibilityPolicy eligibilityPolicy,
    CarsApprovedCriterionScoringPolicy? scoringPolicy,
    CarsAssessmentInputPreparer preparer = const CarsAssessmentInputPreparer(),
    CarsCriterionScoringPolicyApplier scoringPolicyApplier =
        const CarsCriterionScoringPolicyApplier(),
    String Function()? createRunId,
  }) => PreparedCarsRecommendationProvider(
    source: source,
    engine: CarsRecommendationEngine.fromWeightProfile(
      profile: CarsWeightProfile.operationalOwnerApproved,
      eligibilityEvaluator: CarsEligibilityEvaluator(eligibilityPolicy),
    ),
    scoringPolicy: scoringPolicy,
    preparer: preparer,
    scoringPolicyApplier: scoringPolicyApplier,
    createRunId: createRunId,
  );

  @override
  Future<CarsRecommendationPackage> recommend(TripConfiguration trip) async {
    final tripErrors = trip.validate();
    if (tripErrors.isNotEmpty) {
      throw CarsRecommendationConfigurationException(
        'Trip context is incomplete or invalid: ${tripErrors.join(' ')}',
      );
    }
    late final List<CarsRecommendationAssessmentRecord> records;
    try {
      records = await source.loadAssessments(trip);
    } on Object catch (_) {
      throw const CarsRecommendationProviderFailureException(
        'CARS evidence could not be loaded. No candidate was scored.',
      );
    }
    final ids = <String>{};
    final candidates = <CarsCandidate>[];
    final destinations = <DestinationRecord>[];
    final preparedById = <String, CarsPreparedAssessmentInputs>{};
    final diagnostics = <CarsRecommendationDiagnostic>[];
    for (final record in records) {
      final raw = record.assessmentInput;
      final destination = raw.destination;
      if (destination.id.trim().isEmpty || !ids.add(destination.id)) {
        throw const CarsRecommendationProviderFailureException(
          'CARS evidence contained an invalid or duplicate destination identity. No package was produced.',
        );
      }
      final eligibility = record.eligibility;
      final eligibilityOnlyCandidate = CarsCandidate(
        destinationId: destination.id,
        destinationName: destination.name,
        existsInDataset: eligibility.existsInDataset,
        approvalStatus: eligibility.approvalStatus,
        accreditationStatus: eligibility.accreditationStatus,
        accreditationRequired: eligibility.accreditationRequired,
        supportedSuitabilityCodes: eligibility.supportedSuitabilityCodes,
        requiredSuitabilityCodes: eligibility.requiredSuitabilityCodes,
        criterionScores: {
          for (final criterion in CarsCriterion.values) criterion: null,
        },
      );
      final isEligible = engine.eligibilityEvaluator
          .evaluate(eligibilityOnlyCandidate)
          .isEligible;
      late final CarsPreparedAssessmentInputs prepared;
      try {
        prepared = isEligible
            ? evidenceAssembly.assemble(raw, scoringPolicy: scoringPolicy)
            : preparer.prepare(raw);
      } on Object catch (_) {
        CarsPreparedAssessmentInputs? base;
        try {
          base = preparer.prepare(raw);
        } on Object catch (_) {
          // Keep the malformed candidate isolated even if raw evidence cannot
          // be prepared enough to retain individual provenance objects.
        }
        prepared = CarsPreparedAssessmentInputs(
          destinationId: destination.id,
          destinationName: destination.name,
          criteria: {
            for (final criterion in CarsCriterion.values)
              criterion: CarsPreparedCriterionInput(
                criterion: criterion,
                inputStatus: CarsAssessmentInputStatus.invalid,
                evidence: base?.criteria[criterion]?.evidence,
                explanation:
                    'Candidate assessment or scoring failed; no score was produced.',
                approvedRuleReference: null,
                scoreStatus: CarsScorePreparationStatus.invalidRuleOutput,
                criterionScore: null,
              ),
          },
        );
        diagnostics.add(
          CarsRecommendationDiagnostic(
            code: 'candidate_assessment_failed',
            message:
                'Candidate assessment failed; the candidate was not scored.',
            destinationId: destination.id,
          ),
        );
      }
      candidates.add(
        CarsCandidate(
          destinationId: destination.id,
          destinationName: destination.name,
          existsInDataset: eligibility.existsInDataset,
          approvalStatus: eligibility.approvalStatus,
          accreditationStatus: eligibility.accreditationStatus,
          accreditationRequired: eligibility.accreditationRequired,
          supportedSuitabilityCodes: eligibility.supportedSuitabilityCodes,
          requiredSuitabilityCodes: eligibility.requiredSuitabilityCodes,
          criterionScores: prepared.criterionScores,
        ),
      );
      destinations.add(destination);
      preparedById[destination.id] = prepared;
    }
    final ranking = engine.rank(candidates);
    diagnostics.addAll(_rankingDiagnostics(ranking));
    return CarsRecommendationPackage(
      ranking: ranking,
      destinations: destinations,
      runReference: CarsRunReference(createRunId()),
      assessmentInputs: preparedById,
      status: _runStatus(ranking, preparedById),
      diagnostics: diagnostics,
    );
  }

  List<CarsRecommendationDiagnostic> _rankingDiagnostics(
    CarsRankingResult ranking,
  ) {
    final output = <CarsRecommendationDiagnostic>[];
    for (final result in ranking.excluded) {
      if (result.outcome == CarsCandidateOutcome.ineligible) {
        output.add(
          CarsRecommendationDiagnostic(
            code: 'destination_ineligible',
            message: result.explanation,
            destinationId: result.destinationId,
          ),
        );
      } else {
        output.add(
          CarsRecommendationDiagnostic(
            code: 'insufficient_criterion_evidence',
            message: result.explanation,
            destinationId: result.destinationId,
          ),
        );
      }
    }
    return output;
  }

  CarsRecommendationRunStatus _runStatus(
    CarsRankingResult ranking,
    Map<String, CarsPreparedAssessmentInputs> preparedById,
  ) {
    final eligibleIds = <String>{
      ...ranking.ranked.map((result) => result.destinationId),
      ...ranking.excluded
          .where(
            (result) => result.outcome == CarsCandidateOutcome.insufficientData,
          )
          .map((result) => result.destinationId),
    };
    final eligibleAssessments = preparedById.entries
        .where((entry) => eligibleIds.contains(entry.key))
        .map((entry) => entry.value);
    final unconfirmedPreferences = eligibleAssessments.any((assessment) {
      final item = assessment.criteria[CarsCriterion.interestActivityMatch]!;
      final evidence = item.evidence;
      return item.inputStatus == CarsAssessmentInputStatus.insufficientData &&
          evidence is CarsInterestActivityMatchAssessment &&
          (evidence.status ==
                  CarsInterestActivityMatchStatus.preferenceStateUnavailable ||
              evidence.status ==
                  CarsInterestActivityMatchStatus
                      .preferenceConfirmationUnavailable ||
              evidence.status == CarsInterestActivityMatchStatus.matched &&
                  evidence.preferencesConfirmed != true ||
              evidence.status == CarsInterestActivityMatchStatus.noMatch &&
                  evidence.preferencesConfirmed != true);
    });
    if (unconfirmedPreferences) {
      return CarsRecommendationRunStatus.unconfirmedPreferences;
    }
    if (scoringPolicy == null &&
        ranking.excluded.any(
          (result) => result.outcome == CarsCandidateOutcome.insufficientData,
        )) {
      return CarsRecommendationRunStatus.missingConfiguration;
    }
    if (ranking.ranked.isEmpty) {
      return ranking.excluded.isNotEmpty &&
              ranking.excluded.every(
                (result) => result.outcome == CarsCandidateOutcome.ineligible,
              )
          ? CarsRecommendationRunStatus.noEligibleDestinations
          : CarsRecommendationRunStatus.insufficientEvidence;
    }
    if (ranking.excluded.any(
      (result) => result.outcome == CarsCandidateOutcome.insufficientData,
    )) {
      return CarsRecommendationRunStatus.partialEvidence;
    }
    final missingRules = eligibleAssessments.any(
      (assessment) => assessment.criteria.values.any(
        (criterion) =>
            criterion.scoreStatus == CarsScorePreparationStatus.noApprovedRule,
      ),
    );
    if (missingRules) return CarsRecommendationRunStatus.partialEvidence;
    return CarsRecommendationRunStatus.recommendationsAvailable;
  }
}

String _newUuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final value = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
      '${value.substring(12, 16)}-${value.substring(16, 20)}-'
      '${value.substring(20)}';
}

class CarsRecommendationUnavailableException implements Exception {
  final String message;

  const CarsRecommendationUnavailableException(this.message);

  @override
  String toString() => message;
}

class CarsRecommendationConfigurationException implements Exception {
  final CarsRecommendationRunStatus status =
      CarsRecommendationRunStatus.missingConfiguration;
  final String message;

  const CarsRecommendationConfigurationException(this.message);

  @override
  String toString() => message;
}

class CarsRecommendationProviderFailureException implements Exception {
  final CarsRecommendationRunStatus status =
      CarsRecommendationRunStatus.providerFailure;
  final String message;

  const CarsRecommendationProviderFailureException(this.message);

  @override
  String toString() => message;
}

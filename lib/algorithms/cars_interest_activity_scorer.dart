import '../models/cars_models.dart';
import 'cars_assessment_input_preparer.dart';
import 'cars_interest_activity_matcher.dart';

enum CarsInterestActivityScoreStatus {
  scored,
  insufficientEvidence,
  invalidAssessment,
}

/// Applies the owner-approved operational ratio to a qualified, isolated
/// interest/activity assessment. It remains provisional pending academic
/// validation and is not connected to the production recommendation provider.
class CarsInterestActivityScoreResult {
  final CarsInterestActivityScoreStatus status;
  final CarsInterestActivityMatchAssessment? assessment;
  final double? score;
  final String? scoringRuleReference;

  const CarsInterestActivityScoreResult({
    required this.status,
    required this.assessment,
    required this.score,
    required this.scoringRuleReference,
  });

  bool get isProvisional => true;
  int? get matchedDistinctPreferences => assessment?.matchedDistinctPreferences;
  int? get totalDistinctPreferences => assessment?.totalDistinctPreferences;
}

/// Scores only complete evidence produced by [CarsInterestActivityMatcher].
/// No production crosswalk or activity retrieval source is bundled here.
class CarsInterestActivityScorer {
  static const String ruleReference =
      'task-64-owner-approved-interest-activity-ratio-v1';

  const CarsInterestActivityScorer();

  CarsInterestActivityScoreResult score(CarsPreparedCriterionInput prepared) {
    if (prepared.criterion != CarsCriterion.interestActivityMatch ||
        prepared.evidence is! CarsInterestActivityMatchAssessment) {
      return _result(
        CarsInterestActivityScoreStatus.insufficientEvidence,
        prepared.evidence is CarsInterestActivityMatchAssessment
            ? prepared.evidence! as CarsInterestActivityMatchAssessment
            : null,
      );
    }
    final assessment =
        prepared.evidence! as CarsInterestActivityMatchAssessment;

    // Confirmed no-preference is a distinct, explicit neutral score. The
    // matcher emits this state only when confirmation and timestamp qualify.
    if (assessment.status ==
        CarsInterestActivityMatchStatus.noPreferenceSelected) {
      if (assessment.preferencesConfirmed != true ||
          assessment.preferenceIdentifiers.isNotEmpty ||
          assessment.preferencesConfirmedAt == null ||
          assessment.assessedAt == null ||
          assessment.preferencesConfirmedAt!.isAfter(assessment.assessedAt!)) {
        return _result(
          CarsInterestActivityScoreStatus.insufficientEvidence,
          assessment,
        );
      }
      return _scored(assessment, 1.0);
    }

    if (prepared.inputStatus != CarsAssessmentInputStatus.available ||
        (assessment.status != CarsInterestActivityMatchStatus.matched &&
            assessment.status != CarsInterestActivityMatchStatus.noMatch)) {
      return _result(
        CarsInterestActivityScoreStatus.insufficientEvidence,
        assessment,
      );
    }

    final denominator = assessment.totalDistinctPreferences;
    final numerator = assessment.matchedDistinctPreferences;
    if (assessment.preferencesConfirmed != true ||
        assessment.preferencesConfirmedAt == null ||
        assessment.assessedAt == null ||
        assessment.preferencesConfirmedAt!.isAfter(assessment.assessedAt!) ||
        denominator <= 0 ||
        numerator < 0 ||
        numerator > denominator ||
        assessment.preferenceIdentifiers.any(
          (preference) => !_isUuid(preference),
        ) ||
        assessment.matchedPreferenceIdentifiers
            .difference(assessment.preferenceIdentifiers)
            .isNotEmpty ||
        (assessment.status == CarsInterestActivityMatchStatus.matched &&
            numerator == 0) ||
        (assessment.status == CarsInterestActivityMatchStatus.noMatch &&
            numerator != 0) ||
        assessment.mappingSourceReference?.trim().isNotEmpty != true ||
        assessment.mappingVersion?.trim().isNotEmpty != true ||
        assessment.mappingApprovalStatus != 'approved' ||
        assessment.mappingApprovalReference?.trim().isNotEmpty != true ||
        assessment.mappingWasAuthoritative != true ||
        assessment.mappingEffectiveAt == null ||
        assessment.mappingEffectiveAt!.isAfter(assessment.assessedAt!) ||
        (assessment.mappingRevokedAt != null &&
            !assessment.assessedAt!.isBefore(assessment.mappingRevokedAt!)) ||
        assessment.activityDestinationIdentifier == null ||
        assessment.activitySourceReference?.trim().isNotEmpty != true ||
        assessment.activityRetrievedAt == null ||
        assessment.activityRetrievedAt!.isAfter(assessment.assessedAt!) ||
        assessment.activityRecords == null ||
        assessment.activityRetrievalComplete != true ||
        assessment.activityPaginationComplete != true ||
        !_activityEvidenceIsQualified(assessment)) {
      return _result(
        CarsInterestActivityScoreStatus.insufficientEvidence,
        assessment,
      );
    }

    final value = numerator / denominator;
    if (!CarsScoreContract.accepts(value)) {
      return _result(
        CarsInterestActivityScoreStatus.invalidAssessment,
        assessment,
      );
    }
    return _scored(assessment, value);
  }

  bool _activityEvidenceIsQualified(
    CarsInterestActivityMatchAssessment assessment,
  ) {
    final records = assessment.activityRecords;
    if (records == null) return false;
    if (assessment.activityFreshUntil != null &&
        assessment.assessedAt != null &&
        !assessment.activityFreshUntil!.isAfter(assessment.assessedAt!)) {
      return false;
    }
    final identifiers = <String>{};
    for (final record in records) {
      if (record.activityIdentifier.trim().isEmpty ||
          !identifiers.add(record.activityIdentifier) ||
          record.destinationIdentifier !=
              assessment.activityDestinationIdentifier ||
          record.categoryIdentifier.trim().isEmpty ||
          record.isActive == null ||
          record.isPublished == null) {
        return false;
      }
    }
    final qualifiedActivityIds = records
        .where(
          (record) => record.isActive == true && record.isPublished == true,
        )
        .map((record) => record.activityIdentifier)
        .toSet();
    return assessment.matchedActivityIdentifiers
        .difference(qualifiedActivityIds)
        .isEmpty;
  }

  bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  CarsInterestActivityScoreResult _scored(
    CarsInterestActivityMatchAssessment assessment,
    double value,
  ) => CarsInterestActivityScoreResult(
    status: CarsInterestActivityScoreStatus.scored,
    assessment: assessment,
    score: value,
    scoringRuleReference: ruleReference,
  );

  CarsInterestActivityScoreResult _result(
    CarsInterestActivityScoreStatus status,
    CarsInterestActivityMatchAssessment? assessment,
  ) => CarsInterestActivityScoreResult(
    status: status,
    assessment: assessment,
    score: null,
    scoringRuleReference: null,
  );
}

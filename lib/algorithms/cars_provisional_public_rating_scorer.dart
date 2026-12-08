import '../models/cars_models.dart';
import '../models/destination_record.dart';
import 'cars_assessment_input_preparer.dart';

/// A provisional score on the shared [CarsScoreContract] scale. This value is
/// intentionally not an implementation of [CarsApprovedCriterionScoringPolicy]
/// and cannot be mistaken for an approved production score by the provider.
class ProvisionalCarsCriterionScore {
  final CarsCriterion criterion;
  final double value;
  final String policyId;
  final DestinationRecord evidence;

  const ProvisionalCarsCriterionScore({
    required this.criterion,
    required this.value,
    required this.policyId,
    required this.evidence,
  });

  bool get isProvisional => true;
}

/// Applies the approved operational rating normalization in isolation only.
///
/// The rule remains provisional and is not connected to the production CARS
/// scoring policy or default recommendation provider.
class CarsProvisionalPublicRatingScorer {
  static const Duration _maximumEvidenceAge = Duration(days: 90);
  static const String policyId =
      'provisional-public-destination-rating-divide-by-five-0-to-1-v2';

  const CarsProvisionalPublicRatingScorer();

  ProvisionalCarsCriterionScore? score(
    CarsPreparedCriterionInput prepared, {
    required DateTime assessedAt,
    required String authoritativeSourceIdentifier,
  }) {
    if (prepared.criterion != CarsCriterion.publicDestinationRating ||
        prepared.inputStatus != CarsAssessmentInputStatus.available ||
        prepared.evidence is! DestinationRecord) {
      return null;
    }

    final destination = prepared.evidence! as DestinationRecord;
    final rating = destination.rating;
    final retrievedAt = destination.ratingRetrievedAt;
    final freshUntil = destination.ratingFreshUntil;
    if (authoritativeSourceIdentifier.trim().isEmpty ||
        destination.source != DestinationRecordSource.database ||
        destination.ratingDataState != DestinationRatingDataState.available ||
        destination.ratingVerification !=
            DestinationRatingVerification.verified ||
        rating == null ||
        !rating.isFinite ||
        rating < 0 ||
        rating > 5 ||
        destination.ratingSource == null ||
        destination.ratingSource!.trim().isEmpty ||
        destination.ratingSource!.trim() !=
            authoritativeSourceIdentifier.trim() ||
        retrievedAt == null ||
        freshUntil == null ||
        retrievedAt.isAfter(assessedAt) ||
        assessedAt.difference(retrievedAt) > _maximumEvidenceAge ||
        !freshUntil.isAfter(assessedAt)) {
      return null;
    }

    final score = rating / 5.0;
    if (!CarsScoreContract.accepts(score)) return null;

    return ProvisionalCarsCriterionScore(
      criterion: CarsCriterion.publicDestinationRating,
      value: score,
      policyId: policyId,
      evidence: destination,
    );
  }
}

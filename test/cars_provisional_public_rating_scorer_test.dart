import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_provisional_public_rating_scorer.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';

void main() {
  const scorer = CarsProvisionalPublicRatingScorer();
  final assessedAt = DateTime.utc(2026, 11, 18, 4);

  CarsPreparedCriterionInput prepareRating({
    Object? rating = 2.5,
    bool includeRating = true,
    bool verified = true,
    String? source = 'approved rating source',
    DateTime? retrievedAt,
    DateTime? freshUntil,
    DestinationRecordSource recordSource = DestinationRecordSource.database,
  }) {
    final row = <String, dynamic>{
      'id': 'destination-1',
      'name': 'Test destination',
      'status': 'active',
      if (includeRating) 'rating_average': rating,
      'rating_is_verified': verified,
      'rating_source': source,
      'rating_retrieved_at': (retrievedAt ?? DateTime.utc(2026, 11, 17))
          .toIso8601String(),
      'rating_fresh_until': (freshUntil ?? DateTime.utc(2026, 11, 19))
          .toIso8601String(),
    };
    final destination = DestinationRecord.fromJson(row, source: recordSource);
    final prepared = const CarsAssessmentInputPreparer().prepare(
      CarsAssessmentPreparationInput(
        destination: destination,
        interestActivityMatch: null,
        preferencesConfirmed: false,
        weather: null,
        budget: null,
        travel: null,
        assessedAt: assessedAt,
      ),
    );
    return prepared.criteria[CarsCriterion.publicDestinationRating]!;
  }

  CarsPreparedCriterionInput preparedRatingWithDirectEvidence(double rating) {
    final destination = DestinationRecord(
      id: 'destination-1',
      name: 'Test destination',
      location: 'Samal',
      lat: 7.1,
      lng: 125.7,
      category: 'Beach',
      rating: rating,
      ratingVerification: DestinationRatingVerification.verified,
      ratingSource: 'approved rating source',
      ratingRetrievedAt: assessedAt.subtract(const Duration(days: 1)),
      ratingFreshUntil: assessedAt.add(const Duration(days: 1)),
      status: 'active',
      isVerified: true,
      source: DestinationRecordSource.database,
    );
    return CarsPreparedCriterionInput(
      criterion: CarsCriterion.publicDestinationRating,
      inputStatus: CarsAssessmentInputStatus.available,
      evidence: destination,
      explanation: 'Prepared verified public rating.',
      approvedRuleReference: null,
      scoreStatus: CarsScorePreparationStatus.available,
      criterionScore: null,
    );
  }

  group('CarsProvisionalPublicRatingScorer', () {
    test('verified rating zero produces a real zero score', () {
      final result = scorer.score(
        prepareRating(rating: 0),
        assessedAt: assessedAt,
        authoritativeSourceIdentifier: 'approved rating source',
      );

      expect(result, isNotNull);
      expect(result!.value, 0.0);
      expect(CarsScoreContract.accepts(result.value), isTrue);
      expect(result.isProvisional, isTrue);
      expect(result.evidence.rating, 0);
    });

    test('verified rating midpoint maps to 0.5 on the shared score scale', () {
      final result = scorer.score(
        prepareRating(rating: 2.5),
        assessedAt: assessedAt,
        authoritativeSourceIdentifier: 'approved rating source',
      );

      expect(result!.value, 0.5);
      expect(CarsScoreContract.accepts(result.value), isTrue);
      expect(result.policyId, CarsProvisionalPublicRatingScorer.policyId);
    });

    test('verified rating five maps to 1.0', () {
      final result = scorer.score(
        prepareRating(rating: 5),
        assessedAt: assessedAt,
        authoritativeSourceIdentifier: 'approved rating source',
      );

      expect(result!.value, 1.0);
      expect(CarsScoreContract.accepts(result.value), isTrue);
    });

    test('ratings outside zero to five produce no score', () {
      for (final rating in [-0.01, 5.01]) {
        expect(
          scorer.score(
            preparedRatingWithDirectEvidence(rating),
            assessedAt: assessedAt,
            authoritativeSourceIdentifier: 'approved rating source',
          ),
          isNull,
        );
      }
    });

    test('NaN and infinite ratings produce no score', () {
      for (final rating in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(
          scorer.score(
            preparedRatingWithDirectEvidence(rating),
            assessedAt: assessedAt,
            authoritativeSourceIdentifier: 'approved rating source',
          ),
          isNull,
        );
      }
    });

    test('missing rating produces no score rather than an imputed zero', () {
      final prepared = prepareRating(includeRating: false);

      expect(prepared.inputStatus, CarsAssessmentInputStatus.unavailable);
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('unverified rating produces no score', () {
      final prepared = prepareRating(verified: false);

      expect(prepared.inputStatus, CarsAssessmentInputStatus.insufficientData);
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('default-like zero without verification produces no score', () {
      final prepared = prepareRating(rating: 0, verified: false);

      expect(prepared.inputStatus, CarsAssessmentInputStatus.insufficientData);
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('stale rating produces no score', () {
      final prepared = prepareRating(freshUntil: DateTime.utc(2026, 11, 18, 4));

      expect(prepared.inputStatus, CarsAssessmentInputStatus.stale);
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('rating freshness is rechecked at scoring time', () {
      final prepared = prepareRating(freshUntil: DateTime.utc(2026, 11, 19));

      expect(prepared.inputStatus, CarsAssessmentInputStatus.available);
      expect(
        scorer.score(
          prepared,
          assessedAt: DateTime.utc(2026, 11, 19),
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('rating evidence cannot exceed the 90-day age limit', () {
      final retrievedAt = assessedAt.subtract(const Duration(days: 90));
      final freshUntil = assessedAt.add(const Duration(days: 1));
      final atLimit = prepareRating(
        rating: 2.5,
        retrievedAt: retrievedAt,
        freshUntil: freshUntil,
      );
      final beyondLimit = prepareRating(
        rating: 2.5,
        retrievedAt: retrievedAt.subtract(const Duration(seconds: 1)),
        freshUntil: freshUntil,
      );

      expect(atLimit.inputStatus, CarsAssessmentInputStatus.available);
      expect(
        scorer
            .score(
              atLimit,
              assessedAt: assessedAt,
              authoritativeSourceIdentifier: 'approved rating source',
            )!
            .value,
        0.5,
      );
      expect(beyondLimit.inputStatus, CarsAssessmentInputStatus.available);
      expect(
        scorer.score(
          beyondLimit,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('invalid rating produces no score', () {
      final prepared = prepareRating(rating: 5.1);

      expect(prepared.inputStatus, CarsAssessmentInputStatus.invalid);
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('fallback rating is never accepted as public rating evidence', () {
      final prepared = prepareRating(
        recordSource: DestinationRecordSource.fallback,
      );

      expect(prepared.inputStatus, CarsAssessmentInputStatus.unsupported);
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });

    test('valid result preserves rating source and retrieval metadata', () {
      final retrievedAt = DateTime.utc(2026, 11, 17, 4);
      final freshUntil = DateTime.utc(2026, 11, 19, 4);
      final result = scorer.score(
        prepareRating(retrievedAt: retrievedAt, freshUntil: freshUntil),
        assessedAt: assessedAt,
        authoritativeSourceIdentifier: 'approved rating source',
      );

      expect(result, isNotNull);
      expect(result!.evidence.ratingSource, 'approved rating source');
      expect(result.evidence.ratingRetrievedAt, retrievedAt);
      expect(result.evidence.ratingFreshUntil, freshUntil);
    });

    test('configured authoritative source must exactly match the evidence', () {
      final prepared = prepareRating();

      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'different-source',
        ),
        isNull,
      );
      expect(
        scorer.score(
          prepared,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: '  ',
        ),
        isNull,
      );
    });

    test('non-rating criterion evidence cannot be scored by this policy', () {
      final prepared = prepareRating(rating: 5);
      final wrongCriterion = CarsPreparedCriterionInput(
        criterion: CarsCriterion.weatherSuitability,
        inputStatus: prepared.inputStatus,
        evidence: prepared.evidence,
        explanation: prepared.explanation,
        approvedRuleReference: null,
        scoreStatus: prepared.scoreStatus,
        criterionScore: null,
      );

      expect(
        scorer.score(
          wrongCriterion,
          assessedAt: assessedAt,
          authoritativeSourceIdentifier: 'approved rating source',
        ),
        isNull,
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_scorer.dart';
import 'package:samal_nav/models/cars_models.dart';

const preferenceA = '11111111-1111-4111-8111-111111111111';
const preferenceB = '22222222-2222-4222-8222-222222222222';
const categoryA = 'water_sport';
const categoryB = 'cultural';
const destinationId = 'synthetic-destination';
final assessedAt = DateTime.utc(2026, 11, 29);

void main() {
  test('all selected preferences matched scores 1.0', () {
    final result = _score(
      preferences: [preferenceA, preferenceB],
      records: [
        _record('activity-1', categoryA),
        _record('activity-2', categoryB),
      ],
    );
    expect(result.status, CarsInterestActivityScoreStatus.scored);
    expect(result.score, 1.0);
    expect(result.matchedDistinctPreferences, 2);
    expect(result.totalDistinctPreferences, 2);
  });

  test('partial matches use the approved distinct-preference ratio', () {
    final result = _score(
      preferences: [preferenceA, preferenceB],
      records: [_record('activity-1', categoryA)],
    );
    expect(result.score, 0.5);
    expect(result.matchedDistinctPreferences, 1);
    expect(result.totalDistinctPreferences, 2);
  });

  test('complete supported no-match is valid zero, not missing evidence', () {
    final result = _score(preferences: [preferenceA], records: const []);
    expect(result.status, CarsInterestActivityScoreStatus.scored);
    expect(result.score, 0.0);
    expect(result.assessment!.status, CarsInterestActivityMatchStatus.noMatch);
  });

  test(
    'duplicate preferences and multiple activities do not inflate score',
    () {
      final result = _score(
        preferences: [preferenceA, preferenceA, preferenceB],
        records: [
          _record('activity-1', categoryA),
          _record('activity-2', categoryA),
        ],
      );
      expect(result.score, 0.5);
      expect(result.matchedDistinctPreferences, 1);
      expect(result.totalDistinctPreferences, 2);
      expect(result.assessment!.matchedActivityIdentifiers, {
        'activity-1',
        'activity-2',
      });
    },
  );

  test('explicitly confirmed no-preference scores neutral 1.0', () {
    final result = _score(preferences: const [], records: null);
    expect(result.status, CarsInterestActivityScoreStatus.scored);
    expect(result.score, 1.0);
  });

  test('no-preference status cannot conceal a nonempty preference set', () {
    final assessment = CarsInterestActivityMatchAssessment(
      status: CarsInterestActivityMatchStatus.noPreferenceSelected,
      preferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      assessedAt: assessedAt,
    );
    final result = const CarsInterestActivityScorer().score(
      _prepared(assessment, CarsAssessmentInputStatus.notApplicable),
    );
    expect(result.status, CarsInterestActivityScoreStatus.insufficientEvidence);
    expect(result.score, isNull);
  });

  test('unconfirmed empty or missing preference state is insufficient', () {
    for (final preferences in <Iterable<String>?>[null, const <String>[]]) {
      final result = _score(
        preferences: preferences,
        records: null,
        confirmed: false,
        confirmedAt: null,
      );
      expect(
        result.status,
        CarsInterestActivityScoreStatus.insufficientEvidence,
      );
      expect(result.score, isNull);
    }
  });

  test('unsupported preference and missing mapping produce no score', () {
    final result = _score(
      preferences: ['33333333-3333-4333-8333-333333333333'],
      records: const [],
    );
    expect(result.status, CarsInterestActivityScoreStatus.insufficientEvidence);
    expect(result.score, isNull);
  });

  test(
    'absent mapping produces insufficient evidence, not a numeric score',
    () {
      final result = _score(
        preferences: [preferenceA],
        records: [_record('activity-1', categoryA)],
        mappingAvailable: false,
      );
      expect(
        result.status,
        CarsInterestActivityScoreStatus.insufficientEvidence,
      );
      expect(result.score, isNull);
      expect(
        result.assessment!.status,
        CarsInterestActivityMatchStatus.mappingUnavailable,
      );
    },
  );

  test('revoked mapping cannot score', () {
    final result = _score(
      preferences: [preferenceA],
      records: [_record('activity-1', categoryA)],
      revokedAt: assessedAt,
    );
    expect(result.status, CarsInterestActivityScoreStatus.insufficientEvidence);
    expect(result.score, isNull);
    expect(result.assessment!.mappingRevokedAt, assessedAt);
  });

  test('incomplete retrieval or pagination cannot produce a score', () {
    for (final evidence in [
      _activityEvidence([
        _record('activity-1', categoryA),
      ], retrievalComplete: false),
      _activityEvidence([
        _record('activity-1', categoryA),
      ], paginationComplete: false),
    ]) {
      final result = _score(
        preferences: [preferenceA],
        activityEvidence: evidence,
      );
      expect(
        result.status,
        CarsInterestActivityScoreStatus.insufficientEvidence,
      );
      expect(result.score, isNull);
    }
  });

  test('uncertain publication and wrong destination cannot contribute', () {
    for (final record in [
      _record('activity-1', categoryA, published: null),
      _record('activity-2', categoryA, recordDestination: 'other-destination'),
    ]) {
      final result = _score(preferences: [preferenceA], records: [record]);
      expect(
        result.status,
        CarsInterestActivityScoreStatus.insufficientEvidence,
      );
      expect(result.score, isNull);
    }
  });

  test(
    'duplicate activity identifiers and invalid evidence are unavailable',
    () {
      final result = _score(
        preferences: [preferenceA],
        records: [
          _record('activity-1', categoryA),
          _record('activity-1', categoryA),
        ],
      );
      expect(
        result.status,
        CarsInterestActivityScoreStatus.insufficientEvidence,
      );
    },
  );

  test('prepared input status must be available for selected preferences', () {
    final assessment = _assessment(
      preferences: [preferenceA],
      records: [_record('activity-1', categoryA)],
    );
    final result = const CarsInterestActivityScorer().score(
      _prepared(assessment, CarsAssessmentInputStatus.insufficientData),
    );
    expect(result.status, CarsInterestActivityScoreStatus.insufficientEvidence);
    expect(result.score, isNull);
  });

  test(
    'score remains in shared [0,1] contract and preserves rule provenance',
    () {
      final result = _score(
        preferences: [preferenceA],
        records: [_record('activity-1', categoryA)],
      );
      expect(result.score, CarsScoreContract.maximum);
      expect(CarsScoreContract.accepts(result.score!), isTrue);
      expect(result.scoringRuleReference, contains('task-64'));
      expect(result.isProvisional, isTrue);
    },
  );
}

CarsInterestActivityScoreResult _score({
  required Iterable<String>? preferences,
  List<CarsInterestActivityRecordEvidence>? records,
  CarsInterestActivityEvidence? activityEvidence,
  bool? confirmed = true,
  DateTime? confirmedAt,
  DateTime? revokedAt,
  bool mappingAvailable = true,
}) {
  final confirmationTime =
      confirmedAt ?? (confirmed == true ? DateTime.utc(2026, 11, 20) : null);
  final assessment = _assessment(
    preferences: preferences,
    records: records,
    activityEvidence: activityEvidence,
    confirmed: confirmed,
    confirmedAt: confirmationTime,
    revokedAt: revokedAt,
    mappingAvailable: mappingAvailable,
  );
  final inputStatus =
      assessment.status == CarsInterestActivityMatchStatus.matched ||
          assessment.status == CarsInterestActivityMatchStatus.noMatch
      ? CarsAssessmentInputStatus.available
      : assessment.status ==
            CarsInterestActivityMatchStatus.noPreferenceSelected
      ? CarsAssessmentInputStatus.notApplicable
      : CarsAssessmentInputStatus.insufficientData;
  return const CarsInterestActivityScorer().score(
    _prepared(assessment, inputStatus),
  );
}

CarsInterestActivityMatchAssessment _assessment({
  required Iterable<String>? preferences,
  List<CarsInterestActivityRecordEvidence>? records,
  CarsInterestActivityEvidence? activityEvidence,
  bool? confirmed = true,
  DateTime? confirmedAt,
  DateTime? revokedAt,
  bool mappingAvailable = true,
}) =>
    CarsInterestActivityMatcher(
      mapping: mappingAvailable ? _Mapping(revokedAt: revokedAt) : null,
    ).assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: preferences,
      preferencesConfirmed: confirmed,
      preferencesConfirmedAt: confirmedAt,
      activityEvidence:
          activityEvidence ??
          (records == null ? null : _activityEvidence(records)),
      assessedAt: assessedAt,
    );

CarsPreparedCriterionInput _prepared(
  CarsInterestActivityMatchAssessment assessment,
  CarsAssessmentInputStatus status,
) => CarsPreparedCriterionInput(
  criterion: CarsCriterion.interestActivityMatch,
  inputStatus: status,
  evidence: assessment,
  explanation: 'synthetic test evidence',
  approvedRuleReference: null,
  scoreStatus: CarsScorePreparationStatus.noApprovedRule,
  criterionScore: null,
);

CarsInterestActivityEvidence _activityEvidence(
  List<CarsInterestActivityRecordEvidence> records, {
  bool? retrievalComplete = true,
  bool? paginationComplete = true,
}) => CarsInterestActivityEvidence(
  destinationIdentifier: destinationId,
  records: records,
  sourceReference: 'synthetic activity source',
  retrievedAt: DateTime.utc(2026, 11, 28),
  retrievalComplete: retrievalComplete,
  paginationComplete: paginationComplete,
);

CarsInterestActivityRecordEvidence _record(
  String id,
  String category, {
  String? recordDestination,
  bool? active = true,
  bool? published = true,
}) => CarsInterestActivityRecordEvidence(
  activityIdentifier: id,
  destinationIdentifier: recordDestination ?? destinationId,
  categoryIdentifier: category,
  isActive: active,
  isPublished: published,
);

class _Mapping
    implements
        CarsInterestActivityCategoryMapping,
        CarsInterestActivityCategoryMappingProvenance,
        CarsInterestActivityCategoryMappingApproval {
  _Mapping({this.revokedAt});

  @override
  bool get isAuthoritative => true;
  @override
  String get sourceReference => 'synthetic mapping';
  @override
  String get version => 'fixture-v1';
  @override
  String get approvalStatus => 'approved';
  @override
  String get approvalReference => 'synthetic test approval';
  @override
  DateTime get effectiveAt => DateTime.utc(2026, 1, 1);
  @override
  final DateTime? revokedAt;

  @override
  Set<String>? activityIdentifiersForPreference(String preferenceIdentifier) {
    if (preferenceIdentifier == preferenceA) return {categoryA};
    if (preferenceIdentifier == preferenceB) return {categoryB};
    return null;
  }
}

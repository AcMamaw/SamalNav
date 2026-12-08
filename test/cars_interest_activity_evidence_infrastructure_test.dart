import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_activity_evidence_retriever.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_crosswalk.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_scorer.dart';
import 'package:samal_nav/models/cars_models.dart';

const destination = 'destination-1';
const preferenceA = '11111111-1111-4111-8111-111111111111';
const preferenceB = '22222222-2222-4222-8222-222222222222';
const categoryA = 'water_sport';
const categoryB = 'nature';
const categoryOther = 'cultural';
final assessmentTime = DateTime.utc(2026, 12, 1);
final retrievedTime = DateTime.utc(2026, 11, 30);

void main() {
  group('versioned interest/activity crosswalk', () {
    test('supports explicit, versioned one-to-many relationships', () {
      final mapping = _mapping(
        entries: const [
          CarsInterestActivityCrosswalkEntry(
            preferenceIdentifier: preferenceA,
            activityCategoryIdentifier: categoryA,
          ),
          CarsInterestActivityCrosswalkEntry(
            preferenceIdentifier: preferenceA,
            activityCategoryIdentifier: categoryB,
          ),
          CarsInterestActivityCrosswalkEntry(
            preferenceIdentifier: preferenceB,
            activityCategoryIdentifier: categoryA,
          ),
        ],
      );

      expect(mapping.activityIdentifiersForPreference(preferenceA), {
        categoryA,
        categoryB,
      });
      expect(mapping.activityIdentifiersForPreference(preferenceB), {
        categoryA,
      });
      expect(mapping.supportsActivityCategoryIdentifier(categoryOther), isTrue);
      expect(mapping.sourceReference, 'synthetic reviewed mapping');
      expect(mapping.version, 'synthetic-v1');
      expect(mapping.effectiveAt, DateTime.utc(2026, 1, 1));
      expect(mapping.isAuthoritative, isTrue);
    });

    test('unsupported preference UUID has no relationship', () {
      expect(
        _mapping().activityIdentifiersForPreference(
          '33333333-3333-4333-8333-333333333333',
        ),
        isNull,
      );
    });

    test('rejects malformed crosswalk entries and category codes', () {
      expect(
        () => _mapping(
          entries: const [
            CarsInterestActivityCrosswalkEntry(
              preferenceIdentifier: 'not-a-uuid',
              activityCategoryIdentifier: categoryA,
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => _mapping(
          entries: const [
            CarsInterestActivityCrosswalkEntry(
              preferenceIdentifier: preferenceA,
              activityCategoryIdentifier: 'not-in-known-codes',
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('rejects a revoked mapping for a new assessment', () {
      final result = _assess(
        mapping: _mapping(revokedAt: assessmentTime),
        activityEvidence: _completeEvidence([_record('a1', categoryA)]),
      );
      expect(result.status, CarsInterestActivityMatchStatus.mappingRevoked);
    });

    test('rejects a mapping that is not yet effective', () {
      final result = _assess(
        mapping: _mapping(
          effectiveAt: assessmentTime.add(const Duration(days: 1)),
        ),
        activityEvidence: _completeEvidence([_record('a1', categoryA)]),
      );
      expect(result.status, CarsInterestActivityMatchStatus.mappingInvalid);
    });

    test('pending and rejected crosswalks cannot support a score', () {
      final pending = _assess(
        mapping: _mapping(
          approvalState: CarsInterestActivityCrosswalkApprovalStatus.pending,
        ),
        activityEvidence: _completeEvidence([_record('a1', categoryA)]),
      );
      final rejected = _assess(
        mapping: _mapping(
          approvalState: CarsInterestActivityCrosswalkApprovalStatus.rejected,
        ),
        activityEvidence: _completeEvidence([_record('a1', categoryA)]),
      );

      expect(pending.status, CarsInterestActivityMatchStatus.mappingUnapproved);
      expect(rejected.status, CarsInterestActivityMatchStatus.mappingRejected);
      expect(pending.mappingApprovalStatus, 'pending');
      expect(pending.mappingWasAuthoritative, isFalse);
      expect(rejected.mappingApprovalStatus, 'rejected');
      expect(rejected.mappingWasAuthoritative, isFalse);
    });

    test('a complete unmapped activity category is insufficient evidence', () {
      final result = _assess(
        activityEvidence: _completeEvidence([_record('a1', 'unknown-code')]),
      );
      expect(
        result.status,
        CarsInterestActivityMatchStatus.unmappedActivityCategoryIdentifiers,
      );
      expect(
        _prepared(result).inputStatus,
        CarsAssessmentInputStatus.unsupported,
      );
      expect(
        const CarsInterestActivityScorer().score(_prepared(result)).score,
        isNull,
      );
    });
  });

  group('paginated activity evidence retrieval', () {
    test(
      'complete single-page retrieval preserves source and provenance',
      () async {
        final result = await _retriever([
          _page([_sourceRecord('a1', categoryA)], hasMore: false),
        ]).retrieve(destinationIdentifier: destination);

        expect(result.status, CarsActivityEvidenceRetrievalStatus.complete);
        expect(result.evidence.records, hasLength(1));
        expect(result.evidence.sourceReference, 'synthetic activity source');
        expect(result.evidence.retrievedAt, retrievedTime);
        expect(result.evidence.retrievalComplete, isTrue);
        expect(result.evidence.paginationComplete, isTrue);
        expect(result.issues, isEmpty);
      },
    );

    test('retrieves every page and preserves page order', () async {
      final source = _PageSource([
        _page([_sourceRecord('a1', categoryA)], hasMore: true, next: 'page-2'),
        _page([_sourceRecord('a2', categoryB)], hasMore: false),
      ]);
      final result = await CarsActivityEvidenceRetriever(
        source: source,
        clock: () => retrievedTime,
      ).retrieve(destinationIdentifier: destination);

      expect(result.status, CarsActivityEvidenceRetrievalStatus.complete);
      expect(source.requestedTokens, [null, 'page-2']);
      expect(
        result.evidence.records!.map((record) => record.activityIdentifier),
        ['a1', 'a2'],
      );
    });

    test(
      'failed intermediate page leaves evidence incomplete and retains rows',
      () async {
        final source = _PageSource([
          _page(
            [_sourceRecord('a1', categoryA)],
            hasMore: true,
            next: 'page-2',
          ),
          StateError('synthetic page failure'),
        ]);
        final result = await CarsActivityEvidenceRetriever(
          source: source,
          clock: () => retrievedTime,
        ).retrieve(destinationIdentifier: destination);

        expect(result.status, CarsActivityEvidenceRetrievalStatus.pageFailed);
        expect(result.failedPageToken, 'page-2');
        expect(result.evidence.records, hasLength(1));
        expect(result.evidence.retrievalComplete, isFalse);
        expect(result.evidence.paginationComplete, isFalse);
        expect(
          _assess(activityEvidence: result.evidence).status,
          CarsInterestActivityMatchStatus.activityRetrievalIncomplete,
        );
      },
    );

    test('rejects missing, blank, or repeated continuation tokens', () async {
      for (final pages in [
        [_page([], hasMore: true)],
        [_page([], hasMore: true, next: '  ')],
        [
          _page([], hasMore: true, next: 'page-2'),
          _page([], hasMore: true, next: 'page-2'),
        ],
      ]) {
        final result = await _retriever(
          pages,
        ).retrieve(destinationIdentifier: destination);
        expect(
          result.status,
          CarsActivityEvidenceRetrievalStatus.invalidPagination,
        );
        expect(result.evidence.retrievalComplete, isFalse);
        expect(result.evidence.paginationComplete, isFalse);
      }
    });

    test('terminal page with a continuation token is invalid', () async {
      final result = await _retriever([
        _page([], hasMore: false, next: 'unexpected'),
      ]).retrieve(destinationIdentifier: destination);
      expect(
        result.status,
        CarsActivityEvidenceRetrievalStatus.invalidPagination,
      );
    });

    test('duplicate identifiers remain present and are diagnosed', () async {
      final result = await _retriever([
        _page([
          _sourceRecord('duplicate', categoryA),
          _sourceRecord('duplicate', categoryA),
        ], hasMore: false),
      ]).retrieve(destinationIdentifier: destination);

      expect(result.evidence.records, hasLength(2));
      expect(
        result.issues,
        contains(CarsActivityEvidenceIssue.duplicateActivityIdentifier),
      );
      expect(
        _assess(activityEvidence: result.evidence).status,
        CarsInterestActivityMatchStatus.duplicateActivityIdentifiers,
      );
    });

    test('malformed records are retained and cannot produce a score', () async {
      final result = await _retriever([
        _page([
          const CarsActivitySourceRecord(
            activityIdentifier: null,
            destinationIdentifier: destination,
            categoryCode: categoryA,
            isActive: true,
            isPublished: true,
          ),
        ], hasMore: false),
      ]).retrieve(destinationIdentifier: destination);

      expect(result.status, CarsActivityEvidenceRetrievalStatus.complete);
      expect(result.evidence.records, hasLength(1));
      expect(
        result.issues,
        contains(CarsActivityEvidenceIssue.malformedRecord),
      );
      expect(
        _assess(activityEvidence: result.evidence).status,
        CarsInterestActivityMatchStatus.invalidActivityEvidence,
      );
    });

    test(
      'wrong destination relationship remains explicit and unscoreable',
      () async {
        final result = await _retriever([
          _page([
            _sourceRecord('a1', categoryA, recordDestination: 'other'),
          ], hasMore: false),
        ]).retrieve(destinationIdentifier: destination);
        expect(
          result.issues,
          contains(CarsActivityEvidenceIssue.destinationRelationshipMismatch),
        );
        expect(
          _assess(activityEvidence: result.evidence).status,
          CarsInterestActivityMatchStatus.activityDestinationMismatch,
        );
      },
    );

    test('unknown publication is preserved and insufficient', () async {
      final result = await _retriever([
        _page([
          _sourceRecord('a1', categoryA, published: null),
        ], hasMore: false),
      ]).retrieve(destinationIdentifier: destination);
      expect(
        result.issues,
        contains(CarsActivityEvidenceIssue.publicationUnknown),
      );
      expect(
        _assess(activityEvidence: result.evidence).status,
        CarsInterestActivityMatchStatus.uncertainActivityPublication,
      );
    });

    test(
      'active but unpublished activity is not treated as published',
      () async {
        final result = await _retriever([
          _page([
            _sourceRecord('a1', categoryA, published: false),
          ], hasMore: false),
        ]).retrieve(destinationIdentifier: destination);
        final assessment = _assess(activityEvidence: result.evidence);
        expect(assessment.status, CarsInterestActivityMatchStatus.noMatch);
        expect(assessment.matchedActivityIdentifiers, isEmpty);
      },
    );

    test(
      'verified complete empty collection differs from retrieval failure',
      () async {
        final empty = await _retriever([
          _page([], hasMore: false),
        ]).retrieve(destinationIdentifier: destination);
        final failed = await _retriever([
          StateError('unavailable'),
        ]).retrieve(destinationIdentifier: destination);

        expect(empty.evidence.records, isEmpty);
        expect(empty.evidence.retrievalComplete, isTrue);
        expect(
          _assess(activityEvidence: empty.evidence).status,
          CarsInterestActivityMatchStatus.noMatch,
        );
        expect(failed.status, CarsActivityEvidenceRetrievalStatus.pageFailed);
        expect(failed.evidence.records, isEmpty);
        expect(failed.evidence.retrievalComplete, isFalse);
        expect(
          _assess(activityEvidence: failed.evidence).status,
          CarsInterestActivityMatchStatus.activityRetrievalIncomplete,
        );
      },
    );

    test('empty source and empty destination are unavailable', () async {
      final emptySource = await CarsActivityEvidenceRetriever(
        source: _PageSource([], sourceReference: ' '),
        clock: () => retrievedTime,
      ).retrieve(destinationIdentifier: destination);
      final emptyDestination = await _retriever([
        _page([], hasMore: false),
      ]).retrieve(destinationIdentifier: ' ');
      expect(
        emptySource.status,
        CarsActivityEvidenceRetrievalStatus.sourceUnavailable,
      );
      expect(
        emptyDestination.status,
        CarsActivityEvidenceRetrievalStatus.sourceUnavailable,
      );
      expect(emptySource.evidence.records, isNull);
      expect(emptyDestination.evidence.records, isNull);
    });

    test('retrieved evidence flows through matcher and scorer', () async {
      final retrieval = await _retriever([
        _page([_sourceRecord('a1', categoryA)], hasMore: false),
      ]).retrieve(destinationIdentifier: destination);
      final match = _assess(activityEvidence: retrieval.evidence);
      final score = const CarsInterestActivityScorer().score(_prepared(match));

      expect(match.status, CarsInterestActivityMatchStatus.matched);
      expect(score.status, CarsInterestActivityScoreStatus.scored);
      expect(score.score, 1.0);
      expect(
        score.assessment!.activitySourceReference,
        'synthetic activity source',
      );
      expect(score.assessment!.mappingVersion, 'synthetic-v1');
    });
  });
}

CarsVersionedInterestActivityCrosswalk _mapping({
  Iterable<CarsInterestActivityCrosswalkEntry> entries = const [
    CarsInterestActivityCrosswalkEntry(
      preferenceIdentifier: preferenceA,
      activityCategoryIdentifier: categoryA,
    ),
  ],
  DateTime? effectiveAt,
  DateTime? revokedAt,
  CarsInterestActivityCrosswalkApprovalStatus approvalState =
      CarsInterestActivityCrosswalkApprovalStatus.approved,
}) => CarsVersionedInterestActivityCrosswalk(
  entries: entries,
  knownActivityCategoryIdentifiers: const [categoryA, categoryB, categoryOther],
  sourceReference: 'synthetic reviewed mapping',
  version: 'synthetic-v1',
  effectiveAt: effectiveAt ?? DateTime.utc(2026, 1, 1),
  revokedAt: revokedAt,
  approvalState: approvalState,
  approvalReference:
      approvalState == CarsInterestActivityCrosswalkApprovalStatus.approved
      ? 'synthetic test approval'
      : null,
);

CarsInterestActivityMatchAssessment _assess({
  CarsVersionedInterestActivityCrosswalk? mapping,
  required CarsInterestActivityEvidence activityEvidence,
}) => CarsInterestActivityMatcher(mapping: mapping ?? _mapping()).assess(
  destinationIdentifier: destination,
  touristPreferenceIdentifiers: const [preferenceA],
  preferencesConfirmed: true,
  preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
  activityEvidence: activityEvidence,
  assessedAt: assessmentTime,
);

CarsPreparedCriterionInput _prepared(
  CarsInterestActivityMatchAssessment match,
) => CarsPreparedCriterionInput(
  criterion: CarsCriterion.interestActivityMatch,
  inputStatus:
      match.status == CarsInterestActivityMatchStatus.matched ||
          match.status == CarsInterestActivityMatchStatus.noMatch
      ? CarsAssessmentInputStatus.available
      : match.status ==
            CarsInterestActivityMatchStatus.unmappedActivityCategoryIdentifiers
      ? CarsAssessmentInputStatus.unsupported
      : CarsAssessmentInputStatus.insufficientData,
  evidence: match,
  explanation: 'Synthetic test evidence.',
  approvedRuleReference: null,
  scoreStatus: CarsScorePreparationStatus.noApprovedRule,
  criterionScore: null,
);

CarsInterestActivityEvidence _completeEvidence(
  List<CarsInterestActivityRecordEvidence> records,
) => CarsInterestActivityEvidence(
  destinationIdentifier: destination,
  records: records,
  sourceReference: 'synthetic activity source',
  retrievedAt: retrievedTime,
  retrievalComplete: true,
  paginationComplete: true,
);

CarsInterestActivityRecordEvidence _record(
  String id,
  String category, {
  String? recordDestination,
  bool? active = true,
  bool? published = true,
}) => CarsInterestActivityRecordEvidence(
  activityIdentifier: id,
  destinationIdentifier: recordDestination ?? destination,
  categoryIdentifier: category,
  isActive: active,
  isPublished: published,
);

CarsActivityEvidencePage _page(
  List<CarsActivitySourceRecord> records, {
  required bool hasMore,
  String? next,
}) => CarsActivityEvidencePage(
  records: records,
  hasMore: hasMore,
  nextPageToken: next,
);

CarsActivitySourceRecord _sourceRecord(
  String id,
  String category, {
  String? recordDestination,
  bool? active = true,
  bool? published = true,
}) => CarsActivitySourceRecord(
  activityIdentifier: id,
  destinationIdentifier: recordDestination ?? destination,
  categoryCode: category,
  isActive: active,
  isPublished: published,
);

CarsActivityEvidenceRetriever _retriever(
  List<Object> pages, {
  String sourceReference = 'synthetic activity source',
}) => CarsActivityEvidenceRetriever(
  source: _PageSource(pages, sourceReference: sourceReference),
  clock: () => retrievedTime,
);

class _PageSource implements CarsActivityEvidencePageSource {
  final List<Object> pages;
  int _index = 0;
  final List<String?> requestedTokens = [];

  _PageSource(this.pages, {this.sourceReference = 'synthetic activity source'});

  @override
  final String sourceReference;

  @override
  Future<CarsActivityEvidencePage> fetchPage({
    required String destinationIdentifier,
    required String? pageToken,
  }) async {
    requestedTokens.add(pageToken);
    if (_index >= pages.length) throw StateError('No synthetic page remains.');
    final page = pages[_index++];
    if (page is! CarsActivityEvidencePage) throw page;
    return page;
  }
}

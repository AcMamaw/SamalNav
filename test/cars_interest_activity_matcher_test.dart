import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';

const preferenceA = '11111111-1111-4111-8111-111111111111';
const preferenceB = '22222222-2222-4222-8222-222222222222';
const categoryA = 'water_sport';
const categoryB = 'cultural';
const destinationId = 'destination-1';
final assessedAt = DateTime.utc(2026, 11, 29);

void main() {
  test('matches exact mapped category identifiers with provenance', () {
    final result = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities([_record('a1', categoryA)]),
      assessedAt: assessedAt,
    );

    expect(result.status, CarsInterestActivityMatchStatus.matched);
    expect(result.preferenceIdentifiers, {preferenceA});
    expect(result.matchedPreferenceIdentifiers, {preferenceA});
    expect(result.matchedActivityIdentifiers, {'a1'});
    expect(result.mappingSourceReference, 'synthetic mapping');
    expect(result.mappingVersion, 'test-v1');
    expect(result.mappingWasAuthoritative, isTrue);
    expect(result.mappingEffectiveAt, DateTime.utc(2026, 1, 1));
    expect(result.activitySourceReference, 'synthetic activity source');
    expect(result.activityRetrievedAt, DateTime.utc(2026, 11, 28));
    expect(result.activityRecords, hasLength(1));
    expect(result.activityRecords!.single.isActive, isTrue);
    expect(result.activityRecords!.single.isPublished, isTrue);
    expect(result.preferencesConfirmedAt, DateTime.utc(2026, 11, 20));
  });

  test('deduplicates confirmed preferences before retaining denominator', () {
    final result = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA, preferenceA, preferenceB],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities([_record('a1', categoryA)]),
      assessedAt: assessedAt,
    );

    expect(result.totalDistinctPreferences, 2);
    expect(result.matchedDistinctPreferences, 1);
  });

  test('verified empty activity set is a complete no-match', () {
    final result = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities(const []),
      assessedAt: assessedAt,
    );
    expect(result.status, CarsInterestActivityMatchStatus.noMatch);
  });

  test('explicit false publication state is excluded from matches', () {
    final result = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities([
        _record('a1', categoryA, published: false),
      ]),
      assessedAt: assessedAt,
    );
    expect(result.status, CarsInterestActivityMatchStatus.noMatch);
  });

  test('empty or null preferences do not imply explicit confirmation', () {
    for (final preferences in <Iterable<String>?>[null, const <String>[]]) {
      final result = _matcher().assess(
        destinationIdentifier: destinationId,
        touristPreferenceIdentifiers: preferences,
        preferencesConfirmed: false,
        preferencesConfirmedAt: null,
        activityEvidence: null,
        assessedAt: assessedAt,
      );
      expect(
        result.status,
        preferences == null
            ? CarsInterestActivityMatchStatus.preferenceStateUnavailable
            : CarsInterestActivityMatchStatus.preferenceConfirmationUnavailable,
      );
    }
  });

  test('unmapped or malformed preference identifiers are unsupported', () {
    final result = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: ['not-a-uuid'],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities(const []),
      assessedAt: assessedAt,
    );
    expect(
      result.status,
      CarsInterestActivityMatchStatus.unsupportedPreferenceIdentifiers,
    );
  });

  test('mapping without lifecycle provenance is not scoreable', () {
    final result = CarsInterestActivityMatcher(mapping: _UnversionedMapping())
        .assess(
          destinationIdentifier: destinationId,
          touristPreferenceIdentifiers: [preferenceA],
          preferencesConfirmed: true,
          preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
          activityEvidence: _activities([_record('a1', categoryA)]),
          assessedAt: assessedAt,
        );
    expect(result.status, CarsInterestActivityMatchStatus.mappingInvalid);
  });

  test('revoked mapping cannot support a new assessment', () {
    final result = _matcher(revokedAt: DateTime.utc(2026, 11, 29)).assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities([_record('a1', categoryA)]),
      assessedAt: assessedAt,
    );
    expect(result.status, CarsInterestActivityMatchStatus.mappingRevoked);
    expect(result.mappingRevokedAt, assessedAt);
  });

  test('incomplete retrieval and pagination cannot establish no-match', () {
    for (final evidence in [
      _activities(const [], retrievalComplete: false),
      _activities(const [], paginationComplete: false),
    ]) {
      final result = _matcher().assess(
        destinationIdentifier: destinationId,
        touristPreferenceIdentifiers: [preferenceA],
        preferencesConfirmed: true,
        preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
        activityEvidence: evidence,
        assessedAt: assessedAt,
      );
      expect(result.status, isNot(CarsInterestActivityMatchStatus.noMatch));
    }
  });

  test('supplied expired evidence boundary is retained and reported stale', () {
    final result = CarsInterestActivityMatcher(mapping: _VersionedMapping())
        .assess(
          destinationIdentifier: destinationId,
          touristPreferenceIdentifiers: [preferenceA],
          preferencesConfirmed: true,
          preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
          activityEvidence: CarsInterestActivityEvidence(
            destinationIdentifier: destinationId,
            records: const [],
            sourceReference: 'synthetic activity source',
            retrievedAt: DateTime.utc(2026, 11, 27),
            freshUntil: DateTime.utc(2026, 11, 28),
            retrievalComplete: true,
            paginationComplete: true,
          ),
          assessedAt: assessedAt,
        );
    expect(
      result.status,
      CarsInterestActivityMatchStatus.staleActivityEvidence,
    );
    expect(result.activityFreshUntil, DateTime.utc(2026, 11, 28));
  });

  test('unknown publication and incorrect destination are insufficient', () {
    final uncertain = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities([_record('a1', categoryA, active: null)]),
      assessedAt: assessedAt,
    );
    final wrongDestination = _matcher().assess(
      destinationIdentifier: destinationId,
      touristPreferenceIdentifiers: [preferenceA],
      preferencesConfirmed: true,
      preferencesConfirmedAt: DateTime.utc(2026, 11, 20),
      activityEvidence: _activities([
        _record('a1', categoryA, recordDestination: 'another-destination'),
      ]),
      assessedAt: assessedAt,
    );
    expect(
      uncertain.status,
      CarsInterestActivityMatchStatus.uncertainActivityPublication,
    );
    expect(
      wrongDestination.status,
      CarsInterestActivityMatchStatus.activityDestinationMismatch,
    );
  });
}

CarsInterestActivityMatcher _matcher({DateTime? revokedAt}) =>
    CarsInterestActivityMatcher(
      mapping: _VersionedMapping(revokedAt: revokedAt),
    );

CarsInterestActivityEvidence _activities(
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

class _VersionedMapping
    implements
        CarsInterestActivityCategoryMapping,
        CarsInterestActivityCategoryMappingProvenance,
        CarsInterestActivityCategoryMappingApproval {
  _VersionedMapping({this.revokedAt});

  @override
  bool get isAuthoritative => true;
  @override
  String get sourceReference => 'synthetic mapping';
  @override
  String get version => 'test-v1';
  @override
  String get approvalStatus => 'approved';
  @override
  String get approvalReference => 'synthetic approval';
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

class _UnversionedMapping implements CarsInterestActivityCategoryMapping {
  @override
  bool get isAuthoritative => true;
  @override
  Set<String>? activityIdentifiersForPreference(String preferenceIdentifier) =>
      {categoryA};
}

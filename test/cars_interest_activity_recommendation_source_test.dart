import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_activity_evidence_retriever.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_crosswalk.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_recommendation_source.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_scorer.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/tourist_planning_profile.dart';
import 'package:samal_nav/services/cars_recommendation_provider.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

const _destinationId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _otherDestinationId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _profileId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _userId = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const _preferenceA = '11111111-1111-4111-8111-111111111111';
const _preferenceB = '22222222-2222-4222-8222-222222222222';
const _unknownPreference = '33333333-3333-4333-8333-333333333333';
const _destinationCategory = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';
const _activityA = 'activity-a';
const _activityB = 'activity-b';
const _water = 'water_sport';
const _nature = 'nature';
const _cultural = 'cultural';
final _now = DateTime.now().toUtc();

void main() {
  group('CARS interest/activity evidence source', () {
    test('deduplicates preferences and multiple matches count once', () async {
      final record = await _load(
        profile: _profile(
          preferences: const [_preferenceA, _preferenceA, _preferenceB],
        ),
        pages: {
          null: _page([
            _activity(_activityA, _water),
            _activity(_activityB, _water),
          ]),
        },
      );
      final score = _score(record);

      expect(score.score, 0.5);
      expect(score.assessment!.totalDistinctPreferences, 2);
      expect(score.assessment!.matchedDistinctPreferences, 1);
      expect(score.assessment!.matchedActivityIdentifiers, {
        _activityA,
        _activityB,
      });
    });

    test('complete supported no-match produces a genuine zero', () async {
      final record = await _load(
        profile: _profile(preferences: const [_preferenceA]),
        pages: {
          null: _page([_activity('cultural-1', _cultural)]),
        },
      );

      expect(_score(record).score, 0.0);
    });

    test(
      'complete empty activity collection produces supported no-match',
      () async {
        final record = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {null: _page(const [])},
        );

        expect(_score(record).score, 0.0);
        expect(_assessment(record).activityRecords, isEmpty);
      },
    );

    test(
      'explicitly confirmed no-preference scores one without activity lookup',
      () async {
        final pages = _Pages({});
        final record = await _load(
          profile: _profile(preferences: const [], confirmed: true),
          pageSource: pages,
        );

        expect(_score(record).score, 1.0);
        expect(pages.requested, isEmpty);
        expect(_assessment(record).preferencesConfirmed, isTrue);
      },
    );

    test(
      'invalid destination identity cannot score even no-preference',
      () async {
        final record = await _load(
          profile: _profile(preferences: const []),
          destination: _destination(id: 'not-a-destination-uuid'),
        );

        expect(
          _assessment(record).status,
          CarsInterestActivityMatchStatus.destinationIdentityInvalid,
        );
        expect(_score(record).score, isNull);
      },
    );

    test(
      'unconfirmed empty and nonempty preferences remain insufficient',
      () async {
        for (final categories in [
          const <String>[],
          const [_preferenceA],
        ]) {
          final record = await _load(
            profile: _profile(preferences: categories, confirmed: false),
          );
          expect(_score(record).score, isNull);
          expect(
            _assessment(record).status,
            CarsInterestActivityMatchStatus.preferenceConfirmationUnavailable,
          );
        }
      },
    );

    test('future confirmation timestamp is insufficient evidence', () async {
      final record = await _load(
        profile: _profile(
          preferences: const [_preferenceA],
          confirmedAt: _now.add(const Duration(minutes: 1)),
        ),
      );

      expect(_score(record).score, isNull);
      expect(
        _assessment(record).status,
        CarsInterestActivityMatchStatus.preferenceConfirmationUnavailable,
      );
    });

    test(
      'legacy non-UUID and unsupported canonical preference are not mapped',
      () async {
        final legacy = await _load(
          profile: _profile(preferences: const ['water_sport']),
        );
        final unsupported = await _load(
          profile: _profile(preferences: const [_unknownPreference]),
        );

        expect(
          _assessment(legacy).status,
          CarsInterestActivityMatchStatus.unsupportedPreferenceIdentifiers,
        );
        expect(
          _assessment(unsupported).status,
          CarsInterestActivityMatchStatus.preferenceCategoryUnknown,
        );
        expect(_score(legacy).score, isNull);
        expect(_score(unsupported).score, isNull);
      },
    );

    test(
      'missing, malformed, and unknown destination category IDs fail closed',
      () async {
        final missing = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          destination: _destination(categoryId: null),
        );
        final malformed = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          destination: _destination(categoryId: 'Beach'),
        );
        final unknown = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          destination: _destination(categoryId: _unknownPreference),
        );

        expect(
          _assessment(missing).status,
          CarsInterestActivityMatchStatus.destinationCategoryUnavailable,
        );
        expect(
          _assessment(malformed).status,
          CarsInterestActivityMatchStatus.destinationCategoryUnavailable,
        );
        expect(
          _assessment(unknown).status,
          CarsInterestActivityMatchStatus.destinationCategoryUnknown,
        );
      },
    );

    test(
      'incomplete category catalog and unknown catalog retrieval fail closed',
      () async {
        final incomplete = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          catalog: _catalog(complete: false),
        );
        final failed = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          catalogSource: _CatalogSource(failure: StateError('synthetic')),
        );

        expect(
          _assessment(incomplete).status,
          CarsInterestActivityMatchStatus.canonicalCategoryCatalogUnavailable,
        );
        expect(
          _assessment(failed).status,
          CarsInterestActivityMatchStatus.canonicalCategoryCatalogUnavailable,
        );
      },
    );

    test('unapproved and revoked mappings remain unscored', () async {
      final pending = await _load(
        profile: _profile(preferences: const [_preferenceA]),
        crosswalk: _crosswalk(
          approvalState: CarsInterestActivityCrosswalkApprovalStatus.pending,
        ),
      );
      final revoked = await _load(
        profile: _profile(preferences: const [_preferenceA]),
        crosswalk: _crosswalk(
          revokedAt: _now.subtract(const Duration(seconds: 1)),
        ),
      );

      expect(
        _assessment(pending).status,
        CarsInterestActivityMatchStatus.mappingUnapproved,
      );
      expect(
        _assessment(revoked).status,
        CarsInterestActivityMatchStatus.mappingRevoked,
      );
      expect(_score(pending).score, isNull);
      expect(_score(revoked).score, isNull);
      expect(_assessment(pending).mappingApprovalStatus, 'pending');
    });

    test(
      'inactive, unpublished, and unknown-publication activities do not match',
      () async {
        final inactive = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([_activity(_activityA, _water, active: false)]),
          },
        );
        final unpublished = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([_activity(_activityA, _water, published: false)]),
          },
        );
        final publicationUnknown = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([_activity(_activityA, _water, published: null)]),
          },
        );

        expect(_score(inactive).score, 0.0);
        expect(_score(unpublished).score, 0.0);
        expect(
          _assessment(publicationUnknown).status,
          CarsInterestActivityMatchStatus.uncertainActivityPublication,
        );
        expect(_score(publicationUnknown).score, isNull);
      },
    );

    test(
      'incorrect destination association and unknown activity category fail closed',
      () async {
        final wrongAssociation = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([
              _activity(_activityA, _water, destinationId: _otherDestinationId),
            ]),
          },
        );
        final unknownActivityCategory = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([_activity(_activityA, 'unmapped-code')]),
          },
        );

        expect(
          _assessment(wrongAssociation).status,
          CarsInterestActivityMatchStatus.activityDestinationMismatch,
        );
        expect(
          _assessment(unknownActivityCategory).status,
          CarsInterestActivityMatchStatus.unmappedActivityCategoryIdentifiers,
        );
        expect(_score(wrongAssociation).score, isNull);
        expect(_score(unknownActivityCategory).score, isNull);
      },
    );

    test(
      'incomplete pagination and retrieval failure are distinguishable',
      () async {
        final incomplete = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([_activity(_activityA, _water)], more: true),
          },
        );
        final failure = await _load(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {null: StateError('synthetic page failure')},
        );

        expect(
          _assessment(incomplete).status,
          CarsInterestActivityMatchStatus.activityPaginationIncomplete,
        );
        expect(
          _assessment(failure).status,
          CarsInterestActivityMatchStatus.activityRetrievalFailed,
        );
        expect(_score(incomplete).score, isNull);
        expect(_score(failure).score, isNull);
      },
    );

    test(
      'preserves canonical category, mapping, activity, and confirmation provenance',
      () async {
        final record = await _load(
          profile: _profile(preferences: const [_preferenceA, _preferenceB]),
          pages: {
            null: _page([_activity(_activityA, _water)]),
          },
        );
        final evidence = _assessment(record);

        expect(evidence.preferenceIdentifiers, {_preferenceA, _preferenceB});
        expect(
          evidence.preferencesConfirmedAt,
          _now.subtract(const Duration(days: 1)),
        );
        expect(evidence.destinationCategoryIdentifier, _destinationCategory);
        expect(
          evidence.canonicalCategoryCatalogSourceReference,
          'synthetic categories',
        );
        expect(evidence.canonicalCategoryCatalogComplete, isTrue);
        expect(evidence.mappingSourceReference, 'synthetic crosswalk');
        expect(evidence.mappingVersion, 'test-v1');
        expect(evidence.mappingApprovalStatus, 'approved');
        expect(evidence.mappingApprovalReference, 'synthetic review');
        expect(evidence.activitySourceReference, 'synthetic activity pages');
        expect(evidence.activityDestinationIdentifier, _destinationId);
        expect(
          evidence.activityRetrievedAt,
          _now.subtract(const Duration(minutes: 1)),
        );
        expect(evidence.activityRetrievalComplete, isTrue);
        expect(evidence.activityPaginationComplete, isTrue);
        expect(evidence.assessedAt, _now);
        expect(_score(record).score, 0.5);
      },
    );

    test(
      'integrates qualified match into Task 101A weighted recommendation',
      () async {
        final source = _recommendationSource(
          profile: _profile(preferences: const [_preferenceA, _preferenceB]),
          pages: {
            null: _page([_activity(_activityA, _water)]),
          },
        );
        final provider =
            PreparedCarsRecommendationProvider.withOperationalWeights(
              source: source,
              eligibilityPolicy: CarsEligibilityPolicy(
                approvedStatuses: {'approved'},
                accreditedStatuses: {'accredited'},
              ),
              scoringPolicy: const _IntegratedPolicy(),
              createRunId: () => 'synthetic-run',
            );
        final package = await provider.recommend(
          TripConfiguration(durationDays: 1, availableHoursPerDay: 4),
        );
        final result = package.ranking.ranked.single;

        // Interest score 1/2 and the other five synthetic scores are 0.5.
        // Weighted result = 0.5 + 0.1548 * (0.5 - 0.5) = 0.5.
        expect(result.destinationId, _destinationId);
        expect(
          result.criterionScores![CarsCriterion.interestActivityMatch],
          0.5,
        );
        expect(
          result.weightedContributions![CarsCriterion.interestActivityMatch],
          0.0774,
        );
        expect(result.recommendationScore, closeTo(0.5, 1e-12));
        expect(
          package.status,
          CarsRecommendationRunStatus.recommendationsAvailable,
        );
        expect(
          package
              .assessmentInputs[_destinationId]!
              .criteria[CarsCriterion.interestActivityMatch]!
              .evidence,
          isA<CarsInterestActivityMatchAssessment>(),
        );
      },
    );

    test(
      'one candidate lacking category evidence is excluded while another ranks',
      () async {
        final base = _BaseSource([
          _record(_input(_destination(id: _destinationId))),
          _record(
            _input(_destination(id: _otherDestinationId, categoryId: null)),
          ),
        ]);
        final source = _recommendationSource(
          profile: _profile(preferences: const [_preferenceA]),
          pages: {
            null: _page([_activity(_activityA, _water)]),
          },
          delegate: base,
        );
        final package =
            await PreparedCarsRecommendationProvider.withOperationalWeights(
              source: source,
              eligibilityPolicy: CarsEligibilityPolicy(
                approvedStatuses: {'approved'},
                accreditedStatuses: {'accredited'},
              ),
              scoringPolicy: const _IntegratedPolicy(),
            ).recommend(
              TripConfiguration(durationDays: 1, availableHoursPerDay: 4),
            );

        expect(package.ranking.ranked.single.destinationId, _destinationId);
        expect(
          package.ranking.excluded.single.destinationId,
          _otherDestinationId,
        );
        expect(
          package.ranking.excluded.single.outcome,
          CarsCandidateOutcome.insufficientData,
        );
        expect(package.status, CarsRecommendationRunStatus.partialEvidence);
      },
    );
  });
}

CarsInterestActivityMatchAssessment _assessment(
  CarsRecommendationAssessmentRecord record,
) => record.assessmentInput.interestActivityMatch!;

CarsInterestActivityScoreResult _score(
  CarsRecommendationAssessmentRecord record,
) {
  final input = const CarsAssessmentInputPreparer().prepare(
    record.assessmentInput,
  );
  return const CarsInterestActivityScorer().score(
    input.criteria[CarsCriterion.interestActivityMatch]!,
  );
}

Future<CarsRecommendationAssessmentRecord> _load({
  required TouristPlanningProfile? profile,
  DestinationRecord? destination,
  Map<String?, Object>? pages,
  _Pages? pageSource,
  CarsCanonicalCategoryCatalogSnapshot? catalog,
  _CatalogSource? catalogSource,
  CarsVersionedInterestActivityCrosswalk? crosswalk,
}) async {
  final source = _recommendationSource(
    profile: profile,
    destination: destination,
    pages: pages,
    pageSource: pageSource,
    catalog: catalog,
    catalogSource: catalogSource,
    crosswalk: crosswalk,
  );
  return (await source.loadAssessments(
    TripConfiguration(durationDays: 1, availableHoursPerDay: 4),
  )).single;
}

CarsInterestActivityRecommendationAssessmentSource _recommendationSource({
  required TouristPlanningProfile? profile,
  DestinationRecord? destination,
  Map<String?, Object>? pages,
  _Pages? pageSource,
  CarsCanonicalCategoryCatalogSnapshot? catalog,
  _CatalogSource? catalogSource,
  CarsVersionedInterestActivityCrosswalk? crosswalk,
  CarsRecommendationAssessmentSource? delegate,
}) => CarsInterestActivityRecommendationAssessmentSource(
  destinationEvidenceSource:
      delegate ?? _BaseSource([_record(_input(destination ?? _destination()))]),
  profileSource: _ProfileSource(profile),
  categoryCatalogSource:
      catalogSource ?? _CatalogSource(snapshot: catalog ?? _catalog()),
  activityEvidenceRetriever: CarsActivityEvidenceRetriever(
    source:
        pageSource ??
        _Pages(
          pages ??
              {
                null: _page([_activity(_activityA, _water)]),
              },
        ),
    clock: () => _now.subtract(const Duration(minutes: 1)),
  ),
  crosswalk: crosswalk ?? _crosswalk(),
  clock: () => _now,
);

TouristPlanningProfile _profile({
  required List<String>? preferences,
  bool confirmed = true,
  DateTime? confirmedAt,
  String id = _profileId,
  String userId = _userId,
}) => TouristPlanningProfile(
  id: id,
  userId: userId,
  budgetMin: 0,
  budgetMax: 1000,
  availableHoursPerDay: 4,
  tripDurationDays: 1,
  preferredCategories: preferences,
  currentLat: null,
  currentLng: null,
  travelMode: null,
  createdAt: _now.subtract(const Duration(days: 10)),
  numberOfTourists: 1,
  childrenCount: 0,
  eldersCount: 0,
  preferencesConfirmed: confirmed,
  preferencesConfirmedAt: confirmedAt ?? _now.subtract(const Duration(days: 1)),
);

CarsCanonicalCategoryCatalogSnapshot _catalog({bool complete = true}) =>
    CarsCanonicalCategoryCatalogSnapshot(
      categoryIdentifiers: {_preferenceA, _preferenceB, _destinationCategory},
      sourceReference: 'synthetic categories',
      retrievedAt: _now.subtract(const Duration(hours: 1)),
      retrievalComplete: complete,
    );

CarsVersionedInterestActivityCrosswalk _crosswalk({
  CarsInterestActivityCrosswalkApprovalStatus approvalState =
      CarsInterestActivityCrosswalkApprovalStatus.approved,
  DateTime? revokedAt,
}) => CarsVersionedInterestActivityCrosswalk(
  entries: const [
    CarsInterestActivityCrosswalkEntry(
      preferenceIdentifier: _preferenceA,
      activityCategoryIdentifier: _water,
    ),
    CarsInterestActivityCrosswalkEntry(
      preferenceIdentifier: _preferenceB,
      activityCategoryIdentifier: _nature,
    ),
  ],
  knownActivityCategoryIdentifiers: const [_water, _nature, _cultural],
  sourceReference: 'synthetic crosswalk',
  version: 'test-v1',
  effectiveAt: _now.subtract(const Duration(days: 2)),
  revokedAt: revokedAt,
  approvalState: approvalState,
  approvalReference:
      approvalState == CarsInterestActivityCrosswalkApprovalStatus.approved
      ? 'synthetic review'
      : null,
);

DestinationRecord _destination({
  String id = _destinationId,
  String? categoryId = _destinationCategory,
}) => DestinationRecord(
  id: id,
  name: 'Synthetic destination',
  location: 'Synthetic location',
  lat: 10,
  lng: 10,
  categoryId: categoryId,
  category: 'Unmapped display label',
  rating: 4,
  ratingDataState: DestinationRatingDataState.available,
  ratingVerification: DestinationRatingVerification.verified,
  ratingSource: 'synthetic rating source',
  ratingRetrievedAt: _now.subtract(const Duration(hours: 1)),
  ratingFreshUntil: _now.add(const Duration(days: 1)),
  status: 'active',
  isVerified: true,
  source: DestinationRecordSource.database,
  hasUsableCoordinates: true,
  hasUsableVisitDuration: true,
);

CarsAssessmentPreparationInput _input(DestinationRecord destination) {
  const candidateCoordinate = TravelCoordinate(10, 10);
  const origin = TripOrigin(latitude: 9, longitude: 9);
  final day = DateTime.utc(_now.year, _now.month, _now.day);
  final leg = TravelLegAssessment(
    fromDestinationId: null,
    toDestinationId: destination.id,
    kind: TravelLegKind.originToFirstStop,
    straightLineKm: 9,
    routeDistanceKm: 11,
    estimatedTravelMinutes: 20,
    state: TravelEstimateState.available,
    explanation: 'Synthetic test route.',
    source: 'synthetic route source',
    retrievedAt: _now,
  );
  return CarsAssessmentPreparationInput(
    destination: destination,
    interestActivityMatch: null,
    preferencesConfirmed: true,
    weather: WeatherForecastResult(
      requestedLocation: const WeatherLocation(latitude: 10, longitude: 10),
      providerLatitude: 10,
      providerLongitude: 10,
      providerLocationName: 'Synthetic location',
      providerCountryCode: 'PH',
      providerTimezoneOffsetSeconds: 28800,
      requestedStartDate: day,
      requestedEndDate: day,
      units: WeatherUnits.metric,
      retrievedAt: _now,
      points: const [],
      coverage: WeatherForecastCoverage.available,
      uncoveredDates: const [],
    ),
    budget: CarsBudgetAssessment(
      status: BudgetAssessmentStatus.withinBudget,
      currency: 'PHP',
      knownSubtotal: 100,
      totalCost: 100,
      effectiveBudgetMaximum: 500,
      groupSize: 1,
      adults: 1,
      children: 0,
      elders: 0,
      missingInformation: const [],
      costBreakdown: const {},
    ),
    travel: CarsTravelAssessment(
      days: [
        TravelDayAssessment(
          dayNumber: 1,
          itineraryDate: day,
          availableMinutes: 240,
          totalStraightLineKm: 9,
          totalRouteDistanceKm: 11,
          totalEstimatedTravelMinutes: 20,
          timeCompatibility: AvailableTimeCompatibility.withinAvailableTime,
          legs: [leg],
          limitations: const [],
        ),
      ],
      limitations: const [],
    ),
    availableTimeEvidence: CarsAvailableTimeEvidence(
      candidateDestinationIdentifier: destination.id,
      selectedOrigin: origin,
      candidateDestinationCoordinates: candidateCoordinate,
      selectedTravelMode: PreferredTravelMode.car,
      tripStartDate: day,
      tripEndDate: day,
      tripDurationDays: 1,
      intendedVisitDayNumber: 1,
      intendedVisitDate: day,
      dailyAllocations: [
        CarsDailyAvailableTimeEvidence(
          dayNumber: 1,
          date: day,
          availableDuration: 240,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'fixture:explicit-day-allocation',
          recordedAt: DateTime.utc(2026, 11, 28),
        ),
      ],
      routeEvidence: CarsCandidateRouteDurationEvidence(
        candidateDestinationIdentifier: destination.id,
        originCoordinates: const TravelCoordinate(9, 9),
        destinationCoordinates: candidateCoordinate,
        travelMode: PreferredTravelMode.car,
        duration: 20,
        durationUnit: CarsTimeDurationUnit.minutes,
        providerIdentifier: 'synthetic route source',
        sourceReference: 'synthetic route source',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        retrievedAt: _now,
        validUntil: null,
      ),
      visitDurationEvidence: CarsCandidateVisitDurationEvidence(
        candidateDestinationIdentifier: destination.id,
        duration: 60,
        durationUnit: CarsTimeDurationUnit.minutes,
        sourceReference: 'synthetic visit source',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        evidenceAt: _now,
        retrievedAt: _now,
        validUntil: null,
      ),
      assessedAt: _now,
    ),
    assessedAt: _now,
  );
}

CarsRecommendationAssessmentRecord _record(
  CarsAssessmentPreparationInput input,
) => CarsRecommendationAssessmentRecord(
  assessmentInput: input,
  eligibility: CarsRecommendationEligibilityInput(
    existsInDataset: true,
    approvalStatus: 'approved',
    accreditationStatus: 'accredited',
  ),
);

CarsActivityEvidencePage _page(
  List<CarsActivitySourceRecord> records, {
  bool more = false,
  String? next,
}) => CarsActivityEvidencePage(
  records: records,
  hasMore: more,
  nextPageToken: next,
);

CarsActivitySourceRecord _activity(
  String id,
  String category, {
  String destinationId = _destinationId,
  bool? active = true,
  bool? published = true,
}) => CarsActivitySourceRecord(
  activityIdentifier: id,
  destinationIdentifier: destinationId,
  categoryCode: category,
  isActive: active,
  isPublished: published,
);

class _BaseSource implements CarsRecommendationAssessmentSource {
  final List<CarsRecommendationAssessmentRecord> records;
  _BaseSource(this.records);

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async => records;
}

class _ProfileSource implements CarsCurrentPlanningProfileSource {
  final TouristPlanningProfile? profile;
  _ProfileSource(this.profile);

  @override
  Future<TouristPlanningProfile?> loadCurrentProfile() async => profile;
}

class _CatalogSource implements CarsCanonicalCategoryCatalogSource {
  final CarsCanonicalCategoryCatalogSnapshot? snapshot;
  final Object? failure;
  _CatalogSource({this.snapshot, this.failure});

  @override
  Future<CarsCanonicalCategoryCatalogSnapshot> loadCategoryCatalog() async {
    if (failure != null) throw failure!;
    return snapshot!;
  }
}

class _Pages implements CarsActivityEvidencePageSource {
  final Map<String?, Object> pages;
  final List<String?> requested = [];
  _Pages(this.pages);

  @override
  String get sourceReference => 'synthetic activity pages';

  @override
  Future<CarsActivityEvidencePage> fetchPage({
    required String destinationIdentifier,
    required String? pageToken,
  }) async {
    requested.add(pageToken);
    final page = pages[pageToken];
    if (page == null) throw StateError('Synthetic page not found.');
    if (page is! CarsActivityEvidencePage) throw page;
    return page;
  }
}

class _IntegratedPolicy implements CarsApprovedCriterionScoringPolicy {
  const _IntegratedPolicy();

  @override
  String? approvedRuleReferenceFor(CarsCriterion criterion) =>
      'synthetic-test-only:${criterion.name}';

  @override
  double? scoreFor({
    required CarsCriterion criterion,
    required Object evidence,
  }) {
    if (criterion != CarsCriterion.interestActivityMatch) return 0.5;
    final result = const CarsInterestActivityScorer().score(
      CarsPreparedCriterionInput(
        criterion: criterion,
        inputStatus:
            (evidence as CarsInterestActivityMatchAssessment).status ==
                CarsInterestActivityMatchStatus.noPreferenceSelected
            ? CarsAssessmentInputStatus.notApplicable
            : CarsAssessmentInputStatus.available,
        evidence: evidence,
        explanation: 'Synthetic integration fixture.',
        approvedRuleReference: null,
        scoreStatus: CarsScorePreparationStatus.noApprovedRule,
        criterionScore: null,
      ),
    );
    return result.score;
  }
}

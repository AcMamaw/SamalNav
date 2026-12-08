import '../models/destination_record.dart';
import '../models/itinerary_draft.dart';
import '../models/tourist_planning_profile.dart';
import '../services/cars_recommendation_provider.dart';
import '../services/tourist_planning_profile_service.dart';
import 'cars_activity_evidence_retriever.dart';
import 'cars_assessment_input_preparer.dart';
import 'cars_interest_activity_crosswalk.dart';
import 'cars_interest_activity_matcher.dart';
import 'cars_profile_preference_evidence_adapter.dart';

class CarsCanonicalCategoryCatalogSnapshot {
  final Set<String> categoryIdentifiers;
  final String sourceReference;
  final DateTime retrievedAt;
  final bool retrievalComplete;

  CarsCanonicalCategoryCatalogSnapshot({
    required Set<String> categoryIdentifiers,
    required this.sourceReference,
    required this.retrievedAt,
    required this.retrievalComplete,
  }) : categoryIdentifiers = Set.unmodifiable(categoryIdentifiers);
}

abstract interface class CarsCanonicalCategoryCatalogSource {
  Future<CarsCanonicalCategoryCatalogSnapshot> loadCategoryCatalog();
}

/// A caller supplies the current authenticated profile through this boundary.
/// The application implementation below delegates to the authenticated profile
/// service, which derives ownership from its active Supabase session.
abstract interface class CarsCurrentPlanningProfileSource {
  Future<TouristPlanningProfile?> loadCurrentProfile();
}

class AuthenticatedCarsCurrentPlanningProfileSource
    implements CarsCurrentPlanningProfileSource {
  final TouristPlanningProfileService service;

  const AuthenticatedCarsCurrentPlanningProfileSource(this.service);

  @override
  Future<TouristPlanningProfile?> loadCurrentProfile() async =>
      (await service.fetchCurrent())?.profile;
}

/// Decorates the existing destination/eligibility and five-criterion evidence
/// source with qualified interest/activity evidence. It does not query a
/// database itself and has no production category or crosswalk defaults.
class CarsInterestActivityRecommendationAssessmentSource
    implements CarsRecommendationAssessmentSource {
  final CarsRecommendationAssessmentSource destinationEvidenceSource;
  final CarsCurrentPlanningProfileSource profileSource;
  final CarsCanonicalCategoryCatalogSource categoryCatalogSource;
  final CarsActivityEvidenceRetriever activityEvidenceRetriever;
  final CarsVersionedInterestActivityCrosswalk crosswalk;
  final DateTime Function() _clock;

  CarsInterestActivityRecommendationAssessmentSource({
    required this.destinationEvidenceSource,
    required this.profileSource,
    required this.categoryCatalogSource,
    required this.activityEvidenceRetriever,
    required this.crosswalk,
    DateTime Function()? clock,
  }) : _clock = clock ?? _utcNow;

  @override
  Future<List<CarsRecommendationAssessmentRecord>> loadAssessments(
    TripConfiguration trip,
  ) async {
    final records = await destinationEvidenceSource.loadAssessments(trip);
    TouristPlanningProfile? profile;
    try {
      profile = await profileSource.loadCurrentProfile();
    } catch (_) {
      profile = null;
    }

    final assessmentTime = _clock().toUtc();
    CarsCanonicalCategoryCatalogSnapshot? categoryCatalog;
    final preferences = profile?.preferredCategories;
    final needsCategories =
        profile?.preferencesConfirmed == true &&
        profile?.preferencesConfirmedAt != null &&
        !profile!.preferencesConfirmedAt!.isAfter(assessmentTime) &&
        preferences != null &&
        preferences.isNotEmpty;
    if (needsCategories) {
      try {
        categoryCatalog = await categoryCatalogSource.loadCategoryCatalog();
      } catch (_) {
        categoryCatalog = null;
      }
    }

    final output = <CarsRecommendationAssessmentRecord>[];
    for (final record in records) {
      final interest = await _assessDestination(
        profile: profile,
        destination: record.assessmentInput.destination,
        categoryCatalog: categoryCatalog,
        assessedAt: assessmentTime,
      );
      final original = record.assessmentInput;
      output.add(
        CarsRecommendationAssessmentRecord(
          assessmentInput: CarsAssessmentPreparationInput(
            destination: original.destination,
            interestActivityMatch: interest,
            preferencesConfirmed: profile?.preferencesConfirmed == true,
            weather: original.weather,
            budget: original.budget,
            budgetVisitEvidence: original.budgetVisitEvidence,
            travel: original.travel,
            availableTimeEvidence: original.availableTimeEvidence,
            weatherSuitabilityEvidence: original.weatherSuitabilityEvidence,
            distanceThreshold: original.distanceThreshold,
            distanceEvidence: original.distanceEvidence,
            assessedAt: original.assessedAt,
          ),
          eligibility: record.eligibility,
        ),
      );
    }
    return List.unmodifiable(output);
  }

  Future<CarsInterestActivityMatchAssessment> _assessDestination({
    required TouristPlanningProfile? profile,
    required DestinationRecord destination,
    required CarsCanonicalCategoryCatalogSnapshot? categoryCatalog,
    required DateTime assessedAt,
  }) async {
    if (profile == null) {
      return _unavailable(
        CarsInterestActivityMatchStatus.preferenceStateUnavailable,
        profile: null,
        assessedAt: assessedAt,
      );
    }
    if (!_isUuid(profile.id) || !_isUuid(profile.userId)) {
      return _unavailable(
        CarsInterestActivityMatchStatus.preferenceIdentityInvalid,
        profile: profile,
        assessedAt: assessedAt,
      );
    }
    if (destination.source != DestinationRecordSource.database ||
        !_isUuid(destination.id)) {
      return _unavailable(
        CarsInterestActivityMatchStatus.destinationIdentityInvalid,
        profile: profile,
        assessedAt: assessedAt,
      );
    }

    final profileAssessment = CarsProfilePreferenceEvidenceAdapter(
      matcher: CarsInterestActivityMatcher(mapping: crosswalk),
    );
    final preferences = profile.preferredCategories;
    final confirmed =
        profile.preferencesConfirmed &&
        profile.preferencesConfirmedAt != null &&
        !profile.preferencesConfirmedAt!.isAfter(assessedAt) &&
        preferences != null;
    if (!confirmed) {
      return profileAssessment.assess(
        profile: profile,
        destinationIdentifier: destination.id,
        activityEvidence: null,
        assessedAt: assessedAt,
      );
    }

    if (preferences.isEmpty) {
      // Owner-approved no-preference is a distinct 1.0 case. It needs neither
      // category mapping nor activity evidence, but remains behind the explicit
      // persisted confirmation pair parsed by the profile service.
      return profileAssessment.assess(
        profile: profile,
        destinationIdentifier: destination.id,
        activityEvidence: null,
        assessedAt: assessedAt,
      );
    }

    if (categoryCatalog == null ||
        !_catalogIsQualified(categoryCatalog, assessedAt)) {
      return _unavailable(
        CarsInterestActivityMatchStatus.canonicalCategoryCatalogUnavailable,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
      );
    }
    final preferenceIds = preferences.toSet();
    if (preferenceIds.any((id) => !_isUuid(id))) {
      return _unavailable(
        CarsInterestActivityMatchStatus.unsupportedPreferenceIdentifiers,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
      );
    }
    if (preferenceIds.any(
      (id) => !categoryCatalog.categoryIdentifiers.contains(id),
    )) {
      return _unavailable(
        CarsInterestActivityMatchStatus.preferenceCategoryUnknown,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
      );
    }

    final destinationCategoryId = destination.categoryId;
    if (destinationCategoryId == null || !_isUuid(destinationCategoryId)) {
      return _unavailable(
        CarsInterestActivityMatchStatus.destinationCategoryUnavailable,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
      );
    }
    if (!categoryCatalog.categoryIdentifiers.contains(destinationCategoryId)) {
      return _unavailable(
        CarsInterestActivityMatchStatus.destinationCategoryUnknown,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
        destinationCategoryIdentifier: destinationCategoryId,
      );
    }

    final retrieval = await activityEvidenceRetriever.retrieve(
      destinationIdentifier: destination.id,
    );
    if (retrieval.status ==
            CarsActivityEvidenceRetrievalStatus.sourceUnavailable ||
        retrieval.status == CarsActivityEvidenceRetrievalStatus.pageFailed) {
      return _unavailable(
        CarsInterestActivityMatchStatus.activityRetrievalFailed,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
        destinationCategoryIdentifier: destinationCategoryId,
        activityEvidence: retrieval.evidence,
      );
    }
    if (retrieval.status ==
        CarsActivityEvidenceRetrievalStatus.invalidPagination) {
      return _unavailable(
        CarsInterestActivityMatchStatus.activityPaginationIncomplete,
        profile: profile,
        assessedAt: assessedAt,
        categoryCatalog: categoryCatalog,
        destinationCategoryIdentifier: destinationCategoryId,
        activityEvidence: retrieval.evidence,
      );
    }

    return _withDestinationCategory(
      profileAssessment.assess(
        profile: profile,
        destinationIdentifier: destination.id,
        activityEvidence: retrieval.evidence,
        assessedAt: assessedAt,
      ),
      destinationCategoryIdentifier: destinationCategoryId,
      categoryCatalog: categoryCatalog,
    );
  }

  bool _catalogIsQualified(
    CarsCanonicalCategoryCatalogSnapshot catalog,
    DateTime assessedAt,
  ) =>
      catalog.retrievalComplete &&
      catalog.sourceReference.trim().isNotEmpty &&
      !catalog.retrievedAt.isAfter(assessedAt) &&
      catalog.categoryIdentifiers.isNotEmpty &&
      catalog.categoryIdentifiers.every(_isUuid);

  CarsInterestActivityMatchAssessment _unavailable(
    CarsInterestActivityMatchStatus status, {
    required TouristPlanningProfile? profile,
    required DateTime assessedAt,
    CarsCanonicalCategoryCatalogSnapshot? categoryCatalog,
    CarsInterestActivityEvidence? activityEvidence,
    String? destinationCategoryIdentifier,
  }) => _withDestinationCategory(
    CarsInterestActivityMatchAssessment(
      status: status,
      preferenceIdentifiers: profile?.preferredCategories ?? const [],
      preferencesConfirmed: profile?.preferencesConfirmed,
      preferencesConfirmedAt: profile?.preferencesConfirmedAt,
      mappingSourceReference: crosswalk.sourceReference,
      mappingVersion: crosswalk.version,
      mappingWasAuthoritative: crosswalk.isAuthoritative,
      mappingEffectiveAt: crosswalk.effectiveAt,
      mappingRevokedAt: crosswalk.revokedAt,
      mappingApprovalStatus: crosswalk.approvalStatus,
      mappingApprovalReference: crosswalk.approvalReference,
      activitySourceReference: activityEvidence?.sourceReference,
      activityDestinationIdentifier: activityEvidence?.destinationIdentifier,
      activityRecords: activityEvidence?.records,
      activityRetrievedAt: activityEvidence?.retrievedAt,
      activityFreshUntil: activityEvidence?.freshUntil,
      activityRetrievalComplete: activityEvidence?.retrievalComplete,
      activityPaginationComplete: activityEvidence?.paginationComplete,
      assessedAt: assessedAt,
    ),
    destinationCategoryIdentifier: destinationCategoryIdentifier,
    categoryCatalog: categoryCatalog,
  );

  CarsInterestActivityMatchAssessment _withDestinationCategory(
    CarsInterestActivityMatchAssessment assessment, {
    required String? destinationCategoryIdentifier,
    required CarsCanonicalCategoryCatalogSnapshot? categoryCatalog,
  }) => CarsInterestActivityMatchAssessment(
    status: assessment.status,
    preferenceIdentifiers: assessment.preferenceIdentifiers,
    matchedPreferenceIdentifiers: assessment.matchedPreferenceIdentifiers,
    matchedActivityIdentifiers: assessment.matchedActivityIdentifiers,
    preferencesConfirmed: assessment.preferencesConfirmed,
    preferencesConfirmedAt: assessment.preferencesConfirmedAt,
    mappingSourceReference: assessment.mappingSourceReference,
    mappingVersion: assessment.mappingVersion,
    mappingWasAuthoritative: assessment.mappingWasAuthoritative,
    mappingEffectiveAt: assessment.mappingEffectiveAt,
    mappingRevokedAt: assessment.mappingRevokedAt,
    mappingApprovalStatus: assessment.mappingApprovalStatus,
    mappingApprovalReference: assessment.mappingApprovalReference,
    destinationCategoryIdentifier: destinationCategoryIdentifier,
    canonicalCategoryCatalogSourceReference: categoryCatalog?.sourceReference,
    canonicalCategoryCatalogRetrievedAt: categoryCatalog?.retrievedAt,
    canonicalCategoryCatalogComplete: categoryCatalog?.retrievalComplete,
    activitySourceReference: assessment.activitySourceReference,
    activityDestinationIdentifier: assessment.activityDestinationIdentifier,
    activityRecords: assessment.activityRecords,
    activityRetrievedAt: assessment.activityRetrievedAt,
    activityFreshUntil: assessment.activityFreshUntil,
    activityRetrievalComplete: assessment.activityRetrievalComplete,
    activityPaginationComplete: assessment.activityPaginationComplete,
    assessedAt: assessment.assessedAt,
  );

  bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  static DateTime _utcNow() => DateTime.now().toUtc();
}

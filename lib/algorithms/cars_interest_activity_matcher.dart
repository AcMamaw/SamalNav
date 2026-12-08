/// Result states for the CARS tourist-interest / destination-activity input.
/// A numeric score is available only for the two complete, qualified match
/// states and an explicitly confirmed no-preference state.
enum CarsInterestActivityMatchStatus {
  noPreferenceSelected,
  preferenceStateUnavailable,
  preferenceConfirmationUnavailable,
  mappingUnavailable,
  mappingUnapproved,
  mappingRejected,
  mappingInvalid,
  mappingRevoked,
  preferenceIdentityInvalid,
  destinationIdentityInvalid,
  canonicalCategoryCatalogUnavailable,
  preferenceCategoryUnknown,
  destinationCategoryUnavailable,
  destinationCategoryUnknown,
  unsupportedPreferenceIdentifiers,
  unmappedActivityCategoryIdentifiers,
  activityCategoriesUnavailable,
  activityRetrievalFailed,
  activityRetrievalIncomplete,
  activityPaginationIncomplete,
  activityRelationshipsIncomplete,
  activityDestinationMismatch,
  duplicateActivityIdentifiers,
  uncertainActivityPublication,
  inactiveActivityRecords,
  staleActivityEvidence,
  invalidActivityEvidence,
  matched,
  noMatch,
}

class CarsInterestActivityRecordEvidence {
  final String activityIdentifier;
  final String destinationIdentifier;
  final String categoryIdentifier;
  final bool? isActive;
  final bool? isPublished;

  const CarsInterestActivityRecordEvidence({
    required this.activityIdentifier,
    required this.destinationIdentifier,
    required this.categoryIdentifier,
    required this.isActive,
    required this.isPublished,
  });
}

/// One destination's activity query result. An empty [records] list is
/// meaningful only when retrieval and pagination both completed successfully.
class CarsInterestActivityEvidence {
  final String destinationIdentifier;
  final List<CarsInterestActivityRecordEvidence>? records;
  final String? sourceReference;
  final DateTime? retrievedAt;
  final DateTime? freshUntil;
  final bool? retrievalComplete;
  final bool? paginationComplete;

  CarsInterestActivityEvidence({
    required this.destinationIdentifier,
    required List<CarsInterestActivityRecordEvidence>? records,
    required this.sourceReference,
    required this.retrievedAt,
    this.freshUntil,
    required this.retrievalComplete,
    required this.paginationComplete,
  }) : records = records == null ? null : List.unmodifiable(records);
}

class CarsInterestActivityMatchAssessment {
  final CarsInterestActivityMatchStatus status;
  final Set<String> preferenceIdentifiers;
  final Set<String> matchedPreferenceIdentifiers;
  final Set<String> matchedActivityIdentifiers;
  final bool? preferencesConfirmed;
  final DateTime? preferencesConfirmedAt;
  final String? mappingSourceReference;
  final String? mappingVersion;
  final bool? mappingWasAuthoritative;
  final DateTime? mappingEffectiveAt;
  final DateTime? mappingRevokedAt;
  final String? mappingApprovalStatus;
  final String? mappingApprovalReference;
  final String? destinationCategoryIdentifier;
  final String? canonicalCategoryCatalogSourceReference;
  final DateTime? canonicalCategoryCatalogRetrievedAt;
  final bool? canonicalCategoryCatalogComplete;
  final String? activitySourceReference;
  final String? activityDestinationIdentifier;
  final List<CarsInterestActivityRecordEvidence>? activityRecords;
  final DateTime? activityRetrievedAt;
  final DateTime? activityFreshUntil;
  final bool? activityRetrievalComplete;
  final bool? activityPaginationComplete;
  final DateTime? assessedAt;

  CarsInterestActivityMatchAssessment({
    required this.status,
    Iterable<String> preferenceIdentifiers = const [],
    Set<String> matchedPreferenceIdentifiers = const {},
    Set<String> matchedActivityIdentifiers = const {},
    this.preferencesConfirmed,
    this.preferencesConfirmedAt,
    this.mappingSourceReference,
    this.mappingVersion,
    this.mappingWasAuthoritative,
    this.mappingEffectiveAt,
    this.mappingRevokedAt,
    this.mappingApprovalStatus,
    this.mappingApprovalReference,
    this.destinationCategoryIdentifier,
    this.canonicalCategoryCatalogSourceReference,
    this.canonicalCategoryCatalogRetrievedAt,
    this.canonicalCategoryCatalogComplete,
    this.activitySourceReference,
    this.activityDestinationIdentifier,
    List<CarsInterestActivityRecordEvidence>? activityRecords,
    this.activityRetrievedAt,
    this.activityFreshUntil,
    this.activityRetrievalComplete,
    this.activityPaginationComplete,
    this.assessedAt,
  }) : preferenceIdentifiers = Set.unmodifiable(preferenceIdentifiers),
       matchedPreferenceIdentifiers = Set.unmodifiable(
         matchedPreferenceIdentifiers,
       ),
       matchedActivityIdentifiers = Set.unmodifiable(
         matchedActivityIdentifiers,
       ),
       activityRecords = activityRecords == null
           ? null
           : List.unmodifiable(activityRecords);

  int get totalDistinctPreferences => preferenceIdentifiers.length;
  int get matchedDistinctPreferences => matchedPreferenceIdentifiers.length;

  /// Score calculation is performed by the isolated scorer after this
  /// evidence record has reached a scoreable status.
  double? get criterionScore => null;
}

/// An explicit mapping from canonical tourist preference UUIDs to destination
/// activity category identifiers. Display labels are never mapping inputs.
abstract interface class CarsInterestActivityCategoryMapping {
  bool get isAuthoritative;

  Set<String>? activityIdentifiersForPreference(String preferenceIdentifier);
}

/// Mapping provenance and lifecycle are mandatory for a scoreable assessment.
abstract interface class CarsInterestActivityCategoryMappingProvenance {
  String get sourceReference;
  String get version;
  DateTime get effectiveAt;
  DateTime? get revokedAt;
}

abstract interface class CarsInterestActivityCategoryMappingApproval {
  String get approvalStatus;
  String? get approvalReference;
}

/// Optional coverage contract for mappings that can distinguish a known
/// activity category with no preference relationship from an unknown code.
abstract interface class CarsInterestActivityCategoryCoverage {
  bool supportsActivityCategoryIdentifier(String activityCategoryIdentifier);
}

/// Strict assessment of confirmed preferences against complete destination
/// activity evidence. This component does not provide a production crosswalk.
class CarsInterestActivityMatcher {
  final CarsInterestActivityCategoryMapping? mapping;

  const CarsInterestActivityMatcher({this.mapping});

  CarsInterestActivityMatchAssessment assess({
    required String destinationIdentifier,
    required Iterable<String>? touristPreferenceIdentifiers,
    required bool? preferencesConfirmed,
    required DateTime? preferencesConfirmedAt,
    required CarsInterestActivityEvidence? activityEvidence,
    required DateTime assessedAt,
  }) {
    final rawPreferences = touristPreferenceIdentifiers;
    if (rawPreferences == null) {
      return _assessment(
        CarsInterestActivityMatchStatus.preferenceStateUnavailable,
        preferencesConfirmed: preferencesConfirmed,
        preferencesConfirmedAt: preferencesConfirmedAt,
        assessedAt: assessedAt,
      );
    }
    final preferences = rawPreferences.toSet();
    if (preferencesConfirmed != true ||
        preferencesConfirmedAt == null ||
        preferencesConfirmedAt.isAfter(assessedAt)) {
      return _assessment(
        CarsInterestActivityMatchStatus.preferenceConfirmationUnavailable,
        preferences: preferences,
        preferencesConfirmed: preferencesConfirmed,
        preferencesConfirmedAt: preferencesConfirmedAt,
        assessedAt: assessedAt,
      );
    }

    if (preferences.isEmpty) {
      return _assessment(
        CarsInterestActivityMatchStatus.noPreferenceSelected,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        assessedAt: assessedAt,
      );
    }

    final categoryMapping = mapping;
    if (categoryMapping == null) {
      return _assessment(
        CarsInterestActivityMatchStatus.mappingUnavailable,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        assessedAt: assessedAt,
      );
    }
    if (categoryMapping is CarsInterestActivityCategoryMappingApproval &&
        (categoryMapping as CarsInterestActivityCategoryMappingApproval)
                .approvalStatus !=
            'approved') {
      final approvalStatus =
          (categoryMapping as CarsInterestActivityCategoryMappingApproval)
              .approvalStatus;
      return _assessment(
        approvalStatus == 'rejected'
            ? CarsInterestActivityMatchStatus.mappingRejected
            : CarsInterestActivityMatchStatus.mappingUnapproved,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping:
            categoryMapping is CarsInterestActivityCategoryMappingProvenance
            ? categoryMapping as CarsInterestActivityCategoryMappingProvenance
            : null,
        assessedAt: assessedAt,
      );
    }
    if (!categoryMapping.isAuthoritative) {
      return _assessment(
        CarsInterestActivityMatchStatus.mappingUnavailable,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        assessedAt: assessedAt,
      );
    }
    if (categoryMapping is! CarsInterestActivityCategoryMappingProvenance) {
      return _assessment(
        CarsInterestActivityMatchStatus.mappingInvalid,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        assessedAt: assessedAt,
      );
    }
    final provenance =
        categoryMapping as CarsInterestActivityCategoryMappingProvenance;
    if (provenance.sourceReference.trim().isEmpty ||
        provenance.version.trim().isEmpty ||
        provenance.effectiveAt.isAfter(assessedAt)) {
      return _assessment(
        CarsInterestActivityMatchStatus.mappingInvalid,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        assessedAt: assessedAt,
      );
    }
    if (provenance.revokedAt != null &&
        !assessedAt.isBefore(provenance.revokedAt!)) {
      return _assessment(
        CarsInterestActivityMatchStatus.mappingRevoked,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        assessedAt: assessedAt,
      );
    }

    final resolvedByPreference = <String, Set<String>>{};
    for (final preference in preferences) {
      if (!_isUuid(preference)) {
        return _assessment(
          CarsInterestActivityMatchStatus.unsupportedPreferenceIdentifiers,
          preferences: preferences,
          preferencesConfirmed: true,
          preferencesConfirmedAt: preferencesConfirmedAt,
          mapping: provenance,
          assessedAt: assessedAt,
        );
      }
      final categories = categoryMapping.activityIdentifiersForPreference(
        preference,
      );
      if (categories == null ||
          categories.isEmpty ||
          categories.any((value) => value.trim().isEmpty)) {
        return _assessment(
          CarsInterestActivityMatchStatus.unsupportedPreferenceIdentifiers,
          preferences: preferences,
          preferencesConfirmed: true,
          preferencesConfirmedAt: preferencesConfirmedAt,
          mapping: provenance,
          assessedAt: assessedAt,
        );
      }
      resolvedByPreference[preference] = categories;
    }

    final activities = activityEvidence;
    if (activities == null || activities.records == null) {
      return _assessment(
        CarsInterestActivityMatchStatus.activityCategoriesUnavailable,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        assessedAt: assessedAt,
      );
    }
    if (activities.destinationIdentifier != destinationIdentifier) {
      return _assessment(
        CarsInterestActivityMatchStatus.activityDestinationMismatch,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        activities: activities,
        assessedAt: assessedAt,
      );
    }
    if (activities.retrievalComplete != true) {
      return _assessment(
        CarsInterestActivityMatchStatus.activityRetrievalIncomplete,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        activities: activities,
        assessedAt: assessedAt,
      );
    }
    if (activities.paginationComplete != true) {
      return _assessment(
        CarsInterestActivityMatchStatus.activityPaginationIncomplete,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        activities: activities,
        assessedAt: assessedAt,
      );
    }
    if (activities.sourceReference == null ||
        activities.sourceReference!.trim().isEmpty ||
        activities.retrievedAt == null ||
        activities.retrievedAt!.isAfter(assessedAt) ||
        (activities.freshUntil != null &&
            activities.freshUntil!.isBefore(activities.retrievedAt!))) {
      return _assessment(
        CarsInterestActivityMatchStatus.invalidActivityEvidence,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        activities: activities,
        assessedAt: assessedAt,
      );
    }
    if (activities.freshUntil != null &&
        !activities.freshUntil!.isAfter(assessedAt)) {
      return _assessment(
        CarsInterestActivityMatchStatus.staleActivityEvidence,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        activities: activities,
        assessedAt: assessedAt,
      );
    }

    final activityIds = <String>{};
    final qualifiedRecords = <CarsInterestActivityRecordEvidence>[];
    for (final record in activities.records!) {
      if (record.activityIdentifier.trim().isEmpty ||
          record.categoryIdentifier.trim().isEmpty) {
        return _assessment(
          CarsInterestActivityMatchStatus.invalidActivityEvidence,
          preferences: preferences,
          preferencesConfirmed: true,
          preferencesConfirmedAt: preferencesConfirmedAt,
          mapping: provenance,
          activities: activities,
          assessedAt: assessedAt,
        );
      }
      if (!activityIds.add(record.activityIdentifier)) {
        return _assessment(
          CarsInterestActivityMatchStatus.duplicateActivityIdentifiers,
          preferences: preferences,
          preferencesConfirmed: true,
          preferencesConfirmedAt: preferencesConfirmedAt,
          mapping: provenance,
          activities: activities,
          assessedAt: assessedAt,
        );
      }
      if (record.destinationIdentifier != destinationIdentifier) {
        return _assessment(
          CarsInterestActivityMatchStatus.activityDestinationMismatch,
          preferences: preferences,
          preferencesConfirmed: true,
          preferencesConfirmedAt: preferencesConfirmedAt,
          mapping: provenance,
          activities: activities,
          assessedAt: assessedAt,
        );
      }
      if (record.isActive == null || record.isPublished == null) {
        return _assessment(
          CarsInterestActivityMatchStatus.uncertainActivityPublication,
          preferences: preferences,
          preferencesConfirmed: true,
          preferencesConfirmedAt: preferencesConfirmedAt,
          mapping: provenance,
          activities: activities,
          assessedAt: assessedAt,
        );
      }
      if (record.isActive == false || record.isPublished == false) continue;
      qualifiedRecords.add(record);
    }

    final categoryCoverage =
        categoryMapping is CarsInterestActivityCategoryCoverage
        ? categoryMapping as CarsInterestActivityCategoryCoverage
        : null;
    if (categoryCoverage != null &&
        qualifiedRecords.any(
          (record) => !categoryCoverage.supportsActivityCategoryIdentifier(
            record.categoryIdentifier,
          ),
        )) {
      return _assessment(
        CarsInterestActivityMatchStatus.unmappedActivityCategoryIdentifiers,
        preferences: preferences,
        preferencesConfirmed: true,
        preferencesConfirmedAt: preferencesConfirmedAt,
        mapping: provenance,
        activities: activities,
        assessedAt: assessedAt,
      );
    }

    final matchedPreferences = <String>{};
    final matchedActivityIds = <String>{};
    for (final preference in preferences) {
      final categories = resolvedByPreference[preference]!;
      final matchingRecords = qualifiedRecords.where(
        (record) => categories.contains(record.categoryIdentifier),
      );
      final matchingIds = matchingRecords
          .map((record) => record.activityIdentifier)
          .toSet();
      if (matchingIds.isNotEmpty) {
        matchedPreferences.add(preference);
        matchedActivityIds.addAll(matchingIds);
      }
    }
    return _assessment(
      matchedPreferences.isEmpty
          ? CarsInterestActivityMatchStatus.noMatch
          : CarsInterestActivityMatchStatus.matched,
      preferences: preferences,
      matchedPreferences: matchedPreferences,
      matchedActivities: matchedActivityIds,
      preferencesConfirmed: true,
      preferencesConfirmedAt: preferencesConfirmedAt,
      mapping: provenance,
      activities: activities,
      assessedAt: assessedAt,
    );
  }

  CarsInterestActivityMatchAssessment _assessment(
    CarsInterestActivityMatchStatus status, {
    Set<String> preferences = const {},
    Set<String> matchedPreferences = const {},
    Set<String> matchedActivities = const {},
    bool? preferencesConfirmed,
    DateTime? preferencesConfirmedAt,
    CarsInterestActivityCategoryMappingProvenance? mapping,
    CarsInterestActivityEvidence? activities,
    DateTime? assessedAt,
  }) => CarsInterestActivityMatchAssessment(
    status: status,
    preferenceIdentifiers: preferences,
    matchedPreferenceIdentifiers: matchedPreferences,
    matchedActivityIdentifiers: matchedActivities,
    preferencesConfirmed: preferencesConfirmed,
    preferencesConfirmedAt: preferencesConfirmedAt,
    mappingSourceReference: mapping?.sourceReference,
    mappingVersion: mapping?.version,
    mappingWasAuthoritative:
        mapping is CarsInterestActivityCategoryMappingApproval
        ? (mapping as CarsInterestActivityCategoryMappingApproval)
                      .approvalStatus ==
                  'approved' &&
              (mapping as CarsInterestActivityCategoryMappingApproval)
                      .approvalReference
                      ?.trim()
                      .isNotEmpty ==
                  true
        : mapping != null,
    mappingEffectiveAt: mapping?.effectiveAt,
    mappingRevokedAt: mapping?.revokedAt,
    mappingApprovalStatus:
        mapping is CarsInterestActivityCategoryMappingApproval
        ? (mapping as CarsInterestActivityCategoryMappingApproval)
              .approvalStatus
        : null,
    mappingApprovalReference:
        mapping is CarsInterestActivityCategoryMappingApproval
        ? (mapping as CarsInterestActivityCategoryMappingApproval)
              .approvalReference
        : null,
    activitySourceReference: activities?.sourceReference,
    activityDestinationIdentifier: activities?.destinationIdentifier,
    activityRecords: activities?.records,
    activityRetrievedAt: activities?.retrievedAt,
    activityFreshUntil: activities?.freshUntil,
    activityRetrievalComplete: activities?.retrievalComplete,
    activityPaginationComplete: activities?.paginationComplete,
    assessedAt: assessedAt,
  );

  bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  ).hasMatch(value);
}

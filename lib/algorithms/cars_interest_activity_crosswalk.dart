import 'cars_interest_activity_matcher.dart';

enum CarsInterestActivityCrosswalkApprovalStatus { pending, approved, rejected }

/// One explicitly reviewed relationship between a canonical profile preference
/// UUID and an activity category code.
class CarsInterestActivityCrosswalkEntry {
  final String preferenceIdentifier;
  final String activityCategoryIdentifier;

  const CarsInterestActivityCrosswalkEntry({
    required this.preferenceIdentifier,
    required this.activityCategoryIdentifier,
  });
}

/// Immutable, versioned crosswalk implementation for injected use.
///
/// No production instance or mapping entries are bundled. Callers must provide
/// reviewed relationships and explicitly identify the source, version,
/// effective date, and authority state. Lookup is exact and uses identifiers,
/// never labels or inferred similarity.
class CarsVersionedInterestActivityCrosswalk
    implements
        CarsInterestActivityCategoryMapping,
        CarsInterestActivityCategoryMappingProvenance,
        CarsInterestActivityCategoryMappingApproval,
        CarsInterestActivityCategoryCoverage {
  final Map<String, Set<String>> _activityCategoriesByPreference;
  final Set<String> _knownActivityCategoryIdentifiers;

  final CarsInterestActivityCrosswalkApprovalStatus approvalState;

  @override
  final String sourceReference;

  @override
  final String version;

  @override
  final DateTime effectiveAt;

  @override
  final DateTime? revokedAt;

  @override
  final String? approvalReference;

  @override
  String get approvalStatus => approvalState.name;

  @override
  bool get isAuthoritative =>
      approvalState == CarsInterestActivityCrosswalkApprovalStatus.approved &&
      approvalReference?.trim().isNotEmpty == true;

  CarsVersionedInterestActivityCrosswalk({
    required Iterable<CarsInterestActivityCrosswalkEntry> entries,
    required Iterable<String> knownActivityCategoryIdentifiers,
    required this.sourceReference,
    required this.version,
    required this.effectiveAt,
    this.approvalState = CarsInterestActivityCrosswalkApprovalStatus.pending,
    this.approvalReference,
    this.revokedAt,
  }) : _knownActivityCategoryIdentifiers = _validatedCategoryCodes(
         knownActivityCategoryIdentifiers,
       ),
       _activityCategoriesByPreference = _groupEntries(entries) {
    if (sourceReference.trim().isEmpty) {
      throw ArgumentError.value(sourceReference, 'sourceReference');
    }
    if (version.trim().isEmpty) {
      throw ArgumentError.value(version, 'version');
    }
    if (approvalState == CarsInterestActivityCrosswalkApprovalStatus.approved &&
        approvalReference?.trim().isNotEmpty != true) {
      throw ArgumentError.value(
        approvalReference,
        'approvalReference',
        'An approved crosswalk requires a traceable approval reference.',
      );
    }
    if (revokedAt != null && revokedAt!.isBefore(effectiveAt)) {
      throw ArgumentError('revokedAt cannot precede effectiveAt.');
    }
    final unknownRelationships = _activityCategoriesByPreference.values
        .expand((categories) => categories)
        .where(
          (category) => !_knownActivityCategoryIdentifiers.contains(category),
        );
    if (unknownRelationships.isNotEmpty) {
      throw ArgumentError(
        'Every relationship must reference a known activity category code.',
      );
    }
  }

  @override
  Set<String>? activityIdentifiersForPreference(String preferenceIdentifier) =>
      _activityCategoriesByPreference[preferenceIdentifier];

  @override
  bool supportsActivityCategoryIdentifier(String activityCategoryIdentifier) =>
      _knownActivityCategoryIdentifiers.contains(activityCategoryIdentifier);

  static Set<String> _validatedCategoryCodes(Iterable<String> values) {
    final result = values.toSet();
    if (result.isEmpty || result.any((value) => value.trim().isEmpty)) {
      throw ArgumentError(
        'At least one non-empty known activity category code is required.',
      );
    }
    return Set.unmodifiable(result);
  }

  static Map<String, Set<String>> _groupEntries(
    Iterable<CarsInterestActivityCrosswalkEntry> entries,
  ) {
    final grouped = <String, Set<String>>{};
    for (final entry in entries) {
      if (!_isUuid(entry.preferenceIdentifier)) {
        throw ArgumentError.value(
          entry.preferenceIdentifier,
          'preferenceIdentifier',
          'Must be a canonical UUID identifier.',
        );
      }
      if (entry.activityCategoryIdentifier.trim().isEmpty) {
        throw ArgumentError.value(
          entry.activityCategoryIdentifier,
          'activityCategoryIdentifier',
          'Must be a non-empty exact category code.',
        );
      }
      grouped
          .putIfAbsent(entry.preferenceIdentifier, () => <String>{})
          .add(entry.activityCategoryIdentifier);
    }
    return Map.unmodifiable({
      for (final entry in grouped.entries)
        entry.key: Set<String>.unmodifiable(entry.value),
    });
  }

  static bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  ).hasMatch(value);
}

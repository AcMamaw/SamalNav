import '../models/tourist_planning_profile.dart';
import 'cars_interest_activity_matcher.dart';

/// Converts the persisted profile confirmation pair into the strict
/// interest/activity matcher input. It never treats null/empty categories as
/// confirmed no-preference and does not map labels to category identifiers.
class CarsProfilePreferenceEvidenceAdapter {
  final CarsInterestActivityMatcher matcher;

  const CarsProfilePreferenceEvidenceAdapter({
    this.matcher = const CarsInterestActivityMatcher(),
  });

  CarsInterestActivityMatchAssessment assess({
    required TouristPlanningProfile? profile,
    required String destinationIdentifier,
    required CarsInterestActivityEvidence? activityEvidence,
    required DateTime assessedAt,
  }) {
    final categories = profile?.preferredCategories;
    final confirmedAt = profile?.preferencesConfirmedAt;
    final isConfirmed =
        profile?.preferencesConfirmed == true &&
        confirmedAt != null &&
        categories != null;

    return matcher.assess(
      destinationIdentifier: destinationIdentifier,
      touristPreferenceIdentifiers: categories,
      preferencesConfirmed: isConfirmed,
      preferencesConfirmedAt: isConfirmed ? confirmedAt : null,
      activityEvidence: activityEvidence,
      assessedAt: assessedAt,
    );
  }
}

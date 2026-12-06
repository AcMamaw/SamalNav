import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_interest_activity_matcher.dart';
import 'package:samal_nav/algorithms/cars_profile_preference_evidence_adapter.dart';
import 'package:samal_nav/models/tourist_planning_profile.dart';

const _destinationId = 'destination-1';
const _preferenceId = '11111111-1111-4111-8111-111111111111';
final _assessedAt = DateTime.utc(2026, 12, 1);

TouristPlanningProfile _profile({
  List<String>? categories,
  bool confirmed = false,
  DateTime? confirmedAt,
}) => TouristPlanningProfile(
  id: 'profile-1',
  userId: 'tourist-1',
  budgetMin: 0,
  budgetMax: 1000,
  availableHoursPerDay: 8,
  tripDurationDays: 1,
  preferredCategories: categories,
  currentLat: null,
  currentLng: null,
  travelMode: null,
  createdAt: DateTime.utc(2026, 1, 1),
  numberOfTourists: 1,
  childrenCount: 0,
  eldersCount: 0,
  preferencesConfirmed: confirmed,
  preferencesConfirmedAt: confirmedAt,
);

void main() {
  const adapter = CarsProfilePreferenceEvidenceAdapter();

  test('missing profile remains unavailable, not no-preference', () {
    final result = adapter.assess(
      profile: null,
      destinationIdentifier: _destinationId,
      activityEvidence: null,
      assessedAt: _assessedAt,
    );

    expect(
      result.status,
      CarsInterestActivityMatchStatus.preferenceStateUnavailable,
    );
  });

  test('empty but unconfirmed categories are not confirmed no-preference', () {
    final result = adapter.assess(
      profile: _profile(categories: const []),
      destinationIdentifier: _destinationId,
      activityEvidence: null,
      assessedAt: _assessedAt,
    );

    expect(
      result.status,
      CarsInterestActivityMatchStatus.preferenceConfirmationUnavailable,
    );
  });

  test('explicitly confirmed empty categories remain distinct', () {
    final result = adapter.assess(
      profile: _profile(
        categories: const [],
        confirmed: true,
        confirmedAt: DateTime.utc(2026, 11, 30),
      ),
      destinationIdentifier: _destinationId,
      activityEvidence: null,
      assessedAt: _assessedAt,
    );

    expect(result.status, CarsInterestActivityMatchStatus.noPreferenceSelected);
    expect(result.preferencesConfirmed, isTrue);
    expect(result.preferenceIdentifiers, isEmpty);
  });

  test('selected UUIDs are retained but need an authoritative crosswalk', () {
    final result = adapter.assess(
      profile: _profile(
        categories: const [_preferenceId],
        confirmed: true,
        confirmedAt: DateTime.utc(2026, 11, 30),
      ),
      destinationIdentifier: _destinationId,
      activityEvidence: null,
      assessedAt: _assessedAt,
    );

    expect(result.preferenceIdentifiers, {_preferenceId});
    expect(result.status, CarsInterestActivityMatchStatus.mappingUnavailable);
  });
}

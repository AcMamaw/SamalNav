import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_assessment_input_preparer.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_provisional_available_time_scorer.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/itinerary_draft.dart';

void main() {
  const scorer = CarsProvisionalAvailableTimeScorer();
  final assessedAt = DateTime.utc(2026, 11, 28, 4);

  CarsAvailableTimeEvidence evidence({
    String candidateId = 'destination-1',
    TripOrigin? origin,
    TravelCoordinate? destination,
    PreferredTravelMode mode = PreferredTravelMode.car,
    DateTime? tripStart,
    DateTime? tripEnd,
    int tripDays = 1,
    int? intendedDay = 1,
    DateTime? intendedDate,
    List<CarsDailyAvailableTimeEvidence>? allocations,
    double available = 60,
    CarsCandidateRouteDurationEvidence? route,
    double routeDuration = 30,
    CarsTimeDurationUnit routeUnit = CarsTimeDurationUnit.minutes,
    bool omitRoute = false,
    CarsTimeEvidenceAvailability routeAvailability =
        CarsTimeEvidenceAvailability.available,
    CarsCandidateVisitDurationEvidence? visit,
    double visitDuration = 30,
    CarsTimeDurationUnit visitUnit = CarsTimeDurationUnit.minutes,
    bool omitVisit = false,
  }) {
    const selectedOrigin = TripOrigin(latitude: 10, longitude: 20);
    const selectedDestination = TravelCoordinate(11, 21);
    final start = tripStart ?? DateTime.utc(2026, 11, 28);
    final selectedDay = intendedDay;
    return CarsAvailableTimeEvidence(
      candidateDestinationIdentifier: candidateId,
      selectedOrigin: origin ?? selectedOrigin,
      candidateDestinationCoordinates: destination ?? selectedDestination,
      selectedTravelMode: mode,
      tripStartDate: start,
      tripEndDate: tripEnd ?? start.add(Duration(days: tripDays - 1)),
      tripDurationDays: tripDays,
      intendedVisitDayNumber: selectedDay,
      intendedVisitDate:
          intendedDate ??
          (selectedDay == null
              ? null
              : start.add(Duration(days: selectedDay - 1))),
      dailyAllocations:
          allocations ??
          [
            for (var day = 1; day <= tripDays; day++)
              CarsDailyAvailableTimeEvidence(
                dayNumber: day,
                date: start.add(Duration(days: day - 1)),
                availableDuration: day == (selectedDay ?? -1) ? available : 10,
                durationUnit: CarsTimeDurationUnit.minutes,
                sourceReference: 'fixture:explicit-day-allocation',
                recordedAt: assessedAt,
              ),
          ],
      routeEvidence: omitRoute
          ? null
          : route ??
                CarsCandidateRouteDurationEvidence(
                  candidateDestinationIdentifier: candidateId,
                  originCoordinates: TravelCoordinate(
                    (origin ?? selectedOrigin).latitude,
                    (origin ?? selectedOrigin).longitude,
                  ),
                  destinationCoordinates: destination ?? selectedDestination,
                  travelMode: mode,
                  duration: routeDuration,
                  durationUnit: routeUnit,
                  providerIdentifier: 'synthetic-test-provider',
                  sourceReference: 'fixture:route-duration',
                  availability: routeAvailability,
                  qualification: CarsTimeEvidenceQualification.verified,
                  retrievedAt: assessedAt.subtract(const Duration(minutes: 5)),
                  validUntil: null,
                ),
      visitDurationEvidence: omitVisit
          ? null
          : visit ??
                CarsCandidateVisitDurationEvidence(
                  candidateDestinationIdentifier: candidateId,
                  duration: visitDuration,
                  durationUnit: visitUnit,
                  sourceReference: 'fixture:qualified-visit-duration',
                  availability: CarsTimeEvidenceAvailability.available,
                  qualification: CarsTimeEvidenceQualification.verified,
                  evidenceAt: assessedAt.subtract(const Duration(days: 1)),
                  retrievedAt: assessedAt.subtract(const Duration(days: 1)),
                  validUntil: null,
                ),
      assessedAt: assessedAt,
    );
  }

  CarsPreparedCriterionInput prepared(CarsAvailableTimeEvidence value) =>
      CarsPreparedCriterionInput(
        criterion: CarsCriterion.availableTravelTimeCompatibility,
        inputStatus: CarsAssessmentInputStatus.available,
        evidence: value,
        explanation: 'synthetic test evidence',
        approvedRuleReference: null,
        scoreStatus: CarsScorePreparationStatus.noApprovedRule,
        criterionScore: null,
      );

  CarsProvisionalAvailableTimeScore calculate(
    CarsAvailableTimeEvidence value,
  ) => scorer.score(prepared: prepared(value), assessedAt: assessedAt);

  test('available time above or equal to required time scores 1.0', () {
    final above = calculate(evidence(available: 120));
    final equal = calculate(evidence(available: 60));
    expect(above.status, CarsAvailableTimeScoreStatus.scored);
    expect(above.score, 1.0);
    expect(equal.score, 1.0);
  });

  test('partial compatibility follows available / required formula', () {
    final result = calculate(evidence(available: 30));
    expect(result.status, CarsAvailableTimeScoreStatus.scored);
    expect(result.score, 0.5);
    expect(result.availableMinutes, 30);
    expect(result.requiredMinutes, 60);
  });

  test('zero available time is a valid zero score', () {
    final result = calculate(evidence(available: 0));
    expect(result.status, CarsAvailableTimeScoreStatus.scored);
    expect(result.score, 0.0);
    expect(CarsScoreContract.accepts(result.score!), isTrue);
  });

  test(
    'day allocation without source and recorded-time provenance is insufficient',
    () {
      final result = calculate(
        evidence(
          allocations: [
            CarsDailyAvailableTimeEvidence(
              dayNumber: 1,
              date: DateTime.utc(2026, 11, 28),
              availableDuration: 60,
              durationUnit: CarsTimeDurationUnit.minutes,
            ),
          ],
        ),
      );

      expect(result.status, CarsAvailableTimeScoreStatus.insufficientData);
      expect(result.score, isNull);
    },
  );

  test('zero route duration is valid when visit duration is positive', () {
    final result = calculate(evidence(routeDuration: 0, visitDuration: 30));
    expect(result.score, 1.0);
    expect(result.requiredMinutes, 30);
  });

  test('duration units convert explicitly to minutes', () {
    final result = calculate(
      evidence(
        available: 1,
        routeDuration: 0.5,
        routeUnit: CarsTimeDurationUnit.hours,
        visitDuration: 30,
      ),
    );
    expect(result.requiredMinutes, 60);
    expect(result.score, 1 / 60);
  });

  test('zero total required time is insufficient, not zero-imputed', () {
    final result = calculate(evidence(routeDuration: 0, visitDuration: 0));
    expect(result.status, CarsAvailableTimeScoreStatus.insufficientData);
    expect(result.score, isNull);
  });

  test('negative and non-finite duration or allowance is rejected', () {
    for (final invalid in [
      evidence(available: -1),
      evidence(available: double.nan),
      evidence(available: double.infinity),
      evidence(routeDuration: -1),
      evidence(routeDuration: double.infinity),
      evidence(visitDuration: -1),
      evidence(visitDuration: double.nan),
    ]) {
      final result = calculate(invalid);
      expect(result.status, CarsAvailableTimeScoreStatus.insufficientData);
      expect(result.score, isNull);
    }
  });

  test('missing and unverified route or visit evidence is insufficient', () {
    final noRoute = evidence(omitRoute: true);
    final missingRoute = CarsAvailableTimeEvidence(
      candidateDestinationIdentifier: noRoute.candidateDestinationIdentifier,
      selectedOrigin: noRoute.selectedOrigin,
      candidateDestinationCoordinates: noRoute.candidateDestinationCoordinates,
      selectedTravelMode: noRoute.selectedTravelMode,
      tripStartDate: noRoute.tripStartDate,
      tripEndDate: noRoute.tripEndDate,
      tripDurationDays: noRoute.tripDurationDays,
      intendedVisitDayNumber: noRoute.intendedVisitDayNumber,
      intendedVisitDate: noRoute.intendedVisitDate,
      dailyAllocations: noRoute.dailyAllocations,
      routeEvidence: null,
      visitDurationEvidence: noRoute.visitDurationEvidence,
      assessedAt: assessedAt,
    );
    final base = evidence();
    final unverifiedVisit = CarsCandidateVisitDurationEvidence(
      candidateDestinationIdentifier: 'destination-1',
      duration: 30,
      durationUnit: CarsTimeDurationUnit.minutes,
      sourceReference: 'fixture:unverified',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.unverified,
      evidenceAt: assessedAt,
      retrievedAt: assessedAt,
      validUntil: null,
    );
    expect(
      calculate(missingRoute).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(evidence(omitVisit: true)).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(
        evidence(routeAvailability: CarsTimeEvidenceAvailability.unavailable),
      ).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(evidence(visit: unverifiedVisit)).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      base.visitDurationEvidence!.qualification,
      CarsTimeEvidenceQualification.verified,
    );
  });

  test('candidate, origin and mode must match provider route evidence', () {
    final base = evidence();
    final mismatchedRoute = CarsCandidateRouteDurationEvidence(
      candidateDestinationIdentifier: 'other-destination',
      originCoordinates: const TravelCoordinate(10, 20),
      destinationCoordinates: const TravelCoordinate(11, 21),
      travelMode: PreferredTravelMode.car,
      duration: 30,
      durationUnit: CarsTimeDurationUnit.minutes,
      providerIdentifier: 'synthetic-test-provider',
      sourceReference: 'fixture:route-duration',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.verified,
      retrievedAt: assessedAt,
      validUntil: null,
    );
    expect(
      calculate(evidence(route: mismatchedRoute)).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    final wrongOrigin = CarsCandidateRouteDurationEvidence(
      candidateDestinationIdentifier: 'destination-1',
      originCoordinates: const TravelCoordinate(12, 22),
      destinationCoordinates: const TravelCoordinate(11, 21),
      travelMode: PreferredTravelMode.car,
      duration: 30,
      durationUnit: CarsTimeDurationUnit.minutes,
      providerIdentifier: 'synthetic-test-provider',
      sourceReference: 'fixture:wrong-origin',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.verified,
      retrievedAt: assessedAt,
      validUntil: null,
    );
    final wrongMode = CarsCandidateRouteDurationEvidence(
      candidateDestinationIdentifier: 'destination-1',
      originCoordinates: const TravelCoordinate(10, 20),
      destinationCoordinates: const TravelCoordinate(11, 21),
      travelMode: PreferredTravelMode.walking,
      duration: 30,
      durationUnit: CarsTimeDurationUnit.minutes,
      providerIdentifier: 'synthetic-test-provider',
      sourceReference: 'fixture:wrong-mode',
      availability: CarsTimeEvidenceAvailability.available,
      qualification: CarsTimeEvidenceQualification.verified,
      retrievedAt: assessedAt,
      validUntil: null,
    );
    expect(
      calculate(evidence(route: wrongOrigin)).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(evidence(route: wrongMode)).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(base.routeEvidence!.providerIdentifier, 'synthetic-test-provider');
  });

  test('intended day must be explicit, in range, and allocated', () {
    final missingDay = evidence(intendedDay: null);
    final outside = evidence(intendedDay: 2);
    final noAllocations = evidence(allocations: const []);
    expect(
      calculate(missingDay).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(outside).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(noAllocations).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
  });

  test('multi-day trip uses only explicit intended-day allocation', () {
    final result = calculate(
      evidence(
        tripDays: 2,
        intendedDay: 2,
        available: 30,
        allocations: [
          CarsDailyAvailableTimeEvidence(
            dayNumber: 1,
            date: DateTime.utc(2026, 11, 28),
            availableDuration: 500,
            durationUnit: CarsTimeDurationUnit.minutes,
            sourceReference: 'fixture:explicit-day-allocation',
            recordedAt: assessedAt,
          ),
          CarsDailyAvailableTimeEvidence(
            dayNumber: 2,
            date: DateTime.utc(2026, 11, 29),
            availableDuration: 30,
            durationUnit: CarsTimeDurationUnit.minutes,
            sourceReference: 'fixture:explicit-day-allocation',
            recordedAt: assessedAt,
          ),
        ],
        routeDuration: 30,
        visitDuration: 30,
      ),
    );
    expect(result.score, 0.5);
    expect(result.availableMinutes, 30);
  });

  test('inconsistent trip boundaries and stale evidence are rejected', () {
    final inconsistent = evidence(
      tripDays: 2,
      tripEnd: DateTime.utc(2026, 11, 28),
    );
    final staleRoute = CarsCandidateRouteDurationEvidence(
      candidateDestinationIdentifier: 'destination-1',
      originCoordinates: const TravelCoordinate(10, 20),
      destinationCoordinates: const TravelCoordinate(11, 21),
      travelMode: PreferredTravelMode.car,
      duration: 30,
      durationUnit: CarsTimeDurationUnit.minutes,
      providerIdentifier: 'synthetic-test-provider',
      sourceReference: 'fixture:stale-route',
      availability: CarsTimeEvidenceAvailability.stale,
      qualification: CarsTimeEvidenceQualification.verified,
      retrievedAt: assessedAt.subtract(const Duration(days: 2)),
      validUntil: assessedAt.subtract(const Duration(minutes: 1)),
    );
    expect(
      calculate(inconsistent).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
    expect(
      calculate(evidence(route: staleRoute)).status,
      CarsAvailableTimeScoreStatus.insufficientData,
    );
  });

  test('result preserves candidate/day/provider and duration provenance', () {
    final input = evidence();
    final result = calculate(input);
    expect(result.evidence, same(input));
    expect(result.evidence!.candidateDestinationIdentifier, 'destination-1');
    expect(result.evidence!.intendedVisitDayNumber, 1);
    expect(
      result.evidence!.routeEvidence!.sourceReference,
      'fixture:route-duration',
    );
    expect(
      result.evidence!.visitDurationEvidence!.sourceReference,
      'fixture:qualified-visit-duration',
    );
    expect(result.evidence!.assessedAt, assessedAt);
  });

  test(
    'preparer does not treat trip-wide route totals as candidate time evidence',
    () {
      final prepared = CarsPreparedCriterionInput(
        criterion: CarsCriterion.availableTravelTimeCompatibility,
        inputStatus: CarsAssessmentInputStatus.insufficientData,
        evidence: null,
        explanation: 'no candidate-specific evidence',
        approvedRuleReference: null,
        scoreStatus: CarsScorePreparationStatus.evidenceNotScoreable,
        criterionScore: null,
      );
      final result = scorer.score(prepared: prepared, assessedAt: assessedAt);
      expect(result.status, CarsAvailableTimeScoreStatus.insufficientData);
      expect(result.score, isNull);
    },
  );
}

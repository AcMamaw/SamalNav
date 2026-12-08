import 'dart:math' as math;

import '../models/cars_models.dart';
import '../models/itinerary_draft.dart';
import 'cars_assessment_input_preparer.dart';
import 'cars_available_time_evidence.dart';
import 'cars_travel_assessment.dart';

enum CarsAvailableTimeScoreStatus { scored, insufficientData }

/// Result for the owner-approved operational rule. Academic validation and
/// production recommendation integration remain separate.
class CarsProvisionalAvailableTimeScore {
  final CarsAvailableTimeScoreStatus status;
  final double? score;
  final CarsAvailableTimeEvidence? evidence;
  final double? availableMinutes;
  final double? requiredMinutes;
  final String? explanation;

  const CarsProvisionalAvailableTimeScore({
    required this.status,
    required this.score,
    required this.evidence,
    required this.availableMinutes,
    required this.requiredMinutes,
    required this.explanation,
  });

  bool get isOperationallyApproved => true;
  bool get requiresAcademicValidation => true;
}

/// Calculates a candidate's time compatibility for one explicitly selected
/// trip day. It accepts only provenance-bearing, qualified synthetic or
/// provider evidence and never derives time from geometric estimates.
class CarsProvisionalAvailableTimeScorer {
  const CarsProvisionalAvailableTimeScorer();

  CarsProvisionalAvailableTimeScore score({
    required CarsPreparedCriterionInput prepared,
    required DateTime assessedAt,
  }) {
    if (prepared.criterion != CarsCriterion.availableTravelTimeCompatibility ||
        prepared.inputStatus != CarsAssessmentInputStatus.available ||
        prepared.evidence is! CarsAvailableTimeEvidence) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        explanation:
            'Required candidate-specific time evidence is unavailable.',
      );
    }
    final evidence = prepared.evidence! as CarsAvailableTimeEvidence;
    final structural = _validateStructure(evidence);
    if (structural != null) {
      return _result(
        structural.$1,
        evidence: evidence,
        explanation: structural.$2,
      );
    }

    final origin = evidence.selectedOrigin!;
    final destination = evidence.candidateDestinationCoordinates!;
    final mode = evidence.selectedTravelMode!;
    final start = _dateOnly(evidence.tripStartDate!);
    final end = _dateOnly(evidence.tripEndDate!);
    final intendedDate = _dateOnly(evidence.intendedVisitDate!);
    final intendedDay = evidence.intendedVisitDayNumber!;
    final durationDays = evidence.tripDurationDays!;

    if (evidence.assessedAt.isAfter(assessedAt)) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        explanation: 'Evidence assessment timestamp is in the future.',
      );
    }
    if (evidence.candidateDestinationIdentifier.trim().isEmpty ||
        !origin.hasValidCoordinates ||
        !destination.isValid ||
        intendedDay < 1 ||
        intendedDay > durationDays ||
        !_sameDate(intendedDate, start.add(Duration(days: intendedDay - 1))) ||
        intendedDate.isBefore(start) ||
        intendedDate.isAfter(end)) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        explanation: 'Trip day, dates, or selected coordinates are invalid.',
      );
    }

    final allocations = evidence.dailyAllocations!;
    final allocationForDay = allocations
        .where((allocation) => allocation.dayNumber == intendedDay)
        .toList();
    if (allocationForDay.length != 1) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        explanation:
            'Exactly one explicit allocation is required for the intended day.',
      );
    }
    final allocatedDayNumbers = <int>{};
    for (final allocation in allocations) {
      if (allocation.dayNumber < 1 ||
          allocation.dayNumber > durationDays ||
          !allocatedDayNumbers.add(allocation.dayNumber) ||
          !_sameDate(
            _dateOnly(allocation.date),
            start.add(Duration(days: allocation.dayNumber - 1)),
          )) {
        return _result(
          CarsAvailableTimeScoreStatus.insufficientData,
          evidence: evidence,
          explanation:
              'A daily allocation conflicts with the trip date boundaries.',
        );
      }
    }
    final available = _durationMinutes(
      allocationForDay.single.availableDuration,
      allocationForDay.single.durationUnit,
    );
    if (available == null ||
        !available.isFinite ||
        available < 0 ||
        allocationForDay.single.sourceReference?.trim().isNotEmpty != true ||
        allocationForDay.single.recordedAt == null ||
        allocationForDay.single.recordedAt!.isAfter(assessedAt)) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        explanation:
            'Available minutes need finite nonnegative values and explicit source/time provenance.',
      );
    }

    final route = evidence.routeEvidence!;
    final routeQualification = _validateRoute(
      route,
      evidence: evidence,
      origin: origin,
      destination: destination,
      mode: mode,
      assessedAt: assessedAt,
    );
    if (routeQualification != null) {
      return _result(
        routeQualification.$1,
        evidence: evidence,
        availableMinutes: available,
        explanation: routeQualification.$2,
      );
    }

    final visit = evidence.visitDurationEvidence!;
    final visitQualification = _validateVisit(visit, evidence, assessedAt);
    if (visitQualification != null) {
      return _result(
        visitQualification.$1,
        evidence: evidence,
        availableMinutes: available,
        explanation: visitQualification.$2,
      );
    }

    final routeMinutes = _durationMinutes(route.duration, route.durationUnit);
    final visitMinutes = _durationMinutes(visit.duration, visit.durationUnit);
    if (routeMinutes == null ||
        visitMinutes == null ||
        !routeMinutes.isFinite ||
        !visitMinutes.isFinite ||
        routeMinutes < 0 ||
        visitMinutes < 0) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        availableMinutes: available,
        explanation:
            'Route and visit durations must be finite and nonnegative.',
      );
    }
    final required = routeMinutes + visitMinutes;
    if (!required.isFinite) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        availableMinutes: available,
        explanation: 'Combined required duration is not finite.',
      );
    }
    if (required <= 0) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        availableMinutes: available,
        requiredMinutes: required,
        explanation: 'Required duration must be strictly positive.',
      );
    }
    final value = math.min(1.0, available / required);
    if (!CarsScoreContract.accepts(value)) {
      return _result(
        CarsAvailableTimeScoreStatus.insufficientData,
        evidence: evidence,
        availableMinutes: available,
        requiredMinutes: required,
        explanation: 'Calculated score violates the shared [0,1] contract.',
      );
    }
    return _result(
      CarsAvailableTimeScoreStatus.scored,
      evidence: evidence,
      score: value,
      availableMinutes: available,
      requiredMinutes: required,
      explanation: 'Score = min(1, availableMinutes / requiredMinutes).',
    );
  }

  (CarsAvailableTimeScoreStatus, String)? _validateStructure(
    CarsAvailableTimeEvidence evidence,
  ) {
    if (evidence.selectedOrigin == null ||
        evidence.candidateDestinationCoordinates == null ||
        evidence.selectedTravelMode == null ||
        evidence.tripStartDate == null ||
        evidence.tripEndDate == null ||
        evidence.tripDurationDays == null ||
        evidence.intendedVisitDayNumber == null ||
        evidence.intendedVisitDate == null ||
        evidence.dailyAllocations == null ||
        evidence.routeEvidence == null ||
        evidence.visitDurationEvidence == null) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'One or more required time-evidence fields are missing.',
      );
    }
    if (evidence.tripDurationDays! < 1 ||
        !_sameDate(
          _dateOnly(evidence.tripEndDate!),
          _dateOnly(
            evidence.tripStartDate!,
          ).add(Duration(days: evidence.tripDurationDays! - 1)),
        )) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Trip duration and start/end dates are inconsistent.',
      );
    }
    if (evidence.dailyAllocations!.isEmpty) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'No explicit daily available-time allocation was supplied.',
      );
    }
    return null;
  }

  (CarsAvailableTimeScoreStatus, String)? _validateRoute(
    CarsCandidateRouteDurationEvidence route, {
    required CarsAvailableTimeEvidence evidence,
    required TripOrigin origin,
    required TravelCoordinate destination,
    required PreferredTravelMode mode,
    required DateTime assessedAt,
  }) {
    if (route.availability == CarsTimeEvidenceAvailability.stale ||
        (route.validUntil != null && !route.validUntil!.isAfter(assessedAt))) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Provider route-duration evidence is stale.',
      );
    }
    if (route.availability == CarsTimeEvidenceAvailability.unavailable ||
        route.qualification == CarsTimeEvidenceQualification.unverified ||
        route.providerIdentifier.trim().isEmpty ||
        route.sourceReference.trim().isEmpty) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Qualified provider route-duration evidence is unavailable.',
      );
    }
    if (route.availability == CarsTimeEvidenceAvailability.invalid ||
        !route.originCoordinates.isValid ||
        !route.destinationCoordinates.isValid ||
        !route.duration.isFinite ||
        route.duration < 0 ||
        route.retrievedAt.isAfter(assessedAt)) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Provider route-duration evidence is invalid.',
      );
    }
    if (route.candidateDestinationIdentifier !=
            evidence.candidateDestinationIdentifier ||
        !_samePoint(
          route.originCoordinates,
          origin.latitude,
          origin.longitude,
        ) ||
        !_samePoint(
          route.destinationCoordinates,
          destination.latitude,
          destination.longitude,
        ) ||
        route.travelMode != mode) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Route evidence does not match this candidate, origin, or mode.',
      );
    }
    return null;
  }

  (CarsAvailableTimeScoreStatus, String)? _validateVisit(
    CarsCandidateVisitDurationEvidence visit,
    CarsAvailableTimeEvidence evidence,
    DateTime assessedAt,
  ) {
    if (visit.availability == CarsTimeEvidenceAvailability.stale ||
        (visit.validUntil != null && !visit.validUntil!.isAfter(assessedAt))) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Visit-duration evidence is stale.',
      );
    }
    if (visit.availability == CarsTimeEvidenceAvailability.unavailable ||
        visit.qualification == CarsTimeEvidenceQualification.unverified ||
        visit.sourceReference.trim().isEmpty) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Qualified visit-duration evidence is unavailable.',
      );
    }
    if (visit.availability == CarsTimeEvidenceAvailability.invalid ||
        !visit.duration.isFinite ||
        visit.duration < 0 ||
        visit.evidenceAt.isAfter(assessedAt) ||
        (visit.retrievedAt?.isAfter(assessedAt) ?? false)) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Visit-duration evidence is invalid.',
      );
    }
    if (visit.candidateDestinationIdentifier !=
        evidence.candidateDestinationIdentifier) {
      return (
        CarsAvailableTimeScoreStatus.insufficientData,
        'Visit-duration evidence belongs to another candidate.',
      );
    }
    return null;
  }

  bool _samePoint(TravelCoordinate point, double latitude, double longitude) =>
      point.latitude == latitude && point.longitude == longitude;

  double? _durationMinutes(double value, CarsTimeDurationUnit unit) {
    if (!value.isFinite || value < 0) return null;
    final minutes = unit.toMinutes(value);
    return minutes.isFinite ? minutes : null;
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  CarsProvisionalAvailableTimeScore _result(
    CarsAvailableTimeScoreStatus status, {
    CarsAvailableTimeEvidence? evidence,
    double? score,
    double? availableMinutes,
    double? requiredMinutes,
    String? explanation,
  }) => CarsProvisionalAvailableTimeScore(
    status: status,
    score: score,
    evidence: evidence,
    availableMinutes: availableMinutes,
    requiredMinutes: requiredMinutes,
    explanation: explanation,
  );
}

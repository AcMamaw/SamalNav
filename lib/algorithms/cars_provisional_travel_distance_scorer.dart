import 'dart:math' as math;

import '../models/cars_models.dart';
import 'cars_assessment_input_preparer.dart';
import 'cars_travel_assessment.dart';

enum CarsDistanceUnit { kilometers, miles, meters }

/// Explicit threshold configuration. There is deliberately no production
/// default for D_max.
class CarsDistanceThreshold {
  final double value;
  final CarsDistanceUnit unit;
  final String? sourceReference;
  final String? version;
  final String? applicableDestinationIdentifier;

  const CarsDistanceThreshold({
    required this.value,
    required this.unit,
    this.sourceReference,
    this.version,
    this.applicableDestinationIdentifier,
  });
}

enum CarsTravelDistanceScoreStatus {
  scored,
  unavailableEvidence,
  insufficientEvidence,
  staleEvidence,
  invalidEvidence,
  invalidThreshold,
  incompatibleUnits,
  routeLegNotInPreparedAssessment,
}

class CarsProvisionalTravelDistanceScore {
  final CarsTravelDistanceScoreStatus status;
  final double? score;
  final TravelLegAssessment routeEvidence;
  final double? routeDistanceKm;
  final CarsDistanceThreshold? threshold;
  final String? evidenceSource;
  final DateTime? evidenceRetrievedAt;

  const CarsProvisionalTravelDistanceScore({
    required this.status,
    required this.score,
    required this.routeEvidence,
    required this.routeDistanceKm,
    required this.threshold,
    required this.evidenceSource,
    required this.evidenceRetrievedAt,
  });

  bool get isProvisional => true;
}

/// Provisional implementation of the approved operational distance formula:
///
/// `max(0.0, 1.0 - roadDistanceKm / DmaxKm)`.
///
/// `d` is taken only from a provider-backed [TravelLegAssessment.routeDistanceKm]
/// explicitly supplied by the caller. Straight-line geometry is never used.
/// The caller must explicitly configure a positive finite kilometer threshold;
/// the scorer has no default and is not connected to the production provider.
class CarsProvisionalTravelDistanceScorer {
  const CarsProvisionalTravelDistanceScorer();

  CarsProvisionalTravelDistanceScore score({
    required CarsPreparedCriterionInput prepared,
    required TravelLegAssessment routeLeg,
    required CarsDistanceThreshold dMax,
    required DateTime assessedAt,
  }) {
    if (prepared.criterion != CarsCriterion.travelDistanceSuitability ||
        prepared.evidence is! CarsTravelAssessment) {
      return _result(
        CarsTravelDistanceScoreStatus.insufficientEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    final travel = prepared.evidence! as CarsTravelAssessment;
    if (!travel.days.any(
      (day) => day.legs.any((leg) => identical(leg, routeLeg)),
    )) {
      return _result(
        CarsTravelDistanceScoreStatus.routeLegNotInPreparedAssessment,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    if (routeLeg.kind != TravelLegKind.originToFirstStop ||
        routeLeg.fromDestinationId != null ||
        routeLeg.toDestinationId.trim().isEmpty) {
      return _result(
        CarsTravelDistanceScoreStatus.insufficientEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    if (dMax.unit != CarsDistanceUnit.kilometers) {
      return _result(
        CarsTravelDistanceScoreStatus.incompatibleUnits,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }
    if (!dMax.value.isFinite || dMax.value <= 0) {
      return _result(
        CarsTravelDistanceScoreStatus.invalidThreshold,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }
    if (dMax.applicableDestinationIdentifier != null &&
        dMax.applicableDestinationIdentifier != routeLeg.toDestinationId) {
      return _result(
        CarsTravelDistanceScoreStatus.invalidEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    if (routeLeg.state == TravelEstimateState.stale ||
        prepared.inputStatus == CarsAssessmentInputStatus.stale) {
      return _result(
        CarsTravelDistanceScoreStatus.staleEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }
    if (prepared.inputStatus != CarsAssessmentInputStatus.available ||
        routeLeg.state == TravelEstimateState.unavailable ||
        routeLeg.routeDistanceKm == null) {
      return _result(
        prepared.inputStatus == CarsAssessmentInputStatus.unavailable
            ? CarsTravelDistanceScoreStatus.unavailableEvidence
            : CarsTravelDistanceScoreStatus.insufficientEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    final distance = routeLeg.routeDistanceKm!;
    final source = routeLeg.source;
    final retrievedAt = routeLeg.retrievedAt;
    final duration = routeLeg.estimatedTravelMinutes;
    if (duration == null) {
      return _result(
        CarsTravelDistanceScoreStatus.insufficientEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }
    if (!distance.isFinite ||
        distance < 0 ||
        !duration.isFinite ||
        duration < 0 ||
        source == null ||
        source.trim().isEmpty ||
        retrievedAt == null ||
        retrievedAt.isAfter(assessedAt)) {
      return _result(
        CarsTravelDistanceScoreStatus.invalidEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    final score = math.max(0.0, 1.0 - (distance / dMax.value)).toDouble();
    if (!CarsScoreContract.accepts(score)) {
      return _result(
        CarsTravelDistanceScoreStatus.invalidEvidence,
        routeLeg: routeLeg,
        threshold: dMax,
      );
    }

    return _result(
      CarsTravelDistanceScoreStatus.scored,
      routeLeg: routeLeg,
      threshold: dMax,
      score: score,
    );
  }

  CarsProvisionalTravelDistanceScore _result(
    CarsTravelDistanceScoreStatus status, {
    required TravelLegAssessment routeLeg,
    CarsDistanceThreshold? threshold,
    double? score,
  }) => CarsProvisionalTravelDistanceScore(
    status: status,
    score: score,
    routeEvidence: routeLeg,
    routeDistanceKm: routeLeg.routeDistanceKm,
    threshold: threshold,
    evidenceSource: routeLeg.source,
    evidenceRetrievedAt: routeLeg.retrievedAt,
  );
}

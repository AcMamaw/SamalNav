import '../models/cars_models.dart';
import '../services/open_weather_map_service.dart';
import 'cars_assessment_input_preparer.dart';

enum CarsWeatherSuitabilityScoreStatus {
  scored,
  noScoringPolicy,
  unavailableForecast,
  incompleteForecast,
  staleForecast,
  invalidForecast,
  destinationLocationMismatch,
  activityRequirementsUnavailable,
  staleActivityRequirements,
  invalidActivityRequirements,
  invalidPolicyOutput,
  incompleteActivityMapping,
  insufficientEvidence,
}

/// One item per relevant published activity. The caller supplies the approved
/// activity-specific requirement and its provenance.
class CarsWeatherActivityRequirementEvidence {
  final String activityIdentifier;
  final Object requirement;
  final String sourceReference;
  final String? version;
  final String? approvalStatus;
  final String? approvalReference;
  final bool? isActive;
  final bool? isPublished;
  final DateTime retrievedAt;
  final DateTime? freshUntil;

  const CarsWeatherActivityRequirementEvidence({
    required this.activityIdentifier,
    required this.requirement,
    required this.sourceReference,
    this.version,
    this.approvalStatus,
    this.approvalReference,
    this.isActive,
    this.isPublished,
    required this.retrievedAt,
    required this.freshUntil,
  });
}

class CarsWeatherSuitabilityEvidence {
  final WeatherForecastResult forecast;
  final DateTime intendedVisitAt;

  /// Explicit visit window instants, normally supplied in Asia/Manila schedule
  /// semantics and stored as UTC instants. Null only for legacy isolated tests.
  final DateTime? assessmentWindowStart;
  final DateTime? assessmentWindowEnd;
  final List<CarsWeatherActivityRequirementEvidence> activityRequirements;

  CarsWeatherSuitabilityEvidence({
    required this.forecast,
    required this.intendedVisitAt,
    this.assessmentWindowStart,
    this.assessmentWindowEnd,
    required List<CarsWeatherActivityRequirementEvidence> activityRequirements,
  }) : activityRequirements = List.unmodifiable(activityRequirements);
}

/// Destination binding added by the evidence source after checking that the
/// forecast request coordinates match the candidate record.
class CarsWeatherCandidateEvidence {
  final CarsWeatherSuitabilityEvidence assessment;
  final WeatherLocation destinationLocation;
  DateTime? get assessmentWindowStart => assessment.assessmentWindowStart;
  DateTime? get assessmentWindowEnd => assessment.assessmentWindowEnd;

  const CarsWeatherCandidateEvidence({
    required this.assessment,
    required this.destinationLocation,
  });
}

/// Classifies each supplied activity with one approved category value:
/// suitable `1.0`, caution `0.5`, or unsuitable `0.0`. Implementations own the
/// activity-specific interpretation; this module defines no weather thresholds.
abstract interface class CarsWeatherSuitabilityScoringPolicy {
  String get policyId;

  Map<String, double>? scoreByActivity(CarsWeatherSuitabilityEvidence evidence);
}

class CarsProvisionalWeatherSuitabilityScore {
  final CarsWeatherSuitabilityScoreStatus status;
  final double? score;
  final CarsWeatherSuitabilityEvidence? evidence;
  final String? policyId;

  const CarsProvisionalWeatherSuitabilityScore({
    required this.status,
    required this.score,
    required this.evidence,
    required this.policyId,
  });

  bool get isProvisional => true;
}

/// Scores only through a caller-supplied policy after validating prepared
/// forecast coverage, freshness, destination location, and activity evidence.
/// The scorer has no default policy and is not connected to live CARS.
class CarsProvisionalWeatherSuitabilityScorer {
  static const double suitableScore = 1.0;
  static const double cautionScore = 0.5;
  static const double unsuitableScore = 0.0;

  const CarsProvisionalWeatherSuitabilityScorer();

  CarsProvisionalWeatherSuitabilityScore score({
    required CarsPreparedCriterionInput prepared,
    required WeatherLocation expectedDestinationLocation,
    required List<CarsWeatherActivityRequirementEvidence>? activityRequirements,
    required DateTime intendedVisitAt,
    required DateTime assessedAt,
    CarsWeatherSuitabilityScoringPolicy? policy,
  }) {
    if (prepared.criterion != CarsCriterion.weatherSuitability) {
      return _result(CarsWeatherSuitabilityScoreStatus.insufficientEvidence);
    }
    final suppliedForecast = prepared.evidence is CarsWeatherCandidateEvidence
        ? (prepared.evidence! as CarsWeatherCandidateEvidence)
              .assessment
              .forecast
        : prepared.evidence;
    if (suppliedForecast is! WeatherForecastResult) {
      return _result(
        prepared.inputStatus == CarsAssessmentInputStatus.unavailable
            ? CarsWeatherSuitabilityScoreStatus.unavailableForecast
            : CarsWeatherSuitabilityScoreStatus.insufficientEvidence,
      );
    }

    final forecast = suppliedForecast;
    final evidence = _weatherStatus(
      forecast,
      expectedDestinationLocation: expectedDestinationLocation,
      intendedVisitAt: intendedVisitAt,
      windowStart: prepared.evidence is CarsWeatherCandidateEvidence
          ? (prepared.evidence! as CarsWeatherCandidateEvidence)
                .assessment
                .assessmentWindowStart
          : null,
      windowEnd: prepared.evidence is CarsWeatherCandidateEvidence
          ? (prepared.evidence! as CarsWeatherCandidateEvidence)
                .assessment
                .assessmentWindowEnd
          : null,
      preparedStatus: prepared.inputStatus,
      assessedAt: assessedAt,
    );
    if (evidence != null) return _result(evidence);

    if (activityRequirements == null || activityRequirements.isEmpty) {
      return _result(
        CarsWeatherSuitabilityScoreStatus.activityRequirementsUnavailable,
      );
    }
    final activityStatus = _activityRequirementsStatus(
      activityRequirements,
      assessedAt,
    );
    if (activityStatus != null) return _result(activityStatus);

    final qualified = CarsWeatherSuitabilityEvidence(
      forecast: forecast,
      intendedVisitAt: intendedVisitAt,
      assessmentWindowStart: prepared.evidence is CarsWeatherCandidateEvidence
          ? (prepared.evidence! as CarsWeatherCandidateEvidence)
                .assessment
                .assessmentWindowStart
          : null,
      assessmentWindowEnd: prepared.evidence is CarsWeatherCandidateEvidence
          ? (prepared.evidence! as CarsWeatherCandidateEvidence)
                .assessment
                .assessmentWindowEnd
          : null,
      activityRequirements: activityRequirements,
    );
    if (policy == null || policy.policyId.trim().isEmpty) {
      return _result(
        CarsWeatherSuitabilityScoreStatus.noScoringPolicy,
        evidence: qualified,
      );
    }

    final activityScores = policy.scoreByActivity(qualified);
    if (activityScores == null) {
      return _result(
        CarsWeatherSuitabilityScoreStatus.insufficientEvidence,
        evidence: qualified,
        policyId: policy.policyId,
      );
    }
    final requiredActivities = activityRequirements
        .map((item) => item.activityIdentifier)
        .toSet();
    if (activityScores.length != requiredActivities.length ||
        !activityScores.keys.every(requiredActivities.contains)) {
      return _result(
        CarsWeatherSuitabilityScoreStatus.incompleteActivityMapping,
        evidence: qualified,
        policyId: policy.policyId,
      );
    }
    if (activityScores.values.any(
      (value) =>
          !CarsScoreContract.accepts(value) ||
          value != suitableScore &&
              value != cautionScore &&
              value != unsuitableScore,
    )) {
      return _result(
        CarsWeatherSuitabilityScoreStatus.invalidPolicyOutput,
        evidence: qualified,
        policyId: policy.policyId,
      );
    }
    final value =
        activityScores.values.fold<double>(0, (sum, score) => sum + score) /
        activityScores.length;
    if (!CarsScoreContract.accepts(value)) {
      return _result(
        CarsWeatherSuitabilityScoreStatus.invalidPolicyOutput,
        evidence: qualified,
        policyId: policy.policyId,
      );
    }
    return _result(
      CarsWeatherSuitabilityScoreStatus.scored,
      score: value,
      evidence: qualified,
      policyId: policy.policyId,
    );
  }

  CarsWeatherSuitabilityScoreStatus? _weatherStatus(
    WeatherForecastResult forecast, {
    required WeatherLocation expectedDestinationLocation,
    required DateTime intendedVisitAt,
    required DateTime? windowStart,
    required DateTime? windowEnd,
    required CarsAssessmentInputStatus preparedStatus,
    required DateTime assessedAt,
  }) {
    if (preparedStatus == CarsAssessmentInputStatus.stale || forecast.isStale) {
      return CarsWeatherSuitabilityScoreStatus.staleForecast;
    }
    if (preparedStatus == CarsAssessmentInputStatus.unavailable ||
        forecast.coverage == WeatherForecastCoverage.unavailable) {
      return CarsWeatherSuitabilityScoreStatus.unavailableForecast;
    }
    if (preparedStatus == CarsAssessmentInputStatus.insufficientData ||
        forecast.coverage == WeatherForecastCoverage.partial) {
      return CarsWeatherSuitabilityScoreStatus.incompleteForecast;
    }
    if (preparedStatus != CarsAssessmentInputStatus.available ||
        forecast.coverage != WeatherForecastCoverage.available) {
      return CarsWeatherSuitabilityScoreStatus.insufficientEvidence;
    }
    if (!intendedVisitAt.isAfter(assessedAt)) {
      return CarsWeatherSuitabilityScoreStatus.staleForecast;
    }
    if ((windowStart == null) != (windowEnd == null) ||
        (windowStart != null &&
            (!windowStart.isUtc ||
                !windowEnd!.isUtc ||
                !windowEnd.isAfter(windowStart) ||
                intendedVisitAt.isBefore(windowStart) ||
                !intendedVisitAt.isBefore(windowEnd)))) {
      return CarsWeatherSuitabilityScoreStatus.incompleteForecast;
    }

    if (!expectedDestinationLocation.hasValidCoordinates ||
        !forecast.requestedLocation.hasValidCoordinates ||
        forecast.requestedLocation.latitude !=
            expectedDestinationLocation.latitude ||
        forecast.requestedLocation.longitude !=
            expectedDestinationLocation.longitude) {
      return CarsWeatherSuitabilityScoreStatus.destinationLocationMismatch;
    }
    if (forecast.retrievedAt.isAfter(assessedAt) ||
        forecast.providerLatitude < -90 ||
        forecast.providerLatitude > 90 ||
        !forecast.providerLatitude.isFinite ||
        forecast.providerLongitude < -180 ||
        forecast.providerLongitude > 180 ||
        !forecast.providerLongitude.isFinite ||
        forecast.points.isEmpty ||
        forecast.requestedEndDate.isBefore(forecast.requestedStartDate)) {
      return CarsWeatherSuitabilityScoreStatus.invalidForecast;
    }
    final intendedLocal = intendedVisitAt.toUtc().add(
      Duration(seconds: forecast.providerTimezoneOffsetSeconds),
    );
    final intendedDate = DateTime.utc(
      intendedLocal.year,
      intendedLocal.month,
      intendedLocal.day,
    );
    final requestedStartDate = DateTime.utc(
      forecast.requestedStartDate.year,
      forecast.requestedStartDate.month,
      forecast.requestedStartDate.day,
    );
    final requestedEndDate = DateTime.utc(
      forecast.requestedEndDate.year,
      forecast.requestedEndDate.month,
      forecast.requestedEndDate.day,
    );
    if (intendedDate.isBefore(requestedStartDate) ||
        intendedDate.isAfter(requestedEndDate)) {
      return CarsWeatherSuitabilityScoreStatus.incompleteForecast;
    }
    for (final point in forecast.points) {
      if (!point.temperature.isFinite ||
          point.conditionMain.trim().isEmpty ||
          point.description.trim().isEmpty) {
        return CarsWeatherSuitabilityScoreStatus.invalidForecast;
      }
    }

    // Coverage is checked again at assessment time because a previously
    // available forecast may have elapsed since the provider response.
    final coveredFutureDates = <DateTime>{};
    for (final point in forecast.points) {
      if (!point.forecastAtUtc.isAfter(assessedAt.toUtc())) continue;
      final providerLocal = point.forecastAtUtc.add(
        Duration(seconds: forecast.providerTimezoneOffsetSeconds),
      );
      coveredFutureDates.add(
        DateTime.utc(
          providerLocal.year,
          providerLocal.month,
          providerLocal.day,
        ),
      );
    }
    var hasAnyFutureCoverage = false;
    var hasMissingDate = false;
    for (
      var date = DateTime.utc(
        forecast.requestedStartDate.year,
        forecast.requestedStartDate.month,
        forecast.requestedStartDate.day,
      );
      !date.isAfter(forecast.requestedEndDate);
      date = date.add(const Duration(days: 1))
    ) {
      if (coveredFutureDates.contains(date)) {
        hasAnyFutureCoverage = true;
      } else {
        hasMissingDate = true;
      }
    }
    if (!hasAnyFutureCoverage) {
      return CarsWeatherSuitabilityScoreStatus.staleForecast;
    }
    if (!coveredFutureDates.contains(intendedDate)) {
      return CarsWeatherSuitabilityScoreStatus.incompleteForecast;
    }
    if (windowStart != null &&
        !forecast.points.any(
          (point) =>
              !point.forecastAtUtc.isBefore(windowStart) &&
              point.forecastAtUtc.isBefore(windowEnd!),
        )) {
      return CarsWeatherSuitabilityScoreStatus.incompleteForecast;
    }
    if (hasMissingDate) {
      return CarsWeatherSuitabilityScoreStatus.incompleteForecast;
    }
    return null;
  }

  CarsWeatherSuitabilityScoreStatus? _activityRequirementsStatus(
    List<CarsWeatherActivityRequirementEvidence> requirements,
    DateTime assessedAt,
  ) {
    final seen = <String>{};
    for (final item in requirements) {
      if (item.activityIdentifier.trim().isEmpty ||
          !seen.add(item.activityIdentifier) ||
          item.requirement is String &&
              (item.requirement as String).trim().isEmpty ||
          item.sourceReference.trim().isEmpty ||
          item.retrievedAt.isAfter(assessedAt)) {
        return CarsWeatherSuitabilityScoreStatus.invalidActivityRequirements;
      }
      if (item.freshUntil == null || !item.freshUntil!.isAfter(assessedAt)) {
        return CarsWeatherSuitabilityScoreStatus.staleActivityRequirements;
      }
    }
    return null;
  }

  CarsProvisionalWeatherSuitabilityScore _result(
    CarsWeatherSuitabilityScoreStatus status, {
    double? score,
    CarsWeatherSuitabilityEvidence? evidence,
    String? policyId,
  }) => CarsProvisionalWeatherSuitabilityScore(
    status: status,
    score: score,
    evidence: evidence,
    policyId: policyId,
  );
}

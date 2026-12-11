/// Outcome of a pure Dynamic Self-Healing mathematical assessment.
///
/// These states describe whether a mathematical result can be calculated;
/// they are not itinerary feasibility states.
enum DshAssessmentStatus {
  assessed,
  insufficientEvidence,
  invalidInput,
  notApplicable,
}

/// Provenance supplied by the caller that qualified evidence before math.
///
/// This value records provenance; it does not itself verify the source.
class DshEvidenceProvenance {
  const DshEvidenceProvenance({
    required this.source,
    required this.reference,
    this.observedAt,
  });

  final String source;
  final String reference;
  final DateTime? observedAt;

  bool get isUsable => source.trim().isNotEmpty && reference.trim().isNotEmpty;
}

enum DshDelayBand { minor, moderate, severe }

enum DshDelayAction {
  updateEtaAndRetainItinerary,
  assessScheduleOrActivityDurationAdjustment,
  assessQualifiedMogaReoptimization,
}

/// Delay score for same-reference, same-unit elapsed travel times.
class DshDelayAssessment {
  const DshDelayAssessment({
    required this.status,
    required this.delay,
    required this.disruptionScore,
    required this.band,
    required this.action,
    required this.reason,
    required this.provenance,
    this.referencePoint,
  });

  final DshAssessmentStatus status;
  final Duration? delay;
  final double? disruptionScore;
  final DshDelayBand? band;
  final DshDelayAction? action;
  final String reason;
  final List<DshEvidenceProvenance> provenance;
  final String? referencePoint;
}

/// Computes D = actual - planned and DS = D / remaining.
/// A negative delay is reported as early arrival and has no delay score.
class DshDelayScorer {
  const DshDelayScorer();

  DshDelayAssessment assess({
    required Duration? actualElapsed,
    required Duration? plannedElapsed,
    required Duration? remainingPlannedTravel,
    required String referencePoint,
    required List<DshEvidenceProvenance> provenance,
  }) {
    final p = List<DshEvidenceProvenance>.unmodifiable(provenance);
    if (actualElapsed == null ||
        plannedElapsed == null ||
        remainingPlannedTravel == null ||
        referencePoint.trim().isEmpty ||
        p.isEmpty ||
        p.any((item) => !item.isUsable)) {
      return _delay(
        DshAssessmentStatus.insufficientEvidence,
        p,
        'Same-reference elapsed timing and provenance are required.',
      );
    }
    if (actualElapsed.isNegative || plannedElapsed.isNegative) {
      return _delay(
        DshAssessmentStatus.invalidInput,
        p,
        'Elapsed travel times cannot be negative.',
      );
    }
    if (remainingPlannedTravel.isNegative) {
      return _delay(
        DshAssessmentStatus.invalidInput,
        p,
        'Remaining planned travel time cannot be negative.',
      );
    }
    if (actualElapsed < plannedElapsed) {
      return DshDelayAssessment(
        status: DshAssessmentStatus.notApplicable,
        delay: actualElapsed - plannedElapsed,
        disruptionScore: null,
        band: null,
        action: null,
        reason: 'Early arrival is separate from delay-related recovery.',
        provenance: p,
        referencePoint: referencePoint,
      );
    }
    if (remainingPlannedTravel == Duration.zero) {
      return _delay(
        DshAssessmentStatus.insufficientEvidence,
        p,
        'A positive remaining planned travel time is required.',
      );
    }

    final delay = actualElapsed - plannedElapsed;
    final score = delay.inMicroseconds / remainingPlannedTravel.inMicroseconds;
    if (!score.isFinite || score < 0) {
      return _delay(
        DshAssessmentStatus.invalidInput,
        p,
        'The calculated disruption score is invalid.',
      );
    }
    final DshDelayBand band;
    final DshDelayAction action;
    if (score < 0.20) {
      band = DshDelayBand.minor;
      action = DshDelayAction.updateEtaAndRetainItinerary;
    } else if (score < 0.40) {
      band = DshDelayBand.moderate;
      action = DshDelayAction.assessScheduleOrActivityDurationAdjustment;
    } else {
      band = DshDelayBand.severe;
      action = DshDelayAction.assessQualifiedMogaReoptimization;
    }
    return DshDelayAssessment(
      status: DshAssessmentStatus.assessed,
      delay: delay,
      disruptionScore: score,
      band: band,
      action: action,
      reason: delay == Duration.zero ? 'No delay.' : 'Delay assessed.',
      provenance: p,
      referencePoint: referencePoint,
    );
  }

  DshDelayAssessment _delay(
    DshAssessmentStatus status,
    List<DshEvidenceProvenance> provenance,
    String reason,
  ) => DshDelayAssessment(
    status: status,
    delay: null,
    disruptionScore: null,
    band: null,
    action: null,
    reason: reason,
    provenance: provenance,
  );
}

enum DshWeatherRiskBand { low, moderate, high }

enum DshWeatherRiskAction {
  retainSubjectToSuitability,
  reassessAffectedActivitiesAndTemporaryAdjustments,
  assessMogaReoptimizationWhenNecessary,
}

/// One explicitly scoped remaining-stop occurrence. Repeated visits must use
/// distinct [occurrenceId] values, even when [destinationId] is the same.
class DshWeatherRiskOccurrence {
  const DshWeatherRiskOccurrence({
    required this.occurrenceId,
    required this.destinationId,
    required this.severity,
    required this.exposure,
    required this.evidenceQualified,
    required this.provenance,
  });

  final String occurrenceId;
  final String destinationId;
  final double? severity;
  final double? exposure;

  /// Set by an upstream qualifier. This pure scorer does not verify source,
  /// destination, visit-window, coverage, or exposure authority bindings.
  final bool evidenceQualified;
  final List<DshEvidenceProvenance> provenance;
}

class DshWeatherRiskAssessment {
  const DshWeatherRiskAssessment({
    required this.status,
    required this.score,
    required this.band,
    required this.action,
    required this.reason,
    required this.provenance,
  });

  final DshAssessmentStatus status;
  final double? score;
  final DshWeatherRiskBand? band;
  final DshWeatherRiskAction? action;
  final String reason;
  final List<DshEvidenceProvenance> provenance;
}

class DshWeatherRiskScorer {
  const DshWeatherRiskScorer();

  DshWeatherRiskAssessment assess({
    required List<String> scopedOccurrenceIds,
    required List<DshWeatherRiskOccurrence> occurrences,
  }) {
    final scope = List<String>.of(scopedOccurrenceIds);
    final evidence = List<DshWeatherRiskOccurrence>.of(occurrences);
    final provenance = List<DshEvidenceProvenance>.unmodifiable(
      evidence.expand((item) => item.provenance),
    );
    if (scope.isEmpty) {
      return _risk(
        DshAssessmentStatus.notApplicable,
        null,
        null,
        null,
        'The applicable remaining-stop scope is empty.',
        provenance,
      );
    }
    if (scope.any((id) => id.trim().isEmpty) ||
        scope.toSet().length != scope.length) {
      return _risk(
        DshAssessmentStatus.invalidInput,
        null,
        null,
        null,
        'Scope occurrence identities must be nonempty and unique.',
        provenance,
      );
    }
    final ids = evidence.map((item) => item.occurrenceId).toList();
    if (ids.any((id) => id.trim().isEmpty) ||
        ids.toSet().length != ids.length) {
      return _risk(
        DshAssessmentStatus.invalidInput,
        null,
        null,
        null,
        'Evidence occurrence identities must be nonempty and unique.',
        provenance,
      );
    }
    if (scope.length != evidence.length || !scope.toSet().containsAll(ids)) {
      return _risk(
        DshAssessmentStatus.insufficientEvidence,
        null,
        null,
        null,
        'Every scoped occurrence must have exactly one evidence record.',
        provenance,
      );
    }
    var total = 0.0;
    for (final occurrence in evidence) {
      final w = occurrence.severity;
      final r = occurrence.exposure;
      if (occurrence.destinationId.trim().isEmpty ||
          !occurrence.evidenceQualified ||
          w == null ||
          r == null ||
          occurrence.provenance.isEmpty ||
          occurrence.provenance.any((item) => !item.isUsable)) {
        return _risk(
          DshAssessmentStatus.insufficientEvidence,
          null,
          null,
          null,
          'Qualified severity, exposure, destination identity and provenance are required for every occurrence.',
          provenance,
        );
      }
      if (!w.isFinite || !r.isFinite || w < 0 || w > 1 || r < 0 || r > 1) {
        return _risk(
          DshAssessmentStatus.invalidInput,
          null,
          null,
          null,
          'Severity and exposure must be finite values in [0,1].',
          provenance,
        );
      }
      total += w * r;
    }
    final score = total / scope.length;
    final DshWeatherRiskBand band;
    final DshWeatherRiskAction action;
    if (score < 0.50) {
      band = DshWeatherRiskBand.low;
      action = DshWeatherRiskAction.retainSubjectToSuitability;
    } else if (score < 0.75) {
      band = DshWeatherRiskBand.moderate;
      action = DshWeatherRiskAction
          .reassessAffectedActivitiesAndTemporaryAdjustments;
    } else {
      band = DshWeatherRiskBand.high;
      action = DshWeatherRiskAction.assessMogaReoptimizationWhenNecessary;
    }
    return _risk(
      DshAssessmentStatus.assessed,
      score,
      band,
      action,
      'Weather risk assessed across the complete explicit scope.',
      provenance,
    );
  }

  DshWeatherRiskAssessment _risk(
    DshAssessmentStatus status,
    double? score,
    DshWeatherRiskBand? band,
    DshWeatherRiskAction? action,
    String reason,
    List<DshEvidenceProvenance> provenance,
  ) => DshWeatherRiskAssessment(
    status: status,
    score: score,
    band: band,
    action: action,
    reason: reason,
    provenance: provenance,
  );
}

enum DshActivitySensitivity {
  indoor(0),
  outdoorWeatherIndependent(0.25),
  outdoorWeatherSensitive(0.75),
  highRiskDuringSevereWeather(1);

  const DshActivitySensitivity(this.value);
  final double value;
}

class DshActivityImpactAssessment {
  const DshActivityImpactAssessment({
    required this.status,
    required this.impact,
    required this.reassessmentRequired,
    required this.reason,
    required this.provenance,
  });

  final DshAssessmentStatus status;
  final double? impact;
  final bool? reassessmentRequired;
  final String reason;
  final List<DshEvidenceProvenance> provenance;
}

class DshActivityImpactScorer {
  const DshActivityImpactScorer();

  DshActivityImpactAssessment assess({
    required double? weatherSeverity,
    required DshActivitySensitivity? sensitivity,
    required double? threshold,
    required bool weatherSeverityQualified,
    required bool classificationAuthoritative,
    required List<DshEvidenceProvenance> provenance,
  }) {
    final p = List<DshEvidenceProvenance>.unmodifiable(provenance);
    if (weatherSeverity == null ||
        sensitivity == null ||
        !weatherSeverityQualified ||
        !classificationAuthoritative ||
        p.isEmpty ||
        p.any((item) => !item.isUsable)) {
      return _activity(
        DshAssessmentStatus.insufficientEvidence,
        null,
        null,
        'Qualified weather severity, authoritative activity classification and provenance are required.',
        p,
      );
    }
    if (!weatherSeverity.isFinite ||
        weatherSeverity < 0 ||
        weatherSeverity > 1) {
      return _activity(
        DshAssessmentStatus.invalidInput,
        null,
        null,
        'Weather severity must be finite and in [0,1].',
        p,
      );
    }
    if (threshold != null &&
        (!threshold.isFinite || threshold < 0 || threshold > 1)) {
      return _activity(
        DshAssessmentStatus.invalidInput,
        null,
        null,
        'An explicit threshold must be finite and in [0,1].',
        p,
      );
    }
    final impact = weatherSeverity * sensitivity.value;
    return _activity(
      DshAssessmentStatus.assessed,
      impact,
      threshold == null ? null : impact >= threshold,
      threshold == null
          ? 'Impact calculated; action determination unavailable without an explicit threshold.'
          : 'Impact and configured threshold assessed.',
      p,
    );
  }

  DshActivityImpactAssessment _activity(
    DshAssessmentStatus status,
    double? impact,
    bool? reassessmentRequired,
    String reason,
    List<DshEvidenceProvenance> provenance,
  ) => DshActivityImpactAssessment(
    status: status,
    impact: impact,
    reassessmentRequired: reassessmentRequired,
    reason: reason,
    provenance: provenance,
  );
}

enum DshWeatherDurationClass { short, prolonged }

class DshWeatherDurationAssessment {
  const DshWeatherDurationAssessment({
    required this.status,
    required this.duration,
    required this.classification,
    required this.reason,
    required this.provenance,
  });

  final DshAssessmentStatus status;
  final Duration? duration;
  final DshWeatherDurationClass? classification;
  final String reason;
  final List<DshEvidenceProvenance> provenance;
}

class DshWeatherDurationAssessor {
  const DshWeatherDurationAssessor();

  DshWeatherDurationAssessment assess({
    required DateTime? start,
    required DateTime? end,
    required bool intervalEvidenceComplete,
    required List<DshEvidenceProvenance> provenance,
  }) {
    final p = List<DshEvidenceProvenance>.unmodifiable(provenance);
    if (start == null ||
        end == null ||
        !intervalEvidenceComplete ||
        p.isEmpty ||
        p.any((item) => !item.isUsable)) {
      return _duration(
        DshAssessmentStatus.insufficientEvidence,
        null,
        null,
        'Complete interval endpoints and provenance are required.',
        p,
      );
    }
    final elapsed = end.difference(start);
    if (elapsed.isNegative) {
      return _duration(
        DshAssessmentStatus.invalidInput,
        null,
        null,
        'Weather interval end precedes its start.',
        p,
      );
    }
    return _duration(
      DshAssessmentStatus.assessed,
      elapsed,
      elapsed <= const Duration(minutes: 60)
          ? DshWeatherDurationClass.short
          : DshWeatherDurationClass.prolonged,
      'Duration assessed; no automatic postponement or restoration is performed.',
      p,
    );
  }

  DshWeatherDurationAssessment _duration(
    DshAssessmentStatus status,
    Duration? duration,
    DshWeatherDurationClass? classification,
    String reason,
    List<DshEvidenceProvenance> provenance,
  ) => DshWeatherDurationAssessment(
    status: status,
    duration: duration,
    classification: classification,
    reason: reason,
    provenance: provenance,
  );
}

enum DshWeatherSeverityChange { improved, unchanged, worsened }

class DshWeatherSeverityChangeAssessment {
  const DshWeatherSeverityChangeAssessment({
    required this.status,
    required this.delta,
    required this.change,
    required this.reason,
    required this.provenance,
  });

  final DshAssessmentStatus status;
  final double? delta;
  final DshWeatherSeverityChange? change;
  final String reason;
  final List<DshEvidenceProvenance> provenance;
}

class DshWeatherSeverityChangeAssessor {
  const DshWeatherSeverityChangeAssessor();

  DshWeatherSeverityChangeAssessment assess({
    required double? previous,
    required double? next,
    required String? previousContextId,
    required String? nextContextId,
    required List<DshEvidenceProvenance> provenance,
  }) {
    final p = List<DshEvidenceProvenance>.unmodifiable(provenance);
    if (previous == null ||
        next == null ||
        previousContextId == null ||
        nextContextId == null ||
        previousContextId.trim().isEmpty ||
        nextContextId.trim().isEmpty ||
        p.isEmpty ||
        p.any((item) => !item.isUsable)) {
      return _change(
        DshAssessmentStatus.insufficientEvidence,
        null,
        null,
        'Comparable normalized severity evidence and provenance are required.',
        p,
      );
    }
    if (previousContextId != nextContextId) {
      return _change(
        DshAssessmentStatus.insufficientEvidence,
        null,
        null,
        'Severity values from different assessment contexts cannot be compared.',
        p,
      );
    }
    if (!previous.isFinite ||
        !next.isFinite ||
        previous < 0 ||
        previous > 1 ||
        next < 0 ||
        next > 1) {
      return _change(
        DshAssessmentStatus.invalidInput,
        null,
        null,
        'Severity values must be finite and in [0,1].',
        p,
      );
    }
    final delta = next - previous;
    final change = delta < 0
        ? DshWeatherSeverityChange.improved
        : delta > 0
        ? DshWeatherSeverityChange.worsened
        : DshWeatherSeverityChange.unchanged;
    return _change(
      DshAssessmentStatus.assessed,
      delta,
      change,
      'Severity change assessed; no automatic restoration is performed.',
      p,
    );
  }

  DshWeatherSeverityChangeAssessment _change(
    DshAssessmentStatus status,
    double? delta,
    DshWeatherSeverityChange? change,
    String reason,
    List<DshEvidenceProvenance> provenance,
  ) => DshWeatherSeverityChangeAssessment(
    status: status,
    delta: delta,
    change: change,
    reason: reason,
    provenance: provenance,
  );
}

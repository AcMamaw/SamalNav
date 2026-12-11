import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_assessments.dart';

const provenance = <DshEvidenceProvenance>[
  DshEvidenceProvenance(source: 'test fixture', reference: 'synthetic-1'),
];

void main() {
  group('DshDelayScorer', () {
    const scorer = DshDelayScorer();
    final planned = const Duration(minutes: 180);
    final remaining = const Duration(minutes: 120);

    DshDelayAssessment assessAt(int actualMinutes) => scorer.assess(
      actualElapsed: Duration(minutes: actualMinutes),
      plannedElapsed: planned,
      remainingPlannedTravel: remaining,
      referencePoint: 'same itinerary leg start',
      provenance: provenance,
    );

    test('independent example: 210/180/120 gives .25 moderate', () {
      final result = assessAt(210);
      expect(result.status, DshAssessmentStatus.assessed);
      expect(result.delay, const Duration(minutes: 30));
      expect(result.disruptionScore, closeTo(0.25, 1e-12));
      expect(result.band, DshDelayBand.moderate);
      expect(
        result.action,
        DshDelayAction.assessScheduleOrActivityDurationAdjustment,
      );
      expect(result.provenance, provenance);
    });

    test('classifies values immediately around .20 and .40 boundaries', () {
      final below20 = scorer.assess(
        actualElapsed: const Duration(seconds: 12232, milliseconds: 800),
        plannedElapsed: planned,
        remainingPlannedTravel: remaining,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(below20.disruptionScore, closeTo(0.199, 1e-12));
      expect(below20.band, DshDelayBand.minor);
      final exact20 = scorer.assess(
        actualElapsed: const Duration(minutes: 204),
        plannedElapsed: planned,
        remainingPlannedTravel: remaining,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(exact20.disruptionScore, 0.20);
      expect(exact20.band, DshDelayBand.moderate);
      final below40 = scorer.assess(
        actualElapsed: const Duration(seconds: 13672, milliseconds: 800),
        plannedElapsed: planned,
        remainingPlannedTravel: remaining,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(below40.disruptionScore, closeTo(0.399, 1e-12));
      expect(below40.band, DshDelayBand.moderate);
      final exact40 = scorer.assess(
        actualElapsed: const Duration(minutes: 228),
        plannedElapsed: planned,
        remainingPlannedTravel: remaining,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(exact40.disruptionScore, 0.40);
      expect(exact40.band, DshDelayBand.severe);
    });

    test('zero delay is a genuine zero assessment and is not imputed', () {
      final result = assessAt(180);
      expect(result.status, DshAssessmentStatus.assessed);
      expect(result.disruptionScore, 0);
      expect(result.band, DshDelayBand.minor);
    });

    test('does not cap score above one', () {
      final result = assessAt(330);
      expect(result.disruptionScore, closeTo(1.25, 1e-12));
      expect(result.band, DshDelayBand.severe);
    });

    test('early arrival is separate and has no delay score or action', () {
      final result = assessAt(170);
      expect(result.status, DshAssessmentStatus.notApplicable);
      expect(result.delay, const Duration(minutes: -10));
      expect(result.disruptionScore, isNull);
      expect(result.band, isNull);
      expect(result.action, isNull);
    });

    test('zero denominator and missing evidence are insufficient', () {
      final zero = scorer.assess(
        actualElapsed: planned,
        plannedElapsed: planned,
        remainingPlannedTravel: Duration.zero,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(zero.status, DshAssessmentStatus.insufficientEvidence);
      expect(zero.disruptionScore, isNull);
      final missing = scorer.assess(
        actualElapsed: null,
        plannedElapsed: planned,
        remainingPlannedTravel: remaining,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(missing.status, DshAssessmentStatus.insufficientEvidence);
      expect(missing.disruptionScore, isNull);
    });

    test('negative times are invalid', () {
      final result = scorer.assess(
        actualElapsed: const Duration(seconds: -1),
        plannedElapsed: planned,
        remainingPlannedTravel: remaining,
        referencePoint: 'leg start',
        provenance: provenance,
      );
      expect(result.status, DshAssessmentStatus.invalidInput);
    });
  });

  group('DshWeatherRiskScorer', () {
    const scorer = DshWeatherRiskScorer();
    DshWeatherRiskOccurrence occurrence(
      String id,
      double? severity,
      double? exposure, {
      String destination = 'dest-1',
      bool qualified = true,
      List<DshEvidenceProvenance> evidence = provenance,
    }) => DshWeatherRiskOccurrence(
      occurrenceId: id,
      destinationId: destination,
      severity: severity,
      exposure: exposure,
      evidenceQualified: qualified,
      provenance: evidence,
    );

    test('three outdoor and one indoor heavy-rain stops yield .5625', () {
      final result = scorer.assess(
        scopedOccurrenceIds: const ['a', 'b', 'c', 'd'],
        occurrences: [
          occurrence('a', 0.75, 1),
          occurrence('b', 0.75, 1, destination: 'dest-2'),
          occurrence('c', 0.75, 1, destination: 'dest-3'),
          occurrence('d', 0.75, 0, destination: 'dest-4'),
        ],
      );
      expect(result.score, closeTo(0.5625, 1e-12));
      expect(result.band, DshWeatherRiskBand.moderate);
      expect(
        result.action,
        DshWeatherRiskAction.reassessAffectedActivitiesAndTemporaryAdjustments,
      );
      expect(result.provenance, hasLength(4));
    });

    test('distinguishes product formula from squared severity', () {
      final result = scorer.assess(
        scopedOccurrenceIds: const ['one', 'two'],
        occurrences: [occurrence('one', 1, 0.5), occurrence('two', 0.5, 0)],
      );
      expect(result.score, 0.25);
      expect(result.band, DshWeatherRiskBand.low);
    });

    test('boundaries 0, .50, .75, 1 have exclusive classifications', () {
      DshWeatherRiskAssessment at(double value) => scorer.assess(
        scopedOccurrenceIds: const ['one'],
        occurrences: [occurrence('one', value, 1)],
      );
      expect(at(0).score, 0);
      expect(at(0).band, DshWeatherRiskBand.low);
      expect(at(0.50).band, DshWeatherRiskBand.moderate);
      expect(at(0.75).band, DshWeatherRiskBand.high);
      expect(at(1).score, 1);
      expect(at(1).band, DshWeatherRiskBand.high);
      expect(at(0.499999).band, DshWeatherRiskBand.low);
      expect(at(0.749999).band, DshWeatherRiskBand.moderate);
    });

    test('empty scope is not a zero assessment', () {
      final result = scorer.assess(
        scopedOccurrenceIds: const [],
        occurrences: const [],
      );
      expect(result.status, DshAssessmentStatus.notApplicable);
      expect(result.score, isNull);
    });

    test('missing scoped occurrence cannot reduce denominator', () {
      final result = scorer.assess(
        scopedOccurrenceIds: const ['one', 'two'],
        occurrences: [occurrence('one', 0, 0)],
      );
      expect(result.status, DshAssessmentStatus.insufficientEvidence);
      expect(result.score, isNull);
    });

    test(
      'missing value or provenance is insufficient; out-of-range invalid',
      () {
        final missing = scorer.assess(
          scopedOccurrenceIds: const ['one'],
          occurrences: [occurrence('one', null, 1)],
        );
        expect(missing.status, DshAssessmentStatus.insufficientEvidence);
        final noProvenance = scorer.assess(
          scopedOccurrenceIds: const ['one'],
          occurrences: [occurrence('one', 0.5, 1, evidence: const [])],
        );
        expect(noProvenance.status, DshAssessmentStatus.insufficientEvidence);
        final invalid = scorer.assess(
          scopedOccurrenceIds: const ['one'],
          occurrences: [occurrence('one', 1.01, 1)],
        );
        expect(invalid.status, DshAssessmentStatus.invalidInput);
        final nonFinite = scorer.assess(
          scopedOccurrenceIds: const ['one'],
          occurrences: [occurrence('one', double.infinity, 1)],
        );
        expect(nonFinite.status, DshAssessmentStatus.invalidInput);
        final unqualified = scorer.assess(
          scopedOccurrenceIds: const ['one'],
          occurrences: [occurrence('one', 0.5, 1, qualified: false)],
        );
        expect(unqualified.status, DshAssessmentStatus.insufficientEvidence);
      },
    );

    test(
      'repeated destination visits remain separate by occurrence identity',
      () {
        final result = scorer.assess(
          scopedOccurrenceIds: const ['visit-am', 'visit-pm'],
          occurrences: [
            occurrence('visit-am', 0, 1),
            occurrence('visit-pm', 1, 1, destination: 'dest-1'),
          ],
        );
        expect(result.score, 0.5);
        final duplicate = scorer.assess(
          scopedOccurrenceIds: const ['visit-am', 'visit-am'],
          occurrences: [
            occurrence('visit-am', 0, 1),
            occurrence('visit-am', 1, 1),
          ],
        );
        expect(duplicate.status, DshAssessmentStatus.invalidInput);
      },
    );
  });

  group('DshActivityImpactScorer', () {
    const scorer = DshActivityImpactScorer();
    DshActivityImpactAssessment assess({
      double? weather = 0.75,
      DshActivitySensitivity? sensitivity =
          DshActivitySensitivity.outdoorWeatherSensitive,
      double? threshold = 0.5,
      bool authoritative = true,
    }) => scorer.assess(
      weatherSeverity: weather,
      sensitivity: sensitivity,
      threshold: threshold,
      weatherSeverityQualified: true,
      classificationAuthoritative: authoritative,
      provenance: provenance,
    );

    test('computes .5625 and uses explicit .50 threshold', () {
      final result = assess();
      expect(result.impact, closeTo(0.5625, 1e-12));
      expect(result.reassessmentRequired, isTrue);
    });

    test('exact threshold requires reassessment', () {
      final result = assess(
        weather: 0.5,
        sensitivity: DshActivitySensitivity.highRiskDuringSevereWeather,
      );
      expect(result.impact, 0.5);
      expect(result.reassessmentRequired, isTrue);
    });

    test('below threshold, zero impact and absent threshold are distinct', () {
      expect(assess(weather: 0.25).reassessmentRequired, isFalse);
      final zero = assess(
        weather: 0,
        sensitivity: DshActivitySensitivity.indoor,
      );
      expect(zero.impact, 0);
      expect(zero.reassessmentRequired, isFalse);
      final noThreshold = assess(threshold: null);
      expect(noThreshold.impact, closeTo(0.5625, 1e-12));
      expect(noThreshold.reassessmentRequired, isNull);
    });

    test('missing classification and invalid inputs are not scored', () {
      expect(
        assess(sensitivity: null).status,
        DshAssessmentStatus.insufficientEvidence,
      );
      expect(
        assess(authoritative: false).status,
        DshAssessmentStatus.insufficientEvidence,
      );
      final unqualifiedWeather = scorer.assess(
        weatherSeverity: 0.5,
        sensitivity: DshActivitySensitivity.indoor,
        threshold: 0.5,
        weatherSeverityQualified: false,
        classificationAuthoritative: true,
        provenance: provenance,
      );
      expect(
        unqualifiedWeather.status,
        DshAssessmentStatus.insufficientEvidence,
      );
      expect(assess(threshold: 1.1).status, DshAssessmentStatus.invalidInput);
      expect(
        assess(weather: double.nan).status,
        DshAssessmentStatus.invalidInput,
      );
    });
  });

  group('DshWeatherDurationAssessor', () {
    const assessor = DshWeatherDurationAssessor();
    final start = DateTime.utc(2026, 1, 1);
    DshWeatherDurationAssessment assess(
      Duration duration, {
      bool complete = true,
    }) => assessor.assess(
      start: start,
      end: start.add(duration),
      intervalEvidenceComplete: complete,
      provenance: provenance,
    );

    test('60 minutes is short; 60 minutes and one second is prolonged', () {
      expect(
        assess(const Duration(minutes: 60)).classification,
        DshWeatherDurationClass.short,
      );
      expect(
        assess(const Duration(minutes: 60, seconds: 1)).classification,
        DshWeatherDurationClass.prolonged,
      );
    });

    test(
      'missing or incomplete evidence and reversed intervals do not score',
      () {
        final missing = assessor.assess(
          start: start,
          end: null,
          intervalEvidenceComplete: true,
          provenance: provenance,
        );
        expect(missing.status, DshAssessmentStatus.insufficientEvidence);
        expect(
          assess(const Duration(minutes: 10), complete: false).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        final reversed = assessor.assess(
          start: start,
          end: start.subtract(const Duration(seconds: 1)),
          intervalEvidenceComplete: true,
          provenance: provenance,
        );
        expect(reversed.status, DshAssessmentStatus.invalidInput);
      },
    );
  });

  group('DshWeatherSeverityChangeAssessor', () {
    const assessor = DshWeatherSeverityChangeAssessor();
    DshWeatherSeverityChangeAssessment assess(
      double? previous,
      double? next, {
      String? previousContext = 'same-window',
      String? nextContext = 'same-window',
    }) => assessor.assess(
      previous: previous,
      next: next,
      previousContextId: previousContext,
      nextContextId: nextContext,
      provenance: provenance,
    );

    test('independently calculates improvement, unchanged, and worsening', () {
      final improved = assess(0.75, 0.50);
      expect(improved.delta, -0.25);
      expect(improved.change, DshWeatherSeverityChange.improved);
      expect(assess(0.75, 0.75).change, DshWeatherSeverityChange.unchanged);
      final worsened = assess(0.75, 1);
      expect(worsened.delta, 0.25);
      expect(worsened.change, DshWeatherSeverityChange.worsened);
    });

    test('missing, incomparable and invalid values are not classified', () {
      expect(
        assess(null, 0.5).status,
        DshAssessmentStatus.insufficientEvidence,
      );
      expect(
        assess(0.5, 0.6, previousContext: null).status,
        DshAssessmentStatus.insufficientEvidence,
      );
      expect(
        assess(0.5, 0.6, nextContext: 'different-window').status,
        DshAssessmentStatus.insufficientEvidence,
      );
      expect(assess(0.5, 1.1).status, DshAssessmentStatus.invalidInput);
    });
  });
}

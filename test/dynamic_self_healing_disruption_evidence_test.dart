import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_destination_weather_evidence_adapter.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_assessments.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_disruption_evidence.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/price_info.dart';
import 'package:samal_nav/services/local_itinerary_draft_store.dart';
import 'package:samal_nav/services/open_weather_map_service.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _id = 'dsh-1';
const _revision = '2026-12-01T00:00:00.000Z';

void main() {
  group('DshDelayEvidence', () {
    test('binds tourist-reported same-unit timing to accepted revision', () {
      final context = _context();
      final assessment = _delay().assess(context: context);

      expect(assessment.status, DshAssessmentStatus.assessed);
      expect(assessment.disruptionScore, 0.2);
      expect(assessment.band, DshDelayBand.moderate);
      expect(_delay().isTouristReported, isTrue);
      expect(assessment.provenance.map((item) => item.source), [
        'tourist-report',
        'elapsed-travel-input',
      ]);
    });

    test(
      'preserves zero, early arrival, zero denominator and missing values',
      () {
        expect(
          _delay(
            actual: const Duration(minutes: 30),
            planned: const Duration(minutes: 30),
          ).assess(context: _context()).disruptionScore,
          0,
        );
        expect(
          _delay(
            actual: const Duration(minutes: 29),
            planned: const Duration(minutes: 30),
          ).assess(context: _context()).status,
          DshAssessmentStatus.notApplicable,
        );
        expect(
          _delay(remaining: Duration.zero).assess(context: _context()).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        expect(
          _delay(actual: null).assess(context: _context()).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        expect(
          _delay(
            plannedReference: 'other-reference',
          ).assess(context: _context()).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        expect(
          _delay(
            excludesStopsAndWaiting: false,
          ).assess(context: _context()).status,
          DshAssessmentStatus.insufficientEvidence,
        );
      },
    );

    test(
      'mismatched account, itinerary, revision or directed segment is unavailable',
      () {
        final context = _context();
        expect(
          _delay(
            identity: _identity(account: 'other'),
          ).assess(context: context).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        expect(
          _delay(
            identity: _identity(revision: 'older'),
          ).assess(context: context).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        expect(
          _delay(
            identity: _identity(itinerary: 'other-itinerary'),
          ).assess(context: context).status,
          DshAssessmentStatus.insufficientEvidence,
        );
        expect(
          _delay(to: 'same').assess(context: context).status,
          DshAssessmentStatus.insufficientEvidence,
        );
      },
    );
  });

  test('weather needs injected qualification and keeps full denominator', () {
    final context = _context();
    final input = _weatherEvidence();
    final assessor = const DshWeatherEvidenceAssessor();
    final unavailable = assessor.assess(
      context: context,
      remainingOccurrenceIds: const ['occ-a', 'occ-b'],
      evidence: [input],
      policy: null,
      assessedAt: DateTime.utc(2026, 12, 3),
    );
    expect(unavailable.risk.status, DshAssessmentStatus.insufficientEvidence);
    expect(unavailable.risk.score, isNull);
    expect(unavailable.activityImpacts['occ-a']!.impact, isNull);

    final complete = assessor.assess(
      context: context,
      remainingOccurrenceIds: const ['occ-a', 'occ-b'],
      evidence: [
        input,
        _weatherEvidence(occurrence: 'occ-b', destination: _b),
      ],
      policy: const _SyntheticWeatherPolicy(),
      assessedAt: DateTime.utc(2026, 12, 3),
    );
    // Independent expected value: (0.8*0.25 + 0.4*1.0) / 2 = 0.30.
    expect(complete.risk.status, DshAssessmentStatus.assessed);
    expect(complete.risk.score, closeTo(0.30, 1e-12));
    expect(complete.activityImpacts['occ-a']!.impact, closeTo(0.6, 1e-12));
    expect(complete.activityImpacts['occ-a']!.reassessmentRequired, isTrue);
    expect(complete.risk.provenance, isNotEmpty);

    final missing = assessor.assess(
      context: context,
      remainingOccurrenceIds: const ['occ-a', 'occ-b'],
      evidence: [input],
      policy: const _SyntheticWeatherPolicy(),
      assessedAt: DateTime.utc(2026, 12, 3),
    );
    expect(missing.risk.status, DshAssessmentStatus.insufficientEvidence);
    expect(missing.risk.score, isNull);

    final stale = assessor.assess(
      context: context,
      remainingOccurrenceIds: const ['occ-a'],
      evidence: [input],
      policy: const _SyntheticWeatherPolicy(fresh: false),
      assessedAt: DateTime.utc(2026, 12, 3),
    );
    expect(stale.risk.status, DshAssessmentStatus.insufficientEvidence);
    expect(stale.risk.score, isNull);

    final noMapping = assessor.assess(
      context: context,
      remainingOccurrenceIds: const ['occ-a'],
      evidence: [input],
      policy: const _SyntheticWeatherPolicy(severityMapping: false),
      assessedAt: DateTime.utc(2026, 12, 3),
    );
    expect(noMapping.risk.status, DshAssessmentStatus.insufficientEvidence);
  });

  test(
    'version handling identifies duplicates, stale and conflicting payloads',
    () {
      final versioning = const DshDisruptionVersioning();
      final first = _identity();
      final duplicate = _identity();
      final newer = _identity(version: 2);
      final conflict = _identity(payloadFingerprint: 'payload-2');
      final results = versioning.classify([first, duplicate, newer, conflict]);
      expect(results.map((item) => item.disposition), [
        DshEvidenceDisposition.conflict,
        DshEvidenceDisposition.conflict,
        DshEvidenceDisposition.accepted,
        DshEvidenceDisposition.conflict,
      ]);
      expect(
        versioning
            .classify([_identity(), _identity()])
            .map((item) => item.disposition),
        [DshEvidenceDisposition.accepted, DshEvidenceDisposition.duplicate],
      );
      expect(
        versioning
            .classify([_identity(), _identity(version: 2)])
            .map((item) => item.disposition),
        [DshEvidenceDisposition.stale, DshEvidenceDisposition.accepted],
      );
      expect(
        versioning
            .classify([
              _identity(),
              _identity(kind: DshDisruptionKind.qualifiedWeather),
            ])
            .map((item) => item.disposition),
        [DshEvidenceDisposition.accepted, DshEvidenceDisposition.accepted],
      );
    },
  );

  test(
    'impact is read-only, distinguishes future from completed, and binds revision',
    () {
      final context = _context(completed: true);
      final beforeDraft = context.record.draft;
      final beforeStops = List.of(beforeDraft.stops);
      final finding = const DshAcceptedItineraryImpactAssessor().assess(
        context: context,
        identity: _identity(kind: DshDisruptionKind.qualifiedWeather),
        affectedStopOrSegmentId: _b,
        targetQualificationComplete: true,
      );
      expect(finding.status, DshImpactStatus.demonstrated);
      expect(finding.affectedStopIds, [_b]);
      expect(finding.potentialProtectedArrangementIds, ['stay']);
      expect(finding.affectedScheduleIntervals, hasLength(1));
      expect(finding.affectedScheduleIntervals.single.visitStartMinute, 600);
      expect(finding.affectedScheduleIntervals.single.visitEndMinute, isNull);
      expect(finding.completedStopIds, [_a]);
      expect(identical(context.record.draft, beforeDraft), isTrue);
      expect(context.record.draft.stops, beforeStops);

      final stale = const DshAcceptedItineraryImpactAssessor().assess(
        context: context,
        identity: _identity(revision: 'old'),
        affectedStopOrSegmentId: _b,
        targetQualificationComplete: true,
      );
      expect(stale.status, DshImpactStatus.insufficientEvidence);
      expect(stale.completedStopIds, [_a]);
      expect(stale.affectedScheduleIntervals, isEmpty);
    },
  );

  test(
    'directed segment impact includes later stops without feasibility inference',
    () {
      final context = _context();
      final finding = const DshAcceptedItineraryImpactAssessor().assess(
        context: context,
        identity: _identity(kind: DshDisruptionKind.qualifiedWeather),
        affectedStopOrSegmentId: 'a-to-b',
        targetQualificationComplete: true,
      );
      expect(finding.status, DshImpactStatus.demonstrated);
      expect(finding.affectedStopIds, [_b]);
      expect(finding.affectedDays, [2]);
      expect(finding.feasibility, 'feasible');
      expect(finding.diagnostics, contains(contains('no changed itinerary')));
    },
  );

  test(
    'missing visit times and unqualified cross-day continuity stay explicit',
    () {
      final context = _context();
      final finding = const DshAcceptedItineraryImpactAssessor().assess(
        context: context,
        identity: _identity(kind: DshDisruptionKind.qualifiedWeather),
        affectedStopOrSegmentId: _a,
        targetQualificationComplete: true,
      );
      expect(finding.status, DshImpactStatus.demonstrated);
      expect(finding.affectedScheduleIntervals.single.visitStartMinute, isNull);
      expect(finding.affectedScheduleIntervals.single.visitEndMinute, isNull);
      expect(
        finding.missingEvidence,
        contains(contains('complete qualified visit interval')),
      );
      expect(
        finding.missingEvidence,
        contains(contains('Cross-day downstream timing')),
      );
    },
  );

  test(
    'weather changes require comparable contexts and complete interval evidence',
    () {
      final context = _context();
      const assessor = DshWeatherChangeAssessor();
      final evidence = DshWeatherChangeEvidence(
        identity: _identity(kind: DshDisruptionKind.qualifiedWeather),
        previousSeverity: 0.75,
        nextSeverity: 0.50,
        previousContextId: 'same-location-window',
        nextContextId: 'same-location-window',
        weatherStart: DateTime.utc(2026, 12, 1, 10),
        weatherEnd: DateTime.utc(2026, 12, 1, 11),
        intervalCoverageComplete: true,
        provenance: const [
          DshEvidenceProvenance(
            source: 'weather-provider',
            reference: 'change-1',
          ),
        ],
      );
      final assessment = assessor.assess(context: context, evidence: evidence);
      expect(assessment.duration.duration, const Duration(hours: 1));
      expect(assessment.duration.classification, DshWeatherDurationClass.short);
      expect(assessment.severityChange.delta, -0.25);
      expect(
        assessment.severityChange.change,
        DshWeatherSeverityChange.improved,
      );

      final unobserved = assessor.assess(
        context: context,
        evidence: DshWeatherChangeEvidence(
          identity: _identity(kind: DshDisruptionKind.qualifiedWeather),
          previousSeverity: 0.75,
          nextSeverity: 0.50,
          previousContextId: 'first-location',
          nextContextId: 'different-location',
          weatherStart: DateTime.utc(2026, 12, 1, 10),
          weatherEnd: null,
          intervalCoverageComplete: false,
          provenance: evidence.provenance,
        ),
      );
      expect(
        unobserved.duration.status,
        DshAssessmentStatus.insufficientEvidence,
      );
      expect(
        unobserved.severityChange.status,
        DshAssessmentStatus.insufficientEvidence,
      );
    },
  );
}

DshDelayEvidence _delay({
  DshDisruptionIdentity? identity,
  String to = _a,
  String actualReference = 'accepted-leg-start',
  String plannedReference = 'accepted-leg-start',
  String remainingReference = 'accepted-leg-start',
  bool excludesStopsAndWaiting = true,
  Duration? actual = const Duration(minutes: 36),
  Duration? planned = const Duration(minutes: 30),
  Duration? remaining = const Duration(minutes: 30),
}) => DshDelayEvidence(
  identity: identity ?? _identity(),
  affectedStopId: _a,
  fromEndpointIdentity: 'origin',
  toEndpointIdentity: to,
  actualReferencePoint: actualReference,
  plannedReferencePoint: plannedReference,
  remainingReferencePoint: remainingReference,
  remainingBasisExcludesStopsAndWaits: excludesStopsAndWaiting,
  actualElapsed: actual,
  plannedElapsed: planned,
  remainingPlannedTravel: remaining,
  timingSource: 'elapsed-travel-input',
  timingReference: 'elapsed-001',
);

DshDisruptionIdentity _identity({
  DshDisruptionKind kind = DshDisruptionKind.touristReportedDelay,
  String account = 'account-1',
  String itinerary = 'itinerary-1',
  String revision = _revision,
  int version = 1,
  String reference = 'report-1',
  String payloadFingerprint = 'payload-1',
}) => DshDisruptionIdentity(
  kind: kind,
  disruptionId: _id,
  version: version,
  accountId: account,
  itineraryId: itinerary,
  itineraryRevision: revision,
  source: kind == DshDisruptionKind.qualifiedWeather
      ? 'OpenWeatherMap'
      : 'tourist-report',
  sourceReference: reference,
  payloadFingerprint: payloadFingerprint,
  reportedAt: DateTime.utc(2026, 12, 1),
);

DshAcceptedItineraryContext _context({bool completed = false}) {
  final updated = DateTime.parse(_revision).toUtc();
  final draft = ItineraryDraft(
    id: 'itinerary-1',
    method: PlanningMethod.manualSelection,
    stage: DraftStage.itineraryReview,
    createdAt: DateTime.utc(2026, 11, 30),
    updatedAt: updated,
    trip: TripConfiguration(
      startDate: DateTime(2026, 12, 1),
      durationDays: 2,
      availableHoursPerDay: 8,
    ),
    stops: [_stop(_a, 1, 0), _stop(_b, 2, 1)],
    preBookedReservations: [
      PreBookedReservation(
        id: 'stay',
        type: PreBookedReservationType.accommodation,
        nameSnapshot: 'Tourist reported stay',
        locationSource: ReservationLocationSource.unknown,
        accommodationStay: ReservationAccommodationStay(
          checkInDate: ReservationLocalDate.parse('2026-12-01'),
          checkOutDate: ReservationLocalDate.parse('2026-12-03'),
        ),
        createdAt: updated,
        updatedAt: updated,
      ),
    ],
    completedStops: completed
        ? [
            TouristCompletedStop(
              destinationId: _a,
              assignedDay: 1,
              actualStartedAt: DateTime.utc(2026, 12, 1, 1),
              actualCompletedAt: DateTime.utc(2026, 12, 1, 2),
              sourceReference: 'tourist completion',
            ),
          ]
        : const [],
  );
  return DshAcceptedItineraryContext(
    accountId: 'account-1',
    record: LocalAcceptedItineraryRecord(
      draft: draft,
      acceptedAt: updated,
      revision: _revision,
      qualifiedResult: {
        'itineraryDraftId': draft.id,
        'feasibility': 'feasible',
        'selectedCandidate': {
          'days': [
            {
              'dayNumber': 1,
              'itineraryDate': '2026-12-01T00:00:00.000',
              'stops': [
                {'destinationId': _a},
              ],
              'routeLegs': [
                {'from': 'origin', 'to': _a, 'identity': 'origin-to-a'},
              ],
            },
            {
              'dayNumber': 2,
              'itineraryDate': '2026-12-02T00:00:00.000',
              'stops': [
                {'destinationId': _b, 'visitStartMinute': 600},
              ],
              'routeLegs': [
                {'from': _a, 'to': _b, 'identity': 'a-to-b'},
              ],
            },
          ],
        },
      },
    ),
  );
}

DraftStop _stop(String id, int day, int order) => DraftStop(
  destinationId: id,
  destination: DestinationDisplaySnapshot(
    id: id,
    name: 'Destination $id',
    location: 'Samal',
    category: 'Nature',
    categoryId: null,
    latitude: 6.0,
    longitude: 125.0,
    visitDurationMinutes: 60,
    entrancePrice: PriceInfo.fromRaw(null),
    recordSource: DestinationRecordSource.database,
    isActive: true,
    isVerified: true,
    hasUsableCoordinates: true,
    hasUsableVisitDuration: true,
  ),
  selectionOrder: order,
  assignedDay: day,
  provenance: {const StopProvenance.manual()},
);

DshWeatherOccurrenceEvidence _weatherEvidence({
  String occurrence = 'occ-a',
  String destination = _a,
}) {
  final now = destination == _b
      ? DateTime.utc(2026, 12, 2)
      : DateTime.utc(2026, 12, 1);
  final location = const WeatherLocation(latitude: 6, longitude: 125);
  final point = WeatherForecastPoint(
    forecastAtUtc: now.add(const Duration(hours: 10)),
    temperature: 300,
    conditionId: 500,
    conditionMain: 'Rain',
    description: 'rain',
  );
  final forecast = WeatherForecastResult(
    requestedLocation: location,
    providerLatitude: 6,
    providerLongitude: 125,
    providerLocationName: 'Samal',
    providerCountryCode: 'PH',
    providerTimezoneOffsetSeconds: 28800,
    requestedStartDate: now,
    requestedEndDate: now,
    units: WeatherUnits.metric,
    retrievedAt: now,
    points: [point],
    coverage: WeatherForecastCoverage.available,
    uncoveredDates: const [],
  );
  final evidence = CarsDestinationWeatherEvidence(
    destinationIdentifier: destination,
    destinationLatitude: 6,
    destinationLongitude: 125,
    intendedVisitAt: point.forecastAtUtc,
    forecast: forecast,
  );
  return DshWeatherOccurrenceEvidence(
    identity: _identity(kind: DshDisruptionKind.qualifiedWeather),
    occurrenceId: occurrence,
    destinationId: destination,
    stopId: destination,
    evidence: evidence,
    visitStart: point.forecastAtUtc,
    visitEnd: point.forecastAtUtc.add(const Duration(hours: 1)),
  );
}

class _SyntheticWeatherPolicy implements DshWeatherQualificationPolicy {
  const _SyntheticWeatherPolicy({
    this.fresh = true,
    this.severityMapping = true,
  });

  final bool fresh;
  final bool severityMapping;

  @override
  DshWeatherQualification qualify({
    required CarsDestinationWeatherEvidence evidence,
    required String occurrenceId,
    required String stopId,
    required DateTime visitStart,
    required DateTime visitEnd,
    required DateTime assessedAt,
  }) => DshWeatherQualification(
    policyId: 'synthetic-test-only',
    coverageComplete: true,
    fresh: fresh,
    locationMatched: true,
    severityMappingAuthoritative: severityMapping,
    exposureAuthoritative: true,
    activityClassificationAuthoritative: true,
    severity: occurrenceId == 'occ-a' ? 0.8 : 0.4,
    exposure: occurrenceId == 'occ-a' ? 0.25 : 1,
    sensitivity: DshActivitySensitivity.outdoorWeatherSensitive,
    activityThreshold: 0.5,
    provenance: const [
      DshEvidenceProvenance(
        source: 'synthetic-test-policy',
        reference: 'fixture-only-not-production',
      ),
    ],
    diagnostics: const ['Synthetic test policy; not a production mapping.'],
  );
}

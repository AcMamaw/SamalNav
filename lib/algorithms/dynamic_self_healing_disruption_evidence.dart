import '../algorithms/dynamic_self_healing_assessments.dart';
import '../algorithms/cars_destination_weather_evidence_adapter.dart';
import '../services/local_itinerary_draft_store.dart';
import '../services/open_weather_map_service.dart';
import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import 'pre_booked_extension_reassessment.dart';

enum DshDisruptionKind { touristReportedDelay, qualifiedWeather, extension }

enum DshImpactStatus {
  demonstrated,
  noDemonstratedImpact,
  insufficientEvidence,
}

enum DshEvidenceDisposition { accepted, duplicate, stale, conflict, invalid }

/// Identity and accepted-revision binding shared by all DSH evidence.
class DshDisruptionIdentity {
  const DshDisruptionIdentity({
    required this.kind,
    required this.disruptionId,
    required this.version,
    required this.accountId,
    required this.itineraryId,
    required this.itineraryRevision,
    required this.source,
    required this.sourceReference,
    required this.payloadFingerprint,
    required this.reportedAt,
    this.observedAt,
    this.retrievedAt,
  });

  final DshDisruptionKind kind;
  final String disruptionId;
  final int version;
  final String accountId;
  final String itineraryId;
  final String itineraryRevision;
  final String source;
  final String sourceReference;
  final String payloadFingerprint;
  final DateTime reportedAt;
  final DateTime? observedAt;
  final DateTime? retrievedAt;

  bool get isValid =>
      disruptionId.trim().isNotEmpty &&
      version > 0 &&
      accountId.trim().isNotEmpty &&
      itineraryId.trim().isNotEmpty &&
      itineraryRevision.trim().isNotEmpty &&
      source.trim().isNotEmpty &&
      sourceReference.trim().isNotEmpty &&
      payloadFingerprint.trim().isNotEmpty;

  String get versionKey => '${kind.name}:$disruptionId:$version';

  String get fingerprint => [
    kind.name,
    accountId,
    itineraryId,
    itineraryRevision,
    source,
    sourceReference,
    payloadFingerprint,
    reportedAt.toUtc().toIso8601String(),
    observedAt?.toUtc().toIso8601String() ?? '',
    retrievedAt?.toUtc().toIso8601String() ?? '',
  ].join('|');
}

/// Batch-only duplicate/version check. It is intentionally not a persistent
/// event ledger and never combines independent disruption kinds.
class DshDisruptionVersioning {
  const DshDisruptionVersioning();

  List<DshVersionedEvidence> classify(List<DshDisruptionIdentity> values) {
    final byKey = <String, Set<String>>{};
    final latest = <String, int>{};
    for (final item in values) {
      if (!item.isValid) continue;
      (byKey[item.versionKey] ??= <String>{}).add(item.fingerprint);
      final kindKey = '${item.kind.name}:${item.disruptionId}';
      final old = latest[kindKey] ?? 0;
      if (item.version > old) latest[kindKey] = item.version;
    }
    final seen = <String>{};
    return List.unmodifiable(
      values.map((item) {
        if (!item.isValid) {
          return DshVersionedEvidence(item, DshEvidenceDisposition.invalid);
        }
        if (byKey[item.versionKey]!.length > 1) {
          return DshVersionedEvidence(item, DshEvidenceDisposition.conflict);
        }
        if (item.version < latest['${item.kind.name}:${item.disruptionId}']!) {
          return DshVersionedEvidence(item, DshEvidenceDisposition.stale);
        }
        if (!seen.add(item.versionKey)) {
          return DshVersionedEvidence(item, DshEvidenceDisposition.duplicate);
        }
        return DshVersionedEvidence(item, DshEvidenceDisposition.accepted);
      }),
    );
  }
}

class DshVersionedEvidence {
  const DshVersionedEvidence(this.identity, this.disposition);
  final DshDisruptionIdentity identity;
  final DshEvidenceDisposition disposition;
}

/// Account identity is supplied by the caller that read the record from the
/// account-scoped local accepted-itinerary store. No provider is consulted.
class DshAcceptedItineraryContext {
  const DshAcceptedItineraryContext({
    required this.accountId,
    required this.record,
  });

  final String accountId;
  final LocalAcceptedItineraryRecord record;

  String get itineraryId => record.draft.id;
  String get revision => record.revision;

  bool get isUsable =>
      accountId.trim().isNotEmpty &&
      itineraryId.trim().isNotEmpty &&
      revision.trim().isNotEmpty &&
      record.draft.stage == DraftStage.itineraryReview &&
      record.qualifiedResult['itineraryDraftId'] == itineraryId &&
      record.qualifiedResult['feasibility'] == 'feasible' &&
      record.revision == record.draft.updatedAt.toUtc().toIso8601String();

  bool matches(DshDisruptionIdentity identity) =>
      isUsable &&
      identity.isValid &&
      identity.accountId == accountId &&
      identity.itineraryId == itineraryId &&
      identity.itineraryRevision == revision;
}

class DshDelayEvidence {
  const DshDelayEvidence({
    required this.identity,
    required this.affectedStopId,
    required this.fromEndpointIdentity,
    required this.toEndpointIdentity,
    required this.actualReferencePoint,
    required this.plannedReferencePoint,
    required this.remainingReferencePoint,
    required this.remainingBasisExcludesStopsAndWaits,
    required this.actualElapsed,
    required this.plannedElapsed,
    required this.remainingPlannedTravel,
    required this.timingSource,
    required this.timingReference,
  });

  final DshDisruptionIdentity identity;
  final String affectedStopId;
  final String fromEndpointIdentity;
  final String toEndpointIdentity;
  final String actualReferencePoint;
  final String plannedReferencePoint;
  final String remainingReferencePoint;
  final bool remainingBasisExcludesStopsAndWaits;
  final Duration? actualElapsed;
  final Duration? plannedElapsed;
  final Duration? remainingPlannedTravel;
  final String timingSource;
  final String timingReference;

  bool get isTouristReported => true;

  DshDelayAssessment assess({
    required DshAcceptedItineraryContext context,
    DshDelayScorer scorer = const DshDelayScorer(),
  }) {
    final provenance = [
      DshEvidenceProvenance(
        source: identity.source,
        reference: identity.sourceReference,
        observedAt: identity.observedAt ?? identity.reportedAt,
      ),
      DshEvidenceProvenance(
        source: timingSource,
        reference: timingReference,
        observedAt: identity.observedAt ?? identity.reportedAt,
      ),
    ];
    if (!context.matches(identity) ||
        identity.kind != DshDisruptionKind.touristReportedDelay ||
        affectedStopId.trim().isEmpty ||
        fromEndpointIdentity.trim().isEmpty ||
        toEndpointIdentity.trim().isEmpty ||
        fromEndpointIdentity == toEndpointIdentity ||
        !_hasDirectedSegment(
          context.record,
          fromEndpointIdentity,
          toEndpointIdentity,
        ) ||
        actualReferencePoint.trim().isEmpty ||
        actualReferencePoint != plannedReferencePoint ||
        actualReferencePoint != remainingReferencePoint ||
        !remainingBasisExcludesStopsAndWaits ||
        timingSource.trim().isEmpty ||
        timingReference.trim().isEmpty) {
      return DshDelayAssessment(
        status: DshAssessmentStatus.insufficientEvidence,
        delay: null,
        disruptionScore: null,
        band: null,
        action: null,
        reason:
            'Accepted revision, segment and same-reference tourist timing are required.',
        provenance: List.unmodifiable(provenance),
      );
    }
    return scorer.assess(
      actualElapsed: actualElapsed,
      plannedElapsed: plannedElapsed,
      remainingPlannedTravel: remainingPlannedTravel,
      referencePoint: actualReferencePoint,
      provenance: provenance,
    );
  }

  bool _hasDirectedSegment(
    LocalAcceptedItineraryRecord record,
    String from,
    String to,
  ) {
    final candidate = record.qualifiedResult['selectedCandidate'];
    final days = candidate is Map ? candidate['days'] : null;
    if (days is! List) return false;
    return days.any((rawDay) {
      if (rawDay is! Map || rawDay['routeLegs'] is! List) return false;
      return (rawDay['routeLegs'] as List).any(
        (rawLeg) =>
            rawLeg is Map && rawLeg['from'] == from && rawLeg['to'] == to,
      );
    });
  }
}

/// Mapping/freshness boundary. Implementations must use an explicitly approved
/// local policy; the package supplies no default condition mapping or age limit.
abstract interface class DshWeatherQualificationPolicy {
  DshWeatherQualification qualify({
    required CarsDestinationWeatherEvidence evidence,
    required String occurrenceId,
    required String stopId,
    required DateTime visitStart,
    required DateTime visitEnd,
    required DateTime assessedAt,
  });
}

class DshWeatherQualification {
  DshWeatherQualification({
    required this.policyId,
    required this.coverageComplete,
    required this.fresh,
    required this.locationMatched,
    required this.severityMappingAuthoritative,
    required this.exposureAuthoritative,
    required this.activityClassificationAuthoritative,
    required this.severity,
    required this.exposure,
    required this.sensitivity,
    required this.activityThreshold,
    required List<DshEvidenceProvenance> provenance,
    required List<String> diagnostics,
  }) : provenance = List.unmodifiable(provenance),
       diagnostics = List.unmodifiable(diagnostics);

  final String policyId;
  final bool coverageComplete;
  final bool fresh;
  final bool locationMatched;
  final bool severityMappingAuthoritative;
  final bool exposureAuthoritative;
  final bool activityClassificationAuthoritative;
  final double? severity;
  final double? exposure;
  final DshActivitySensitivity? sensitivity;
  final double? activityThreshold;
  final List<DshEvidenceProvenance> provenance;
  final List<String> diagnostics;

  bool get isQualified =>
      policyId.trim().isNotEmpty &&
      coverageComplete &&
      fresh &&
      locationMatched &&
      severityMappingAuthoritative &&
      exposureAuthoritative &&
      severity != null &&
      exposure != null &&
      provenance.isNotEmpty &&
      provenance.every((item) => item.isUsable);
}

class DshWeatherOccurrenceEvidence {
  const DshWeatherOccurrenceEvidence({
    required this.identity,
    required this.occurrenceId,
    required this.destinationId,
    required this.stopId,
    required this.evidence,
    required this.visitStart,
    required this.visitEnd,
  });

  final DshDisruptionIdentity identity;
  final String occurrenceId;
  final String destinationId;
  final String stopId;
  final CarsDestinationWeatherEvidence evidence;
  final DateTime visitStart;
  final DateTime visitEnd;
}

class DshWeatherAssessmentResult {
  DshWeatherAssessmentResult({
    required this.risk,
    required Map<String, DshActivityImpactAssessment> activityImpacts,
    required Map<String, DshWeatherQualification> qualifications,
  }) : activityImpacts = Map.unmodifiable(activityImpacts),
       qualifications = Map.unmodifiable(qualifications);
  final DshWeatherRiskAssessment risk;
  final Map<String, DshActivityImpactAssessment> activityImpacts;
  final Map<String, DshWeatherQualification> qualifications;
}

class DshWeatherEvidenceAssessor {
  const DshWeatherEvidenceAssessor({
    this.riskScorer = const DshWeatherRiskScorer(),
    this.activityScorer = const DshActivityImpactScorer(),
  });

  final DshWeatherRiskScorer riskScorer;
  final DshActivityImpactScorer activityScorer;

  DshWeatherAssessmentResult assess({
    required DshAcceptedItineraryContext context,
    required List<String> remainingOccurrenceIds,
    required List<DshWeatherOccurrenceEvidence> evidence,
    required DshWeatherQualificationPolicy? policy,
    required DateTime assessedAt,
  }) {
    final qualifications = <String, DshWeatherQualification>{};
    final occurrences = <DshWeatherRiskOccurrence>[];
    final impacts = <String, DshActivityImpactAssessment>{};
    for (final item in evidence) {
      final forecast = item.evidence.forecast;
      final stop = context.record.draft.stops
          .where(
            (value) => value.destinationId == item.stopId && value.isIncluded,
          )
          .firstOrNull;
      final assignedDay =
          stop?.assignedDay ??
          (context.record.draft.trip.durationDays == 1 ? 1 : null);
      final occurrenceScheduled =
          stop != null &&
          assignedDay != null &&
          _scheduleContainsOccurrence(
            context.record,
            item.stopId,
            assignedDay,
            item.visitStart,
          );
      final identityMatches =
          context.matches(item.identity) &&
          item.identity.kind == DshDisruptionKind.qualifiedWeather &&
          occurrenceScheduled &&
          item.destinationId.trim().isNotEmpty &&
          item.stopId.trim().isNotEmpty &&
          item.occurrenceId.trim().isNotEmpty &&
          item.evidence.destinationIdentifier == item.destinationId &&
          item.evidence.intendedVisitAt == item.visitStart &&
          item.visitEnd.isAfter(item.visitStart) &&
          forecast.requestedLocation.hasValidCoordinates &&
          item.evidence.destinationLatitude ==
              forecast.requestedLocation.latitude &&
          item.evidence.destinationLongitude ==
              forecast.requestedLocation.longitude &&
          forecast.providerLatitude.isFinite &&
          forecast.providerLongitude.isFinite &&
          forecast.coverage == WeatherForecastCoverage.available;
      final qualified = identityMatches && policy != null
          ? policy.qualify(
              evidence: item.evidence,
              occurrenceId: item.occurrenceId,
              stopId: item.stopId,
              visitStart: item.visitStart,
              visitEnd: item.visitEnd,
              assessedAt: assessedAt,
            )
          : null;
      if (qualified != null) qualifications[item.occurrenceId] = qualified;
      final provenance = <DshEvidenceProvenance>[
        DshEvidenceProvenance(
          source: 'OpenWeatherMap 5 day / 3 hour forecast',
          reference:
              '${forecast.providerLocationName ?? 'provider-location'}:${item.occurrenceId}',
          observedAt: item.evidence.intendedVisitAt,
        ),
        if (qualified != null) ...qualified.provenance,
      ];
      final isQualified = qualified?.isQualified == true;
      occurrences.add(
        DshWeatherRiskOccurrence(
          occurrenceId: item.occurrenceId,
          destinationId: item.destinationId,
          severity: qualified?.severity,
          exposure: qualified?.exposure,
          evidenceQualified: isQualified,
          provenance: provenance,
        ),
      );
      impacts[item.occurrenceId] = activityScorer.assess(
        weatherSeverity: qualified?.severity,
        sensitivity: qualified?.sensitivity,
        threshold: qualified?.activityThreshold,
        weatherSeverityQualified: isQualified,
        classificationAuthoritative:
            qualified?.activityClassificationAuthoritative == true,
        provenance: provenance,
      );
    }
    return DshWeatherAssessmentResult(
      risk: riskScorer.assess(
        scopedOccurrenceIds: remainingOccurrenceIds,
        occurrences: occurrences,
      ),
      activityImpacts: Map.unmodifiable(impacts),
      qualifications: Map.unmodifiable(qualifications),
    );
  }

  bool _scheduleContainsOccurrence(
    LocalAcceptedItineraryRecord record,
    String stopId,
    int dayNumber,
    DateTime visitStart,
  ) {
    final candidate = record.qualifiedResult['selectedCandidate'];
    final days = candidate is Map ? candidate['days'] : null;
    if (days is! List) return false;
    return days.any((rawDay) {
      if (rawDay is! Map || rawDay['dayNumber'] != dayNumber) return false;
      final rawDate = rawDay['itineraryDate'];
      final scheduledDate = rawDate is String
          ? DateTime.tryParse(rawDate)
          : null;
      if (scheduledDate == null ||
          _dateKey(scheduledDate) !=
              _dateKey(visitStart.toUtc().add(const Duration(hours: 8)))) {
        return false;
      }
      final stops = rawDay['stops'];
      return stops is List &&
          stops.any(
            (rawStop) => rawStop is Map && rawStop['destinationId'] == stopId,
          );
    });
  }

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

class DshWeatherChangeEvidence {
  DshWeatherChangeEvidence({
    required this.identity,
    required this.previousSeverity,
    required this.nextSeverity,
    required this.previousContextId,
    required this.nextContextId,
    required this.weatherStart,
    required this.weatherEnd,
    required this.intervalCoverageComplete,
    required List<DshEvidenceProvenance> provenance,
  }) : provenance = List.unmodifiable(provenance);

  final DshDisruptionIdentity identity;
  final double? previousSeverity;
  final double? nextSeverity;
  final String? previousContextId;
  final String? nextContextId;
  final DateTime? weatherStart;
  final DateTime? weatherEnd;
  final bool intervalCoverageComplete;
  final List<DshEvidenceProvenance> provenance;
}

/// Invokes the existing pure duration and severity-change assessments only
/// after the caller has qualified provider observations and temporal coverage.
class DshWeatherChangeAssessor {
  const DshWeatherChangeAssessor({
    this.durationAssessor = const DshWeatherDurationAssessor(),
    this.severityAssessor = const DshWeatherSeverityChangeAssessor(),
  });

  final DshWeatherDurationAssessor durationAssessor;
  final DshWeatherSeverityChangeAssessor severityAssessor;

  DshQualifiedWeatherChange assess({
    required DshAcceptedItineraryContext context,
    required DshWeatherChangeEvidence evidence,
  }) {
    if (!context.matches(evidence.identity) ||
        evidence.identity.kind != DshDisruptionKind.qualifiedWeather) {
      return DshQualifiedWeatherChange.unavailable(
        'Weather change is not bound to the current accepted revision.',
        evidence.provenance,
      );
    }
    return DshQualifiedWeatherChange(
      duration: durationAssessor.assess(
        start: evidence.weatherStart,
        end: evidence.weatherEnd,
        intervalEvidenceComplete: evidence.intervalCoverageComplete,
        provenance: evidence.provenance,
      ),
      severityChange: severityAssessor.assess(
        previous: evidence.previousSeverity,
        next: evidence.nextSeverity,
        previousContextId: evidence.previousContextId,
        nextContextId: evidence.nextContextId,
        provenance: evidence.provenance,
      ),
      diagnostics: const [],
    );
  }
}

class DshQualifiedWeatherChange {
  const DshQualifiedWeatherChange({
    required this.duration,
    required this.severityChange,
    required this.diagnostics,
  });

  final DshWeatherDurationAssessment duration;
  final DshWeatherSeverityChangeAssessment severityChange;
  final List<String> diagnostics;

  factory DshQualifiedWeatherChange.unavailable(
    String reason,
    List<DshEvidenceProvenance> provenance,
  ) => DshQualifiedWeatherChange(
    duration: DshWeatherDurationAssessment(
      status: DshAssessmentStatus.insufficientEvidence,
      duration: null,
      classification: null,
      reason: reason,
      provenance: List.unmodifiable(provenance),
    ),
    severityChange: DshWeatherSeverityChangeAssessment(
      status: DshAssessmentStatus.insufficientEvidence,
      delta: null,
      change: null,
      reason: reason,
      provenance: List.unmodifiable(provenance),
    ),
    diagnostics: List.unmodifiable([reason]),
  );
}

/// Read-only compatibility view over the existing extension proposal. It does
/// not apply, replace or re-run that separately approved proposal workflow.
class DshExtensionImpactReference {
  DshExtensionImpactReference({
    required this.qualified,
    required this.sourceDraftId,
    required this.arrangementId,
    required this.extensionRevisionId,
    required Set<int> affectedDayNumbers,
    required List<String> diagnostics,
  }) : affectedDayNumbers = Set.unmodifiable(affectedDayNumbers),
       diagnostics = List.unmodifiable(diagnostics);

  final bool qualified;
  final String sourceDraftId;
  final String arrangementId;
  final String extensionRevisionId;
  final Set<int> affectedDayNumbers;
  final List<String> diagnostics;

  factory DshExtensionImpactReference.fromProposal({
    required DshAcceptedItineraryContext context,
    required PreBookedExtensionReassessmentProposal proposal,
  }) {
    final draft = context.record.draft;
    final valid =
        context.isUsable &&
        proposal.sourceDraftId == draft.id &&
        proposal.sourceDraftUpdatedAt == draft.updatedAt &&
        draft.preBookedReservations.any(
          (item) => item.id == proposal.arrangementId,
        ) &&
        draft.preBookedReservations
            .where((item) => item.id == proposal.arrangementId)
            .first
            .extensionHistory
            .any((item) => item.revisionId == proposal.extensionRevisionId);
    return DshExtensionImpactReference(
      qualified: valid,
      sourceDraftId: proposal.sourceDraftId,
      arrangementId: proposal.arrangementId,
      extensionRevisionId: proposal.extensionRevisionId,
      affectedDayNumbers: Set.unmodifiable(proposal.affectedDayNumbers),
      diagnostics: List.unmodifiable(
        valid
            ? const [
                'Existing extension proposal remains separately reviewable.',
              ]
            : const [
                'Extension proposal does not match the current accepted arrangement revision.',
              ],
      ),
    );
  }
}

class DshDisruptionImpactFinding {
  DshDisruptionImpactFinding({
    required this.status,
    required this.itineraryId,
    required this.itineraryRevision,
    required this.disruptionId,
    required this.disruptionVersion,
    required List<String> affectedStopIds,
    required List<int> affectedDays,
    List<DshAffectedScheduleInterval> affectedScheduleIntervals = const [],
    required List<String> potentialProtectedArrangementIds,
    required List<String> completedStopIds,
    required this.feasibility,
    required List<String> diagnostics,
    List<String> missingEvidence = const [],
  }) : affectedStopIds = List.unmodifiable(affectedStopIds),
       affectedDays = List.unmodifiable(affectedDays),
       affectedScheduleIntervals = List.unmodifiable(affectedScheduleIntervals),
       potentialProtectedArrangementIds = List.unmodifiable(
         potentialProtectedArrangementIds,
       ),
       completedStopIds = List.unmodifiable(completedStopIds),
       diagnostics = List.unmodifiable(diagnostics),
       missingEvidence = List.unmodifiable(missingEvidence);

  final DshImpactStatus status;
  final String itineraryId;
  final String itineraryRevision;
  final String disruptionId;
  final int disruptionVersion;
  final List<String> affectedStopIds;
  final List<int> affectedDays;
  final List<DshAffectedScheduleInterval> affectedScheduleIntervals;
  final List<String> potentialProtectedArrangementIds;
  final List<String> completedStopIds;
  final String feasibility;
  final List<String> diagnostics;
  final List<String> missingEvidence;
}

class DshAffectedScheduleInterval {
  const DshAffectedScheduleInterval({
    required this.stopId,
    required this.dayNumber,
    required this.itineraryDate,
    required this.visitStartMinute,
    required this.visitEndMinute,
  });

  final String stopId;
  final int dayNumber;
  final DateTime? itineraryDate;
  final double? visitStartMinute;
  final double? visitEndMinute;
}

/// Read-only impact join over the locally accepted revision and a qualified
/// target. It never changes the draft, stops, arrangements or completion log.
class DshAcceptedItineraryImpactAssessor {
  const DshAcceptedItineraryImpactAssessor();

  DshDisruptionImpactFinding assess({
    required DshAcceptedItineraryContext context,
    required DshDisruptionIdentity identity,
    required String affectedStopOrSegmentId,

    /// True only when qualified evidence has established the disruption's
    /// schedule association/overlap, not merely when an event was received.
    required bool targetQualificationComplete,
  }) {
    final draft = context.record.draft;
    final completed = draft.completedStops
        .map((item) => item.destinationId)
        .toSet();
    final completedIds = List<String>.unmodifiable(completed);
    final base = <String, Object>{
      'itineraryId': draft.id,
      'itineraryRevision': context.revision,
      'disruptionId': identity.disruptionId,
      'disruptionVersion': identity.version,
      'feasibility': context.record.qualifiedResult['feasibility'] ?? 'unknown',
    };
    if (!context.matches(identity) ||
        !identity.isValid ||
        affectedStopOrSegmentId.trim().isEmpty ||
        !targetQualificationComplete) {
      return DshDisruptionImpactFinding(
        status: DshImpactStatus.insufficientEvidence,
        itineraryId: draft.id,
        itineraryRevision: context.revision,
        disruptionId: identity.disruptionId,
        disruptionVersion: identity.version,
        affectedStopIds: const [],
        affectedDays: const [],
        potentialProtectedArrangementIds: const [],
        completedStopIds: completedIds,
        feasibility: '${base['feasibility']}',
        diagnostics: const ['Evidence or accepted revision did not qualify.'],
      );
    }
    final candidate = context.record.qualifiedResult['selectedCandidate'];
    final days = candidate is Map ? candidate['days'] : null;
    if (days is! List || days.isEmpty) {
      return DshDisruptionImpactFinding(
        status: DshImpactStatus.insufficientEvidence,
        itineraryId: draft.id,
        itineraryRevision: context.revision,
        disruptionId: identity.disruptionId,
        disruptionVersion: identity.version,
        affectedStopIds: const [],
        affectedDays: const [],
        potentialProtectedArrangementIds: const [],
        completedStopIds: completedIds,
        feasibility: '${base['feasibility']}',
        diagnostics: const ['Accepted schedule snapshot is unavailable.'],
      );
    }

    final included = draft.stops.where((stop) => stop.isIncluded).toList();
    final stopById = {for (final stop in included) stop.destinationId: stop};
    final directStop = stopById[affectedStopOrSegmentId];
    var affectedDays = <int>{};
    var affectedStops = <String>{};
    final affectedIntervals = <DshAffectedScheduleInterval>[];
    if (directStop != null) {
      final day =
          directStop.assignedDay ?? (draft.trip.durationDays == 1 ? 1 : null);
      final scheduled = days.any((rawDay) {
        if (rawDay is! Map || rawDay['dayNumber'] != day) return false;
        final rawStops = rawDay['stops'];
        return rawStops is List &&
            rawStops.any(
              (rawStop) =>
                  rawStop is Map &&
                  rawStop['destinationId'] == directStop.destinationId,
            );
      });
      if (day == null || !scheduled) {
        return DshDisruptionImpactFinding(
          status: DshImpactStatus.insufficientEvidence,
          itineraryId: draft.id,
          itineraryRevision: context.revision,
          disruptionId: identity.disruptionId,
          disruptionVersion: identity.version,
          affectedStopIds: const [],
          affectedDays: const [],
          potentialProtectedArrangementIds: const [],
          completedStopIds: completedIds,
          feasibility: '${base['feasibility']}',
          diagnostics: const [
            'Stop day or accepted schedule occurrence is missing.',
          ],
        );
      }
      if (!completed.contains(directStop.destinationId)) {
        affectedStops.add(directStop.destinationId);
        affectedDays.add(day);
        affectedIntervals.addAll(
          _intervalsForStop(days, directStop.destinationId, day),
        );
      }
    } else {
      var segmentFound = false;
      for (final rawDay in days) {
        if (rawDay is! Map ||
            rawDay['routeLegs'] is! List ||
            rawDay['stops'] is! List) {
          continue;
        }
        final legs = rawDay['routeLegs'] as List;
        final stops = rawDay['stops'] as List;
        for (var index = 0; index < legs.length; index++) {
          final leg = legs[index];
          if (leg is! Map || leg['identity'] != affectedStopOrSegmentId) {
            continue;
          }
          segmentFound = true;
          final day = rawDay['dayNumber'];
          if (day is! int) continue;
          for (final rawStop in stops.skip(index)) {
            if (rawStop is! Map) continue;
            final id = rawStop['destinationId'];
            if (id is String &&
                stopById.containsKey(id) &&
                !completed.contains(id)) {
              affectedStops.add(id);
              affectedDays.add(day);
              affectedIntervals.addAll(_intervalsForStop(days, id, day));
            }
          }
        }
      }
      if (!segmentFound) {
        return DshDisruptionImpactFinding(
          status: DshImpactStatus.insufficientEvidence,
          itineraryId: draft.id,
          itineraryRevision: context.revision,
          disruptionId: identity.disruptionId,
          disruptionVersion: identity.version,
          affectedStopIds: const [],
          affectedDays: const [],
          potentialProtectedArrangementIds: const [],
          completedStopIds: completedIds,
          feasibility: '${base['feasibility']}',
          diagnostics: const [
            'Affected stop or directed segment is absent from the accepted schedule.',
          ],
        );
      }
    }

    final protectedIds = <String>{};
    for (final reservation in draft.preBookedReservations) {
      final knownDay = reservation.appointmentTime == null
          ? null
          : _dayOf(reservation.appointmentTime!.startsAt, draft.trip.startDate);
      if (knownDay != null && affectedDays.contains(knownDay)) {
        protectedIds.add(reservation.id);
      }
      if (reservation.accommodationStay != null &&
          affectedDays.any((day) {
            final checkIn = _localDateDay(
              reservation.accommodationStay!.checkInDate,
              draft.trip.startDate,
            );
            final checkOut = _localDateDay(
              reservation.accommodationStay!.checkOutDate,
              draft.trip.startDate,
            );
            return checkIn != null &&
                checkOut != null &&
                day >= checkIn &&
                day < checkOut;
          })) {
        protectedIds.add(reservation.id);
      }
    }
    final status = affectedStops.isNotEmpty
        ? DshImpactStatus.demonstrated
        : DshImpactStatus.noDemonstratedImpact;
    final missingEvidence = <String>[];
    if (affectedIntervals.any(
      (interval) =>
          interval.visitStartMinute == null || interval.visitEndMinute == null,
    )) {
      missingEvidence.add(
        'One or more affected stops lack a complete qualified visit interval.',
      );
    }
    if (affectedDays.isNotEmpty &&
        days.any(
          (rawDay) =>
              rawDay is Map &&
              rawDay['dayNumber'] is int &&
              (rawDay['dayNumber'] as int) >
                  affectedDays.reduce((a, b) => a > b ? a : b) &&
              rawDay['stops'] is List &&
              (rawDay['stops'] as List).isNotEmpty,
        )) {
      missingEvidence.add(
        'Cross-day downstream timing and accommodation continuity were not assessed; qualified overnight movement evidence is required.',
      );
    }
    return DshDisruptionImpactFinding(
      status: status,
      itineraryId: draft.id,
      itineraryRevision: context.revision,
      disruptionId: identity.disruptionId,
      disruptionVersion: identity.version,
      affectedStopIds: List.unmodifiable(affectedStops),
      affectedDays: List.unmodifiable(affectedDays.toList()..sort()),
      affectedScheduleIntervals: List.unmodifiable(affectedIntervals),
      potentialProtectedArrangementIds: List.unmodifiable(protectedIds),
      completedStopIds: completedIds,
      feasibility: '${base['feasibility']}',
      diagnostics: const [
        'Impact scope is a read-only schedule association; no changed itinerary or feasibility is inferred.',
      ],
      missingEvidence: missingEvidence,
    );
  }

  int? _dayOf(DateTime instant, DateTime? tripStart) =>
      tripStart == null ? null : _dateDay(instant, tripStart);

  int? _localDateDay(ReservationLocalDate date, DateTime? tripStart) =>
      tripStart == null
      ? null
      : _dateDay(DateTime.utc(date.year, date.month, date.day), tripStart);

  int _dateDay(DateTime date, DateTime start) {
    final localDate = date.toUtc().add(const Duration(hours: 8));
    final localStart = start.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(localDate.year, localDate.month, localDate.day)
            .difference(
              DateTime.utc(localStart.year, localStart.month, localStart.day),
            )
            .inDays +
        1;
  }

  List<DshAffectedScheduleInterval> _intervalsForStop(
    List days,
    String stopId,
    int dayNumber,
  ) {
    for (final rawDay in days) {
      if (rawDay is! Map || rawDay['dayNumber'] != dayNumber) continue;
      final rawStops = rawDay['stops'];
      if (rawStops is! List) return const [];
      for (final rawStop in rawStops) {
        if (rawStop is! Map || rawStop['destinationId'] != stopId) continue;
        final rawDate = rawDay['itineraryDate'];
        final start = rawStop['visitStartMinute'];
        final end = rawStop['visitEndMinute'];
        return [
          DshAffectedScheduleInterval(
            stopId: stopId,
            dayNumber: dayNumber,
            itineraryDate: rawDate is String
                ? DateTime.tryParse(rawDate)
                : null,
            visitStartMinute: start is num ? start.toDouble() : null,
            visitEndMinute: end is num ? end.toDouble() : null,
          ),
        ];
      }
    }
    return const [];
  }
}

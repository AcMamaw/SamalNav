import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import 'dynamic_self_healing_assessments.dart';
import 'dynamic_self_healing_disruption_evidence.dart';
import 'pre_booked_extension_reassessment.dart';
import 'prepared_moga_route_input.dart';
import 'qualified_moga_optimizer.dart';
import 'qualified_moga_workflow_service.dart';

enum DshRecoveryAction {
  noRecoveryRequired,
  advisoryEtaOnly,
  scheduleAdjustmentCandidate,
  qualifiedMogaReoptimizationCandidate,
  alternativeSelectionRequired,
  protectedCommitmentConflict,
  insufficientEvidence,
  unavailable,
  duplicate,
  stale,
  conflicting,
}

enum DshRecoveryRequestStatus {
  assessed,
  unavailable,
  superseded,
  duplicate,
  conflicting,
  stale,
}

/// A qualified, version-bound indication that a protected arrangement was
/// missed or is likely to be missed. A possible affected arrangement from the
/// 103C impact join alone is not sufficient to set this value.
class DshProtectedCommitmentConflictEvidence {
  DshProtectedCommitmentConflictEvidence({
    required Iterable<String> arrangementIds,
    required this.confirmedMissed,
    required this.source,
    required this.reference,
    required this.fingerprint,
  }) : arrangementIds = List.unmodifiable(arrangementIds);

  final List<String> arrangementIds;
  final bool confirmedMissed;
  final String source;
  final String reference;
  final String fingerprint;

  bool get isQualified =>
      arrangementIds.isNotEmpty &&
      arrangementIds.every((id) => id.trim().isNotEmpty) &&
      source.trim().isNotEmpty &&
      reference.trim().isNotEmpty &&
      fingerprint.trim().isNotEmpty;
}

/// Carries the already-computed 103B assessment and 103C impact finding.
/// This class does not recompute scores, qualify a provider, or combine
/// different disruption kinds into one score.
class DshRecoverySignal {
  DshRecoverySignal({
    required this.identity,
    required this.impact,
    required Iterable<String> evidenceFingerprints,
    this.delayAssessment,
    this.weatherRisk,
    Map<String, DshActivityImpactAssessment> activityImpacts = const {},
    Iterable<String> affectedSegmentIds = const [],
    this.weatherChange,
    this.extensionProposal,
    this.protectedConflict,
  }) : evidenceFingerprints = List.unmodifiable(evidenceFingerprints),
       activityImpacts = Map.unmodifiable(activityImpacts),
       affectedSegmentIds = List.unmodifiable(affectedSegmentIds);

  final DshDisruptionIdentity identity;
  final DshDisruptionImpactFinding impact;
  final List<String> evidenceFingerprints;
  final List<String> affectedSegmentIds;
  final DshDelayAssessment? delayAssessment;
  final DshWeatherRiskAssessment? weatherRisk;
  final Map<String, DshActivityImpactAssessment> activityImpacts;
  final DshQualifiedWeatherChange? weatherChange;
  final PreBookedExtensionReassessmentProposal? extensionProposal;
  final DshProtectedCommitmentConflictEvidence? protectedConflict;

  bool get hasUsableEvidenceFingerprints =>
      evidenceFingerprints.isNotEmpty &&
      evidenceFingerprints.every((value) => value.trim().isNotEmpty);
}

abstract interface class DshRecoveryCurrentStateReader {
  String? get activeAccountId;

  Future<DshAcceptedItineraryContext?> readCurrentAcceptedContext();
}

class DshRecoveryCandidateQualification {
  DshRecoveryCandidateQualification({
    required this.policyId,
    required this.complete,
    required this.suitable,
    required Iterable<String> evidenceFingerprints,
    required Iterable<String> missingEvidence,
    required Iterable<String> diagnostics,
  }) : evidenceFingerprints = List.unmodifiable(evidenceFingerprints),
       missingEvidence = List.unmodifiable(missingEvidence),
       diagnostics = List.unmodifiable(diagnostics);

  final String policyId;
  final bool complete;
  final bool suitable;
  final List<String> evidenceFingerprints;
  final List<String> missingEvidence;
  final List<String> diagnostics;

  bool get isQualified =>
      policyId.trim().isNotEmpty &&
      complete &&
      suitable &&
      evidenceFingerprints.isNotEmpty &&
      evidenceFingerprints.every((item) => item.trim().isNotEmpty) &&
      missingEvidence.isEmpty;
}

/// Original-time weather evidence cannot qualify a new proposed visit window.
abstract interface class DshRecoveryCandidateWeatherQualifier {
  Future<DshRecoveryCandidateQualification> qualify({
    required DshAcceptedItineraryContext context,
    required List<DshRecoverySignal> signals,
    required QualifiedMogaCandidate candidate,
  });
}

class DshRecoveryOptimizationPlan {
  DshRecoveryOptimizationPlan({
    required this.policyId,
    required this.sourceRevision,
    required this.optimizationDraft,
    required this.originEvidenceIdentity,
    required Iterable<String> affectedStopIds,
    required Iterable<String> affectedSegmentIds,
    required Iterable<int> affectedDays,
    required Iterable<String> evidenceFingerprints,
    required Iterable<DshEvidenceProvenance> evidenceProvenance,
    required this.scopeComplete,
  }) : affectedStopIds = Set.unmodifiable(affectedStopIds),
       affectedSegmentIds = Set.unmodifiable(affectedSegmentIds),
       affectedDays = Set.unmodifiable(affectedDays),
       evidenceFingerprints = List.unmodifiable(evidenceFingerprints),
       evidenceProvenance = List.unmodifiable(evidenceProvenance);

  final String policyId;
  final String sourceRevision;
  final ItineraryDraft optimizationDraft;
  final String originEvidenceIdentity;
  final Set<String> affectedStopIds;
  final Set<String> affectedSegmentIds;
  final Set<int> affectedDays;
  final List<String> evidenceFingerprints;
  final List<DshEvidenceProvenance> evidenceProvenance;
  final bool scopeComplete;
}

class DshQualifiedAlternative {
  const DshQualifiedAlternative({
    required this.destinationId,
    required this.name,
    required this.source,
    required this.reference,
    required this.evidenceFingerprint,
  });

  final String destinationId;
  final String name;
  final String source;
  final String reference;
  final String evidenceFingerprint;

  bool get isQualified =>
      destinationId.trim().isNotEmpty &&
      name.trim().isNotEmpty &&
      source.trim().isNotEmpty &&
      reference.trim().isNotEmpty &&
      evidenceFingerprint.trim().isNotEmpty;
}

abstract interface class DshQualifiedAlternativeSource {
  Future<List<DshQualifiedAlternative>> findEligibleUnranked({
    required DshAcceptedItineraryContext context,
    required Set<String> affectedStopIds,
  });
}

/// Supplies an explicit remaining-time/origin/scope interpretation before
/// MO-GA. The orchestrator has no default for current location or available
/// schedule capacity.
abstract interface class DshRecoveryOptimizationPlanFactory {
  Future<DshRecoveryOptimizationPlan?> create({
    required DshAcceptedItineraryContext context,
    required List<DshRecoverySignal> signals,
    required Set<String> affectedStopIds,
    required Set<String> affectedSegmentIds,
    required Set<int> affectedDays,
  });
}

class DshRecoveryRequest {
  DshRecoveryRequest({
    required this.requestId,
    required this.context,
    required Iterable<DshRecoverySignal> signals,
  }) : signals = List.unmodifiable(signals);

  final String requestId;
  final DshAcceptedItineraryContext context;
  final List<DshRecoverySignal> signals;
}

class DshRecoverySignalAssessment {
  DshRecoverySignalAssessment({
    required this.identity,
    required this.action,
    required this.reason,
    required this.impact,
    required Iterable<String> diagnostics,
    required Iterable<DshEvidenceProvenance> evidenceProvenance,
    this.reportedDelay,
  }) : diagnostics = List.unmodifiable(diagnostics),
       evidenceProvenance = List.unmodifiable(evidenceProvenance);

  final DshDisruptionIdentity identity;
  final DshRecoveryAction action;
  final String reason;
  final DshDisruptionImpactFinding impact;
  final List<String> diagnostics;
  final List<DshEvidenceProvenance> evidenceProvenance;
  final Duration? reportedDelay;
}

class DshRecoveryScheduleDay {
  DshRecoveryScheduleDay({
    required this.dayNumber,
    required this.date,
    required Iterable<String> destinationIds,
    required Iterable<DshRecoveryStopTiming> stops,
    required this.travelKm,
    required this.travelMinutes,
    required this.visitMinutes,
    required this.waitingMinutes,
    required this.scheduledWorkloadMinutes,
    required this.remainingCapacityMinutes,
    required Iterable<String> routeEvidenceReferences,
  }) : destinationIds = List.unmodifiable(destinationIds),
       stops = List.unmodifiable(stops),
       routeEvidenceReferences = List.unmodifiable(routeEvidenceReferences);

  final int dayNumber;
  final DateTime? date;
  final List<String> destinationIds;
  final List<DshRecoveryStopTiming> stops;
  final double? travelKm;
  final double? travelMinutes;
  final double? visitMinutes;
  final double? waitingMinutes;
  final double? scheduledWorkloadMinutes;
  final double? remainingCapacityMinutes;
  final List<String> routeEvidenceReferences;
}

class DshRecoveryStopTiming {
  const DshRecoveryStopTiming({
    required this.destinationId,
    required this.arrivalMinute,
    required this.visitStartMinute,
    required this.visitEndMinute,
    required this.travelMinutes,
    required this.visitMinutes,
    required this.waitingMinutes,
  });

  final String destinationId;
  final double? arrivalMinute;
  final double? visitStartMinute;
  final double? visitEndMinute;
  final double? travelMinutes;
  final double? visitMinutes;
  final double waitingMinutes;
}

class DshRecoveryTotals {
  const DshRecoveryTotals({
    required this.distanceKm,
    required this.travelMinutes,
    required this.visitMinutes,
    required this.waitingMinutes,
    required this.mandatoryCost,
    required this.currency,
  });

  final double? distanceKm;
  final double? travelMinutes;
  final double? visitMinutes;
  final double? waitingMinutes;
  final double? mandatoryCost;
  final String? currency;
}

/// An immutable proposal only. It deliberately has no method that applies or
/// persists an accepted itinerary change.
class DshRecoveryProposal {
  DshRecoveryProposal({
    required this.proposalId,
    required this.accountId,
    required this.itineraryId,
    required this.sourceRevision,
    required this.proposedDraft,
    required this.optimizationResult,
    required Iterable<String> disruptionVersionKeys,
    required Iterable<String> evidenceFingerprints,
    required Iterable<DshEvidenceProvenance> evidenceProvenance,
    required Iterable<String> affectedStopIds,
    required Iterable<String> affectedSegmentIds,
    required Iterable<int> affectedDays,
    required Iterable<String> protectedArrangementIds,
    required Iterable<String> protectedConflictIds,
    required Iterable<String> completedStopIds,
    required Iterable<TouristCompletedStop> completedStopHistory,
    required Iterable<PreBookedReservation> protectedCommitments,
    required this.feasibility,
    required this.originalSchedule,
    required Iterable<DshRecoveryScheduleDay> proposedSchedule,
    required Iterable<PreparedRouteEvidence> qualifiedRouteEvidence,
    required this.originalTotals,
    required this.proposedTotals,
    required Iterable<String> reasons,
    required Iterable<String> diagnostics,
    required Iterable<String> missingEvidence,
    required Iterable<String> requiredTouristAuthorizations,
    required this.planningMethod,
    required this.carsRunReference,
    required this.eligibleForLaterApproval,
    required this.createdAt,
    this.candidateQualificationPolicyId,
    Iterable<String> candidateEvidenceFingerprints = const [],
    required this.optimizationContextPolicyId,
    required Iterable<String> optimizationContextEvidenceFingerprints,
    required Iterable<String> proposedChanges,
  }) : disruptionVersionKeys = List.unmodifiable(disruptionVersionKeys),
       evidenceFingerprints = List.unmodifiable(evidenceFingerprints),
       evidenceProvenance = List.unmodifiable(evidenceProvenance),
       affectedStopIds = List.unmodifiable(affectedStopIds),
       affectedSegmentIds = List.unmodifiable(affectedSegmentIds),
       affectedDays = List.unmodifiable(affectedDays),
       protectedArrangementIds = List.unmodifiable(protectedArrangementIds),
       protectedConflictIds = List.unmodifiable(protectedConflictIds),
       completedStopIds = List.unmodifiable(completedStopIds),
       completedStopHistory = List.unmodifiable(completedStopHistory),
       protectedCommitments = List.unmodifiable(protectedCommitments),
       proposedSchedule = List.unmodifiable(proposedSchedule),
       qualifiedRouteEvidence = List.unmodifiable(qualifiedRouteEvidence),
       reasons = List.unmodifiable(reasons),
       diagnostics = List.unmodifiable(diagnostics),
       missingEvidence = List.unmodifiable(missingEvidence),
       requiredTouristAuthorizations = List.unmodifiable(
         requiredTouristAuthorizations,
       ),
       candidateEvidenceFingerprints = List.unmodifiable(
         candidateEvidenceFingerprints,
       ),
       optimizationContextEvidenceFingerprints = List.unmodifiable(
         optimizationContextEvidenceFingerprints,
       ),
       proposedChanges = List.unmodifiable(proposedChanges);

  final String proposalId;
  final String accountId;
  final String itineraryId;
  final String sourceRevision;

  /// Exact draft and result produced for this reviewed proposal. Approval
  /// persists these values; it never runs MO-GA again.
  final ItineraryDraft proposedDraft;
  final QualifiedMogaOptimizationResult optimizationResult;
  final List<String> disruptionVersionKeys;
  final List<String> evidenceFingerprints;
  final List<DshEvidenceProvenance> evidenceProvenance;
  final List<String> affectedStopIds;
  final List<String> affectedSegmentIds;
  final List<int> affectedDays;
  final List<String> protectedArrangementIds;
  final List<String> protectedConflictIds;
  final List<String> completedStopIds;
  final List<TouristCompletedStop> completedStopHistory;
  final List<PreBookedReservation> protectedCommitments;
  final MogaFeasibility feasibility;
  final Map<String, Object?> originalSchedule;
  final List<DshRecoveryScheduleDay> proposedSchedule;
  final List<PreparedRouteEvidence> qualifiedRouteEvidence;
  final DshRecoveryTotals originalTotals;
  final DshRecoveryTotals proposedTotals;
  final List<String> reasons;
  final List<String> diagnostics;
  final List<String> missingEvidence;
  final List<String> requiredTouristAuthorizations;
  final PlanningMethod planningMethod;
  final String? carsRunReference;
  final bool eligibleForLaterApproval;
  final DateTime createdAt;
  final String? candidateQualificationPolicyId;
  final List<String> candidateEvidenceFingerprints;
  final String optimizationContextPolicyId;
  final List<String> optimizationContextEvidenceFingerprints;
  final List<String> proposedChanges;
}

class DshRecoveryResult {
  DshRecoveryResult({
    required this.requestId,
    required this.status,
    required Iterable<DshRecoverySignalAssessment> assessments,
    required Iterable<String> diagnostics,
    Iterable<String> unavailableCapabilities = const [
      'Automatic alternative ranking',
      'Alternative selection/removal',
      'Weather postponement',
      'Weather restoration',
    ],
    Iterable<DshQualifiedAlternative> unrankedAlternatives = const [],
    this.alternativeSelectionRequired = false,
    this.proposal,
    this.existingExtensionProposal,
  }) : assessments = List.unmodifiable(assessments),
       diagnostics = List.unmodifiable(diagnostics),
       unavailableCapabilities = List.unmodifiable(unavailableCapabilities),
       unrankedAlternatives = List.unmodifiable(unrankedAlternatives);

  final String requestId;
  final DshRecoveryRequestStatus status;
  final List<DshRecoverySignalAssessment> assessments;
  final List<String> diagnostics;
  final List<String> unavailableCapabilities;
  final List<DshQualifiedAlternative> unrankedAlternatives;
  final bool alternativeSelectionRequired;
  final DshRecoveryProposal? proposal;
  final PreBookedExtensionReassessmentProposal? existingExtensionProposal;
}

/// Local deterministic recovery orchestration over 103B/103C results and the
/// existing qualified MO-GA workflow. All provider preparation remains inside
/// the injected workflow preparer; this class makes no network calls.
class DshRecoveryOrchestrator {
  DshRecoveryOrchestrator({
    required this.currentStateReader,
    this.qualifiedMogaWorkflow,
    this.optimizationPlanFactory,
    this.weatherQualifier,
    this.alternativeSource,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DshRecoveryCurrentStateReader currentStateReader;
  final QualifiedMogaWorkflowService? qualifiedMogaWorkflow;
  final DshRecoveryOptimizationPlanFactory? optimizationPlanFactory;
  final DshRecoveryCandidateWeatherQualifier? weatherQualifier;
  final DshQualifiedAlternativeSource? alternativeSource;
  final DateTime Function() _clock;
  final Map<String, String> _latestRequestByItinerary = {};
  final Map<String, Future<DshRecoveryResult>> _inFlight = {};

  Future<DshRecoveryResult> assess(DshRecoveryRequest request) {
    final requestKey = '${request.context.itineraryId}:${request.requestId}';
    final signature = _requestSignature(request);
    final existing = _inFlight[requestKey];
    if (existing != null) {
      if (_inFlightSignature[requestKey] == signature) return existing;
      return Future.value(
        _result(request, DshRecoveryRequestStatus.conflicting, const [], const [
          'A request identifier was reused with different evidence.',
        ]),
      );
    }
    final future = _assess(request, signature);
    _inFlight[requestKey] = future;
    _inFlightSignature[requestKey] = signature;
    return future.whenComplete(() {
      _inFlight.remove(requestKey);
      _inFlightSignature.remove(requestKey);
    });
  }

  final Map<String, String> _inFlightSignature = {};

  Future<DshRecoveryResult> _assess(
    DshRecoveryRequest request,
    String signature,
  ) async {
    final context = request.context;
    final initialCurrent = await currentStateReader
        .readCurrentAcceptedContext();
    if (request.requestId.trim().isEmpty ||
        !context.isUsable ||
        currentStateReader.activeAccountId != context.accountId ||
        initialCurrent == null ||
        initialCurrent.accountId != context.accountId ||
        initialCurrent.itineraryId != context.itineraryId ||
        initialCurrent.revision != context.revision) {
      return _result(request, DshRecoveryRequestStatus.stale, const [], const [
        'Current accepted itinerary or account does not match request.',
      ]);
    }
    final itineraryKey = '${context.accountId}:${context.itineraryId}';
    _latestRequestByItinerary[itineraryKey] = request.requestId;
    final versioned = const DshDisruptionVersioning().classify(
      request.signals.map((item) => item.identity).toList(),
    );
    final signalResults = <DshRecoverySignalAssessment>[];
    var requiresOptimization = false;
    var blockedByConflict = false;
    DshRecoveryRequestStatus? blockedStatus;
    for (var index = 0; index < request.signals.length; index++) {
      final signal = request.signals[index];
      final disposition = versioned[index].disposition;
      if (disposition != DshEvidenceDisposition.accepted) {
        final action = switch (disposition) {
          DshEvidenceDisposition.duplicate => DshRecoveryAction.duplicate,
          DshEvidenceDisposition.stale => DshRecoveryAction.stale,
          DshEvidenceDisposition.conflict => DshRecoveryAction.conflicting,
          DshEvidenceDisposition.invalid =>
            DshRecoveryAction.insufficientEvidence,
          DshEvidenceDisposition.accepted => DshRecoveryAction.unavailable,
        };
        blockedByConflict = true;
        blockedStatus ??= switch (disposition) {
          DshEvidenceDisposition.duplicate =>
            DshRecoveryRequestStatus.duplicate,
          DshEvidenceDisposition.stale => DshRecoveryRequestStatus.stale,
          DshEvidenceDisposition.conflict =>
            DshRecoveryRequestStatus.conflicting,
          DshEvidenceDisposition.invalid =>
            DshRecoveryRequestStatus.unavailable,
          DshEvidenceDisposition.accepted => null,
        };
        signalResults.add(
          _signalResult(signal, action, 'Disruption version is $disposition.'),
        );
        continue;
      }
      final result = _classifySignal(context, signal);
      signalResults.add(result);
      final needsOptimization =
          result.action == DshRecoveryAction.scheduleAdjustmentCandidate ||
          result.action ==
              DshRecoveryAction.qualifiedMogaReoptimizationCandidate;
      requiresOptimization |=
          needsOptimization &&
          !(signal.identity.kind == DshDisruptionKind.extension &&
              signal.extensionProposal != null);
      blockedByConflict |=
          result.action == DshRecoveryAction.protectedCommitmentConflict;
    }
    if (blockedByConflict) {
      return _result(
        request,
        blockedStatus ?? DshRecoveryRequestStatus.conflicting,
        signalResults,
        const [
          'Conflicting disruption identity or protected-commitment conflict requires explicit review; no optimization was run.',
        ],
      );
    }
    final candidateActions = signalResults
        .where(
          (item) =>
              item.action == DshRecoveryAction.scheduleAdjustmentCandidate ||
              item.action ==
                  DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
        )
        .map((item) => item.action)
        .toSet();
    if (candidateActions.length > 1) {
      return _result(
        request,
        DshRecoveryRequestStatus.conflicting,
        signalResults,
        const [
          'Concurrent disruption findings require different recovery actions; no precedence or combined action is approved, so no optimization was run.',
        ],
      );
    }
    if (!requiresOptimization) {
      return _result(
        request,
        DshRecoveryRequestStatus.assessed,
        signalResults,
        const [],
      );
    }
    final workflow = qualifiedMogaWorkflow;
    if (workflow == null) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        const [
          'Qualified MO-GA recovery preparation is not configured; accepted itinerary is unchanged.',
        ],
      );
    }
    final weatherRecovery = signalResults.any(
      (item) =>
          item.identity.kind == DshDisruptionKind.qualifiedWeather &&
          (item.action == DshRecoveryAction.scheduleAdjustmentCandidate ||
              item.action ==
                  DshRecoveryAction.qualifiedMogaReoptimizationCandidate),
    );
    if (weatherRecovery && weatherQualifier == null) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        const [
          'Weather recovery needs fresh suitability qualification for proposed visit intervals; original forecast evidence cannot be reused.',
        ],
      );
    }
    final planFactory = optimizationPlanFactory;
    if (planFactory == null) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        const [
          'A qualified remaining-time, recovery-origin, and affected-scope plan is required; the accepted trip start cannot stand in for current delay context.',
        ],
      );
    }
    final affectedStops = signalResults
        .where(
          (item) =>
              item.action == DshRecoveryAction.scheduleAdjustmentCandidate ||
              item.action ==
                  DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
        )
        .expand((item) => item.impact.affectedStopIds)
        .toSet();
    final affectedDays = signalResults
        .where(
          (item) => affectedStops.any(item.impact.affectedStopIds.contains),
        )
        .expand((item) => item.impact.affectedDays)
        .toSet();
    final affectedSegments = request.signals
        .where(
          (item) => affectedStops.any(item.impact.affectedStopIds.contains),
        )
        .expand((item) => item.affectedSegmentIds)
        .toSet();
    DshRecoveryOptimizationPlan? optimizationPlan;
    try {
      optimizationPlan = await planFactory.create(
        context: context,
        signals: request.signals,
        affectedStopIds: affectedStops,
        affectedSegmentIds: affectedSegments,
        affectedDays: affectedDays,
      );
    } catch (error) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        ['Recovery context could not be qualified: $error'],
      );
    }
    if (optimizationPlan == null ||
        !_isValidOptimizationPlan(
          context,
          optimizationPlan,
          affectedStops,
          affectedSegments,
          affectedDays,
        )) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        const [
          'Qualified recovery origin, time-capacity, or protected-scope evidence is incomplete; no optimization was run.',
        ],
      );
    }
    final contextAfterPreparation = await currentStateReader
        .readCurrentAcceptedContext();
    if (_latestRequestByItinerary[itineraryKey] != request.requestId ||
        currentStateReader.activeAccountId != context.accountId ||
        contextAfterPreparation == null ||
        contextAfterPreparation.accountId != context.accountId ||
        contextAfterPreparation.revision != context.revision) {
      return _result(
        request,
        DshRecoveryRequestStatus.superseded,
        signalResults.map(_markStale).toList(),
        const [
          'Accepted revision changed while recovery context was prepared.',
        ],
      );
    }
    try {
      final optimization = await workflow.optimize(
        optimizationPlan.optimizationDraft,
      );
      final preparedAssessment = workflow.preparedAssessmentFor(
        optimizationPlan.optimizationDraft,
      );
      if (preparedAssessment == null) {
        return _result(
          request,
          DshRecoveryRequestStatus.unavailable,
          signalResults.map(_markUnavailable).toList(),
          const [
            'The qualified MO-GA workflow did not retain the prepared route evidence for this recovery revision.',
          ],
        );
      }
      final candidate =
          optimization.selectedFeasibleCandidate ??
          optimization.reviewableIndeterminateCandidate;
      DshRecoveryCandidateQualification? qualification;
      if (weatherRecovery && candidate != null) {
        qualification = await weatherQualifier!.qualify(
          context: context,
          signals: request.signals,
          candidate: candidate,
        );
      }
      var alternatives = <DshQualifiedAlternative>[];
      var alternativeDiagnostics = <String>[];
      if (optimization.selectedFeasibleCandidate == null &&
          alternativeSource != null) {
        try {
          alternatives = await alternativeSource!.findEligibleUnranked(
            context: context,
            affectedStopIds: affectedStops,
          );
          if (alternatives.any((item) => !item.isQualified)) {
            alternativeDiagnostics.add(
              'Alternative source returned an unqualified entry; the set is not exposed.',
            );
            alternatives = [];
          }
        } catch (error) {
          alternativeDiagnostics.add(
            'Qualified alternative source is unavailable: $error',
          );
        }
      }
      final current = await currentStateReader.readCurrentAcceptedContext();
      if (_latestRequestByItinerary[itineraryKey] != request.requestId ||
          currentStateReader.activeAccountId != context.accountId ||
          current == null ||
          current.accountId != context.accountId ||
          current.itineraryId != context.itineraryId ||
          current.revision != context.revision ||
          _requestSignature(request) != signature) {
        return _result(
          request,
          DshRecoveryRequestStatus.superseded,
          signalResults.map(_markStale).toList(),
          const [
            'A newer request, account, accepted revision, or evidence context superseded this optimization result.',
          ],
        );
      }
      if (weatherRecovery &&
          (qualification == null || !qualification.isQualified)) {
        return _result(
          request,
          DshRecoveryRequestStatus.unavailable,
          signalResults.map(_markUnavailable).toList(),
          [
            'Proposed schedule weather qualification is incomplete or unsuitable.',
            ...?qualification?.missingEvidence,
            ...?qualification?.diagnostics,
          ],
        );
      }
      final proposal = _proposal(
        request,
        signalResults,
        optimization,
        qualification,
        optimizationPlan,
        preparedAssessment,
      );
      return _result(
        request,
        proposal == null
            ? alternatives.isNotEmpty
                  ? DshRecoveryRequestStatus.assessed
                  : DshRecoveryRequestStatus.unavailable
            : DshRecoveryRequestStatus.assessed,
        proposal == null
            ? signalResults.map(_markUnavailable).toList()
            : signalResults,
        proposal == null
            ? const [
                'Qualified MO-GA produced no schedule that satisfied the recovery scope; this does not prove that no feasible schedule exists.',
              ]
            : const [],
        proposal: proposal,
        unrankedAlternatives: alternatives,
        alternativeSelectionRequired: alternatives.isNotEmpty,
        extraDiagnostics: alternativeDiagnostics,
      );
    } on QualifiedMogaWorkflowException catch (error) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        [
          'Qualified MO-GA recovery preparation is unavailable: ${error.message}',
        ],
      );
    } catch (error) {
      return _result(
        request,
        DshRecoveryRequestStatus.unavailable,
        signalResults.map(_markUnavailable).toList(),
        [
          'Qualified recovery preparation failed; accepted itinerary remains unchanged: $error',
        ],
      );
    }
  }

  DshRecoverySignalAssessment _classifySignal(
    DshAcceptedItineraryContext context,
    DshRecoverySignal signal,
  ) {
    final identity = signal.identity;
    final impact = signal.impact;
    if (!context.matches(identity) ||
        impact.itineraryId != context.itineraryId ||
        impact.itineraryRevision != context.revision ||
        impact.disruptionId != identity.disruptionId ||
        impact.disruptionVersion != identity.version ||
        !signal.hasUsableEvidenceFingerprints) {
      return _signalResult(
        signal,
        DshRecoveryAction.insufficientEvidence,
        'Qualified identity, impact, or evidence fingerprints do not match the accepted revision.',
      );
    }
    if (identity.kind == DshDisruptionKind.extension &&
        signal.extensionProposal != null) {
      final extension = DshExtensionImpactReference.fromProposal(
        context: context,
        proposal: signal.extensionProposal!,
      );
      return _signalResult(
        signal,
        extension.qualified
            ? DshRecoveryAction.noRecoveryRequired
            : DshRecoveryAction.stale,
        extension.qualified
            ? 'Existing Pre-Booked extension proposal remains separate and reviewable.'
            : 'Existing extension proposal does not match the current arrangement revision.',
        diagnostics: extension.diagnostics,
      );
    }
    final protected = signal.protectedConflict;
    if (protected != null && protected.isQualified) {
      return _signalResult(
        signal,
        DshRecoveryAction.protectedCommitmentConflict,
        protected.confirmedMissed
            ? 'A protected commitment is reported as missed; it remains unchanged and requires tourist review.'
            : 'A protected commitment may be missed; it remains unchanged and requires review.',
      );
    }
    if (impact.status == DshImpactStatus.insufficientEvidence ||
        impact.missingEvidence.isNotEmpty) {
      return _signalResult(
        signal,
        DshRecoveryAction.insufficientEvidence,
        'Affected schedule timing or downstream scope is incomplete.',
        diagnostics: impact.missingEvidence,
      );
    }
    if (impact.potentialProtectedArrangementIds.isNotEmpty) {
      return _signalResult(
        signal,
        DshRecoveryAction.protectedCommitmentConflict,
        'The affected scope touches protected arrangements; qualified conflict timing is required before proposing changes.',
        diagnostics: impact.potentialProtectedArrangementIds,
      );
    }
    if (impact.status == DshImpactStatus.noDemonstratedImpact) {
      return _signalResult(
        signal,
        DshRecoveryAction.noRecoveryRequired,
        'No affected future flexible stop was demonstrated in the assessed scope.',
      );
    }
    if (identity.kind == DshDisruptionKind.touristReportedDelay) {
      final assessment = signal.delayAssessment;
      if (assessment?.status == DshAssessmentStatus.notApplicable) {
        return _signalResult(
          signal,
          DshRecoveryAction.noRecoveryRequired,
          'Early arrival is not a delay; no delay-related recovery is required.',
        );
      }
      if (assessment == null ||
          assessment.status != DshAssessmentStatus.assessed ||
          assessment.action == null) {
        return _signalResult(
          signal,
          DshRecoveryAction.insufficientEvidence,
          assessment?.reason ?? 'Delay assessment is unavailable.',
        );
      }
      if (assessment.disruptionScore == 0) {
        return _signalResult(
          signal,
          DshRecoveryAction.noRecoveryRequired,
          'Zero assessed delay requires no delay-related recovery.',
        );
      }
      return switch (assessment.action!) {
        DshDelayAction.updateEtaAndRetainItinerary => _signalResult(
          signal,
          DshRecoveryAction.advisoryEtaOnly,
          'Minor tourist-reported delay: provide an ETA advisory and retain the accepted itinerary.',
        ),
        DshDelayAction.assessScheduleOrActivityDurationAdjustment =>
          _signalResult(
            signal,
            DshRecoveryAction.scheduleAdjustmentCandidate,
            'Moderate delay: assess only qualified schedule or permitted activity-duration changes.',
          ),
        DshDelayAction.assessQualifiedMogaReoptimization => _signalResult(
          signal,
          DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
          'Severe delay: assess a separate proposal with the qualified MO-GA workflow.',
        ),
      };
    }
    if (identity.kind == DshDisruptionKind.qualifiedWeather) {
      final risk = signal.weatherRisk;
      if (risk == null || risk.status != DshAssessmentStatus.assessed) {
        return _signalResult(
          signal,
          DshRecoveryAction.insufficientEvidence,
          risk?.reason ?? 'Weather risk assessment is unavailable.',
        );
      }
      final impacted = signal.activityImpacts.values.any(
        (item) =>
            item.status == DshAssessmentStatus.assessed &&
            item.reassessmentRequired == true,
      );
      if (risk.band == DshWeatherRiskBand.low && !impacted) {
        return _signalResult(
          signal,
          DshRecoveryAction.noRecoveryRequired,
          'Low aggregate weather risk and no individually impacted activity; retain subject to suitability.',
        );
      }
      if (risk.band == DshWeatherRiskBand.low && impacted) {
        return _signalResult(
          signal,
          DshRecoveryAction.scheduleAdjustmentCandidate,
          'Individual activity impact remains actionable despite low aggregate weather risk.',
        );
      }
      if (risk.band == DshWeatherRiskBand.moderate) {
        return _signalResult(
          signal,
          DshRecoveryAction.scheduleAdjustmentCandidate,
          'Moderate weather risk: assess affected activities and temporary adjustments.',
        );
      }
      if (risk.band == DshWeatherRiskBand.high) {
        return _signalResult(
          signal,
          DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
          'High weather risk initiates qualified reoptimization assessment; it does not prove infeasibility.',
        );
      }
    }
    return _signalResult(
      signal,
      DshRecoveryAction.unavailable,
      'No supported recovery policy is available for this disruption.',
    );
  }

  DshRecoveryProposal? _proposal(
    DshRecoveryRequest request,
    List<DshRecoverySignalAssessment> assessments,
    QualifiedMogaOptimizationResult optimization,
    DshRecoveryCandidateQualification? qualification,
    DshRecoveryOptimizationPlan optimizationPlan,
    PreparedQualifiedMogaAssessment preparedAssessment,
  ) {
    final source = request.context.record;
    final selected = optimization.selectedFeasibleCandidate;
    final candidate = selected ?? optimization.reviewableIndeterminateCandidate;
    if (candidate == null) return null;
    final affectedStops = assessments
        .where(
          (item) =>
              item.action == DshRecoveryAction.scheduleAdjustmentCandidate ||
              item.action ==
                  DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
        )
        .expand((item) => item.impact.affectedStopIds)
        .toSet();
    final affectedDays = assessments
        .where(
          (item) => affectedStops.any(item.impact.affectedStopIds.contains),
        )
        .expand((item) => item.impact.affectedDays)
        .toSet();
    if (!_preservesScope(
      optimizationPlan.optimizationDraft,
      source.draft,
      candidate.destinationIdsByDay,
      affectedStops,
      affectedDays,
    )) {
      return null;
    }
    if (!_preservesProtectedInputs(
      source.draft,
      optimizationPlan.optimizationDraft,
      optimization,
    )) {
      return null;
    }
    final hardViolation =
        candidate.constraints.any(
          (item) => item.status == MogaConstraintStatus.violated,
        ) ||
        candidate.days.any(
          (day) => day.diagnostics.any(
            (item) => item.status == MogaConstraintStatus.violated,
          ),
        );
    final feasibility = hardViolation
        ? MogaFeasibility.infeasible
        : selected != null
        ? MogaFeasibility.feasible
        : MogaFeasibility.indeterminate;
    final originalSchedule = _freezeMap(
      source.qualifiedResult['selectedCandidate'] is Map
          ? Map<String, Object?>.from(
              source.qualifiedResult['selectedCandidate'] as Map,
            )
          : const <String, Object?>{},
    );
    if (originalSchedule['days'] is! List) return null;
    final proposedSchedule = candidate.days.map(_daySnapshot).toList();
    final diagnostics = <String>[
      optimization.searchLimitation,
      if (optimization.routeProviderIdentifier != null)
        'Route provider: ${optimization.routeProviderIdentifier}.',
      for (final day in candidate.days)
        for (final item in day.diagnostics) item.explanation,
      for (final item in candidate.constraints) item.explanation,
      if (selected == null)
        'No feasible candidate was discovered; this is not proof that none exists.',
    ];
    final missingEvidence = <String>[
      for (final item in candidate.days)
        for (final route in item.routeLegs)
          if (route.status != PreparedRouteStatus.qualified)
            'Directed route ${route.key} is ${route.status.name}.',
      for (final item in candidate.constraints)
        if (item.status == MogaConstraintStatus.unknown) item.explanation,
      for (final signal in request.signals) ...signal.impact.missingEvidence,
    ];
    final routeMatrix = preparedAssessment.input.routeMatrix;
    final matrixRoutesByKey = {
      for (final route in routeMatrix.entries.values)
        route.key.toString(): route,
    };
    for (final segmentId in optimizationPlan.affectedSegmentIds) {
      final route = matrixRoutesByKey[segmentId];
      if (route == null) {
        missingEvidence.add(
          'Affected directed route $segmentId is absent from the prepared route matrix.',
        );
      } else if (route.status != PreparedRouteStatus.qualified) {
        missingEvidence.add(
          'Affected directed route $segmentId is ${route.status.name}.',
        );
      }
    }
    final originalTotals = _originalTotals(originalSchedule);
    if (originalTotals.distanceKm == null ||
        originalTotals.travelMinutes == null ||
        originalTotals.visitMinutes == null ||
        originalTotals.waitingMinutes == null) {
      missingEvidence.add(
        'One or more accepted-schedule travel, visit, waiting, or distance totals are unavailable.',
      );
    }
    if (originalTotals.mandatoryCost == null ||
        candidate.qualifiedMandatoryCostTotal == null) {
      missingEvidence.add(
        'A qualified mandatory-cost total is unavailable; no cost is imputed as zero.',
      );
    }
    final protectedConflictIds = request.signals
        .expand((item) => item.impact.potentialProtectedArrangementIds)
        .toSet()
        .toList();
    final protectedIds = source.draft.preBookedReservations
        .map((item) => item.id)
        .toList();
    final eligible =
        feasibility == MogaFeasibility.feasible &&
        missingEvidence.isEmpty &&
        protectedConflictIds.isEmpty &&
        (request.signals.every(
              (item) =>
                  item.identity.kind != DshDisruptionKind.qualifiedWeather,
            ) ||
            qualification?.isQualified == true) &&
        candidate.destinationIdsByDay.length == source.draft.trip.durationDays;
    return DshRecoveryProposal(
      proposalId: 'dsh-recovery:${request.requestId}',
      accountId: request.context.accountId,
      itineraryId: request.context.itineraryId,
      sourceRevision: request.context.revision,
      proposedDraft: ItineraryDraft(
        id: optimizationPlan.optimizationDraft.id,
        method: optimizationPlan.optimizationDraft.method,
        stage: DraftStage.itineraryReview,
        createdAt: optimizationPlan.optimizationDraft.createdAt,
        updatedAt: optimizationPlan.optimizationDraft.updatedAt,
        trip: optimizationPlan.optimizationDraft.trip,
        stops: optimizationPlan.optimizationDraft.stops,
        selectedCircuits: optimizationPlan.optimizationDraft.selectedCircuits,
        preBookedReservations:
            optimizationPlan.optimizationDraft.preBookedReservations,
        completedStops: optimizationPlan.optimizationDraft.completedStops,
        carsRunReference: optimizationPlan.optimizationDraft.carsRunReference,
        optimizationResult: optimization,
      ),
      optimizationResult: optimization,
      disruptionVersionKeys: assessments.map(
        (item) => item.identity.versionKey,
      ),
      evidenceFingerprints: request.signals.expand(
        (item) => [item.identity.fingerprint, ...item.evidenceFingerprints],
      ),
      evidenceProvenance: assessments.expand((item) => item.evidenceProvenance),
      affectedStopIds: affectedStops,
      affectedSegmentIds: [
        ...request.signals.expand((item) => item.affectedSegmentIds),
        ...optimizationPlan.affectedSegmentIds,
      ],
      affectedDays: affectedDays,
      protectedArrangementIds: protectedIds,
      protectedConflictIds: protectedConflictIds,
      completedStopIds: source.draft.completedStops.map(
        (item) => item.destinationId,
      ),
      completedStopHistory: source.draft.completedStops,
      protectedCommitments: source.draft.preBookedReservations,
      feasibility: feasibility,
      originalSchedule: originalSchedule,
      proposedSchedule: proposedSchedule,
      qualifiedRouteEvidence: {
        ...candidate.days.expand((item) => item.routeLegs),
        ...optimizationPlan.affectedSegmentIds
            .map((item) => matrixRoutesByKey[item])
            .whereType<PreparedRouteEvidence>(),
      }.where((item) => item.status == PreparedRouteStatus.qualified),
      originalTotals: originalTotals,
      proposedTotals: DshRecoveryTotals(
        distanceKm: candidate.objectives.totalDistanceKm,
        travelMinutes: candidate.objectives.totalTravelMinutes,
        visitMinutes: _sum(candidate.days.map((item) => item.visitMinutes)),
        waitingMinutes: _sum(
          candidate.days.map((item) => item.requiredWaitingMinutes),
        ),
        mandatoryCost: candidate.qualifiedMandatoryCostTotal,
        currency: candidate.mandatoryCostCurrency,
      ),
      reasons: assessments.map((item) => item.reason),
      diagnostics: diagnostics,
      missingEvidence: missingEvidence.toSet().toList(),
      requiredTouristAuthorizations: const [
        'Review and explicitly approve any proposed schedule change before application.',
        'No day reassignment is authorized by this proposal.',
      ],
      planningMethod: source.draft.method,
      carsRunReference: source.draft.carsRunReference?.id,
      eligibleForLaterApproval: eligible,
      createdAt: _clock().toUtc(),
      candidateQualificationPolicyId: qualification?.policyId,
      candidateEvidenceFingerprints:
          qualification?.evidenceFingerprints ?? const <String>[],
      optimizationContextPolicyId: optimizationPlan.policyId,
      optimizationContextEvidenceFingerprints:
          optimizationPlan.evidenceFingerprints,
      proposedChanges: _proposedChanges(originalSchedule, proposedSchedule),
    );
  }

  bool _preservesScope(
    ItineraryDraft optimizationDraft,
    ItineraryDraft acceptedDraft,
    Map<int, List<String>> proposed,
    Set<String> affectedStops,
    Set<int> affectedDays,
  ) {
    final original = <int, List<String>>{};
    final completedIds = acceptedDraft.completedStops
        .map((item) => item.destinationId)
        .toSet();
    for (final stop in optimizationDraft.stops.where(
      (item) => item.isIncluded && !completedIds.contains(item.destinationId),
    )) {
      final day =
          stop.assignedDay ??
          (optimizationDraft.trip.durationDays == 1 ? 1 : null);
      if (day == null) return false;
      (original[day] ??= []).add(stop.destinationId);
    }
    for (final entry in original.entries) {
      final next = proposed[entry.key];
      if (next == null ||
          entry.value.length != next.length ||
          !entry.value.toSet().containsAll(next)) {
        return false;
      }
      if (!affectedDays.contains(entry.key)) {
        if (!_sameList(entry.value, next)) {
          return false;
        }
      } else {
        final oldUnaffected = entry.value.where(
          (id) => !affectedStops.contains(id),
        );
        final newUnaffected = next.where((id) => !affectedStops.contains(id));
        if (!_sameList(oldUnaffected.toList(), newUnaffected.toList())) {
          return false;
        }
      }
    }
    return proposed.keys.toSet().containsAll(original.keys) &&
        proposed.keys.every((day) => original.containsKey(day));
  }

  bool _isValidOptimizationPlan(
    DshAcceptedItineraryContext context,
    DshRecoveryOptimizationPlan plan,
    Set<String> impactStops,
    Set<String> impactSegments,
    Set<int> impactDays,
  ) {
    final accepted = context.record.draft;
    final draft = plan.optimizationDraft;
    final completed = accepted.completedStops
        .map((item) => item.destinationId)
        .toSet();
    if (plan.policyId.trim().isEmpty ||
        plan.sourceRevision != context.revision ||
        plan.originEvidenceIdentity.trim().isEmpty ||
        !plan.scopeComplete ||
        plan.evidenceFingerprints.isEmpty ||
        plan.evidenceFingerprints.any((item) => item.trim().isEmpty) ||
        plan.evidenceProvenance.isEmpty ||
        plan.evidenceProvenance.any((item) => !item.isUsable) ||
        plan.affectedStopIds.isEmpty ||
        !impactStops.containsAll(plan.affectedStopIds) ||
        plan.affectedSegmentIds.isEmpty ||
        !plan.affectedSegmentIds.containsAll(impactSegments) ||
        plan.affectedDays.isEmpty ||
        !impactDays.containsAll(plan.affectedDays) ||
        draft.id != accepted.id ||
        draft.method != accepted.method ||
        draft.stage != accepted.stage ||
        draft.createdAt != accepted.createdAt ||
        draft.updatedAt != accepted.updatedAt ||
        draft.carsRunReference?.id != accepted.carsRunReference?.id ||
        !_sameTripExceptRecoveryClock(draft.trip, accepted.trip) ||
        draft.stops.length != accepted.stops.length ||
        draft.selectedCircuits.length != accepted.selectedCircuits.length ||
        draft.preBookedReservations.length !=
            accepted.preBookedReservations.length ||
        draft.completedStops.length != accepted.completedStops.length) {
      return false;
    }
    for (var index = 0; index < accepted.stops.length; index++) {
      final original = accepted.stops[index];
      final planned = draft.stops[index];
      if (planned.destinationId != original.destinationId ||
          !identical(planned.destination, original.destination) ||
          planned.selectionOrder != original.selectionOrder ||
          planned.assignedDay != original.assignedDay ||
          planned.isIncluded !=
              (completed.contains(original.destinationId)
                  ? false
                  : original.isIncluded) ||
          planned.provenance.length != original.provenance.length ||
          !planned.provenance.containsAll(original.provenance)) {
        return false;
      }
    }
    for (var index = 0; index < accepted.selectedCircuits.length; index++) {
      final original = accepted.selectedCircuits[index];
      final planned = draft.selectedCircuits[index];
      if (original.id != planned.id || original.name != planned.name) {
        return false;
      }
    }
    for (
      var index = 0;
      index < accepted.preBookedReservations.length;
      index++
    ) {
      if (!identical(
        accepted.preBookedReservations[index],
        draft.preBookedReservations[index],
      )) {
        return false;
      }
    }
    for (var index = 0; index < accepted.completedStops.length; index++) {
      if (!identical(
        accepted.completedStops[index],
        draft.completedStops[index],
      )) {
        return false;
      }
    }
    return true;
  }

  bool _sameTripExceptRecoveryClock(
    TripConfiguration planned,
    TripConfiguration accepted,
  ) =>
      planned.startDate == accepted.startDate &&
      planned.durationDays == accepted.durationDays &&
      planned.budgetMinimum == accepted.budgetMinimum &&
      planned.budgetMaximum == accepted.budgetMaximum &&
      planned.budgetBasis == accepted.budgetBasis &&
      planned.currency == accepted.currency &&
      planned.totalGroupSize == accepted.totalGroupSize &&
      planned.childrenCount == accepted.childrenCount &&
      planned.eldersCount == accepted.eldersCount &&
      planned.travelMode == accepted.travelMode &&
      planned.requiredTransfers.length == accepted.requiredTransfers.length &&
      List.generate(accepted.requiredTransfers.length, (index) {
        final before = accepted.requiredTransfers[index];
        final after = planned.requiredTransfers[index];
        return before.fromDestinationId == after.fromDestinationId &&
            before.toDestinationId == after.toDestinationId &&
            before.kind == after.kind;
      }).every((value) => value);

  bool _preservesProtectedInputs(
    ItineraryDraft acceptedDraft,
    ItineraryDraft optimizationDraft,
    QualifiedMogaOptimizationResult result,
  ) {
    if (result.itineraryDraftId != acceptedDraft.id ||
        result.planningMethod != acceptedDraft.method ||
        !_sameList(
          result.selectedDestinationIds.toList(),
          optimizationDraft.stops
              .where((item) => item.isIncluded)
              .map((item) => item.destinationId)
              .toList(),
        )) {
      return false;
    }
    if (result.preservedPreBookedSnapshots.length !=
            acceptedDraft.preBookedReservations.length ||
        !result.preservedPreBookedSnapshots
            .map((item) => item.id)
            .toSet()
            .containsAll(
              acceptedDraft.preBookedReservations.map((item) => item.id),
            )) {
      return false;
    }
    if (result.preservedCompletedStops.length !=
        acceptedDraft.completedStops.length) {
      return false;
    }
    for (final stop in acceptedDraft.completedStops) {
      final preserved = result.preservedCompletedStops.where(
        (item) => item.destinationId == stop.destinationId,
      );
      if (preserved.length != 1 ||
          preserved.single.actualStartedAt != stop.actualStartedAt ||
          preserved.single.actualCompletedAt != stop.actualCompletedAt ||
          preserved.single.sourceReference != stop.sourceReference) {
        return false;
      }
    }
    return true;
  }

  DshRecoveryScheduleDay _daySnapshot(QualifiedMogaDaySchedule day) =>
      DshRecoveryScheduleDay(
        dayNumber: day.dayNumber,
        date: day.itineraryDate,
        destinationIds: day.destinationIds,
        stops: day.stops.map(
          (item) => DshRecoveryStopTiming(
            destinationId: item.destinationId,
            arrivalMinute: item.arrivalMinute,
            visitStartMinute: item.visitStartMinute,
            visitEndMinute: item.visitEndMinute,
            travelMinutes: item.travelMinutes,
            visitMinutes: item.visitMinutes,
            waitingMinutes: item.requiredWaitingMinutes,
          ),
        ),
        travelKm: day.travelDistanceKm,
        travelMinutes: day.travelMinutes,
        visitMinutes: day.visitMinutes,
        waitingMinutes: day.requiredWaitingMinutes,
        scheduledWorkloadMinutes: day.scheduledWorkloadMinutes,
        remainingCapacityMinutes: day.remainingCapacityMinutes,
        routeEvidenceReferences: day.routeLegs.map(
          (item) => item.key.toString(),
        ),
      );

  DshRecoveryTotals _originalTotals(Map<String, Object?> snapshot) {
    final rawObjectives = snapshot['objectives'];
    final objectives = rawObjectives is Map
        ? Map<String, Object?>.from(
            rawObjectives.map((key, value) => MapEntry(key.toString(), value)),
          )
        : const <String, Object?>{};

    double? sumDayValue(String key) {
      final rawDays = snapshot['days'];
      if (rawDays is! List || rawDays.isEmpty) return null;
      final values = <double>[];
      for (final rawDay in rawDays) {
        if (rawDay is! Map) return null;
        final value = rawDay[key];
        if (value is! num || !value.isFinite) return null;
        values.add(value.toDouble());
      }
      return values.fold<double>(0, (sum, value) => sum + value);
    }

    return DshRecoveryTotals(
      distanceKm:
          _number(objectives['totalDistanceKm']) ??
          _number(snapshot['totalDistanceKm']),
      travelMinutes:
          _number(objectives['totalTravelMinutes']) ??
          _number(snapshot['totalTravelMinutes']),
      visitMinutes:
          _number(snapshot['totalVisitMinutes']) ?? sumDayValue('visitMinutes'),
      waitingMinutes:
          _number(snapshot['totalWaitingMinutes']) ??
          sumDayValue('requiredWaitingMinutes'),
      mandatoryCost: _number(snapshot['qualifiedMandatoryCostTotal']),
      currency: snapshot['mandatoryCostCurrency'] as String?,
    );
  }

  DshRecoverySignalAssessment _signalResult(
    DshRecoverySignal signal,
    DshRecoveryAction action,
    String reason, {
    Iterable<String> diagnostics = const [],
  }) => DshRecoverySignalAssessment(
    identity: signal.identity,
    action: action,
    reason: reason,
    impact: signal.impact,
    diagnostics: diagnostics,
    evidenceProvenance: _signalProvenance(signal),
    reportedDelay: signal.delayAssessment?.delay,
  );

  List<DshEvidenceProvenance> _signalProvenance(DshRecoverySignal signal) {
    final values = <DshEvidenceProvenance>[
      ...?signal.delayAssessment?.provenance,
      ...?signal.weatherRisk?.provenance,
      for (final item in signal.activityImpacts.values) ...item.provenance,
      if (signal.weatherChange != null) ...[
        ...signal.weatherChange!.duration.provenance,
        ...signal.weatherChange!.severityChange.provenance,
      ],
      if (signal.protectedConflict != null)
        DshEvidenceProvenance(
          source: signal.protectedConflict!.source,
          reference: signal.protectedConflict!.reference,
        ),
      DshEvidenceProvenance(
        source: signal.identity.source,
        reference: signal.identity.sourceReference,
        observedAt: signal.identity.observedAt ?? signal.identity.reportedAt,
      ),
    ];
    final seen = <String>{};
    return List.unmodifiable(
      values.where(
        (item) =>
            item.isUsable &&
            seen.add('${item.source}|${item.reference}|${item.observedAt}'),
      ),
    );
  }

  DshRecoverySignalAssessment _markUnavailable(
    DshRecoverySignalAssessment item,
  ) => DshRecoverySignalAssessment(
    identity: item.identity,
    action: DshRecoveryAction.unavailable,
    reason: item.reason,
    impact: item.impact,
    evidenceProvenance: item.evidenceProvenance,
    reportedDelay: item.reportedDelay,
    diagnostics: [
      ...item.diagnostics,
      'Qualified recovery workflow unavailable.',
    ],
  );

  DshRecoverySignalAssessment _markStale(DshRecoverySignalAssessment item) =>
      DshRecoverySignalAssessment(
        identity: item.identity,
        action: DshRecoveryAction.stale,
        reason: item.reason,
        impact: item.impact,
        evidenceProvenance: item.evidenceProvenance,
        reportedDelay: item.reportedDelay,
        diagnostics: [
          ...item.diagnostics,
          'Result superseded before proposal creation.',
        ],
      );

  DshRecoveryResult _result(
    DshRecoveryRequest request,
    DshRecoveryRequestStatus status,
    Iterable<DshRecoverySignalAssessment> assessments,
    Iterable<String> diagnostics, {
    DshRecoveryProposal? proposal,
    Iterable<DshQualifiedAlternative> unrankedAlternatives = const [],
    bool alternativeSelectionRequired = false,
    Iterable<String> extraDiagnostics = const [],
  }) => DshRecoveryResult(
    requestId: request.requestId,
    status: status,
    assessments: assessments,
    diagnostics: [...diagnostics, ...extraDiagnostics],
    proposal: proposal,
    unrankedAlternatives: unrankedAlternatives,
    alternativeSelectionRequired: alternativeSelectionRequired,
    existingExtensionProposal: request.signals
        .map((item) => item.extensionProposal)
        .whereType<PreBookedExtensionReassessmentProposal>()
        .firstOrNull,
  );

  String _requestSignature(DshRecoveryRequest request) => [
    request.context.accountId,
    request.context.itineraryId,
    request.context.revision,
    ...request.signals.map(
      (item) =>
          '${item.identity.fingerprint}:${item.evidenceFingerprints.join(',')}',
    ),
  ].join('|');

  bool _sameList(List<String> a, List<String> b) =>
      a.length == b.length &&
      List.generate(a.length, (index) => a[index] == b[index]).every((v) => v);

  double? _number(Object? value) => value is num ? value.toDouble() : null;

  List<String> _proposedChanges(
    Map<String, Object?> original,
    List<DshRecoveryScheduleDay> proposed,
  ) {
    final originalDays = original['days'];
    if (originalDays is! List) {
      return const ['Original accepted schedule is unavailable.'];
    }
    final changes = <String>[];
    for (final day in proposed) {
      final rawDay = originalDays
          .whereType<Map>()
          .where((item) => item['dayNumber'] == day.dayNumber)
          .firstOrNull;
      if (rawDay == null) {
        changes.add(
          'Day ${day.dayNumber} has no comparable accepted schedule.',
        );
        continue;
      }
      final originalStops = rawDay['stops'];
      if (originalStops is! List) {
        changes.add(
          'Day ${day.dayNumber} accepted stop times are unavailable.',
        );
        continue;
      }
      final originalOrder = originalStops
          .whereType<Map>()
          .map((item) => item['destinationId'])
          .whereType<String>()
          .toList();
      if (!_sameList(originalOrder, day.destinationIds)) {
        changes.add('Day ${day.dayNumber} destination order changes.');
      }
      final originalDurationById = <String, double>{
        for (final item in originalStops.whereType<Map>())
          if (item['destinationId'] is String && item['visitMinutes'] is num)
            item['destinationId'] as String: (item['visitMinutes'] as num)
                .toDouble(),
      };
      for (final stop in day.stops) {
        final old = originalDurationById[stop.destinationId];
        if (old != null &&
            stop.visitMinutes != null &&
            old != stop.visitMinutes) {
          changes.add(
            'Day ${day.dayNumber} visit duration changes for ${stop.destinationId} from $old to ${stop.visitMinutes}.',
          );
        }
      }
    }
    return List.unmodifiable(changes);
  }

  double? _sum(Iterable<double?> values) {
    final list = values.toList();
    if (list.any((item) => item == null || !item.isFinite)) return null;
    return list.fold<double>(0, (sum, item) => sum + item!);
  }

  Map<String, Object?> _freezeMap(Map<String, Object?> value) =>
      Map.unmodifiable({
        for (final entry in value.entries) entry.key: _freezeValue(entry.value),
      });

  Object? _freezeValue(Object? value) => switch (value) {
    Map map => Map.unmodifiable({
      for (final entry in map.entries)
        entry.key.toString(): _freezeValue(entry.value),
    }),
    List list => List.unmodifiable(list.map(_freezeValue)),
    _ => value,
  };
}

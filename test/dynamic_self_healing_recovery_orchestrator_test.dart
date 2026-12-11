import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_assessments.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_disruption_evidence.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_recovery_orchestrator.dart';
import 'package:samal_nav/algorithms/pre_booked_extension_reassessment.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/qualified_moga_workflow_service.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/price_info.dart';
import 'package:samal_nav/services/local_itinerary_draft_store.dart';

const _stopId = '11111111-1111-4111-8111-111111111111';
const _itineraryId = 'accepted-draft-1';
const _accountId = 'account-1';
final _revisionDate = DateTime.utc(2026, 12, 11, 4);
final _tripDate = DateTime.utc(2026, 12, 13);
final _revision = _revisionDate.toIso8601String();

void main() {
  group('DshRecoveryOrchestrator', () {
    test(
      'minor delay returns ETA advisory and leaves accepted draft intact',
      () async {
        final context = _context();
        final before = context.record.draft;
        final result = await _orchestrator(context).assess(
          _request(
            context,
            requestId: 'minor',
            delayAction: DshDelayAction.updateEtaAndRetainItinerary,
          ),
        );

        expect(result.status, DshRecoveryRequestStatus.assessed);
        expect(
          result.assessments.single.action,
          DshRecoveryAction.advisoryEtaOnly,
        );
        expect(result.proposal, isNull);
        expect(identical(context.record.draft, before), isTrue);
        expect(
          result.unavailableCapabilities,
          contains('Automatic alternative ranking'),
        );
      },
    );

    test('early arrival requires no delay-related recovery', () async {
      final context = _context();
      final result = await _orchestrator(context).assess(
        DshRecoveryRequest(
          requestId: 'early-arrival',
          context: context,
          signals: [
            _delaySignal(
              context,
              DshDelayAction.assessQualifiedMogaReoptimization,
              delayAssessment: const DshDelayAssessment(
                status: DshAssessmentStatus.notApplicable,
                delay: Duration(minutes: -10),
                disruptionScore: null,
                band: null,
                action: null,
                reason: 'Tourist arrived earlier than planned.',
                provenance: [
                  DshEvidenceProvenance(
                    source: 'synthetic delay fixture',
                    reference: 'early-arrival',
                  ),
                ],
              ),
            ),
          ],
        ),
      );

      expect(result.status, DshRecoveryRequestStatus.assessed);
      expect(
        result.assessments.single.action,
        DshRecoveryAction.noRecoveryRequired,
      );
      expect(result.proposal, isNull);
    });

    test(
      'severe delay invokes qualified MO-GA and returns a revision-bound separate proposal',
      () async {
        final context = _context();
        final beforeDraft = context.record.draft;
        final beforeStops = List.of(beforeDraft.stops);
        final preparer = _QualifiedPreparer();
        final workflow = QualifiedMogaWorkflowService(
          assessmentPreparer: preparer,
          optimizer: QualifiedMogaOptimizer(
            populationSize: 3,
            generations: 1,
            randomSeed: 7,
          ),
        );
        final result =
            await _orchestrator(
              context,
              workflow: workflow,
              planFactory: _QualifiedPlanFactory(),
            ).assess(
              _request(
                context,
                requestId: 'severe',
                delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
              ),
            );

        expect(preparer.calls, 1);
        expect(result.status, DshRecoveryRequestStatus.assessed);
        expect(
          result.assessments.single.action,
          DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
        );
        final proposal = result.proposal!;
        expect(proposal.accountId, _accountId);
        expect(proposal.itineraryId, _itineraryId);
        expect(proposal.sourceRevision, _revision);
        expect(proposal.feasibility, MogaFeasibility.feasible);
        expect(proposal.eligibleForLaterApproval, isFalse);
        expect(
          proposal.missingEvidence,
          contains(contains('no cost is imputed as zero')),
        );
        expect(proposal.proposedSchedule.single.destinationIds, [_stopId]);
        // Independently derived from the injected fixture: 1 km and 10 minutes
        // on the route, then a 10 minute visit, no wait, 480 minute capacity.
        expect(proposal.proposedTotals.distanceKm, 1);
        expect(proposal.proposedTotals.travelMinutes, 10);
        expect(proposal.proposedTotals.visitMinutes, 10);
        expect(proposal.proposedTotals.waitingMinutes, 0);
        expect(proposal.proposedSchedule.single.scheduledWorkloadMinutes, 20);
        expect(proposal.proposedSchedule.single.remainingCapacityMinutes, 460);
        expect(
          proposal.proposedSchedule.single.stops.single.arrivalMinute,
          560,
        );
        expect(
          proposal.proposedSchedule.single.stops.single.visitStartMinute,
          560,
        );
        expect(
          proposal.proposedSchedule.single.stops.single.visitEndMinute,
          570,
        );
        expect(proposal.optimizationContextPolicyId, 'synthetic-recovery-plan');
        expect(proposal.evidenceProvenance, isNotEmpty);
        expect(proposal.affectedSegmentIds, isNotEmpty);
        expect(
          proposal.qualifiedRouteEvidence.every(
            (route) => route.status == PreparedRouteStatus.qualified,
          ),
          isTrue,
        );
        expect(identical(context.record.draft, beforeDraft), isTrue);
        expect(context.record.draft.stops, beforeStops);
        expect(context.record.draft.completedStops, isEmpty);
      },
    );

    test(
      'moderate delay without qualified workflow is explicitly unavailable',
      () async {
        final context = _context();
        final result = await _orchestrator(context).assess(
          _request(
            context,
            requestId: 'moderate',
            delayAction:
                DshDelayAction.assessScheduleOrActivityDurationAdjustment,
          ),
        );
        expect(result.status, DshRecoveryRequestStatus.unavailable);
        expect(result.assessments.single.action, DshRecoveryAction.unavailable);
        expect(result.diagnostics.single, contains('not configured'));
      },
    );

    test(
      'no qualified recovery-plan factory means no optimizer fallback',
      () async {
        final context = _context();
        final preparer = _QualifiedPreparer();
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: preparer,
              ),
            ).assess(
              _request(
                context,
                requestId: 'no-plan-policy',
                delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
              ),
            );
        expect(result.status, DshRecoveryRequestStatus.unavailable);
        expect(result.diagnostics.single, contains('remaining-time'));
        expect(preparer.calls, 0);
      },
    );

    test('plan without provenance is rejected before MO-GA runs', () async {
      final context = _context();
      final preparer = _QualifiedPreparer();
      final result =
          await _orchestrator(
            context,
            workflow: QualifiedMogaWorkflowService(
              assessmentPreparer: preparer,
            ),
            planFactory: _QualifiedPlanFactory(omitProvenance: true),
          ).assess(
            _request(
              context,
              requestId: 'recovery-plan-no-provenance',
              delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
            ),
          );

      expect(result.status, DshRecoveryRequestStatus.unavailable);
      expect(result.proposal, isNull);
      expect(preparer.calls, 0);
    });

    test(
      'missing directed route remains indeterminate and never eligible',
      () async {
        final context = _context();
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: _QualifiedPreparer(routeAvailable: false),
                optimizer: QualifiedMogaOptimizer(
                  populationSize: 2,
                  generations: 0,
                  randomSeed: 11,
                ),
              ),
              planFactory: _QualifiedPlanFactory(),
            ).assess(
              _request(
                context,
                requestId: 'missing-route-indeterminate',
                delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
              ),
            );

        final proposal = result.proposal;
        expect(proposal, isNotNull);
        expect(proposal!.feasibility, MogaFeasibility.indeterminate);
        expect(proposal.eligibleForLaterApproval, isFalse);
        expect(proposal.missingEvidence, contains(contains('route')));
        expect(
          proposal.diagnostics,
          contains(contains('not proof that none exists')),
        );
        expect(context.record.draft.stops.single.destinationId, _stopId);
      },
    );

    test('low WRS does not hide an individually impacted activity', () async {
      final context = _context();
      final signal = _weatherSignal(
        context,
        band: DshWeatherRiskBand.low,
        score: 0.25,
        activityImpact: 0.6,
        reassessmentRequired: true,
      );
      final result = await _orchestrator(context).assess(
        DshRecoveryRequest(
          requestId: 'activity-impact',
          context: context,
          signals: [signal],
        ),
      );
      expect(result.assessments.single.action, DshRecoveryAction.unavailable);
      expect(
        result.assessments.single.reason,
        contains('Individual activity impact'),
      );
      expect(result.diagnostics.single, contains('not configured'));
    });

    test(
      'incomplete weather policy remains insufficient, never a zero-risk result',
      () async {
        final context = _context();
        final result = await _orchestrator(context).assess(
          DshRecoveryRequest(
            requestId: 'weather-missing',
            context: context,
            signals: [_weatherSignal(context, band: null, score: null)],
          ),
        );
        expect(
          result.assessments.single.action,
          DshRecoveryAction.insufficientEvidence,
        );
        expect(result.assessments.single.reason, contains('unavailable'));
        expect(result.proposal, isNull);
      },
    );

    test(
      'weather recovery requires qualification for proposed visit times',
      () async {
        final context = _context();
        final preparer = _QualifiedPreparer();
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: preparer,
              ),
            ).assess(
              DshRecoveryRequest(
                requestId: 'weather-high-no-guard',
                context: context,
                signals: [
                  _weatherSignal(
                    context,
                    band: DshWeatherRiskBand.high,
                    score: 0.8,
                    activityImpact: 0.8,
                    reassessmentRequired: true,
                  ),
                ],
              ),
            );
        expect(result.status, DshRecoveryRequestStatus.unavailable);
        expect(result.diagnostics.single, contains('proposed visit intervals'));
        expect(preparer.calls, 0);
      },
    );

    test(
      'qualified proposed-window weather evidence can guard MO-GA result',
      () async {
        final context = _context();
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: _QualifiedPreparer(),
                optimizer: QualifiedMogaOptimizer(
                  populationSize: 3,
                  generations: 1,
                  randomSeed: 7,
                ),
              ),
              weatherQualifier: const _QualifiedWeatherGate(),
              planFactory: _QualifiedPlanFactory(),
            ).assess(
              DshRecoveryRequest(
                requestId: 'weather-high-qualified',
                context: context,
                signals: [
                  _weatherSignal(
                    context,
                    band: DshWeatherRiskBand.high,
                    score: 0.8,
                    activityImpact: 0.8,
                    reassessmentRequired: true,
                  ),
                ],
              ),
            );
        expect(
          result.proposal?.candidateQualificationPolicyId,
          'synthetic-weather-gate',
        );
        expect(result.proposal?.candidateEvidenceFingerprints, [
          'proposed-window-evidence',
        ]);
        expect(result.proposal?.eligibleForLaterApproval, isFalse);
      },
    );

    test(
      'potential protected arrangement blocks optimization without implying cancellation',
      () async {
        final protected = _protectedArrangement();
        final context = _context(reservations: [protected]);
        final preparer = _QualifiedPreparer();
        final signal = _delaySignal(
          context,
          DshDelayAction.assessQualifiedMogaReoptimization,
          protectedIds: [protected.id],
          protectedConflict: DshProtectedCommitmentConflictEvidence(
            arrangementIds: const ['reservation-1'],
            confirmedMissed: true,
            source: 'synthetic commitment timing check',
            reference: 'fixture-reservation-1',
            fingerprint: 'protected-conflict-fixture',
          ),
        );
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: preparer,
              ),
            ).assess(
              DshRecoveryRequest(
                requestId: 'protected',
                context: context,
                signals: [signal],
              ),
            );
        expect(
          result.assessments.single.action,
          DshRecoveryAction.protectedCommitmentConflict,
        );
        expect(preparer.calls, 0);
        expect(result.proposal, isNull);
        expect(context.record.draft.preBookedReservations, [same(protected)]);
      },
    );

    test(
      'duplicate, conflicting and stale disruption versions are not optimized',
      () async {
        final context = _context();
        final signal = _delaySignal(
          context,
          DshDelayAction.assessQualifiedMogaReoptimization,
        );
        final preparer = _QualifiedPreparer();
        final duplicate =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: preparer,
              ),
            ).assess(
              DshRecoveryRequest(
                requestId: 'duplicate',
                context: context,
                signals: [signal, signal],
              ),
            );
        expect(duplicate.status, DshRecoveryRequestStatus.duplicate);
        expect(duplicate.assessments.map((item) => item.action), [
          DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
          DshRecoveryAction.duplicate,
        ]);
        expect(preparer.calls, 0);

        final conflict = await _orchestrator(context).assess(
          DshRecoveryRequest(
            requestId: 'conflict',
            context: context,
            signals: [
              signal,
              _delaySignal(
                context,
                DshDelayAction.assessQualifiedMogaReoptimization,
                fingerprint: 'other-payload',
              ),
            ],
          ),
        );
        expect(conflict.status, DshRecoveryRequestStatus.conflicting);
        expect(
          conflict.assessments.map((item) => item.action),
          everyElement(DshRecoveryAction.conflicting),
        );

        final staleState = _MutableStateReader(
          _context(revisionDate: DateTime.utc(2026, 12, 12)),
        );
        final stale =
            await DshRecoveryOrchestrator(
              currentStateReader: staleState,
            ).assess(
              _request(
                context,
                requestId: 'stale',
                delayAction: DshDelayAction.updateEtaAndRetainItinerary,
              ),
            );
        expect(stale.status, DshRecoveryRequestStatus.stale);
      },
    );

    test('concurrent incompatible recovery actions are not combined', () async {
      final context = _context();
      final preparer = _QualifiedPreparer();
      final result =
          await _orchestrator(
            context,
            workflow: QualifiedMogaWorkflowService(
              assessmentPreparer: preparer,
            ),
            planFactory: _QualifiedPlanFactory(),
          ).assess(
            DshRecoveryRequest(
              requestId: 'incompatible-concurrent-actions',
              context: context,
              signals: [
                _delaySignal(
                  context,
                  DshDelayAction.assessQualifiedMogaReoptimization,
                ),
                _weatherSignal(
                  context,
                  band: DshWeatherRiskBand.moderate,
                  score: 0.6,
                ),
              ],
            ),
          );

      expect(result.status, DshRecoveryRequestStatus.conflicting);
      expect(result.assessments.map((item) => item.action), [
        DshRecoveryAction.qualifiedMogaReoptimizationCandidate,
        DshRecoveryAction.scheduleAdjustmentCandidate,
      ]);
      expect(result.diagnostics.single, contains('no precedence'));
      expect(preparer.calls, 0);
    });

    test('a newer request invalidates a pending MO-GA result', () async {
      final context = _context();
      final preparer = _PausedPreparer();
      final service = _orchestrator(
        context,
        workflow: QualifiedMogaWorkflowService(assessmentPreparer: preparer),
        planFactory: _QualifiedPlanFactory(),
      );
      final first = service.assess(
        _request(
          context,
          requestId: 'slow',
          delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
        ),
      );
      await preparer.started.future;
      final newer = await service.assess(
        _request(
          context,
          requestId: 'newer',
          delayAction: DshDelayAction.updateEtaAndRetainItinerary,
        ),
      );
      expect(newer.status, DshRecoveryRequestStatus.assessed);
      preparer.release.complete();
      final old = await first;
      expect(old.status, DshRecoveryRequestStatus.superseded);
      expect(old.proposal, isNull);
    });

    test(
      'account switch invalidates an outstanding qualified result',
      () async {
        final context = _context();
        final preparer = _PausedPreparer();
        final state = _MutableStateReader(context);
        final service = DshRecoveryOrchestrator(
          currentStateReader: state,
          qualifiedMogaWorkflow: QualifiedMogaWorkflowService(
            assessmentPreparer: preparer,
          ),
          optimizationPlanFactory: _QualifiedPlanFactory(),
        );
        final pending = service.assess(
          _request(
            context,
            requestId: 'account-switch',
            delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
          ),
        );
        await preparer.started.future;
        state.activeOverride = 'different-account';
        preparer.release.complete();
        final result = await pending;
        expect(result.status, DshRecoveryRequestStatus.superseded);
        expect(result.proposal, isNull);
      },
    );

    test(
      'authoritative alternatives are exposed unranked without substitution',
      () async {
        final context = _context();
        final source = _SyntheticAlternativeSource();
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: _QualifiedPreparer(routeAvailable: false),
                optimizer: QualifiedMogaOptimizer(
                  populationSize: 2,
                  generations: 0,
                  randomSeed: 3,
                ),
              ),
              planFactory: _QualifiedPlanFactory(),
              alternativeSource: source,
            ).assess(
              _request(
                context,
                requestId: 'unranked-alternatives',
                delayAction: DshDelayAction.assessQualifiedMogaReoptimization,
              ),
            );
        expect(result.alternativeSelectionRequired, isTrue);
        expect(result.unrankedAlternatives.map((item) => item.destinationId), [
          '22222222-2222-4222-8222-222222222222',
          '33333333-3333-4333-8333-333333333333',
        ]);
        expect(source.calls, 1);
        expect(result.proposal?.eligibleForLaterApproval, isFalse);
        expect(context.record.draft.stops.single.destinationId, _stopId);
      },
    );

    test(
      'extension proposal remains a separate existing proposal and is not rerun',
      () async {
        final context = _context();
        final before = context.record.draft;
        final signal = _extensionSignal(context);
        final preparer = _QualifiedPreparer();
        final result =
            await _orchestrator(
              context,
              workflow: QualifiedMogaWorkflowService(
                assessmentPreparer: preparer,
              ),
            ).assess(
              DshRecoveryRequest(
                requestId: 'extension',
                context: context,
                signals: [signal],
              ),
            );
        expect(
          result.existingExtensionProposal,
          same(signal.extensionProposal),
        );
        expect(preparer.calls, 0);
        expect(identical(context.record.draft, before), isTrue);
      },
    );
  });
}

DshRecoveryOrchestrator _orchestrator(
  DshAcceptedItineraryContext context, {
  QualifiedMogaWorkflowService? workflow,
  DshRecoveryOptimizationPlanFactory? planFactory,
  DshRecoveryCandidateWeatherQualifier? weatherQualifier,
  DshQualifiedAlternativeSource? alternativeSource,
}) => DshRecoveryOrchestrator(
  currentStateReader: _MutableStateReader(context),
  qualifiedMogaWorkflow: workflow,
  optimizationPlanFactory: planFactory,
  weatherQualifier: weatherQualifier,
  alternativeSource: alternativeSource,
  clock: () => DateTime.utc(2026, 12, 11, 5),
);

DshRecoveryRequest _request(
  DshAcceptedItineraryContext context, {
  required String requestId,
  required DshDelayAction delayAction,
}) => DshRecoveryRequest(
  requestId: requestId,
  context: context,
  signals: [
    _delaySignal(
      context,
      delayAction,
      protectedIds: context.record.draft.preBookedReservations
          .map((item) => item.id)
          .toList(),
    ),
  ],
);

DshRecoverySignal _delaySignal(
  DshAcceptedItineraryContext context,
  DshDelayAction action, {
  String fingerprint = 'payload-1',
  List<String> protectedIds = const [],
  DshProtectedCommitmentConflictEvidence? protectedConflict,
  DshDelayAssessment? delayAssessment,
}) {
  final identity = _identity(context, fingerprint: fingerprint);
  return DshRecoverySignal(
    identity: identity,
    impact: _impact(context, identity, protectedIds: protectedIds),
    evidenceFingerprints: const ['timing-evidence-sha256'],
    protectedConflict: protectedConflict,
    delayAssessment:
        delayAssessment ??
        DshDelayAssessment(
          status: DshAssessmentStatus.assessed,
          delay: const Duration(minutes: 12),
          disruptionScore: action == DshDelayAction.updateEtaAndRetainItinerary
              ? 0.1
              : action ==
                    DshDelayAction.assessScheduleOrActivityDurationAdjustment
              ? 0.25
              : 0.5,
          band: action == DshDelayAction.updateEtaAndRetainItinerary
              ? DshDelayBand.minor
              : action ==
                    DshDelayAction.assessScheduleOrActivityDurationAdjustment
              ? DshDelayBand.moderate
              : DshDelayBand.severe,
          action: action,
          reason: 'Synthetic test assessment.',
          provenance: const [
            DshEvidenceProvenance(source: 'test', reference: 'delay-fixture'),
          ],
        ),
  );
}

DshRecoverySignal _weatherSignal(
  DshAcceptedItineraryContext context, {
  required DshWeatherRiskBand? band,
  required double? score,
  double? activityImpact,
  bool? reassessmentRequired,
}) {
  final identity = _identity(context, kind: DshDisruptionKind.qualifiedWeather);
  final risk = band == null || score == null
      ? null
      : DshWeatherRiskAssessment(
          status: DshAssessmentStatus.assessed,
          score: score,
          band: band,
          action: band == DshWeatherRiskBand.low
              ? DshWeatherRiskAction.retainSubjectToSuitability
              : band == DshWeatherRiskBand.moderate
              ? DshWeatherRiskAction
                    .reassessAffectedActivitiesAndTemporaryAdjustments
              : DshWeatherRiskAction.assessMogaReoptimizationWhenNecessary,
          reason: 'Synthetic qualified risk.',
          provenance: const [
            DshEvidenceProvenance(
              source: 'test-weather',
              reference: 'wx-fixture',
            ),
          ],
        );
  return DshRecoverySignal(
    identity: identity,
    impact: _impact(context, identity),
    evidenceFingerprints: const ['weather-evidence-sha256'],
    weatherRisk: risk,
    activityImpacts: activityImpact == null
        ? const {}
        : {
            _stopId: DshActivityImpactAssessment(
              status: DshAssessmentStatus.assessed,
              impact: activityImpact,
              reassessmentRequired: reassessmentRequired,
              reason: 'Synthetic activity assessment.',
              provenance: const [
                DshEvidenceProvenance(
                  source: 'test-weather',
                  reference: 'activity-fixture',
                ),
              ],
            ),
          },
  );
}

DshRecoverySignal _extensionSignal(DshAcceptedItineraryContext context) {
  final identity = _identity(context, kind: DshDisruptionKind.extension);
  final emptyOptimization = QualifiedMogaOptimizationResult(
    itineraryDraftId: context.itineraryId,
    planningMethod: context.record.draft.method,
    selectedDestinationIds: const [_stopId],
    preservedPreBookedSnapshots: const [],
    feasibility: MogaFeasibility.indeterminate,
    selectedFeasibleCandidate: null,
    reviewableIndeterminateCandidate: null,
    evaluatedCandidates: const [],
    feasibleParetoFront: const [],
    selectionPolicy: 'synthetic',
    searchLimitation: 'test',
    populationSize: 1,
    generations: 0,
    randomSeed: 1,
    routeProviderIdentifier: null,
    preparedRouteCount: 0,
  );
  final proposal = PreBookedExtensionReassessmentProposal(
    proposalId: 'ext-proposal',
    sourceDraftId: context.itineraryId,
    sourceDraftUpdatedAt: context.record.draft.updatedAt,
    arrangementId: 'stay',
    extensionRevisionId: 'ext-revision',
    reportedArrangementDraftSnapshot: context.record.draft,
    optimization: emptyOptimization,
    affectedDayNumbers: const {1},
  );
  return DshRecoverySignal(
    identity: identity,
    impact: _impact(context, identity),
    evidenceFingerprints: const ['extension-evidence'],
    extensionProposal: proposal,
  );
}

DshDisruptionImpactFinding _impact(
  DshAcceptedItineraryContext context,
  DshDisruptionIdentity identity, {
  List<String> protectedIds = const [],
}) => DshDisruptionImpactFinding(
  status: DshImpactStatus.demonstrated,
  itineraryId: context.itineraryId,
  itineraryRevision: context.revision,
  disruptionId: identity.disruptionId,
  disruptionVersion: identity.version,
  affectedStopIds: const [_stopId],
  affectedDays: const [1],
  potentialProtectedArrangementIds: protectedIds,
  completedStopIds: const [],
  feasibility: 'feasible',
  diagnostics: const ['Synthetic impact fixture.'],
);

DshDisruptionIdentity _identity(
  DshAcceptedItineraryContext context, {
  DshDisruptionKind kind = DshDisruptionKind.touristReportedDelay,
  String fingerprint = 'payload-1',
}) => DshDisruptionIdentity(
  kind: kind,
  disruptionId: 'event-1',
  version: 1,
  accountId: context.accountId,
  itineraryId: context.itineraryId,
  itineraryRevision: context.revision,
  source: 'synthetic-test-source',
  sourceReference: 'fixture-1',
  payloadFingerprint: fingerprint,
  reportedAt: DateTime.utc(2026, 12, 11),
);

DshAcceptedItineraryContext _context({
  DateTime? revisionDate,
  List<PreBookedReservation> reservations = const [],
}) {
  final updated = revisionDate ?? _revisionDate;
  final draft = ItineraryDraft(
    id: _itineraryId,
    method: PlanningMethod.manualSelection,
    stage: DraftStage.itineraryReview,
    createdAt: DateTime.utc(2026, 12, 10),
    updatedAt: updated,
    trip: TripConfiguration(
      startDate: _tripDate,
      durationDays: 1,
      availableHoursPerDay: 8,
      dailyStartMinute: 540,
      origin: const TripOrigin(latitude: 7, longitude: 125),
      travelMode: PreferredTravelMode.car,
    ),
    stops: [_stop()],
    preBookedReservations: reservations,
  );
  return DshAcceptedItineraryContext(
    accountId: _accountId,
    record: LocalAcceptedItineraryRecord(
      draft: draft,
      acceptedAt: updated,
      revision: updated.toIso8601String(),
      qualifiedResult: {
        'itineraryDraftId': draft.id,
        'feasibility': 'feasible',
        'selectedCandidate': {
          'totalDistanceKm': 1,
          'totalTravelMinutes': 10,
          'totalVisitMinutes': 10,
          'totalWaitingMinutes': 0,
          'days': [
            {
              'dayNumber': 1,
              'itineraryDate': _tripDate.toIso8601String(),
              'stops': [
                {
                  'destinationId': _stopId,
                  'arrivalMinute': 550,
                  'visitStartMinute': 550,
                  'visitEndMinute': 560,
                  'travelMinutes': 10,
                  'visitMinutes': 10,
                  'requiredWaitingMinutes': 0,
                },
              ],
              'routeLegs': [
                {'identity': 'origin-to-stop'},
              ],
            },
          ],
        },
      },
    ),
  );
}

DraftStop _stop() => DraftStop(
  destinationId: _stopId,
  destination: DestinationDisplaySnapshot(
    id: _stopId,
    name: 'Synthetic stop',
    location: 'Samal',
    category: 'Test',
    categoryId: null,
    latitude: 7.1,
    longitude: 125.1,
    visitDurationMinutes: 10,
    entrancePrice: PriceInfo.fromRaw(null),
    recordSource: DestinationRecordSource.database,
    isActive: true,
    isVerified: true,
    hasUsableCoordinates: true,
    hasUsableVisitDuration: true,
  ),
  selectionOrder: 0,
  assignedDay: 1,
  provenance: {const StopProvenance.manual()},
);

PreBookedReservation _protectedArrangement() => PreBookedReservation(
  id: 'reservation-1',
  type: PreBookedReservationType.other,
  nameSnapshot: 'Tourist-reported external arrangement',
  otherDescription: 'Synthetic protected arrangement for local testing.',
  createdAt: _revisionDate,
  updatedAt: _revisionDate,
);

class _MutableStateReader implements DshRecoveryCurrentStateReader {
  _MutableStateReader(this.context);

  DshAcceptedItineraryContext context;
  String? activeOverride;

  @override
  String get activeAccountId => activeOverride ?? context.accountId;

  @override
  Future<DshAcceptedItineraryContext?> readCurrentAcceptedContext() async =>
      context;
}

class _QualifiedPreparer implements QualifiedMogaAssessmentPreparer {
  _QualifiedPreparer({this.routeAvailable = true});

  final bool routeAvailable;
  int calls = 0;

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async {
    calls++;
    final date = draft.trip.startDate!;
    final origin = OptimizerRouteEndpoint(
      identity: 'trip-origin:${draft.id}',
      kind: OptimizerEndpointKind.tripOrigin,
      coordinates: const TravelCoordinate(7, 125),
    );
    final destination = OptimizerRouteEndpoint(
      identity: _stopId,
      kind: OptimizerEndpointKind.destination,
      coordinates: const TravelCoordinate(7.1, 125.1),
      destinationUuid: _stopId,
    );
    final key = DirectedRouteKey(
      origin.identity,
      destination.identity,
      itineraryDate: date,
      mode: PreferredTravelMode.car,
    );
    final matrix = PreparedRouteMatrix(
      entries: routeAvailable
          ? {
              key: PreparedRouteEvidence(
                key: key,
                from: origin,
                to: destination,
                status: PreparedRouteStatus.qualified,
                distanceKm: 1,
                durationMinutes: 10,
                providerIdentifier: 'synthetic-qualified-route',
                providerEndpoint: Uri.parse(
                  'https://routes.example.test/route',
                ),
                routingProfile: 'car',
                mode: PreferredTravelMode.car,
                itineraryDate: date,
                assessedAt: date,
                retrievedAt: date,
                qualificationPolicyId: 'synthetic-policy-test-only',
                source: 'synthetic fixture; not production data',
                reason: 'Independent synthetic route evidence.',
              ),
            }
          : const {},
      assessmentContextId: 'synthetic-recovery-${draft.id}',
      assessedAt: date,
    );
    final input = PreparedMogaOptimizationInput.fromDraft(
      draft: draft,
      routeMatrix: matrix,
      destinationEndpoints: {_stopId: destination},
      visitDurationEvidence: {
        _stopId: CarsCandidateVisitDurationEvidence(
          candidateDestinationIdentifier: _stopId,
          duration: 10,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'synthetic-qualified-duration',
          availability: CarsTimeEvidenceAvailability.available,
          qualification: CarsTimeEvidenceQualification.verified,
          evidenceAt: date,
          retrievedAt: date,
          validUntil: date.add(const Duration(days: 1)),
        ),
      },
    );
    return PreparedQualifiedMogaAssessment(
      input: input,
      scheduleInputs: QualifiedMogaScheduleInputs(
        assessedAt: date,
        dailyCapacityMinutes: const {1: 480},
        dailyStartMinute: {1: (draft.trip.dailyStartMinute ?? 540).toDouble()},
        destinationEligibility: const {_stopId: true},
        operatingHours: {
          1: {
            _stopId: QualifiedOperatingHoursEvidence(
              destinationId: _stopId,
              dayNumber: 1,
              itineraryDate: date,
              status: OperatingHoursEvidenceStatus.notApplicable,
              intervals: const [],
              source: 'not applicable in synthetic test',
              retrievedAt: date,
              freshUntil: date.add(const Duration(days: 1)),
            ),
          },
        },
      ),
    );
  }
}

class _PausedPreparer extends _QualifiedPreparer {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async {
    started.complete();
    await release.future;
    return super.prepare(draft);
  }
}

class _SyntheticAlternativeSource implements DshQualifiedAlternativeSource {
  int calls = 0;

  @override
  Future<List<DshQualifiedAlternative>> findEligibleUnranked({
    required DshAcceptedItineraryContext context,
    required Set<String> affectedStopIds,
  }) async {
    calls++;
    return const [
      DshQualifiedAlternative(
        destinationId: '22222222-2222-4222-8222-222222222222',
        name: 'Synthetic eligible option B',
        source: 'test-only alternative repository',
        reference: 'alternative-b',
        evidenceFingerprint: 'alt-b-fingerprint',
      ),
      DshQualifiedAlternative(
        destinationId: '33333333-3333-4333-8333-333333333333',
        name: 'Synthetic eligible option C',
        source: 'test-only alternative repository',
        reference: 'alternative-c',
        evidenceFingerprint: 'alt-c-fingerprint',
      ),
    ];
  }
}

class _QualifiedWeatherGate implements DshRecoveryCandidateWeatherQualifier {
  const _QualifiedWeatherGate();

  @override
  Future<DshRecoveryCandidateQualification> qualify({
    required DshAcceptedItineraryContext context,
    required List<DshRecoverySignal> signals,
    required QualifiedMogaCandidate candidate,
  }) async => DshRecoveryCandidateQualification(
    policyId: 'synthetic-weather-gate',
    complete: true,
    suitable: true,
    evidenceFingerprints: const ['proposed-window-evidence'],
    missingEvidence: const [],
    diagnostics: const ['Synthetic test-only proposed-window evidence.'],
  );
}

class _QualifiedPlanFactory implements DshRecoveryOptimizationPlanFactory {
  _QualifiedPlanFactory({this.omitProvenance = false});

  final bool omitProvenance;

  @override
  Future<DshRecoveryOptimizationPlan?> create({
    required DshAcceptedItineraryContext context,
    required List<DshRecoverySignal> signals,
    required Set<String> affectedStopIds,
    required Set<String> affectedSegmentIds,
    required Set<int> affectedDays,
  }) async {
    final source = context.record.draft;
    final trip = source.trip;
    final plannedTrip = TripConfiguration(
      startDate: trip.startDate,
      durationDays: trip.durationDays,
      availableHoursPerDay: trip.availableHoursPerDay,
      dailyStartMinute: (trip.dailyStartMinute ?? 540) + 10,
      budgetMinimum: trip.budgetMinimum,
      budgetMaximum: trip.budgetMaximum,
      budgetBasis: trip.budgetBasis,
      currency: trip.currency,
      totalGroupSize: trip.totalGroupSize,
      childrenCount: trip.childrenCount,
      eldersCount: trip.eldersCount,
      origin: trip.origin,
      travelMode: trip.travelMode,
      requiredTransfers: trip.requiredTransfers,
    );
    final draft = ItineraryDraft(
      id: source.id,
      method: source.method,
      stage: source.stage,
      createdAt: source.createdAt,
      updatedAt: source.updatedAt,
      trip: plannedTrip,
      stops: source.stops,
      selectedCircuits: source.selectedCircuits,
      preBookedReservations: source.preBookedReservations,
      completedStops: source.completedStops,
      carsRunReference: source.carsRunReference,
    );
    return DshRecoveryOptimizationPlan(
      policyId: 'synthetic-recovery-plan',
      sourceRevision: context.revision,
      optimizationDraft: draft,
      originEvidenceIdentity: 'synthetic-qualified-current-origin',
      affectedStopIds: affectedStopIds,
      affectedSegmentIds: {
        ...affectedSegmentIds,
        'trip-origin:${draft.id}->$_stopId@2026-12-13/car',
      },
      affectedDays: affectedDays,
      evidenceFingerprints: const ['synthetic-recovery-context'],
      evidenceProvenance: omitProvenance
          ? const []
          : [
              DshEvidenceProvenance(
                source: 'synthetic recovery context fixture',
                reference: 'recovery-origin-${draft.id}',
                observedAt: _tripDate,
              ),
            ],
      scopeComplete: true,
    );
  }
}

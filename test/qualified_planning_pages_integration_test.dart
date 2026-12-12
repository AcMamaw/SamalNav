import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:samal_nav/algorithms/cars_available_time_evidence.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_rating_budget_time_recommendation_adapter.dart';
import 'package:samal_nav/algorithms/cars_travel_assessment.dart';
import 'package:samal_nav/algorithms/prepared_moga_route_input.dart';
import 'package:samal_nav/algorithms/cars_weather_osrm_evidence_adapter.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_assessments.dart';
import 'package:samal_nav/algorithms/qualified_moga_extension_route_refresher.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/algorithms/qualified_moga_workflow_service.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_disruption_evidence.dart';
import 'package:samal_nav/algorithms/dynamic_self_healing_recovery_orchestrator.dart';
import 'package:samal_nav/algorithms/reservation_aware_moga_scheduler.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/dsh_local_notification.dart';
import 'package:samal_nav/models/draft_persistence_status.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/tourism_circuit.dart';
import 'package:samal_nav/screens/tourist_screens/circuit_based_planning_page.dart';
import 'package:samal_nav/screens/tourist_screens/local_accepted_itinerary_review_page.dart';
import 'package:samal_nav/screens/tourist_screens/home_page.dart';
import 'package:samal_nav/screens/tourist_screens/plan_page.dart';
import 'package:samal_nav/screens/tourist_screens/system_generated_draft_review_page.dart';
import 'package:samal_nav/screens/tourist_screens/system_generated_planning_page.dart';
import 'package:samal_nav/services/cars_recommendation_provider.dart';
import 'package:samal_nav/services/tourism_circuit_repository.dart';
import 'package:samal_nav/services/tourist_planning_profile_service.dart';
import 'package:samal_nav/services/tourist_favorites_repository.dart';
import 'package:samal_nav/services/local_itinerary_draft_store.dart';
import 'package:samal_nav/services/tourist_account_lifecycle.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _c = '33333333-3333-4333-8333-333333333333';
const _north = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _coast = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
final _assessedAt = DateTime.utc(2026, 12, 9, 4);

DestinationRecord _destination() => const DestinationRecord(
  id: _a,
  name: 'Synthetic Beach A',
  location: 'Samal Island',
  lat: 7.1,
  lng: 125.7,
  category: 'Beach',
  rating: null,
  status: 'active',
  isVerified: true,
  averageStayMinutes: 10,
  rawEntranceFee: 0,
  source: DestinationRecordSource.database,
  hasUsableCoordinates: true,
  hasUsableVisitDuration: true,
);

DestinationRecord _lifecycleDestination({
  required String id,
  required String name,
  required double latitude,
  required double longitude,
}) => DestinationRecord(
  id: id,
  name: name,
  location: 'Samal Island',
  lat: latitude,
  lng: longitude,
  category: 'Synthetic',
  rating: null,
  status: 'active',
  isVerified: true,
  averageStayMinutes: 10,
  rawEntranceFee: 0,
  source: DestinationRecordSource.database,
  hasUsableCoordinates: true,
  hasUsableVisitDuration: true,
);

PreBookedReservation _lifecycleAppointment({
  required String id,
  required String name,
  required double latitude,
  required double longitude,
  required DateTime startsAt,
  required DateTime endsAt,
}) => PreBookedReservation(
  id: id,
  type: PreBookedReservationType.activity,
  nameSnapshot: name,
  locationSnapshot: name,
  latitude: latitude,
  longitude: longitude,
  locationSource: ReservationLocationSource.touristEntered,
  appointmentTime: ReservationAppointmentTime(
    startsAt: startsAt,
    suppliedAs: AppointmentTimeInputKind.endTime,
    suppliedEndsAt: endsAt,
  ),
  createdAt: _assessedAt,
  updatedAt: _assessedAt,
);

List<DestinationRecord> _circuitDestinations() => [
  _destination(),
  const DestinationRecord(
    id: _b,
    name: 'Synthetic Reef B',
    location: 'Samal Island',
    lat: 7.2,
    lng: 125.8,
    category: 'Reef',
    rating: null,
    status: 'active',
    isVerified: true,
    averageStayMinutes: 10,
    rawEntranceFee: 0,
    source: DestinationRecordSource.database,
    hasUsableCoordinates: true,
    hasUsableVisitDuration: true,
  ),
  const DestinationRecord(
    id: _c,
    name: 'Synthetic Cove C',
    location: 'Samal Island',
    lat: 7.3,
    lng: 125.9,
    category: 'Cove',
    rating: null,
    status: 'active',
    isVerified: true,
    averageStayMinutes: 10,
    rawEntranceFee: 0,
    source: DestinationRecordSource.database,
    hasUsableCoordinates: true,
    hasUsableVisitDuration: true,
  ),
];

TripConfiguration _trip() => TripConfiguration(
  startDate: DateTime(2026, 12, 10),
  durationDays: 1,
  availableHoursPerDay: 4,
  dailyStartMinute: 540,
  budgetMaximum: 50,
  budgetBasis: BudgetBasis.totalGroup,
  currency: 'PHP',
  origin: const TripOrigin(
    latitude: 7.0,
    longitude: 125.6,
    label: 'Test origin',
  ),
  travelMode: PreferredTravelMode.car,
);

QualifiedMogaWorkflowService _workflow(
  List<String> calls, {
  QualifiedMogaAssessmentPreparer? preparer,
  QualifiedMogaOptimizer? optimizer,
}) => QualifiedMogaWorkflowService(
  assessmentPreparer: preparer ?? _PagePreparer(calls),
  optimizer:
      optimizer ??
      QualifiedMogaOptimizer(populationSize: 4, generations: 1, randomSeed: 7),
);

QualifiedMogaWorkflowService _workflowWithExtensionRefresh({
  required _ManualScenarioPreparer preparer,
  required QualifiedMogaOptimizer optimizer,
  required _PageExtensionRouteProvider provider,
}) => QualifiedMogaWorkflowService(
  assessmentPreparer: preparer,
  optimizer: optimizer,
  extensionRouteRefresher: QualifiedMogaExtensionRouteRefresher(
    routeMatrixBuilder: PreparedRouteMatrixBuilder(provider: provider),
    routeContextFor: (date, _) {
      if (provider.failFirstContext) {
        provider.failFirstContext = false;
        throw StateError('Synthetic route context failure for retry coverage.');
      }
      return PreparedRouteContext(
        assessmentContextId: 'synthetic-page-extension-reassessment',
        itineraryDate: date,
        mode: PreferredTravelMode.car,
        expectedProviderIdentifier: 'synthetic-page-route-provider',
        expectedProviderEndpoint: Uri.parse('https://route.example/synthetic'),
        expectedRoutingProfile: 'synthetic-car',
        freshnessPolicy: const _PageRouteFreshnessPolicy(),
      );
    },
    clock: () => _assessedAt.add(const Duration(hours: 2)),
  ),
);

Future<void> _enterLabeledField(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

void _registerHiveCleanup(WidgetTester tester) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      if (Hive.isBoxOpen(LocalItineraryDraftStore.boxName)) {
        await Hive.box<String>(LocalItineraryDraftStore.boxName).flush();
        await Hive.close();
      }
    });
  });
}

void main() {
  late Directory localStoreDirectory;
  late Box<String> localStoreBox;
  late LocalItineraryDraftStore localStore;

  setUpAll(() async {
    localStoreDirectory = await Directory.systemTemp.createTemp(
      'samal-qualified-itinerary-restore-',
    );
    Hive.init(localStoreDirectory.path);
  });

  setUp(() async {
    localStoreBox = await Hive.openBox<String>(
      LocalItineraryDraftStore.boxName,
    );
    await localStoreBox.clear();
    localStore = LocalItineraryDraftStore(
      box: localStoreBox,
      ownerId: 'restoration-tourist',
    );
  });

  tearDownAll(() async {
    if (Hive.isBoxOpen(LocalItineraryDraftStore.boxName)) await Hive.close();
    await localStoreDirectory.delete(recursive: true);
  });

  testWidgets(
    'tourist reports a same-segment delay in accepted itinerary review',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final destination = _lifecycleDestination(
        id: _b,
        name: 'Synthetic downstream stop',
        latitude: 7.2,
        longitude: 125.8,
      );
      var accepted = ItineraryDraft(
        id: 'dsh-delay-report-itinerary',
        method: PlanningMethod.manualSelection,
        stage: DraftStage.itineraryReview,
        createdAt: _assessedAt,
        updatedAt: _assessedAt,
        trip: _trip(),
        stops: [
          DraftStop(
            destinationId: _b,
            destination: DestinationDisplaySnapshot.fromRecord(destination),
            selectionOrder: 0,
            assignedDay: 1,
            provenance: {const StopProvenance.manual()},
          ),
        ],
      );
      final candidate = QualifiedMogaCandidate(
        destinationIdsByDay: const {
          1: [_b],
        },
        objectives: const MogaObjectiveVector(
          totalDistanceKm: 1,
          totalTravelMinutes: 30,
          dailyWorkloadUtilizationVariance: 0,
          workloadVarianceApplicable: true,
        ),
        feasibility: MogaFeasibility.feasible,
        days: [
          QualifiedMogaDaySchedule(
            dayNumber: 1,
            itineraryDate: DateTime(2026, 12, 10),
            destinationIds: [_b],
            travelDistanceKm: 1,
            travelMinutes: 30,
            visitMinutes: 10,
            flexibleVisitMinutes: 10,
            protectedServiceMinutes: 0,
            requiredWaitingMinutes: 0,
            scheduledWorkloadMinutes: 40,
            availableCapacityMinutes: 240,
            remainingCapacityMinutes: 200,
            utilization: 40 / 240,
            stops: [],
            routeLegs: [],
            operatingHoursEvidence: {},
            diagnostics: [],
          ),
        ],
        constraints: const [],
        paretoFront: 0,
      );
      final result = QualifiedMogaOptimizationResult(
        itineraryDraftId: accepted.id,
        planningMethod: accepted.method,
        selectedDestinationIds: const [_b],
        preservedPreBookedSnapshots: const [],
        feasibility: MogaFeasibility.feasible,
        selectedFeasibleCandidate: candidate,
        reviewableIndeterminateCandidate: null,
        evaluatedCandidates: [candidate],
        feasibleParetoFront: [candidate],
        selectionPolicy: 'synthetic local fixture',
        searchLimitation:
            'No provider evidence is used by this widget fixture.',
        populationSize: 1,
        generations: 0,
        randomSeed: 1,
        routeProviderIdentifier: 'synthetic-route-fixture',
        preparedRouteCount: 1,
      );
      accepted = ItineraryDraft(
        id: accepted.id,
        method: accepted.method,
        stage: accepted.stage,
        createdAt: accepted.createdAt,
        updatedAt: accepted.updatedAt,
        trip: accepted.trip,
        stops: accepted.stops,
        optimizationResult: result,
      );
      await tester.runAsync(() => localStore.saveAcceptedItinerary(accepted));
      final recordId = localStore.readAcceptedItineraries().single.id;
      final key = 'accepted:$recordId';
      final payload =
          jsonDecode(localStoreBox.get(key)!) as Map<String, dynamic>;
      final qualifiedResult =
          payload['qualifiedResult'] as Map<String, dynamic>;
      final selectedCandidate =
          qualifiedResult['selectedCandidate'] as Map<String, dynamic>;
      final days = selectedCandidate['days'] as List<dynamic>;
      final firstDay = days.single as Map<String, dynamic>;
      firstDay['routeLegs'] = [
        {
          'identity': 'synthetic-directed-leg-A-B',
          'from': 'endpoint-A',
          'to': 'endpoint-B',
          'status': 'qualified',
          'durationMinutes': 30,
        },
      ];
      firstDay['stops'] = [
        {
          'destinationId': _b,
          'arrivalMinute': 570,
          'visitStartMinute': 570,
          'visitEndMinute': 580,
        },
      ];
      await tester.runAsync(() => localStoreBox.put(key, jsonEncode(payload)));
      final acceptedRecord = localStore.readAcceptedItinerary(recordId)!;
      final notificationRepository = _MemoryNotificationOverlayRepository(
        localStore,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: acceptedRecord,
            localDraftStore: notificationRepository,
          ),
        ),
      );
      final reportButton = find.byKey(const Key('report_travel_delay'));
      final weatherButton = tester.widget<OutlinedButton>(
        find.byKey(const Key('reassess_weather')),
      );
      expect(weatherButton.onPressed, isNull);
      expect(
        find.textContaining('no qualified policy/provider'),
        findsOneWidget,
      );
      await tester.ensureVisible(reportButton);
      await tester.tap(reportButton);
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.enterText(
        find.byKey(const Key('dsh_actual_elapsed_minutes')),
        '45',
      );
      await tester.enterText(
        find.byKey(const Key('dsh_remaining_travel_minutes')),
        '90',
      );
      final remainingBasis = find.byKey(
        const Key('dsh_remaining_basis_confirmed'),
      );
      await tester.ensureVisible(remainingBasis);
      await tester.tap(remainingBasis);
      await tester.ensureVisible(find.byKey(const Key('submit_tourist_delay')));
      await tester.tap(find.byKey(const Key('submit_tourist_delay')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final restored = localStore.readAcceptedItineraries().single;
      expect(restored.revision, acceptedRecord.revision);
      expect(restored.draft.stops.single.destinationId, _b);
      expect(restored.recoveryHistory, hasLength(1));
      expect(restored.recoveryHistory.single['status'], 'advisory');
      expect(restored.recoveryHistory.single['score'], closeTo(1 / 6, 1e-12));
      expect(find.textContaining('advisoryEtaOnly'), findsOneWidget);
      expect(find.textContaining('not externally verified'), findsOneWidget);
      final notices = notificationRepository.readDshNotifications();
      expect(notices, hasLength(1));
      expect(notices.single.kind, DshLocalNotificationKind.reassessment);
      expect(notices.single.itineraryRevision, acceptedRecord.revision);
      expect(
        notices.single.source,
        'Tourist-reported; not externally verified',
      );
      expect(notices.single.isRead, isFalse);
      expect(notices.single.evidenceFingerprint, isNotEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => localStoreBox.flush());
    },
  );

  testWidgets(
    'active-app resume invokes only the injected weather reassessment',
    (tester) async {
      _registerHiveCleanup(tester);
      final setup = await _createConnectedDshAcceptedRecord(tester, localStore);
      final notificationRepository = _MemoryNotificationOverlayRepository(
        localStore,
      );
      var calls = 0;
      DshAcceptedItineraryContext? receivedContext;
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: setup.record,
            localDraftStore: notificationRepository,
            reassessWeather: (context) async {
              calls++;
              receivedContext = context;
              return null;
            },
          ),
        ),
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(receivedContext?.accountId, 'restoration-tourist');
      expect(receivedContext?.itineraryId, setup.record.draft.id);
      expect(receivedContext?.revision, setup.record.revision);
      expect(
        find.text('Weather reassessment returned no current qualified result.'),
        findsOneWidget,
      );
      expect(notificationRepository.readDshNotifications(), isEmpty);
    },
  );

  testWidgets('qualified DSH proposal is reviewed and explicitly approved once', (
    tester,
  ) async {
    _registerHiveCleanup(tester);
    tester.view.physicalSize = const Size(1600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final setup = await _createConnectedDshAcceptedRecord(tester, localStore);
    final notificationRepository = _MemoryNotificationOverlayRepository(
      localStore,
    );
    var revalidationCalls = 0;
    final revalidated = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAcceptedItineraryReviewPage(
          record: setup.record,
          localDraftStore: notificationRepository,
          qualifiedWorkflow: setup.workflow,
          dshRecoveryOptimizationPlanFactory: _ConnectedDshPlanFactory(),
          revalidateDshProposal: (proposal, context) async {
            revalidationCalls++;
            revalidated.add(proposal.proposalId);
            expect(context.revision, setup.record.revision);
            return true;
          },
        ),
      ),
    );
    await _submitConnectedSevereDelay(tester);

    final proposalCard = find.byKey(const Key('dsh_recovery_proposal_review'));
    expect(proposalCard, findsOneWidget);
    expect(find.text('Feasibility: feasible'), findsOneWidget);
    expect(find.text('Original Day 1: $_b'), findsOneWidget);
    expect(find.text('Proposed Day 1: $_b'), findsOneWidget);
    // Independent fixture arithmetic: 09:00 start + 10 min route,
    // then 10 min visit = 09:20 completion and 20 min workload.
    expect(find.textContaining('Original travel: 10.0 min'), findsOneWidget);
    expect(find.textContaining('Proposed travel: 10.0 min'), findsOneWidget);
    expect(
      localStore.readAcceptedItinerary(setup.record.id)!.revision,
      setup.record.revision,
    );
    expect(
      localStore.readAcceptedItinerary(setup.record.id)!.recoveryHistory,
      isEmpty,
    );
    final approval = find.byKey(const Key('approve_dsh_recovery'));
    expect(tester.widget<FilledButton>(approval).onPressed, isNull);

    final acknowledgements = find.descendant(
      of: proposalCard,
      matching: find.byType(CheckboxListTile),
    );
    expect(acknowledgements, findsNWidgets(2));
    for (var index = 0; index < 2; index++) {
      await tester.ensureVisible(acknowledgements.at(index));
      await tester.tap(acknowledgements.at(index));
      await tester.pump();
      if (index == 0) {
        expect(tester.widget<FilledButton>(approval).onPressed, isNull);
      }
    }
    expect(tester.widget<FilledButton>(approval).onPressed, isNotNull);
    await tester.ensureVisible(approval);
    await tester.tap(approval);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(revalidationCalls, 1);
    expect(revalidated, hasLength(1));
    expect(find.byKey(const Key('dsh_recovery_proposal_review')), findsNothing);
    final updated = localStore.readAcceptedItineraries().singleWhere(
      (item) => item.revision != setup.record.revision,
    );
    expect(updated.acceptedAt.isAfter(setup.record.acceptedAt), isTrue);
    expect(updated.revision, isNot(setup.record.revision));
    expect(
      updated.draft.stops.map((item) => item.destinationId),
      setup.record.draft.stops.map((item) => item.destinationId),
    );
    expect(updated.draft.completedStops, setup.record.draft.completedStops);
    expect(
      updated.draft.preBookedReservations,
      setup.record.draft.preBookedReservations,
    );
    expect(updated.recoveryHistory, hasLength(1));
    expect(updated.recoveryHistory.single['status'], 'approved');
    expect(updated.recoveryHistory.single['evidenceRevalidated'], isTrue);
    expect(updated.recoveryHistory.single['authorizationConfirmed'], isTrue);
    expect(
      updated.recoveryHistory.single['resultingRevision'],
      updated.revision,
    );
    expect(updated.qualifiedResult['feasibility'], 'feasible');
    expect(
      notificationRepository.readDshNotifications().where(
        (notice) => notice.kind == DshLocalNotificationKind.approved,
      ),
      hasLength(1),
    );
    final acceptedCandidate =
        updated.qualifiedResult['selectedCandidate'] as Map<String, dynamic>;
    final acceptedDay =
        (acceptedCandidate['days'] as List).single as Map<String, dynamic>;
    expect(acceptedDay['scheduledWorkloadMinutes'], 20);
    expect(
      localStore.readAcceptedItinerary(setup.record.id)!.revision,
      setup.record.revision,
      reason:
          'The prior accepted revision remains an unchanged historical record.',
    );
    expect(
      updated.recoveryHistory.where(
        (event) => event['proposalId'] == revalidated.single,
      ),
      hasLength(1),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => localStoreBox.flush());
  });

  testWidgets(
    'a stale local DSH notification opens the current itinerary without restoring approval',
    (tester) async {
      _registerHiveCleanup(tester);
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final setup = await _createConnectedDshAcceptedRecord(tester, localStore);
      final notificationRepository = _MemoryNotificationOverlayRepository(
        localStore,
      );
      const kind = DshLocalNotificationKind.proposalAvailable;
      final staleRevision = '${setup.record.revision}:older';
      final notification = DshLocalNotification(
        id: DshLocalNotification.stableId(
          accountId: 'restoration-tourist',
          itineraryId: setup.record.draft.id,
          itineraryRevision: staleRevision,
          disruptionId: 'delay:connected-leg',
          disruptionVersion: 1,
          kind: kind,
          proposalId: 'session-only-proposal',
        ),
        accountId: 'restoration-tourist',
        itineraryId: setup.record.draft.id,
        itineraryRevision: staleRevision,
        disruptionId: 'delay:connected-leg',
        disruptionVersion: 1,
        evidenceFingerprint: 'synthetic-stale-notification-fixture',
        kind: kind,
        title: 'Recovery proposal available',
        message: 'Session-only proposal notice fixture.',
        source: 'Synthetic controlled test evidence',
        createdAt: DateTime.utc(2026, 12, 12),
        proposalId: 'session-only-proposal',
      );
      await notificationRepository.saveDshNotification(notification);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomePage(
              destinationLoader: () async => const [],
              favoritesRepository: _ConnectedEmptyFavoritesRepository(),
              localDraftStore: notificationRepository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('show_local_notifications')));
      await tester.pumpAndSettle();
      expect(find.text('Recovery proposal available'), findsOneWidget);
      expect(
        find.textContaining('This notice refers to an older revision.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('this notice cannot approve it'),
        findsOneWidget,
      );
      final noticeTile = find.byKey(
        Key('dsh_local_notification_${notification.id}'),
      );
      await tester.ensureVisible(noticeTile);
      await tester.tap(noticeTile);
      await tester.pumpAndSettle();
      expect(
        notificationRepository.readDshNotifications().single.isRead,
        isTrue,
      );
      expect(find.text('Accepted itinerary'), findsOneWidget);
      expect(find.byKey(const Key('approve_dsh_recovery')), findsNothing);
      expect(
        localStore.readAcceptedItinerary(setup.record.id)!.revision,
        setup.record.revision,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'DSH approval revalidation failure retains itinerary and requires fresh review',
    (tester) async {
      _registerHiveCleanup(tester);
      tester.view.physicalSize = const Size(1600, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final setup = await _createConnectedDshAcceptedRecord(tester, localStore);
      final notificationRepository = _MemoryNotificationOverlayRepository(
        localStore,
      );
      var revalidationCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: setup.record,
            localDraftStore: notificationRepository,
            qualifiedWorkflow: setup.workflow,
            dshRecoveryOptimizationPlanFactory: _ConnectedDshPlanFactory(),
            revalidateDshProposal: (_, context) async {
              revalidationCalls++;
              expect(context.revision, setup.record.revision);
              return false;
            },
          ),
        ),
      );
      await _submitConnectedSevereDelay(tester, actualMinutes: '20');
      final firstProposal = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(const Key('dsh_recovery_proposal_review')),
              matching: find.byType(Text),
            ),
          )
          .firstWhere((item) => item.data!.startsWith('Proposal: '))
          .data!;
      await _acknowledgeConnectedDshProposal(tester);
      final approval = find.byKey(const Key('approve_dsh_recovery'));
      await tester.ensureVisible(approval);
      await tester.tap(approval);
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        find.textContaining(
          'Current proposal evidence could not be requalified.',
        ),
        findsOneWidget,
      );
      expect(revalidationCalls, 1);
      final unchanged = localStore.readAcceptedItinerary(setup.record.id)!;
      expect(unchanged.revision, setup.record.revision);
      expect(unchanged.recoveryHistory, isEmpty);

      await tester.tap(approval);
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(revalidationCalls, 2);
      expect(
        localStore.readAcceptedItinerary(setup.record.id)!.revision,
        setup.record.revision,
      );
      expect(
        localStore.readAcceptedItinerary(setup.record.id)!.recoveryHistory,
        isEmpty,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: localStore.readAcceptedItinerary(setup.record.id)!,
            localDraftStore: notificationRepository,
            qualifiedWorkflow: setup.workflow,
            dshRecoveryOptimizationPlanFactory: _ConnectedDshPlanFactory(),
            revalidateDshProposal: (_, context) async {
              revalidationCalls++;
              expect(context.revision, setup.record.revision);
              return false;
            },
          ),
        ),
      );
      await _submitConnectedSevereDelay(tester, actualMinutes: '21');
      final replacementProposal = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(const Key('dsh_recovery_proposal_review')),
              matching: find.byType(Text),
            ),
          )
          .firstWhere((item) => item.data!.startsWith('Proposal: '))
          .data!;
      expect(replacementProposal, isNot(firstProposal));
      expect(
        localStore.readAcceptedItinerary(setup.record.id)!.revision,
        setup.record.revision,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'pending DSH approval is discarded when tourist account switches',
    (tester) async {
      _registerHiveCleanup(tester);
      tester.view.physicalSize = const Size(1600, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final setup = await _createConnectedDshAcceptedRecord(tester, localStore);
      final touristBStore = LocalItineraryDraftStore(
        box: localStoreBox,
        ownerId: _a,
      );
      final touristBSetup = await _createConnectedDshAcceptedRecord(
        tester,
        touristBStore,
        itineraryId: 'connected-dsh-tourist-b-itinerary',
      );
      final notificationRepository = _MemoryNotificationOverlayRepository(
        localStore,
      );
      final lifecycle = _MutableTouristAccountLifecycle('restoration-tourist');
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await lifecycle.close();
      });
      final revalidationStarted = Completer<void>();
      final releaseRevalidation = Completer<bool>();
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: setup.record,
            localDraftStore: notificationRepository,
            accountLifecycle: lifecycle.lifecycle,
            qualifiedWorkflow: setup.workflow,
            dshRecoveryOptimizationPlanFactory: _ConnectedDshPlanFactory(),
            revalidateDshProposal: (_, context) {
              expect(context.accountId, 'restoration-tourist');
              if (!revalidationStarted.isCompleted) {
                revalidationStarted.complete();
              }
              return releaseRevalidation.future;
            },
          ),
        ),
      );
      await _submitConnectedSevereDelay(tester);
      await _acknowledgeConnectedDshProposal(tester);
      await tester.ensureVisible(find.byKey(const Key('approve_dsh_recovery')));
      await tester.tap(find.byKey(const Key('approve_dsh_recovery')));
      await tester.pump();
      await tester.runAsync(() => revalidationStarted.future);
      lifecycle.switchTo(_a);
      await tester.pump();
      expect(find.text('Itinerary access paused'), findsOneWidget);
      releaseRevalidation.complete(true);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final touristBUnchanged = touristBStore.readAcceptedItinerary(
        touristBSetup.record.id,
      )!;
      expect(touristBUnchanged.revision, touristBSetup.record.revision);
      expect(touristBUnchanged.recoveryHistory, isEmpty);
      expect(touristBStore.readAcceptedItinerary(setup.record.id), isNull);
      final unchanged = localStore.readAcceptedItinerary(setup.record.id)!;
      expect(unchanged.revision, setup.record.revision);
      expect(unchanged.recoveryHistory, isEmpty);

      lifecycle.switchTo('restoration-tourist');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: localStore.readAcceptedItinerary(setup.record.id)!,
            localDraftStore: localStore,
            accountLifecycle: lifecycle.lifecycle,
          ),
        ),
      );
      expect(find.text('Revision: ${setup.record.revision}'), findsOneWidget);
      expect(
        localStore.readAcceptedItinerary(setup.record.id)!.recoveryHistory,
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('tourist completion report persists on the accepted itinerary', (
    tester,
  ) async {
    _registerHiveCleanup(tester);
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final destination = _destination();
    final stop = DraftStop(
      destinationId: _a,
      destination: DestinationDisplaySnapshot.fromRecord(destination),
      selectionOrder: 0,
      assignedDay: 1,
      provenance: {const StopProvenance.manual()},
    );
    var accepted = ItineraryDraft(
      id: 'completion-report-itinerary',
      method: PlanningMethod.manualSelection,
      stage: DraftStage.itineraryReview,
      createdAt: _assessedAt,
      updatedAt: _assessedAt,
      trip: _trip(),
      stops: [stop],
    );
    final candidate = QualifiedMogaCandidate(
      destinationIdsByDay: const {
        1: [_a],
      },
      objectives: const MogaObjectiveVector(
        totalDistanceKm: 1,
        totalTravelMinutes: 10,
        dailyWorkloadUtilizationVariance: 0,
        workloadVarianceApplicable: true,
      ),
      feasibility: MogaFeasibility.feasible,
      days: const [],
      constraints: const [],
      paretoFront: 0,
    );
    final result = QualifiedMogaOptimizationResult(
      itineraryDraftId: accepted.id,
      planningMethod: accepted.method,
      selectedDestinationIds: const [_a],
      preservedPreBookedSnapshots: const [],
      feasibility: MogaFeasibility.feasible,
      selectedFeasibleCandidate: candidate,
      reviewableIndeterminateCandidate: null,
      evaluatedCandidates: [candidate],
      feasibleParetoFront: [candidate],
      selectionPolicy: 'synthetic fixture',
      searchLimitation: 'No live evidence is used by this fixture.',
      populationSize: 1,
      generations: 0,
      randomSeed: 1,
      routeProviderIdentifier: 'fixture-only',
      preparedRouteCount: 0,
    );
    accepted = ItineraryDraft(
      id: accepted.id,
      method: accepted.method,
      stage: accepted.stage,
      createdAt: accepted.createdAt,
      updatedAt: accepted.updatedAt,
      trip: accepted.trip,
      stops: accepted.stops,
      optimizationResult: result,
    );
    await tester.runAsync(() => localStore.saveAcceptedItinerary(accepted));
    var record = localStore.readAcceptedItineraries().single;
    final originalRevision = record.revision;
    final originalAcceptedAt = record.acceptedAt;
    final originalQualifiedResult = Map<String, dynamic>.from(
      record.qualifiedResult,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAcceptedItineraryReviewPage(
          record: record,
          localDraftStore: localStore,
        ),
      ),
    );
    final action = find.byKey(const Key('mark_completed_$_a'));
    await tester.ensureVisible(action);
    expect(tester.widget<IconButton>(action).onPressed, isNotNull);
    await tester.tap(action);
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.enterText(
      find.byKey(const Key('actual_visit_started_at')),
      '09:20',
    );
    await tester.enterText(
      find.byKey(const Key('actual_visit_completed_at')),
      '09:45',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('actual_visit_started_at')))
          .controller!
          .text,
      '09:20',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('actual_visit_completed_at')))
          .controller!
          .text,
      '09:45',
    );
    await tester.tap(
      find.byKey(const Key('confirm_tourist_reported_completion')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.byKey(const Key('confirm_tourist_reported_completion')),
      findsNothing,
    );
    await tester.runAsync(() => localStoreBox.flush());
    record = localStore.readAcceptedItineraries().single;
    expect(record.revision, originalRevision);
    expect(record.acceptedAt, originalAcceptedAt);
    expect(record.qualifiedResult, originalQualifiedResult);
    expect(record.draft.stops.single.destinationId, _a);
    expect(record.draft.stops.single.assignedDay, 1);
    expect(
      record.draft.completedStops,
      hasLength(1),
      reason:
          'Completion was not persisted. Current snackbars: ${tester.widgetList<SnackBar>(find.byType(SnackBar)).map((snack) => snack.content).toList()}',
    );
    expect(
      record.draft.completedStops.single.actualStartedAt,
      DateTime.utc(2026, 12, 10, 1, 20),
    );
    expect(
      record.draft.completedStops.single.actualCompletedAt,
      DateTime.utc(2026, 12, 10, 1, 45),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('completion_saved')),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const Key('completion_saved')), findsOneWidget);
    expect(
      LocalItineraryDraftStore(
        box: localStoreBox,
        ownerId: 'account-b',
      ).readAcceptedItineraries(),
      isEmpty,
    );
    final accountBStore = LocalItineraryDraftStore(
      box: localStoreBox,
      ownerId: 'account-b',
    );
    await expectLater(
      accountBStore.recordAcceptedStopCompletion(
        acceptedRecordId: record.id,
        destinationId: _a,
        assignedDay: 1,
        actualStartedAt: DateTime.utc(2026, 12, 10, 1, 30),
        actualCompletedAt: DateTime.utc(2026, 12, 10, 2),
      ),
      throwsStateError,
    );
    final repeated = await tester.runAsync(
      () => localStore.recordAcceptedStopCompletion(
        acceptedRecordId: record.id,
        destinationId: _a,
        assignedDay: 1,
        actualStartedAt: DateTime.utc(2026, 12, 10, 1, 30),
        actualCompletedAt: DateTime.utc(2026, 12, 10, 2),
      ),
    );
    expect(repeated, isNotNull);
    expect(repeated!.draft.completedStops, hasLength(1));
    expect(
      repeated.draft.completedStops.single.actualCompletedAt,
      DateTime.utc(2026, 12, 10, 1, 45),
    );
    await tester.runAsync(() async {
      await localStoreBox.close();
    });
    localStoreBox = (await tester.runAsync(
      () => Hive.openBox<String>(LocalItineraryDraftStore.boxName),
    ))!;
    localStore = LocalItineraryDraftStore(
      box: localStoreBox,
      ownerId: 'restoration-tourist',
    );
    expect(
      localStore
          .readAcceptedItineraries()
          .single
          .draft
          .completedStops
          .single
          .sameAs(record.draft.completedStops.single),
      isTrue,
    );
  });

  testWidgets(
    'completed X remains protected through R extension while Q stays fixed',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final x = _lifecycleDestination(
        id: _a,
        name: 'Synthetic Destination X',
        latitude: 7.1,
        longitude: 125.7,
      );
      final y = _lifecycleDestination(
        id: _b,
        name: 'Synthetic Destination Y',
        latitude: 7.2,
        longitude: 125.8,
      );
      final r = _lifecycleAppointment(
        id: 'lifecycle-r',
        name: 'Activity R',
        latitude: 7.15,
        longitude: 125.75,
        startsAt: DateTime.utc(2026, 12, 10, 2),
        endsAt: DateTime.utc(2026, 12, 10, 3),
      );
      final q = _lifecycleAppointment(
        id: 'lifecycle-q',
        name: 'Activity Q',
        latitude: 7.25,
        longitude: 125.85,
        startsAt: DateTime.utc(2026, 12, 10, 5),
        endsAt: DateTime.utc(2026, 12, 10, 5, 30),
      );
      final trip = TripConfiguration(
        startDate: DateTime(2026, 12, 10),
        durationDays: 1,
        availableHoursPerDay: 5,
        dailyStartMinute: 540,
        budgetMaximum: 100,
        budgetBasis: BudgetBasis.totalGroup,
        currency: 'PHP',
        totalGroupSize: 2,
        childrenCount: 0,
        eldersCount: 0,
        origin: const TripOrigin(
          latitude: 7.0,
          longitude: 125.6,
          label: 'X/R/Y/Q fixture origin',
        ),
        travelMode: PreferredTravelMode.car,
      );
      final draft = ItineraryDraft(
        id: 'x-r-y-q-completion-extension',
        method: PlanningMethod.systemGenerated,
        stage: DraftStage.draftReview,
        createdAt: _assessedAt,
        updatedAt: _assessedAt,
        trip: trip,
        carsRunReference: const CarsRunReference('fixture-cars-run'),
        stops: [
          DraftStop(
            destinationId: _a,
            destination: DestinationDisplaySnapshot.fromRecord(x),
            selectionOrder: 0,
            assignedDay: 1,
            provenance: {
              const StopProvenance(kind: StopProvenanceKind.carsRecommendation),
            },
          ),
          DraftStop(
            destinationId: _b,
            destination: DestinationDisplaySnapshot.fromRecord(y),
            selectionOrder: 1,
            assignedDay: 1,
            provenance: {
              const StopProvenance(kind: StopProvenanceKind.carsRecommendation),
            },
          ),
        ],
        preBookedReservations: [r, q],
      );
      final allRoutes = <(int, String, String), (double, double)>{
        (1, 'O', 'X'): (4, 20),
        (1, 'O', 'R'): (8, 40),
        (1, 'O', 'Y'): (9, 45),
        (1, 'O', 'Q'): (11, 55),
        (1, 'X', 'R'): (2, 10),
        (1, 'X', 'Y'): (5, 25),
        (1, 'X', 'Q'): (8, 40),
        (1, 'R', 'X'): (2, 10),
        (1, 'R', 'Y'): (3, 15),
        (1, 'R', 'Q'): (5, 25),
        (1, 'Y', 'X'): (5, 25),
        (1, 'Y', 'R'): (3, 15),
        (1, 'Y', 'Q'): (2, 10),
        (1, 'Q', 'X'): (8, 40),
        (1, 'Q', 'R'): (5, 25),
        (1, 'Q', 'Y'): (3, 15),
      };
      final preparer = _ManualScenarioPreparer(
        calls: <String>[],
        visitMinutes: const {_a: 25, _b: 30},
        destinationCosts: const {_a: 0, _b: 0},
        arrangementCosts: const {'Activity R': 0, 'Activity Q': 0},
        routeSpecs: allRoutes,
      );
      final optimizer = _RecordingOptimizer(
        populationSize: 240,
        generations: 0,
        randomSeed: 20261210,
      );
      final routeProvider = _PageExtensionRouteProvider();
      final workflow = _workflowWithExtensionRefresh(
        preparer: preparer,
        optimizer: optimizer,
        provider: routeProvider,
      );
      final originalResult = await workflow.optimize(draft);
      expect(originalResult.feasibility, MogaFeasibility.feasible);
      final originalCandidate = originalResult.selectedFeasibleCandidate!;
      expect(originalCandidate.destinationIdsByDay, {
        1: [_a, _b],
      });
      expect(originalCandidate.objectives.totalDistanceKm, 11);
      expect(originalCandidate.objectives.totalTravelMinutes, 55);
      expect(originalCandidate.days.single.flexibleVisitMinutes, 55);
      expect(originalCandidate.days.single.protectedServiceMinutes, 90);
      expect(originalCandidate.days.single.requiredWaitingMinutes, 70);
      expect(originalCandidate.days.single.scheduledWorkloadMinutes, 270);
      expect(originalCandidate.days.single.remainingCapacityMinutes, 30);
      final originalStops = originalCandidate.days.single.stops;
      expect(originalStops.first.destinationId, _a);
      expect(originalStops.first.arrivalMinute, 560);
      expect(originalStops.first.visitEndMinute, 585);
      expect(
        originalCandidate.days.single.protectedCommitments.first.arrivalMinute,
        595,
      );
      expect(
        originalCandidate
            .days
            .single
            .protectedCommitments
            .first
            .fixedStartMinute,
        600,
      );
      expect(
        originalCandidate.days.single.protectedCommitments.first.fixedEndMinute,
        660,
      );
      expect(originalCandidate.days.single.stops.last.destinationId, _b);
      expect(originalCandidate.days.single.stops.last.arrivalMinute, 675);
      expect(originalCandidate.days.single.stops.last.visitEndMinute, 705);
      expect(
        originalCandidate.days.single.protectedCommitments.last.arrivalMinute,
        715,
      );
      expect(
        originalCandidate
            .days
            .single
            .protectedCommitments
            .last
            .fixedStartMinute,
        780,
      );
      expect(
        originalCandidate.days.single.protectedCommitments.last.fixedEndMinute,
        810,
      );

      final accepted = ItineraryDraft(
        id: draft.id,
        method: draft.method,
        stage: DraftStage.itineraryReview,
        createdAt: draft.createdAt,
        updatedAt: draft.updatedAt,
        trip: draft.trip,
        stops: draft.stops,
        preBookedReservations: draft.preBookedReservations,
        carsRunReference: draft.carsRunReference,
        optimizationResult: originalResult,
      );
      // Widget lifecycle assertions use a controlled repository. Real Hive
      // persistence and reopen behavior are tested separately.
      final LocalItineraryDraftRepository lifecycleStore =
          _MemoryLocalItineraryRepository(ownerId: 'restoration-tourist');
      await lifecycleStore.saveAcceptedItinerary(accepted);
      var acceptedRecord = lifecycleStore.readAcceptedItineraries().single;

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: acceptedRecord,
            qualifiedWorkflow: workflow,
            localDraftStore: lifecycleStore,
          ),
        ),
      );
      final completionAction = find.byKey(const Key('mark_completed_$_a'));
      await tester.ensureVisible(completionAction);
      await tester.tap(completionAction);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('actual_visit_started_at')),
        '09:20',
      );
      await tester.enterText(
        find.byKey(const Key('actual_visit_completed_at')),
        '09:45',
      );
      final completionConfirm = find.byKey(
        const Key('confirm_tourist_reported_completion'),
      );
      await tester.ensureVisible(completionConfirm);
      await tester.tap(completionConfirm);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      acceptedRecord = lifecycleStore.readAcceptedItineraries().single;
      expect(acceptedRecord.revision, isNot(''));
      expect(acceptedRecord.draft.completedStops, hasLength(1));
      expect(acceptedRecord.draft.completedStops.single.destinationId, _a);
      expect(
        acceptedRecord.draft.completedStops.single.actualStartedAt,
        DateTime.utc(2026, 12, 10, 1, 20),
      );
      expect(
        acceptedRecord.draft.completedStops.single.actualCompletedAt,
        DateTime.utc(2026, 12, 10, 1, 45),
      );

      final reassessAction = find.byKey(
        const Key('reassess_accepted_itinerary'),
      );
      expect(
        tester
            .widget<LocalAcceptedItineraryReviewPage>(
              find.byType(LocalAcceptedItineraryReviewPage),
            )
            .qualifiedWorkflow,
        same(workflow),
      );
      for (
        var attempt = 0;
        attempt < 80 && reassessAction.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, 180));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(reassessAction, findsOneWidget);
      await tester.ensureVisible(reassessAction);
      await tester.tap(reassessAction);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SystemGeneratedDraftReviewPage), findsOneWidget);
      expect(optimizer.invocations, 2);
      final remainingAssessment = optimizer.lastResult!;
      expect(remainingAssessment.selectedDestinationIds, [_b]);
      expect(remainingAssessment.preservedCompletedStops, hasLength(1));
      expect(
        remainingAssessment.preservedCompletedStops.single.destinationId,
        _a,
      );
      final remainingCandidate = remainingAssessment.selectedFeasibleCandidate!;
      expect(remainingCandidate.destinationIdsByDay, {
        1: [_b],
      });
      expect(remainingCandidate.objectives.totalDistanceKm, 7);
      expect(remainingCandidate.objectives.totalTravelMinutes, 35);
      expect(
        remainingCandidate.days.single.routeLegs.map(
          (leg) => '${leg.from.identity}->${leg.to.identity}',
        ),
        contains('$_a->prebooked:${r.id}'),
      );
      expect(
        remainingCandidate.days.single.routeLegs.any(
          (leg) =>
              leg.from.identity == 'trip-origin:${draft.id}' &&
              leg.to.identity == _a,
        ),
        isFalse,
      );

      final reportButton = find.byKey(
        const Key('report_extension_lifecycle-r'),
      );
      await tester.ensureVisible(reportButton);
      await tester.tap(reportButton);
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(4));
      await tester.enterText(fields.at(0), '2026-12-10');
      await tester.enterText(fields.at(1), '10:00');
      await tester.enterText(fields.at(2), '2026-12-10');
      await tester.enterText(fields.at(3), '11:30');
      tester.testTextInput.hide();
      final submitReport = find.text('Retain report and reassess');
      await tester.ensureVisible(submitReport);
      await tester.tap(submitReport);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final proposal = optimizer.lastResult!;
      expect(optimizer.invocations, 3);
      expect(proposal.feasibility, MogaFeasibility.feasible);
      expect(proposal.selectedDestinationIds, [_b]);
      expect(proposal.preservedCompletedStops, hasLength(1));
      expect(proposal.preservedCompletedStops.single.destinationId, _a);
      final revised = proposal.selectedFeasibleCandidate!;
      expect(revised.objectives.totalDistanceKm, 7);
      expect(revised.objectives.totalTravelMinutes, 35);
      expect(revised.days.single.flexibleVisitMinutes, 30);
      expect(revised.days.single.protectedServiceMinutes, 120);
      expect(revised.days.single.requiredWaitingMinutes, 40);
      expect(revised.days.single.scheduledWorkloadMinutes, 225);
      expect(revised.days.single.remainingCapacityMinutes, 75);
      // The optimizer objectives cover only the remaining route. Reconcile
      // the whole itinerary by adding completed O→X travel and X's reported
      // actual stay, rather than treating that movement as work still owed.
      final wholeItineraryDistanceKm = revised.objectives.totalDistanceKm! + 4;
      final wholeItineraryTravelMinutes =
          revised.objectives.totalTravelMinutes! + 20;
      final wholeFlexibleVisitMinutes =
          revised.days.single.flexibleVisitMinutes! + 25;
      final wholeItineraryWorkloadMinutes =
          revised.days.single.scheduledWorkloadMinutes! + 20 + 25;
      final wholeItineraryRemainingCapacityMinutes =
          trip.availableHoursPerDay * 60 - wholeItineraryWorkloadMinutes;
      expect(wholeItineraryDistanceKm, 11);
      expect(wholeItineraryTravelMinutes, 55);
      expect(wholeFlexibleVisitMinutes, 55);
      expect(revised.days.single.protectedServiceMinutes, 120);
      expect(revised.days.single.requiredWaitingMinutes, 40);
      expect(wholeItineraryWorkloadMinutes, 270);
      expect(wholeItineraryRemainingCapacityMinutes, 30);
      final revisedY = revised.days.single.stops.single;
      expect(revisedY.destinationId, _b);
      expect(revisedY.arrivalMinute, 705);
      expect(revisedY.visitEndMinute, 735);
      final protectedQ = revised.days.single.protectedCommitments.singleWhere(
        (event) => event.arrangementId == q.id,
      );
      expect(protectedQ.arrivalMinute, 745);
      expect(protectedQ.requiredWaitingMinutes, 35);
      expect(protectedQ.fixedStartMinute, 780);
      expect(protectedQ.fixedEndMinute, 810);
      final protectedR = revised.days.single.protectedCommitments.singleWhere(
        (event) => event.arrangementId == r.id,
      );
      expect(protectedR.fixedStartMinute, 600);
      expect(protectedR.fixedEndMinute, 690);

      final beforeApproval = lifecycleStore.readAcceptedItineraries().single;
      expect(beforeApproval.revision, acceptedRecord.revision);
      expect(beforeApproval.draft.completedStops.single.destinationId, _a);
      expect(beforeApproval.draft.preBookedReservations, hasLength(2));
      expect(
        beforeApproval.draft.preBookedReservations
            .singleWhere((item) => item.id == r.id)
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 3),
      );
      expect(
        find.textContaining('Separate proposed revision: feasible'),
        findsOneWidget,
      );
      final approve = find.byKey(
        const Key('accept_extension_schedule_proposal'),
      );
      await tester.ensureVisible(approve);
      await tester.tap(approve);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      final revisions = lifecycleStore.readAcceptedItineraries();
      expect(revisions, hasLength(2));
      final applied = revisions.first;
      expect(applied.draft.completedStops.single.destinationId, _a);
      expect(
        applied.draft.completedStops.single.actualCompletedAt,
        DateTime.utc(2026, 12, 10, 1, 45),
      );
      expect(applied.draft.preBookedReservations, hasLength(2));
      expect(
        applied.draft.preBookedReservations
            .singleWhere((item) => item.id == r.id)
            .effectiveReportedTiming
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 3, 30),
      );
      expect(
        applied.draft.preBookedReservations
            .singleWhere((item) => item.id == q.id)
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 5, 30),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      final restored = lifecycleStore.readAcceptedItineraries();
      expect(restored, hasLength(2));
      expect(restored.first.draft.completedStops.single.destinationId, _a);
      expect(restored.first.draft.preBookedReservations, hasLength(2));
      expect(restored.first.qualifiedResult['feasibility'], 'feasible');
      expect(
        restored.first.draft.preBookedReservations
            .singleWhere((item) => item.id == q.id)
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 5, 30),
      );

      // A later report is an independent proposal. Reject it through the
      // visible page control and verify both the accepted revision and the
      // locally retained report survive actual Hive restoration.
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: restored.first,
            qualifiedWorkflow: workflow,
            localDraftStore: lifecycleStore,
          ),
        ),
      );
      final reassessLatest = find.byKey(
        const Key('reassess_accepted_itinerary'),
      );
      await tester.ensureVisible(reassessLatest);
      await tester.tap(reassessLatest);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SystemGeneratedDraftReviewPage), findsOneWidget);
      final secondReport = find.byKey(
        const Key('report_extension_lifecycle-r'),
      );
      await tester.ensureVisible(secondReport);
      await tester.tap(secondReport);
      await tester.pumpAndSettle();
      final secondReportFields = find.byType(TextFormField);
      await tester.enterText(secondReportFields.at(0), '2026-12-10');
      await tester.enterText(secondReportFields.at(1), '10:00');
      await tester.enterText(secondReportFields.at(2), '2026-12-10');
      await tester.enterText(secondReportFields.at(3), '11:45');
      await tester.tap(find.text('Retain report and reassess'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final rejectedProposal = find.byKey(
        const Key('extension_schedule_proposal'),
      );
      expect(rejectedProposal, findsOneWidget);
      expect(
        find.textContaining('Separate proposed revision:'),
        findsOneWidget,
      );
      final rejectedAcceptedBefore = lifecycleStore.readAcceptedItineraries();
      expect(rejectedAcceptedBefore, hasLength(2));
      final latestAcceptedBefore = rejectedAcceptedBefore.first;
      final acceptedRevisionBeforeReject = latestAcceptedBefore.revision;
      final acceptedScheduleBeforeReject = latestAcceptedBefore.draft.stops
          .map(
            (stop) =>
                '${stop.destinationId}:${stop.assignedDay}:${stop.isIncluded}',
          )
          .toList();
      final acceptedCostBeforeReject =
          latestAcceptedBefore.qualifiedResult['selectedCandidate'];
      final rejectAction = find.byKey(
        const Key('reject_extension_schedule_proposal'),
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, -240));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(rejectAction);
      expect(tester.getRect(rejectAction).bottom, lessThanOrEqualTo(1400));
      await tester.tap(rejectAction);
      await tester.pump();
      expect(rejectedProposal, findsNothing);
      expect(
        find.byKey(const Key('accept_extension_schedule_proposal')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('retry_extension_reassessment')),
        findsNothing,
      );
      final rejectedAcceptedAfter = lifecycleStore.readAcceptedItineraries();
      expect(rejectedAcceptedAfter, hasLength(2));
      expect(
        rejectedAcceptedAfter.first.revision,
        acceptedRevisionBeforeReject,
      );
      expect(
        rejectedAcceptedAfter.first.draft.stops
            .map(
              (stop) =>
                  '${stop.destinationId}:${stop.assignedDay}:${stop.isIncluded}',
            )
            .toList(),
        acceptedScheduleBeforeReject,
      );
      expect(
        rejectedAcceptedAfter.first.qualifiedResult['selectedCandidate'],
        acceptedCostBeforeReject,
      );
      final rejectedHistory = lifecycleStore.readDraft(draft.id)!;
      expect(
        rejectedHistory.preBookedReservations
            .singleWhere((item) => item.id == r.id)
            .extensionHistory,
        hasLength(2),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      expect(lifecycleStore.readAcceptedItineraries(), hasLength(2));
      expect(
        lifecycleStore
            .readDraft(draft.id)!
            .preBookedReservations
            .singleWhere((item) => item.id == r.id)
            .extensionHistory,
        hasLength(2),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: lifecycleStore.readAcceptedItineraries().first,
            qualifiedWorkflow: workflow,
            localDraftStore: lifecycleStore,
          ),
        ),
      );
      final reassessForStale = find.byKey(
        const Key('reassess_accepted_itinerary'),
      );
      await tester.ensureVisible(reassessForStale);
      await tester.tap(reassessForStale);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final staleReportButton = find.byKey(
        const Key('report_extension_lifecycle-r'),
      );
      await tester.ensureVisible(staleReportButton);
      await tester.tap(staleReportButton);
      await tester.pumpAndSettle();
      final staleFields = find.byType(TextFormField);
      await tester.enterText(staleFields.at(0), '2026-12-10');
      await tester.enterText(staleFields.at(1), '10:00');
      await tester.enterText(staleFields.at(2), '2026-12-10');
      await tester.enterText(staleFields.at(3), '11:45');
      await tester.tap(find.text('Retain report and reassess'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const Key('extension_schedule_proposal')),
        findsOneWidget,
      );
      final currentAccepted = lifecycleStore.readAcceptedItineraries().first;
      final currentRevision = currentAccepted.revision;
      await tester.runAsync(
        () => lifecycleStore.recordAcceptedStopCompletion(
          acceptedRecordId: currentAccepted.id,
          destinationId: _b,
          assignedDay: 1,
          actualStartedAt: DateTime.utc(2026, 12, 10, 4),
          actualCompletedAt: DateTime.utc(2026, 12, 10, 4, 30),
        ),
      );
      final newestAccepted = lifecycleStore.readAcceptedItineraries().first;
      expect(newestAccepted.revision, currentRevision);
      expect(
        newestAccepted.draft.completedStops.map((stop) => stop.destinationId),
        contains(_b),
      );
      final acceptStale = find.byKey(
        const Key('accept_extension_schedule_proposal'),
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, -240));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(acceptStale);
      if (tester.getRect(acceptStale).bottom > 1360) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -120));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.ensureVisible(acceptStale);
      }
      expect(tester.getRect(acceptStale).bottom, lessThanOrEqualTo(1400));
      await tester.tap(acceptStale);
      await tester.pump();
      expect(
        find.byKey(const Key('extension_schedule_proposal')),
        findsNothing,
      );
      expect(
        find.textContaining(
          'proposal is stale because the accepted itinerary revision',
        ),
        findsOneWidget,
      );
      final acceptedAfterStale = lifecycleStore.readAcceptedItineraries().first;
      expect(acceptedAfterStale.revision, currentRevision);
      expect(
        acceptedAfterStale.draft.completedStops.map(
          (stop) => stop.destinationId,
        ),
        containsAll([_a, _b]),
      );
      expect(
        lifecycleStore.readAcceptedItineraries(),
        hasLength(2),
        reason: 'A stale proposal must not append an approved revision.',
      );
      expect(
        lifecycleStore
            .readDraft(draft.id)!
            .preBookedReservations
            .singleWhere((item) => item.id == r.id)
            .extensionHistory,
        hasLength(3),
        reason:
            'The newer tourist report remains retained after stale rejection.',
      );
    },
  );

  testWidgets(
    'extension review blocks Infeasible and preserves Indeterminate results',
    (tester) async {
      _registerHiveCleanup(tester);
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<
        ({
          ItineraryDraft draft,
          QualifiedMogaWorkflowService workflow,
          _RecordingOptimizer optimizer,
        })
      >
      openScenario({required bool unavailableRoutes}) async {
        final y = _lifecycleDestination(
          id: _b,
          name: 'Synthetic Destination Y',
          latitude: 7.2,
          longitude: 125.8,
        );
        final r = _lifecycleAppointment(
          id: 'lifecycle-r',
          name: 'Activity R',
          latitude: 7.3,
          longitude: 125.9,
          startsAt: DateTime.utc(2026, 12, 10, 2),
          endsAt: DateTime.utc(2026, 12, 10, 3),
        );
        final q = _lifecycleAppointment(
          id: 'lifecycle-q',
          name: 'Activity Q',
          latitude: 7.4,
          longitude: 126,
          startsAt: DateTime.utc(2026, 12, 10, 5),
          endsAt: DateTime.utc(2026, 12, 10, 5, 30),
        );
        final specs = <(int, String, String), (double, double)>{};
        for (final from in ['O', 'Y', 'R', 'Q']) {
          for (final to in ['Y', 'R', 'Q']) {
            if (from == to) continue;
            specs[(1, from, to)] = (2, 10);
          }
        }
        final preparer = _ManualScenarioPreparer(
          calls: [],
          visitMinutes: const {_b: 30},
          destinationCosts: const {_b: 0},
          arrangementCosts: const {'Activity R': 0, 'Activity Q': 0},
          routeSpecs: specs,
          routeFreshness: unavailableRoutes
              ? const Duration(hours: 1)
              : const Duration(days: 30),
        );
        final optimizer = _RecordingOptimizer(
          populationSize: 24,
          generations: 0,
          randomSeed: 102,
        );
        final provider = _PageExtensionRouteProvider(
          resultStatus: unavailableRoutes
              ? TravelRouteResultStatus.networkUnavailable
              : TravelRouteResultStatus.available,
        );
        final workflow = _workflowWithExtensionRefresh(
          preparer: preparer,
          optimizer: optimizer,
          provider: provider,
        );
        final trip = TripConfiguration(
          startDate: DateTime(2026, 12, 10),
          durationDays: 1,
          availableHoursPerDay: 8,
          dailyStartMinute: 540,
          budgetMaximum: 100,
          budgetBasis: BudgetBasis.totalGroup,
          currency: 'PHP',
          origin: const TripOrigin(
            latitude: 7,
            longitude: 125.6,
            label: 'Synthetic origin',
          ),
          travelMode: PreferredTravelMode.car,
        );
        final editable = ItineraryDraft(
          id: unavailableRoutes
              ? 'indeterminate-extension'
              : 'infeasible-extension',
          method: PlanningMethod.manualSelection,
          stage: DraftStage.draftReview,
          createdAt: _assessedAt,
          updatedAt: _assessedAt,
          trip: trip,
          stops: [
            DraftStop(
              destinationId: _b,
              destination: DestinationDisplaySnapshot.fromRecord(y),
              selectionOrder: 0,
              assignedDay: 1,
              provenance: {const StopProvenance.manual()},
            ),
          ],
          preBookedReservations: [r, q],
        );
        final initial = await workflow.optimize(editable);
        expect(initial.feasibility, MogaFeasibility.feasible);
        return (
          draft: ItineraryDraft(
            id: editable.id,
            method: editable.method,
            stage: DraftStage.itineraryReview,
            createdAt: editable.createdAt,
            updatedAt: editable.updatedAt,
            trip: editable.trip,
            stops: editable.stops,
            preBookedReservations: editable.preBookedReservations,
            optimizationResult: initial,
          ),
          workflow: workflow,
          optimizer: optimizer,
        );
      }

      Future<void> report(
        ItineraryDraft draft,
        QualifiedMogaWorkflowService workflow, {
        required String end,
      }) async {
        await tester.runAsync(() => localStore.saveAcceptedItinerary(draft));
        final accepted = localStore.readAcceptedItineraries().singleWhere(
          (item) => item.draft.id == draft.id,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: SystemGeneratedDraftReviewPage(
              draft: draft,
              qualifiedWorkflow: workflow,
              localDraftStore: localStore,
              sourceAcceptedRevision: accepted.revision,
            ),
          ),
        );
        final action = find.byKey(const Key('report_extension_lifecycle-r'));
        await tester.ensureVisible(action);
        await tester.tap(action);
        for (var frame = 0; frame < 6; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), '2026-12-10');
        await tester.enterText(fields.at(1), '10:00');
        await tester.enterText(fields.at(2), '2026-12-10');
        await tester.enterText(fields.at(3), end);
        await tester.tap(find.text('Retain report and reassess'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 1)),
        );
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      final infeasible = await openScenario(unavailableRoutes: false);
      await report(infeasible.draft, infeasible.workflow, end: '14:00');
      expect(
        find.text('Separate proposed revision: infeasible'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('accept_extension_schedule_proposal')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'infeasible_extension_diagnostic_',
              ),
        ),
        findsWidgets,
        reason:
            'The hard scheduling violation must be explained in the proposal.',
      );
      final infeasibleRecord = localStore.readAcceptedItineraries().singleWhere(
        (item) => item.draft.id == infeasible.draft.id,
      );
      expect(
        infeasibleRecord.draft.preBookedReservations
            .singleWhere((item) => item.id == 'lifecycle-r')
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 3),
      );
      expect(
        localStore
            .readDraft(infeasible.draft.id)!
            .preBookedReservations
            .singleWhere((item) => item.id == 'lifecycle-r')
            .extensionHistory,
        hasLength(1),
      );
      expect(infeasibleRecord.revision, isNotEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      final indeterminate = await openScenario(unavailableRoutes: true);
      await report(indeterminate.draft, indeterminate.workflow, end: '11:30');
      expect(
        find.text('Separate proposed revision: indeterminate'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((item) => item.data)
            .join('\n'),
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('accept_extension_schedule_proposal')),
            )
            .onPressed,
        isNull,
      );
      final indeterminateCandidate =
          indeterminate.optimizer.lastResult!.reviewableIndeterminateCandidate!;
      final missingDiagnostic = indeterminateCandidate.constraints.firstWhere(
        (item) =>
            item.status == MogaConstraintStatus.unknown &&
            item.identity == 'protected-required-route',
      );
      expect(
        missingDiagnostic.explanation,
        contains('no geometric, speed, or zero-time fallback'),
      );
      expect(find.text(missingDiagnostic.explanation), findsWidgets);
      expect(indeterminateCandidate.objectives.totalDistanceKm, isNull);
      expect(indeterminateCandidate.objectives.totalTravelMinutes, isNull);
      final indeterminateRecord = localStore
          .readAcceptedItineraries()
          .singleWhere((item) => item.draft.id == indeterminate.draft.id);
      expect(
        indeterminateRecord.draft.preBookedReservations
            .singleWhere((item) => item.id == 'lifecycle-r')
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 3),
      );
      expect(
        localStore
            .readDraft(indeterminate.draft.id)!
            .preBookedReservations
            .singleWhere((item) => item.id == 'lifecycle-r')
            .extensionHistory,
        hasLength(1),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => localStoreBox.flush());
    },
  );

  testWidgets(
    'late extension result is isolated after tourist account switch',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final activeAccount = _MutableTouristAccountLifecycle(_a);
      addTearDown(activeAccount.close);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      var ownerAStore = _MemoryLocalItineraryRepository(
        ownerId: _a,
        activeOwnerId: () => activeAccount.accountId,
      );
      final destination = _lifecycleDestination(
        id: _a,
        name: 'Synthetic Destination X',
        latitude: 7.1,
        longitude: 125.7,
      );
      final flexibleDestination = _lifecycleDestination(
        id: _b,
        name: 'Synthetic Destination Y',
        latitude: 7.2,
        longitude: 125.8,
      );
      final reservation = _lifecycleAppointment(
        id: 'account-switch-r',
        name: 'Activity R',
        latitude: 7.15,
        longitude: 125.75,
        startsAt: DateTime.utc(2026, 12, 10, 2),
        endsAt: DateTime.utc(2026, 12, 10, 3),
      );
      final draft = ItineraryDraft(
        id: 'account-switch-extension',
        method: PlanningMethod.systemGenerated,
        stage: DraftStage.draftReview,
        createdAt: _assessedAt,
        updatedAt: _assessedAt,
        trip: TripConfiguration(
          startDate: DateTime(2026, 12, 10),
          durationDays: 1,
          availableHoursPerDay: 6,
          dailyStartMinute: 540,
          budgetMaximum: 100,
          budgetBasis: BudgetBasis.totalGroup,
          currency: 'PHP',
          origin: const TripOrigin(
            latitude: 7.0,
            longitude: 125.6,
            label: 'Account switch origin',
          ),
          travelMode: PreferredTravelMode.car,
        ),
        carsRunReference: const CarsRunReference('account-switch-cars-run'),
        stops: [
          DraftStop(
            destinationId: _a,
            destination: DestinationDisplaySnapshot.fromRecord(destination),
            selectionOrder: 0,
            assignedDay: 1,
            provenance: {
              const StopProvenance(kind: StopProvenanceKind.carsRecommendation),
            },
          ),
          DraftStop(
            destinationId: _b,
            destination: DestinationDisplaySnapshot.fromRecord(
              flexibleDestination,
            ),
            selectionOrder: 1,
            assignedDay: 1,
            provenance: {
              const StopProvenance(kind: StopProvenanceKind.carsRecommendation),
            },
          ),
        ],
        preBookedReservations: [reservation],
      );
      final preparer = _ManualScenarioPreparer(
        calls: <String>[],
        visitMinutes: const {_a: 25, _b: 25},
        destinationCosts: const {_a: 0, _b: 0},
        arrangementCosts: const {'Activity R': 0},
        routeFreshness: const Duration(minutes: 30),
        routeSpecs: const {
          (1, 'O', 'X'): (2, 10),
          (1, 'O', 'R'): (2, 10),
          (1, 'O', 'Y'): (3, 15),
          (1, 'X', 'Y'): (1, 5),
          (1, 'X', 'R'): (1, 5),
          (1, 'Y', 'X'): (1, 5),
          (1, 'Y', 'R'): (1, 5),
          (1, 'R', 'X'): (1, 5),
          (1, 'R', 'Y'): (1, 5),
        },
      );
      final optimizer = _RecordingOptimizer(
        populationSize: 8,
        generations: 0,
        randomSeed: 20261211,
      );
      final routeProvider = _PageExtensionRouteProvider(
        delayFirstRequest: true,
      );
      final workflow = _workflowWithExtensionRefresh(
        preparer: preparer,
        optimizer: optimizer,
        provider: routeProvider,
      );
      final originalResult = await workflow.optimize(draft);
      expect(originalResult.feasibility, MogaFeasibility.feasible);
      final accepted =
          ItineraryDraft(
            id: draft.id,
            method: draft.method,
            stage: DraftStage.itineraryReview,
            createdAt: draft.createdAt,
            updatedAt: draft.updatedAt,
            trip: draft.trip,
            stops: draft.stops,
            preBookedReservations: draft.preBookedReservations,
            carsRunReference: draft.carsRunReference,
            optimizationResult: originalResult,
          ).recordCompletedStop(
            destinationId: _a,
            assignedDay: 1,
            actualStartedAt: DateTime.utc(2026, 12, 10, 1, 20),
            actualCompletedAt: DateTime.utc(2026, 12, 10, 1, 45),
            sourceReference:
                'synthetic tourist completion for account isolation',
            recordedAt: DateTime.utc(2026, 12, 10, 1, 46),
          );
      await ownerAStore.saveAcceptedItinerary(accepted);
      final acceptedRecord = ownerAStore.readAcceptedItineraries().single;
      final reviewDraft = ItineraryDraft(
        id: accepted.id,
        method: accepted.method,
        stage: DraftStage.draftReview,
        createdAt: accepted.createdAt,
        updatedAt: accepted.updatedAt,
        trip: accepted.trip,
        stops: accepted.stops
            .map(
              (stop) => stop.destinationId == _a
                  ? DraftStop(
                      destinationId: stop.destinationId,
                      destination: stop.destination,
                      selectionOrder: stop.selectionOrder,
                      assignedDay: stop.assignedDay,
                      provenance: stop.provenance,
                      selectedActivityIds: stop.selectedActivityIds,
                      isIncluded: false,
                    )
                  : stop,
            )
            .toList(),
        preBookedReservations: accepted.preBookedReservations,
        completedStops: accepted.completedStops,
        carsRunReference: accepted.carsRunReference,
      );
      expect(
        (await workflow.optimize(reviewDraft)).feasibility,
        MogaFeasibility.feasible,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SystemGeneratedDraftReviewPage(
            draft: reviewDraft,
            qualifiedWorkflow: workflow,
            localDraftStore: ownerAStore,
            sourceAcceptedRevision: acceptedRecord.revision,
            accountLifecycle: activeAccount.lifecycle,
          ),
        ),
      );
      final report = find.byKey(const Key('report_extension_account-switch-r'));
      await tester.ensureVisible(report);
      await tester.tap(report);
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '2026-12-10');
      await tester.enterText(fields.at(1), '10:00');
      await tester.enterText(fields.at(2), '2026-12-10');
      await tester.enterText(fields.at(3), '11:30');
      tester.testTextInput.hide();
      final submit = find.text('Retain report and reassess');
      await tester.ensureVisible(submit);
      await tester.tap(submit);

      // Give the real Hive write time to finish, then pump the continuation
      // that starts qualified reassessment. Never hold runAsync open while the
      // route provider is deliberately delayed.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      for (
        var frame = 0;
        frame < 20 && !routeProvider.firstRequestStarted.isCompleted;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        routeProvider.firstRequestStarted.isCompleted,
        isTrue,
        reason: 'The stored extension report must reach route refresh.',
      );
      expect(routeProvider.requests, hasLength(1));
      expect(
        ownerAStore
            .readDraft(draft.id)!
            .preBookedReservations
            .single
            .extensionHistory,
        hasLength(1),
      );

      activeAccount.switchTo(_b);

      await tester.runAsync(() async {
        routeProvider.releaseFirstRequest();
        await Future<void>.delayed(Duration.zero);
      });
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(optimizer.invocations, 3);
      expect(find.text('Itinerary access paused'), findsOneWidget);
      expect(
        find.byKey(const Key('extension_schedule_proposal')),
        findsNothing,
      );

      final ownerBStore = _MemoryLocalItineraryRepository(
        ownerId: _b,
        activeOwnerId: () => activeAccount.accountId,
      );
      expect(ownerBStore.readAcceptedItineraries(), isEmpty);
      expect(ownerBStore.readDraft(draft.id), isNull);
      expect(ownerAStore.readAcceptedItineraries(), isEmpty);
      expect(ownerAStore.readDraft(draft.id), isNull);
      await expectLater(
        ownerAStore.saveAcceptedItinerary(accepted),
        throwsStateError,
      );

      activeAccount.switchTo(_a);
      await tester.pumpWidget(const SizedBox.shrink());
      final restored = ownerAStore.readAcceptedItineraries().single;
      expect(restored.draft.completedStops.single.destinationId, _a);
      expect(
        ownerAStore
            .readDraft(draft.id)!
            .preBookedReservations
            .single
            .extensionHistory,
        hasLength(1),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAcceptedItineraryReviewPage(
            record: restored,
            localDraftStore: ownerAStore,
            accountLifecycle: activeAccount.lifecycle,
          ),
        ),
      );
      expect(find.text('Accepted itinerary'), findsOneWidget);
      expect(find.text('Completed (tourist reported)'), findsOneWidget);
      expect(find.text('Itinerary access paused'), findsNothing);
      expect(ownerAStore.readAcceptedItineraries(), hasLength(1));
    },
  );

  testWidgets(
    'Manual Selection page executes shared qualified optimization and approval',
    (tester) async {
      _registerHiveCleanup(tester);
      final calls = <String>[];
      final record = _destination();
      final routes = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [_RecordingNavigatorObserver(routes)],
          home: PlanPage(
            destinationLoader: () async => [record],
            qualifiedMogaWorkflow: _workflow(calls),
            initialTrip: _trip(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(
        find.byKey(const Key('manual_destination_toggle_$_a')),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('manual_destination_toggle_$_a')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('1 selected'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('review_manual_draft')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review_manual_draft')));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const Key('continue_without_prebooked')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('continue_without_prebooked')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Review your manual draft'), findsOneWidget);
      await tester.tap(find.text('Optimize with MO-GA'));
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byType(SystemGeneratedDraftReviewPage, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Review manual itinerary'), findsOneWidget);
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_system_draft')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('optimize_system_draft')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Qualified assessment: Feasible'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.dragFrom(const Offset(700, 500), const Offset(0, -160));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('accept_system_optimized_itinerary')),
            )
            .onPressed,
        isNotNull,
      );
      expect(calls, ['prepare:${PlanningMethod.manualSelection.name}']);
      await tester.tap(
        find.byKey(const Key('accept_system_optimized_itinerary')),
      );
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        routes.last,
        contains('pop:null:MaterialPageRoute<ItineraryDraft>'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'qualified itinerary approval restores through the planning page',
    (tester) async {
      _registerHiveCleanup(tester);
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PlanPage(
            destinationLoader: () async => [_destination()],
            qualifiedMogaWorkflow: _workflow(calls),
            localDraftStore: localStore,
            initialTrip: _trip(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.scrollUntilVisible(
        find.byKey(const Key('manual_destination_toggle_$_a')),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('manual_destination_toggle_$_a')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.scrollUntilVisible(
        find.byKey(const Key('review_manual_draft')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('review_manual_draft')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('continue_without_prebooked')));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Review your manual draft'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Optimize with MO-GA'),
      );
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_system_draft')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('optimize_system_draft')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Qualified assessment: Feasible'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('approve_and_save_accepted_itinerary')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const Key('approve_and_save_accepted_itinerary')),
      );
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('accepted_itinerary_saved_notice')),
        findsOneWidget,
      );
      expect(localStore.readAcceptedItineraries(), hasLength(1));

      await tester.scrollUntilVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const Key('accept_system_optimized_itinerary')),
      );
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.runAsync(() async {
        await localStoreBox.flush();
        await localStoreBox.close();
      });
      localStoreBox = (await tester.runAsync(
        () => Hive.openBox<String>(LocalItineraryDraftStore.boxName),
      ))!;
      localStore = LocalItineraryDraftStore(
        box: localStoreBox,
        ownerId: 'restoration-tourist',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PlanPage(
            destinationLoader: () async => [_destination()],
            qualifiedMogaWorkflow: _workflow(calls),
            localDraftStore: localStore,
            initialTrip: _trip(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final openAccepted = find.byKey(
        const Key('open_local_accepted_itineraries'),
      );
      await tester.scrollUntilVisible(
        openAccepted,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(openAccepted);
      await tester.tap(openAccepted);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.textContaining('Accepted locally · historical evidence'),
        findsOneWidget,
      );
      final acceptedRow = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'local_accepted_itinerary_',
            ),
      );
      await tester.ensureVisible(acceptedRow);
      await tester.tap(acceptedRow);
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const Key('historical_qualification_notice')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('historical_qualification_notice')),
      );
      expect(find.textContaining('Restored historical result'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('historical_qualification_notice')),
      );
      await tester.ensureVisible(
        find.byKey(const Key('historical_qualification_notice')),
      );
      expect(find.text('Feasibility when accepted: feasible'), findsOneWidget);
      expect(
        find.textContaining('Total qualified distance: 1.0 km'),
        findsOneWidget,
      );
      expect(calls, ['prepare:${PlanningMethod.manualSelection.name}']);
    },
  );

  testWidgets(
    'Manual Selection prepares and optimizes the complete directed three-stop fixture',
    (tester) async {
      _registerHiveCleanup(tester);
      final calls = <String>[];
      final preparer = _ManualScenarioPreparer(
        calls: calls,
        visitMinutes: const {_a: 60, _b: 45, _c: 30},
        destinationCosts: const {_a: 10, _b: 20, _c: 15},
        routeSpecs: const {
          (1, 'O', 'A'): (4, 20),
          (1, 'O', 'B'): (6, 35),
          (1, 'O', 'C'): (5, 25),
          (1, 'A', 'B'): (3, 15),
          (1, 'A', 'C'): (7, 45),
          (1, 'B', 'A'): (4, 20),
          (1, 'B', 'C'): (2, 10),
          (1, 'C', 'A'): (6, 40),
          (1, 'C', 'B'): (3, 15),
        },
      );
      final optimizer = _RecordingOptimizer(
        populationSize: 180,
        generations: 0,
        randomSeed: 610,
      );
      final records = [
        _destination(),
        const DestinationRecord(
          id: _b,
          name: 'Synthetic Destination B',
          location: 'Samal Island',
          lat: 7.2,
          lng: 125.8,
          category: 'Reef',
          rating: null,
          status: 'active',
          isVerified: true,
          averageStayMinutes: 45,
          rawEntranceFee: 0,
          source: DestinationRecordSource.database,
          hasUsableCoordinates: true,
          hasUsableVisitDuration: true,
        ),
        const DestinationRecord(
          id: _c,
          name: 'Synthetic Destination C',
          location: 'Samal Island',
          lat: 7.3,
          lng: 125.9,
          category: 'Cove',
          rating: null,
          status: 'active',
          isVerified: true,
          averageStayMinutes: 30,
          rawEntranceFee: 0,
          source: DestinationRecordSource.database,
          hasUsableCoordinates: true,
          hasUsableVisitDuration: true,
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: PlanPage(
            destinationLoader: () async => records,
            qualifiedMogaWorkflow: _workflow(
              calls,
              preparer: preparer,
              optimizer: optimizer,
            ),
            initialTrip: TripConfiguration(
              startDate: DateTime(2026, 12, 10),
              durationDays: 1,
              availableHoursPerDay: 4,
              dailyStartMinute: 540,
              budgetMaximum: 50,
              budgetBasis: BudgetBasis.totalGroup,
              currency: 'PHP',
              totalGroupSize: 2,
              childrenCount: 0,
              eldersCount: 0,
              origin: const TripOrigin(
                latitude: 7.0,
                longitude: 125.6,
                label: 'Synthetic trip origin',
              ),
              travelMode: PreferredTravelMode.car,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      for (final id in [_a, _b, _c]) {
        await tester.scrollUntilVisible(
          find.byKey(Key('manual_destination_toggle_$id')),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(Key('manual_destination_toggle_$id')));
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(find.text('3 selected'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('review_manual_draft')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('review_manual_draft')));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const Key('continue_without_prebooked')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('continue_without_prebooked')));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Review your manual draft'), findsOneWidget);
      await tester.tap(find.text('Optimize with MO-GA'));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byType(SystemGeneratedDraftReviewPage, skipOffstage: false),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_system_draft')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('optimize_system_draft')));
      await tester.pump(const Duration(milliseconds: 400));

      expect(calls, ['prepare:manualSelection']);
      expect(preparer.preparedDestinationIds, {_a, _b, _c});
      expect(preparer.routeRequests, hasLength(9));
      expect(preparer.routeRequests.toSet(), hasLength(9));
      expect(preparer.qualifiedRouteKeys, hasLength(9));
      expect(preparer.routeRequests, contains('O->A'));
      expect(preparer.routeRequests, contains('A->B'));
      expect(preparer.routeRequests, contains('C->B'));
      expect(preparer.routeRequests, isNot(contains('O->O')));
      expect(optimizer.invocations, 1);
      final result = optimizer.lastResult!;
      expect(result.preparedRouteCount, 9);
      expect(result.selectedDestinationIds.toSet(), {_a, _b, _c});
      final selected = result.selectedFeasibleCandidate!;
      expect(selected.feasibility, MogaFeasibility.feasible);
      expect(selected.destinationIdsByDay[1], [_a, _b, _c]);
      expect(selected.objectives.values, [9, 45]);
      final day = selected.days.single;
      expect(day.travelDistanceKm, 9);
      expect(day.travelMinutes, 45);
      expect(day.visitMinutes, 135);
      expect(day.requiredWaitingMinutes, 0);
      expect(day.scheduledWorkloadMinutes, 180);
      expect(day.remainingCapacityMinutes, 60);
      expect(selected.qualifiedMandatoryCostTotal, 45);
      expect(day.stops.map((stop) => stop.arrivalMinute), [560, 635, 690]);
      expect(day.stops.map((stop) => stop.visitEndMinute), [620, 680, 720]);
      expect(
        day.routeLegs.every(
          (leg) =>
              leg.isQualified &&
              leg.providerIdentifier == 'synthetic-page-route-provider',
        ),
        isTrue,
      );
      expect(find.text('Qualified assessment: Feasible'), findsOneWidget);
      expect(find.textContaining('Mandatory cost: 45.00 PHP'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('accept_system_optimized_itinerary')),
            )
            .onPressed,
        isNotNull,
      );
      expect(find.textContaining('CARS run:'), findsNothing);
      await tester.ensureVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
      );
      await tester.tap(
        find.byKey(const Key('accept_system_optimized_itinerary')),
      );
      // The underlying planning page has a repeating decorative animation,
      // so use a bounded pump after the review route returns.
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byType(PlanPage),
        findsOneWidget,
        reason: find
            .byKey(const Key('system_draft_optimization_error'))
            .evaluate()
            .map((element) => (element.widget as Text).data)
            .join('\n'),
      );
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Manual page carries an appointment and accommodation through two-day qualified optimization',
    (tester) async {
      _registerHiveCleanup(tester);
      tester.view.physicalSize = const Size(1000, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = <String>[];
      final preparer = _ManualScenarioPreparer(
        calls: calls,
        visitMinutes: const {_a: 30, _b: 60},
        destinationCosts: const {_a: 100, _b: 150},
        arrangementCosts: const {'Activity R': 300, 'Accommodation H': 1200},
        routeSpecs: const {
          (1, 'O', 'A'): (4, 20),
          (1, 'A', 'R'): (2, 5),
          (1, 'R', 'H'): (6, 30),
          (1, 'O', 'R'): (8, 40),
          (1, 'R', 'A'): (3, 10),
          (1, 'A', 'H'): (6, 30),
          (1, 'H', 'A'): (4, 20),
          (2, 'H', 'B'): (5, 25),
          (2, 'B', 'H'): (7, 35),
        },
        completedStops: [
          CompletedStopExecutionSnapshot(
            destinationId: _c,
            actualStartedAt: DateTime.utc(2026, 12, 10, 1, 20),
            actualCompletedAt: DateTime.utc(2026, 12, 10, 1, 45),
            executionOriginEndpointIdentity: 'completed-stop-origin-X',
            sourceReference: 'synthetic completed-stop service fixture',
          ),
        ],
      );
      final optimizer = _RecordingOptimizer(
        populationSize: 180,
        generations: 0,
        randomSeed: 102,
      );
      final extensionRouteProvider = _PageExtensionRouteProvider(
        failFirstContext: true,
      );
      final qualifiedWorkflow = _workflowWithExtensionRefresh(
        preparer: preparer,
        optimizer: optimizer,
        provider: extensionRouteProvider,
      );
      final trip = TripConfiguration(
        startDate: DateTime(2026, 12, 10),
        durationDays: 2,
        availableHoursPerDay: 8,
        dailyStartMinute: 540,
        budgetMaximum: 1800,
        budgetBasis: BudgetBasis.totalGroup,
        currency: 'PHP',
        totalGroupSize: 2,
        childrenCount: 0,
        eldersCount: 0,
        origin: const TripOrigin(
          latitude: 7.0,
          longitude: 125.6,
          label: 'Synthetic trip origin',
        ),
        travelMode: PreferredTravelMode.car,
      );
      final destinations = [
        _destination(),
        const DestinationRecord(
          id: _b,
          name: 'Synthetic Destination B',
          location: 'Samal Island',
          lat: 7.2,
          lng: 125.8,
          category: 'Reef',
          rating: null,
          status: 'active',
          isVerified: true,
          averageStayMinutes: 60,
          rawEntranceFee: 0,
          source: DestinationRecordSource.database,
          hasUsableCoordinates: true,
          hasUsableVisitDuration: true,
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: PlanPage(
            destinationLoader: () async => destinations,
            qualifiedMogaWorkflow: qualifiedWorkflow,
            localDraftStore: localStore,
            initialTrip: trip,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.scrollUntilVisible(
        find.byKey(const Key('manual_destination_toggle_$_a')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('manual_destination_toggle_$_a')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Select this spot'), findsNothing);
      expect(find.text('Overview'), findsNothing);
      // Collapse Day 1 so the Day 2 destination card is actually in the
      // available page viewport after expanding its picker.
      await tester.scrollUntilVisible(
        find.text('Day 1'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Day 1'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.scrollUntilVisible(
        find.text('Day 2'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      final dayTwoLabels = find.text('Day 2');
      final dayTwoTile = find.ancestor(
        of: dayTwoLabels.first,
        matching: find.byType(ExpansionTile),
      );
      // Tap the visible Day 2 heading itself. A generic descendant ListTile
      // finder can resolve to a non-header tile in the ExpansionTile subtree,
      // leaving its children offstage even though the subsequent scroll finds
      // their retained widgets.
      await tester.tap(dayTwoLabels.first);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 300));
      final dayTwo = dayTwoTile;
      expect(tester.getSize(dayTwo).height, greaterThan(100));
      final dayTwoDestinationName = find.descendant(
        of: dayTwo,
        matching: find.text('Synthetic Destination B'),
      );
      final dayTwoDestinationToggle = find.descendant(
        of: dayTwo,
        matching: find.byKey(const Key('manual_destination_toggle_$_b')),
      );
      final dayTwoScrollables = find.ancestor(
        of: dayTwoDestinationToggle,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        dayTwoDestinationName,
        180,
        scrollable: dayTwoScrollables.first,
      );
      expect(tester.getSize(dayTwo).height, greaterThan(100));
      await tester.ensureVisible(dayTwoDestinationName);
      final destinationCardTitleRect = tester.getRect(dayTwoDestinationName);
      expect(
        destinationCardTitleRect.overlaps(
          Offset.zero & tester.view.physicalSize,
        ),
        isTrue,
      );
      expect(dayTwoDestinationName, findsOneWidget);
      await tester.ensureVisible(dayTwoDestinationToggle);
      final destinationToggleRect = tester.getRect(dayTwoDestinationToggle);
      expect(
        destinationToggleRect.overlaps(Offset.zero & tester.view.physicalSize),
        isTrue,
      );
      await tester.tap(dayTwoDestinationToggle);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.descendant(of: dayTwoTile, matching: find.text('1 selected')),
        findsOneWidget,
      );

      final twoDayReviewButton = find.byKey(const Key('review_manual_draft'));
      final twoDayReviewScrollables = find.ancestor(
        of: twoDayReviewButton,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        twoDayReviewButton,
        160,
        scrollable: twoDayReviewScrollables.first,
      );
      await tester.ensureVisible(twoDayReviewButton);
      expect(
        tester
            .getRect(twoDayReviewButton)
            .overlaps(Offset.zero & tester.view.physicalSize),
        isTrue,
      );
      await tester.tap(twoDayReviewButton);
      await tester.pumpAndSettle();
      expect(find.text('Pre-Booked arrangements'), findsOneWidget);

      // Enter an actual fixed Activity appointment through the shared editor.
      await tester.ensureVisible(
        find.byKey(const Key('add_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('add_prebooked_reservation')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('prebooked_name')),
        'Activity R',
      );
      await tester.enterText(
        find.byKey(const Key('prebooked_location')),
        'Synthetic R',
      );
      await _enterLabeledField(tester, 'Latitude (optional)', '7.15');
      await _enterLabeledField(tester, 'Longitude (optional)', '125.75');
      await tester.ensureVisible(find.byKey(const Key('prebooked_start_date')));
      await tester.enterText(
        find.byKey(const Key('prebooked_start_date')),
        '2026-12-10',
      );
      await tester.ensureVisible(find.byKey(const Key('prebooked_start_time')));
      await tester.enterText(
        find.byKey(const Key('prebooked_start_time')),
        '10:00',
      );
      tester.testTextInput.hide();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(
        find.byKey(const Key('prebooked_time_kind')),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('prebooked_time_kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End time supplied').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('prebooked_end_date')));
      await tester.enterText(
        find.byKey(const Key('prebooked_end_date')),
        '2026-12-10',
      );
      await tester.ensureVisible(find.byKey(const Key('prebooked_end_time')));
      await tester.enterText(
        find.byKey(const Key('prebooked_end_time')),
        '11:00',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
      await tester.pumpAndSettle();
      expect(find.text('Activity R').first, findsOneWidget);

      // Enter a separate Accommodation arrangement with explicit overnight
      // dates and tourist-supplied check-in/check-out clock values.
      await tester.ensureVisible(
        find.byKey(const Key('add_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('add_prebooked_reservation')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('prebooked_type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accommodation').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('prebooked_name')),
        'Accommodation H',
      );
      await tester.enterText(
        find.byKey(const Key('prebooked_location')),
        'Synthetic H',
      );
      await _enterLabeledField(tester, 'Latitude (optional)', '7.18');
      await _enterLabeledField(tester, 'Longitude (optional)', '125.78');
      await tester.enterText(
        find.byKey(const Key('prebooked_check_in_date')),
        '2026-12-10',
      );
      await tester.enterText(
        find.byKey(const Key('prebooked_check_out_date')),
        '2026-12-11',
      );
      await _enterLabeledField(
        tester,
        'Check-in time (optional, HH:mm)',
        '12:00',
      );
      await _enterLabeledField(
        tester,
        'Check-out time (optional, HH:mm)',
        '11:00',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
      await tester.pumpAndSettle();
      expect(find.text('Accommodation H'), findsOneWidget);
      await tester.tap(find.byKey(const Key('continue_with_prebooked')));
      // The underlying planning page has a repeating decorative animation;
      // advance the route transition without waiting for global idleness.
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Review your manual draft'), findsOneWidget);
      expect(find.text('Activity R').first, findsOneWidget);
      expect(find.text('Accommodation H').first, findsOneWidget);
      await tester.tap(find.text('Optimize with MO-GA'));
      // The plan underneath has a repeating animation, so advance the
      // review-route transition in bounded frames rather than settling all.
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final optimizeDraftButton = find.byKey(
        const Key('optimize_system_draft'),
      );
      await tester.scrollUntilVisible(
        optimizeDraftButton,
        160,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.byKey(const Key('optimize_system_draft')), findsOneWidget);
      await tester.drag(find.byType(ListView).last, const Offset(0, -160));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(optimizeDraftButton);
      final optimizeDraftRect = tester.getRect(optimizeDraftButton);
      expect(optimizeDraftRect.top, greaterThanOrEqualTo(0));
      expect(optimizeDraftRect.bottom, lessThanOrEqualTo(700));
      await tester.tap(optimizeDraftButton);
      await tester.pump(const Duration(milliseconds: 400));

      expect(calls, ['prepare:manualSelection']);
      expect(preparer.routeRequests.toSet(), hasLength(9));
      expect(preparer.routeRequests, contains('O->A'));
      expect(preparer.routeRequests, contains('A->R'));
      expect(preparer.routeRequests, contains('R->H'));
      expect(preparer.routeRequests, contains('H->B'));
      expect(preparer.routeRequests, contains('B->H'));
      expect(preparer.routeRequests, isNot(contains('O->O')));
      expect(optimizer.invocations, 1);
      final result = optimizer.lastResult!;
      expect(result.feasibility, MogaFeasibility.feasible);
      expect(result.preparedRouteCount, 9);
      final candidate = result.selectedFeasibleCandidate!;
      expect(candidate.destinationIdsByDay, {
        1: [_a],
        2: [_b],
      });
      expect(candidate.objectives.values, hasLength(3));
      expect(candidate.objectives.totalDistanceKm, 17);
      expect(candidate.objectives.totalTravelMinutes, 80);
      expect(
        candidate.objectives.dailyWorkloadUtilizationVariance,
        closeTo(math.pow(95 / 480, 2) / 4, 1e-12),
      );
      expect(candidate.qualifiedMandatoryCostTotal, 1750);
      expect(candidate.effectiveMaximumBudget, 1800);
      expect(candidate.days.map((day) => day.travelDistanceKm), [12, 5]);
      expect(candidate.days.map((day) => day.travelMinutes), [55, 25]);
      expect(candidate.days.map((day) => day.flexibleVisitMinutes), [30, 60]);
      expect(candidate.days.map((day) => day.protectedServiceMinutes), [
        70,
        10,
      ]);
      expect(candidate.days.map((day) => day.requiredWaitingMinutes), [35, 0]);
      expect(candidate.days.map((day) => day.scheduledWorkloadMinutes), [
        190,
        95,
      ]);
      expect(candidate.days.map((day) => day.remainingCapacityMinutes), [
        290,
        385,
      ]);
      expect(result.preservedPreBookedSnapshots, hasLength(2));
      expect(
        result.preservedPreBookedSnapshots.map((item) => item.nameSnapshot),
        containsAll(['Activity R', 'Accommodation H']),
      );
      expect(result.preservedCompletedStops, hasLength(1));
      expect(result.preservedCompletedStops.single.destinationId, _c);
      expect(
        result.preservedCompletedStops.single.actualStartedAt,
        DateTime.utc(2026, 12, 10, 1, 20),
      );
      expect(
        result.preservedCompletedStops.single.actualCompletedAt,
        DateTime.utc(2026, 12, 10, 1, 45),
      );
      final dayOne = candidate.days[0];
      expect(dayOne.stops.single.arrivalMinute, 560);
      expect(dayOne.stops.single.visitEndMinute, 590);
      final appointment = dayOne.protectedCommitments.singleWhere(
        (item) => item.type == PreBookedReservationType.activity,
      );
      expect(appointment.arrivalMinute, 595);
      expect(appointment.fixedStartMinute, 600);
      expect(appointment.fixedEndMinute, 660);
      expect(appointment.requiredWaitingMinutes, 5);
      final checkIn = dayOne.accommodationEvents.singleWhere(
        (item) => item.kind == AccommodationPhysicalEventKind.checkIn,
      );
      expect(checkIn.arrivalMinute, 690);
      expect(checkIn.serviceStartMinute, 720);
      expect(checkIn.completionMinute, 730);
      expect(checkIn.requiredWaitingMinutes, 30);
      final checkOut = candidate.days[1].accommodationEvents.singleWhere(
        (item) => item.kind == AccommodationPhysicalEventKind.checkOut,
      );
      expect(checkOut.serviceStartMinute, 540);
      expect(checkOut.completionMinute, 550);
      expect(
        candidate.days[0].diagnostics.any(
          (item) =>
              item.identity == 'overnight-same-location-continuity' &&
              item.status == MogaConstraintStatus.satisfied,
        ),
        isTrue,
      );
      expect(find.text('Qualified assessment: Feasible'), findsOneWidget);
      expect(
        find.textContaining('Mandatory cost: 1750.00 PHP'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Remaining budget: 50.00 PHP'),
        findsOneWidget,
      );
      expect(
        find.textContaining('accommodation service is included'),
        findsNWidgets(2),
      );
      expect(
        find.textContaining('Accommodation checkIn Accommodation H'),
        findsOneWidget,
      );
      final acceptItineraryButton = find.byKey(
        const Key('accept_system_optimized_itinerary'),
      );
      await tester.scrollUntilVisible(
        acceptItineraryButton,
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, -160));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(acceptItineraryButton);
      final acceptItineraryRect = tester.getRect(acceptItineraryButton);
      expect(acceptItineraryRect.top, greaterThanOrEqualTo(0));
      expect(acceptItineraryRect.bottom, lessThanOrEqualTo(700));
      expect(
        tester.widget<FilledButton>(acceptItineraryButton).onPressed,
        isNotNull,
      );

      final saveAcceptedButton = find.byKey(
        const Key('approve_and_save_accepted_itinerary'),
      );
      await tester.scrollUntilVisible(
        saveAcceptedButton,
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(saveAcceptedButton);
      await tester.tap(saveAcceptedButton);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      expect(localStore.readAcceptedItineraries(), hasLength(1));
      final saved = localStore.readAcceptedItineraries();
      expect(saved, hasLength(1));
      expect(saved.single.draft.preBookedReservations, hasLength(2));
      expect(saved.single.qualifiedResult['feasibility'], 'feasible');
      final savedCandidate =
          saved.single.qualifiedResult['selectedCandidate']
              as Map<String, dynamic>;
      expect(savedCandidate['objectives']['totalDistanceKm'], 17);
      expect(savedCandidate['days'], hasLength(2));
      expect(savedCandidate['qualifiedMandatoryCostTotal'], 1750);

      final activityId = saved.single.draft.preBookedReservations
          .singleWhere((item) => item.nameSnapshot == 'Activity R')
          .id;
      final reportExtension = find.byKey(Key('report_extension_$activityId'));
      expect(find.byType(SystemGeneratedDraftReviewPage), findsOneWidget);
      expect(find.byType(Scrollable), findsWidgets);
      final reviewScrollable = find.descendant(
        of: find.byType(SystemGeneratedDraftReviewPage),
        matching: find.byType(Scrollable),
      );
      await tester.dragUntilVisible(
        reportExtension,
        reviewScrollable.first,
        const Offset(0, 350),
        maxIteration: 20,
      );
      await tester.drag(reviewScrollable.first, const Offset(0, 180));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(reportExtension);
      final reportExtensionRect = tester.getRect(reportExtension);
      expect(reportExtensionRect.top, greaterThan(80));
      expect(reportExtensionRect.bottom, lessThan(700));
      await tester.tap(reportExtension);
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final extensionFields = find.byType(TextFormField);
      expect(extensionFields, findsNWidgets(4));
      await tester.enterText(extensionFields.at(0), '2026-12-10');
      await tester.enterText(extensionFields.at(1), '10:00');
      await tester.enterText(extensionFields.at(2), '2026-12-10');
      await tester.enterText(extensionFields.at(3), '11:30');
      await tester.tap(find.text('Retain report and reassess'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byType(SystemGeneratedDraftReviewPage),
        findsOneWidget,
        reason:
            'The extension route should remain open. Provider requests: ${extensionRouteProvider.requests.length}.',
      );
      final retryExtension = find.byKey(
        const Key('retry_extension_reassessment'),
      );
      final extensionProposal = find.byKey(
        const Key('extension_schedule_proposal'),
      );
      final pageScrollables = find.descendant(
        of: find.byType(SystemGeneratedDraftReviewPage),
        matching: find.byType(Scrollable),
      );
      expect(pageScrollables, findsWidgets);
      final extensionError = find.byKey(
        const Key('system_draft_optimization_error'),
      );
      await tester.scrollUntilVisible(
        extensionError,
        120,
        scrollable: pageScrollables.first,
      );
      expect(extensionError, findsOneWidget);
      expect(
        tester.widget<Text>(extensionError).data,
        contains('Synthetic route context failure'),
      );
      expect(retryExtension, findsOneWidget);
      expect(
        localStore
            .readDraft(saved.single.draft.id)
            ?.preBookedReservations
            .singleWhere((item) => item.nameSnapshot == 'Activity R')
            .extensionHistory,
        hasLength(1),
      );
      await tester.runAsync(() => localStoreBox.flush());
      final restoredAfterFailure = LocalItineraryDraftStore(
        box: localStoreBox,
        ownerId: 'restoration-tourist',
      );
      expect(restoredAfterFailure.readAcceptedItineraries(), hasLength(1));
      expect(
        restoredAfterFailure.readAcceptedItineraries().single.revision,
        saved.single.revision,
      );
      expect(
        restoredAfterFailure
            .readDraft(saved.single.draft.id)!
            .preBookedReservations
            .singleWhere((item) => item.nameSnapshot == 'Activity R')
            .extensionHistory,
        hasLength(1),
        reason: 'Failed reassessment must leave report history persisted once.',
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, -800));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(retryExtension);
      expect(tester.getRect(retryExtension).bottom, lessThanOrEqualTo(700));
      await tester.tap(retryExtension);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Separate proposed revision: feasible'), findsOneWidget);
      expect(
        localStore
            .readDraft(saved.single.draft.id)
            ?.preBookedReservations
            .singleWhere((item) => item.nameSnapshot == 'Activity R')
            .extensionHistory,
        hasLength(1),
        reason: 'Retrying the same retained report must not duplicate history.',
      );
      expect(
        extensionProposal,
        findsOneWidget,
        reason: extensionError.evaluate().isEmpty
            ? 'No extension proposal or visible error was produced; route refreshes ${extensionRouteProvider.requests.length}.'
            : '${tester.widget<Text>(extensionError).data}; route refreshes ${extensionRouteProvider.requests.length}.',
      );
      await tester.ensureVisible(extensionProposal);
      final proposalCard = tester.widget<Card>(extensionProposal);
      final proposalColumn = (proposalCard.child! as Padding).child! as Column;
      final proposalHeader = proposalColumn.children.first as Text;
      expect(proposalHeader.data, startsWith('Separate proposed revision:'));
      expect(
        find.textContaining('Protected completed stops: 1'),
        findsOneWidget,
      );
      expect(localStore.readAcceptedItineraries(), hasLength(1));
      final acceptedBeforeProposal = localStore.readAcceptedItinerary(
        saved.single.id,
      )!;
      expect(
        acceptedBeforeProposal.draft.preBookedReservations
            .singleWhere((item) => item.nameSnapshot == 'Activity R')
            .effectiveReportedTiming
            .appointmentTime!
            .intervalEnd,
        DateTime.utc(2026, 12, 10, 3),
      );
      expect(
        localStore
            .readDraft(saved.single.draft.id)!
            .preBookedReservations
            .singleWhere((item) => item.nameSnapshot == 'Activity R')
            .extensionHistory,
        hasLength(1),
      );
      expect(
        extensionRouteProvider.requests,
        isNotEmpty,
        reason: 'Required accommodation-event routes were refreshed.',
      );
      expect(
        extensionRouteProvider.requests.length,
        lessThan(preparer.routeRequests.length),
        reason: 'Still-qualified prepared routes were reused.',
      );
      final proposalResult = optimizer.lastResult!;
      expect(
        proposalResult.feasibility,
        MogaFeasibility.feasible,
        reason:
            '${proposalResult.reviewableIndeterminateCandidate?.constraints.map((item) => '${item.identity}: ${item.explanation}').join('\n') ?? 'No Indeterminate diagnostics'}\n\nSynthetic route refresh requests: ${extensionRouteProvider.requests.map((request) => '${request.from.latitude},${request.from.longitude}->${request.to.latitude},${request.to.longitude}@${request.itineraryDate}').join('; ')}',
      );
      final proposed = proposalResult.selectedFeasibleCandidate!;
      expect(proposed.preservedCompletedStops, isEmpty);
      expect(proposed.objectives.totalDistanceKm, isNotNull);
      expect(proposed.objectives.totalTravelMinutes, isNotNull);
      expect(
        proposed.days.first.protectedCommitments
            .singleWhere((event) => event.arrangementId == activityId)
            .fixedEndMinute,
        690,
      );
      final approveProposal = find.byKey(
        const Key('accept_extension_schedule_proposal'),
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, -700));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(approveProposal);
      // Keep the control clear of the accepted-save SnackBar at the bottom
      // of the route, which can cover an otherwise in-viewport button.
      await tester.drag(find.byType(ListView).last, const Offset(0, -350));
      await tester.pump(const Duration(milliseconds: 100));
      final approveProposalRect = tester.getRect(approveProposal);
      expect(approveProposalRect.top, greaterThan(80));
      expect(
        approveProposalRect.bottom,
        lessThanOrEqualTo(620),
        reason:
            'Approval control must be clear of the bottom SnackBar: $approveProposalRect',
      );
      expect(tester.widget<FilledButton>(approveProposal).onPressed, isNotNull);
      final approveRenderObject = tester.renderObject(approveProposal);
      final approvalHitTest = tester.hitTestOnBinding(
        tester.getCenter(approveProposal),
      );
      expect(
        approvalHitTest.path.any(
          (entry) => identical(entry.target, approveRenderObject),
        ),
        isTrue,
        reason:
            'Approval button must be the actual center hit target: ${approvalHitTest.path}',
      );
      await tester.tap(approveProposal);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byType(PlanPage),
        findsOneWidget,
        reason: find
            .byKey(const Key('system_draft_optimization_error'))
            .evaluate()
            .map((element) => (element.widget as Text).data)
            .join('\n'),
      );
      final acceptedRevisions = localStore.readAcceptedItineraries();
      expect(acceptedRevisions, hasLength(2));
      final appliedRevision = acceptedRevisions.singleWhere(
        (record) => record.draft.preBookedReservations.any(
          (item) => item.extensionHistory.isNotEmpty,
        ),
      );
      final persistedCompletedStops =
          appliedRevision.qualifiedResult['preservedCompletedStops']
              as List<dynamic>;
      expect(persistedCompletedStops, hasLength(1));
      expect(
        (persistedCompletedStops.single
            as Map<String, dynamic>)['destinationId'],
        _c,
      );
      final revisedActivity = appliedRevision.draft.preBookedReservations
          .singleWhere((item) => item.nameSnapshot == 'Activity R');
      expect(revisedActivity.extensionHistory, hasLength(1));
      expect(
        revisedActivity.effectiveReportedTiming.appointmentTime!.intervalEnd,
        DateTime.utc(2026, 12, 10, 3, 30),
      );
      // Drive Hive's final accepted-revision write through real async I/O
      // before recreating the application view from the persisted snapshot.
      await tester.runAsync(() => localStoreBox.flush());

      await tester.pumpWidget(const SizedBox.shrink());
      // Discard the page and its in-memory draft, then recreate the repository
      // wrapper over the persisted Hive box before rebuilding the application.
      localStore = LocalItineraryDraftStore(
        box: localStoreBox,
        ownerId: 'restoration-tourist',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PlanPage(
            destinationLoader: () async => destinations,
            qualifiedMogaWorkflow: qualifiedWorkflow,
            localDraftStore: localStore,
            initialTrip: trip,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(
        find.byKey(const Key('open_local_accepted_itineraries')),
      );
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final restoredRow = find.byWidgetPredicate(
        (widget) =>
            widget is ListTile &&
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'local_accepted_itinerary_',
            ),
      );
      expect(restoredRow, findsNWidgets(2));
      final latestRevisionRow = find.byKey(
        Key('local_accepted_itinerary_${appliedRevision.id}'),
      );
      expect(latestRevisionRow, findsOneWidget);
      await tester.tap(latestRevisionRow);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const Key('historical_qualification_notice')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('historical_qualification_notice')),
      );
      expect(
        find.textContaining('Total qualified distance: 17.0 km'),
        findsOneWidget,
      );
      expect(find.textContaining('Restored historical result'), findsOneWidget);
      expect(
        find.textContaining('Total qualified travel: 80.0 min'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.textContaining('Activity R'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('Activity R'), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining('Accommodation H'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('Accommodation H'), findsWidgets);
    },
  );

  testWidgets(
    'Circuit-Based page executes the same qualified workflow without CARS',
    (tester) async {
      _registerHiveCleanup(tester);
      final calls = <String>[];
      final circuit = TourismCircuit(
        id: _north,
        name: 'North circuit',
        description: 'Synthetic geographic grouping',
        destinationIds: const [_a, _b],
        publicationState: TourismCircuitPublicationState.published,
        createdAt: _assessedAt,
        updatedAt: _assessedAt,
      );
      final secondCircuit = TourismCircuit(
        id: _coast,
        name: 'Coast circuit',
        description: 'Overlapping geographic grouping',
        destinationIds: const [_b, _c],
        publicationState: TourismCircuitPublicationState.published,
        createdAt: _assessedAt,
        updatedAt: _assessedAt,
      );
      final repository = InMemoryTourismCircuitRepository(
        destinationIds: () => {_a, _b, _c},
        initialCircuits: [circuit, secondCircuit],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CircuitBasedPlanningPage(
            trip: _trip(),
            destinations: _circuitDestinations(),
            repository: repository,
            qualifiedMogaWorkflow: _workflow(calls),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.byKey(const Key('select_circuit_$_north')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('select_circuit_$_coast')));
      await tester.pumpAndSettle();
      expect(find.text('Customize destinations (3 selected)'), findsOneWidget);
      expect(
        find.textContaining('Circuit: Coast circuit ($_coast)'),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('circuit_stop_$_b')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const Key('circuit_stop_$_b')));
      await tester.drag(find.byType(ListView).first, const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('circuit_stop_$_b')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('circuit_stop_$_c')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const Key('circuit_stop_$_c')));
      await tester.drag(find.byType(ListView).first, const Offset(0, -120));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('circuit_stop_$_c')));
      await tester.pumpAndSettle();
      expect(find.text('Customize destinations (1 selected)'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('select_circuit_$_north')),
            )
            .value,
        isTrue,
      );
      await tester.ensureVisible(find.byKey(const Key('build_circuit_draft')));
      await tester.tap(find.byKey(const Key('build_circuit_draft')));
      await tester.pumpAndSettle();
      final circuitDraftReview = find.byKey(const Key('circuit_draft_review'));
      expect(circuitDraftReview, findsOneWidget);
      expect(
        find.descendant(
          of: circuitDraftReview,
          matching: find.text('Circuit: North circuit ($_north)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: circuitDraftReview,
          matching: find.text('Circuit: Coast circuit ($_coast)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: circuitDraftReview,
          matching: find.text('Synthetic Beach A'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: circuitDraftReview,
          matching: find.text('Synthetic Reef B'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: circuitDraftReview,
          matching: find.text('Synthetic Cove C'),
        ),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_circuit_draft')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('optimize_circuit_draft')),
      );
      await tester.dragFrom(const Offset(700, 540), const Offset(0, -260));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('optimize_circuit_draft')));
      await tester.pumpAndSettle();
      expect(find.text('Review circuit-based itinerary'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_system_draft')),
        140,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.text('Optimize circuit destinations with MO-GA'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('optimize_system_draft')));
      await tester.pumpAndSettle();
      expect(find.text('Qualified assessment: Feasible'), findsOneWidget);
      expect(calls, ['prepare:${PlanningMethod.circuitBased.name}']);
      await tester.scrollUntilVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        140,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.dragFrom(const Offset(700, 520), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('accept_system_optimized_itinerary')),
      );
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('accept_system_optimized_itinerary')),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('System-Generated page runs qualified CARS before shared MO-GA', (
    tester,
  ) async {
    _registerHiveCleanup(tester);
    final calls = <String>[];
    final provider = _PageCarsProvider(calls);
    final record = _destination();
    await tester.pumpWidget(
      MaterialApp(
        home: SystemGeneratedPlanningPage(
          trip: _trip(),
          provider: provider,
          profileService: _EmptyProfileService(),
          destinations: [record],
          qualifiedMogaWorkflow: _workflow(calls),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('generate_cars_recommendations')),
    );
    await tester.tap(find.byKey(const Key('generate_cars_recommendations')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cars_select_$_a')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('cars_select_$_a')));
    await tester.tap(find.byKey(const Key('cars_select_$_a')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('continue_cars_draft_review')),
    );
    await tester.tap(find.byKey(const Key('continue_cars_draft_review')));
    await tester.pumpAndSettle();
    expect(find.text('Review system-generated itinerary'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('optimize_system_draft')),
      140,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('optimize_system_draft')));
    await tester.pumpAndSettle();
    expect(find.text('Qualified assessment: Feasible'), findsOneWidget);
    expect(calls, [
      'cars:${PlanningMethod.systemGenerated.name}',
      'prepare:${PlanningMethod.systemGenerated.name}',
    ]);
    expect(find.textContaining('CARS run: page-cars-run'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('accept_system_optimized_itinerary')),
      140,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.byKey(const Key('accept_system_optimized_itinerary')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const Key('accept_system_optimized_itinerary')),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _ConnectedDshSetup {
  const _ConnectedDshSetup({required this.record, required this.workflow});

  final LocalAcceptedItineraryRecord record;
  final QualifiedMogaWorkflowService workflow;
}

Future<_ConnectedDshSetup> _createConnectedDshAcceptedRecord(
  WidgetTester tester,
  LocalItineraryDraftRepository store, {
  String itineraryId = 'connected-dsh-approval-itinerary',
}) async {
  final destination = _lifecycleDestination(
    id: _b,
    name: 'Synthetic DSH downstream stop',
    latitude: 7.2,
    longitude: 125.8,
  );
  final draft = ItineraryDraft(
    id: itineraryId,
    method: PlanningMethod.manualSelection,
    stage: DraftStage.itineraryReview,
    createdAt: _assessedAt,
    updatedAt: _assessedAt,
    trip: _trip(),
    stops: [
      DraftStop(
        destinationId: _b,
        destination: DestinationDisplaySnapshot.fromRecord(destination),
        selectionOrder: 0,
        assignedDay: 1,
        provenance: {const StopProvenance.manual()},
      ),
    ],
  );
  final workflow = _workflow(<String>[]);
  final result = await tester.runAsync(() => workflow.optimize(draft));
  if (result == null || result.feasibility != MogaFeasibility.feasible) {
    throw StateError('Synthetic connected DSH baseline must be Feasible.');
  }
  final accepted = ItineraryDraft(
    id: draft.id,
    method: draft.method,
    stage: draft.stage,
    createdAt: draft.createdAt,
    updatedAt: draft.updatedAt,
    trip: draft.trip,
    stops: draft.stops,
    optimizationResult: result,
  );
  await tester.runAsync(
    () => store.saveAcceptedItinerary(accepted, approvedAt: _assessedAt),
  );
  final record = store.readAcceptedItineraries().single;
  return _ConnectedDshSetup(record: record, workflow: workflow);
}

Future<void> _submitConnectedSevereDelay(
  WidgetTester tester, {
  String actualMinutes = '20',
}) async {
  final report = find.byKey(const Key('report_travel_delay'));
  await tester.ensureVisible(report);
  await tester.tap(report);
  for (var frame = 0; frame < 4; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.enterText(
    find.byKey(const Key('dsh_actual_elapsed_minutes')),
    actualMinutes,
  );
  await tester.enterText(
    find.byKey(const Key('dsh_remaining_travel_minutes')),
    '10',
  );
  final basis = find.byKey(const Key('dsh_remaining_basis_confirmed'));
  await tester.ensureVisible(basis);
  await tester.tap(basis);
  await tester.pump();
  final submit = find.byKey(const Key('submit_tourist_delay'));
  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _acknowledgeConnectedDshProposal(WidgetTester tester) async {
  final proposal = find.byKey(const Key('dsh_recovery_proposal_review'));
  final acknowledgements = find.descendant(
    of: proposal,
    matching: find.byType(CheckboxListTile),
  );
  for (
    var index = 0;
    index < tester.widgetList(acknowledgements).length;
    index++
  ) {
    final item = acknowledgements.at(index);
    await tester.ensureVisible(item);
    if (!tester.widget<CheckboxListTile>(item).value!) {
      await tester.tap(item);
      await tester.pump();
    }
  }
}

class _ConnectedDshPlanFactory implements DshRecoveryOptimizationPlanFactory {
  @override
  Future<DshRecoveryOptimizationPlan?> create({
    required DshAcceptedItineraryContext context,
    required List<DshRecoverySignal> signals,
    required Set<String> affectedStopIds,
    required Set<String> affectedSegmentIds,
    required Set<int> affectedDays,
  }) async => DshRecoveryOptimizationPlan(
    policyId: 'synthetic-connected-dsh-plan',
    sourceRevision: context.revision,
    optimizationDraft: context.record.draft,
    originEvidenceIdentity: 'synthetic-reviewed-origin',
    affectedStopIds: affectedStopIds,
    affectedSegmentIds: affectedSegmentIds,
    affectedDays: affectedDays,
    evidenceFingerprints: const ['synthetic-current-recovery-context'],
    evidenceProvenance: [
      DshEvidenceProvenance(
        source: 'synthetic controlled integration fixture',
        reference: 'connected-dsh:${context.itineraryId}',
        observedAt: signals.first.identity.observedAt ?? _assessedAt,
      ),
    ],
    scopeComplete: true,
  );
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<String> events;
  _RecordingNavigatorObserver(this.events);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    events.add('push:${route.settings.name}:${route.runtimeType}');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    events.add('pop:${route.settings.name}:${route.runtimeType}');
  }
}

class _PagePreparer implements QualifiedMogaAssessmentPreparer {
  final List<String> calls;
  _PagePreparer(this.calls);

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async {
    calls.add('prepare:${draft.method.name}');
    final id = draft.stops.single.destinationId;
    final date = draft.trip.startDate!;
    final origin = OptimizerRouteEndpoint(
      identity: 'trip-origin:${draft.id}',
      kind: OptimizerEndpointKind.tripOrigin,
      coordinates: TravelCoordinate(
        draft.trip.origin!.latitude,
        draft.trip.origin!.longitude,
      ),
    );
    final destination = OptimizerRouteEndpoint(
      identity: id,
      kind: OptimizerEndpointKind.destination,
      coordinates: TravelCoordinate(
        draft.stops.single.destination.latitude,
        draft.stops.single.destination.longitude,
      ),
      destinationUuid: id,
    );
    final key = DirectedRouteKey(
      origin.identity,
      id,
      itineraryDate: date,
      mode: PreferredTravelMode.car,
    );
    final matrix = PreparedRouteMatrix(
      entries: {
        key: PreparedRouteEvidence(
          key: key,
          from: origin,
          to: destination,
          status: PreparedRouteStatus.qualified,
          distanceKm: 1,
          durationMinutes: 10,
          providerIdentifier: 'synthetic-page-provider',
          providerEndpoint: Uri.parse('https://route.example/synthetic'),
          routingProfile: 'synthetic-car',
          mode: PreferredTravelMode.car,
          itineraryDate: date,
          assessedAt: _assessedAt,
          retrievedAt: _assessedAt,
          qualificationPolicyId: 'synthetic-test-policy',
          source: 'synthetic integration evidence',
          reason: 'Test-only qualified route.',
        ),
      },
      assessmentContextId: 'page:${draft.id}',
      assessedAt: _assessedAt,
    );
    final input = PreparedMogaOptimizationInput.fromDraft(
      draft: draft,
      routeMatrix: matrix,
      destinationEndpoints: {id: destination},
      mandatoryCostEvidence: {
        id: CarsBudgetVisitEvidenceInput(
          trip: draft.trip,
          perPersonBudget: null,
          currency: 'PHP',
          sourceReference: 'synthetic page cost fixture',
          retrievedAt: _assessedAt,
          freshUntil: _assessedAt.add(const Duration(days: 30)),
          costs: [
            BudgetCostItem(
              id: 'synthetic-cost:$id',
              component: BudgetCostComponent.entrance,
              amount: 10,
              currency: 'PHP',
              pricingUnit: BudgetPricingUnit.perGroup,
              verification: BudgetPriceVerification.verified,
              source: 'synthetic page cost fixture',
              retrievedAt: _assessedAt,
              freshUntil: _assessedAt.add(const Duration(days: 30)),
              mandatory: true,
            ),
          ],
          coverage: {
            for (final component in BudgetCostComponent.values)
              component: BudgetComponentCoverage(
                disposition: component == BudgetCostComponent.entrance
                    ? BudgetComponentDisposition.complete
                    : BudgetComponentDisposition.notRequired,
                verified: true,
                source: 'synthetic page cost coverage',
                retrievedAt: _assessedAt,
                freshUntil: _assessedAt.add(const Duration(days: 30)),
              ),
          },
          verifiedFreeEvidence: false,
          destinationIdentifier: id,
        ),
      },
      visitDurationEvidence: {
        id: CarsCandidateVisitDurationEvidence(
          candidateDestinationIdentifier: id,
          duration: 10,
          durationUnit: CarsTimeDurationUnit.minutes,
          sourceReference: 'synthetic visit duration',
          availability: CarsTimeEvidenceAvailability.available,
          qualification: CarsTimeEvidenceQualification.verified,
          evidenceAt: _assessedAt,
          retrievedAt: _assessedAt,
          validUntil: _assessedAt.add(const Duration(days: 30)),
        ),
      },
    );
    return PreparedQualifiedMogaAssessment(
      input: input,
      scheduleInputs: QualifiedMogaScheduleInputs(
        assessedAt: _assessedAt,
        dailyCapacityMinutes: {1: draft.trip.availableHoursPerDay * 60},
        dailyStartMinute: {
          if (draft.trip.dailyStartMinute != null)
            1: draft.trip.dailyStartMinute!.toDouble(),
        },
        operatingHours: {
          1: {
            id: QualifiedOperatingHoursEvidence(
              destinationId: id,
              dayNumber: 1,
              itineraryDate: date,
              status: OperatingHoursEvidenceStatus.qualified,
              intervals: const [
                QualifiedOperatingInterval(
                  opensAtMinute: 0,
                  closesAtMinute: 1440,
                ),
              ],
              source: 'synthetic operating hours',
              retrievedAt: _assessedAt,
              freshUntil: _assessedAt.add(const Duration(days: 30)),
            ),
          },
        },
        destinationEligibility: {id: true},
      ),
    );
  }
}

/// Synthetic, deterministic evidence provider used only by actual page tests.
/// All route evidence is prepared before MO-GA; candidate evaluation cannot
/// request additional routes.
class _ManualScenarioPreparer implements QualifiedMogaAssessmentPreparer {
  final List<String> calls;
  final Map<String, double> visitMinutes;
  final Map<String, double> destinationCosts;
  final Map<String, double> arrangementCosts;
  final Map<(int, String, String), (double, double)> routeSpecs;
  final List<CompletedStopExecutionSnapshot> completedStops;
  final Duration routeFreshness;
  final List<String> routeRequests = [];
  final List<DirectedRouteKey> qualifiedRouteKeys = [];
  Set<String> preparedDestinationIds = const {};

  _ManualScenarioPreparer({
    required this.calls,
    required this.visitMinutes,
    required this.destinationCosts,
    required this.routeSpecs,
    this.arrangementCosts = const {},
    this.completedStops = const [],
    this.routeFreshness = const Duration(days: 30),
  });

  @override
  Future<PreparedQualifiedMogaAssessment> prepare(ItineraryDraft draft) async {
    calls.add('prepare:${draft.method.name}');
    final date = draft.trip.startDate!;
    final origin = OptimizerRouteEndpoint(
      identity: 'trip-origin:${draft.id}',
      kind: OptimizerEndpointKind.tripOrigin,
      coordinates: TravelCoordinate(
        draft.trip.origin!.latitude,
        draft.trip.origin!.longitude,
      ),
    );
    final endpointsByLabel = <String, OptimizerRouteEndpoint>{'O': origin};
    final destinationEndpoints = <String, OptimizerRouteEndpoint>{};
    final destinationLabelById = <String, String>{};
    for (final stop in draft.stops.where((item) => item.isIncluded)) {
      final label = _destinationLabel(stop.destination.name);
      final endpoint = OptimizerRouteEndpoint(
        identity: stop.destinationId,
        kind: OptimizerEndpointKind.destination,
        coordinates: TravelCoordinate(
          stop.destination.latitude,
          stop.destination.longitude,
        ),
        destinationUuid: stop.destinationId,
      );
      destinationEndpoints[stop.destinationId] = endpoint;
      destinationLabelById[stop.destinationId] = label;
      endpointsByLabel[label] = endpoint;
    }
    for (final completed in draft.completedStops) {
      final stop = draft.stops.firstWhere(
        (item) => item.destinationId == completed.destinationId,
      );
      final label = _destinationLabel(stop.destination.name);
      final endpoint = OptimizerRouteEndpoint(
        identity: stop.destinationId,
        kind: OptimizerEndpointKind.destination,
        coordinates: TravelCoordinate(
          stop.destination.latitude,
          stop.destination.longitude,
        ),
        destinationUuid: stop.destinationId,
      );
      destinationEndpoints[completed.destinationId] = endpoint;
      destinationLabelById[completed.destinationId] = label;
      endpointsByLabel[label] = endpoint;
    }
    preparedDestinationIds = destinationEndpoints.keys.toSet();

    final commitmentEndpoints = <OptimizerRouteEndpoint>[];
    final reservationLabelById = <String, String>{};
    for (final reservation in draft.preBookedReservations) {
      final label = _reservationLabel(reservation.nameSnapshot);
      if (reservation.latitude == null || reservation.longitude == null) {
        throw StateError('Synthetic reservation $label must have coordinates.');
      }
      final endpoint = OptimizerRouteEndpoint(
        identity: 'prebooked:${reservation.id}',
        kind: OptimizerEndpointKind.commitment,
        coordinates: TravelCoordinate(
          reservation.latitude!,
          reservation.longitude!,
        ),
      );
      commitmentEndpoints.add(endpoint);
      reservationLabelById[reservation.id] = label;
      endpointsByLabel[label] = endpoint;
    }

    final routeEntries = <DirectedRouteKey, PreparedRouteEvidence>{};
    routeRequests.clear();
    qualifiedRouteKeys.clear();
    for (final entry in routeSpecs.entries) {
      final (dayNumber, fromLabel, toLabel) = entry.key;
      final from = endpointsByLabel[fromLabel];
      final to = endpointsByLabel[toLabel];
      if (from == null || to == null) {
        throw StateError('Route endpoint $fromLabel->$toLabel is unavailable.');
      }
      final routeDate = date.add(Duration(days: dayNumber - 1));
      final key = DirectedRouteKey(
        from.identity,
        to.identity,
        itineraryDate: routeDate,
        mode: PreferredTravelMode.car,
      );
      final (distanceKm, durationMinutes) = entry.value;
      routeEntries[key] = PreparedRouteEvidence(
        key: key,
        from: from,
        to: to,
        status: PreparedRouteStatus.qualified,
        distanceKm: distanceKm,
        durationMinutes: durationMinutes,
        providerIdentifier: 'synthetic-page-route-provider',
        providerEndpoint: Uri.parse('https://route.example/synthetic'),
        routingProfile: 'synthetic-car',
        mode: PreferredTravelMode.car,
        itineraryDate: routeDate,
        assessedAt: _assessedAt,
        retrievedAt: _assessedAt,
        qualificationPolicyId: 'synthetic-page-route-policy',
        source: 'synthetic integration fixture',
        reason: 'Qualified synthetic directed route used only by this test.',
        sourceEstimate: TravelRouteEstimate(
          mode: PreferredTravelMode.car,
          routeDistanceKm: distanceKm,
          durationMinutes: durationMinutes,
          source: 'explicit synthetic directed route fixture',
          retrievedAt: _assessedAt,
          freshUntil: _assessedAt.add(routeFreshness),
          providerIdentifier: 'synthetic-page-route-provider',
          endpoint: Uri.parse('https://route.example/synthetic'),
          routingProfile: 'synthetic-car',
          itineraryDate: routeDate,
          requestedFrom: from.coordinates,
          requestedTo: to.coordinates,
        ),
      );
      routeRequests.add('$fromLabel->$toLabel');
      qualifiedRouteKeys.add(key);
    }
    final matrix = PreparedRouteMatrix(
      entries: routeEntries,
      assessmentContextId: 'page-scenario:${draft.id}',
      assessedAt: _assessedAt,
    );
    final suppliedDailyOrigins = <int, OptimizerRouteEndpoint>{};
    final accommodationOriginReservationIdByDay = <int, String>{};
    for (final reservation in draft.preBookedReservations.where(
      (item) => item.type == PreBookedReservationType.accommodation,
    )) {
      final stay = reservation.accommodationStay!;
      final endpoint = endpointsByLabel[reservationLabelById[reservation.id]]!;
      for (var day = 1; day <= draft.trip.durationDays; day++) {
        final itineraryDate = date.add(Duration(days: day - 1));
        final localDate = DateTime.utc(
          itineraryDate.year,
          itineraryDate.month,
          itineraryDate.day,
        );
        final checkIn = DateTime.utc(
          stay.checkInDate.year,
          stay.checkInDate.month,
          stay.checkInDate.day,
        );
        final checkOut = DateTime.utc(
          stay.checkOutDate.year,
          stay.checkOutDate.month,
          stay.checkOutDate.day,
        );
        if (localDate.isAfter(checkIn) && !localDate.isAfter(checkOut)) {
          suppliedDailyOrigins[day] = endpoint;
          if (stay.checkOutTime != null && localDate == checkOut) {
            accommodationOriginReservationIdByDay[day] = reservation.id;
          }
        }
      }
    }

    final visitEvidence = <String, CarsCandidateVisitDurationEvidence>{};
    for (final entry in visitMinutes.entries) {
      final destinationId = entry.key;
      if (!destinationEndpoints.containsKey(destinationId)) continue;
      visitEvidence[destinationId] = CarsCandidateVisitDurationEvidence(
        candidateDestinationIdentifier: destinationId,
        duration: entry.value,
        durationUnit: CarsTimeDurationUnit.minutes,
        sourceReference: 'synthetic verified visit-duration fixture',
        availability: CarsTimeEvidenceAvailability.available,
        qualification: CarsTimeEvidenceQualification.verified,
        evidenceAt: _assessedAt,
        retrievedAt: _assessedAt,
        validUntil: _assessedAt.add(const Duration(days: 30)),
      );
    }

    CarsBudgetVisitEvidenceInput costEvidence(
      String identity,
      double amount,
      BudgetCostComponent component,
    ) => CarsBudgetVisitEvidenceInput(
      trip: draft.trip,
      perPersonBudget: null,
      currency: 'PHP',
      sourceReference: 'synthetic complete total-group cost fixture',
      retrievedAt: _assessedAt,
      freshUntil: _assessedAt.add(const Duration(days: 30)),
      costs: [
        BudgetCostItem(
          id: 'synthetic-cost:$identity',
          component: component,
          amount: amount,
          currency: 'PHP',
          pricingUnit: BudgetPricingUnit.perGroup,
          verification: BudgetPriceVerification.verified,
          source: 'synthetic page integration cost fixture',
          retrievedAt: _assessedAt,
          freshUntil: _assessedAt.add(routeFreshness),
          mandatory: true,
        ),
      ],
      coverage: {
        for (final value in BudgetCostComponent.values)
          value: BudgetComponentCoverage(
            disposition: value == component
                ? BudgetComponentDisposition.complete
                : BudgetComponentDisposition.notRequired,
            verified: true,
            source: 'synthetic complete cost-coverage fixture',
            retrievedAt: _assessedAt,
            freshUntil: _assessedAt.add(const Duration(days: 30)),
          ),
      },
      verifiedFreeEvidence: false,
      destinationIdentifier: identity,
    );

    final mandatoryCosts = <String, CarsBudgetVisitEvidenceInput>{};
    for (final entry in destinationCosts.entries) {
      if (destinationEndpoints.containsKey(entry.key)) {
        mandatoryCosts[entry.key] = costEvidence(
          entry.key,
          entry.value,
          BudgetCostComponent.entrance,
        );
      }
    }
    final arrangementCosts = <String, CarsBudgetVisitEvidenceInput>{};
    for (final reservation in draft.preBookedReservations) {
      final amount = arrangementCostsByName(reservation.nameSnapshot);
      if (amount == null) continue;
      arrangementCosts[reservation.id] = costEvidence(
        reservation.id,
        amount,
        reservation.type == PreBookedReservationType.accommodation
            ? BudgetCostComponent.accommodation
            : BudgetCostComponent.activity,
      );
    }

    final input = PreparedMogaOptimizationInput.fromDraft(
      draft: draft,
      routeMatrix: matrix,
      destinationEndpoints: destinationEndpoints,
      suppliedDailyOrigins: suppliedDailyOrigins,
      commitmentEndpoints: commitmentEndpoints,
      visitDurationEvidence: visitEvidence,
      mandatoryCostEvidence: mandatoryCosts,
      mandatoryArrangementCostEvidence: arrangementCosts,
    );
    final operatingHours =
        <int, Map<String, QualifiedOperatingHoursEvidence>>{};
    for (final assignedDay in input.assignedDays) {
      operatingHours[assignedDay.dayNumber] = {
        for (final id in assignedDay.destinationIds)
          id: QualifiedOperatingHoursEvidence(
            destinationId: id,
            dayNumber: assignedDay.dayNumber,
            itineraryDate: assignedDay.itineraryDate!,
            status: OperatingHoursEvidenceStatus.qualified,
            intervals: const [
              QualifiedOperatingInterval(
                opensAtMinute: 0,
                closesAtMinute: 1440,
              ),
            ],
            source: 'synthetic qualified operating-hours fixture',
            retrievedAt: _assessedAt,
            freshUntil: _assessedAt.add(const Duration(days: 30)),
          ),
      };
    }
    final scheduleInputs = QualifiedMogaScheduleInputs(
      assessedAt: _assessedAt,
      dailyCapacityMinutes: {
        for (var day = 1; day <= draft.trip.durationDays; day++)
          day: draft.trip.availableHoursPerDay * 60,
      },
      dailyStartMinute: {
        if (draft.trip.dailyStartMinute case final minute?)
          for (var day = 1; day <= draft.trip.durationDays; day++)
            day: minute.toDouble(),
      },
      operatingHours: operatingHours,
      destinationEligibility: {
        for (final id in destinationEndpoints.keys) id: true,
      },
    );

    if (draft.preBookedReservations.isEmpty && completedStops.isEmpty) {
      return PreparedQualifiedMogaAssessment(
        input: input,
        scheduleInputs: scheduleInputs,
      );
    }
    final placements = <ProtectedCommitmentPlacement>[];
    final events = <ProtectedAccommodationEvent>[];
    final continuity = <QualifiedSameLocationOvernightContinuity>[];
    for (final reservation in draft.preBookedReservations) {
      final endpointIdentity =
          endpointsByLabel[reservationLabelById[reservation.id]]!.identity;
      final appointment = reservation.effectiveReportedTiming.appointmentTime;
      final day = appointment == null
          ? null
          : DateTime.utc(
                      appointment.startsAt.add(const Duration(hours: 8)).year,
                      appointment.startsAt.add(const Duration(hours: 8)).month,
                      appointment.startsAt.add(const Duration(hours: 8)).day,
                    )
                    .difference(DateTime.utc(date.year, date.month, date.day))
                    .inDays +
                1;
      placements.add(
        ProtectedCommitmentPlacement(
          reservation: reservation,
          endpointIdentity: endpointIdentity,
          dayNumber: day ?? 1,
        ),
      );
      final stay = reservation.accommodationStay;
      if (stay == null) continue;
      final checkInDay =
          DateTime.utc(
            stay.checkInDate.year,
            stay.checkInDate.month,
            stay.checkInDate.day,
          ).difference(DateTime.utc(date.year, date.month, date.day)).inDays +
          1;
      final checkOutDay =
          DateTime.utc(
            stay.checkOutDate.year,
            stay.checkOutDate.month,
            stay.checkOutDate.day,
          ).difference(DateTime.utc(date.year, date.month, date.day)).inDays +
          1;
      if (stay.checkInTime != null) {
        events.add(
          ProtectedAccommodationEvent(
            eventId: 'check-in:${reservation.id}',
            reservationId: reservation.id,
            dayNumber: checkInDay,
            kind: AccommodationPhysicalEventKind.checkIn,
            endpointIdentity: endpointIdentity,
            semantics: AccommodationClockSemantics.earliestAllowed,
            boundaryMinute: _minuteOfDay(stay.checkInTime!),
            serviceMinutes: 10,
            source: 'synthetic qualified check-in service policy',
            retrievedAt: _assessedAt,
            freshUntil: _assessedAt.add(const Duration(days: 30)),
          ),
        );
      }
      if (stay.checkOutTime != null) {
        events.add(
          ProtectedAccommodationEvent(
            eventId: 'check-out:${reservation.id}',
            reservationId: reservation.id,
            dayNumber: checkOutDay,
            kind: AccommodationPhysicalEventKind.checkOut,
            endpointIdentity: endpointIdentity,
            semantics: AccommodationClockSemantics.latestRequired,
            boundaryMinute: _minuteOfDay(stay.checkOutTime!),
            serviceMinutes: 10,
            source: 'synthetic qualified check-out service policy',
            retrievedAt: _assessedAt,
            freshUntil: _assessedAt.add(const Duration(days: 30)),
          ),
        );
      }
      for (var dayNumber = checkInDay; dayNumber < checkOutDay; dayNumber++) {
        if (dayNumber < 1 || dayNumber >= draft.trip.durationDays) continue;
        continuity.add(
          QualifiedSameLocationOvernightContinuity(
            relationshipId: 'overnight:${reservation.id}:$dayNumber',
            dayNumber: dayNumber,
            endpointIdentity: endpointIdentity,
            source: 'synthetic explicitly established same-location stay',
            retrievedAt: _assessedAt,
            freshUntil: _assessedAt.add(const Duration(days: 30)),
          ),
        );
      }
    }
    return PreparedQualifiedMogaAssessment(
      input: input,
      scheduleInputs: scheduleInputs,
      reservationContext: ReservationAwareMogaContext(
        commitments: placements,
        completedStops: completedStops,
        accommodationOriginReservationIdByDay:
            accommodationOriginReservationIdByDay,
        accommodationEvents: events,
        sameLocationOvernightContinuities: continuity,
      ),
    );
  }

  double? arrangementCostsByName(String name) => arrangementCosts[name];
}

String _destinationLabel(String name) {
  if (name.contains('Destination X')) return 'X';
  if (name.contains('Destination Y')) return 'Y';
  if (name.contains('Beach A')) return 'A';
  if (name.contains('Destination B') || name.contains('Reef B')) return 'B';
  if (name.contains('Destination C') || name.contains('Cove C')) return 'C';
  throw StateError('No synthetic route label for destination $name.');
}

String _reservationLabel(String name) {
  if (name == 'Activity R') return 'R';
  if (name == 'Activity Q') return 'Q';
  if (name == 'Accommodation H') return 'H';
  throw StateError('No synthetic route label for arrangement $name.');
}

double _minuteOfDay(String value) {
  final pieces = value.split(':').map(int.parse).toList();
  return (pieces[0] * 60 + pieces[1]).toDouble();
}

class _PageRouteFreshnessPolicy
    implements CarsRouteFreshnessQualificationPolicy {
  const _PageRouteFreshnessPolicy();

  @override
  String get policyId => 'synthetic-page-route-policy';

  @override
  bool qualifies(TravelRouteEstimate estimate, DateTime assessedAt) =>
      estimate.freshUntil?.isBefore(assessedAt) != true;
}

class _PageExtensionRouteProvider implements TravelRoutingProvider {
  bool failFirstContext;
  final TravelRouteResultStatus resultStatus;
  final bool delayFirstRequest;
  final List<TravelRouteRequest> requests = [];
  final Completer<void> firstRequestStarted = Completer<void>();
  final Completer<TravelRouteResult> _firstRequestResult =
      Completer<TravelRouteResult>();

  _PageExtensionRouteProvider({
    this.failFirstContext = false,
    this.resultStatus = TravelRouteResultStatus.available,
    this.delayFirstRequest = false,
  });

  void releaseFirstRequest() {
    if (requests.isEmpty || _firstRequestResult.isCompleted) return;
    _firstRequestResult.complete(resultFor(requests.first));
  }

  @override
  bool supports(PreferredTravelMode mode) => mode == PreferredTravelMode.car;

  @override
  Future<TravelRouteResult> estimateRoute(TravelRouteRequest request) async {
    requests.add(request);
    if (delayFirstRequest && requests.length == 1) {
      firstRequestStarted.complete();
      return _firstRequestResult.future;
    }
    return resultFor(request);
  }

  TravelRouteResult resultFor(TravelRouteRequest request) {
    final now = _assessedAt.add(const Duration(hours: 2));
    const endpoint = 'https://route.example/synthetic';
    const provider = 'synthetic-page-route-provider';
    const profile = 'synthetic-car';
    if (resultStatus != TravelRouteResultStatus.available) {
      return TravelRouteResult(
        status: resultStatus,
        message: 'Synthetic route evidence unavailable for this test.',
        request: request,
        providerIdentifier: provider,
        endpoint: Uri.parse(endpoint),
        routingProfile: profile,
      );
    }
    return TravelRouteResult(
      status: TravelRouteResultStatus.available,
      request: request,
      providerIdentifier: provider,
      endpoint: Uri.parse(endpoint),
      routingProfile: profile,
      estimate: TravelRouteEstimate(
        mode: request.mode,
        routeDistanceKm: 2,
        durationMinutes: 10,
        source: 'explicit synthetic extension-route fixture',
        retrievedAt: now,
        freshUntil: now.add(const Duration(days: 1)),
        providerIdentifier: provider,
        endpoint: Uri.parse(endpoint),
        routingProfile: profile,
        candidateDestinationIdentifier: request.candidateDestinationIdentifier,
        itineraryDate: request.itineraryDate,
        requestedFrom: request.from,
        requestedTo: request.to,
      ),
    );
  }
}

class _MutableTouristAccountLifecycle {
  String? accountId;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  _MutableTouristAccountLifecycle(this.accountId);

  late final TouristAccountLifecycle lifecycle = TouristAccountLifecycle(
    readAccountId: () => accountId,
    changes: _changes.stream,
  );

  void switchTo(String? nextAccountId) {
    accountId = nextAccountId;
    _changes.add(null);
  }

  Future<void> close() => _changes.close();
}

/// Controlled widget-test repository for lifecycle and account-switch tests.
/// Real Hive serialization, authorization and reopen behavior stay in the
/// dedicated LocalItineraryDraftStore tests and connected restoration flow.
class _MemoryLocalItineraryRepository implements LocalItineraryDraftRepository {
  @override
  final String? ownerId;
  final String? Function()? activeOwnerId;
  final Map<String, ItineraryDraft> _drafts = {};
  final Map<String, LocalAcceptedItineraryRecord> _acceptedByRevision = {};
  final Map<String, DshLocalNotification> _dshNotifications = {};

  _MemoryLocalItineraryRepository({required this.ownerId, this.activeOwnerId});

  bool get _isActive => activeOwnerId == null || activeOwnerId!() == ownerId;

  void _requireActiveOwner() {
    if (!_isActive) {
      throw StateError('The active tourist account changed before this write.');
    }
  }

  @override
  Future<DraftPersistenceStatus> saveDraft(
    ItineraryDraft draft, {
    DateTime? savedAt,
  }) async {
    _requireActiveOwner();
    _drafts[draft.id] = draft;
    return DraftPersistenceStatus.savedLocally;
  }

  @override
  ItineraryDraft? readDraft(String draftId) =>
      _isActive ? _drafts[draftId] : null;

  @override
  Future<void> saveAcceptedItinerary(
    ItineraryDraft accepted, {
    DateTime? approvedAt,
    String? expectedCurrentRevision,
  }) async {
    _requireActiveOwner();
    if (expectedCurrentRevision != null) {
      final current = readAcceptedItineraries()
          .where((record) => record.draft.id == accepted.id)
          .firstOrNull;
      if (current == null || current.revision != expectedCurrentRevision) {
        throw StateError('Accepted itinerary revision is stale.');
      }
    }
    final result = accepted.optimizationResult;
    if (result is! QualifiedMogaOptimizationResult) {
      throw StateError('A qualified result is required for acceptance.');
    }
    final record = LocalAcceptedItineraryRecord(
      draft: accepted,
      acceptedAt: (approvedAt ?? DateTime.now()).toUtc(),
      revision: accepted.updatedAt.toUtc().toIso8601String(),
      qualifiedResult: Map<String, dynamic>.unmodifiable({
        'feasibility': result.feasibility.name,
        'selectedCandidate':
            result.selectedFeasibleCandidate?.destinationIdsByDay,
      }),
    );
    _acceptedByRevision['${accepted.id}:${record.revision}'] = record;
  }

  @override
  List<LocalAcceptedItineraryRecord> readAcceptedItineraries() {
    if (!_isActive) return const [];
    final records = _acceptedByRevision.values.toList()
      ..sort((a, b) => b.acceptedAt.compareTo(a.acceptedAt));
    return List.unmodifiable(records);
  }

  @override
  LocalAcceptedItineraryRecord? readAcceptedItinerary(String recordId) {
    if (!_isActive) return null;
    return readAcceptedItineraries()
        .where((record) => record.id == recordId)
        .firstOrNull;
  }

  @override
  Future<DshLocalNotification> saveDshNotification(
    DshLocalNotification notification,
  ) async {
    _requireActiveOwner();
    if (notification.accountId != ownerId) {
      throw StateError('Notification belongs to another account.');
    }
    final previous = _dshNotifications[notification.id];
    final saved = previous?.isRead == true && notification.readAt == null
        ? notification.copyWith(readAt: previous!.readAt)
        : notification;
    _dshNotifications[notification.id] = saved;
    return saved;
  }

  @override
  List<DshLocalNotification> readDshNotifications() => _isActive
      ? List.unmodifiable(
          _dshNotifications.values.toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
        )
      : const [];

  @override
  Future<DshLocalNotification> markDshNotificationRead(
    String notificationId,
  ) async {
    _requireActiveOwner();
    final notification = _dshNotifications[notificationId];
    if (notification == null || notification.accountId != ownerId) {
      throw StateError('Notification is unavailable for the active account.');
    }
    final read = notification.copyWith(readAt: DateTime.now().toUtc());
    _dshNotifications[notificationId] = read;
    return read;
  }

  @override
  Future<LocalAcceptedItineraryRecord> recordDshRecoveryDecision({
    required String acceptedRecordId,
    required String expectedCurrentRevision,
    required String proposalId,
    required Map<String, Object?> decision,
    required DateTime decidedAt,
    ItineraryDraft? approvedDraft,
  }) async {
    _requireActiveOwner();
    final current = readAcceptedItinerary(acceptedRecordId);
    if (current == null || current.revision != expectedCurrentRevision) {
      throw StateError('Accepted itinerary revision is stale.');
    }
    if (current.recoveryHistory.any(
      (event) => event['proposalId'] == proposalId,
    )) {
      return current;
    }
    final history = [...current.recoveryHistory, decision];
    if (decision['status'] == 'approved') {
      if (approvedDraft == null) throw StateError('Approved draft required.');
      final result =
          approvedDraft.optimizationResult as QualifiedMogaOptimizationResult;
      final record = LocalAcceptedItineraryRecord(
        draft: approvedDraft,
        acceptedAt: decidedAt.toUtc(),
        revision: approvedDraft.updatedAt.toUtc().toIso8601String(),
        qualifiedResult: {
          'feasibility': result.feasibility.name,
          'selectedCandidate':
              result.selectedFeasibleCandidate?.destinationIdsByDay,
        },
        recoveryHistory: history,
      );
      _acceptedByRevision[record.id] = record;
      return record;
    }
    final record = LocalAcceptedItineraryRecord(
      draft: current.draft,
      acceptedAt: current.acceptedAt,
      revision: current.revision,
      qualifiedResult: current.qualifiedResult,
      recoveryHistory: history,
    );
    _acceptedByRevision[record.id] = record;
    return record;
  }

  @override
  Future<LocalAcceptedItineraryRecord> recordAcceptedStopCompletion({
    required String acceptedRecordId,
    required String destinationId,
    required int assignedDay,
    required DateTime actualStartedAt,
    required DateTime actualCompletedAt,
    DateTime? recordedAt,
  }) async {
    _requireActiveOwner();
    final record = readAcceptedItinerary(acceptedRecordId);
    if (record == null) throw StateError('Accepted itinerary is unavailable.');
    final completedDraft = record.draft.recordCompletedStop(
      destinationId: destinationId,
      assignedDay: assignedDay,
      actualStartedAt: actualStartedAt,
      actualCompletedAt: actualCompletedAt,
      sourceReference: 'tourist-reported completion',
      recordedAt: recordedAt,
    );
    final updated = LocalAcceptedItineraryRecord(
      draft: completedDraft,
      acceptedAt: record.acceptedAt,
      revision: record.revision,
      qualifiedResult: record.qualifiedResult,
      recoveryHistory: record.recoveryHistory,
    );
    _acceptedByRevision['${completedDraft.id}:${record.revision}'] = updated;
    return updated;
  }
}

/// Keeps widget-run notification writes in memory while accepted itinerary
/// decisions continue through the real local Hive repository. Hive persistence
/// and reopen behavior are covered by LocalItineraryDraftStore tests.
class _MemoryNotificationOverlayRepository
    implements LocalItineraryDraftRepository {
  _MemoryNotificationOverlayRepository(this.delegate);

  final LocalItineraryDraftRepository delegate;
  final Map<String, DshLocalNotification> _notifications = {};

  @override
  String? get ownerId => delegate.ownerId;

  @override
  Future<DraftPersistenceStatus> saveDraft(
    ItineraryDraft draft, {
    DateTime? savedAt,
  }) => delegate.saveDraft(draft, savedAt: savedAt);

  @override
  ItineraryDraft? readDraft(String draftId) => delegate.readDraft(draftId);

  @override
  Future<void> saveAcceptedItinerary(
    ItineraryDraft accepted, {
    DateTime? approvedAt,
    String? expectedCurrentRevision,
  }) => delegate.saveAcceptedItinerary(
    accepted,
    approvedAt: approvedAt,
    expectedCurrentRevision: expectedCurrentRevision,
  );

  @override
  List<LocalAcceptedItineraryRecord> readAcceptedItineraries() =>
      delegate.readAcceptedItineraries();

  @override
  LocalAcceptedItineraryRecord? readAcceptedItinerary(String recordId) =>
      delegate.readAcceptedItinerary(recordId);

  @override
  Future<LocalAcceptedItineraryRecord> recordDshRecoveryDecision({
    required String acceptedRecordId,
    required String expectedCurrentRevision,
    required String proposalId,
    required Map<String, Object?> decision,
    required DateTime decidedAt,
    ItineraryDraft? approvedDraft,
  }) => delegate.recordDshRecoveryDecision(
    acceptedRecordId: acceptedRecordId,
    expectedCurrentRevision: expectedCurrentRevision,
    proposalId: proposalId,
    decision: decision,
    decidedAt: decidedAt,
    approvedDraft: approvedDraft,
  );

  @override
  Future<LocalAcceptedItineraryRecord> recordAcceptedStopCompletion({
    required String acceptedRecordId,
    required String destinationId,
    required int assignedDay,
    required DateTime actualStartedAt,
    required DateTime actualCompletedAt,
    DateTime? recordedAt,
  }) => delegate.recordAcceptedStopCompletion(
    acceptedRecordId: acceptedRecordId,
    destinationId: destinationId,
    assignedDay: assignedDay,
    actualStartedAt: actualStartedAt,
    actualCompletedAt: actualCompletedAt,
    recordedAt: recordedAt,
  );

  @override
  Future<DshLocalNotification> saveDshNotification(
    DshLocalNotification notification,
  ) async {
    if (notification.accountId != ownerId) {
      throw StateError('Notification belongs to another account.');
    }
    final prior = _notifications[notification.id];
    final saved = prior?.isRead == true && notification.readAt == null
        ? notification.copyWith(readAt: prior!.readAt)
        : notification;
    _notifications[notification.id] = saved;
    return saved;
  }

  @override
  List<DshLocalNotification> readDshNotifications() => List.unmodifiable(
    _notifications.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );

  @override
  Future<DshLocalNotification> markDshNotificationRead(
    String notificationId,
  ) async {
    final prior = _notifications[notificationId];
    if (prior == null) throw StateError('Notification is unavailable.');
    final read = prior.copyWith(readAt: DateTime.now().toUtc());
    _notifications[notificationId] = read;
    return read;
  }
}

class _ConnectedEmptyFavoritesRepository implements TouristFavoritesRepository {
  @override
  String? get authenticatedUserId => 'restoration-tourist';

  @override
  Future<List<TouristFavorite>> fetchCurrentUserFavorites() async => const [];

  @override
  Future<void> add(DestinationRecord destination) async {}

  @override
  Future<void> remove(String destinationId) async {}
}

class _RecordingOptimizer extends QualifiedMogaOptimizer {
  int invocations = 0;
  QualifiedMogaOptimizationResult? lastResult;

  _RecordingOptimizer({
    required super.populationSize,
    required super.generations,
    required super.randomSeed,
  });

  @override
  QualifiedMogaOptimizationResult optimize({
    required PreparedMogaOptimizationInput input,
    required QualifiedMogaScheduleInputs scheduleInputs,
    ReservationAwareMogaContext? reservationContext,
  }) {
    invocations++;
    return lastResult = super.optimize(
      input: input,
      scheduleInputs: scheduleInputs,
      reservationContext: reservationContext,
    );
  }
}

class _PageCarsProvider implements CarsRecommendationProvider {
  final List<String> calls;
  _PageCarsProvider(this.calls);

  @override
  Future<CarsRecommendationPackage> recommend(TripConfiguration trip) async {
    calls.add('cars:${PlanningMethod.systemGenerated.name}');
    const scores = <CarsCriterion, double>{
      CarsCriterion.interestActivityMatch: .7,
      CarsCriterion.publicDestinationRating: .8,
      CarsCriterion.weatherSuitability: .6,
      CarsCriterion.budgetCompatibility: .5,
      CarsCriterion.travelDistanceSuitability: .75,
      CarsCriterion.availableTravelTimeCompatibility: .65,
    };
    final result = CarsCandidateResult(
      destinationId: _a,
      destinationName: 'Synthetic Beach A',
      outcome: CarsCandidateOutcome.ranked,
      recommendationScore: .67,
      criterionScores: scores,
      weightedContributions: const {
        CarsCriterion.interestActivityMatch: .10836,
        CarsCriterion.publicDestinationRating: .13744,
        CarsCriterion.weatherSuitability: .1017,
        CarsCriterion.budgetCompatibility: .08925,
        CarsCriterion.travelDistanceSuitability: .122025,
        CarsCriterion.availableTravelTimeCompatibility: .105755,
      },
      eligibility: CarsEligibilityResult(isEligible: true, reasons: const []),
      missingCriteria: const [],
      explanation: 'All six synthetic criterion results supplied.',
    );
    return CarsRecommendationPackage(
      ranking: CarsRankingResult(ranked: [result], excluded: const []),
      destinations: [_destination()],
      runReference: const CarsRunReference('page-cars-run'),
    );
  }
}

class _EmptyProfileService implements TouristPlanningProfileService {
  @override
  Future<TouristPlanningProfileSnapshot> fetchCurrent() =>
      Future.error(const AuthException('No test profile'));

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

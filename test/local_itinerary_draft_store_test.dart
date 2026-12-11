import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:samal_nav/algorithms/manual_selection_workflow.dart';
import 'package:samal_nav/algorithms/qualified_moga_optimizer.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/draft_persistence_status.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/services/local_itinerary_draft_store.dart';

const _idA = '11111111-1111-4111-8111-111111111111';
const _idB = '22222222-2222-4222-8222-222222222222';
const _idC = '33333333-3333-4333-8333-333333333333';

void main() {
  late Directory hiveDirectory;
  late Box<String> draftBox;
  late LocalItineraryDraftStore store;

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp(
      'samal-local-itinerary-drafts-',
    );
    Hive.init(hiveDirectory.path);
  });

  setUp(() async {
    draftBox = await Hive.openBox<String>(LocalItineraryDraftStore.boxName);
    await draftBox.clear();
    store = LocalItineraryDraftStore(box: draftBox, ownerId: 'test-tourist');
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test(
    'persists and reopens editable draft details after the box is reopened',
    () async {
      final draft = _draft();
      expect(
        await store.saveDraft(draft, savedAt: DateTime.utc(2026, 2, 3)),
        DraftPersistenceStatus.savedLocally,
      );
      await draftBox.close();

      draftBox = await Hive.openBox<String>(LocalItineraryDraftStore.boxName);
      store = LocalItineraryDraftStore(box: draftBox, ownerId: 'test-tourist');
      final reopened = store.readDraft(draft.id);

      expect(reopened, isNotNull);
      expect(reopened!.id, draft.id);
      expect(reopened.stage, DraftStage.draftReview);
      expect(reopened.method, PlanningMethod.manualSelection);
      expect(reopened.trip.durationDays, 2);
      expect(reopened.trip.startDate, DateTime(2026, 2, 10));
      expect(reopened.trip.availableHoursPerDay, 7);
      expect(reopened.trip.budgetMinimum, 100);
      expect(reopened.trip.budgetBasis, BudgetBasis.totalGroup);
      expect(
        reopened.trip.requiredTransfers.single.kind,
        RequiredTransferKind.ferry,
      );
      expect(reopened.trip.origin?.label, 'Hotel');
      expect(reopened.stops.map((stop) => stop.destinationId), [_idA, _idB]);
      expect(reopened.stops.map((stop) => stop.assignedDay), [1, 2]);
      expect(reopened.stops.first.selectedActivityIds, ['activity-a']);
      expect(reopened.stops.first.destination.entrancePrice.rawValue, '250');
    },
  );

  test(
    'extension history appends and round-trips without changing accepted timing',
    () async {
      final originalTime = ReservationAppointmentTime(
        startsAt: DateTime.utc(2026, 2, 10, 2),
        suppliedAs: AppointmentTimeInputKind.endTime,
        suppliedEndsAt: DateTime.utc(2026, 2, 10, 3),
      );
      final original = _reservation('extension', appointmentTime: originalTime);
      final firstReport = ReservationAppointmentTime(
        startsAt: originalTime.startsAt,
        suppliedAs: AppointmentTimeInputKind.endTime,
        suppliedEndsAt: DateTime.utc(2026, 2, 10, 3, 30),
      );
      final secondReport = ReservationAppointmentTime(
        startsAt: originalTime.startsAt,
        suppliedAs: AppointmentTimeInputKind.endTime,
        suppliedEndsAt: DateTime.utc(2026, 2, 10, 4),
      );
      final withReservation = _draft().addPreBookedReservation(original);
      final oneRevision = withReservation.recordPreBookedExtension(
        reservationId: original.id,
        kind: ReservationExtensionKind.planned,
        reportedTiming: ReservationTimingSnapshot(appointmentTime: firstReport),
        reportedAt: DateTime.utc(2026, 2, 9),
        revisionId: 'extension-revision-1',
      );
      final twoRevisions = oneRevision.recordPreBookedExtension(
        reservationId: original.id,
        kind: ReservationExtensionKind.actual,
        reportedTiming: ReservationTimingSnapshot(
          appointmentTime: secondReport,
        ),
        reportedAt: DateTime.utc(2026, 2, 10, 4, 30),
        reason: 'Tourist-reported actual extension',
        revisionId: 'extension-revision-2',
      );
      expect(
        twoRevisions.preBookedReservations.single.appointmentTime!.intervalEnd,
        originalTime.intervalEnd,
      );
      await store.saveDraft(twoRevisions);

      final reopened = store.readDraft(twoRevisions.id)!;
      final stored = reopened.preBookedReservations.single;
      expect(stored.appointmentTime!.intervalEnd, originalTime.intervalEnd);
      expect(stored.extensionHistory, hasLength(2));
      expect(stored.extensionHistory.map((revision) => revision.sequence), [
        1,
        2,
      ]);
      expect(
        stored
            .extensionHistory
            .last
            .previousEffectiveTiming
            .appointmentTime!
            .intervalEnd,
        firstReport.intervalEnd,
      );
      expect(
        stored.effectiveReportedTiming.appointmentTime!.intervalEnd,
        secondReport.intervalEnd,
      );
      expect(
        stored.extensionHistory.last.kind,
        ReservationExtensionKind.actual,
      );
      expect(
        stored.extensionHistory.last.reason,
        'Tourist-reported actual extension',
      );
    },
  );

  test(
    'legacy arrangement payload without extension history remains readable',
    () async {
      final draft = _draft().addPreBookedReservation(
        _reservation('legacy-extension'),
      );
      await store.saveDraft(draft);
      final key = 'draft:${draft.id}';
      final record = jsonDecode(draftBox.get(key)!) as Map<String, dynamic>;
      final storedDraft = record['draft'] as Map<String, dynamic>;
      final reservations =
          storedDraft['preBookedReservations'] as List<dynamic>;
      (reservations.single as Map<String, dynamic>).remove('extensionHistory');
      await draftBox.put(key, jsonEncode(record));

      final reopened = store.readDraft(draft.id)!;
      expect(reopened.preBookedReservations.single.extensionHistory, isEmpty);
      expect(
        reopened.preBookedReservations.single.effectiveReportedTiming.hasTiming,
        isFalse,
      );
    },
  );

  test(
    'accepted qualified result persists and restores as historical data',
    () async {
      final accepted = _acceptedQualifiedDraft();
      await store.saveAcceptedItinerary(
        accepted,
        approvedAt: DateTime.utc(2026, 2, 3, 12),
      );
      await draftBox.close();

      draftBox = await Hive.openBox<String>(LocalItineraryDraftStore.boxName);
      store = LocalItineraryDraftStore(box: draftBox, ownerId: 'test-tourist');
      final restored = store.readAcceptedItineraries();

      expect(restored, hasLength(1));
      expect(restored.single.draft.id, accepted.id);
      expect(restored.single.draft.stage, DraftStage.itineraryReview);
      expect(restored.single.acceptedAt, DateTime.utc(2026, 2, 3, 12));
      expect(restored.single.qualifiedResult['feasibility'], 'feasible');
      expect(
        restored.single.qualifiedResult['routeProviderIdentifier'],
        'fixture-router',
      );
      final candidate =
          restored.single.qualifiedResult['selectedCandidate']
              as Map<String, dynamic>;
      expect(candidate['objectives']['totalDistanceKm'], 17);
      expect(candidate['days'], hasLength(2));
      expect(restored.single.draft.stops.map((stop) => stop.assignedDay), [
        1,
        2,
      ]);
      expect(restored.single.draft.preBookedReservations, hasLength(2));
      final anotherAccount = LocalItineraryDraftStore(
        box: draftBox,
        ownerId: 'different-tourist',
      );
      expect(anotherAccount.readAcceptedItineraries(), isEmpty);
    },
  );

  test('accepted records reject unaccepted and non-feasible results', () async {
    final draft = _draft();
    await expectLater(store.saveAcceptedItinerary(draft), throwsStateError);
  });

  test('accepted revision compare-and-save rejects stale proposals', () async {
    final accepted = _acceptedQualifiedDraft();
    await store.saveAcceptedItinerary(
      accepted,
      approvedAt: DateTime.utc(2026, 12, 10, 1),
    );
    final original = store.readAcceptedItineraries().single;

    final newer = _acceptedDraftAt(
      accepted,
      updatedAt: DateTime.utc(2026, 12, 10, 2),
    );
    await store.saveAcceptedItinerary(
      newer,
      approvedAt: DateTime.utc(2026, 12, 10, 2),
      expectedCurrentRevision: original.revision,
    );
    final current = store.readAcceptedItineraries().first;
    expect(current.revision, isNot(original.revision));

    await expectLater(
      store.saveAcceptedItinerary(
        _acceptedDraftAt(accepted, updatedAt: DateTime.utc(2026, 12, 10, 3)),
        approvedAt: DateTime.utc(2026, 12, 10, 3),
        expectedCurrentRevision: original.revision,
      ),
      throwsStateError,
    );
    expect(store.readAcceptedItineraries().first.revision, current.revision);
    expect(store.readAcceptedItineraries(), hasLength(2));
  });

  test(
    'editing and saving replaces the same draft without losing stop metadata',
    () async {
      final original = _draft().addPreBookedReservation(
        _reservation('keep-me'),
      );
      await store.saveDraft(original);
      final edited = const ManualSelectionDraftBuilder().build(
        destinations: [_record(_idA, 'A'), _record(_idB, 'B')],
        daySelections: const [
          [_idB, _idA],
          [],
        ],
        trip: _trip(
          days: 2,
          hours: 8,
          requiredTransfers: original.trip.requiredTransfers,
        ),
        existingDraft: original,
        now: DateTime.utc(2026, 2, 4),
      );

      await store.saveDraft(edited);
      final reopened = store.readDrafts();

      expect(reopened, hasLength(1));
      expect(reopened.single.id, original.id);
      expect(reopened.single.trip.availableHoursPerDay, 8);
      expect(reopened.single.stops.map((stop) => stop.destinationId), [
        _idB,
        _idA,
      ]);
      expect(reopened.single.stops.last.selectedActivityIds, ['activity-a']);
      expect(
        reopened.single.stops.last.provenance,
        original.stops.first.provenance,
      );
      expect(reopened.single.preBookedReservations.single.id, 'keep-me');
    },
  );

  test(
    'round-trips excluded stop state without deleting stored information',
    () async {
      final draft = _draft(excludeFirstStop: true);
      await store.saveDraft(draft);

      final reopened = store.readDraft(draft.id)!;

      expect(reopened.stops.first.isIncluded, isFalse);
      expect(reopened.stops.map((stop) => stop.destinationId), [_idA, _idB]);
    },
  );

  test(
    'save and reopen preserves a revised in-day order and day assignment',
    () async {
      final destinations = [
        _record(_idA, 'A'),
        _record(_idB, 'B'),
        _record(_idC, 'C'),
      ];
      final transfer = const RequiredTransfer(
        fromDestinationId: _idA,
        toDestinationId: _idC,
        kind: RequiredTransferKind.ferry,
      );
      const builder = ManualSelectionDraftBuilder();
      final original = builder.build(
        destinations: destinations,
        daySelections: const [
          [_idA, _idB],
          [_idC],
        ],
        trip: _trip(days: 2, hours: 7, requiredTransfers: [transfer]),
      );
      final dayOne = <String>{_idA, _idB};
      expect(
        moveDestinationWithinDay(dayOne, destinationId: _idB, offset: -1),
        isTrue,
      );
      final reordered = builder.build(
        destinations: destinations,
        daySelections: [
          dayOne.toList(),
          const [_idC],
        ],
        trip: original.trip,
        existingDraft: original,
      );
      await store.saveDraft(reordered);
      await draftBox.close();

      draftBox = await Hive.openBox<String>(LocalItineraryDraftStore.boxName);
      store = LocalItineraryDraftStore(box: draftBox, ownerId: 'test-tourist');
      final reopened = store.readDraft(reordered.id)!;

      expect(reopened.stops.map((stop) => stop.destinationId), [
        _idB,
        _idA,
        _idC,
      ]);
      expect(reopened.stops.map((stop) => stop.assignedDay), [1, 1, 2]);
      expect(reopened.trip.requiredTransfers.single.fromDestinationId, _idA);
      expect(reopened.trip.requiredTransfers.single.toDestinationId, _idC);
    },
  );

  test(
    'uses a separate box and leaves existing synced cache entries intact',
    () async {
      final syncedBox = await Hive.openBox<String>(
        'samal_nav_synced_records_v1',
      );
      const existingSnapshot =
          '{"syncedAt":"2026-01-01T00:00:00Z","data":{"id":"keep"}}';
      await syncedBox.put('existing-record', existingSnapshot);

      await store.saveDraft(_draft());

      expect(syncedBox.get('existing-record'), existingSnapshot);
      expect(draftBox.get('existing-record'), isNull);
      expect(store.readDrafts(), hasLength(1));
    },
  );

  test('does not discard an unsupported future format record', () async {
    final raw = jsonEncode({
      'formatVersion': 99,
      'storageState': 'localDraft',
      'draft': {},
    });
    await draftBox.put('draft:future-record', raw);

    expect(store.readDrafts, throwsFormatException);
    expect(draftBox.get('draft:future-record'), raw);
  });

  test(
    'round-trips multiple Pre-Booked records and their input provenance',
    () async {
      final ownedStore = LocalItineraryDraftStore(
        box: draftBox,
        ownerId: 'tourist-a',
      );
      final draft = _draft()
          .addPreBookedReservation(_reservation('stay', accommodation: true))
          .addPreBookedReservation(
            _reservation(
              'dining',
              appointmentTime: ReservationAppointmentTime(
                startsAt: DateTime.utc(2026, 2, 10, 18),
                suppliedAs: AppointmentTimeInputKind.startOnly,
              ),
              locationSnapshot: 'Kaputian',
              latitude: 7.0,
              longitude: 125.7,
              locationSource: ReservationLocationSource.touristEntered,
            ),
          );

      await ownedStore.saveDraft(draft);
      final reopened = ownedStore.readDraft(draft.id)!;

      expect(reopened.preBookedReservations, hasLength(2));
      expect(reopened.preBookedReservations.first.id, 'stay');
      expect(
        reopened.preBookedReservations.first.accommodationStay!.checkInDate
            .toIso8601String(),
        '2026-02-10',
      );
      expect(
        reopened.preBookedReservations.last.appointmentTime!.suppliedAs,
        AppointmentTimeInputKind.startOnly,
      );
      final savedRecord =
          jsonDecode(draftBox.get('draft:${draft.id}')!)
              as Map<String, dynamic>;
      final serializedReservations =
          (savedRecord['draft']
                  as Map<String, dynamic>)['preBookedReservations']
              as List<dynamic>;
      expect(
        ((serializedReservations[1] as Map<String, dynamic>)['appointmentTime']
            as Map<String, dynamic>)['timeZone'],
        reservationScheduleTimeZone,
      );
      expect(
        reopened.preBookedReservations.last.verificationLabel,
        reservationVerificationLabel,
      );
    },
  );

  test('supports local persistence for all planning methods', () async {
    final ownedStore = LocalItineraryDraftStore(
      box: draftBox,
      ownerId: 'tourist-a',
    );
    final manual = _draft().addPreBookedReservation(_reservation('manual'));
    final system = ItineraryDraft(
      id: 'system-draft',
      method: PlanningMethod.systemGenerated,
      stage: DraftStage.recommendationReview,
      createdAt: DateTime.utc(2026, 2, 1),
      updatedAt: DateTime.utc(2026, 2, 1),
      trip: _trip(days: 2, hours: 7),
      stops: const [],
      carsRunReference: const CarsRunReference('cars-run'),
      preBookedReservations: [_reservation('system')],
    );
    final circuit = ItineraryDraft(
      id: 'circuit-draft',
      method: PlanningMethod.circuitBased,
      stage: DraftStage.draftReview,
      createdAt: DateTime.utc(2026, 2, 1),
      updatedAt: DateTime.utc(2026, 2, 1),
      trip: _trip(days: 2, hours: 7),
      stops: [
        DraftStop(
          destinationId: _idA,
          destination: DestinationDisplaySnapshot.fromRecord(
            _record(_idA, 'Circuit A'),
          ),
          selectionOrder: 0,
          assignedDay: 1,
          provenance: {
            const StopProvenance(
              kind: StopProvenanceKind.circuit,
              sourceId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
              sourceName: 'North',
            ),
          },
        ),
        DraftStop(
          destinationId: _idB,
          destination: DestinationDisplaySnapshot.fromRecord(
            _record(_idB, 'Circuit B'),
          ),
          selectionOrder: 1,
          assignedDay: 2,
          provenance: {
            const StopProvenance(
              kind: StopProvenanceKind.circuit,
              sourceId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
              sourceName: 'North',
            ),
          },
        ),
      ],
      selectedCircuits: const [
        CircuitReference(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          name: 'North',
        ),
      ],
      preBookedReservations: [_reservation('circuit')],
    );

    await ownedStore.saveDraft(manual);
    await ownedStore.saveDraft(system);
    await ownedStore.saveDraft(circuit);

    final restored = ownedStore.readDrafts();
    expect(restored, hasLength(3));
    expect(
      restored.map((draft) => draft.method).toSet(),
      PlanningMethod.values.toSet(),
    );
    expect(
      restored.map((draft) => draft.preBookedReservations.single.id).toSet(),
      {'manual', 'system', 'circuit'},
    );
    final restoredCircuit = restored.singleWhere(
      (draft) => draft.method == PlanningMethod.circuitBased,
    );
    expect(restoredCircuit.stops.map((stop) => stop.destinationId), [
      _idA,
      _idB,
    ]);
    expect(restoredCircuit.stops.map((stop) => stop.assignedDay), [1, 2]);
    expect(
      restoredCircuit.selectedCircuits.single.id,
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    );
    expect(restoredCircuit.preBookedReservations.single.id, 'circuit');
  });

  test(
    'reservation records require and enforce authenticated local ownership',
    () async {
      final privateDraft = _draft().addPreBookedReservation(
        _reservation('private'),
      );
      final unownedStore = LocalItineraryDraftStore(box: draftBox);
      await expectLater(unownedStore.saveDraft(privateDraft), throwsStateError);

      final ownerA = LocalItineraryDraftStore(
        box: draftBox,
        ownerId: 'tourist-a',
      );
      await ownerA.saveDraft(privateDraft);
      final ownerB = LocalItineraryDraftStore(
        box: draftBox,
        ownerId: 'tourist-b',
      );
      expect(ownerB.readDraft(privateDraft.id), isNull);
      expect(ownerB.readDrafts(), isEmpty);
      await expectLater(ownerB.saveDraft(privateDraft), throwsStateError);
      expect(
        ownerA.readDraft(privateDraft.id)!.preBookedReservations.single.id,
        'private',
      );
    },
  );

  test(
    'session-bound owner rejects writes after account switch without deleting history',
    () async {
      final privateDraft = _draft().addPreBookedReservation(
        _reservation('session-bound'),
      );
      var activeAccountId = 'tourist-a';
      final ownerA = LocalItineraryDraftStore(
        box: draftBox,
        ownerId: 'tourist-a',
        activeOwnerId: () => activeAccountId,
      );
      await ownerA.saveDraft(privateDraft);

      activeAccountId = 'tourist-b';
      await expectLater(ownerA.saveDraft(privateDraft), throwsStateError);
      expect(ownerA.readDraft(privateDraft.id), isNull);
      expect(ownerA.readDrafts(), isEmpty);
      final ownerB = LocalItineraryDraftStore(
        box: draftBox,
        ownerId: 'tourist-b',
        activeOwnerId: () => activeAccountId,
      );
      expect(ownerB.readDraft(privateDraft.id), isNull);

      activeAccountId = 'tourist-a';
      expect(
        ownerA.readDraft(privateDraft.id)!.preBookedReservations.single.id,
        'session-bound',
      );
    },
  );

  test('older draft payloads without reservations remain readable', () async {
    final saved = _draft();
    await store.saveDraft(saved);
    final key = 'draft:${saved.id}';
    final record = jsonDecode(draftBox.get(key)!) as Map<String, dynamic>;
    (record['draft'] as Map<String, dynamic>).remove('preBookedReservations');
    record.remove('ownerId');
    await draftBox.put(key, jsonEncode(record));

    final reopened = store.readDraft(saved.id)!;
    expect(reopened.preBookedReservations, isEmpty);
    expect(reopened.stops, hasLength(saved.stops.length));
  });

  test('refuses saved or optimized records without changing the box', () async {
    final draft = _draft();
    final savedStage = ItineraryDraft(
      id: draft.id,
      method: draft.method,
      stage: DraftStage.itineraryReview,
      createdAt: draft.createdAt,
      updatedAt: draft.updatedAt,
      trip: draft.trip,
      stops: draft.stops,
    );

    await expectLater(store.saveDraft(savedStage), throwsStateError);
    expect(draftBox.isEmpty, isTrue);
  });
}

ItineraryDraft _acceptedDraftAt(
  ItineraryDraft accepted, {
  required DateTime updatedAt,
}) => ItineraryDraft(
  id: accepted.id,
  method: accepted.method,
  stage: accepted.stage,
  createdAt: accepted.createdAt,
  updatedAt: updatedAt,
  trip: accepted.trip,
  stops: accepted.stops,
  selectedCircuits: accepted.selectedCircuits,
  preBookedReservations: accepted.preBookedReservations,
  completedStops: accepted.completedStops,
  carsRunReference: accepted.carsRunReference,
  optimizationResult: accepted.optimizationResult,
);

PreBookedReservation _reservation(
  String id, {
  bool accommodation = false,
  ReservationAppointmentTime? appointmentTime,
  String? locationSnapshot,
  double? latitude,
  double? longitude,
  ReservationLocationSource locationSource = ReservationLocationSource.unknown,
}) => PreBookedReservation(
  id: id,
  type: accommodation
      ? PreBookedReservationType.accommodation
      : PreBookedReservationType.activity,
  nameSnapshot: 'Tourist-reported $id',
  locationSnapshot: locationSnapshot,
  latitude: latitude,
  longitude: longitude,
  locationSource: locationSource,
  appointmentTime: appointmentTime,
  accommodationStay: accommodation
      ? ReservationAccommodationStay(
          checkInDate: ReservationLocalDate.parse('2026-02-10'),
          checkOutDate: ReservationLocalDate.parse('2026-02-11'),
        )
      : null,
  createdAt: DateTime.utc(2026, 2, 1),
  updatedAt: DateTime.utc(2026, 2, 1),
);

ItineraryDraft _draft({bool excludeFirstStop = false}) {
  final trip = _trip(
    days: 2,
    hours: 7,
    requiredTransfers: const [
      RequiredTransfer(
        fromDestinationId: _idA,
        toDestinationId: _idB,
        kind: RequiredTransferKind.ferry,
      ),
    ],
  );
  final first = _record(_idA, 'A');
  final second = _record(_idB, 'B');
  final timestamp = DateTime.utc(2026, 2, 1);
  return ItineraryDraft(
    id: 'draft-local-test',
    method: PlanningMethod.manualSelection,
    stage: DraftStage.draftReview,
    createdAt: timestamp,
    updatedAt: timestamp,
    trip: trip,
    stops: [
      DraftStop(
        destinationId: _idA,
        destination: DestinationDisplaySnapshot.fromRecord(first),
        selectionOrder: 0,
        assignedDay: 1,
        provenance: {StopProvenance.manual()},
        selectedActivityIds: const ['activity-a'],
        isIncluded: !excludeFirstStop,
      ),
      DraftStop(
        destinationId: _idB,
        destination: DestinationDisplaySnapshot.fromRecord(second),
        selectionOrder: 1,
        assignedDay: 2,
        provenance: {StopProvenance.manual()},
      ),
    ],
  );
}

ItineraryDraft _acceptedQualifiedDraft() {
  var draft = _draft()
      .addPreBookedReservation(
        _reservation(
          'activity-one',
          appointmentTime: ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 2, 10, 2),
            suppliedAs: AppointmentTimeInputKind.endTime,
            suppliedEndsAt: DateTime.utc(2026, 2, 10, 3),
          ),
        ),
      )
      .addPreBookedReservation(
        _reservation('accommodation', accommodation: true),
      );
  final candidate = QualifiedMogaCandidate(
    destinationIdsByDay: const {
      1: [_idA],
      2: [_idB],
    },
    objectives: const MogaObjectiveVector(
      totalDistanceKm: 17,
      totalTravelMinutes: 80,
      dailyWorkloadUtilizationVariance: 0.01,
      workloadVarianceApplicable: true,
    ),
    feasibility: MogaFeasibility.feasible,
    days: [
      QualifiedMogaDaySchedule(
        dayNumber: 1,
        itineraryDate: DateTime(2026, 2, 10),
        destinationIds: const [_idA],
        travelDistanceKm: 10,
        travelMinutes: 50,
        visitMinutes: 130,
        flexibleVisitMinutes: 60,
        protectedServiceMinutes: 70,
        requiredWaitingMinutes: 20,
        scheduledWorkloadMinutes: 190,
        availableCapacityMinutes: 480,
        remainingCapacityMinutes: 290,
        utilization: 190 / 480,
        stops: const [],
        routeLegs: const [],
        operatingHoursEvidence: const {},
        diagnostics: const [],
      ),
      QualifiedMogaDaySchedule(
        dayNumber: 2,
        itineraryDate: DateTime(2026, 2, 11),
        destinationIds: const [_idB],
        travelDistanceKm: 7,
        travelMinutes: 30,
        visitMinutes: 155,
        flexibleVisitMinutes: 90,
        protectedServiceMinutes: 65,
        requiredWaitingMinutes: 15,
        scheduledWorkloadMinutes: 95,
        availableCapacityMinutes: 480,
        remainingCapacityMinutes: 385,
        utilization: 95 / 480,
        stops: const [],
        routeLegs: const [],
        operatingHoursEvidence: const {},
        diagnostics: const [],
      ),
    ],
    constraints: const [],
    paretoFront: 0,
    qualifiedMandatoryCostTotal: 1750,
    mandatoryCostCurrency: 'PHP',
    mandatoryCostBudgetBasis: BudgetBasis.totalGroup,
    effectiveMaximumBudget: 1800,
  );
  final result = QualifiedMogaOptimizationResult(
    itineraryDraftId: draft.id,
    planningMethod: draft.method,
    selectedDestinationIds: const [_idA, _idB],
    preservedPreBookedSnapshots: draft.preBookedReservations,
    feasibility: MogaFeasibility.feasible,
    selectedFeasibleCandidate: candidate,
    reviewableIndeterminateCandidate: null,
    evaluatedCandidates: [candidate],
    feasibleParetoFront: [candidate],
    selectionPolicy: 'time-first test fixture',
    searchLimitation: 'Synthetic fixture only.',
    populationSize: 4,
    generations: 1,
    randomSeed: 7,
    routeProviderIdentifier: 'fixture-router',
    preparedRouteCount: 4,
  );
  draft = draft.transitionTo(DraftStage.readyForOptimization);
  draft = draft.transitionTo(DraftStage.optimizing);
  draft = draft.transitionTo(DraftStage.optimizationResults, result: result);
  return draft.transitionTo(DraftStage.itineraryReview);
}

TripConfiguration _trip({
  required int days,
  required int hours,
  List<RequiredTransfer> requiredTransfers = const [],
}) => TripConfiguration(
  startDate: DateTime(2026, 2, 10),
  durationDays: days,
  availableHoursPerDay: hours,
  budgetMinimum: 100,
  budgetMaximum: 900,
  budgetBasis: BudgetBasis.totalGroup,
  currency: 'PHP',
  totalGroupSize: 4,
  childrenCount: 1,
  eldersCount: 1,
  origin: const TripOrigin(latitude: 7.1, longitude: 125.7, label: 'Hotel'),
  travelMode: PreferredTravelMode.car,
  requiredTransfers: requiredTransfers,
);

DestinationRecord _record(String id, String name) => DestinationRecord(
  id: id,
  name: name,
  location: 'Samal Island',
  lat: 7.0,
  lng: 125.0,
  category: 'Beach',
  rating: 4.2,
  status: 'active',
  isVerified: true,
  rawEntranceFee: '250',
  averageStayMinutes: 75,
  source: DestinationRecordSource.database,
  hasUsableCoordinates: true,
  hasUsableVisitDuration: true,
);

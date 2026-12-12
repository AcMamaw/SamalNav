import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/destination_record.dart';
import '../models/dsh_local_notification.dart';
import '../models/draft_persistence_status.dart';
import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import '../models/price_info.dart';
import '../algorithms/qualified_moga_optimizer.dart';
import '../algorithms/prepared_moga_route_input.dart';

/// Persistence boundary consumed by the itinerary review pages.
///
/// The concrete Hive implementation remains the production repository. This
/// interface also lets widget lifecycle tests control repository completion
/// without running Hive file I/O in Flutter's fake-async zone.
abstract interface class LocalItineraryDraftRepository {
  String? get ownerId;

  Future<DraftPersistenceStatus> saveDraft(
    ItineraryDraft draft, {
    DateTime? savedAt,
  });

  ItineraryDraft? readDraft(String draftId);

  Future<void> saveAcceptedItinerary(
    ItineraryDraft accepted, {
    DateTime? approvedAt,
    String? expectedCurrentRevision,
  });

  List<LocalAcceptedItineraryRecord> readAcceptedItineraries();

  Future<DshLocalNotification> saveDshNotification(
    DshLocalNotification notification,
  );

  List<DshLocalNotification> readDshNotifications();

  Future<DshLocalNotification> markDshNotificationRead(String notificationId);

  LocalAcceptedItineraryRecord? readAcceptedItinerary(String recordId);

  /// Records a tourist's explicit DSH decision and, for approval, the exact
  /// previously reviewed qualified draft in one accepted-record write.
  Future<LocalAcceptedItineraryRecord> recordDshRecoveryDecision({
    required String acceptedRecordId,
    required String expectedCurrentRevision,
    required String proposalId,
    required Map<String, Object?> decision,
    required DateTime decidedAt,
    ItineraryDraft? approvedDraft,
  });

  Future<LocalAcceptedItineraryRecord> recordAcceptedStopCompletion({
    required String acceptedRecordId,
    required String destinationId,
    required int assignedDay,
    required DateTime actualStartedAt,
    required DateTime actualCompletedAt,
    DateTime? recordedAt,
  });
}

/// Stores editable, unoptimized itinerary drafts on this device only.
///
/// This uses its own Hive box so local edits cannot be confused with the
/// synchronized-record snapshots stored by the offline cache service.
class LocalItineraryDraftStore implements LocalItineraryDraftRepository {
  static const String boxName = 'samal_nav_local_itinerary_drafts_v1';
  static const int formatVersion = 1;
  static const String _keyPrefix = 'draft:';
  static const String _acceptedKeyPrefix = 'accepted:';
  static const String _dshNotificationKeyPrefix = 'dsh-notification:';

  final Box<String> _box;
  final String? _ownerId;
  final String? Function()? _activeOwnerId;

  LocalItineraryDraftStore({
    required Box<String> box,
    String? ownerId,
    String? Function()? activeOwnerId,
  }) : _box = box,
       _ownerId = ownerId,
       _activeOwnerId = activeOwnerId;

  /// Owner identity captured for this store instance.
  @override
  String? get ownerId => _ownerId;

  void _requireActiveOwner() {
    if (!_isActiveOwner) {
      throw StateError(
        'The active tourist account changed before this local write.',
      );
    }
  }

  bool get _isActiveOwner =>
      _activeOwnerId == null || _activeOwnerId() == _ownerId;

  static Future<LocalItineraryDraftStore> open() async =>
      LocalItineraryDraftStore(
        box: await Hive.openBox<String>(boxName),
        ownerId: Supabase.instance.client.auth.currentUser?.id,
        activeOwnerId: () => Supabase.instance.client.auth.currentUser?.id,
      );

  @override
  Future<DraftPersistenceStatus> saveDraft(
    ItineraryDraft draft, {
    DateTime? savedAt,
  }) async {
    final supportedStage = switch (draft.method) {
      PlanningMethod.manualSelection ||
      PlanningMethod.circuitBased => draft.stage == DraftStage.draftReview,
      PlanningMethod.systemGenerated =>
        draft.stage == DraftStage.recommendationReview ||
            draft.stage == DraftStage.draftReview,
    };
    if (!supportedStage || draft.optimizationResult != null) {
      throw StateError(
        'Only editable, unoptimized drafts in review can be saved locally.',
      );
    }
    if (draft.id.isEmpty) {
      throw ArgumentError.value(draft.id, 'draft.id', 'Must not be empty.');
    }
    if (draft.preBookedReservations.isNotEmpty &&
        (_ownerId?.trim().isEmpty ?? true)) {
      throw StateError(
        'Saving private Pre-Booked information requires an authenticated tourist owner.',
      );
    }

    final existingRaw = _box.get('$_keyPrefix${draft.id}');
    if (existingRaw != null) {
      final existingRecord = _readRecord(existingRaw);
      final existingOwner = existingRecord['ownerId'] as String?;
      if (existingOwner != null && existingOwner != _ownerId) {
        throw StateError(
          'This local draft belongs to another tourist account.',
        );
      }
    }

    final record = <String, Object?>{
      'formatVersion': formatVersion,
      'storageState': 'localDraft',
      'ownerId': _ownerId,
      'savedAt': (savedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'draft': _draftToJson(draft),
    };
    _requireActiveOwner();
    await _box.put('$_keyPrefix${draft.id}', jsonEncode(record));
    return DraftPersistenceStatus.savedLocally;
  }

  List<ItineraryDraft> readDrafts() {
    if (!_isActiveOwner) return const [];
    final drafts = <ItineraryDraft>[];
    for (final key in _box.keys.whereType<String>().where(
      (key) => key.startsWith(_keyPrefix),
    )) {
      final record = _readRecord(_box.get(key)!);
      if (!_isOwnedByCurrentUser(record)) continue;
      drafts.add(_draftFromJson(_asMap(record['draft'], 'draft')));
    }
    drafts.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(drafts);
  }

  @override
  ItineraryDraft? readDraft(String draftId) {
    if (!_isActiveOwner) return null;
    final raw = _box.get('$_keyPrefix$draftId');
    if (raw == null) return null;
    final record = _readRecord(raw);
    if (!_isOwnedByCurrentUser(record)) return null;
    return _draftFromJson(_asMap(record['draft'], 'draft'));
  }

  /// Persists a separately approved, Feasible qualified result on this device.
  /// Historical qualification is retained for review and is not re-run here.
  @override
  Future<void> saveAcceptedItinerary(
    ItineraryDraft accepted, {
    DateTime? approvedAt,
    String? expectedCurrentRevision,
  }) async {
    final result = accepted.optimizationResult;
    if (accepted.stage != DraftStage.itineraryReview ||
        result is! QualifiedMogaOptimizationResult ||
        result.feasibility != MogaFeasibility.feasible ||
        result.selectedFeasibleCandidate == null ||
        result.itineraryDraftId != accepted.id) {
      throw StateError(
        'Only an explicitly accepted, matching Feasible qualified itinerary can be saved.',
      );
    }
    if (accepted.preBookedReservations.isNotEmpty &&
        (_ownerId?.trim().isEmpty ?? true)) {
      throw StateError(
        'Saving private Pre-Booked information requires an authenticated tourist owner.',
      );
    }
    var recoveryHistory = const <Map<String, dynamic>>[];
    if (expectedCurrentRevision != null) {
      final current = readAcceptedItineraries()
          .where((record) => record.draft.id == accepted.id)
          .firstOrNull;
      if (current == null || current.revision != expectedCurrentRevision) {
        throw StateError(
          'Accepted itinerary changed before the proposed revision could be saved.',
        );
      }
      // Carry recovery decisions into an accepted extension revision.
      recoveryHistory = current.recoveryHistory;
    }
    final acceptedTime = (approvedAt ?? DateTime.now()).toUtc();
    final revision = accepted.updatedAt.toUtc().toIso8601String();
    final record = <String, Object?>{
      'formatVersion': formatVersion,
      'storageState': 'acceptedQualifiedItinerary',
      'ownerId': _ownerId,
      'acceptedAt': acceptedTime.toIso8601String(),
      'revision': revision,
      'draft': _draftToJson(accepted),
      'qualifiedResult': _qualifiedResultToJson(result),
      'qualificationState': 'historicalEvidence',
      'recoveryHistory': recoveryHistory,
    };
    _requireActiveOwner();
    await _box.put(
      '$_acceptedKeyPrefix${accepted.id}:$revision',
      jsonEncode(record),
    );
  }

  /// Records completion reported by the tourist against the existing local
  /// accepted record. The accepted schedule/result snapshot and record key are
  /// retained; only its lifecycle state advances.
  @override
  Future<LocalAcceptedItineraryRecord> recordAcceptedStopCompletion({
    required String acceptedRecordId,
    required String destinationId,
    required int assignedDay,
    required DateTime actualStartedAt,
    required DateTime actualCompletedAt,
    DateTime? recordedAt,
  }) async {
    final record = readAcceptedItinerary(acceptedRecordId);
    if (record == null) {
      throw StateError('Accepted itinerary is unavailable for this account.');
    }
    final updatedDraft = record.draft.recordCompletedStop(
      destinationId: destinationId,
      assignedDay: assignedDay,
      actualStartedAt: actualStartedAt,
      actualCompletedAt: actualCompletedAt,
      sourceReference: 'tourist-reported completion',
      recordedAt: recordedAt,
    );
    final key = '$_acceptedKeyPrefix$acceptedRecordId';
    final raw = _box.get(key);
    if (raw == null) {
      throw StateError('Accepted itinerary changed before completion save.');
    }
    final payload = _readAcceptedRecord(raw);
    if (!_isOwnedByCurrentUser(payload) ||
        payload['revision'] != record.revision) {
      throw StateError('Accepted itinerary changed before completion save.');
    }
    payload['draft'] = _draftToJson(updatedDraft);
    _requireActiveOwner();
    await _box.put(key, jsonEncode(payload));
    return readAcceptedItinerary(acceptedRecordId)!;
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
    if (proposalId.trim().isEmpty ||
        decision['proposalId'] != proposalId ||
        decision['sourceRevision'] != expectedCurrentRevision ||
        !{
          'approved',
          'rejected',
          'advisory',
          'assessed',
        }.contains(decision['status'])) {
      throw ArgumentError('The DSH decision record is incomplete.');
    }
    final recordsBeforeDecision = readAcceptedItineraries();
    LocalAcceptedItineraryRecord? existingDecision;
    for (final item in recordsBeforeDecision) {
      if (item.recoveryHistory.any(
        (event) => event['proposalId'] == proposalId,
      )) {
        existingDecision = item;
        break;
      }
    }
    if (existingDecision != null) {
      return recordsBeforeDecision
              .where((item) => item.draft.id == existingDecision!.draft.id)
              .firstOrNull ??
          existingDecision;
    }
    final current = readAcceptedItineraries()
        .where((item) => item.draft.id == decision['itineraryId'])
        .firstOrNull;
    if (current == null ||
        current.id != acceptedRecordId ||
        current.revision != expectedCurrentRevision) {
      throw StateError('Accepted itinerary changed before the DSH decision.');
    }
    if (decision['accountId'] != _ownerId ||
        current.draft.id != decision['itineraryId']) {
      throw StateError('The DSH decision belongs to another account or trip.');
    }

    final raw = _box.get('$_acceptedKeyPrefix$acceptedRecordId');
    if (raw == null) throw StateError('Accepted itinerary is unavailable.');
    final payload = _readAcceptedRecord(raw);
    if (!_isOwnedByCurrentUser(payload) ||
        payload['revision'] != expectedCurrentRevision) {
      throw StateError('Accepted itinerary changed before the DSH decision.');
    }
    final history = [...current.recoveryHistory, _jsonSafeMap(decision)];
    _requireActiveOwner();
    if (decision['status'] != 'approved') {
      payload['recoveryHistory'] = history;
      await _box.put(
        '$_acceptedKeyPrefix$acceptedRecordId',
        jsonEncode(payload),
      );
      return readAcceptedItinerary(acceptedRecordId)!;
    }

    final result = approvedDraft?.optimizationResult;
    if (approvedDraft == null ||
        approvedDraft.id != current.draft.id ||
        approvedDraft.method != current.draft.method ||
        approvedDraft.stage != DraftStage.itineraryReview ||
        result is! QualifiedMogaOptimizationResult ||
        result.feasibility != MogaFeasibility.feasible ||
        result.itineraryDraftId != current.draft.id ||
        decision['feasibility'] != MogaFeasibility.feasible.name ||
        decision['eligibleForApproval'] != true ||
        decision['evidenceRevalidated'] != true ||
        decision['authorizationConfirmed'] != true ||
        decision['requiredTouristAuthorizations'] is! List ||
        (decision['requiredTouristAuthorizations'] as List).isEmpty ||
        result.selectedFeasibleCandidate == null ||
        !_sameStringSet(
          result.selectedDestinationIds,
          approvedDraft.stops
              .where((item) => item.isIncluded)
              .map((item) => item.destinationId),
        )) {
      throw StateError(
        'Only the exact eligible Feasible proposal can be approved.',
      );
    }
    _validateRecoveryDraft(current.draft, approvedDraft);
    final now = decidedAt.toUtc();
    final sourceUpdatedAt = DateTime.parse(current.revision).toUtc();
    final revisionTime = now.isAfter(sourceUpdatedAt)
        ? now
        : sourceUpdatedAt.add(const Duration(microseconds: 1));
    final accepted = ItineraryDraft(
      id: approvedDraft.id,
      method: approvedDraft.method,
      stage: approvedDraft.stage,
      createdAt: approvedDraft.createdAt,
      updatedAt: revisionTime,
      trip: approvedDraft.trip,
      stops: approvedDraft.stops,
      selectedCircuits: approvedDraft.selectedCircuits,
      preBookedReservations: approvedDraft.preBookedReservations,
      completedStops: approvedDraft.completedStops,
      carsRunReference: approvedDraft.carsRunReference,
      optimizationResult: approvedDraft.optimizationResult,
    );
    final resultingRevision = revisionTime.toIso8601String();
    final approvedHistory = [
      ...current.recoveryHistory,
      _jsonSafeMap({...decision, 'resultingRevision': resultingRevision}),
    ];
    final next = <String, Object?>{
      'formatVersion': formatVersion,
      'storageState': 'acceptedQualifiedItinerary',
      'ownerId': _ownerId,
      'acceptedAt': now.toIso8601String(),
      'revision': resultingRevision,
      'draft': _draftToJson(accepted),
      'qualifiedResult': _qualifiedResultToJson(result),
      'qualificationState': 'historicalEvidence',
      'recoveryHistory': approvedHistory,
    };
    _requireActiveOwner();
    await _box.put(
      '$_acceptedKeyPrefix${accepted.id}:$resultingRevision',
      jsonEncode(next),
    );
    return readAcceptedItinerary('${accepted.id}:$resultingRevision')!;
  }

  @override
  List<LocalAcceptedItineraryRecord> readAcceptedItineraries() {
    if (!_isActiveOwner) return const [];
    final records = <LocalAcceptedItineraryRecord>[];
    for (final key in _box.keys.whereType<String>().where(
      (key) => key.startsWith(_acceptedKeyPrefix),
    )) {
      final record = _readAcceptedRecord(_box.get(key)!);
      if (!_isOwnedByCurrentUser(record)) continue;
      records.add(_acceptedRecordFromJson(record));
    }
    records.sort((a, b) => b.acceptedAt.compareTo(a.acceptedAt));
    return List.unmodifiable(records);
  }

  @override
  LocalAcceptedItineraryRecord? readAcceptedItinerary(String recordId) {
    if (!_isActiveOwner) return null;
    final raw = _box.get('$_acceptedKeyPrefix$recordId');
    if (raw == null) return null;
    final record = _readAcceptedRecord(raw);
    if (!_isOwnedByCurrentUser(record)) return null;
    return _acceptedRecordFromJson(record);
  }

  String _dshNotificationKey(String notificationId) =>
      '$_dshNotificationKeyPrefix${Uri.encodeComponent(_ownerId ?? '')}:$notificationId';

  @override
  Future<DshLocalNotification> saveDshNotification(
    DshLocalNotification notification,
  ) async {
    if (_ownerId == null || _ownerId.trim().isEmpty || !_isActiveOwner) {
      throw StateError(
        'Local DSH notifications require the active tourist account.',
      );
    }
    if (notification.accountId != _ownerId ||
        notification.id !=
            DshLocalNotification.stableId(
              accountId: notification.accountId,
              itineraryId: notification.itineraryId,
              itineraryRevision: notification.itineraryRevision,
              disruptionId: notification.disruptionId,
              disruptionVersion: notification.disruptionVersion,
              kind: notification.kind,
              proposalId: notification.proposalId,
            )) {
      throw StateError(
        'The DSH notification identity is invalid or belongs to another account.',
      );
    }
    final key = _dshNotificationKey(notification.id);
    final priorRaw = _box.get(key);
    final prior = priorRaw == null
        ? null
        : DshLocalNotification.fromJson(
            _asMap(
              _readDshNotificationRecord(priorRaw)['notification'],
              'DSH notification',
            ),
          );
    if (prior != null &&
        prior.evidenceFingerprint != notification.evidenceFingerprint) {
      throw StateError(
        'A different evidence payload already uses this disruption version.',
      );
    }
    final value = prior?.isRead == true && notification.readAt == null
        ? notification.copyWith(readAt: prior!.readAt)
        : notification;
    _requireActiveOwner();
    await _box.put(
      key,
      jsonEncode({
        'formatVersion': formatVersion,
        'storageState': 'localDshNotification',
        'notification': value.toJson(),
      }),
    );
    return value;
  }

  @override
  List<DshLocalNotification> readDshNotifications() {
    if (_ownerId == null || !_isActiveOwner) return const [];
    final ownerPrefix =
        '$_dshNotificationKeyPrefix${Uri.encodeComponent(_ownerId)}:';
    final values = <DshLocalNotification>[];
    for (final key in _box.keys.whereType<String>().where(
      (key) => key.startsWith(ownerPrefix),
    )) {
      final raw = _box.get(key);
      if (raw == null) continue;
      final notification = DshLocalNotification.fromJson(
        _asMap(
          _readDshNotificationRecord(raw)['notification'],
          'DSH notification',
        ),
      );
      if (notification.accountId == _ownerId) values.add(notification);
    }
    values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(values);
  }

  @override
  Future<DshLocalNotification> markDshNotificationRead(
    String notificationId,
  ) async {
    if (_ownerId == null || !_isActiveOwner) {
      throw StateError('The active tourist account changed.');
    }
    final key = _dshNotificationKey(notificationId);
    final raw = _box.get(key);
    if (raw == null) throw StateError('Local DSH notification is unavailable.');
    final notification = DshLocalNotification.fromJson(
      _asMap(
        _readDshNotificationRecord(raw)['notification'],
        'DSH notification',
      ),
    );
    if (notification.accountId != _ownerId) {
      throw StateError('Local DSH notification belongs to another account.');
    }
    final updated = notification.isRead
        ? notification
        : notification.copyWith(readAt: DateTime.now().toUtc());
    _requireActiveOwner();
    await _box.put(
      key,
      jsonEncode({
        'formatVersion': formatVersion,
        'storageState': 'localDshNotification',
        'notification': updated.toJson(),
      }),
    );
    return updated;
  }

  Map<String, dynamic> _readDshNotificationRecord(String raw) {
    final record = _asMap(jsonDecode(raw), 'local DSH notification record');
    if (record['formatVersion'] != formatVersion ||
        record['storageState'] != 'localDshNotification') {
      throw const FormatException('Unsupported local DSH notification record.');
    }
    return record;
  }

  Map<String, dynamic> _readAcceptedRecord(String raw) {
    final decoded = jsonDecode(raw);
    final record = _asMap(decoded, 'accepted itinerary record');
    if (record['formatVersion'] != formatVersion ||
        record['storageState'] != 'acceptedQualifiedItinerary') {
      throw const FormatException('Unsupported accepted itinerary record.');
    }
    return record;
  }

  LocalAcceptedItineraryRecord _acceptedRecordFromJson(
    Map<String, dynamic> record,
  ) {
    if (record['qualificationState'] != 'historicalEvidence') {
      throw const FormatException('Unsupported qualification state.');
    }
    return LocalAcceptedItineraryRecord(
      draft: _draftFromJson(_asMap(record['draft'], 'accepted draft')),
      acceptedAt: _awareDateTime(record['acceptedAt'], 'acceptedAt'),
      revision: _requiredString(record['revision'], 'revision'),
      qualifiedResult: Map<String, dynamic>.unmodifiable(
        _asMap(record['qualifiedResult'], 'qualifiedResult'),
      ),
      recoveryHistory: record['recoveryHistory'] == null
          ? const []
          : _asList(record['recoveryHistory'], 'recoveryHistory')
                .map(
                  (item) => Map<String, dynamic>.unmodifiable(
                    _asMap(item, 'recoveryHistory entry'),
                  ),
                )
                .toList(growable: false),
    );
  }

  static Map<String, Object?> _jsonSafeMap(Map<String, Object?> value) =>
      Map<String, Object?>.from(jsonDecode(jsonEncode(value)) as Map);

  static void _validateRecoveryDraft(
    ItineraryDraft original,
    ItineraryDraft proposed,
  ) {
    if (proposed.trip.durationDays != original.trip.durationDays ||
        proposed.trip.startDate != original.trip.startDate ||
        jsonEncode(_tripToJson(proposed.trip)) !=
            jsonEncode(_tripToJson(original.trip)) ||
        jsonEncode(proposed.selectedCircuits.map((item) => item.id).toList()) !=
            jsonEncode(
              original.selectedCircuits.map((item) => item.id).toList(),
            ) ||
        proposed.method != original.method ||
        proposed.carsRunReference?.id != original.carsRunReference?.id ||
        proposed.completedStops.length != original.completedStops.length ||
        proposed.preBookedReservations.length !=
            original.preBookedReservations.length ||
        proposed.stops.length != original.stops.length) {
      throw StateError(
        'The recovery proposal changed protected itinerary inputs.',
      );
    }
    final completed = original.completedStops
        .map((item) => item.destinationId)
        .toSet();
    for (final item in original.completedStops) {
      if (!proposed.completedStops.any((next) => next.sameAs(item))) {
        throw StateError(
          'Completed-stop history cannot be changed by recovery.',
        );
      }
    }
    final originalStops = {
      for (final item in original.stops) item.destinationId: item,
    };
    for (final item in proposed.stops) {
      final prior = originalStops[item.destinationId];
      if (prior == null ||
          prior.isIncluded != item.isIncluded ||
          prior.assignedDay != item.assignedDay ||
          prior.selectionOrder != item.selectionOrder ||
          prior.provenance.length != item.provenance.length ||
          !prior.provenance.every(item.provenance.contains) ||
          jsonEncode(prior.selectedActivityIds) !=
              jsonEncode(item.selectedActivityIds) ||
          prior.destination.id != item.destination.id) {
        throw StateError(
          'Recovery cannot modify destination identity, selection, activity, provenance, or day assignment.',
        );
      }
    }
    final originalIncluded = original.stops
        .where(
          (item) => item.isIncluded && !completed.contains(item.destinationId),
        )
        .map((item) => item.destinationId)
        .toSet();
    final proposedIncluded = proposed.stops
        .where(
          (item) => item.isIncluded && !completed.contains(item.destinationId),
        )
        .map((item) => item.destinationId)
        .toSet();
    if (!originalIncluded.containsAll(proposedIncluded) ||
        !proposedIncluded.containsAll(originalIncluded)) {
      throw StateError('Recovery cannot remove or add selected destinations.');
    }
    for (final reservation in original.preBookedReservations) {
      final retained = proposed.preBookedReservations
          .where((item) => item.id == reservation.id)
          .firstOrNull;
      if (retained == null ||
          jsonEncode(_reservationToJson(retained)) !=
              jsonEncode(_reservationToJson(reservation))) {
        throw StateError(
          'Pre-Booked commitments cannot be modified by recovery.',
        );
      }
    }
  }

  static bool _sameStringSet(Iterable<String> a, Iterable<String> b) {
    final left = a.toSet();
    final right = b.toSet();
    return left.length == a.length &&
        right.length == b.length &&
        left.containsAll(right) &&
        right.containsAll(left);
  }

  static Map<String, Object?> _qualifiedResultToJson(
    QualifiedMogaOptimizationResult result,
  ) => {
    'itineraryDraftId': result.itineraryDraftId,
    'planningMethod': result.planningMethod.name,
    'selectedDestinationIds': result.selectedDestinationIds,
    'feasibility': result.feasibility.name,
    'selectionPolicy': result.selectionPolicy,
    'searchLimitation': result.searchLimitation,
    'populationSize': result.populationSize,
    'generations': result.generations,
    'randomSeed': result.randomSeed,
    'routeProviderIdentifier': result.routeProviderIdentifier,
    'preparedRouteCount': result.preparedRouteCount,
    'preservedPreBookedSnapshots': result.preservedPreBookedSnapshots
        .map(_reservationToJson)
        .toList(),
    'preservedCompletedStops': result.preservedCompletedStops
        .map(
          (stop) => {
            'destinationId': stop.destinationId,
            'actualStartedAt': stop.actualStartedAt?.toUtc().toIso8601String(),
            'actualCompletedAt': stop.actualCompletedAt
                ?.toUtc()
                .toIso8601String(),
            'executionOriginEndpointIdentity':
                stop.executionOriginEndpointIdentity,
            'sourceReference': stop.sourceReference,
          },
        )
        .toList(),
    'selectedCandidate': _candidateToJson(result.selectedFeasibleCandidate!),
  };

  static Map<String, Object?> _candidateToJson(
    QualifiedMogaCandidate candidate,
  ) => {
    'destinationIdsByDay': {
      for (final entry in candidate.destinationIdsByDay.entries)
        '${entry.key}': entry.value,
    },
    'protectedScheduleGenesByDay': {
      for (final entry in candidate.protectedScheduleGenesByDay.entries)
        '${entry.key}': entry.value,
    },
    'feasibility': candidate.feasibility.name,
    'objectives': {
      'totalDistanceKm': candidate.objectives.totalDistanceKm,
      'totalTravelMinutes': candidate.objectives.totalTravelMinutes,
      'dailyWorkloadUtilizationVariance':
          candidate.objectives.dailyWorkloadUtilizationVariance,
      'workloadVarianceApplicable':
          candidate.objectives.workloadVarianceApplicable,
    },
    'paretoFront': candidate.paretoFront,
    'qualifiedMandatoryCostTotal': candidate.qualifiedMandatoryCostTotal,
    'mandatoryCostCurrency': candidate.mandatoryCostCurrency,
    'mandatoryCostBudgetBasis': candidate.mandatoryCostBudgetBasis?.name,
    'effectiveMaximumBudget': candidate.effectiveMaximumBudget,
    'qualifiedMandatoryCostItems': candidate.qualifiedMandatoryCostItems
        .map(
          (item) => {
            'id': item.id,
            'component': item.component.name,
            'amount': item.amount,
            'currency': item.currency,
            'pricingUnit': item.pricingUnit?.name,
            'verification': item.verification.name,
            'source': item.source,
            'retrievedAt': item.retrievedAt?.toUtc().toIso8601String(),
            'freshUntil': item.freshUntil?.toUtc().toIso8601String(),
            'quantity': item.quantity,
            'mandatory': item.mandatory,
            'paymentStatus': item.paymentStatus?.name,
            'coveredByPackageId': item.coveredByPackageId,
            'includedComponents': item.includedComponents
                .map((value) => value.name)
                .toList(),
          },
        )
        .toList(),
    'constraints': candidate.constraints.map(_diagnosticToJson).toList(),
    'days': candidate.days
        .map(
          (day) => {
            'dayNumber': day.dayNumber,
            'itineraryDate': day.itineraryDate?.toIso8601String(),
            'destinationIds': day.destinationIds,
            'travelDistanceKm': day.travelDistanceKm,
            'travelMinutes': day.travelMinutes,
            'visitMinutes': day.visitMinutes,
            'flexibleVisitMinutes': day.flexibleVisitMinutes,
            'protectedServiceMinutes': day.protectedServiceMinutes,
            'requiredWaitingMinutes': day.requiredWaitingMinutes,
            'scheduledWorkloadMinutes': day.scheduledWorkloadMinutes,
            'availableCapacityMinutes': day.availableCapacityMinutes,
            'remainingCapacityMinutes': day.remainingCapacityMinutes,
            'utilization': day.utilization,
            'stops': day.stops
                .map(
                  (stop) => {
                    'destinationId': stop.destinationId,
                    'dayNumber': stop.dayNumber,
                    'arrivalMinute': stop.arrivalMinute,
                    'visitStartMinute': stop.visitStartMinute,
                    'visitEndMinute': stop.visitEndMinute,
                    'travelMinutes': stop.travelMinutes,
                    'visitMinutes': stop.visitMinutes,
                    'requiredWaitingMinutes': stop.requiredWaitingMinutes,
                  },
                )
                .toList(),
            'routeLegs': day.routeLegs.map(_routeToJson).toList(),
            'protectedCommitments': day.protectedCommitments
                .map(
                  (event) => {
                    'arrangementId': event.arrangementId,
                    'type': event.type.name,
                    'dayNumber': event.dayNumber,
                    'endpointIdentity': event.endpointIdentity,
                    'arrivalMinute': event.arrivalMinute,
                    'fixedStartMinute': event.fixedStartMinute,
                    'fixedEndMinute': event.fixedEndMinute,
                    'durationMinutes': event.durationMinutes,
                    'requiredWaitingMinutes': event.requiredWaitingMinutes,
                    'diagnostics': event.diagnostics
                        .map(_diagnosticToJson)
                        .toList(),
                  },
                )
                .toList(),
            'accommodationEvents': day.accommodationEvents
                .map(
                  (event) => {
                    'eventId': event.eventId,
                    'reservationId': event.reservationId,
                    'kind': event.kind.name,
                    'dayNumber': event.dayNumber,
                    'endpointIdentity': event.endpointIdentity,
                    'arrivalMinute': event.arrivalMinute,
                    'serviceStartMinute': event.serviceStartMinute,
                    'completionMinute': event.completionMinute,
                    'serviceMinutes': event.serviceMinutes,
                    'requiredWaitingMinutes': event.requiredWaitingMinutes,
                    'semantics': event.semantics.name,
                    'boundaryMinute': event.boundaryMinute,
                    'evidenceSource': event.evidenceSource,
                    'evidenceRetrievedAt': event.evidenceRetrievedAt
                        ?.toUtc()
                        .toIso8601String(),
                    'evidenceFreshUntil': event.evidenceFreshUntil
                        ?.toUtc()
                        .toIso8601String(),
                    'diagnostics': event.diagnostics
                        .map(_diagnosticToJson)
                        .toList(),
                  },
                )
                .toList(),
            'overnightMovements': day.overnightMovements
                .map(
                  (movement) => {
                    'movementId': movement.movementId,
                    'dayNumber': movement.dayNumber,
                    'fromEndpointIdentity': movement.fromEndpointIdentity,
                    'toEndpointIdentity': movement.toEndpointIdentity,
                    'departureMinute': movement.departureMinute,
                    'arrivalMinute': movement.arrivalMinute,
                    'distanceKm': movement.distanceKm,
                    'durationMinutes': movement.durationMinutes,
                    'routeEvidence': movement.routeEvidence == null
                        ? null
                        : _routeToJson(movement.routeEvidence!),
                  },
                )
                .toList(),
            'diagnostics': day.diagnostics.map(_diagnosticToJson).toList(),
            'operatingHoursEvidence': day.operatingHoursEvidence.values
                .map(
                  (evidence) => {
                    'destinationId': evidence.destinationId,
                    'dayNumber': evidence.dayNumber,
                    'itineraryDate': evidence.itineraryDate.toIso8601String(),
                    'status': evidence.status.name,
                    'intervals': evidence.intervals
                        .map(
                          (interval) => {
                            'opensAtMinute': interval.opensAtMinute,
                            'closesAtMinute': interval.closesAtMinute,
                          },
                        )
                        .toList(),
                    'source': evidence.source,
                    'retrievedAt': evidence.retrievedAt
                        ?.toUtc()
                        .toIso8601String(),
                    'freshUntil': evidence.freshUntil
                        ?.toUtc()
                        .toIso8601String(),
                  },
                )
                .toList(),
          },
        )
        .toList(),
  };

  static Map<String, Object?> _routeToJson(PreparedRouteEvidence leg) => {
    'identity': leg.key.toString(),
    'from': leg.from.identity,
    'fromKind': leg.from.kind.name,
    'fromLatitude': leg.from.coordinates.latitude,
    'fromLongitude': leg.from.coordinates.longitude,
    'fromDestinationUuid': leg.from.destinationUuid,
    'to': leg.to.identity,
    'toKind': leg.to.kind.name,
    'toLatitude': leg.to.coordinates.latitude,
    'toLongitude': leg.to.coordinates.longitude,
    'toDestinationUuid': leg.to.destinationUuid,
    'status': leg.status.name,
    'distanceKm': leg.distanceKm,
    'durationMinutes': leg.durationMinutes,
    'mode': leg.mode.name,
    'itineraryDate': leg.itineraryDate.toIso8601String(),
    'assessedAt': leg.assessedAt.toUtc().toIso8601String(),
    'retrievedAt': leg.retrievedAt?.toUtc().toIso8601String(),
    'providerIdentifier': leg.providerIdentifier,
    'providerEndpoint': leg.providerEndpoint?.toString(),
    'routingProfile': leg.routingProfile,
    'qualificationPolicyId': leg.qualificationPolicyId,
    'source': leg.source,
    'reason': leg.reason,
  };

  static Map<String, Object?> _diagnosticToJson(
    MogaConstraintDiagnostic diagnostic,
  ) => {
    'identity': diagnostic.identity,
    'status': diagnostic.status.name,
    'destinationId': diagnostic.destinationId,
    'dayNumber': diagnostic.dayNumber,
    'routeIdentity': diagnostic.routeIdentity,
    'explanation': diagnostic.explanation,
    'observedValue': diagnostic.observedValue,
    'limit': diagnostic.limit,
  };

  bool _isOwnedByCurrentUser(Map<String, dynamic> record) {
    final ownerId = record['ownerId'];
    if (ownerId == null) return true; // Backward-compatible legacy record.
    if (ownerId is! String) {
      throw const FormatException(
        'Local draft ownerId must be a string or null.',
      );
    }
    return _ownerId != null && ownerId == _ownerId;
  }

  Map<String, dynamic> _readRecord(String raw) {
    final decoded = jsonDecode(raw);
    final record = _asMap(decoded, 'local draft record');
    if (record['formatVersion'] != formatVersion) {
      throw FormatException(
        'Unsupported local itinerary draft format version: '
        '${record['formatVersion']}. The stored record was left unchanged.',
      );
    }
    if (record['storageState'] != 'localDraft') {
      throw const FormatException('Record is not a locally saved draft.');
    }
    return record;
  }

  static Map<String, Object?> _draftToJson(ItineraryDraft draft) => {
    'id': draft.id,
    'method': draft.method.name,
    'stage': draft.stage.name,
    'createdAt': draft.createdAt.toIso8601String(),
    'updatedAt': draft.updatedAt.toIso8601String(),
    'trip': _tripToJson(draft.trip),
    'stops': draft.stops.map(_stopToJson).toList(),
    'selectedCircuits': draft.selectedCircuits
        .map(
          (circuit) => {
            'id': circuit.id,
            'name': circuit.name,
            'officialSource': circuit.officialSource,
          },
        )
        .toList(),
    'carsRunReference': draft.carsRunReference?.id,
    'preBookedReservations': draft.preBookedReservations
        .map(_reservationToJson)
        .toList(),
    'completedStops': draft.completedStops
        .map(
          (stop) => {
            'destinationId': stop.destinationId,
            'assignedDay': stop.assignedDay,
            'actualStartedAt': stop.actualStartedAt.toUtc().toIso8601String(),
            'actualCompletedAt': stop.actualCompletedAt
                .toUtc()
                .toIso8601String(),
            'sourceReference': stop.sourceReference,
          },
        )
        .toList(),
  };

  static ItineraryDraft _draftFromJson(Map<String, dynamic> json) {
    final method = _enumByName(PlanningMethod.values, json['method'], 'method');
    final stage = _enumByName(DraftStage.values, json['stage'], 'stage');
    final rawCircuits = json['selectedCircuits'];
    final circuits = rawCircuits == null
        ? const <CircuitReference>[]
        : _asList(rawCircuits, 'selectedCircuits').map((item) {
            final circuit = _asMap(item, 'selected circuit');
            return CircuitReference(
              id: _requiredString(circuit['id'], 'circuit.id'),
              name: _requiredString(circuit['name'], 'circuit.name'),
              officialSource: circuit['officialSource'] as String?,
            );
          }).toList();

    return ItineraryDraft(
      id: _requiredString(json['id'], 'draft.id'),
      method: method,
      stage: stage,
      createdAt: _dateTime(json['createdAt'], 'draft.createdAt'),
      updatedAt: _dateTime(json['updatedAt'], 'draft.updatedAt'),
      trip: _tripFromJson(_asMap(json['trip'], 'trip')),
      stops: _asList(
        json['stops'],
        'stops',
      ).map((item) => _stopFromJson(_asMap(item, 'stop'))).toList(),
      selectedCircuits: circuits,
      carsRunReference: json['carsRunReference'] == null
          ? null
          : CarsRunReference(
              _requiredString(json['carsRunReference'], 'carsRunReference'),
            ),
      preBookedReservations: json['preBookedReservations'] == null
          ? const <PreBookedReservation>[]
          : _asList(json['preBookedReservations'], 'preBookedReservations')
                .map(
                  (item) => _reservationFromJson(_asMap(item, 'reservation')),
                )
                .toList(),
      completedStops: json['completedStops'] == null
          ? const []
          : _asList(json['completedStops'], 'completedStops').map((item) {
              final completion = _asMap(item, 'completed stop');
              return TouristCompletedStop(
                destinationId: _requiredString(
                  completion['destinationId'],
                  'completedStop.destinationId',
                ),
                assignedDay: _requiredInt(
                  completion['assignedDay'],
                  'completedStop.assignedDay',
                ),
                actualStartedAt: _awareDateTime(
                  completion['actualStartedAt'],
                  'completedStop.actualStartedAt',
                ).toUtc(),
                actualCompletedAt: _awareDateTime(
                  completion['actualCompletedAt'],
                  'completedStop.actualCompletedAt',
                ).toUtc(),
                sourceReference: _requiredString(
                  completion['sourceReference'],
                  'completedStop.sourceReference',
                ),
              );
            }).toList(),
    );
  }

  static Map<String, Object?> _reservationToJson(
    PreBookedReservation reservation,
  ) => {
    'id': reservation.id,
    'type': reservation.type.name,
    'nameSnapshot': reservation.nameSnapshot,
    'otherDescription': reservation.otherDescription,
    'establishmentId': reservation.establishmentId,
    'destinationId': reservation.destinationId,
    'locationSnapshot': reservation.locationSnapshot,
    'latitude': reservation.latitude,
    'longitude': reservation.longitude,
    'locationSource': reservation.locationSource.name,
    'appointmentTime': reservation.appointmentTime == null
        ? null
        : {
            'startsAt': reservation.appointmentTime!.startsAt
                .toUtc()
                .toIso8601String(),
            'suppliedAs': reservation.appointmentTime!.suppliedAs.name,
            'suppliedEndsAt': reservation.appointmentTime!.suppliedEndsAt
                ?.toUtc()
                .toIso8601String(),
            'suppliedDurationSeconds':
                reservation.appointmentTime!.suppliedDurationSeconds,
            'timeZone': reservationScheduleTimeZone,
          },
    'accommodationStay': reservation.accommodationStay == null
        ? null
        : {
            'checkInDate': reservation.accommodationStay!.checkInDate
                .toIso8601String(),
            'checkOutDate': reservation.accommodationStay!.checkOutDate
                .toIso8601String(),
            'checkInTime': reservation.accommodationStay!.checkInTime,
            'checkOutTime': reservation.accommodationStay!.checkOutTime,
            'overnightLocationSnapshot':
                reservation.accommodationStay!.overnightLocationSnapshot,
            'timeZone': reservationScheduleTimeZone,
          },
    'notes': reservation.notes,
    'verificationLabel': reservationVerificationLabel,
    'extensionHistory': reservation.extensionHistory
        .map(_extensionRevisionToJson)
        .toList(),
    'createdAt': reservation.createdAt.toUtc().toIso8601String(),
    'updatedAt': reservation.updatedAt.toUtc().toIso8601String(),
  };

  static PreBookedReservation _reservationFromJson(Map<String, dynamic> json) {
    if (json['verificationLabel'] != null &&
        json['verificationLabel'] != reservationVerificationLabel) {
      throw const FormatException('Unsupported Pre-Booked verification label.');
    }
    final appointmentJson = json['appointmentTime'] == null
        ? null
        : _asMap(json['appointmentTime'], 'reservation.appointmentTime');
    final stayJson = json['accommodationStay'] == null
        ? null
        : _asMap(json['accommodationStay'], 'reservation.accommodationStay');
    if (appointmentJson != null &&
        appointmentJson['timeZone'] != reservationScheduleTimeZone) {
      throw const FormatException(
        'Unsupported appointment schedule time zone.',
      );
    }
    if (stayJson != null &&
        stayJson['timeZone'] != reservationScheduleTimeZone) {
      throw const FormatException('Unsupported accommodation time zone.');
    }
    return PreBookedReservation(
      id: _requiredString(json['id'], 'reservation.id'),
      type: _enumByName(
        PreBookedReservationType.values,
        json['type'],
        'reservation.type',
      ),
      nameSnapshot: _requiredString(
        json['nameSnapshot'],
        'reservation.nameSnapshot',
      ),
      otherDescription: json['otherDescription'] as String?,
      establishmentId: json['establishmentId'] as String?,
      destinationId: json['destinationId'] as String?,
      locationSnapshot: json['locationSnapshot'] as String?,
      latitude: _nullableDouble(json['latitude'], 'reservation.latitude'),
      longitude: _nullableDouble(json['longitude'], 'reservation.longitude'),
      locationSource: _enumByName(
        ReservationLocationSource.values,
        json['locationSource'],
        'reservation.locationSource',
      ),
      appointmentTime: appointmentJson == null
          ? null
          : ReservationAppointmentTime(
              startsAt: _awareDateTime(
                appointmentJson['startsAt'],
                'reservation.startsAt',
              ),
              suppliedAs: _enumByName(
                AppointmentTimeInputKind.values,
                appointmentJson['suppliedAs'],
                'reservation.suppliedAs',
              ),
              suppliedEndsAt: appointmentJson['suppliedEndsAt'] == null
                  ? null
                  : _awareDateTime(
                      appointmentJson['suppliedEndsAt'],
                      'reservation.suppliedEndsAt',
                    ),
              suppliedDurationSeconds: _nullableInt(
                appointmentJson['suppliedDurationSeconds'],
                'reservation.suppliedDurationSeconds',
              ),
            ),
      accommodationStay: stayJson == null
          ? null
          : ReservationAccommodationStay(
              checkInDate: ReservationLocalDate.parse(
                _requiredString(stayJson['checkInDate'], 'checkInDate'),
              ),
              checkOutDate: ReservationLocalDate.parse(
                _requiredString(stayJson['checkOutDate'], 'checkOutDate'),
              ),
              checkInTime: stayJson['checkInTime'] as String?,
              checkOutTime: stayJson['checkOutTime'] as String?,
              overnightLocationSnapshot:
                  stayJson['overnightLocationSnapshot'] as String?,
            ),
      notes: json['notes'] as String?,
      createdAt: _awareDateTime(json['createdAt'], 'reservation.createdAt'),
      updatedAt: _awareDateTime(json['updatedAt'], 'reservation.updatedAt'),
      extensionHistory: json['extensionHistory'] == null
          ? const <PreBookedExtensionRevision>[]
          : _asList(json['extensionHistory'], 'reservation.extensionHistory')
                .map(
                  (item) => _extensionRevisionFromJson(
                    _asMap(item, 'reservation extension revision'),
                  ),
                )
                .toList(),
    );
  }

  static Map<String, Object?> _extensionRevisionToJson(
    PreBookedExtensionRevision revision,
  ) => {
    'revisionId': revision.revisionId,
    'sequence': revision.sequence,
    'kind': revision.kind.name,
    'reportedAt': revision.reportedAt.toUtc().toIso8601String(),
    'itineraryDraftId': revision.itineraryDraftId,
    'originalTiming': _timingSnapshotToJson(revision.originalTiming),
    'previousEffectiveTiming': _timingSnapshotToJson(
      revision.previousEffectiveTiming,
    ),
    'reportedTiming': _timingSnapshotToJson(revision.reportedTiming),
    'reason': revision.reason,
    'provenance': reservationVerificationLabel,
  };

  static PreBookedExtensionRevision _extensionRevisionFromJson(
    Map<String, dynamic> json,
  ) {
    if (json['provenance'] != reservationVerificationLabel) {
      throw const FormatException(
        'Extension revisions must retain tourist-reported provenance.',
      );
    }
    return PreBookedExtensionRevision(
      revisionId: _requiredString(json['revisionId'], 'revision.revisionId'),
      sequence: _requiredInt(json['sequence'], 'revision.sequence'),
      kind: _enumByName(
        ReservationExtensionKind.values,
        json['kind'],
        'revision.kind',
      ),
      reportedAt: _awareDateTime(json['reportedAt'], 'revision.reportedAt'),
      itineraryDraftId: _requiredString(
        json['itineraryDraftId'],
        'revision.itineraryDraftId',
      ),
      originalTiming: _timingSnapshotFromJson(
        _asMap(json['originalTiming'], 'revision.originalTiming'),
      ),
      previousEffectiveTiming: _timingSnapshotFromJson(
        _asMap(
          json['previousEffectiveTiming'],
          'revision.previousEffectiveTiming',
        ),
      ),
      reportedTiming: _timingSnapshotFromJson(
        _asMap(json['reportedTiming'], 'revision.reportedTiming'),
      ),
      reason: json['reason'] as String?,
    );
  }

  static Map<String, Object?> _timingSnapshotToJson(
    ReservationTimingSnapshot snapshot,
  ) => {
    'appointmentTime': snapshot.appointmentTime == null
        ? null
        : {
            'startsAt': snapshot.appointmentTime!.startsAt
                .toUtc()
                .toIso8601String(),
            'suppliedAs': snapshot.appointmentTime!.suppliedAs.name,
            'suppliedEndsAt': snapshot.appointmentTime!.suppliedEndsAt
                ?.toUtc()
                .toIso8601String(),
            'suppliedDurationSeconds':
                snapshot.appointmentTime!.suppliedDurationSeconds,
            'timeZone': reservationScheduleTimeZone,
          },
    'accommodationStay': snapshot.accommodationStay == null
        ? null
        : {
            'checkInDate': snapshot.accommodationStay!.checkInDate
                .toIso8601String(),
            'checkOutDate': snapshot.accommodationStay!.checkOutDate
                .toIso8601String(),
            'checkInTime': snapshot.accommodationStay!.checkInTime,
            'checkOutTime': snapshot.accommodationStay!.checkOutTime,
            'overnightLocationSnapshot':
                snapshot.accommodationStay!.overnightLocationSnapshot,
            'timeZone': reservationScheduleTimeZone,
          },
  };

  static ReservationTimingSnapshot _timingSnapshotFromJson(
    Map<String, dynamic> json,
  ) {
    final appointment = json['appointmentTime'] == null
        ? null
        : _asMap(json['appointmentTime'], 'revision.appointmentTime');
    final stay = json['accommodationStay'] == null
        ? null
        : _asMap(json['accommodationStay'], 'revision.accommodationStay');
    if (appointment != null &&
        appointment['timeZone'] != reservationScheduleTimeZone) {
      throw const FormatException(
        'Unsupported revision appointment time zone.',
      );
    }
    if (stay != null && stay['timeZone'] != reservationScheduleTimeZone) {
      throw const FormatException(
        'Unsupported revision accommodation time zone.',
      );
    }
    return ReservationTimingSnapshot(
      appointmentTime: appointment == null
          ? null
          : ReservationAppointmentTime(
              startsAt: _awareDateTime(
                appointment['startsAt'],
                'revision.appointment.startsAt',
              ),
              suppliedAs: _enumByName(
                AppointmentTimeInputKind.values,
                appointment['suppliedAs'],
                'revision.appointment.suppliedAs',
              ),
              suppliedEndsAt: appointment['suppliedEndsAt'] == null
                  ? null
                  : _awareDateTime(
                      appointment['suppliedEndsAt'],
                      'revision.appointment.suppliedEndsAt',
                    ),
              suppliedDurationSeconds: _nullableInt(
                appointment['suppliedDurationSeconds'],
                'revision.appointment.suppliedDurationSeconds',
              ),
            ),
      accommodationStay: stay == null
          ? null
          : ReservationAccommodationStay(
              checkInDate: ReservationLocalDate.parse(
                _requiredString(stay['checkInDate'], 'revision.checkInDate'),
              ),
              checkOutDate: ReservationLocalDate.parse(
                _requiredString(stay['checkOutDate'], 'revision.checkOutDate'),
              ),
              checkInTime: stay['checkInTime'] as String?,
              checkOutTime: stay['checkOutTime'] as String?,
              overnightLocationSnapshot:
                  stay['overnightLocationSnapshot'] as String?,
            ),
    );
  }

  static Map<String, Object?> _tripToJson(TripConfiguration trip) => {
    'startDate': trip.startDate?.toIso8601String(),
    'durationDays': trip.durationDays,
    'availableHoursPerDay': trip.availableHoursPerDay,
    'dailyStartMinute': trip.dailyStartMinute,
    'budgetMinimum': trip.budgetMinimum,
    'budgetMaximum': trip.budgetMaximum,
    'budgetBasis': trip.budgetBasis?.name,
    'currency': trip.currency,
    'totalGroupSize': trip.totalGroupSize,
    'childrenCount': trip.childrenCount,
    'eldersCount': trip.eldersCount,
    'origin': trip.origin == null
        ? null
        : {
            'latitude': trip.origin!.latitude,
            'longitude': trip.origin!.longitude,
            'label': trip.origin!.label,
          },
    'travelMode': trip.travelMode?.name,
    'requiredTransfers': trip.requiredTransfers
        .map(
          (transfer) => {
            'fromDestinationId': transfer.fromDestinationId,
            'toDestinationId': transfer.toDestinationId,
            'kind': transfer.kind.name,
          },
        )
        .toList(),
  };

  static TripConfiguration _tripFromJson(Map<String, dynamic> json) {
    final originJson = json['origin'];
    final origin = originJson == null
        ? null
        : _asMap(originJson, 'trip.origin');
    final transfersJson = json['requiredTransfers'];
    final transfers = transfersJson == null
        ? const <RequiredTransfer>[]
        : _asList(transfersJson, 'requiredTransfers').map((item) {
            final transfer = _asMap(item, 'required transfer');
            return RequiredTransfer(
              fromDestinationId: _requiredString(
                transfer['fromDestinationId'],
                'transfer.fromDestinationId',
              ),
              toDestinationId: _requiredString(
                transfer['toDestinationId'],
                'transfer.toDestinationId',
              ),
              kind: _enumByName(
                RequiredTransferKind.values,
                transfer['kind'],
                'transfer.kind',
              ),
            );
          }).toList();

    return TripConfiguration(
      startDate: json['startDate'] == null
          ? null
          : _dateTime(json['startDate'], 'trip.startDate'),
      durationDays: _requiredInt(json['durationDays'], 'trip.durationDays'),
      availableHoursPerDay: _requiredInt(
        json['availableHoursPerDay'],
        'trip.availableHoursPerDay',
      ),
      dailyStartMinute: json['dailyStartMinute'] == null
          ? null
          : _requiredInt(json['dailyStartMinute'], 'trip.dailyStartMinute'),
      budgetMinimum: _nullableDouble(json['budgetMinimum'], 'budgetMinimum'),
      budgetMaximum: _nullableDouble(json['budgetMaximum'], 'budgetMaximum'),
      budgetBasis: json['budgetBasis'] == null
          ? null
          : _enumByName(BudgetBasis.values, json['budgetBasis'], 'budgetBasis'),
      currency: json['currency'] as String?,
      totalGroupSize: _nullableInt(json['totalGroupSize'], 'totalGroupSize'),
      childrenCount: _nullableInt(json['childrenCount'], 'childrenCount'),
      eldersCount: _nullableInt(json['eldersCount'], 'eldersCount'),
      origin: origin == null
          ? null
          : TripOrigin(
              latitude: _requiredDouble(origin['latitude'], 'origin.latitude'),
              longitude: _requiredDouble(
                origin['longitude'],
                'origin.longitude',
              ),
              label: origin['label'] as String?,
            ),
      travelMode: json['travelMode'] == null
          ? null
          : _enumByName(
              PreferredTravelMode.values,
              json['travelMode'],
              'travelMode',
            ),
      requiredTransfers: transfers,
    );
  }

  static Map<String, Object?> _stopToJson(DraftStop stop) => {
    'destinationId': stop.destinationId,
    'selectionOrder': stop.selectionOrder,
    'assignedDay': stop.assignedDay,
    'selectedActivityIds': stop.selectedActivityIds,
    'isIncluded': stop.isIncluded,
    'provenance': stop.provenance
        .map(
          (source) => {
            'kind': source.kind.name,
            'sourceId': source.sourceId,
            'sourceName': source.sourceName,
          },
        )
        .toList(),
    'destination': _destinationToJson(stop.destination),
  };

  static DraftStop _stopFromJson(Map<String, dynamic> json) {
    final provenance = _asList(json['provenance'], 'stop.provenance').map((
      item,
    ) {
      final source = _asMap(item, 'stop provenance');
      return StopProvenance(
        kind: _enumByName(
          StopProvenanceKind.values,
          source['kind'],
          'provenance.kind',
        ),
        sourceId: source['sourceId'] as String?,
        sourceName: source['sourceName'] as String?,
      );
    }).toSet();
    final activityIds = json['selectedActivityIds'] == null
        ? const <String>[]
        : _asList(json['selectedActivityIds'], 'selectedActivityIds')
              .map((value) => _requiredString(value, 'selectedActivityId'))
              .toList();

    return DraftStop(
      destinationId: _requiredString(json['destinationId'], 'destinationId'),
      destination: _destinationFromJson(
        _asMap(json['destination'], 'stop.destination'),
      ),
      selectionOrder: _requiredInt(json['selectionOrder'], 'selectionOrder'),
      assignedDay: _nullableInt(json['assignedDay'], 'assignedDay'),
      provenance: provenance,
      selectedActivityIds: activityIds,
      isIncluded: json['isIncluded'] as bool? ?? true,
    );
  }

  static Map<String, Object?> _destinationToJson(
    DestinationDisplaySnapshot destination,
  ) => {
    'id': destination.id,
    'name': destination.name,
    'location': destination.location,
    'category': destination.category,
    'categoryId': destination.categoryId,
    'latitude': destination.latitude,
    'longitude': destination.longitude,
    'visitDurationMinutes': destination.visitDurationMinutes,
    'entrancePriceRaw': _jsonValue(destination.entrancePrice.rawValue),
    'recordSource': destination.recordSource.name,
    'isActive': destination.isActive,
    'isVerified': destination.isVerified,
    'hasUsableCoordinates': destination.hasUsableCoordinates,
    'hasUsableVisitDuration': destination.hasUsableVisitDuration,
  };

  static DestinationDisplaySnapshot _destinationFromJson(
    Map<String, dynamic> json,
  ) => DestinationDisplaySnapshot(
    id: _requiredString(json['id'], 'destination.id'),
    name: _requiredString(json['name'], 'destination.name'),
    location: _requiredString(json['location'], 'destination.location'),
    category: _requiredString(json['category'], 'destination.category'),
    categoryId: json['categoryId'] as String?,
    latitude: _requiredDouble(json['latitude'], 'destination.latitude'),
    longitude: _requiredDouble(json['longitude'], 'destination.longitude'),
    visitDurationMinutes: _requiredInt(
      json['visitDurationMinutes'],
      'destination.visitDurationMinutes',
    ),
    entrancePrice: PriceInfo.fromRaw(json['entrancePriceRaw']),
    recordSource: _enumByName(
      DestinationRecordSource.values,
      json['recordSource'],
      'destination.recordSource',
    ),
    isActive: json['isActive'] as bool? ?? false,
    isVerified: json['isVerified'] as bool? ?? false,
    hasUsableCoordinates: json['hasUsableCoordinates'] as bool? ?? false,
    hasUsableVisitDuration: json['hasUsableVisitDuration'] as bool? ?? false,
  );

  static Object? _jsonValue(Object? value) {
    if (value == null || value is String || value is bool) return value;
    if (value is num && value.isFinite) return value;
    throw FormatException(
      'Unsupported local draft value type: ${value.runtimeType}.',
    );
  }

  static Map<String, dynamic> _asMap(Object? value, String label) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw FormatException('$label must be an object.');
  }

  static List<Object?> _asList(Object? value, String label) {
    if (value is List) return List<Object?>.from(value);
    throw FormatException('$label must be a list.');
  }

  static String _requiredString(Object? value, String label) {
    if (value is String) return value;
    throw FormatException('$label must be a string.');
  }

  static int _requiredInt(Object? value, String label) {
    if (value is int) return value;
    throw FormatException('$label must be an integer.');
  }

  static int? _nullableInt(Object? value, String label) =>
      value == null ? null : _requiredInt(value, label);

  static double _requiredDouble(Object? value, String label) {
    if (value is num && value.isFinite) return value.toDouble();
    throw FormatException('$label must be a finite number.');
  }

  static double? _nullableDouble(Object? value, String label) =>
      value == null ? null : _requiredDouble(value, label);

  static DateTime _dateTime(Object? value, String label) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw FormatException('$label must be an ISO-8601 datetime.');
  }

  static DateTime _awareDateTime(Object? value, String label) {
    if (value is! String || !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value)) {
      throw FormatException('$label must include an explicit timezone offset.');
    }
    return _dateTime(value, label).toUtc();
  }

  static T _enumByName<T extends Enum>(
    List<T> values,
    Object? value,
    String label,
  ) {
    if (value is String) {
      for (final item in values) {
        if (item.name == value) return item;
      }
    }
    throw FormatException('$label contains an unknown value: $value.');
  }
}

/// Shared versioned payload codec for local and server draft repositories.
///
/// Version 1 is the representation already used by the Hive store. Keeping
/// both storage paths on this codec preserves legacy local drafts and avoids
/// maintaining a second Pre-Booked or circuit serializer.
class ItineraryDraftJsonCodec {
  static const int currentVersion = LocalItineraryDraftStore.formatVersion;

  const ItineraryDraftJsonCodec._();

  static Map<String, Object?> encode(ItineraryDraft draft) =>
      LocalItineraryDraftStore._draftToJson(draft);

  static ItineraryDraft decode(
    Map<String, dynamic> json, {
    required int version,
  }) {
    if (version != currentVersion) {
      throw FormatException('Unsupported itinerary draft version: $version.');
    }
    return LocalItineraryDraftStore._draftFromJson(json);
  }
}

class LocalAcceptedItineraryRecord {
  final ItineraryDraft draft;
  final DateTime acceptedAt;
  final String revision;
  final Map<String, dynamic> qualifiedResult;
  final List<Map<String, dynamic>> recoveryHistory;

  const LocalAcceptedItineraryRecord({
    required this.draft,
    required this.acceptedAt,
    required this.revision,
    required this.qualifiedResult,
    this.recoveryHistory = const [],
  });

  String get id => '${draft.id}:$revision';
}

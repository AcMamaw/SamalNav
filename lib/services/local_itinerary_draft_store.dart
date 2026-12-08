import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/destination_record.dart';
import '../models/draft_persistence_status.dart';
import '../models/itinerary_draft.dart';
import '../models/pre_booked_reservation.dart';
import '../models/price_info.dart';

/// Stores editable, unoptimized itinerary drafts on this device only.
///
/// This uses its own Hive box so local edits cannot be confused with the
/// synchronized-record snapshots stored by the offline cache service.
class LocalItineraryDraftStore {
  static const String boxName = 'samal_nav_local_itinerary_drafts_v1';
  static const int formatVersion = 1;
  static const String _keyPrefix = 'draft:';

  final Box<String> _box;
  final String? _ownerId;

  LocalItineraryDraftStore({required Box<String> box, String? ownerId})
    : _box = box,
      _ownerId = ownerId;

  static Future<LocalItineraryDraftStore> open() async =>
      LocalItineraryDraftStore(
        box: await Hive.openBox<String>(boxName),
        ownerId: Supabase.instance.client.auth.currentUser?.id,
      );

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
    await _box.put('$_keyPrefix${draft.id}', jsonEncode(record));
    return DraftPersistenceStatus.savedLocally;
  }

  List<ItineraryDraft> readDrafts() {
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

  ItineraryDraft? readDraft(String draftId) {
    final raw = _box.get('$_keyPrefix$draftId');
    if (raw == null) return null;
    final record = _readRecord(raw);
    if (!_isOwnedByCurrentUser(record)) return null;
    return _draftFromJson(_asMap(record['draft'], 'draft'));
  }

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

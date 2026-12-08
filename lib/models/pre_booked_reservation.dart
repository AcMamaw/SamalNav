import 'dart:math';

/// Tourist-reported information about an arrangement made outside SAMAL NAV.
/// This value does not indicate that the external arrangement was verified.
enum PreBookedReservationType { accommodation, activity, dining, other }

enum ReservationLocationSource { unknown, directory, touristEntered }

enum ReservationEstablishmentSource { directory, touristEntered }

enum AppointmentTimeInputKind { startOnly, endTime, duration }

enum ReservationExtensionKind { planned, actual }

/// The four approved feasibility labels. This is a result vocabulary only;
/// this model does not calculate itinerary feasibility.
enum ReservationFeasibilityState {
  feasible,
  partiallyFeasible,
  infeasible,
  unknown,
}

const reservationScheduleTimeZone = 'Asia/Manila';
const reservationVerificationLabel = 'Tourist-Reported/Not Externally Verified';

/// A valid date without time-zone conversion, for accommodation stay dates.
class ReservationLocalDate implements Comparable<ReservationLocalDate> {
  final int year;
  final int month;
  final int day;

  ReservationLocalDate({
    required this.year,
    required this.month,
    required this.day,
  }) {
    final normalized = DateTime.utc(year, month, day);
    if (normalized.year != year ||
        normalized.month != month ||
        normalized.day != day) {
      throw ArgumentError('Reservation date is not a valid calendar date.');
    }
  }

  factory ReservationLocalDate.parse(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) {
      throw FormatException('Reservation date must use YYYY-MM-DD.', value);
    }
    try {
      return ReservationLocalDate(
        year: int.parse(match[1]!),
        month: int.parse(match[2]!),
        day: int.parse(match[3]!),
      );
    } on ArgumentError {
      throw FormatException(
        'Reservation date is not a valid calendar date.',
        value,
      );
    }
  }

  String toIso8601String() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(ReservationLocalDate other) =>
      (year * 10000 + month * 100 + day) -
      (other.year * 10000 + other.month * 100 + other.day);

  @override
  bool operator ==(Object other) =>
      other is ReservationLocalDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

/// One tourist-supplied appointment interval input.
///
/// Timestamps are stored as UTC instants. The associated local scheduling
/// context is Asia/Manila. The supplied input is retained as supplied; the
/// calculated counterpart is exposed separately and is never persisted as if
/// the tourist supplied it.
class ReservationAppointmentTime {
  final DateTime startsAt;
  final AppointmentTimeInputKind suppliedAs;
  final DateTime? suppliedEndsAt;
  final int? suppliedDurationSeconds;

  ReservationAppointmentTime({
    required this.startsAt,
    required this.suppliedAs,
    this.suppliedEndsAt,
    this.suppliedDurationSeconds,
  }) {
    if (!startsAt.isUtc) {
      throw ArgumentError(
        'Appointment timestamps must be timezone-aware UTC instants.',
      );
    }
    switch (suppliedAs) {
      case AppointmentTimeInputKind.startOnly:
        if (suppliedEndsAt != null || suppliedDurationSeconds != null) {
          throw ArgumentError(
            'Start-only input cannot include an end or duration.',
          );
        }
        break;
      case AppointmentTimeInputKind.endTime:
        if (suppliedEndsAt == null || suppliedDurationSeconds != null) {
          throw ArgumentError(
            'End-time input must contain only the supplied end.',
          );
        }
        if (!suppliedEndsAt!.isUtc || !suppliedEndsAt!.isAfter(startsAt)) {
          throw ArgumentError('Supplied end must be a later UTC instant.');
        }
        break;
      case AppointmentTimeInputKind.duration:
        if (suppliedDurationSeconds == null || suppliedEndsAt != null) {
          throw ArgumentError(
            'Duration input must contain only the supplied duration.',
          );
        }
        if (suppliedDurationSeconds! <= 0) {
          throw ArgumentError('Supplied duration must be positive.');
        }
        break;
    }
  }

  bool get hasCompleteDuration =>
      suppliedAs != AppointmentTimeInputKind.startOnly;

  DateTime? get derivedEndAt => switch (suppliedAs) {
    AppointmentTimeInputKind.duration => startsAt.add(
      Duration(seconds: suppliedDurationSeconds!),
    ),
    _ => null,
  };

  Duration? get derivedDuration => switch (suppliedAs) {
    AppointmentTimeInputKind.endTime => suppliedEndsAt!.difference(startsAt),
    AppointmentTimeInputKind.duration => Duration(
      seconds: suppliedDurationSeconds!,
    ),
    AppointmentTimeInputKind.startOnly => null,
  };

  /// End instant for interval checks; null means duration evidence is absent.
  DateTime? get intervalEnd => suppliedEndsAt ?? derivedEndAt;
}

/// Snapshot of the tourist-supplied timing representation. A revision stores
/// the exact input kind and supplied value; derived counterparts are not
/// rewritten as if they were supplied by the tourist.
class ReservationTimingSnapshot {
  final ReservationAppointmentTime? appointmentTime;
  final ReservationAccommodationStay? accommodationStay;

  const ReservationTimingSnapshot({
    this.appointmentTime,
    this.accommodationStay,
  });

  bool get hasTiming => appointmentTime != null || accommodationStay != null;

  bool sameAs(ReservationTimingSnapshot other) {
    final a = appointmentTime;
    final b = other.appointmentTime;
    final firstStay = accommodationStay;
    final secondStay = other.accommodationStay;
    final sameAppointment = a == null || b == null
        ? a == null && b == null
        : a.startsAt == b.startsAt &&
              a.suppliedAs == b.suppliedAs &&
              a.suppliedEndsAt == b.suppliedEndsAt &&
              a.suppliedDurationSeconds == b.suppliedDurationSeconds;
    final sameStay = firstStay == null || secondStay == null
        ? firstStay == null && secondStay == null
        : firstStay.checkInDate == secondStay.checkInDate &&
              firstStay.checkOutDate == secondStay.checkOutDate &&
              firstStay.checkInTime == secondStay.checkInTime &&
              firstStay.checkOutTime == secondStay.checkOutTime &&
              firstStay.overnightLocationSnapshot ==
                  secondStay.overnightLocationSnapshot;
    return sameAppointment && sameStay;
  }
}

/// Append-only tourist-reported extension entry. It is not provider-confirmed
/// and does not modify the arrangement or accepted itinerary by itself.
class PreBookedExtensionRevision {
  final String revisionId;
  final int sequence;
  final ReservationExtensionKind kind;
  final DateTime reportedAt;
  final String itineraryDraftId;
  final ReservationTimingSnapshot originalTiming;
  final ReservationTimingSnapshot previousEffectiveTiming;
  final ReservationTimingSnapshot reportedTiming;
  final String? reason;

  PreBookedExtensionRevision({
    required this.revisionId,
    required this.sequence,
    required this.kind,
    required this.reportedAt,
    required this.itineraryDraftId,
    required this.originalTiming,
    required this.previousEffectiveTiming,
    required this.reportedTiming,
    this.reason,
  }) {
    if (revisionId.trim().isEmpty || sequence < 1) {
      throw ArgumentError(
        'Extension revision identity and sequence are required.',
      );
    }
    if (!reportedAt.isUtc) {
      throw ArgumentError('Extension report time must be a UTC instant.');
    }
    if (itineraryDraftId.trim().isEmpty ||
        !originalTiming.hasTiming ||
        !previousEffectiveTiming.hasTiming ||
        !reportedTiming.hasTiming) {
      throw ArgumentError(
        'Extension revision timing and draft context are required.',
      );
    }
  }
}

/// A continuous accommodation stay. Dates are Asia/Manila calendar dates and
/// optional times remain unset unless supplied.
class ReservationAccommodationStay {
  final ReservationLocalDate checkInDate;
  final ReservationLocalDate checkOutDate;
  final String? checkInTime;
  final String? checkOutTime;
  final String? overnightLocationSnapshot;

  ReservationAccommodationStay({
    required this.checkInDate,
    required this.checkOutDate,
    this.checkInTime,
    this.checkOutTime,
    this.overnightLocationSnapshot,
  }) {
    if (checkOutDate.compareTo(checkInDate) <= 0) {
      throw ArgumentError('Check-out date must be after check-in date.');
    }
    _validateLocalTime(checkInTime, 'checkInTime');
    _validateLocalTime(checkOutTime, 'checkOutTime');
  }

  static void _validateLocalTime(String? value, String field) {
    if (value != null &&
        !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value)) {
      throw ArgumentError('$field must use 24-hour HH:mm local time.');
    }
  }
}

class ReservationFeasibilityAssessment {
  final String reservationId;
  final ReservationFeasibilityState state;
  final List<String> reasons;
  final DateTime assessedAt;

  ReservationFeasibilityAssessment({
    required this.reservationId,
    required this.state,
    required Iterable<String> reasons,
    required this.assessedAt,
  }) : reasons = List.unmodifiable(reasons);
}

/// Immutable local record for an external reservation commitment.
class PreBookedReservation {
  final String id;
  final PreBookedReservationType type;
  final String nameSnapshot;
  final String? otherDescription;
  final String? establishmentId;
  final String? destinationId;
  final String? locationSnapshot;
  final double? latitude;
  final double? longitude;
  final ReservationLocationSource locationSource;
  final ReservationAppointmentTime? appointmentTime;
  final ReservationAccommodationStay? accommodationStay;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<PreBookedExtensionRevision> extensionHistory;

  PreBookedReservation({
    String? id,
    required this.type,
    required this.nameSnapshot,
    this.otherDescription,
    this.establishmentId,
    this.destinationId,
    this.locationSnapshot,
    this.latitude,
    this.longitude,
    this.locationSource = ReservationLocationSource.unknown,
    this.appointmentTime,
    this.accommodationStay,
    this.notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<PreBookedExtensionRevision> extensionHistory = const [],
  }) : id = id ?? _newLocalId(),
       createdAt = (createdAt ?? DateTime.now().toUtc()).toUtc(),
       updatedAt = (updatedAt ?? createdAt ?? DateTime.now().toUtc()).toUtc(),
       extensionHistory = List.unmodifiable(extensionHistory) {
    final errors = validate();
    if (errors.isNotEmpty) throw ArgumentError(errors.join(' '));
  }

  String get verificationLabel => reservationVerificationLabel;

  ReservationEstablishmentSource get establishmentSource =>
      establishmentId != null || destinationId != null
      ? ReservationEstablishmentSource.directory
      : ReservationEstablishmentSource.touristEntered;

  PreBookedReservation withUpdatedAt(DateTime timestamp) =>
      PreBookedReservation(
        id: id,
        type: type,
        nameSnapshot: nameSnapshot,
        otherDescription: otherDescription,
        establishmentId: establishmentId,
        destinationId: destinationId,
        locationSnapshot: locationSnapshot,
        latitude: latitude,
        longitude: longitude,
        locationSource: locationSource,
        appointmentTime: appointmentTime,
        accommodationStay: accommodationStay,
        notes: notes,
        createdAt: createdAt,
        updatedAt: timestamp,
        extensionHistory: extensionHistory,
      );

  /// Latest tourist-reported timing for reassessment. The accepted timing on
  /// this reservation remains unchanged until a separate itinerary proposal is
  /// explicitly reviewed and applied.
  ReservationTimingSnapshot get effectiveReportedTiming =>
      extensionHistory.isEmpty
      ? ReservationTimingSnapshot(
          appointmentTime: appointmentTime,
          accommodationStay: accommodationStay,
        )
      : extensionHistory.last.reportedTiming;

  PreBookedReservation appendExtensionRevision({
    required String itineraryDraftId,
    required ReservationExtensionKind kind,
    required ReservationTimingSnapshot reportedTiming,
    required DateTime reportedAt,
    String? reason,
    String? revisionId,
  }) {
    if (type == PreBookedReservationType.accommodation &&
        (reportedTiming.accommodationStay == null ||
            reportedTiming.appointmentTime != null)) {
      throw ArgumentError(
        'Accommodation extensions must preserve a continuous stay snapshot.',
      );
    }
    if (type != PreBookedReservationType.accommodation &&
        (reportedTiming.appointmentTime == null ||
            reportedTiming.accommodationStay != null)) {
      throw ArgumentError(
        'Appointment extensions must preserve an appointment time snapshot.',
      );
    }
    final current = ReservationTimingSnapshot(
      appointmentTime: appointmentTime,
      accommodationStay: accommodationStay,
    );
    final original = extensionHistory.isEmpty
        ? current
        : extensionHistory.first.originalTiming;
    final previous = extensionHistory.isEmpty
        ? current
        : extensionHistory.last.reportedTiming;
    final nextRevision = PreBookedExtensionRevision(
      revisionId: revisionId ?? _newLocalId(),
      sequence: extensionHistory.length + 1,
      kind: kind,
      reportedAt: reportedAt.toUtc(),
      itineraryDraftId: itineraryDraftId,
      originalTiming: original,
      previousEffectiveTiming: previous,
      reportedTiming: reportedTiming,
      reason: reason,
    );
    return PreBookedReservation(
      id: id,
      type: type,
      nameSnapshot: nameSnapshot,
      otherDescription: otherDescription,
      establishmentId: establishmentId,
      destinationId: destinationId,
      locationSnapshot: locationSnapshot,
      latitude: latitude,
      longitude: longitude,
      locationSource: locationSource,
      appointmentTime: appointmentTime,
      accommodationStay: accommodationStay,
      notes: notes,
      createdAt: createdAt,
      updatedAt: reportedAt,
      extensionHistory: [...extensionHistory, nextRevision],
    );
  }

  /// Structural validation only. It does not assess itinerary feasibility.
  List<String> validate() {
    final errors = <String>[];
    if (id.trim().isEmpty) {
      errors.add('Reservation identifier must not be empty.');
    }
    final revisionIds = <String>{};
    final baseTiming = ReservationTimingSnapshot(
      appointmentTime: appointmentTime,
      accommodationStay: accommodationStay,
    );
    for (var index = 0; index < extensionHistory.length; index++) {
      final revision = extensionHistory[index];
      if (!revisionIds.add(revision.revisionId)) {
        errors.add('Extension revision identities must be unique.');
      }
      if (revision.sequence != index + 1) {
        errors.add('Extension revision sequence must be contiguous.');
      }
      if (index > 0 &&
          !revision.previousEffectiveTiming.sameAs(
            extensionHistory[index - 1].reportedTiming,
          )) {
        errors.add('Extension revisions must append from the prior report.');
      }
      if (index == 0 &&
          (!revision.originalTiming.sameAs(baseTiming) ||
              !revision.previousEffectiveTiming.sameAs(baseTiming))) {
        errors.add(
          'The first extension revision must retain the accepted original timing.',
        );
      }
      if (index > 0 &&
          revision.reportedAt.isBefore(
            extensionHistory[index - 1].reportedAt,
          )) {
        errors.add('Extension report timestamps must follow revision order.');
      }
      for (final timing in [
        revision.originalTiming,
        revision.previousEffectiveTiming,
        revision.reportedTiming,
      ]) {
        final isAccommodation =
            timing.accommodationStay != null && timing.appointmentTime == null;
        final isAppointment =
            timing.appointmentTime != null && timing.accommodationStay == null;
        if (type == PreBookedReservationType.accommodation
            ? !isAccommodation
            : !isAppointment) {
          errors.add(
            'Extension timing kind must match the protected arrangement type.',
          );
          break;
        }
      }
      if (revision.itineraryDraftId.trim().isEmpty) {
        errors.add('Extension revision requires its itinerary identity.');
      }
    }
    if (nameSnapshot.trim().isEmpty) {
      errors.add('Reservation or establishment name is required.');
    }
    if (establishmentId != null && !_isUuid(establishmentId!)) {
      errors.add('Linked establishment identifier must be a UUID.');
    }
    if (destinationId != null && !_isUuid(destinationId!)) {
      errors.add('Linked destination identifier must be a UUID.');
    }
    if (type == PreBookedReservationType.other &&
        (otherDescription == null || otherDescription!.trim().isEmpty)) {
      errors.add('Other reservations require a description.');
    }
    if (type != PreBookedReservationType.other && otherDescription != null) {
      errors.add('Other description is only valid for Other reservations.');
    }
    if ((latitude == null) != (longitude == null)) {
      errors.add('Reservation coordinates must be supplied as a pair.');
    }
    if (latitude != null &&
        (!latitude!.isFinite || latitude! < -90 || latitude! > 90)) {
      errors.add('Reservation latitude is invalid.');
    }
    if (longitude != null &&
        (!longitude!.isFinite || longitude! < -180 || longitude! > 180)) {
      errors.add('Reservation longitude is invalid.');
    }
    if (latitude != null &&
        locationSource == ReservationLocationSource.unknown) {
      errors.add('Reservation coordinates require a known source.');
    }
    if ((latitude == null || longitude == null) &&
        locationSource == ReservationLocationSource.touristEntered &&
        (locationSnapshot == null || locationSnapshot!.trim().isEmpty)) {
      errors.add('Tourist-entered location requires a location snapshot.');
    }
    if (type == PreBookedReservationType.accommodation) {
      if (accommodationStay == null) {
        errors.add('Accommodation requires check-in and check-out dates.');
      }
      if (appointmentTime != null) {
        errors.add(
          'Accommodation uses a continuous stay, not appointment time.',
        );
      }
    } else if (accommodationStay != null) {
      errors.add('Accommodation stay fields are only valid for Accommodation.');
    }
    return List.unmodifiable(errors);
  }
}

class ReservationOverlap {
  final String firstReservationId;
  final String secondReservationId;

  const ReservationOverlap(this.firstReservationId, this.secondReservationId);
}

class ReservationOverlapAssessment {
  final List<ReservationOverlap> knownOverlaps;
  final List<String> unassessedReservationIds;

  ReservationOverlapAssessment({
    required Iterable<ReservationOverlap> knownOverlaps,
    required Iterable<String> unassessedReservationIds,
  }) : knownOverlaps = List.unmodifiable(knownOverlaps),
       unassessedReservationIds = List.unmodifiable(unassessedReservationIds);
}

bool _isUuid(String value) => RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
).hasMatch(value);

/// Finds known overlaps without treating missing timing as zero or conflict.
/// Appointment instants and accommodation calendar-date intervals are checked
/// separately; route reachability is not assessed here.
List<ReservationOverlap> findKnownReservationOverlaps(
  Iterable<PreBookedReservation> reservations,
) => assessReservationOverlaps(reservations).knownOverlaps;

/// Returns known overlaps separately from records whose missing or mixed
/// scheduling evidence prevents a complete overlap assessment.
ReservationOverlapAssessment assessReservationOverlaps(
  Iterable<PreBookedReservation> reservations,
) {
  final values = reservations.toList();
  final overlaps = <ReservationOverlap>[];
  final unassessedIds = <String>{};
  for (final reservation in values) {
    if (reservation.type != PreBookedReservationType.accommodation &&
        reservation.appointmentTime?.intervalEnd == null) {
      unassessedIds.add(reservation.id);
    }
  }
  for (var i = 0; i < values.length; i++) {
    for (var j = i + 1; j < values.length; j++) {
      final first = values[i];
      final second = values[j];
      final firstTime = first.appointmentTime;
      final secondTime = second.appointmentTime;
      if (firstTime != null && secondTime != null) {
        final firstEnd = firstTime.intervalEnd;
        final secondEnd = secondTime.intervalEnd;
        if (firstEnd != null &&
            secondEnd != null &&
            firstTime.startsAt.isBefore(secondEnd) &&
            secondTime.startsAt.isBefore(firstEnd)) {
          overlaps.add(ReservationOverlap(first.id, second.id));
        }
      }
      final firstStay = first.accommodationStay;
      final secondStay = second.accommodationStay;
      if ((firstStay == null) != (secondStay == null)) {
        // Calendar dates and UTC appointment instants are distinct inputs;
        // cross-kind overlap requires an approved date/time conversion rule.
        unassessedIds
          ..add(first.id)
          ..add(second.id);
      }
      if (firstStay != null &&
          secondStay != null &&
          firstStay.checkInDate.compareTo(secondStay.checkOutDate) < 0 &&
          secondStay.checkInDate.compareTo(firstStay.checkOutDate) < 0) {
        overlaps.add(ReservationOverlap(first.id, second.id));
      }
    }
  }
  return ReservationOverlapAssessment(
    knownOverlaps: overlaps,
    unassessedReservationIds: unassessedIds,
  );
}

String _newLocalId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

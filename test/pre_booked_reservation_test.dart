import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';

void main() {
  group('PreBookedReservation structural contract', () {
    test('supports each approved reservation type', () {
      final accommodation = _reservation(
        type: PreBookedReservationType.accommodation,
        accommodationStay: ReservationAccommodationStay(
          checkInDate: ReservationLocalDate.parse('2026-12-10'),
          checkOutDate: ReservationLocalDate.parse('2026-12-12'),
        ),
      );
      final activity = _reservation(type: PreBookedReservationType.activity);
      final dining = _reservation(type: PreBookedReservationType.dining);
      final other = _reservation(
        type: PreBookedReservationType.other,
        otherDescription: 'Private tour arrangement',
      );

      expect([
        accommodation.type,
        activity.type,
        dining.type,
        other.type,
      ], PreBookedReservationType.values);
      expect(accommodation.accommodationStay!.checkInTime, isNull);
      expect(activity.verificationLabel, reservationVerificationLabel);
    });

    test('Other requires a nonempty description', () {
      expect(
        () => _reservation(
          type: PreBookedReservationType.other,
          otherDescription: '  ',
        ),
        throwsArgumentError,
      );
      expect(
        () => _reservation(
          type: PreBookedReservationType.activity,
          otherDescription: 'misclassified',
        ),
        throwsArgumentError,
      );
    });

    test('off-directory snapshots and paired coordinates are retained', () {
      final reservation = _reservation(
        locationSnapshot: 'Kaputian, Samal Island',
        latitude: 7.0,
        longitude: 125.7,
        locationSource: ReservationLocationSource.touristEntered,
      );
      expect(reservation.establishmentId, isNull);
      expect(
        reservation.establishmentSource,
        ReservationEstablishmentSource.touristEntered,
      );
      expect(reservation.locationSnapshot, 'Kaputian, Samal Island');
      expect(reservation.latitude, 7.0);
      expect(reservation.longitude, 125.7);
    });

    test('rejects incomplete or invalid coordinates', () {
      expect(() => _reservation(latitude: 7.0), throwsArgumentError);
      expect(
        () => _reservation(
          latitude: 91,
          longitude: 125,
          locationSource: ReservationLocationSource.directory,
        ),
        throwsArgumentError,
      );
    });

    test('start-only time remains valid and incomplete', () {
      final schedule = ReservationAppointmentTime(
        startsAt: DateTime.utc(2026, 12, 10, 10),
        suppliedAs: AppointmentTimeInputKind.startOnly,
      );
      expect(schedule.hasCompleteDuration, isFalse);
      expect(schedule.intervalEnd, isNull);
      expect(schedule.derivedDuration, isNull);
    });

    test('supplied duration derives an end without changing its source', () {
      final schedule = ReservationAppointmentTime(
        startsAt: DateTime.utc(2026, 12, 10, 10),
        suppliedAs: AppointmentTimeInputKind.duration,
        suppliedDurationSeconds: 5400,
      );
      expect(schedule.suppliedEndsAt, isNull);
      expect(schedule.derivedEndAt, DateTime.utc(2026, 12, 10, 11, 30));
      expect(schedule.intervalEnd, schedule.derivedEndAt);
    });

    test(
      'rejects invalid appointment intervals without inventing duration',
      () {
        expect(
          () => ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 12, 10, 10),
            suppliedAs: AppointmentTimeInputKind.endTime,
            suppliedEndsAt: DateTime.utc(2026, 12, 10, 10),
          ),
          throwsArgumentError,
        );
        expect(
          () => ReservationAppointmentTime(
            startsAt: DateTime.utc(2026, 12, 10, 10),
            suppliedAs: AppointmentTimeInputKind.duration,
            suppliedDurationSeconds: 0,
          ),
          throwsArgumentError,
        );
        expect(
          () => ReservationAppointmentTime(
            startsAt: DateTime(2026, 12, 10, 10),
            suppliedAs: AppointmentTimeInputKind.startOnly,
          ),
          throwsArgumentError,
        );
      },
    );

    test('accommodation dates remain date-only and ordered', () {
      expect(
        ReservationLocalDate.parse('2026-12-10').toIso8601String(),
        '2026-12-10',
      );
      expect(
        () => ReservationAccommodationStay(
          checkInDate: ReservationLocalDate.parse('2026-12-10'),
          checkOutDate: ReservationLocalDate.parse('2026-12-10'),
        ),
        throwsArgumentError,
      );
      expect(
        () => ReservationLocalDate.parse('2026-02-30'),
        throwsFormatException,
      );
    });

    test('detects overlaps using half-open intervals', () {
      final first = _reservation(
        id: 'first',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 10),
          suppliedAs: AppointmentTimeInputKind.endTime,
          suppliedEndsAt: DateTime.utc(2026, 12, 10, 11),
        ),
      );
      final adjacent = _reservation(
        id: 'adjacent',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 11),
          suppliedAs: AppointmentTimeInputKind.endTime,
          suppliedEndsAt: DateTime.utc(2026, 12, 10, 12),
        ),
      );
      final overlapping = _reservation(
        id: 'overlap',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 10, 30),
          suppliedAs: AppointmentTimeInputKind.endTime,
          suppliedEndsAt: DateTime.utc(2026, 12, 10, 11, 30),
        ),
      );
      final startOnly = _reservation(
        id: 'start-only',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 10, 15),
          suppliedAs: AppointmentTimeInputKind.startOnly,
        ),
      );

      expect(findKnownReservationOverlaps([first, adjacent]), isEmpty);
      expect(
        findKnownReservationOverlaps([
          first,
          overlapping,
        ]).single.firstReservationId,
        'first',
      );
      expect(findKnownReservationOverlaps([first, startOnly]), isEmpty);
      final incomplete = assessReservationOverlaps([first, startOnly]);
      expect(incomplete.knownOverlaps, isEmpty);
      expect(incomplete.unassessedReservationIds, contains('start-only'));
      expect(
        assessReservationOverlaps([
          first,
          _reservation(id: 'missing-time'),
        ]).unassessedReservationIds,
        contains('missing-time'),
      );
    });

    test(
      'feasibility labels can represent unknown without scoring evidence',
      () {
        final assessment = ReservationFeasibilityAssessment(
          reservationId: 'reservation',
          state: ReservationFeasibilityState.unknown,
          reasons: const ['Duration or route evidence is missing.'],
          assessedAt: DateTime.utc(2026, 12, 3),
        );
        expect(assessment.state, ReservationFeasibilityState.unknown);
        expect(assessment.reasons, hasLength(1));
      },
    );
  });
}

PreBookedReservation _reservation({
  String? id,
  PreBookedReservationType type = PreBookedReservationType.activity,
  String? otherDescription,
  String? locationSnapshot,
  double? latitude,
  double? longitude,
  ReservationLocationSource locationSource = ReservationLocationSource.unknown,
  ReservationAppointmentTime? appointmentTime,
  ReservationAccommodationStay? accommodationStay,
}) => PreBookedReservation(
  id: id,
  type: type,
  nameSnapshot: 'Tourist-reported reservation',
  otherDescription: otherDescription,
  locationSnapshot: locationSnapshot,
  latitude: latitude,
  longitude: longitude,
  locationSource: locationSource,
  appointmentTime: appointmentTime,
  accommodationStay: accommodationStay,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

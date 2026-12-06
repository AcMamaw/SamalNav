import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/public_establishment_record.dart';
import 'package:samal_nav/screens/tourist_screens/pre_booked_reservations_page.dart';
import 'package:samal_nav/services/establishment_directory_repository.dart';

const _establishmentId = '11111111-1111-4111-8111-111111111111';
final _record = PublicEstablishmentRecord(
  id: _establishmentId,
  name: 'Qualified Test Lodge',
  address: 'Test location snapshot',
  latitude: 7.11,
  longitude: 125.71,
  publicationState: EstablishmentListingState.published,
  accreditationState: EstablishmentAccreditationState.accredited,
  verificationState: EstablishmentVerificationState.verified,
  activityState: EstablishmentActivityState.active,
  source: PublicEstablishmentSource.syntheticFixture,
  retrievedAt: DateTime.utc(2026, 12, 1),
);

class _TestPolicy implements EstablishmentQualificationPolicy {
  const _TestPolicy();

  @override
  EstablishmentQualificationDecision qualify(PublicEstablishmentRecord _) =>
      const EstablishmentQualificationDecision(
        EstablishmentQualificationStatus.eligible,
        'synthetic test policy',
      );
}

void main() {
  testWidgets('selecting directory establishment stores ID and snapshots', (
    tester,
  ) async {
    final repository = InMemoryEstablishmentDirectoryRepository(
      records: [_record],
      qualificationPolicy: const _TestPolicy(),
    );
    List<PreBookedReservation>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push(
                  MaterialPageRoute<List<PreBookedReservation>>(
                    builder: (_) => PreBookedReservationsPage(
                      establishmentDirectoryRepository: repository,
                    ),
                  ),
                );
              },
              child: const Text('Open manager'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open manager'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_prebooked_reservation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prebooked_establishment')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Qualified Test Lodge').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('prebooked_start_date')),
      '2026-12-20',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_start_time')),
      '10:00',
    );
    await tester.ensureVisible(
      find.byKey(const Key('save_prebooked_reservation')),
    );
    await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('continue_with_prebooked')));
    await tester.pumpAndSettle();

    expect(result, hasLength(1));
    expect(result!.single.establishmentId, _establishmentId);
    expect(result!.single.nameSnapshot, 'Qualified Test Lodge');
    expect(result!.single.locationSnapshot, 'Test location snapshot');
    expect(result!.single.latitude, 7.11);
    expect(result!.single.locationSource, ReservationLocationSource.directory);
    expect(
      result!.single.appointmentTime!.startsAt,
      DateTime.utc(2026, 12, 20, 2),
    );
  });

  testWidgets(
    'unavailable listing preserves existing identifier and snapshots',
    (tester) async {
      final original = PreBookedReservation(
        id: '22222222-2222-4222-8222-222222222222',
        type: PreBookedReservationType.activity,
        nameSnapshot: 'Former Directory Name',
        establishmentId: _establishmentId,
        locationSnapshot: 'Former location snapshot',
        latitude: 7.12,
        longitude: 125.72,
        locationSource: ReservationLocationSource.directory,
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 20, 2),
          suppliedAs: AppointmentTimeInputKind.startOnly,
        ),
      );
      final repository = InMemoryEstablishmentDirectoryRepository(
        records: const [],
      );
      List<PreBookedReservation>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push(
                    MaterialPageRoute<List<PreBookedReservation>>(
                      builder: (_) => PreBookedReservationsPage(
                        reservations: [original],
                        establishmentDirectoryRepository: repository,
                      ),
                    ),
                  );
                },
                child: const Text('Open manager'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open manager'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Directory listing unavailable; saved details retained.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Unavailable establishment'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('save_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('continue_with_prebooked')));
      await tester.pumpAndSettle();

      expect(result, hasLength(1));
      expect(result!.single.id, original.id);
      expect(result!.single.establishmentId, _establishmentId);
      expect(result!.single.nameSnapshot, original.nameSnapshot);
      expect(result!.single.locationSnapshot, original.locationSnapshot);
      expect(result!.single.latitude, original.latitude);
      expect(
        result!.single.locationSource,
        ReservationLocationSource.directory,
      );
    },
  );

  testWidgets(
    'filtered destination preserves its ID and snapshot unless changed',
    (tester) async {
      const destinationId = '33333333-3333-4333-8333-333333333333';
      final original = PreBookedReservation(
        id: '44444444-4444-4444-8444-444444444444',
        type: PreBookedReservationType.activity,
        nameSnapshot: 'Old Destination Snapshot',
        destinationId: destinationId,
        locationSnapshot: 'Old destination location',
        latitude: 7.13,
        longitude: 125.73,
        locationSource: ReservationLocationSource.directory,
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 20, 2),
          suppliedAs: AppointmentTimeInputKind.startOnly,
        ),
      );
      List<PreBookedReservation>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push(
                    MaterialPageRoute<List<PreBookedReservation>>(
                      builder: (_) =>
                          PreBookedReservationsPage(reservations: [original]),
                    ),
                  );
                },
                child: const Text('Open manager'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open manager'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Unavailable destination'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('save_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('continue_with_prebooked')));
      await tester.pumpAndSettle();

      expect(result, hasLength(1));
      expect(result!.single.id, original.id);
      expect(result!.single.destinationId, destinationId);
      expect(result!.single.nameSnapshot, original.nameSnapshot);
      expect(result!.single.locationSnapshot, original.locationSnapshot);
      expect(result!.single.latitude, original.latitude);
      expect(result!.single.locationSource, original.locationSource);
    },
  );
}

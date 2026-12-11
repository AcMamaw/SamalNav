import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/screens/tourist_screens/pre_booked_reservations_page.dart';

void main() {
  testWidgets('Pre-Booked overview fits phone, tablet, and desktop widths', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        MaterialApp(home: PreBookedReservationsPage(key: ValueKey(width))),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No Pre-Booked arrangements added.'),
        findsOneWidget,
        reason: 'width=$width',
      );
      expect(
        find.byKey(const Key('continue_without_prebooked')),
        findsOneWidget,
        reason: 'width=$width',
      );
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reservations are optional and can be continued without', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PreBookedReservationsPage()),
    );
    expect(find.text('No Pre-Booked arrangements added.'), findsOneWidget);
    expect(find.byKey(const Key('continue_without_prebooked')), findsOneWidget);
    expect(find.byKey(const Key('continue_with_prebooked')), findsOneWidget);
  });

  testWidgets('Other start-only record can be added, edited, and removed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PreBookedReservationsPage()),
    );
    await _tapAdd(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('prebooked_type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('prebooked_name')),
      'Harbor Inn',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_other_description')),
      'Tourist-reported dinner arrangement',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_start_date')),
      '2026-12-20',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_start_time')),
      '19:30',
    );
    await tester.ensureVisible(
      find.byKey(const Key('save_prebooked_reservation')),
    );
    await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
    await tester.pumpAndSettle();

    expect(find.text('Harbor Inn'), findsOneWidget);
    expect(
      find.byKey(const Key('prebooked_incomplete_schedule')),
      findsOneWidget,
    );
    final itemBeforeEdit = tester
        .widget<ListTile>(find.byType(ListTile).last)
        .key;
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('prebooked_notes')));
    await tester.enterText(
      find.byKey(const Key('prebooked_notes')),
      'Bring confirmation email',
    );
    await tester.ensureVisible(
      find.byKey(const Key('save_prebooked_reservation')),
    );
    await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
    await tester.pumpAndSettle();
    final itemAfterEdit = tester
        .widget<ListTile>(find.byType(ListTile).last)
        .key;
    expect(itemAfterEdit, itemBeforeEdit);

    await tester.tap(find.byTooltip('Remove from itinerary'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('will not cancel your actual reservation'),
      findsOneWidget,
    );
    await tester.tap(find.text('Remove from itinerary'));
    await tester.pumpAndSettle();
    expect(find.text('Harbor Inn'), findsNothing);
  });

  testWidgets('accommodation keeps date-only check-in and check-out', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PreBookedReservationsPage()),
    );
    await _tapAdd(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prebooked_type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accommodation').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('prebooked_name')),
      'Island Stay',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_check_in_date')),
      '2026-12-21',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_check_out_date')),
      '2026-12-23',
    );
    await tester.ensureVisible(
      find.byKey(const Key('save_prebooked_reservation')),
    );
    await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
    await tester.pumpAndSettle();

    expect(find.textContaining('2026-12-21 to 2026-12-23'), findsOneWidget);
    expect(find.byKey(const Key('prebooked_check_in_date')), findsNothing);
  });

  testWidgets('activity and dining entries can be stored together', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PreBookedReservationsPage()),
    );
    for (final (type, name) in [
      (PreBookedReservationType.activity, 'Snorkeling'),
      (PreBookedReservationType.dining, 'Harbor Dinner'),
    ]) {
      await _tapAdd(tester);
      await tester.pumpAndSettle();
      if (type == PreBookedReservationType.dining) {
        await tester.tap(find.byKey(const Key('prebooked_type')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dining').last);
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byKey(const Key('prebooked_name')), name);
      await tester.enterText(
        find.byKey(const Key('prebooked_start_date')),
        '2026-12-20',
      );
      await tester.enterText(
        find.byKey(const Key('prebooked_start_time')),
        '12:00',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save_prebooked_reservation')),
      );
      await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
      await tester.pumpAndSettle();
    }

    expect(find.text('Snorkeling'), findsOneWidget);
    expect(find.text('Harbor Dinner'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsNWidgets(2));
  });

  testWidgets(
    'directory destination can be selected without inventing a UUID',
    (tester) async {
      const destination = DestinationRecord(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Turtle Island',
        location: 'Samal Island',
        lat: 7.1,
        lng: 125.7,
        category: 'Nature',
        rating: null,
        status: 'active',
        isVerified: true,
        source: DestinationRecordSource.database,
        hasUsableCoordinates: true,
        hasUsableVisitDuration: true,
      );
      const unverifiedDestination = DestinationRecord(
        id: '22222222-2222-4222-8222-222222222222',
        name: 'Unverified Beach',
        location: 'Samal Island',
        lat: 7.2,
        lng: 125.8,
        category: 'Nature',
        rating: null,
        status: 'active',
        isVerified: false,
        source: DestinationRecordSource.database,
        hasUsableCoordinates: true,
        hasUsableVisitDuration: true,
      );
      const fallbackDestination = DestinationRecord(
        id: '33333333-3333-4333-8333-333333333333',
        name: 'Fallback Beach',
        location: 'Samal Island',
        lat: 7.3,
        lng: 125.9,
        category: 'Nature',
        rating: null,
        status: 'active',
        isVerified: true,
        source: DestinationRecordSource.fallback,
        hasUsableCoordinates: true,
        hasUsableVisitDuration: true,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: PreBookedReservationsPage(
            destinations: [
              destination,
              unverifiedDestination,
              fallbackDestination,
            ],
          ),
        ),
      );
      await _tapAdd(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('prebooked_destination')));
      await tester.pumpAndSettle();
      expect(find.text('Unverified Beach'), findsNothing);
      expect(find.text('Fallback Beach'), findsNothing);
      await tester.tap(find.text('Turtle Island').last);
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

      expect(find.text('Turtle Island'), findsOneWidget);
    },
  );

  testWidgets('end-time appointment accepts an explicit next-day end date', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PreBookedReservationsPage()),
    );
    await _tapAdd(tester);
    await tester.enterText(
      find.byKey(const Key('prebooked_name')),
      'Overnight activity',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_start_date')),
      '2026-12-20',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_start_time')),
      '23:00',
    );
    await tester.ensureVisible(find.byKey(const Key('prebooked_time_kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prebooked_time_kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End time supplied').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('prebooked_end_date')));
    await tester.enterText(
      find.byKey(const Key('prebooked_end_date')),
      '2026-12-21',
    );
    await tester.enterText(
      find.byKey(const Key('prebooked_end_time')),
      '01:00',
    );
    await tester.ensureVisible(
      find.byKey(const Key('save_prebooked_reservation')),
    );
    await tester.tap(find.byKey(const Key('save_prebooked_reservation')));
    await tester.pumpAndSettle();

    expect(find.textContaining('ends 2026-12-21 01:00'), findsOneWidget);
    expect(
      find.byKey(const Key('prebooked_incomplete_schedule')),
      findsNothing,
    );
  });
}

Future<void> _tapAdd(WidgetTester tester) async {
  final finder = find.byKey(const Key('add_prebooked_reservation'));
  await tester.scrollUntilVisible(
    finder,
    120,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/establishment.dart';
import 'package:samal_nav/screens/establishment_owner_screens/establishment_dashboard.dart';

void main() {
  Future<void> pumpOwnerDashboard(
    WidgetTester tester, {
    required Future<List<Establishment>> Function() load,
    bool authorized = true,
    double width = 390,
    String? Function()? currentOwnerId,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: EstablishmentDashboard(
          loadEstablishments: load,
          authorizeOwner: (_) async => authorized,
          currentOwnerId: currentOwnerId ?? () => 'owner-user',
          signOut: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('rejects access when the role guard denies the account', (
    tester,
  ) async {
    await pumpOwnerDashboard(
      tester,
      load: () async => [establishment('secret-id', 'Private Resort')],
      authorized: false,
    );

    expect(find.text('Private Resort'), findsNothing);
    expect(find.text('Your workspace'), findsNothing);
  });

  testWidgets('shows a truthful empty state when owner has no establishments', (
    tester,
  ) async {
    await pumpOwnerDashboard(tester, load: () async => const []);

    expect(find.text('No establishment linked'), findsOneWidget);
    expect(
      find.textContaining('Contact an authorized administrator'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('shows a retryable load failure without displaying zero stats', (
    tester,
  ) async {
    await pumpOwnerDashboard(
      tester,
      load: () async => throw StateError('fixture failure'),
    );

    expect(find.text('Establishments unavailable'), findsOneWidget);
    expect(
      find.text('Establishments could not be loaded. Try again.'),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets(
    'single establishment uses UUID-backed record and supported status',
    (tester) async {
      await pumpOwnerDashboard(
        tester,
        load: () async => [
          establishment('uuid-a', 'Coastal Lodge', verified: true),
        ],
      );

      expect(find.text('Coastal Lodge'), findsWidgets);
      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('Accreditation unavailable'), findsOneWidget);
      expect(find.text('Public listing status unavailable'), findsOneWidget);
      expect(find.text('uuid-a'), findsNothing);
    },
  );

  testWidgets('multiple establishments switch by stable UUID identity', (
    tester,
  ) async {
    await pumpOwnerDashboard(
      tester,
      load: () async => [
        establishment('uuid-a', 'North Shore'),
        establishment('uuid-b', 'South Shore', verified: true),
      ],
    );

    expect(find.text('North Shore'), findsWidgets);
    await tester.tap(find.byKey(const Key('owner-establishment-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('South Shore').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('owner-selected-name')), findsOneWidget);
    expect(
      (tester.widget<Text>(find.byKey(const Key('owner-selected-name'))).data),
      'South Shore',
    );
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('unknown verification is not shown as not verified', (
    tester,
  ) async {
    await pumpOwnerDashboard(
      tester,
      load: () async => [
        establishment('uuid-unknown', 'Status Missing', verified: null),
      ],
    );

    expect(find.text('Verification status unavailable'), findsOneWidget);
    expect(find.text('Not verified'), findsNothing);
    expect(find.text('Accreditation unavailable'), findsOneWidget);
    expect(find.text('Active status unavailable'), findsOneWidget);
    expect(find.text('Public listing status unavailable'), findsOneWidget);
  });

  testWidgets('filters records outside the signed-in owner scope', (
    tester,
  ) async {
    await pumpOwnerDashboard(
      tester,
      load: () async => [
        establishment('uuid-a', 'My Establishment'),
        establishment('uuid-foreign', 'Another Owner', ownerId: 'other-owner'),
      ],
    );

    expect(find.text('My Establishment'), findsWidgets);
    expect(find.text('Another Owner'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets(
    'clears loaded records if the signed-in account changes mid-load',
    (tester) async {
      var accountId = 'owner-user';
      await pumpOwnerDashboard(
        tester,
        currentOwnerId: () => accountId,
        load: () async {
          accountId = 'different-account';
          return [establishment('uuid-a', 'Old Account Listing')];
        },
      );

      expect(find.text('Old Account Listing'), findsNothing);
      expect(find.text('Your workspace'), findsNothing);
    },
  );

  testWidgets(
    'does not expose booking, payment, or tourist-private arrangements',
    (tester) async {
      await pumpOwnerDashboard(
        tester,
        load: () async => [establishment('uuid-a', 'Coastal Lodge')],
      );

      expect(find.text('Bookings'), findsNothing);
      expect(find.text('Payments'), findsNothing);
      expect(find.text('Manage Tourist Bookings'), findsNothing);
      expect(find.text('Pre-Booked'), findsNothing);
      expect(find.text('Mark as paid'), findsNothing);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Cancel'), findsNothing);
    },
  );

  testWidgets('management modules report missing authorized services', (
    tester,
  ) async {
    await pumpOwnerDashboard(
      tester,
      load: () async => [establishment('uuid-a', 'Coastal Lodge')],
    );

    await tester.tap(find.text('Activities'));
    await tester.pumpAndSettle();
    expect(find.text('Activity management'), findsOneWidget);
    expect(
      find.textContaining('authorized owner-scoped activity service'),
      findsOneWidget,
    );

    await tester.tap(find.text('Reviews'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Owner-scoped review access is not available in the current verified application contract.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('dashboard remains usable at mobile tablet and desktop widths', (
    tester,
  ) async {
    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      await pumpOwnerDashboard(
        tester,
        width: width,
        load: () async => [
          establishment('uuid-a', 'A Long Samal Island Establishment Name'),
          establishment('uuid-b', 'Second Establishment'),
        ],
      );

      expect(find.text('Your workspace'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'viewport $width');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

Establishment establishment(
  String id,
  String name, {
  bool? verified = false,
  String ownerId = 'owner-user',
  String? address = 'Samal Island',
}) => Establishment(
  id: id,
  ownerId: ownerId,
  name: name,
  address: address,
  category: 'Resort',
  isVerified: verified,
);

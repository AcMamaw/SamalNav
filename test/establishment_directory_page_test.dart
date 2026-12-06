import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/public_establishment_record.dart';
import 'package:samal_nav/screens/tourist_screens/establishment_directory_page.dart';
import 'package:samal_nav/screens/tourist_screens/plan_page.dart';
import 'package:samal_nav/services/establishment_directory_repository.dart';

final _listing = PublicEstablishmentRecord(
  id: 'synthetic-1',
  name: 'Synthetic Island Inn',
  description: 'Synthetic test fixture.',
  category: 'Accommodation',
  address: 'Synthetic public address',
  publicPhone: '09000000000',
  latitude: 7.1,
  longitude: 125.7,
  publicationState: EstablishmentListingState.published,
  accreditationState: EstablishmentAccreditationState.accredited,
  verificationState: EstablishmentVerificationState.verified,
  activityState: EstablishmentActivityState.active,
  source: PublicEstablishmentSource.syntheticFixture,
  retrievedAt: DateTime.utc(2026, 12, 1),
);

class _EligiblePolicy implements EstablishmentQualificationPolicy {
  const _EligiblePolicy();

  @override
  EstablishmentQualificationDecision qualify(PublicEstablishmentRecord _) =>
      const EstablishmentQualificationDecision(
        EstablishmentQualificationStatus.eligible,
        'synthetic test policy',
      );
}

void main() {
  testWidgets('lists and opens only injected qualified public listing', (
    tester,
  ) async {
    final repository = InMemoryEstablishmentDirectoryRepository(
      records: [_listing],
      qualificationPolicy: const _EligiblePolicy(),
    );
    await tester.pumpWidget(
      MaterialApp(home: EstablishmentDirectoryPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Synthetic Island Inn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('establishment_synthetic-1')));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic public address'), findsOneWidget);
    expect(find.text('09000000000'), findsOneWidget);
    expect(find.textContaining('does not create bookings'), findsNothing);
    expect(
      find.textContaining('No external arrangement is confirmed'),
      findsOneWidget,
    );
  });

  testWidgets('unknown qualification and unavailable repository fail closed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: EstablishmentDirectoryPage()),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('establishment_directory_unavailable')),
      findsOneWidget,
    );
    expect(find.text('Synthetic Island Inn'), findsNothing);
  });

  testWidgets('eligible empty result has an explicit empty state', (
    tester,
  ) async {
    final repository = InMemoryEstablishmentDirectoryRepository(
      records: const [],
      qualificationPolicy: const _EligiblePolicy(),
    );
    await tester.pumpWidget(
      MaterialApp(home: EstablishmentDirectoryPage(repository: repository)),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('establishment_directory_empty')),
      findsOneWidget,
    );
  });

  testWidgets('tourist planning page opens the injected directory', (
    tester,
  ) async {
    final repository = InMemoryEstablishmentDirectoryRepository(
      records: [_listing],
      qualificationPolicy: const _EligiblePolicy(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PlanPage(
          destinationLoader: () async => const [],
          establishmentDirectoryRepository: repository,
        ),
      ),
    );
    // PlanPage owns a repeating animation, so pump bounded frames instead of
    // waiting for the whole route tree to become idle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('open_establishment_directory')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Synthetic Island Inn'), findsOneWidget);
  });
}

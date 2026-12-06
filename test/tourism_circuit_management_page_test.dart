import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/app_role.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/screens/admin_screens/tourism_circuit_management_page.dart';
import 'package:samal_nav/services/tourism_circuit_repository.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _admin = CircuitManagementActor(
  userId: 'admin-test',
  role: AppRole.administrator,
);

DestinationRecord _destination(String id, String name) => DestinationRecord(
  id: id,
  name: name,
  location: 'Samal Island',
  lat: 7,
  lng: 125,
  category: 'Beach',
  rating: null,
  status: 'active',
  isVerified: true,
  source: DestinationRecordSource.database,
  hasUsableCoordinates: true,
  hasUsableVisitDuration: true,
  averageStayMinutes: 60,
  rawEntranceFee: 0,
);

void main() {
  late InMemoryTourismCircuitRepository repository;
  final destinations = [
    _destination(_a, 'Beach A'),
    _destination(_b, 'Falls B'),
  ];

  setUp(() {
    repository = InMemoryTourismCircuitRepository(
      destinationIds: () => destinations.map((item) => item.id).toSet(),
    );
  });

  testWidgets('administrator creates, orders, and publishes a circuit', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TourismCircuitManagementPage(
          repository: repository,
          destinations: destinations,
          actor: _admin,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Development catalogue only'), findsOneWidget);
    await tester.tap(find.byKey(const Key('create_tourism_circuit')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('circuit_name')),
      'North Coast',
    );
    await tester.enterText(
      find.byKey(const Key('circuit_description')),
      'A geographic grouping for tourists.',
    );
    await tester.tap(find.byKey(const Key('circuit_destination_$_a')));
    await tester.tap(find.byKey(const Key('circuit_destination_$_b')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_tourism_circuit')));
    await tester.pumpAndSettle();

    final created = (await repository.listAll()).single;
    expect(created.name, 'North Coast');
    expect(created.destinationIds, [_a, _b]);
    expect(created.isPublished, isFalse);
    await tester.tap(find.byKey(Key('admin_circuit_${created.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Beach A'), findsOneWidget);
    expect(find.text('Falls B'), findsOneWidget);
    await tester.tap(find.byKey(Key('toggle_publish_${created.id}')));
    await tester.pumpAndSettle();
    expect((await repository.listPublished()).single.id, created.id);
  });

  testWidgets('unauthorized role cannot create through the admin interface', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TourismCircuitManagementPage(
          repository: repository,
          destinations: destinations,
          actor: const CircuitManagementActor(
            userId: 'tourist-test',
            role: AppRole.tourist,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('create_tourism_circuit')),
    );
    expect(button.onPressed, isNull);
    expect(await repository.listAll(), isEmpty);
  });
}

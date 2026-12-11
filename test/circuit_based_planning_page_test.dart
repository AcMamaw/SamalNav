import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/circuit_planning_draft_builder.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/tourism_circuit.dart';
import 'package:samal_nav/screens/tourist_screens/circuit_based_planning_page.dart';
import 'package:samal_nav/screens/tourist_screens/plan_page.dart';
import 'package:samal_nav/services/tourism_circuit_repository.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _c = '33333333-3333-4333-8333-333333333333';
const _d = '44444444-4444-4444-8444-444444444444';
const _north = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _coast = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

DestinationRecord _destination(String id, String name, double latitude) =>
    DestinationRecord(
      id: id,
      name: name,
      location: 'Samal Island',
      lat: latitude,
      lng: 125.7,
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

TourismCircuit _circuit(String id, String name, List<String> destinationIds) =>
    TourismCircuit(
      id: id,
      name: name,
      description: '$name geographic grouping',
      destinationIds: destinationIds,
      publicationState: TourismCircuitPublicationState.published,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

TripConfiguration _trip({int days = 1}) => TripConfiguration(
  startDate: DateTime(2026, 12, 10),
  durationDays: days,
  availableHoursPerDay: 7,
  budgetMinimum: 100,
  budgetMaximum: 800,
  budgetBasis: BudgetBasis.totalGroup,
  currency: 'PHP',
  totalGroupSize: 3,
  childrenCount: 1,
  eldersCount: 0,
  origin: const TripOrigin(latitude: 7.1, longitude: 125.7, label: 'Hotel'),
  travelMode: PreferredTravelMode.car,
);

void main() {
  final destinations = [
    _destination(_a, 'Beach A', 7.1),
    _destination(_b, 'Falls B', 7.2),
    _destination(_c, 'Resort C', 7.3),
    _destination(_d, 'Point D', 7.4),
  ];
  late InMemoryTourismCircuitRepository repository;

  setUp(() {
    repository = InMemoryTourismCircuitRepository(
      destinationIds: () => destinations.map((item) => item.id).toSet(),
      initialCircuits: [
        _circuit(_north, 'North', [_a, _b]),
        _circuit(_coast, 'Coast', [_b, _c]),
      ],
    );
  });

  testWidgets('combines, customizes, and reviews circuits without CARS', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CircuitBasedPlanningPage(
          trip: _trip(),
          destinations: destinations,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('select_circuit_$_north')), findsOneWidget);
    await tester.tap(find.byKey(const Key('select_circuit_$_north')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('select_circuit_$_coast')));
    await tester.pumpAndSettle();
    expect(find.textContaining('CARS is not used'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('circuit_stop_$_b')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('circuit_stop_$_b')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(find.byKey(const Key('circuit_stop_$_b')))
          .value,
      isFalse,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('circuit_stop_$_d')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('circuit_stop_$_d')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('build_circuit_draft')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('build_circuit_draft')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('circuit_draft_review')), findsOneWidget);
    expect(find.text('Circuit: North ($_north)'), findsOneWidget);
    expect(find.text('Circuit: Coast ($_coast)'), findsOneWidget);
    final draftReview = find.byKey(const Key('circuit_draft_review'));
    expect(
      find.descendant(of: draftReview, matching: find.text('Falls B')),
      findsNothing,
    );
    expect(
      find.descendant(of: draftReview, matching: find.text('Beach A')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: draftReview, matching: find.text('Resort C')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: draftReview, matching: find.text('Point D')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('optimize_circuit_draft')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('optimize_circuit_draft')), findsOneWidget);
    expect(
      find.byKey(const Key('generate_cars_recommendations')),
      findsNothing,
    );
  });

  testWidgets('circuit selection remains responsive at target widths', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        MaterialApp(
          home: CircuitBasedPlanningPage(
            key: ValueKey(width),
            trip: _trip(),
            destinations: destinations,
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('circuit_trip_configuration')),
        findsOneWidget,
        reason: 'width=$width',
      );
      expect(
        find.byKey(const Key('select_circuit_$_north')),
        findsOneWidget,
        reason: 'width=$width',
      );
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('planning method selector opens circuit workflow without CARS', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: PlanPage(destinationLoader: () async => destinations)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.ensureVisible(
      find.byKey(const Key('open_circuit_based_planning')),
    );
    await tester.tap(find.byKey(const Key('open_circuit_based_planning')));
    await tester.pumpAndSettle();

    expect(find.text('Circuit-based planning'), findsOneWidget);
    expect(
      find.byKey(const Key('no_published_tourism_circuits')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('generate_cars_recommendations')),
      findsNothing,
    );
  });

  testWidgets(
    'retains Pre-Booked entries and prevents unmodeled optimization',
    (tester) async {
      final reservation = PreBookedReservation(
        id: 'tourist-arrangement-1',
        type: PreBookedReservationType.dining,
        nameSnapshot: 'Tourist-reported lunch',
        appointmentTime: ReservationAppointmentTime(
          startsAt: DateTime.utc(2026, 12, 10, 4),
          suppliedAs: AppointmentTimeInputKind.startOnly,
        ),
      );
      final initialDraft = const CircuitPlanningDraftBuilder().build(
        trip: _trip(),
        circuits: [
          _circuit(_north, 'North', [_a]),
        ],
        selectedCircuitIds: [_north],
        selectedDestinationIds: [_a],
        directory: destinations,
        assignedDays: const {},
        preBookedReservations: [reservation],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CircuitBasedPlanningPage(
            trip: _trip(),
            destinations: destinations,
            repository: repository,
            initialDraft: initialDraft,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('build_circuit_draft')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('build_circuit_draft')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.textContaining('Tourist-reported lunch'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Tourist-reported lunch'), findsOneWidget);
      expect(find.textContaining('end/duration not supplied'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_circuit_draft')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      final optimize = tester.widget<FilledButton>(
        find.byKey(const Key('optimize_circuit_draft')),
      );
      expect(optimize.onPressed, isNull);
      expect(
        find.textContaining('Optimization unavailable with reservations'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'circuit review requires qualified evidence and has no legacy fallback',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CircuitBasedPlanningPage(
            trip: _trip(),
            destinations: destinations,
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('select_circuit_$_north')), findsOneWidget);
      await tester.tap(find.byKey(const Key('select_circuit_$_north')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('build_circuit_draft')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('build_circuit_draft')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_circuit_draft')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('optimize_circuit_draft')));
      await tester.pumpAndSettle();

      expect(find.text('Review circuit-based itinerary'), findsOneWidget);
      expect(find.byKey(const Key('review_selected_circuits')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('optimize_system_draft')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, -100));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('optimize_system_draft')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('system_draft_optimization_error')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining(
          'Qualified routing and scheduling evidence is not configured',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('accept_system_optimized_itinerary')),
        findsNothing,
      );
      expect(find.byKey(const Key('review_selected_circuits')), findsOneWidget);
    },
  );
}

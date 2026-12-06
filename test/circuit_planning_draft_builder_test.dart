import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/circuit_planning_draft_builder.dart';
import 'package:samal_nav/algorithms/manual_selection_moga_adapter.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/itinerary_draft.dart';
import 'package:samal_nav/models/pre_booked_reservation.dart';
import 'package:samal_nav/models/tourism_circuit.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _c = '33333333-3333-4333-8333-333333333333';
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

TourismCircuit _circuit(String id, String name, List<String> ids) =>
    TourismCircuit(
      id: id,
      name: name,
      description: '$name grouping',
      destinationIds: ids,
      publicationState: TourismCircuitPublicationState.published,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

TripConfiguration _trip({int days = 1}) => TripConfiguration(
  startDate: DateTime(2026, 12, 10),
  durationDays: days,
  availableHoursPerDay: 8,
  budgetMinimum: 100,
  budgetMaximum: 500,
  budgetBasis: BudgetBasis.totalGroup,
  currency: 'PHP',
  totalGroupSize: 3,
  childrenCount: 1,
  eldersCount: 0,
  origin: const TripOrigin(latitude: 7.1, longitude: 125.7, label: 'Hotel'),
  travelMode: PreferredTravelMode.car,
);

void main() {
  final directory = [
    _destination(_a, 'Beach A', 7.1),
    _destination(_b, 'Falls B', 7.2),
    _destination(_c, 'Resort C', 7.3),
  ];
  final north = _circuit(_north, 'North', [_a, _b]);
  final coast = _circuit(_coast, 'Coast', [_b, _c]);

  test('combines circuits with UUID deduplication and provenance', () {
    final trip = _trip();
    final draft = const CircuitPlanningDraftBuilder().build(
      trip: trip,
      circuits: [north, coast],
      selectedCircuitIds: [_north, _coast],
      selectedDestinationIds: [_a, _b, _c],
      directory: directory,
      assignedDays: const {},
      now: DateTime.utc(2026, 12, 1),
    );

    expect(draft.method, PlanningMethod.circuitBased);
    expect(draft.stage, DraftStage.draftReview);
    expect(draft.carsRunReference, isNull);
    expect(draft.trip, same(trip));
    expect(draft.trip.startDate, DateTime(2026, 12, 10));
    expect(draft.trip.origin!.label, 'Hotel');
    expect(draft.stops.map((stop) => stop.destinationId), [_a, _b, _c]);
    expect(draft.selectedCircuits.map((circuit) => circuit.id), [
      _north,
      _coast,
    ]);
    expect(
      draft.stops.first.provenance.single.kind,
      StopProvenanceKind.circuit,
    );
    expect(draft.stops[1].provenance.map((source) => source.sourceId).toSet(), {
      _north,
      _coast,
    });
  });

  test(
    'supports tourist customization and requires explicit day assignment',
    () {
      final builder = const CircuitPlanningDraftBuilder();
      expect(
        () => builder.build(
          trip: _trip(days: 2),
          circuits: [north],
          selectedCircuitIds: [_north],
          selectedDestinationIds: [_a, _c],
          directory: directory,
          assignedDays: const {},
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'day assignment error',
            contains('Assign every selected destination'),
          ),
        ),
      );

      final draft = builder.build(
        trip: _trip(days: 2),
        circuits: [north],
        selectedCircuitIds: [_north],
        selectedDestinationIds: [_a, _c],
        directory: directory,
        assignedDays: const {_a: 2, _c: 1},
      );
      expect(draft.stops.map((stop) => stop.assignedDay), [2, 1]);
      expect(
        draft.stops.last.provenance.single.sourceName,
        'Tourist customization',
      );
    },
  );

  test('preserves Pre-Booked records and reservation optimization guard', () {
    final reservation = PreBookedReservation(
      type: PreBookedReservationType.activity,
      nameSnapshot: 'Tourist-entered visit',
      appointmentTime: ReservationAppointmentTime(
        startsAt: DateTime.utc(2026, 12, 10, 1),
        suppliedAs: AppointmentTimeInputKind.startOnly,
      ),
    );
    final draft = const CircuitPlanningDraftBuilder().build(
      trip: _trip(),
      circuits: [north],
      selectedCircuitIds: [_north],
      selectedDestinationIds: [_a],
      directory: directory,
      assignedDays: const {},
      preBookedReservations: [reservation],
    );
    expect(draft.preBookedReservations.single.id, reservation.id);
    expect(
      () => const ManualSelectionMogaAdapter().optimize(
        draft.transitionTo(DraftStage.readyForOptimization),
      ),
      throwsA(
        isA<DraftValidationException>().having(
          (error) => error.errors.join(' '),
          'reservation guard',
          contains('does not account for their schedules'),
        ),
      ),
    );
  });

  test(
    'rejects unpublished circuits, unknown UUIDs and duplicate selections',
    () {
      final builder = const CircuitPlanningDraftBuilder();
      expect(
        () => builder.build(
          trip: _trip(),
          circuits: [
            _circuit(_north, 'Hidden', [_a]).copyWith(
              publicationState: TourismCircuitPublicationState.unpublished,
            ),
          ],
          selectedCircuitIds: [_north],
          selectedDestinationIds: [_a],
          directory: directory,
          assignedDays: const {},
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => builder.build(
          trip: _trip(),
          circuits: [north],
          selectedCircuitIds: [_north, _north],
          selectedDestinationIds: [_a],
          directory: directory,
          assignedDays: const {},
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => builder.build(
          trip: _trip(),
          circuits: [north],
          selectedCircuitIds: [_north],
          selectedDestinationIds: ['unknown-name'],
          directory: directory,
          assignedDays: const {},
        ),
        throwsA(isA<ArgumentError>()),
      );
    },
  );
}

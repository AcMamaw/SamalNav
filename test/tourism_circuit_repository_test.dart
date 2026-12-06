import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/app_role.dart';
import 'package:samal_nav/models/tourism_circuit.dart';
import 'package:samal_nav/services/tourism_circuit_repository.dart';

const _destA = '11111111-1111-4111-8111-111111111111';
const _destB = '22222222-2222-4222-8222-222222222222';
const _circuitA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _admin = CircuitManagementActor(
  userId: 'tourism-admin',
  role: AppRole.administrator,
);
const _tourist = CircuitManagementActor(
  userId: 'tourist-1',
  role: AppRole.tourist,
);

TourismCircuit _circuit({
  String id = _circuitA,
  List<String> destinations = const [_destA, _destB],
  TourismCircuitPublicationState state =
      TourismCircuitPublicationState.unpublished,
}) => TourismCircuit(
  id: id,
  name: 'North grouping',
  description: 'A geographic destination grouping.',
  destinationIds: destinations,
  publicationState: state,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
  createdBy: 'tourism-admin',
  updatedBy: 'tourism-admin',
);

void main() {
  group('TourismCircuit', () {
    test(
      'requires UUID identity, nonempty fields, known unique destinations',
      () {
        final invalid = TourismCircuit(
          id: 'circuit-name-is-not-an-id',
          name: ' ',
          description: '',
          destinationIds: const [_destA, _destA, 'destination-name'],
          publicationState: TourismCircuitPublicationState.unpublished,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        );

        final errors = invalid.validate(validDestinationIds: {_destB});

        expect(errors, contains('Circuit identifier must be a UUID.'));
        expect(errors, contains('Circuit name is required.'));
        expect(errors, contains('Circuit description is required.'));
        expect(
          errors,
          contains('Circuit contains duplicate destination UUID $_destA.'),
        );
        expect(
          errors,
          contains('Destination $_destA is not in the directory.'),
        );
        expect(
          errors,
          contains('Destination references must use database UUIDs.'),
        );
      },
    );

    test(
      'unpublished circuits cannot be selected; published model round-trips',
      () {
        final draft = _circuit();
        expect(
          draft.validateForTouristSelection(),
          contains('Circuit is not currently published.'),
        );
        final published = draft.copyWith(
          publicationState: TourismCircuitPublicationState.published,
        );

        expect(published.validateForTouristSelection(), isEmpty);
        final restored = TourismCircuit.fromJson(published.toJson());
        expect(restored.id, published.id);
        expect(restored.destinationIds, [_destA, _destB]);
        expect(restored.isPublished, isTrue);
        expect(restored.createdBy, 'tourism-admin');
      },
    );
  });

  group('InMemoryTourismCircuitRepository', () {
    late InMemoryTourismCircuitRepository repository;

    setUp(() {
      repository = InMemoryTourismCircuitRepository(
        destinationIds: () => {_destA, _destB},
      );
    });

    test('management is restricted to authenticated admin roles', () async {
      await expectLater(
        repository.create(_circuit(), actor: _tourist),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repository.create(
          _circuit(),
          actor: const CircuitManagementActor(
            userId: '',
            role: AppRole.administrator,
          ),
        ),
        throwsA(isA<StateError>()),
      );
      expect(await repository.listAll(), isEmpty);
    });

    test(
      'creates, publishes, queries, archives, and preserves lifecycle metadata',
      () async {
        final created = await repository.create(_circuit(), actor: _admin);
        expect(created.createdBy, 'tourism-admin');
        expect(await repository.listPublished(), isEmpty);

        final published = await repository.setPublicationState(
          created.id,
          TourismCircuitPublicationState.published,
          actor: _admin,
        );
        expect((await repository.listPublished()).single.id, created.id);
        expect(published.createdAt, created.createdAt);
        expect(published.updatedAt.isAfter(created.updatedAt), isTrue);

        await repository.archive(published.id, actor: _admin);
        expect(await repository.listPublished(), isEmpty);
        expect(
          (await repository.getById(created.id))!.publicationState,
          TourismCircuitPublicationState.archived,
        );
      },
    );

    test('reorders by UUID and supports add/remove references', () async {
      await repository.create(
        _circuit(destinations: [_destA, _destB]),
        actor: _admin,
      );
      final reordered = await repository.reorderDestinations(_circuitA, [
        _destB,
        _destA,
      ], actor: _admin);
      expect(reordered.destinationIds, [_destB, _destA]);
      await expectLater(
        repository.reorderDestinations(_circuitA, [_destA], actor: _admin),
        throwsA(isA<ArgumentError>()),
      );
      await repository.removeDestination(_circuitA, _destB, actor: _admin);
      await expectLater(
        repository.removeDestination(_circuitA, _destA, actor: _admin),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects unknown and duplicate UUID references', () async {
      await expectLater(
        repository.create(
          _circuit(destinations: const [_destA, _destA]),
          actor: _admin,
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        repository.create(
          _circuit(
            destinations: const ['33333333-3333-4333-8333-333333333333'],
          ),
          actor: _admin,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}

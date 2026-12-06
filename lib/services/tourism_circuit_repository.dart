import '../models/app_role.dart';
import '../models/tourism_circuit.dart';

class CircuitManagementActor {
  final String userId;
  final AppRole role;

  const CircuitManagementActor({required this.userId, required this.role});

  bool get mayManage =>
      userId.trim().isNotEmpty &&
      (role == AppRole.administrator || role == AppRole.superAdmin);
}

abstract interface class TourismCircuitRepository {
  Future<List<TourismCircuit>> listAll();
  Future<List<TourismCircuit>> listPublished();
  Future<TourismCircuit?> getById(String id);
  Future<TourismCircuit> create(
    TourismCircuit circuit, {
    required CircuitManagementActor actor,
  });
  Future<TourismCircuit> update(
    TourismCircuit circuit, {
    required CircuitManagementActor actor,
  });
  Future<TourismCircuit> setPublicationState(
    String id,
    TourismCircuitPublicationState state, {
    required CircuitManagementActor actor,
  });
  Future<TourismCircuit> archive(
    String id, {
    required CircuitManagementActor actor,
  });
  Future<TourismCircuit> addDestination(
    String circuitId,
    String destinationId, {
    required CircuitManagementActor actor,
  });
  Future<TourismCircuit> removeDestination(
    String circuitId,
    String destinationId, {
    required CircuitManagementActor actor,
  });
  Future<TourismCircuit> reorderDestinations(
    String circuitId,
    List<String> destinationIds, {
    required CircuitManagementActor actor,
  });
}

/// In-memory development repository. It is intentionally not a deployed or
/// durable Tourism Office catalogue and must be replaced by a server-backed
/// implementation with database-side authorization before production use.
class InMemoryTourismCircuitRepository implements TourismCircuitRepository {
  static final Set<String> _sharedDestinationIds = <String>{};

  final Set<String> Function() destinationIds;
  final Map<String, TourismCircuit> _circuits;

  InMemoryTourismCircuitRepository({
    required this.destinationIds,
    Iterable<TourismCircuit> initialCircuits = const [],
  }) : _circuits = {for (final circuit in initialCircuits) circuit.id: circuit};

  static final shared = InMemoryTourismCircuitRepository(
    destinationIds: () => _sharedDestinationIds,
  );

  static void registerSharedDestinationIds(Iterable<String> ids) {
    _sharedDestinationIds
      ..clear()
      ..addAll(ids);
  }

  @override
  Future<List<TourismCircuit>> listAll() async => List.unmodifiable(
    _circuits.values.toList()..sort((a, b) => a.name.compareTo(b.name)),
  );

  @override
  Future<List<TourismCircuit>> listPublished() async => List.unmodifiable(
    _circuits.values.where((circuit) => circuit.isPublished).toList()
      ..sort((a, b) => a.name.compareTo(b.name)),
  );

  @override
  Future<TourismCircuit?> getById(String id) async => _circuits[id];

  @override
  Future<TourismCircuit> create(
    TourismCircuit circuit, {
    required CircuitManagementActor actor,
  }) async {
    _requireManager(actor);
    if (_circuits.containsKey(circuit.id)) {
      throw ArgumentError('Circuit identifier already exists.');
    }
    _validate(circuit);
    final saved = circuit.copyWith(updatedBy: actor.userId);
    _circuits[saved.id] = saved;
    return saved;
  }

  @override
  Future<TourismCircuit> update(
    TourismCircuit circuit, {
    required CircuitManagementActor actor,
  }) async {
    _requireManager(actor);
    final existing = _circuits[circuit.id];
    if (existing == null) throw ArgumentError('Circuit was not found.');
    if (circuit.createdAt != existing.createdAt ||
        circuit.createdBy != existing.createdBy) {
      throw ArgumentError('Circuit creation metadata cannot be changed.');
    }
    _validate(circuit);
    final saved = circuit.copyWith(
      updatedAt: DateTime.now().toUtc(),
      updatedBy: actor.userId,
    );
    _circuits[saved.id] = saved;
    return saved;
  }

  @override
  Future<TourismCircuit> setPublicationState(
    String id,
    TourismCircuitPublicationState state, {
    required CircuitManagementActor actor,
  }) async {
    _requireManager(actor);
    final current = _requireCircuit(id);
    final next = current.copyWith(
      publicationState: state,
      updatedAt: DateTime.now().toUtc(),
      updatedBy: actor.userId,
    );
    _validate(next);
    _circuits[id] = next;
    return next;
  }

  @override
  Future<TourismCircuit> archive(
    String id, {
    required CircuitManagementActor actor,
  }) => setPublicationState(
    id,
    TourismCircuitPublicationState.archived,
    actor: actor,
  );

  @override
  Future<TourismCircuit> addDestination(
    String circuitId,
    String destinationId, {
    required CircuitManagementActor actor,
  }) async {
    final circuit = _requireCircuit(circuitId);
    return update(
      circuit.copyWith(
        destinationIds: [...circuit.destinationIds, destinationId],
      ),
      actor: actor,
    );
  }

  @override
  Future<TourismCircuit> removeDestination(
    String circuitId,
    String destinationId, {
    required CircuitManagementActor actor,
  }) async {
    final circuit = _requireCircuit(circuitId);
    return update(
      circuit.copyWith(
        destinationIds: circuit.destinationIds
            .where((id) => id != destinationId)
            .toList(),
      ),
      actor: actor,
    );
  }

  @override
  Future<TourismCircuit> reorderDestinations(
    String circuitId,
    List<String> destinationIds, {
    required CircuitManagementActor actor,
  }) async {
    final circuit = _requireCircuit(circuitId);
    if (destinationIds.length != circuit.destinationIds.length ||
        destinationIds.toSet().length != destinationIds.length ||
        !destinationIds.toSet().containsAll(circuit.destinationIds)) {
      throw ArgumentError(
        'Reordering must retain each destination exactly once.',
      );
    }
    return update(
      circuit.copyWith(destinationIds: destinationIds),
      actor: actor,
    );
  }

  TourismCircuit _requireCircuit(String id) =>
      _circuits[id] ?? (throw ArgumentError('Circuit was not found.'));

  void _validate(TourismCircuit circuit) {
    final errors = circuit.validate(validDestinationIds: destinationIds());
    if (errors.isNotEmpty) throw ArgumentError(errors.join(' '));
  }

  static void _requireManager(CircuitManagementActor actor) {
    if (!actor.mayManage) {
      throw StateError(
        'Only an authenticated administrator can manage circuits.',
      );
    }
  }
}

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_role.dart';
import '../models/tourism_circuit.dart';
import 'tourism_circuit_repository.dart';

enum CircuitRepositoryFailure {
  authentication,
  authorization,
  networkOrServer,
  notFound,
  constraint,
  invalidResponse,
}

class CircuitRepositoryException implements Exception {
  final CircuitRepositoryFailure kind;
  final String message;

  const CircuitRepositoryException(this.kind, this.message);

  @override
  String toString() => message;

  static CircuitRepositoryException from(Object error) {
    if (error is AuthException) {
      return const CircuitRepositoryException(
        CircuitRepositoryFailure.authentication,
        'Sign in before accessing Tourism Office circuits.',
      );
    }
    if (error is PostgrestException) {
      final failure = switch (error.code) {
        '42501' => CircuitRepositoryFailure.authorization,
        'P0002' => CircuitRepositoryFailure.notFound,
        '23502' ||
        '23503' ||
        '23505' ||
        '23514' => CircuitRepositoryFailure.constraint,
        _ => CircuitRepositoryFailure.networkOrServer,
      };
      return CircuitRepositoryException(failure, error.message);
    }
    return CircuitRepositoryException(
      CircuitRepositoryFailure.networkOrServer,
      'Circuit service request failed: $error',
    );
  }
}

/// Supabase transport implementation, deliberately not wired into app startup
/// or the Task 94 default route. SQL RLS/functions enforce every privilege;
/// [actor] is only a local early guard and is never sent as authority.
class SupabaseTourismCircuitRepository implements TourismCircuitRepository {
  final SupabaseClient client;

  const SupabaseTourismCircuitRepository({required this.client});

  String get _userId {
    final userId = client.auth.currentUser?.id;
    if (userId == null || userId.trim().isEmpty) {
      throw const CircuitRepositoryException(
        CircuitRepositoryFailure.authentication,
        'Sign in before accessing Tourism Office circuits.',
      );
    }
    return userId;
  }

  static const _select =
      'id, name, description, publication_state, created_at, updated_at, '
      'created_by, updated_by, '
      'tourism_circuit_destinations(destination_id, position)';

  @override
  Future<List<TourismCircuit>> listAll() async {
    _userId;
    try {
      final rows = await client
          .from('tourism_circuits')
          .select(_select)
          .order('name');
      return (rows as List).map((row) => _decode(row)).toList(growable: false);
    } on CircuitRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw CircuitRepositoryException.from(error);
    }
  }

  @override
  Future<List<TourismCircuit>> listPublished() async {
    try {
      final rows = await client
          .from('tourism_circuits')
          .select(_select)
          .eq('publication_state', 'published')
          .order('name');
      return (rows as List).map((row) => _decode(row)).toList(growable: false);
    } on CircuitRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw CircuitRepositoryException.from(error);
    }
  }

  @override
  Future<TourismCircuit?> getById(String id) async {
    try {
      final row = await client
          .from('tourism_circuits')
          .select(_select)
          .eq('id', id)
          .maybeSingle();
      return row == null ? null : _decode(row);
    } on CircuitRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw CircuitRepositoryException.from(error);
    }
  }

  @override
  Future<TourismCircuit> create(
    TourismCircuit circuit, {
    required CircuitManagementActor actor,
  }) => _save(circuit, actor, create: true);

  @override
  Future<TourismCircuit> update(
    TourismCircuit circuit, {
    required CircuitManagementActor actor,
  }) => _save(circuit, actor, create: false);

  @override
  Future<TourismCircuit> setPublicationState(
    String id,
    TourismCircuitPublicationState state, {
    required CircuitManagementActor actor,
  }) async {
    final circuit = await getById(id);
    if (circuit == null) {
      throw const CircuitRepositoryException(
        CircuitRepositoryFailure.notFound,
        'Circuit was not found or is not visible to this account.',
      );
    }
    return _save(
      circuit.copyWith(publicationState: state),
      actor,
      create: false,
    );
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
    final circuit = await _managementCircuit(circuitId);
    return _save(
      circuit.copyWith(
        destinationIds: [...circuit.destinationIds, destinationId],
      ),
      actor,
      create: false,
    );
  }

  @override
  Future<TourismCircuit> removeDestination(
    String circuitId,
    String destinationId, {
    required CircuitManagementActor actor,
  }) async {
    final circuit = await _managementCircuit(circuitId);
    return _save(
      circuit.copyWith(
        destinationIds: circuit.destinationIds
            .where((item) => item != destinationId)
            .toList(),
      ),
      actor,
      create: false,
    );
  }

  @override
  Future<TourismCircuit> reorderDestinations(
    String circuitId,
    List<String> destinationIds, {
    required CircuitManagementActor actor,
  }) async {
    final circuit = await _managementCircuit(circuitId);
    if (destinationIds.length != circuit.destinationIds.length ||
        destinationIds.toSet().length != destinationIds.length ||
        !destinationIds.toSet().containsAll(circuit.destinationIds)) {
      throw const CircuitRepositoryException(
        CircuitRepositoryFailure.constraint,
        'Reordering must keep each circuit destination exactly once.',
      );
    }
    return _save(
      circuit.copyWith(destinationIds: destinationIds),
      actor,
      create: false,
    );
  }

  Future<TourismCircuit> _managementCircuit(String id) async {
    _userId;
    final circuit = await getById(id);
    if (circuit == null) {
      throw const CircuitRepositoryException(
        CircuitRepositoryFailure.notFound,
        'Circuit was not found or is not visible to this account.',
      );
    }
    return circuit;
  }

  Future<TourismCircuit> _save(
    TourismCircuit circuit,
    CircuitManagementActor actor, {
    required bool create,
  }) async {
    final userId = _userId;
    if (!actor.mayManage ||
        actor.role != AppRole.administrator ||
        actor.userId != userId) {
      throw const CircuitRepositoryException(
        CircuitRepositoryFailure.authorization,
        'Tourism circuit management requires the signed-in Tourism Office Administrator.',
      );
    }
    final errors = circuit.validate();
    if (errors.isNotEmpty) {
      throw CircuitRepositoryException(
        CircuitRepositoryFailure.constraint,
        errors.join(' '),
      );
    }
    try {
      final response = await client.rpc(
        'save_tourism_circuit',
        params: {
          'p_circuit_id': circuit.id,
          'p_name': circuit.name,
          'p_description': circuit.description,
          'p_publication_state': circuit.publicationState.name,
          'p_destination_ids': circuit.destinationIds,
          'p_create': create,
        },
      );
      if (response is! Map) {
        throw const FormatException('Circuit save response is not an object.');
      }
      return _decode(Map<String, dynamic>.from(response));
    } on CircuitRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw CircuitRepositoryException.from(error);
    }
  }

  static TourismCircuit _decode(Object? value) {
    if (value is! Map) {
      throw const CircuitRepositoryException(
        CircuitRepositoryFailure.invalidResponse,
        'Circuit response must be an object.',
      );
    }
    try {
      final row = Map<String, dynamic>.from(value);
      final rawMembers =
          row['tourism_circuit_destinations'] ?? row['destination_ids'];
      if (rawMembers is! List) {
        throw const FormatException('Circuit destination list is missing.');
      }
      final orderedMembers = rawMembers.map((item) {
        if (item is String) return item;
        if (item is Map && item['destination_id'] is String) {
          return item['destination_id'] as String;
        }
        throw const FormatException('Circuit destination row is invalid.');
      }).toList();
      if (row['tourism_circuit_destinations'] is List &&
          row['tourism_circuit_destinations'].any(
            (item) => item is Map && item['position'] is int,
          )) {
        final members = List<Map<String, dynamic>>.from(
          row['tourism_circuit_destinations'] as List,
        );
        members.sort(
          (left, right) =>
              (left['position'] as int).compareTo(right['position'] as int),
        );
        orderedMembers
          ..clear()
          ..addAll(members.map((item) => item['destination_id'] as String));
      }
      return TourismCircuit(
        id: _requiredString(row['id'], 'id'),
        name: _requiredString(row['name'], 'name'),
        description: _requiredString(row['description'], 'description'),
        destinationIds: orderedMembers,
        publicationState: TourismCircuitPublicationState.values.byName(
          _requiredString(row['publication_state'], 'publication_state'),
        ),
        createdAt: _timestamp(row['created_at'], 'created_at'),
        updatedAt: _timestamp(row['updated_at'], 'updated_at'),
        createdBy: row['created_by'] as String?,
        updatedBy: row['updated_by'] as String?,
      );
    } on CircuitRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw CircuitRepositoryException(
        CircuitRepositoryFailure.invalidResponse,
        'Could not decode circuit response: $error',
      );
    }
  }

  static String _requiredString(Object? value, String field) {
    if (value is String) return value;
    throw FormatException('Circuit field $field must be a string.');
  }

  static DateTime _timestamp(Object? value, String field) {
    final raw = _requiredString(value, field);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null || !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(raw)) {
      throw FormatException('Circuit field $field needs a timezone offset.');
    }
    return parsed.toUtc();
  }
}

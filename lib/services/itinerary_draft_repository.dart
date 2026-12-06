import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/draft_persistence_status.dart';
import '../models/itinerary_draft.dart';
import 'local_itinerary_draft_store.dart';

enum ServerDraftFailureKind {
  authentication,
  authorization,
  network,
  conflict,
  notFound,
  constraint,
  invalidResponse,
  storage,
}

class ServerDraftException implements Exception {
  final ServerDraftFailureKind kind;
  final String message;
  final DraftPersistenceStatus status;

  const ServerDraftException(
    this.kind,
    this.message, {
    this.status = DraftPersistenceStatus.serverSaveFailed,
  });

  @override
  String toString() => message;

  static ServerDraftException from(Object error) {
    if (error is AuthException) {
      return ServerDraftException(
        ServerDraftFailureKind.authentication,
        'Sign in as a tourist before saving a server draft.',
      );
    }
    if (error is http.ClientException) {
      return ServerDraftException(
        ServerDraftFailureKind.network,
        'The server draft service is unavailable. The local draft is unchanged.',
        status: DraftPersistenceStatus.serverUnavailable,
      );
    }
    if (error is PostgrestException) {
      final kind = switch (error.code) {
        '42501' => ServerDraftFailureKind.authorization,
        '40001' => ServerDraftFailureKind.conflict,
        'P0002' => ServerDraftFailureKind.notFound,
        '23502' ||
        '23503' ||
        '23505' ||
        '23514' => ServerDraftFailureKind.constraint,
        _ => ServerDraftFailureKind.storage,
      };
      return ServerDraftException(kind, error.message);
    }
    return ServerDraftException(
      ServerDraftFailureKind.storage,
      'Server draft operation failed: $error',
    );
  }
}

class StoredItineraryDraft {
  final ItineraryDraft draft;
  final String touristId;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DraftPersistenceStatus status;

  const StoredItineraryDraft({
    required this.draft,
    required this.touristId,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
    this.status = DraftPersistenceStatus.savedToServer,
  });
}

abstract interface class ItineraryDraftRepository {
  Future<List<StoredItineraryDraft>> listMine();
  Future<StoredItineraryDraft?> getMine(String draftId);
  Future<StoredItineraryDraft> save(
    ItineraryDraft draft, {
    int? expectedVersion,
  });
  Future<void> remove(String draftId, {required int expectedVersion});
}

/// Explicitly injectable server repository. It is not wired into the app's
/// default draft flow until its migration and database policies are deployed
/// and verified. Ownership is always derived by the database from auth.uid().
class SupabaseItineraryDraftRepository implements ItineraryDraftRepository {
  final SupabaseClient client;

  const SupabaseItineraryDraftRepository({required this.client});

  String get _touristId {
    final id = client.auth.currentUser?.id;
    if (id == null || id.trim().isEmpty) {
      throw const ServerDraftException(
        ServerDraftFailureKind.authentication,
        'Sign in as a tourist before accessing server drafts.',
      );
    }
    return id;
  }

  @override
  Future<List<StoredItineraryDraft>> listMine() async {
    final owner = _touristId;
    try {
      final rows = await client
          .from('itinerary_drafts')
          .select(
            'id, tourist_id, planning_method, serialization_version, '
            'draft_payload, version, created_at, updated_at',
          )
          .eq('tourist_id', owner)
          .order('updated_at', ascending: false);
      return (rows as List)
          .map((row) => _decodeRow(Map<String, dynamic>.from(row as Map)))
          .toList(growable: false);
    } on ServerDraftException {
      rethrow;
    } on Object catch (error) {
      throw ServerDraftException.from(error);
    }
  }

  @override
  Future<StoredItineraryDraft?> getMine(String draftId) async {
    final owner = _touristId;
    try {
      final row = await client
          .from('itinerary_drafts')
          .select(
            'id, tourist_id, planning_method, serialization_version, '
            'draft_payload, version, created_at, updated_at',
          )
          .eq('id', draftId)
          .eq('tourist_id', owner)
          .maybeSingle();
      return row == null ? null : _decodeRow(row);
    } on ServerDraftException {
      rethrow;
    } on Object catch (error) {
      throw ServerDraftException.from(error);
    }
  }

  @override
  Future<StoredItineraryDraft> save(
    ItineraryDraft draft, {
    int? expectedVersion,
  }) async {
    final owner = _touristId;
    _validateEditableDraft(draft);
    if (!isUuid(draft.id)) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Server drafts require a stable UUID identifier.',
      );
    }
    if (expectedVersion != null && expectedVersion < 1) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'An update requires the positive version last read from the server.',
      );
    }
    final payload = ItineraryDraftJsonCodec.encode(draft);
    try {
      final response = await client.rpc(
        'save_itinerary_draft',
        params: {
          'p_draft_id': draft.id,
          'p_planning_method': draft.method.name,
          'p_serialization_version': ItineraryDraftJsonCodec.currentVersion,
          'p_draft_payload': payload,
          'p_expected_version': expectedVersion ?? 0,
        },
      );
      if (response is! Map) {
        throw const FormatException(
          'Server draft save returned an invalid response object.',
        );
      }
      final decoded = _decodeRow(Map<String, dynamic>.from(response));
      if (decoded.touristId != owner) {
        throw const FormatException(
          'Server draft response owner did not match the authenticated tourist.',
        );
      }
      return decoded;
    } on ServerDraftException {
      rethrow;
    } on Object catch (error) {
      throw ServerDraftException.from(error);
    }
  }

  @override
  Future<void> remove(String draftId, {required int expectedVersion}) async {
    _touristId;
    if (expectedVersion < 1) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Removing a server draft requires its last observed version.',
      );
    }
    try {
      await client.rpc(
        'remove_itinerary_draft',
        params: {'p_draft_id': draftId, 'p_expected_version': expectedVersion},
      );
    } on ServerDraftException {
      rethrow;
    } on Object catch (error) {
      throw ServerDraftException.from(error);
    }
  }

  StoredItineraryDraft _decodeRow(Map<String, dynamic> row) {
    try {
      final owner = row['tourist_id'];
      if (owner is! String || owner != client.auth.currentUser?.id) {
        throw const FormatException(
          'Server draft row is not owned by the authenticated tourist.',
        );
      }
      final id = row['id'];
      final method = row['planning_method'];
      final serializationVersion = row['serialization_version'];
      final rawPayload = row['draft_payload'];
      final version = row['version'];
      if (id is! String ||
          method is! String ||
          serializationVersion is! int ||
          rawPayload is! Map ||
          version is! int ||
          version < 1) {
        throw const FormatException('Server draft row is incomplete.');
      }
      final payload = Map<String, dynamic>.from(rawPayload);
      if (payload['id'] != id || payload['method'] != method) {
        throw const FormatException(
          'Server draft metadata does not match its serialized payload.',
        );
      }
      final draft = ItineraryDraftJsonCodec.decode(
        payload,
        version: serializationVersion,
      );
      final createdAt = _parseTimestamp(row['created_at'], 'created_at');
      final updatedAt = _parseTimestamp(row['updated_at'], 'updated_at');
      return StoredItineraryDraft(
        draft: draft,
        touristId: owner,
        version: version,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
    } on Object catch (error) {
      throw ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Could not restore server draft: $error',
      );
    }
  }

  static DateTime _parseTimestamp(Object? value, String label) {
    if (value is! String) throw FormatException('$label must be a timestamp.');
    final parsed = DateTime.tryParse(value);
    if (parsed == null || !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value)) {
      throw FormatException('$label must include a timezone offset.');
    }
    return parsed.toUtc();
  }

  static void _validateEditableDraft(ItineraryDraft draft) {
    final allowedStage = switch (draft.method) {
      PlanningMethod.manualSelection ||
      PlanningMethod.circuitBased => draft.stage == DraftStage.draftReview,
      PlanningMethod.systemGenerated =>
        draft.stage == DraftStage.recommendationReview ||
            draft.stage == DraftStage.draftReview,
    };
    if (!allowedStage || draft.optimizationResult != null) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Only unfinished, editable, unoptimized drafts can be saved.',
      );
    }
    if (draft.preBookedReservations.any((item) => item.validate().isNotEmpty)) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Draft contains invalid tourist-reported reservation details.',
      );
    }
    if (draft.method == PlanningMethod.circuitBased &&
        (draft.selectedCircuits.isEmpty || draft.carsRunReference != null)) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Circuit drafts require circuit references and cannot contain a CARS run.',
      );
    }
    if (draft.method != PlanningMethod.circuitBased &&
        draft.selectedCircuits.isNotEmpty) {
      throw const ServerDraftException(
        ServerDraftFailureKind.invalidResponse,
        'Only circuit drafts may contain circuit references.',
      );
    }
    // Ensure the payload is representable before making an HTTP request.
    jsonEncode(ItineraryDraftJsonCodec.encode(draft));
  }
}

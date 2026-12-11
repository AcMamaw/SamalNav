import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/destination_record.dart';

class TouristFavorite {
  const TouristFavorite({
    required this.rowId,
    required this.destinationId,
    required this.name,
    required this.location,
    required this.category,
  });

  final String rowId;
  final String destinationId;
  final String name;
  final String location;
  final String category;
}

/// Account-scoped favorite operations. Implementations must use destination
/// UUIDs as identity; display names are retained only as row snapshots.
abstract interface class TouristFavoritesRepository {
  String? get authenticatedUserId;

  Future<List<TouristFavorite>> fetchCurrentUserFavorites();

  Future<void> add(DestinationRecord destination);

  Future<void> remove(String destinationId);
}

class SupabaseTouristFavoritesRepository implements TouristFavoritesRepository {
  SupabaseTouristFavoritesRepository(this._client);

  final SupabaseClient _client;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  @override
  String? get authenticatedUserId => _client.auth.currentUser?.id;

  @override
  Future<List<TouristFavorite>> fetchCurrentUserFavorites() async {
    final userId = authenticatedUserId;
    if (userId == null) return const [];

    final rows = await _client
        .from('favorites')
        .select('id,destination_id,place_name,location,category')
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return (rows as List)
        .whereType<Map<String, dynamic>>()
        .where((row) => _isUuid(row['destination_id']))
        .map(
          (row) => TouristFavorite(
            rowId: row['id'].toString(),
            destinationId: row['destination_id'] as String,
            name: row['place_name'] as String? ?? '',
            location: row['location'] as String? ?? '',
            category: row['category'] as String? ?? '',
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> add(DestinationRecord destination) async {
    final userId = authenticatedUserId;
    if (userId == null) throw StateError('Sign in to save a favorite.');
    if (destination.source != DestinationRecordSource.database ||
        !_isUuid(destination.id)) {
      throw ArgumentError(
        'Only database destinations with UUIDs can be saved.',
      );
    }

    await _client
        .from('favorites')
        .upsert(
          {
            'user_id': userId,
            'destination_id': destination.id,
            'place_name': destination.name,
            'location': destination.location,
            'category': destination.category,
          },
          onConflict: 'user_id,destination_id',
          ignoreDuplicates: true,
        );
  }

  @override
  Future<void> remove(String destinationId) async {
    final userId = authenticatedUserId;
    if (userId == null) throw StateError('Sign in to edit favorites.');
    if (!_isUuid(destinationId)) {
      throw ArgumentError.value(
        destinationId,
        'destinationId',
        'Must be a UUID.',
      );
    }

    await _client
        .from('favorites')
        .delete()
        .eq('user_id', userId)
        .eq('destination_id', destinationId);
  }

  static bool _isUuid(Object? value) =>
      value is String && _uuidPattern.hasMatch(value);
}

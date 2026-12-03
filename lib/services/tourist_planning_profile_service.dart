import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/tourist_planning_profile.dart';

/// Authenticated-user access to `public.tourist_details`.
///
/// This service never accepts an owner ID from a caller. The active Supabase
/// session supplies `user_id`; deployed grants and RLS must permit the request.
class TouristPlanningProfileService {
  static const String _table = 'tourist_details';

  final SupabaseClient _client;

  TouristPlanningProfileService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  /// Returns null when the signed-in user's row does not exist.
  ///
  /// Confirmation state is accepted only from the persisted confirmation pair
  /// parsed by [TouristPlanningProfile.fromJson].
  Future<TouristPlanningProfileSnapshot?> fetchCurrent() async {
    final userId = _requireCurrentUserId();
    final row = await _client
        .from(_table)
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;
    return _snapshotFromRow(row);
  }

  /// Creates a row using database defaults only when no row exists.
  /// Confirmation fields are never client supplied.
  Future<TouristPlanningProfileSnapshot> createIfMissing() async {
    final existing = await fetchCurrent();
    if (existing != null) return existing;

    final userId = _requireCurrentUserId();
    try {
      final row = await _client
          .from(_table)
          .insert({'user_id': userId})
          .select()
          .single();
      return _snapshotFromRow(row);
    } on PostgrestException catch (error) {
      // Concurrent first-time requests can race on the unique user_id key.
      if (error.code == '23505') {
        final raced = await fetchCurrent();
        if (raced != null) return raced;
      }
      rethrow;
    }
  }

  /// Validates and updates only the current user's planning fields.
  Future<TouristPlanningProfileSnapshot> updateCurrent(
    TouristPlanningProfile profile, {
    required TouristPlanningProfileValidationPolicy policy,
  }) async {
    final userId = _requireCurrentUserId();
    if (profile.userId != userId) {
      throw const TouristPlanningProfileServiceException(
        'The profile does not belong to the authenticated user.',
      );
    }
    final validation = profile.validate(policy);
    if (!validation.isValid) {
      throw TouristPlanningProfileValidationException(validation.errors);
    }

    final updatePayload = profile.toJson()
      ..remove('travel_mode')
      ..remove('preferences_confirmed')
      ..remove('preferences_confirmed_at');
    try {
      final row = await _client
          .from(_table)
          .update(updatePayload)
          .eq('user_id', userId)
          .select()
          .maybeSingle();
      if (row == null) {
        throw const TouristPlanningProfileServiceException(
          'No accessible planning profile exists for the authenticated user.',
        );
      }
      return _snapshotFromRow(row);
    } on PostgrestException catch (error) {
      throw TouristPlanningProfileStorageException(
        'The planning profile could not be saved (${error.code ?? 'storage error'}).',
      );
    } on http.ClientException {
      throw const TouristPlanningProfileNetworkException(
        'A network error prevented saving the planning profile.',
      );
    } on SocketException {
      throw const TouristPlanningProfileNetworkException(
        'A network error prevented saving the planning profile.',
      );
    } on TimeoutException {
      throw const TouristPlanningProfileNetworkException(
        'The request timed out before the planning profile was saved.',
      );
    } on FormatException catch (error) {
      throw TouristPlanningProfileStorageException(
        'The saved planning profile could not be read: ${error.message}',
      );
    }
  }

  /// Explicitly confirms that the caller has no destination-category
  /// preferences. The RPC accepts no target user or category identifiers.
  ///
  /// Confirmation is reported only after the RPC succeeds and a subsequent
  /// read verifies the persisted empty array and confirmation timestamp.
  Future<TouristPlanningProfileSnapshot> confirmNoCategoryPreferences() async {
    _requireCurrentUserId();
    try {
      await _client.rpc('confirm_no_category_preferences');
    } on PostgrestException catch (error) {
      throw TouristPlanningProfileStorageException(
        'No-preference confirmation was not saved (${error.code ?? 'storage error'}).',
      );
    } on http.ClientException {
      throw const TouristPlanningProfileConfirmationUnverifiedException(
        'The confirmation request could not be verified. Reload the profile before trying again.',
      );
    } on SocketException {
      throw const TouristPlanningProfileConfirmationUnverifiedException(
        'The confirmation request could not be verified. Reload the profile before trying again.',
      );
    } on TimeoutException {
      throw const TouristPlanningProfileConfirmationUnverifiedException(
        'The confirmation request timed out. Reload the profile before trying again.',
      );
    }

    try {
      final snapshot = await fetchCurrent();
      if (snapshot == null ||
          !snapshot.preferencesConfirmed ||
          snapshot.preferencesConfirmedAt == null ||
          snapshot.profile.preferredCategories == null ||
          snapshot.profile.preferredCategories!.isNotEmpty) {
        throw const TouristPlanningProfileConfirmationUnverifiedException(
          'The confirmation request completed, but the persisted state did not match. Reload the profile before trying again.',
        );
      }
      return snapshot;
    } on TouristPlanningProfileServiceException {
      rethrow;
    } on PostgrestException catch (error) {
      throw TouristPlanningProfileConfirmationUnverifiedException(
        'Confirmation may have been saved, but its persisted state could not be reloaded (${error.code ?? 'storage error'}). Reload the profile to verify it.',
      );
    } on http.ClientException {
      throw const TouristPlanningProfileConfirmationUnverifiedException(
        'Confirmation may have been saved, but its persisted state could not be reloaded. Reload the profile to verify it.',
      );
    } on SocketException {
      throw const TouristPlanningProfileConfirmationUnverifiedException(
        'Confirmation may have been saved, but its persisted state could not be reloaded. Reload the profile to verify it.',
      );
    } on TimeoutException {
      throw const TouristPlanningProfileConfirmationUnverifiedException(
        'Confirmation may have been saved, but its persisted state could not be reloaded. Reload the profile to verify it.',
      );
    } on FormatException catch (error) {
      throw TouristPlanningProfileConfirmationUnverifiedException(
        'Confirmation may have been saved, but its persisted profile could not be read: ${error.message}',
      );
    }
  }

  String _requireCurrentUserId() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const TouristPlanningProfileAuthenticationException(
        'Sign in before accessing planning preferences.',
      );
    }
    return user.id;
  }

  TouristPlanningProfileSnapshot _snapshotFromRow(Map<String, dynamic> row) {
    final parsed = TouristPlanningProfile.fromJson(row);
    return TouristPlanningProfileSnapshot(
      profile: parsed,
      preferencesConfirmed: parsed.preferencesConfirmed,
      preferencesConfirmedAt: parsed.preferencesConfirmedAt,
    );
  }
}

class TouristPlanningProfileSnapshot {
  final TouristPlanningProfile profile;
  final bool preferencesConfirmed;
  final DateTime? preferencesConfirmedAt;

  const TouristPlanningProfileSnapshot({
    required this.profile,
    required this.preferencesConfirmed,
    this.preferencesConfirmedAt,
  });
}

class TouristPlanningProfileServiceException implements Exception {
  final String message;

  const TouristPlanningProfileServiceException(this.message);

  @override
  String toString() => message;
}

class TouristPlanningProfileAuthenticationException
    extends TouristPlanningProfileServiceException {
  const TouristPlanningProfileAuthenticationException(super.message);
}

class TouristPlanningProfileValidationException
    extends TouristPlanningProfileServiceException {
  final Map<String, String> errors;

  TouristPlanningProfileValidationException(this.errors)
    : super('Planning profile validation failed: ${errors.keys.join(', ')}.');
}

class TouristPlanningProfileNetworkException
    extends TouristPlanningProfileServiceException {
  const TouristPlanningProfileNetworkException(super.message);
}

class TouristPlanningProfileStorageException
    extends TouristPlanningProfileServiceException {
  const TouristPlanningProfileStorageException(super.message);
}

class TouristPlanningProfileConfirmationUnverifiedException
    extends TouristPlanningProfileServiceException {
  const TouristPlanningProfileConfirmationUnverifiedException(super.message);
}

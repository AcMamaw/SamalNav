import 'package:supabase_flutter/supabase_flutter.dart';

/// Read-only adapter over the application's existing Supabase tourist session.
///
/// Account changes are intentionally exposed as invalidation events. Callers
/// capture [accountId] when starting work, then discard results when an event
/// arrives or the active account no longer matches. This is not an auth store.
class TouristAccountLifecycle {
  final String? Function() _readAccountId;
  final Stream<void> changes;

  const TouristAccountLifecycle({
    required String? Function() readAccountId,
    required this.changes,
  }) : _readAccountId = readAccountId;

  String? get accountId => _readAccountId();

  /// Creates an adapter for the existing Supabase auth client, or null in
  /// isolated widget tests that have not initialized Supabase.
  static TouristAccountLifecycle? trySupabase() {
    try {
      final auth = Supabase.instance.client.auth;
      final changes = auth.onAuthStateChange
          .where(
            (state) =>
                state.event == AuthChangeEvent.signedIn ||
                state.event == AuthChangeEvent.signedOut ||
                state.event == AuthChangeEvent.userUpdated,
          )
          .map((_) {});
      return TouristAccountLifecycle(
        readAccountId: () => auth.currentUser?.id,
        changes: changes,
      );
    } on Object {
      return null;
    }
  }
}

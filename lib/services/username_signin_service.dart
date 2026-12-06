import 'package:supabase_flutter/supabase_flutter.dart';

class UsernameSignInSession {
  final String refreshToken;
  const UsernameSignInSession(this.refreshToken);
}

abstract interface class UsernameSignInGateway {
  Future<UsernameSignInSession> authenticate(String username, String password);
  Future<void> restoreSession(String refreshToken);
}

class SupabaseUsernameSignInGateway implements UsernameSignInGateway {
  final SupabaseClient client;
  SupabaseUsernameSignInGateway(this.client);

  @override
  Future<UsernameSignInSession> authenticate(
    String username,
    String password,
  ) async {
    final response = await client.functions.invoke(
      'username-signin',
      body: {'username': username, 'password': password},
    );
    final data = response.data;
    if (data is! Map<String, dynamic> || data['refresh_token'] is! String) {
      throw const FormatException('Authentication failed.');
    }
    return UsernameSignInSession(data['refresh_token'] as String);
  }

  @override
  Future<void> restoreSession(String refreshToken) async {
    await client.auth.setSession(refreshToken);
  }
}

class UsernameSignInService {
  final UsernameSignInGateway gateway;
  UsernameSignInService(this.gateway);

  factory UsernameSignInService.supabase() => UsernameSignInService(
    SupabaseUsernameSignInGateway(Supabase.instance.client),
  );

  Future<void> signIn(String username, String password) async {
    final normalized = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_.]{4,30}$').hasMatch(normalized) ||
        password.isEmpty) {
      throw const UsernameSignInFailure();
    }
    try {
      final result = await gateway.authenticate(normalized, password);
      await gateway.restoreSession(result.refreshToken);
    } catch (_) {
      throw const UsernameSignInFailure();
    }
  }
}

class UsernameSignInFailure implements Exception {
  const UsernameSignInFailure();
}

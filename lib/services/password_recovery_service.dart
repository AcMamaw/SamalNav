import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class PasswordRecoveryGateway {
  Future<void> request(String email);
  Future<void> complete(String email, String code, String newPassword);
  Future<void> signOut();
}

class SupabasePasswordRecoveryGateway implements PasswordRecoveryGateway {
  final SupabaseClient client;

  SupabasePasswordRecoveryGateway(this.client);

  @override
  Future<void> request(String email) =>
      client.auth.resetPasswordForEmail(email.trim());

  @override
  Future<void> complete(String email, String code, String newPassword) async {
    final response = await client.auth.verifyOTP(
      email: email.trim(),
      token: code,
      type: OtpType.recovery,
    );
    if (response.user == null || response.user!.emailConfirmedAt == null) {
      throw const AuthException('Recovery verification was not confirmed.');
    }
    await client.auth.updateUser(UserAttributes(password: newPassword));
    await client.auth.signOut();
  }

  @override
  Future<void> signOut() => client.auth.signOut();
}

class PasswordRecoveryService {
  final PasswordRecoveryGateway gateway;

  PasswordRecoveryService(this.gateway);

  factory PasswordRecoveryService.supabase() => PasswordRecoveryService(
    SupabasePasswordRecoveryGateway(Supabase.instance.client),
  );

  Future<void> request(String email) async {
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const FormatException('Enter the email address for the account.');
    }
    await gateway.request(email.trim());
  }

  Future<void> complete({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const FormatException('Enter the email address for the account.');
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      throw const FormatException('Enter the six-digit recovery code.');
    }
    if (newPassword.length < 6) {
      throw const FormatException(
        'Use a password with at least six characters.',
      );
    }
    await gateway.complete(email.trim(), code.trim(), newPassword);
  }
}

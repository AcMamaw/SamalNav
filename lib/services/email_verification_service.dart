import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class EmailVerificationGateway {
  Future<bool> verifySignupCode(String email, String code);
  Future<void> resendSignupCode(String email);
}

class SupabaseEmailVerificationGateway implements EmailVerificationGateway {
  final SupabaseClient client;

  SupabaseEmailVerificationGateway(this.client);

  @override
  Future<bool> verifySignupCode(String email, String code) async {
    final response = await client.auth.verifyOTP(
      type: OtpType.signup,
      token: code,
      email: email,
    );
    return response.user?.emailConfirmedAt != null;
  }

  @override
  Future<void> resendSignupCode(String email) async {
    await client.auth.resend(type: OtpType.signup, email: email);
  }
}

class EmailVerificationService {
  final EmailVerificationGateway gateway;

  EmailVerificationService(this.gateway);

  factory EmailVerificationService.supabase() => EmailVerificationService(
    SupabaseEmailVerificationGateway(Supabase.instance.client),
  );

  Future<bool> verify(String email, String code) async {
    if (email.trim().isEmpty || !RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      throw const FormatException('Enter the six-digit verification code.');
    }
    return gateway.verifySignupCode(email.trim(), code.trim());
  }

  Future<void> resend(String email) async {
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const FormatException('A valid account email is required.');
    }
    await gateway.resendSignupCode(email.trim());
  }
}

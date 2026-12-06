import 'package:supabase_flutter/supabase_flutter.dart';

enum AdminMfaDisposition { enrollmentRequired, challengeRequired, permitted }

class AdminMfaGate {
  final AdminMfaDisposition disposition;
  final String? factorId;

  const AdminMfaGate(this.disposition, {this.factorId});
}

class TotpEnrollmentData {
  final String factorId;
  final String secret;
  final String uri;

  const TotpEnrollmentData({
    required this.factorId,
    required this.secret,
    required this.uri,
  });
}

abstract interface class AdminMfaGateway {
  Future<List<String>> verifiedTotpFactorIds();
  Future<bool> isAal2();
  Future<TotpEnrollmentData> enrollTotp();
  Future<bool> verifyEnrollment(String factorId, String code);
  Future<bool> challenge(String factorId, String code);
}

class SupabaseAdminMfaGateway implements AdminMfaGateway {
  final SupabaseClient client;

  SupabaseAdminMfaGateway(this.client);

  @override
  Future<List<String>> verifiedTotpFactorIds() async {
    final factors = await client.auth.mfa.listFactors();
    return factors.totp.map((factor) => factor.id).toList(growable: false);
  }

  @override
  Future<bool> isAal2() async {
    final assurance = client.auth.mfa.getAuthenticatorAssuranceLevel();
    return assurance.currentLevel == AuthenticatorAssuranceLevels.aal2;
  }

  @override
  Future<TotpEnrollmentData> enrollTotp() async {
    final response = await client.auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: 'SAMAL NAV',
      friendlyName: 'SAMAL NAV administrator',
    );
    final totp = response.totp;
    if (totp == null) {
      throw const AuthException('TOTP enrollment response was incomplete.');
    }
    return TotpEnrollmentData(
      factorId: response.id,
      secret: totp.secret,
      uri: totp.uri,
    );
  }

  @override
  Future<bool> verifyEnrollment(String factorId, String code) async {
    final challenge = await client.auth.mfa.challenge(factorId: factorId);
    await client.auth.mfa.verify(
      factorId: factorId,
      challengeId: challenge.id,
      code: code,
    );
    return isAal2();
  }

  @override
  Future<bool> challenge(String factorId, String code) async {
    await client.auth.mfa.challengeAndVerify(factorId: factorId, code: code);
    return isAal2();
  }
}

class AdminMfaService {
  final AdminMfaGateway gateway;

  AdminMfaService(this.gateway);

  factory AdminMfaService.supabase() =>
      AdminMfaService(SupabaseAdminMfaGateway(Supabase.instance.client));

  Future<AdminMfaGate> inspect() async {
    final factors = await gateway.verifiedTotpFactorIds();
    if (factors.isEmpty) {
      return const AdminMfaGate(AdminMfaDisposition.enrollmentRequired);
    }
    final factorId = factors.first;
    if (!await gateway.isAal2()) {
      return AdminMfaGate(
        AdminMfaDisposition.challengeRequired,
        factorId: factorId,
      );
    }
    return AdminMfaGate(AdminMfaDisposition.permitted, factorId: factorId);
  }

  Future<TotpEnrollmentData> beginEnrollment() => gateway.enrollTotp();

  Future<bool> verifyEnrollment(String factorId, String code) async {
    if (!_validCode(code)) return false;
    return gateway.verifyEnrollment(factorId, code);
  }

  Future<bool> challenge(String factorId, String code) async {
    if (!_validCode(code)) return false;
    return gateway.challenge(factorId, code);
  }

  static bool _validCode(String code) => RegExp(r'^\d{6}$').hasMatch(code);
}

import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/services/admin_mfa_service.dart';

class _FakeMfaGateway implements AdminMfaGateway {
  List<String> factorIds = const [];
  bool aal2 = false;
  bool enrollmentAccepted = true;
  bool challengeAccepted = true;
  int enrollmentCalls = 0;
  int challengeCalls = 0;

  @override
  Future<List<String>> verifiedTotpFactorIds() async => factorIds;

  @override
  Future<bool> isAal2() async => aal2;

  @override
  Future<TotpEnrollmentData> enrollTotp() async {
    enrollmentCalls++;
    return const TotpEnrollmentData(
      factorId: 'new-factor',
      secret: 'test-secret',
      uri: 'otpauth://totp/test',
    );
  }

  @override
  Future<bool> verifyEnrollment(String factorId, String code) async {
    enrollmentCalls++;
    aal2 = enrollmentAccepted;
    if (enrollmentAccepted) factorIds = [factorId];
    return enrollmentAccepted;
  }

  @override
  Future<bool> challenge(String factorId, String code) async {
    challengeCalls++;
    aal2 = challengeAccepted;
    return challengeAccepted;
  }
}

void main() {
  group('AdminMfaService', () {
    test('requires enrollment when there is no verified TOTP factor', () async {
      final gateway = _FakeMfaGateway();
      final gate = await AdminMfaService(gateway).inspect();
      expect(gate.disposition, AdminMfaDisposition.enrollmentRequired);
      expect(gate.factorId, isNull);
    });

    test('requires challenge for a verified factor at AAL1', () async {
      final gateway = _FakeMfaGateway()..factorIds = ['factor-1'];
      final gate = await AdminMfaService(gateway).inspect();
      expect(gate.disposition, AdminMfaDisposition.challengeRequired);
      expect(gate.factorId, 'factor-1');
    });

    test('permits only a verified factor with AAL2', () async {
      final gateway = _FakeMfaGateway()
        ..factorIds = ['factor-1']
        ..aal2 = true;
      final gate = await AdminMfaService(gateway).inspect();
      expect(gate.disposition, AdminMfaDisposition.permitted);
    });

    test(
      'rejects malformed challenge codes before calling the provider',
      () async {
        final gateway = _FakeMfaGateway();
        expect(
          await AdminMfaService(gateway).challenge('factor-1', '12x456'),
          false,
        );
        expect(gateway.challengeCalls, 0);
      },
    );

    test('failed challenge does not grant AAL2', () async {
      final gateway = _FakeMfaGateway()..challengeAccepted = false;
      expect(
        await AdminMfaService(gateway).challenge('factor-1', '123456'),
        false,
      );
      expect(await gateway.isAal2(), false);
    });

    test('successful enrollment is followed by provider assurance', () async {
      final gateway = _FakeMfaGateway();
      final service = AdminMfaService(gateway);
      final enrollment = await service.beginEnrollment();
      expect(enrollment.factorId, 'new-factor');
      expect(
        await service.verifyEnrollment(enrollment.factorId, '123456'),
        true,
      );
      expect(
        (await service.inspect()).disposition,
        AdminMfaDisposition.permitted,
      );
    });
  });
}

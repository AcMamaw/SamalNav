import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/services/email_verification_service.dart';

class _FakeEmailVerificationGateway implements EmailVerificationGateway {
  String? verifiedEmail;
  String? verifiedCode;
  String? resentEmail;
  bool verificationResult = true;
  Object? verificationError;
  Object? resendError;

  @override
  Future<bool> verifySignupCode(String email, String code) async {
    verifiedEmail = email;
    verifiedCode = code;
    if (verificationError case final error?) throw error;
    return verificationResult;
  }

  @override
  Future<void> resendSignupCode(String email) async {
    resentEmail = email;
    if (resendError case final error?) throw error;
  }
}

void main() {
  group('EmailVerificationService', () {
    test('passes a normalized six-digit signup code to the provider', () async {
      final gateway = _FakeEmailVerificationGateway();
      final service = EmailVerificationService(gateway);

      final confirmed = await service.verify(
        ' traveler@example.com ',
        ' 123456 ',
      );

      expect(confirmed, isTrue);
      expect(gateway.verifiedEmail, 'traveler@example.com');
      expect(gateway.verifiedCode, '123456');
    });

    test(
      'does not report confirmation when provider has no confirmed user',
      () async {
        final gateway = _FakeEmailVerificationGateway()
          ..verificationResult = false;

        expect(
          await EmailVerificationService(
            gateway,
          ).verify('traveler@example.com', '123456'),
          isFalse,
        );
      },
    );

    test(
      'rejects malformed verification codes before provider access',
      () async {
        final gateway = _FakeEmailVerificationGateway();

        await expectLater(
          EmailVerificationService(
            gateway,
          ).verify('traveler@example.com', '12345x'),
          throwsFormatException,
        );
        expect(gateway.verifiedEmail, isNull);
      },
    );

    test('surfaces provider rejection for expired or reused codes', () async {
      final gateway = _FakeEmailVerificationGateway()
        ..verificationError = StateError('provider rejected code');

      await expectLater(
        EmailVerificationService(
          gateway,
        ).verify('traveler@example.com', '123456'),
        throwsStateError,
      );
    });

    test(
      'resends through provider and leaves server throttling to Auth',
      () async {
        final gateway = _FakeEmailVerificationGateway();

        await EmailVerificationService(
          gateway,
        ).resend(' traveler@example.com ');

        expect(gateway.resentEmail, 'traveler@example.com');
      },
    );

    test('resend does not conceal provider throttling errors', () async {
      final gateway = _FakeEmailVerificationGateway()
        ..resendError = StateError('provider rate limited');

      await expectLater(
        EmailVerificationService(gateway).resend('traveler@example.com'),
        throwsStateError,
      );
    });
  });
}

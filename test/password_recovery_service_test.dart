import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/services/password_recovery_service.dart';

class _FakeRecoveryGateway implements PasswordRecoveryGateway {
  String? requestedEmail;
  String? completedEmail;
  String? completedCode;
  String? completedPassword;

  @override
  Future<void> request(String email) async => requestedEmail = email;

  @override
  Future<void> complete(String email, String code, String newPassword) async {
    completedEmail = email;
    completedCode = code;
    completedPassword = newPassword;
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  group('PasswordRecoveryService', () {
    test(
      'requests recovery without revealing account lookup results',
      () async {
        final gateway = _FakeRecoveryGateway();
        await PasswordRecoveryService(gateway).request(' user@example.test ');
        expect(gateway.requestedEmail, 'user@example.test');
      },
    );

    test(
      'rejects invalid recovery identifiers before provider request',
      () async {
        final gateway = _FakeRecoveryGateway();
        expect(
          () => PasswordRecoveryService(gateway).request('unknown'),
          throwsFormatException,
        );
        expect(gateway.requestedEmail, isNull);
      },
    );

    test('requires six digits and a new password before completion', () async {
      final gateway = _FakeRecoveryGateway();
      final service = PasswordRecoveryService(gateway);
      await expectLater(
        service.complete(
          email: 'u@example.test',
          code: '123',
          newPassword: 'new',
        ),
        throwsFormatException,
      );
      await expectLater(
        service.complete(
          email: 'u@example.test',
          code: '123456',
          newPassword: '',
        ),
        throwsFormatException,
      );
      await expectLater(
        service.complete(
          email: 'u@example.test',
          code: '123456',
          newPassword: 'new',
        ),
        throwsFormatException,
      );
      await expectLater(
        service.complete(
          email: 'invalid',
          code: '123456',
          newPassword: 'new-password',
        ),
        throwsFormatException,
      );
      expect(gateway.completedCode, isNull);
    });

    test(
      'passes the verified recovery code and password to the provider adapter',
      () async {
        final gateway = _FakeRecoveryGateway();
        await PasswordRecoveryService(gateway).complete(
          email: ' user@example.test ',
          code: '123456',
          newPassword: 'new-password',
        );
        expect(gateway.completedEmail, 'user@example.test');
        expect(gateway.completedCode, '123456');
        expect(gateway.completedPassword, 'new-password');
      },
    );
  });
}

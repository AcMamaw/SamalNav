import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/services/username_signin_service.dart';

class _FakeUsernameGateway implements UsernameSignInGateway {
  String? username;
  String? password;
  String? restoredToken;
  bool fail = false;

  @override
  Future<UsernameSignInSession> authenticate(
    String username,
    String password,
  ) async {
    this.username = username;
    this.password = password;
    if (fail) throw StateError('private server failure detail');
    return const UsernameSignInSession('refresh-token-only');
  }

  @override
  Future<void> restoreSession(String refreshToken) async {
    restoredToken = refreshToken;
  }
}

void main() {
  group('UsernameSignInService', () {
    test('normalizes username and restores a token-only session', () async {
      final gateway = _FakeUsernameGateway();
      await UsernameSignInService(gateway).signIn(' Test.User ', 'secret');
      expect(gateway.username, 'test.user');
      expect(gateway.password, 'secret');
      expect(gateway.restoredToken, 'refresh-token-only');
    });

    test(
      'rejects invalid username format without contacting the server',
      () async {
        final gateway = _FakeUsernameGateway();
        await expectLater(
          UsernameSignInService(gateway).signIn('bad name', 'secret'),
          throwsA(isA<UsernameSignInFailure>()),
        );
        expect(gateway.username, isNull);
      },
    );

    test(
      'uses a generic error for invalid credentials and server failures',
      () async {
        final gateway = _FakeUsernameGateway()..fail = true;
        await expectLater(
          UsernameSignInService(gateway).signIn('valid_name', 'secret'),
          throwsA(isA<UsernameSignInFailure>()),
        );
        expect(gateway.restoredToken, isNull);
      },
    );

    test('does not issue a username lookup for an email identity', () async {
      final gateway = _FakeUsernameGateway();
      await expectLater(
        UsernameSignInService(gateway).signIn('person@example.test', 'secret'),
        throwsA(isA<UsernameSignInFailure>()),
      );
      expect(gateway.username, isNull);
    });
  });
}

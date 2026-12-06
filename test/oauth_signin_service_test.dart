import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:samal_nav/services/oauth_signin_service.dart';

class _FakeOAuthGateway implements OAuthSignInGateway {
  OAuthProvider? provider;
  String? redirect;
  bool result = true;

  @override
  Future<bool> start(OAuthProvider provider, String redirectTo) async {
    this.provider = provider;
    redirect = redirectTo;
    return result;
  }
}

void main() {
  group('OAuthSignInService', () {
    test('starts Google OAuth with the web callback', () async {
      final gateway = _FakeOAuthGateway();
      final service = OAuthSignInService(gateway);
      await service.google(
        isWeb: true,
        webOrigin: 'https://app.example.test',
        webBasePath: '/planner',
      );
      expect(gateway.provider, OAuthProvider.google);
      expect(
        gateway.redirect,
        'https://app.example.test/planner/login-callback',
      );
    });

    test('starts Facebook OAuth with the native callback', () async {
      final gateway = _FakeOAuthGateway();
      await OAuthSignInService(
        gateway,
      ).facebook(isWeb: false, webOrigin: '', webBasePath: '');
      expect(gateway.provider, OAuthProvider.facebook);
      expect(gateway.redirect, 'io.supabase.samalnav://login-callback');
    });

    test('uses the app root callback when a web base path is empty', () async {
      final gateway = _FakeOAuthGateway();
      await OAuthSignInService(gateway).google(
        isWeb: true,
        webOrigin: 'https://app.example.test',
        webBasePath: '',
      );
      expect(gateway.redirect, 'https://app.example.test/login-callback');
    });

    test('cancellation remains a non-success result', () async {
      final gateway = _FakeOAuthGateway()..result = false;
      final result = await OAuthSignInService(
        gateway,
      ).google(isWeb: false, webOrigin: '', webBasePath: '');
      expect(result, false);
    });
  });
}

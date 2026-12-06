import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class OAuthSignInGateway {
  Future<bool> start(OAuthProvider provider, String redirectTo);
}

class SupabaseOAuthSignInGateway implements OAuthSignInGateway {
  final SupabaseClient client;
  SupabaseOAuthSignInGateway(this.client);

  @override
  Future<bool> start(OAuthProvider provider, String redirectTo) =>
      client.auth.signInWithOAuth(provider, redirectTo: redirectTo);
}

class OAuthSignInService {
  final OAuthSignInGateway gateway;
  OAuthSignInService(this.gateway);

  factory OAuthSignInService.supabase() =>
      OAuthSignInService(SupabaseOAuthSignInGateway(Supabase.instance.client));

  static String callback({
    required bool isWeb,
    required String webOrigin,
    required String webBasePath,
  }) {
    if (!isWeb) return 'io.supabase.samalnav://login-callback';
    final path = webBasePath.isEmpty ? '/' : webBasePath;
    final normalizedPath = path.endsWith('/') ? path : '$path/';
    return '$webOrigin${normalizedPath}login-callback';
  }

  Future<bool> google({
    required bool isWeb,
    required String webOrigin,
    required String webBasePath,
  }) => gateway.start(
    OAuthProvider.google,
    callback(isWeb: isWeb, webOrigin: webOrigin, webBasePath: webBasePath),
  );

  Future<bool> facebook({
    required bool isWeb,
    required String webOrigin,
    required String webBasePath,
  }) => gateway.start(
    OAuthProvider.facebook,
    callback(isWeb: isWeb, webOrigin: webOrigin, webBasePath: webBasePath),
  );
}

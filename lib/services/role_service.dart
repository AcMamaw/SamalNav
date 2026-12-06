import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/routes.dart';
import '../models/app_role.dart';
import 'admin_mfa_service.dart';

class RoleService {
  static SupabaseClient get _client => Supabase.instance.client;

  /// Home route for each role after login.
  static String homeRouteFor(AppRole role) {
    switch (role) {
      case AppRole.tourist:
        return AppRoutes.home;
      case AppRole.establishmentOwner:
        return AppRoutes.establishmentOwner;
      case AppRole.administrator:
        return AppRoutes.administrator;
      case AppRole.superAdmin:
        return AppRoutes.superAdmin;
    }
  }

  /// Fetch the signed-in user's role from the profiles table.
  static Future<AppRole> fetchCurrentUserRole() async {
    final user = _client.auth.currentUser;
    if (user == null) return AppRole.tourist;

    try {
      final data = await _client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();

      if (data != null && data['role'] != null) {
        return AppRole.fromString(data['role'] as String?);
      }
    } catch (_) {
      // A role is trusted only when it comes from the protected profile row.
    }

    return AppRole.tourist;
  }

  /// Create or update a profile row for a newly registered tourist.
  static Future<void> ensureTouristProfile({
    required String userId,
    required String email,
    required String displayName,
    required String username,
  }) async {
    await _client.from('profiles').upsert({
      'id': userId,
      'email': email,
      'display_name': displayName,
      'username': username,
    });
  }

  static Future<bool> currentUserHasUsername() async {
    final user = _client.auth.currentUser;
    if (user == null) return false;
    final row = await _client
        .from('profiles')
        .select('username')
        .eq('id', user.id)
        .maybeSingle();
    return (row?['username'] as String?)?.trim().isNotEmpty ?? false;
  }

  static Future<void> routeToRoleHome(
    BuildContext context,
    AppRole role,
  ) async {
    if (!context.mounted) return;
    if (role == AppRole.administrator || role == AppRole.superAdmin) {
      try {
        final gate = await AdminMfaService.supabase().inspect();
        if (!context.mounted) return;
        if (gate.disposition != AdminMfaDisposition.permitted) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil(AppRoutes.adminMfa, (_) => false);
          return;
        }
      } catch (_) {
        if (!context.mounted) return;
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(AppRoutes.adminMfa, (_) => false);
        return;
      }
    }
    if (context.mounted) {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(homeRouteFor(role), (_) => false);
    }
  }

  /// Redirect if the current user does not have one of [allowedRoles].
  static Future<void> guardRoute(
    BuildContext context, {
    required List<AppRole> allowedRoles,
  }) async {
    final role = await fetchCurrentUserRole();
    if (!allowedRoles.contains(role) && context.mounted) {
      Navigator.of(context).pushReplacementNamed(homeRouteFor(role));
      return;
    }
    if ((role == AppRole.administrator || role == AppRole.superAdmin) &&
        context.mounted) {
      try {
        final gate = await AdminMfaService.supabase().inspect();
        if (gate.disposition != AdminMfaDisposition.permitted &&
            context.mounted) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil(AppRoutes.adminMfa, (_) => false);
        }
      } catch (_) {
        if (context.mounted) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil(AppRoutes.adminMfa, (_) => false);
        }
      }
    }
  }

  static Future<void> signOutAndGoLanding(BuildContext context) async {
    await _client.auth.signOut();
    if (context.mounted) {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRoutes.landing, (route) => false);
    }
  }
}

import 'package:supabase_flutter/supabase_flutter.dart';

/// SEC-D13 request and attestation boundary. This service deliberately has no
/// Auth factor-removal operation; approval returns an execution-disabled state.
class AdminMfaRecoveryService {
  AdminMfaRecoveryService(this._client);

  final SupabaseClient _client;

  Future<void> begin({
    required String targetUserId,
    required String requestId,
  }) async {
    await _client.rpc(
      'task100e_begin_admin_mfa_recovery',
      params: {'p_target_user_id': targetUserId, 'p_request_id': requestId},
    );
  }

  /// Outcomes are an authorized personnel attestation. The database checks
  /// the caller against the owner-managed recovery-authorizer allowlist and
  /// binds the result to both request and target.
  Future<void> recordVerification({
    required String targetUserId,
    required String requestId,
    required String verificationMethod,
    required bool emailOwnershipVerified,
    required bool institutionalIdentityVerified,
    required bool currentAdminAuthorizationVerified,
  }) async {
    await _client.rpc(
      'task100e_record_admin_mfa_verification',
      params: {
        'p_request_id': requestId,
        'p_target_user_id': targetUserId,
        'p_verification_method': verificationMethod,
        'p_email_ownership_verified': emailOwnershipVerified,
        'p_institutional_identity_verified': institutionalIdentityVerified,
        'p_current_admin_authorization_verified':
            currentAdminAuthorizationVerified,
      },
    );
  }

  /// Returns a status only. `approved_execution_disabled` is not a factor
  /// operation and must not be displayed as completed recovery.
  Future<String> approve({
    required String targetUserId,
    required String requestId,
  }) async {
    final result = await _client.rpc(
      'task100e_approve_admin_mfa_recovery',
      params: {'p_request_id': requestId, 'p_target_user_id': targetUserId},
    );
    return result as String;
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samal_nav/services/admin_mfa_recovery_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'service calls request, verification, and execution-disabled approval RPCs',
    () async {
      final rpcCalls = <MapEntry<String, Map<String, dynamic>>>[];
      final client = SupabaseClient(
        'http://localhost:54321',
        'synthetic-test-key',
        httpClient: MockClient((request) async {
          final rpcName = request.url.pathSegments.last;
          rpcCalls.add(
            MapEntry(rpcName, jsonDecode(request.body) as Map<String, dynamic>),
          );
          return http.Response(
            rpcName == 'task100e_approve_admin_mfa_recovery'
                ? '"approved_execution_disabled"'
                : '',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final service = AdminMfaRecoveryService(client);

      await service.begin(targetUserId: 'target-id', requestId: 'request-id');
      await service.recordVerification(
        targetUserId: 'target-id',
        requestId: 'request-id',
        verificationMethod: 'authorized-personnel-attestation',
        emailOwnershipVerified: true,
        institutionalIdentityVerified: true,
        currentAdminAuthorizationVerified: true,
      );
      final approval = await service.approve(
        targetUserId: 'target-id',
        requestId: 'request-id',
      );

      expect(approval, 'approved_execution_disabled');
      expect(rpcCalls.map((call) => call.key), [
        'task100e_begin_admin_mfa_recovery',
        'task100e_record_admin_mfa_verification',
        'task100e_approve_admin_mfa_recovery',
      ]);
      expect(rpcCalls[1].value['p_target_user_id'], 'target-id');
      expect(rpcCalls[1].value['p_email_ownership_verified'], isTrue);
      expect(rpcCalls[1].value['p_institutional_identity_verified'], isTrue);
      expect(
        rpcCalls[1].value['p_current_admin_authorization_verified'],
        isTrue,
      );
    },
  );
}

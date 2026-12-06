# Controlled Administrative MFA Recovery Runbook

**Project:** SAMAL NAV

**Status:** Controlled procedure template; execution is blocked until an approved account-ownership verification procedure and the server recovery operation are established.

**Scope:** Tourism Administrator MFA recovery and Super Administrator recovery under project-owner control. This document does not authorize recovery of any real account.

## Tourism Administrator recovery

1. Confirm that the requester is an authorized Super Administrator and has current AAL2 assurance. The application recovery request boundary repeats these checks against the authenticated database context.
2. Confirm the target is an existing Tourism Administrator using the server-side profile and Auth account. Do not trust a client-supplied role or email. Reject self-recovery, ordinary users, Establishment Owners, and all Super Administrator targets.
3. **Stop here until an owner-approved account-ownership procedure exists.** Email access, password recovery, or a requester-provided statement alone is not proof. The local Task 100D request procedure records the authorized attempt and returns blocked; it does not call an Auth factor-management operation.
4. After the verification procedure is approved and implemented, record its controlled evidence reference and the authorization decision without recording credentials, OTPs, TOTP secrets, recovery codes, passwords, or raw identity documents in application logs.
5. Only a server-side administrative Auth client may remove a target factor. Never expose a service-role credential to Flutter. Supabase documents the Admin MFA `deleteFactor` operation; deleting a verified factor logs the target out of active sessions. Verify the deployed Auth version and behavior in a non-production environment before relying on it. [Supabase Admin MFA `deleteFactor`](https://supabase.com/docs/reference/javascript/auth-admin-deletefactor)
6. Record request ID, actor ID, target ID, factor ID, approved evidence reference, timestamp, and operation outcome in the approved controlled security audit. Reconcile partial outcomes before any retry; reuse the same idempotency request ID. The current local implementation records blocked requests only; successful-operation auditing is not implemented.
7. Keep the target out of privileged routes. After the factor is removed and the target authenticates again, require TOTP enrollment and successful verification. The existing route gate sends an account with no verified TOTP factor to enrollment and does not grant privileged access until AAL2 is confirmed.
8. Record completion and the target's successful re-enrollment/challenge in the controlled incident record. Do not alter the target's role or identity as a recovery shortcut.

## Super Administrator recovery

- No application recovery endpoint or self-approved bypass is permitted. The Task 100D SQL boundary rejects Super Administrator targets.
- Recovery is exclusively under authorized database/project-owner control. Before action, the project owner must use an approved identity-verification and authorization procedure. If that procedure, the responsible authority, or required evidence is not defined, **stop and do not remove a factor**.
- Preserve the existing Auth identity and `super_admin` role. Use only a supported server/project-owner Auth administrative mechanism, record the controlled owner action and outcome, and revoke sessions where the supported operation does so or the approved procedure requires it.
- Require fresh TOTP enrollment and successful MFA authentication before restoring privileged access. No role reassignment, privilege elevation, or ordinary-session bypass may substitute for re-enrollment.

## Recovery record fields

Record only the minimum non-secret audit metadata required by the approved process: request ID, actor and target IDs, verified current roles, assurance result, verification-evidence reference, factor operation, result, timestamp, and any partial-failure disposition. Do not place secret material or raw identity documents in `security_audit_events` or logs.

## Local implementation boundary

`supabase/non_production/migrations/202612090001_task100d_admin_mfa_recovery_guard.sql` adds an authenticated RPC that requires an AAL2 Super Administrator, rejects self-recovery and non-Administrator targets, records the blocked request, and deduplicates the request ID. It always returns a blocked result because no account-ownership verification procedure is configured. The candidate and its test are not deployed. No factor was removed and no account was changed.

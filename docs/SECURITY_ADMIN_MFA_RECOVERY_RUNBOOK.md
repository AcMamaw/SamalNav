# Controlled Administrative MFA Recovery Runbook

**Project:** SAMAL NAV
**Status:** SEC-D13 verification policy is owner-approved. The local Task 100E candidate records requests, authorized attestations, and a separate approval, but factor execution remains disabled. This runbook does not authorize recovery of a real account.

## Tourism Administrator recovery

1. The requester must be a different, currently authorized Super Administrator with AAL2. The protected database request operation rechecks actor role, AAL2, target identity, current target role, self-recovery, and duplicate request ID.
2. Open a request with a unique request ID for an existing Tourism Administrator. Super Administrator targets, self-recovery, and other target roles are rejected.
3. An owner-designated recovery verifier independently verifies all of the following: current control of the registered email address; institutional identity against official Tourism Office personnel records; and the target's current authorization to hold the administrative role. Do not infer these facts from a client flag, caller-provided role/email, an existing email-confirmed timestamp, or a password-recovery event.
4. The allowlisted verifier records the verification method, three outcomes, verifier identity, and timestamp against both the specific request and target. The affected account and requester cannot certify the evidence. The application stores no raw personnel records, passwords, OTPs, TOTP secrets, or recovery codes.
5. A distinct owner-designated approver records explicit approval. Requester, verifier, approver, and target must be distinct. The database checks the target's current role again at approval and records the decision and timestamp.
6. **Stop after approval in the current implementation.** The candidate returns `approved_execution_disabled`; it does not remove a factor or authorize a factor operation. Do not interpret approval as completed recovery.
7. Actual execution requires separately validated server-only Supabase Auth factor management, immediate role/authorization revalidation, duplicate execution protection, safe partial-failure handling, session invalidation, auditable execution outcome, and a verified MFA re-enrollment/challenge gate. No client may receive service-role credentials. Supabase documents Admin MFA `deleteFactor`; deleting a verified factor logs the target out of active sessions. Validate the supported Auth version and behavior in non-production before any execution integration. [Supabase Admin MFA `deleteFactor`](https://supabase.com/docs/reference/javascript/auth-admin-deletefactor)

## SEC-D13 operational prerequisites

- The owner-approved procedure must be adopted by the institution.
- The project owner must identify and install the authorized verifier and approver accounts into the private `admin_mfa_recovery_authorizers` allowlist through a controlled owner operation. It is empty by default; ordinary app roles cannot edit it.
- Verification must be performed by the authorized personnel, not inferred by application logic. Keep only necessary evidence references, outcomes, identities, and timestamps; avoid copying personnel documents.
- PostgreSQL/PostgREST/Auth runtime, execution failure handling, session behavior, and mandatory re-enrollment must be validated in non-production before execution is considered.

## Super Administrator recovery

- No ordinary application endpoint may recover a Super Administrator account.
- Recovery remains under authorized database/project-owner control using a separately verified owner procedure. If the responsible owner, verification, or authorization evidence is unavailable, stop.
- Preserve the existing identity and Super Administrator role. Require MFA re-enrollment and a successful challenge before privileged access resumes. No role reassignment or ordinary-session bypass is permitted.

## Local implementation boundary

Task 100D's candidate request RPC remains fail-closed. Task 100E adds request-bound verification and distinct approval records plus an `AdminMfaRecoveryService` that calls only those SQL RPCs. There is no factor-removal method, actual Auth operation, or recovery UI. The candidate files are not deployed; no real personnel verification, account recovery, or factor change has occurred.

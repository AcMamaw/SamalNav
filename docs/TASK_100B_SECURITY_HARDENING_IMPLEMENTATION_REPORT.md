# Task 100B — Security Hardening Implementation Report

**Project:** SAMAL NAV
**Status:** Local implementation and synthetic validation completed in part; not production-ready.
**Scope:** SEC-D01 through SEC-D11, using local application code, candidate SQL, and synthetic data only.

## Decision status

| Decision | Local implementation and evidence | Status / remaining limitation |
|---|---|---|
| SEC-D01 Owner onboarding | Tourist owner-application flow, administrator review UI, server-side decision RPC, audit trail, pending-application uniqueness, and multi-establishment ownership support. Approval creates an unverified, inactive, unpublished establishment. | Implemented; synthetic SQL assertions pass. No production application or real owner approval. |
| SEC-D02 Administrator provisioning | SuperAdmin role-management UI requires a reason; protected role RPC checks persisted role and AAL2, blocks self-promotion and unauthorized role assignment, and records actor/target/old/new/reason/time. | Implemented locally; synthetic AAL2 and authorization assertions pass. Actual Supabase MFA configuration is unverified. |
| SEC-D03 SuperAdmin provisioning | Application RPC cannot assign or change a SuperAdmin; last-SuperAdmin guard and audited role controls are in the candidate SQL. | Application restrictions and synthetic guard tests pass. A controlled database-owner provisioning/revocation operation is a deployment procedure, not executed; no account was provisioned. |
| SEC-D04 Public profiles | `public_profiles` exposes display name and image only for authors associated with eligible published reviews; private profile fields are excluded. | Implemented locally; projection assertions pass. PostgREST/runtime visibility has not been tested. |
| SEC-D05 Establishment visibility | Candidate separates verification, active, and publication state; public directory projection fails closed unless all are true. Administrator operations are reasoned and AAL2-protected; owners retain their own records. | Implemented locally; synthetic visibility assertions pass. Existing records are not auto-verified, activated, or published. Accreditation evidence remains separate. |
| SEC-D06 Destination eligibility | Public/eligible destination policies and planning data access require active and verified status; administrative status/location-verification operations are protected. | Implemented locally; synthetic SQL checks pass. Client-side integration and deployed schema/status reconciliation remain unverified. Historical itinerary records are retained. |
| SEC-D07 Review voting | Private per-user vote table, unique voter/review key, set/change/remove RPCs, self-vote rejection, public totals, and old counter-function restrictions. Historical counts remain separate. | Implemented locally; synthetic vote and counter-preservation assertions pass. Concurrency behavior is protected transactionally but not load-tested. |
| SEC-D08 Legacy reviews | Ordinary users receive a read-only historical projection; writes are revoked and administrators can hide records through an audited operation. New reviews remain separate. | Implemented locally; synthetic visibility/moderation assertions pass. Actual deployed legacy schema and PostgREST behavior are unverified. |
| SEC-D09 Authentication | Email/password and server-mediated username login paths; generic login failures; Google/Facebook OAuth handlers and callback route; social username completion; email OTP verification page now gates profile completion/protected navigation on `emailConfirmedAt`. | Partially implemented. No live OAuth credentials/provider test, username Edge Function runtime test, account-linking test, or Supabase Auth OTP configuration test. OTP expiry, attempt limits, and server resend throttling are not verified/configured here. |
| SEC-D10 Username, email, MFA | Username syntax, case-insensitive uniqueness, reserved-name checks, and server-side username resolution are represented in application/candidate SQL. Privileged SQL RPCs require AAL2. | Partially implemented. Username rate-limit settings intentionally fail closed until values are supplied; Edge Function/Deno runtime is unavailable. No TOTP enrollment/challenge UI or recovery flow exists. Email OTP lifetime/attempt/resend controls require external Auth configuration. |
| SEC-D11 Preference confirmation | Candidate reset changes only confirmation to false/null, preserving preference arrays and unrelated profile data; migration 008 protected operations and tests are included in local sequence. | Implemented for conservative reset/no-preference security boundary; integrated synthetic tests pass. Selected-category confirmation remains disabled pending canonical UUID/category validation and protected operation verification. No production reset occurred. |

## Implementation and migration locations

- Candidate security migration: `supabase/non_production/migrations/202612070001_task100b_approved_security_policies.sql`.
- Task 100 candidate prerequisite: `supabase/non_production/migrations/202612060001_task100_security_hardening.sql`.
- Existing dependency migrations used for local rehearsal: `supabase/migrations/008_secure_tourist_preference_confirmation.sql`, `009_server_persisted_itinerary_drafts.sql`, and `010_tourism_circuit_catalog.sql`. No historical migration was replayed against a remote database.
- Security assertions: `supabase/tests/task100b_approved_security_policies.sql`, together with the existing Task 100 and preference-confirmation suites.
- Authentication UI and routing: `lib/screens/auth_screens/login_page.dart`, `register_page.dart`, `email_verification_page.dart`, `complete_social_profile_page.dart`, `lib/config/routes.dart`, and `lib/main.dart`.
- Server-mediated username sign-in: `supabase/functions/username-signin/index.ts`; it requires deployment environment configuration and was not executed locally because Deno/Supabase Auth is unavailable.
- Owner-application, administrator, public-establishment, review-vote, directory, circuit, and profile access changes are in the corresponding service, screen, and model files in `lib/`.

### Local dependency sequence

The successful synthetic run used a fresh loopback-only PostgreSQL 18.7 cluster and this order:

1. `supabase/tests/fixtures/task100_security_baseline.sql`.
2. Migration 008.
3. Task 100 candidate migration, with a test-only historical RPC stub required by that synthetic fixture.
4. Existing local preference-confirmation and Task 100 SQL assertion suites.
5. Migrations 009 and 010.
6. Task 100B candidate migration.
7. Task 100B SQL assertion suite.

All assertions in that ordered run completed with exit code 0, and the temporary server was stopped. An earlier attempt ran the preference-confirmation suite before Task 100 removed a deliberately permissive fixture policy and failed its cross-user-read assertion; a separate initial attempt used the wrong signature for a test-only historical RPC stub. Neither indicated a Task 100B candidate defect. The final complete, correctly ordered run passed without hot-patching candidate SQL.

This is fixture evidence only. PostgreSQL 17.11 target compatibility and PostgREST/JWT behavior remain unverified.

## Validation results

- Flutter/Dart: Flutter 3.41.9, Dart 3.11.5.
- `flutter --suppress-analytics test`: **456 passed, 0 failed**, exit 0 after the final login-routing adjustment.
- Changed Dart formatting check: **60 files checked, 0 changed**, exit 0.
- `flutter --suppress-analytics analyze --no-pub`: **0 errors, 0 warnings, 9 informational lints**, exit 1 because infos are reported as issues. The lints are existing curly-brace style findings in `transport_catalog.dart` and establishment dashboard files; no analyzer finding is in the email verification changes.
- Synthetic PostgreSQL 18.7 migration and security suites: **passed**, exit 0 on a fresh disposable loopback-only cluster.
- `git diff --check`: **passed**, exit 0. Git printed line-ending conversion warnings for pre-existing working-tree files; no whitespace errors were found.
- `.mvn/`: remained absent; it was not recreated. Existing modified and untracked project work was preserved. No staging, commit, reset, clean, stash, or revert occurred.

## Incomplete validation and deployment requirements

1. No UI/request tests currently exercise OTP entry, expired/reused codes, resend timing, OAuth callback/cancellation, account linking, or the username Edge Function. The 456-test result does not establish those live Auth behaviors.
2. Supabase Auth must be configured and verified for mandatory email confirmation, numeric six-digit OTP, expiry, attempt limits, resend throttling, Google/Facebook redirect URIs, PKCE, and provider email-verification semantics. The client resend countdown alone is not a security rate limit.
3. Admin/SuperAdmin TOTP enrollment, challenge, and safe recovery UI are not implemented. Database operations reject requests lacking AAL2, but that does not enroll or challenge users.
4. The username Edge Function needs a deployed Deno/Supabase runtime, secret configuration, exact allowed-origin configuration, and approved rate-limit values. Its RPC currently fails closed when rate-limit configuration is empty.
5. Before deployment, reconcile MAIN's actual schema and migration history, including the reported empty migration ledger, migration 007's separately applied status, and duplicate historical `002` files. Review candidate preflight output, backup/restore or forward-recovery plans, preservation of existing ownership/review/profile/itinerary data, and PostgreSQL 17.11 compatibility.
6. Keep both Task 100 and Task 100B candidates outside normal migration discovery until a separate sequencing and deployment authorization exists. Do not apply migrations 008–010 blindly to MAIN.
7. Do not publish or verify existing records automatically. No live data, Supabase endpoint, account, OAuth provider, email service, or production migration was accessed or changed.

No new business-policy question was introduced. The remaining blockers are implementation, provider configuration, deployed-schema evidence, and separate deployment authorization—not unsettled SEC-D01..D11 owner policy.

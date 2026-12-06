# Task 99 — MAIN Evidence Reconciliation and Security Implementation Readiness

**Project:** SAMAL NAV
**Date:** 6 December 2026 (Asia/Manila)
**Status:** Owner-supplied production evidence reconciled with a read-only local source/migration audit.
**Deployment authorization:** Not granted.

## Executive result

The owner reports all planned Task 98 Q0–Q11 queries were run against MAIN. This completes the planned query collection, but not production data qualification, security validation, or deployment readiness. The results remain owner-supplied; no remote project was accessed by the agent. The reported MAIN target is production `kmypkzusxxlyojkzrrtn`, PostgreSQL 17.11.

The evidence shows material security blockers: `anon` and `authenticated` have effective write privileges on `profiles.role` and tourist preference-confirmation columns; broad table privileges are reported for all three API roles on core tables; a profile SELECT policy and own-profile writes exist; and owner updates on establishments require verification-field protection review. The checked-in migrations contain matching risk patterns, including role values sourced from user metadata and self-update policies. These findings are serious but do not establish that a particular unauthorized API request succeeded. Exact deployed function definitions, complete policy predicates, function owners/settings, and a non-production negative-access run are still needed.

No application code, migration, database, or existing Task 98 document was modified. This report and the small owner-run follow-up query pack are the only Task 99 files added.

## 1. Evidence reconciliation

| Task 98 query group | Owner reports completed | Reconciled result | Readiness meaning |
|---|---:|---|---|
| Q0 — environment | Yes | Production MAIN, project `kmypkzusxxlyojkzrrtn`, `main`, `ap-northeast-1`, PostgreSQL 17.11, database `postgres`, schema `public`. | Owner supplied; not independently connected or verified by agent. |
| Q1–Q2 — schema, constraints, triggers, RLS | Yes | 42 constraints validated; RLS enabled but not forced on relevant tables; `establishments.owner_id` unique conflicts with AP-24; permissive destination SELECT policy composition may bypass intended active/verified restrictions; no role-protection or review-aggregation trigger was returned; establishment owner update and review update policies need exact review. | Schema/security issues remain; policy OR behavior is a risk to resolve from exact definitions. |
| Q3 — categories | Yes | Nine categories exist: Beach, Forest, Hotel, Island, Mountain, Nature Park, Other, Resort, Waterfall. | No category/activity crosswalk is approved or inferred. |
| Q4 — destinations/activities | Yes | 31 destinations (7 with category UUIDs, 24 without; 0 invalid references); 20 active activities across six observed codes; all activity destination/establishment references valid; publication evidence absent. | Referential integrity does not establish semantic mapping, publication, suitability, or complete client retrieval. |
| Q5 — establishments | Yes | 8 verified establishments; no accreditation, active, or publication evidence; each of 8 owners has one establishment; 7 destinations linked, 24 unlinked. | Verification alone is not public-directory eligibility. The unique owner constraint conflicts with AP-24. |
| Q6 — rating | Yes | 14 reviews across 7 destinations; stored ratings for those 7 are zero while review averages are 4.0–5.0. The other 24 have stored values 4.1–4.8 and no associated review rows. Source, verification, and freshness fields are absent. | Do not overwrite or label values fabricated. No rating source or aggregate is approved by this discrepancy. |
| Q7 — budget | Yes | 51 price values; 4 destination and 3 activity values are zero. Currency, basis, mandatory status, completeness, source, verification, and freshness are absent. | Zero is not evidence of free; cost compatibility is not production-qualified. |
| Q8 — duration | Yes | 51 positive durations; destination 60–180 minutes and activity 15–720; provenance and retrieval evidence absent; both fields have 60-minute defaults. | Positive/default values are not verified estimates; route duration and day allocation remain separate gaps. |
| Q9 — preferences | Yes | Seven rows, six empty arrays, one legacy array with two non-UUID values; all confirmations false; confirmation fields exist; no UUID matches. | Preserve legacy values as-is. No selected categories currently qualify as canonical UUID preference evidence. |
| Q10 — security/privileges | Yes | Broad effective table privileges on core tables for `anon`, `authenticated`, and `service_role`; `anon` and `authenticated` can insert/update `profiles.role` and confirmation fields. Targeted RPC/helper query returned no rows. | Direct privilege and missing-function blockers; ACLs alone do not prove row authorization or exploitability. |
| Q11 — migration history | Yes | `schema_migrations(version text, statements array, name text)` exists. Filtered versions 002/007/008/009/010 returned no rows; this is not a full-ledger result. Migration 007 objects exist despite missing marker. | Direct deployment history and duplicate local `002` names must be reconciled; do not replay 007 or repair history in this task. |

**Completion distinction:** all 12 planned query groups (Q0 through Q11) are reported run. The Q11 filtered query did not establish a complete migration history, and several query results explicitly leave semantics, application access, or policy effectiveness unresolved.

## 2. Focused source and migration audit

These findings describe checked-in source. Migration files are not proof that their objects are deployed. Owner-supplied MAIN results are identified separately above.

### Registration and role assignment

- Registration currently sends the literal tourist role in auth metadata in [register_page.dart](../lib/screens/auth_screens/register_page.dart#L80) and then calls a client-side profile upsert in [role_service.dart](../lib/services/role_service.dart#L51). That protects the normal UI path only.
- Historical local migrations `001_add_role_to_profiles.sql` lines 14–34 and `002_rbac_dashboard_tables.sql` lines 177–207 create the auth-user trigger by copying `NEW.raw_user_meta_data->>'role'` into `profiles.role`. Sign-up metadata is user-controlled input; a trusted role must instead come from a server-controlled default or separately authorized role assignment. Whether this exact trigger definition is deployed is not verified.
- `RoleService.fetchCurrentUserRole()` reads `profiles.role`, then falls back to auth user metadata on absence/error, and finally defaults to tourist ([role_service.dart](../lib/services/role_service.dart#L23)). This is client navigation state, not authorization. Backend RLS/RPC decisions must derive role from trusted persisted data, never trust the fallback as a security boundary.
- Super-admin role management directly updates `profiles.role` and writes an audit event in [super_admin_service.dart](../lib/services/super_admin_service.dart#L35). The screen presents all four roles in [super_admin_dashboard.dart](../lib/screens/admin_screens/super_admin_dashboard.dart#L495). Preserve this legitimate workflow with a narrow server-authorized operation and audit trail; do not leave ordinary profile writes able to set the field.
- The local `profiles_update` policy in `002_rbac_dashboard_tables.sql` lines 228–234 and the replacement in `002_fix_current_user_role.sql` lines 35–41 permit a user to target their own row and have no role-column restriction in the policy. The owner reports own-profile writes and effective `role` writes on MAIN. A successful privilege escalation has not been demonstrated.

### Profile editing and data exposure

- Tourist profile editing writes only id, display name, username, phone, and email through an upsert in [profile_page.dart](../lib/screens/tourist_screens/profile_page.dart#L175). It also selects `*` at lines 97–103 and separately updates the email-MFA field at lines 282–290; `*` should be narrowed if sensitive fields are removed from broad SELECT grants.
- Planning preferences use `tourist_details`; migration 008 has an explicit column grant list for ordinary writes and separately protects confirmation columns ([008_secure_tourist_preference_confirmation.sql](../supabase/migrations/008_secure_tourist_preference_confirmation.sql#L117)). This migration is a local draft, not MAIN proof.
- The owner reports public profile SELECT and all API roles with effective SELECT on `profiles`. Combined with the local broad authenticated `profiles_select USING (true)` policy (`002_rbac_dashboard_tables.sql` lines 223–226), this creates a privacy exposure concern. Exact deployed policy predicates and per-column SELECT rights need the follow-up evidence; do not infer what fields an API caller successfully retrieved.
- No establishment-owner profile-edit API was found in the inspected Flutter service: [establishment_service.dart](../lib/services/establishment_service.dart#L12) reads the owner’s establishment and handles operational reservations, payments, and review reads, but does not expose an establishment profile update. Its `maybeSingle()` read also assumes at most one row per owner, which conflicts with AP-24 if one owner later manages multiple establishments. This absence is not a reason to preserve blanket owner UPDATE over governed verification fields.

### Administrator verification and establishment fields

- `AdministratorService` approves location-submitted records by updating `location_verifications` and inserting a verified **destination** ([administrator_service.dart](../lib/services/administrator_service.dart#L42)); it does not provide a corresponding establishment accreditation/publication contract.
- Local establishment UPDATE policy in `002_rbac_dashboard_tables.sql` lines 248–250 and `002_fix_current_user_role.sql` lines 51–53 allows the row owner (and certain administrators) to update matching establishment rows. The owner reports effective table UPDATE for authenticated and `is_verified=true` on all eight records. Unless deployed column privileges or triggers prevent it, the combination is a high-risk path for users to change Tourism Office-controlled fields. Exact per-column ACLs, trigger/function definitions, and policy text are included in the follow-up pack. Exploitability remains untested.
- AP-24 one-owner-to-many-establishments conflicts with deployed `UNIQUE(owner_id)`. This is a separate data-contract/schema decision; remove or replace the constraint only after dependency and row-impact review and explicit database-owner approval.

### Reviews

- The inspected app service reads reviews and computes an establishment average but has no review-edit operation in [establishment_service.dart](../lib/services/establishment_service.dart#L125). Local schema migration `004_full_schema_from_spec.sql` lines 404–409 defines public read and tourist insert policies but no review update policy; older migration history differs for `establishment_reviews`.
- MAIN owner results report broad UPDATE privileges and legacy review UPDATE policies. The exact target relation, predicates, columns, triggers, and role scope need Q12/Q13 and policy evidence from Task 98 Q2C. Do not claim users have successfully changed reviews. The smallest safe default for Task 100 is to remove client UPDATE only if no documented editing/moderation workflow requires it; if a workflow is required, retain a narrowly scoped author edit/moderator path with immutable identity, destination, and moderation fields as decided by the data owner.

### Role resolution and security-definer routines

- Local `current_user_role()` in `002_fix_current_user_role.sql` lines 6–17 is `SECURITY DEFINER` with `search_path=public`, and reads `profiles.role` for `auth.uid()`. Owner and effective EXECUTE rights are not established by the file. The Task 98 Q10D function list did not include this function, so it cannot verify its deployment or ACL.
- Local signup handler copies metadata role as above. Local migration 008 defines `confirm_no_category_preferences()` as security-definer with an empty search path, and migration 009 defines owner-scoped draft RPCs with `search_path=pg_catalog`; migration 010’s private role-check helper also sets `search_path=pg_catalog`. These are safer patterns in local drafts, but function owner, effective grants, deployed definitions, and caller identity must still be checked on the target before any deployment.
- The owner reports no rows for the five Task 98 Q10D target functions. This is consistent with absent `itinerary_drafts` and tourism-circuit tables, but the owner’s Q10D did not inspect `current_user_role`, signup triggers, or every trigger routine. Do not deploy client code depending on migration 009/010 RPCs until the target objects exist and pass security checks.

### Preference-confirmation boundary

- The owner reports both `anon` and `authenticated` can INSERT/UPDATE `preferences_confirmed` and `preferences_confirmed_at`; all current rows are false, which does not remove the ability to write future confirmation values.
- Migration 007’s trigger stamps confirmation when the flag is true but does not itself establish that the user made a valid explicit confirmation ([007_add_tourist_preference_confirmation.sql](../supabase/migrations/007_add_tourist_preference_confirmation.sql#L36)). Migration 008’s local draft revokes client writes to these fields, grants ordinary profile columns, uses an authenticated no-category RPC, and validates effective privileges ([008_secure_tourist_preference_confirmation.sql](../supabase/migrations/008_secure_tourist_preference_confirmation.sql#L117), [lines 269–336](../supabase/migrations/008_secure_tourist_preference_confirmation.sql#L269)). It also resets prior confirmation values at lines 254–264. Do not run it on MAIN without compatibility review, backup/restore, affected-row analysis, and explicit data-impact approval.
- Local 008 was previously validated only against a disposable fixture. That test does not establish PG 17.11 behavior, current MAIN ACLs, role ownership, existing policy composition, or data effect. Re-run on a PG 17.11 disposable fixture for Task 100 before considering deployment.

### Draft and circuit migrations

- Task 98 owner evidence says `itinerary_drafts`, `tourism_circuits`, and `tourism_circuit_destinations` are absent and the corresponding Task 98 Q10D functions were not returned. The local migration 009 draft creates private drafts and narrow optimistic-version RPCs; migration 010 creates circuits and has a preflight that aborts while authenticated users can write `profiles.role` ([010_tourism_circuit_catalog.sql](../supabase/migrations/010_tourism_circuit_catalog.sql#L8)). The owner reports this preflight is currently unsatisfied.
- Neither migration is shown deployed in the filtered Q11 result. Do not run either, change migration history, or infer application persistence from local source. Task 100 should treat 009/010 deployment as separate gates; first resolve role-write authorization and verify the target baseline.

## 3. Confirmed blockers and readiness

| Blocker | Evidence and confidence | What remains before a claim of exploitability/readiness |
|---|---|---|
| Client-writable `profiles.role` | Owner reports effective anon/auth INSERT and UPDATE on the column; own-profile update policy exists; local registration handler trusts auth metadata role. **High-confidence dangerous configuration; exact deployed end-to-end behavior not tested.** | Deployed function/policy/column ACL detail, owner identity, and isolated non-production attempts proving denial for anon, tourist, and ordinary authenticated users while super-admin role assignment still works. |
| Profile PII exposure | Owner reports public SELECT policy and broad table SELECT privileges, while local policy is `USING (true)` and client loads `profiles.*`. **High-confidence exposure risk; accessed fields not independently verified.** | Exact policy/column ACL and explicit app-field inventory; non-production API reads under each role. |
| Establishment verification-field protection | Owner reports authenticated table UPDATE, owner-update policy needing review, and all eight verified; local owner UPDATE policy is row-wide. **Strong risk; exact field-level gates unverified.** | Per-column effective grants and trigger/policy definitions; verify owner can still edit legitimate fields but cannot change verification/accreditation/publication. |
| Review UPDATE permissions | Owner reports broad table UPDATE and legacy policies; local target differs across migrations (`reviews` vs `establishment_reviews`). **Confirmed review-policy gap; precise editable scope unresolved.** | Identify live relation, predicates, protected fields, and any product-required edit/moderation workflow. |
| Client-writable preference confirmation | Owner reports anon/auth effective INSERT/UPDATE on both confirmation columns; no confirmed profiles currently. **High-confidence bypass of the intended confirmation boundary.** | Verify 008 preconditions/ownership/ACLs and app write payloads; local PG 17 rehearsal; approve the reset’s affected-row/data effect; test ordinary profile updates and explicit no-preference confirmation. |
| Migration 010 preflight failure | Owner reports authenticated can write `profiles.role`; migration 010 explicitly fails on that condition. **Confirmed preflight blocker.** | Harden role writes and recheck effective grants before a future circuit migration review. |
| Draft/circuit persistence absent | Owner reports target relations/RPCs absent and no matching migration markers in the filtered ledger. **High confidence these features are not deployed; the complete ledger remains unknown.** | Full ledger and object definitions; separate review/authorization for 009/010, app JWT behavior, backup/rollback. |
| Migration ledger discrepancy | 007 objects exist, but filtered Q11B has no 007 row; duplicate local `002` migration names remain. **Confirmed reconciliation risk.** | Full ledger, direct deployment record, object ownership/definition comparison; no repair by coding agent. |
| AP-24 owner cardinality | Deployed `UNIQUE(owner_id)` conflicts with approved one-to-many policy. **Confirmed schema-policy conflict.** | Identify dependent records/queries and get database-owner authorization for a data-safe additive correction. |
| Public destination policy composition | Owner reports permissive SELECT policies may OR around intended active/verified rules. **Potential public eligibility bypass.** | Exact deployed `pg_policy` expressions, role scope, and a non-production row-access test for inactive/unverified destinations. |

### Status separation

- **Q0–Q11 query execution:** owner reports complete.
- **Production evidence reconciliation:** complete at the summary level; underlying outputs were not independently inspected or queried by the agent.
- **Production data qualification:** incomplete; mappings, publication, rating, cost, and duration semantics remain unresolved.
- **Security readiness:** blocked by the findings above.
- **Migration/deployment readiness:** blocked; no deployment authorization.
- **Production CARS:** remains disabled and unauthorized.

## 4. Minimum additional owner-run MAIN evidence

Task 98 already collected environment, relation/column metadata, constraints, triggers, RLS policies, broad table ACLs, role memberships, selected column ACLs, and a filtered migration query. Avoid rerunning Q0–Q11. The additional pack is [004_task99_security_followup.sql](../supabase/non_production/evidence/004_task99_security_followup.sql) and contains only three SELECT queries:

1. **Q12 function definitions:** owner, language, `SECURITY DEFINER`, `search_path` settings, ACL, effective execute grants, body, and trigger-linked routines for profiles, preferences, establishments, reviews, drafts/circuits, and auth signup. This closes the Task 98 Q10D omission of `current_user_role()` and trigger definitions.
2. **Q13 effective column ACLs:** every deployed column in `profiles`, `tourist_details`, `establishments`, and `reviews`, with table owner and RLS enabled/forced state, tested for anon/authenticated/service_role effective SELECT/INSERT/UPDATE/REFERENCES. Effective checks include table-level grants. This fills the establishment/review/app-profile column gaps left by Q10C.
3. **Q14 complete migration ledger:** all version/name rows from the confirmed history relation. This is necessary because Q11B only filtered five versions and cannot establish completeness.

Have the owner keep function source outputs within the authorized project team and redact any secrets if present. Catalog evidence cannot establish actual API/JWT behavior or successful exploitation. Obtain explicit authorization before any non-production write/negative-access test; no such test belongs in MAIN.

## 5. Smallest safe Task 100 implementation scope

Task 100 should be a narrowly scoped security correction, not a broad schema replay. Its first deliverable should be a reviewed, additive security migration and focused application adapters/tests, guarded by all of the following:

1. **Role authority:** server-created profiles always receive `tourist`; remove role assignment from user metadata authority. Revoke effective role writes from `anon`/ordinary `authenticated`. Preserve role management through a narrow, audited server-side operation authorized from trusted persisted role state. Update the super-admin screen/service to use that operation; UI guards remain convenience only.
2. **Profile confidentiality:** replace broad profile `SELECT *`/`USING(true)` with explicit least-privilege access. Keep the fields required by existing owner, reservation, audit, login, and super-admin workflows, but expose personal fields only where needed. Convert application selects to explicit projections or a safe view as necessary. Preserve tourist editing of approved non-role fields.
3. **Governed establishment fields:** preserve owner editing only for approved business fields; make `is_verified` and future accreditation/publication decisions Tourism Office-controlled. Since table-level UPDATE grants imply effective update on every column, fix table grants/policies as a unit; a column-level revoke alone cannot counter a table-level UPDATE grant. Preserve administrator verification workflows through a narrow authorized operation if they remain required.
4. **Review integrity:** identify the live review relation and decide whether author edits/moderation are required. Remove blanket API UPDATE if not required; otherwise restrict updates by author/moderator and immutable fields, with audit history as approved.
5. **Preference confirmation:** apply a PG 17.11-tested equivalent of migration 008 only after validating current RLS, role inheritance, object ownership, app update columns, and the reset impact. Ordinary profile edits must keep confirmation fields protected; explicit confirmation remains a dedicated authenticated path. Do not reset live values without explicit database-owner approval and reviewed affected-row counts.
6. **Migration 009/010 gates:** do not combine their deployment with this security correction. Reassess each after the role fix and full history reconciliation. Migration 010 must pass its role-write preflight; 009/010 additionally need target baseline, function ownership/ACL review, RLS/API tests, and separate authorization.

**Do not use a column-level revoke while a table-level grant remains.** The owner’s Q10B reports table-level privileges across core tables, so Task 100 must reason about effective grants, role inheritance, RLS, and function paths together.

## 6. Task 100 implementation and deployment sequence

1. Receive Q12–Q14 outputs and reconcile direct deployment history. Confirm no other client/server workflow depends on role, sensitive profile fields, establishment edits, or review edits.
2. Obtain explicit owner decisions on role assignment authority, profile fields visible to each role, establishment verification authority, review edit/moderation needs, confirmation reset scope, and any needed AP-24 constraint correction. Obtain database-owner authorization for schema changes and separate approval for data effects.
3. Create a new additive migration only after approved contract closure. Never rerun migration 007, rename files, repair history, or replay all migrations. Document the verified current baseline and test the exact proposed migration against a disposable PostgreSQL **17.11** database reconstructed from owner-approved schema evidence. Use an isolated fixture; no MAIN credentials or remote project.
4. Add focused migration security tests: role escalation denied for anon/tourist; authorized role change works and is audited; profile PII limited as approved; establishment owner can update allowed business data but cannot set verification fields; review update matches approved author/moderator rules; confirmation fields protected while normal preference edits and explicit confirmation still work; migration 010 preflight fails before hardening and passes only after effective role-write denial. Test RLS under actual `anon` and `authenticated` roles with representative `auth.uid()` claims.
5. Update only app paths necessary to preserve legitimate workflows: registration, `RoleService`, profile projection, super-admin role assignment, establishment owner editing if approved, and review editing/moderation if approved. Run relevant Flutter tests/analyzer after a separately scoped implementation task.
6. Before a non-production apply, require a restorable backup, verified PostgreSQL 17 compatibility, owner-reviewed target schema diff, RLS/ACL review, expected affected-row count, migration execution plan, and rollback/restore plan. Apply only under explicit non-production authorization, then verify each role with JWT-backed integration tests and inspect exact effective privileges.
7. Production deployment needs a separate production authorization, maintenance/monitoring window, verified backup/restore, reviewed data-impact report, exact migration checksum and expected postconditions, and owner-operated post-deployment checks. Stop on any target-schema or migration-history mismatch. Never use `db push` as a substitute for this reviewed sequence.

## 7. Decisions still requiring explicit approval

- Trusted mechanism and authority for granting/changing administrator and super-administrator roles, including whether a specific super-admin user may assign all four roles.
- Which profile fields are public, authenticated-only, owner-visible, administrator-visible, or self-only; whether a safe profile view is acceptable.
- Which establishment fields owners may edit and who controls verification/accreditation/publication state.
- Whether reviews can be edited after submission, by whom, which fields are immutable, and how moderation/audit history is represented.
- Whether applying the confirmation-security fix may reset any existing true/timestamp values; Task 99 reports zero currently confirmed, but verify again at deployment and do not treat the query as a standing data authorization.
- Whether AP-24 one-to-many requires changing the deployed unique constraint, after impact analysis.
- Migration ledger/direct-deployment reconciliation and separate authorization for each additive migration.
- Whether/when Task 95 migrations 009 and 010 can be deployed after security blockers are closed.

No category mappings, publication/accreditation criteria, rating source, price interpretation, visit-duration verification rule, or CARS activation decision is made here.

## 8. Validation and closeout

- **Owner evidence:** reconciled as supplied; no independent remote verification.
- **Local source/migration audit:** performed read-only. Migration files and source establish design risks, not deployed objects.
- **Task 99 query pack:** static SELECT-only owner follow-up; not executed on MAIN.
- **Tests/build/analyzer:** not run; no application or migration SQL changes were made.
- **Remote/database actions:** none. No Supabase connection, live query, DML, migration, or deployment was performed.
- **Git status/preservation:** pre-existing Task 94–98 modifications and untracked files were preserved; no staging, commit, reset, clean, stash, revert, or `.mvn/` recreation.
- **`git diff --check`:** passed (exit code 0); trailing-whitespace scan of the two new files also passed.

**Final status:** Q0–Q11 collection is complete per owner. Production data qualification, deployed security confirmation, migration-history reconciliation, non-production behavioral tests, and deployment remain pending. No implementation or deployment authorization is granted.

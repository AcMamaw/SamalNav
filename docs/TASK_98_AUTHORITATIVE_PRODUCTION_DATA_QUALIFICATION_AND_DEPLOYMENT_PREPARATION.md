# Task 98 — Authoritative Production Data Qualification and Deployment Preparation

**Project:** SAMAL NAV  
**Date:** 3 December 2026 (Asia/Manila)  
**Status:** Read-only MAIN query pack and implementation/deployment preparation. No deployed database was accessed.  
**Deployment authorization:** Not granted.

## Executive outcome

The repository now contains an ordered, SELECT-only MAIN verification pack at [`003_task98_main_read_only_verification.sql`](../supabase/non_production/evidence/003_task98_main_read_only_verification.sql). The owner can run those statements manually after confirming the MAIN project banner. The pack is not a migration and must not be run with a migration tool.

Historical owner-supplied MAIN results from Task 83 are useful leads, but they are not current independent verification. Checked-in backup schema/data are local snapshot evidence only. No live CARS source should be activated until the query results, app-path visibility, and current evidence-maintenance rules are reviewed.

No application code was changed: Task 97 already supplied the safe local profile/weather adapters and six-criterion assembly boundary. The remaining production adapters depend on deployed data and technical decisions that are not present in the repository. Migration 008 was tested unchanged on a fresh temporary PostgreSQL 18.7 loopback-only cluster; the security fixture completed successfully with exit code 0.

## 1. Evidence boundary and reusable decisions

### Evidence classes

| Evidence | What it establishes | What it does not establish |
|---|---|---|
| Task 83 MAIN results | Historical query output supplied by the owner: nine category names; 31 destinations, 7 with category IDs; 20 active activities across 7 destinations; `tourist_details` had 7 rows, including one non-UUID preference array; no confirmation fields were reported. | Current deployed values, live app-role visibility, complete paginated activity retrieval, publication approval, or a category mapping. |
| `supabase/backup/schema.sql` and `data.sql` | Checked-in historical/local shape: categories have UUID/name; destinations have `category_id`; activities use constrained text `category`, destination and optional establishment IDs, `is_active`, `price DEFAULT 0`, `duration_minutes DEFAULT 60`; destination rating/fee/stay fields also have defaults. | Current MAIN schema, verified prices/ratings/durations, published lifecycle, or service availability. |
| Migrations 007–010 | Intended local schema/security behavior and explicit prerequisites. | That any particular migration is applied in MAIN or that MAIN is compatible. |
| Task 97 local PostgreSQL test | The migration 010 policy fix and local security test work against the task fixture. | Deployed RLS, grants, PostgreSQL version, migration history, or app-path behavior. |

The Task 83 activity-code constraint permits `water_sport`, `land_adventure`, `relaxation`, `cultural`, `dining`, `entertainment`, `nature`, and `general`. Its historical MAIN query reported six observed values (`cultural`, `dining`, `entertainment`, `land_adventure`, `nature`, `water_sport`). Neither set supplies an approved UUID-to-code crosswalk. Task 83 explicitly left activity publication criteria and complete app retrieval unresolved.

Retain Task 65's project-owner operational decisions: six criteria, `[0,1]` scores, the approved operational weights, specified criterion formulas, no imputation/redistribution, and eligibility separate from ranking. These are not adviser/researcher academic validation. No formula or weight is reopened here. AP-24 continues to require one owner may manage multiple establishments; owner-supplied older schema evidence reported a unique `establishments.owner_id`, which conflicts with AP-24 and must be rechecked. Task 26 selected verification and publication as independent concepts, but exact lifecycle values remain unresolved.

## 2. MAIN read-only query pack

The executable SQL file is [`supabase/non_production/evidence/003_task98_main_read_only_verification.sql`](../supabase/non_production/evidence/003_task98_main_read_only_verification.sql). It contains only SELECT statements, read-only CTEs, and catalog inspection. It makes no DML/DDL/RPC calls and returns no tourist preference values, profile IDs, owner IDs, contact details, reviewer identities, or accreditation documents.

Execution order:

1. Confirm the SQL Editor project banner is the intended MAIN project and use an authorized read-only session. Q0 cannot establish the project reference.
2. Run Q0–Q2 first: server context, candidate columns/defaults, constraints, triggers, and RLS policies.
3. Run Q3–Q9 only when the exact relation and columns are present. The comments before each query state prerequisites. Skip absent or incompatible relations rather than guessing their names or adapting fields from memory.
4. Run Q10–Q11 for role/security and migration-history catalog evidence. Catalog access is not an application JWT/RLS test. Separately record a non-mutating app-path read and pagination verification using an authorized application session; do not paste credentials or tokens.
5. Record result counts and missing-field states only. Do not paste individual tourist data or private owner information into the report.

| Query group | Purpose |
|---|---|
| Q0–Q2 | PostgreSQL/session context; candidate relation metadata; constraints/FKs/uniqueness; triggers; RLS policies. |
| Q3–Q4 | Category IDs/names; destination-category integrity; observed activity category codes and lifecycle values; activity links to destinations/establishments. |
| Q5 | Establishment verification/accreditation/activity/publication state counts, destination association, and owner cardinality summary with no owner IDs. |
| Q6 | Destination rating fields and destination-level review count/average only; no reviewer identity or review text. |
| Q7–Q8 | Destination/activity cost and visit-duration values plus any existing provenance fields; record identifiers only, no owner details. |
| Q9 | Aggregate preference-array and confirmation states, plus category UUID compatibility counts; no raw preferences/profile identifiers. |
| Q10 | Relevant PostgreSQL roles/membership, table and column privileges, function signatures/execute rights, RLS metadata. |
| Q11 | Discover migration-history metadata; the optional version query is commented and may be used only after its relation/columns are verified. |

An empty catalog result can mean absence, insufficient catalog visibility, or a filter mismatch. Record query errors and skipped prerequisites; do not turn either into proof of absence. MAIN query results are not to be executed by the coding agent.

## 3. Production data qualification

### Categories and activities

The local backup supports UUID destination categories and text activity category codes, but not an activity-category UUID FK, publication field, or governed crosswalk. Historical Task 83 MAIN output also found no activity `category_id` FK and did not establish publication. `is_active = true` is operational activity state, not Tourism Office publication approval.

The Task 97 `CarsProfilePreferenceEvidenceAdapter` preserves profile confirmation state and delegates matching to the existing matcher. The controlled/versioned crosswalk remains injectable and empty; no label similarity is used. A complete active-and-published activity retrieval source, pagination/completeness proof, and owner-reviewed mapping are required before a no-match can be treated as a scoreable result.

### Establishment eligibility and publication

The local backup has `establishments.is_verified`, but no separate accreditation or publication fields; it also lacks an establishment active field. Destinations have `is_active`, `is_verified`, and legacy `status`, but no distinct publication lifecycle in the backup. Activities have `is_active`, but no publication lifecycle. Historical Task 83 found all 20 activities active; that does not qualify them as published.

The local public directory model correctly keeps verification, accreditation, active state, publication, and associated-destination states separate and defaults missing states to `unknown`. The repository fails closed rather than treating verification as accreditation or publication.

Minimum contract (additive changes only after query results and owner review):

- **Establishment owner-managed fields:** stable ID, owner FK, public listing data, optional destination association. AP-24 is one-to-many; no unique owner constraint and no singleton assumptions. Owners must not set Tourism Office approval/accreditation/publication state.
- **Tourism Office-controlled fields:** verification decision/state and audit actor/time; separate accreditation evidence state/reference and effective/expiry dates if accreditation is an eligibility requirement; separate publication state and audit actor/time. Do not expose accreditation documents publicly. Do not equate `is_verified` with accredited or published.
- **Activity:** destination FK required for assessment; establishment FK where applicable; active/inactive operations state; separate governed publication lifecycle/decision metadata. A complete page/retrieval result must demonstrate published+active filtering and pagination.
- **Destination eligibility:** a governed public/eligible publication state, independent verification/accreditation states, and owner-approved accepted values for the current CARS hard predicates (record exists, approval, accreditation when required, and required suitability codes). A zero score never creates ineligibility.

Reuse a deployed field only if the query results establish its meaning, authority, allowed values, and write controls. Exact state vocabularies and any necessary relations/columns remain a schema-owner decision. Do not draft or apply a speculative migration in this task.

### Public rating, budget, and visit duration

| Data | Existing local representation | Qualification result |
|---|---|---|
| Public rating | Destination `rating`/`rating_average` defaults to 0; reviews have stars constrained 1–5. No verified aggregation function, source metadata, retrieval/freshness timestamp, or zero-vs-default evidence is present in the backup. | No existing value qualifies as a production CARS rating without a configured single source, verifiable 0–5 scale, source-confirmed zero semantics, and retrieval/freshness metadata. Do not derive an average directly from individual reviews without the separately approved moderation/aggregation contract. |
| Mandatory visit cost | Destination `entrance_fee` and activity `price` default to 0; local fields lack verified-free status, currency/basis, mandatory/optional scope, source, and freshness. No package-cost source is established. | No existing zero can be called free and no fee can be treated as complete verified mandatory cost. Task 65's PHP/per-person formula is approved operationally, but the corresponding budget input and complete itemized cost evidence are absent. |
| Visit duration | `average_stay_minutes` and `duration_minutes` default to 60; local data has no source/verification timestamp contract. | A stored/default 60 is not verified duration. Require a maintained duration value, unit, source/authority, verification state and timestamp; intended-day available-time evidence remains explicit. |

### Preference confirmation

Task 83 historically reported no deployed confirmation columns. Task 84/85–87 and migration 008 define the secure local contract: protected `preferences_confirmed`/`preferences_confirmed_at`, dedicated authenticated no-category RPC, category-change invalidation, ordinary-update preservation, and unconfirmed-by-default creation. Migration 007 is reported as previously applied, but current object presence and history still must be rechecked. Task 97's adapter only considers a preference confirmed when the persisted pair and category-array semantics are valid. A confirmed no-preference state is not the same as a null/empty array by itself. Selected-category confirmation additionally needs canonical UUIDs and category selection/confirmation support; those are not proven by the old one-value non-UUID array.

## 4. Owner-reviewable activity/category crosswalk

No current MAIN category UUID is embedded below: the Task 83 report gives category names but not the UUID rows, while the checked-in backup UUIDs are not deployed evidence. Populate `canonical_category_uuid`, `category_name`, and mapping evidence only after the owner reviews Q3 results. These entries are unresolved placeholders, not mappings or activation data.

| Canonical category UUID | Category name | Activity category code | Mapping justification | Source | Version | Effective date | Approval status |
|---|---|---|---|---|---|---|---|
| Pending Q3 | Pending Q3 | `water_sport` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `land_adventure` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `relaxation` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `cultural` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `dining` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `entertainment` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `nature` | Unresolved; no name similarity inference | Pending owner-reviewed source | Pending | Pending | Unresolved |
| Pending Q3 | Pending Q3 | `general` | Unresolved; historically not among the six observed MAIN codes | Pending owner-reviewed source | Pending | Pending | Unresolved |

Codes above are checked-in constraint values. They do not assert that a deployed record currently uses each code. The crosswalk needs an authorized reviewer, evidence-based justification for each relationship, a version and effective date, and a revocation path. Do not inject this placeholder table into production.

## 5. Remaining decisions for live CARS

Operational formulas and missing-evidence behavior below remain those approved in Task 65. Project operational approval is not academic validation; no adviser/researcher validation is recorded here.

| Unresolved requirement / approval question | Existing approved operational policy | Evidence available | Practical implementation once resolved | Effect / required change | Approval boundary |
|---|---|---|---|---|---|
| Canonical preference-category to activity-code crosswalk: which evidenced pairs are approved, by whom, and from what effective date? | Versioned controlled mapping; exact identifiers; distinct preference ratio; no-preference is 1.0; incomplete mapping is insufficient. | Category names/codes and old relationships only; no approved pairings. | Owner-reviewed, versioned crosswalk rows with effective/revoked dates. | Enables authoritative interest matching; app data/catalog path and owner review required. | Project owner/data steward; adviser validation for methodology claims. |
| Activity publication and completeness: what deployed predicate is authoritative, and can the app retrieve all qualifying rows/pages? | Only active **and published** complete destination activities qualify; incomplete retrieval is insufficient. | Historical `is_active` only; no publication predicate or app-path completeness. | Distinct Tourism Office publication state; verified destination links; app-role pagination/count test. | Changes schema/repository query only if no compatible field exists. | Tourism Office/data owner plus database owner. |
| Activity-specific weather requirements: who maintains conditions and effective dates for each activity? | Suitable=1, Caution=0.5, Unsuitable=0; average relevant published activities; no WRS reuse; missing requirement/coverage is insufficient. | Forecast provider exists; no authoritative activity-weather requirement catalog. | Governed per-activity requirement source plus destination/visit-date forecast binding. | Enables weather score without inventing requirements. | Tourism Office/content owner; adviser validation for research interpretation. |
| Public rating source: which single source is authoritative and can it prove observed zero, scale, retrieval and 90-day freshness? | One consistent source, verified `[0,5]`, rating/5, 90-day max age; default/unrated is unavailable. | Destination fields/defaults and review rows only; no verified aggregation/source contract. | One source and provenance path, or administrator-maintained verified aggregate with approved source. | Requires data source/metadata and possibly additive columns/view; do not aggregate reviews ad hoc. | Data owner/database owner; adviser for methodology validity. |
| Mandatory destination-cost evidence: which source/item rules establish complete mandatory PHP cost and verified-free status? | Per-person destination-visit budget; PHP; mandatory admission/activity/package items only; verified free requires explicit evidence; formula unchanged. | Legacy default-zero entrance/activity prices; no basis/currency/completeness provenance. | Verified item records with basis, currency, scope, mandatory flag, source, retrieval/freshness and package terms; explicit per-person budget input. | Needed to score budget; no existing zero counts as free. | Tourism Office/price data owner and database owner; adviser for research validity. |
| Verified visit-duration source: who approves the value and how are corrections dated? | Required minutes = one-way route + estimated visit duration; intended-day available minutes; no even multi-day division. | Default 60-minute destination/activity fields; no provenance. | Maintain source-verified visit duration with unit, authority, status and timestamp. | Enables time criterion; do not reuse an unverified default. | Tourism Office/data steward; adviser for methodology interpretation. |
| `DmaxKm`: where does the tourist provide a positive threshold, and how is it retained with units? | Tourist-supplied positive `DmaxKm`; road distance; `[0,1]` formula; zero affects rank only. | Provisional scorer accepts explicit configuration; no production input/configuration. | Add/identify explicit trip input and validate finite positive km; record with assessment provenance. | Input/UI and assessment assembly change; no default threshold. | Project owner/system designer. |
| OSRM route source, endpoint and supported modes: which maintained service and mode profile can production call? | OSRM is intended; no public demo endpoint presumed production-ready; no Haversine fallback. | Injectable OSRM adapter exists; no approved production endpoint or mode availability contract. | Owner-approved endpoint, supported-mode map, terms/quota/availability and request controls; retain route identity/provenance. | Enables distance/time evidence; no route service is called by Task 97 adapter. | Project owner/operations and service owner; separate deployment/security approval. |
| Route freshness: what freshness window and recomputation trigger are accepted for each origin/destination/mode? | Recompute after origin, destination or mode changes; stale/unknown evidence is unavailable. | Route model retains provenance/timestamps; no approved production freshness duration. | Explicit policy for maximum age, context/version, invalidation and retrial. | Prevents stale route scoring. | Project owner/operations; adviser if research assumptions depend on it. |
| Intended day and available-time allocation: how does a multi-day user supply usable minutes for each candidate's day? | Explicit intended day; do not divide total duration evenly or infer carryover. | Trip has duration/daily hours, but no universal per-destination intended-day allocation evidence. | Collect/retain a per-day availability and intended-day selection before time scoring. | Missing allocation stays insufficient; UI/provider input changes. | Project owner/product decision; adviser for methodology. |
| Destination hard-eligibility source/value contract: which verified deployed fields and exact values satisfy approval, required accreditation, active/publication and suitability predicates? | Eligibility is separate from score; explicit hard predicates only; zero scores remain rankable. | Local engine can accept injected eligibility; backup has only legacy status/verification/active values. | Map source-owned values to the existing predicate only after lifecycle ownership and state vocabulary are verified. | Required before candidates can be included/excluded safely; likely additive status contract. | Tourism Office/data owner and database owner. |

The operational weights and all six formulas are not pending owner decisions in this task. Academic sign-off remains a separate research process and must not be represented as already obtained.

## 6. Independently safe application work

No additional Dart change was justified. Reusable work from Task 97 is already present:

- Profile preference evidence adapter preserves confirmed/no-preference/selected states and does not invent mappings.
- Destination weather adapter binds forecast requests to a database destination and visit date without embedding scoring thresholds.
- Shared provider assembly preserves all six criterion identities, null unavailable scores, and rejects invalid score/status contracts.
- `UnavailableCarsRecommendationProvider` remains the production default.

The remaining source tasks stop at the deployed-data boundary: no authoritative crosswalk, publication source, weather requirement catalog, rating source, complete cost evidence, verified duration source, or production OSRM endpoint is available. No database query, API call, repository activation, or live recommendation was made.

## 7. Migration 008 isolated local validation

The unchanged `preference_confirmation_baseline.sql`, migration `008_secure_tourist_preference_confirmation.sql`, and `local_preference_confirmation_security.sql` were run sequentially against a **fresh disposable PostgreSQL 18.7** cluster bound only to `127.0.0.1` (port 55534). The script completed `ROLLBACK`; psql with `ON_ERROR_STOP=1` returned **exit code 0**.

The local test exercised protected confirmation-field privileges, authenticated no-category confirmation RPC behavior, rejection of unauthorized writes, category-change invalidation, unrelated-update preservation, and role/function restrictions. This validates the migration against the checked-in fixture only. It does not establish live schema compatibility or deployment approval. The temporary cluster was stopped; the fixture/data directory was not used as an application or remote database.

## 8. Deployment preparation — not an execution plan authorization

Do **not** replay all historical migrations or use `db push`. The repository contains two historical files both numbered `002`; migration history is unreconciled. Task 98 treats 007 as previously applied, but that status must be matched against deployed history and actual objects before any action.

1. Owner runs Q0–Q11 in MAIN after confirming the project and read-only role. Preserve complete sanitized outputs, query errors and skipped prerequisites; verify actual app-role access separately.
2. Compare those results with migrations 007–010 and the previously approved schema contract. Reconcile the duplicate `002` filenames and migration-history entries without editing history. Confirm 007's deployed fields/trigger/constraint and all 008/009/010 preconditions.
3. Before any deployment, take a database backup and verify a restore path; record target PostgreSQL version, extensions, existing object definitions, RLS/grants, and affected-row count for the 008 confirmation reset. Migration 008 resets legacy confirmation values; that data effect requires explicit owner approval even though its fixture test passes.
4. Obtain separate authorization for each migration. If 007 is not actually applied or schema differs, stop and prepare an additive, reviewed migration plan instead of replaying unrelated history. Review 009's draft/RLS/RPC dependencies and 010's Auth/profile/destination dependencies independently.
5. Apply approved migrations first to an authorized non-production environment, one at a time, with backup/restore and exact post-migration checks. Migration 010's preflight must confirm authenticated users cannot insert/update `profiles.role`; stop on failure. Verify constraints, triggers, role grants, RLS policies, RPC behavior, and application JWT visibility after each migration.
6. Reconcile results and obtain separate production deployment authorization. Only then schedule a controlled production change with backup, monitoring, rollback/restore decision, and post-deployment verification. Keep production repositories and live CARS disabled until data qualification, scoring inputs, security, pagination, and app-path tests pass and activation is separately authorized.
7. Any future evidence-schema change must be derived from Q results and owner-approved field semantics. Do not create speculative CARS migrations now.

Target PostgreSQL compatibility remains unknown until the owner runs Q0. Local PostgreSQL 18.7 tests are fixture validation, not evidence that MAIN runs 18.7 or is compatible.

## 9. Validation and owner next actions

- **Migration 008 local security test:** Passed, PostgreSQL 18.7, exit 0.
- **Task 98 Dart tests/analyzer/build:** Not run; no application code changed. Task 97's prior full suite is not substituted for a Task 98 code validation.
- **Task 98 SQL pack check:** Contains read-only SELECT/catalog statements only; no remote query was executed.
- **`git diff --check`:** Passed after the Task 98 artifacts were written (exit code 0). Git emitted only existing LF-to-CRLF working-copy notices for pre-existing modified files; no whitespace errors were reported.
- **Repository preservation:** `.mvn/` was absent at Task 98 start and was not recreated. Existing Task 94–97 working-tree changes were preserved.

### Owner actions

1. Review the SQL pack and manually run it in the confirmed MAIN SQL Editor using read-only access. Return sanitized query outputs, including skipped/error states, without personal or private owner data.
2. Have the Tourism Office/data steward review a crosswalk proposal only after the current category UUIDs and activity codes are available; do not fill mappings from labels alone.
3. Confirm source/authority and lifecycle ownership for activity publication, establishment accreditation/publication, rating, mandatory costs and visit duration.
4. Decide `DmaxKm` input experience, production OSRM endpoint/mode support and route freshness; specify explicit intended-day inputs for multi-day scoring.
5. Reconcile migration history, including duplicate `002` and actual 007 status, then review backup/restore and each migration's target compatibility.
6. Provide separate database-owner authorization before any schema/deployment work, and separate project-owner authorization before activating any production repository or live CARS provider. Adviser/researcher validation remains separate from both.

**Final status:** Query pack and local migration-008 validation are complete. MAIN data qualification, app-path verification, schema decisions, deployment, and production CARS activation remain pending owner action and separate authorization.

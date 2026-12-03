# Task 80 — Interest and Activity Match Owner Decision Readiness

## 1. Executive status

**Design decisions recorded; implementation remains blocked.** On 29 November 2026, the project owner approved the six design decisions in §3. These are project-owner-approved operational design decisions—not adviser-approved decisions, independent academic validation, verified deployed database facts, or completed application implementation.

The approved formula is `matchedDistinctPreferences / totalDistinctPreferences`. The audited scorer remains injected-rule-only, uses the legacy `[0,100]` contract, and is not connected to production CARS. The decisions do not establish that the deployed data sources or current application architecture can satisfy the required evidence contracts.

## 2. Existing repository evidence and decision boundary

- [Task 64, D64-03](./TASK_64_CARS_ADVISER_DECISION_RECORD.md) and [Task 65, §3.1](./TASK_65_CARS_APPROVED_IMPLEMENTATION_SPECIFICATION.md) supply the previously approved score behavior and evidence requirements. Task 81 records the owner’s additional implementation-direction decisions; neither record verifies deployed schema or data.
- [The matcher](../lib/algorithms/cars_interest_activity_matcher.dart) accepts an injected mapping. Mapping provenance is optional; the assessment retains matched identifiers and optional mapping/activity metadata, but not the complete preference set or denominator. Activity relationship completeness is caller-supplied and defaults to `true`.
- [The scorer](../lib/algorithms/cars_interest_activity_scorer.dart) uses an injected scoring rule, returns no score for `noPreferenceSelected`, and still validates rule output against `CarsIsolatedProvisionalScoreContract`.
- [TouristPlanningProfile](../lib/models/tourist_planning_profile.dart) represents `preferred_categories` as a nullable string list. [TouristPlanningProfileService](../lib/services/tourist_planning_profile_service.dart) reports preferences unconfirmed for fetched, created, and updated profiles because its current contract has no confirmation field.
- The checked-in [backup schema](../supabase/backup/schema.sql) represents `preferred_categories` as nullable `text[]`, has UUID `categories.id` linked to `destinations.category_id`, and stores `activities.category` as constrained text. The backup has no activity category-ID relationship or publication field. [Backup records](../supabase/backup/data.sql) are local historical evidence, not deployed facts, and do not provide a crosswalk.
- [DestinationRecord](../lib/models/destination_record.dart) stores a nullable category UUID separately from a display category string. No Dart activity model or activity retrieval service is present. Task 15 documents this boundary in [its evidence integration report](./TASK_15_CARS_INTEREST_ACTIVITY_EVIDENCE_INTEGRATION.md).
- The checked-in [migration 004](../supabase/migrations/004_full_schema_from_spec.sql) defines `tourist_profiles`, while the app service reads `tourist_details`; it provides neither a crosswalk nor confirmation state. [Task 19](./TASK_19_CARS_LIVE_DATABASE_EVIDENCE_RECONCILIATION.md) records that owner-run deployed-schema outputs were not supplied.
- The shared [CarsScoreContract](../lib/models/cars_models.dart) accepts finite `[0,1]` scores. Existing matcher/scorer tests use synthetic mappings and rules, not production taxonomy evidence.

## 3. Project-owner-approved design decisions

All six decisions below were approved by the project owner on **29 November 2026**. They do not constitute adviser approval, academic validation, deployed-database verification, or implementation authorization.

### A. Canonical identifiers — **Approved**

Use existing `categories.id` UUIDs as canonical preference identifiers. Activity category codes must be explicitly mapped to those UUIDs. Verify the deployed schema and actual preference records before implementation. Do not infer mappings from similar labels or names.

### B. Mapping governance — **Approved**

Initially use a version-controlled application crosswalk; do not introduce a database mapping table at this stage. Every mapping must be reviewed, versioned, and traceable. Unknown or unsupported mappings produce insufficient evidence. No mapping entries are approved or created by this document.

### C. Published activity completeness — **Approved**

Retrieve activities from the authoritative deployed activity source. Include only activities explicitly classified as active and published and associated with the destination being assessed. Require successful complete retrieval, including pagination. Failed, incomplete, or uncertain retrieval/publication status produces insufficient evidence. A verified complete result containing no relevant activities may support a genuine no-match. The backup schema’s `is_active` field alone does not establish publication.

### D. Confirmed no-preference — **Approved**

Introduce an explicit preference-confirmation state in the tourist planning profile. Evaluate confirmed preferences normally. Explicitly confirmed no-preference produces `1.0`; unconfirmed, missing, or unavailable profile state produces insufficient evidence. Null or empty preference arrays alone do not establish confirmation.

### E. Distinct preference denominator — **Approved**

Count all distinct confirmed selected preferences; duplicates count once. Unsupported or unmapped preferences produce insufficient evidence and must not be silently excluded. A complete supported no-match produces `0.0`. Confirmed no-preference remains a separate `1.0` case.

### F. Provenance and freshness — **Approved**

Preserve preference confirmation state and timestamp; mapping source, version, and effective date; activity source, destination relationship, and publication status; retrieval timestamp, completeness status, and pagination outcome; and assessment timestamp, numerator, denominator, and score. Mapping versions must remain traceable; revoked or invalidated mappings cannot support new assessments. Activity evidence must be retrieved successfully for assessment. Do not invent a fixed freshness duration without supporting evidence.

## 4. Remaining technical verification blockers

Implementation remains blocked until all of the following are verified:

1. Deployed canonical category and preference relationships, including the actual preference records and validity of `categories.id` as the deployed canonical source.
2. The deployed profile source and technical feasibility of adding and preserving explicit preference confirmation.
3. The authoritative activity source and its active/published lifecycle and destination relationship.
4. Complete retrieval and pagination behavior; partial or uncertain retrieval must be distinguishable from a complete empty result.
5. Availability of the required mapping, profile, activity, retrieval, completeness, and assessment provenance. No fixed freshness interval is authorized without supporting evidence.
6. Whether the existing application architecture can carry these contracts without unintended effects. The current matcher/scorer lacks mandatory mapping provenance, full preference denominator, confirmation state, and an activity retrieval adapter.

No live Supabase query or database operation was performed for Task 81. Repository backups, migration text, and prior reports are not proof of deployed facts.

## 5. Minimum safe implementation contract

After the blockers are cleared, the isolated assessment should:

1. Resolve the profile’s explicit confirmation state first. Score confirmed no-preference as `1.0`; treat unconfirmed, missing, or unavailable profile state as insufficient evidence.
2. Resolve every distinct confirmed preference using the approved UUID-based, version-controlled application crosswalk. Any unsupported or unmapped preference makes the assessment unavailable.
3. Retrieve all relevant active-and-published activities for the destination from the authoritative source. Require successful, complete, paginated retrieval and known publication status before declaring a no-match.
4. Preserve numerator, denominator, mapping version/effective date, source references, timestamps, publication and destination relationship, completeness/pagination outcomes, assessment time, and final score.
5. Apply the approved ratio only to complete, supported evidence. Keep a complete no-match at `0.0`, distinct from unavailable evidence; validate numeric results through `CarsScoreContract`. Do not impute or redistribute weights.

This contract records the approved direction; it does not assert that the current models or data can meet it.

## 6. Dependencies and implementation sequence

1. Verify deployed category/preference relationships and actual preference records.
2. Verify the deployed profile relation and implementable confirmation-state contract.
3. Verify the authoritative activity source, publication lifecycle, destination relationship, and pagination/completeness behavior.
4. Build the reviewed, version-controlled application crosswalk from verified source records; do not add a database mapping table or infer entries.
5. Update the isolated evidence/matcher contract to preserve confirmation, complete distinct numerator/denominator, mapping provenance/version/effective date, activity provenance/completeness, and assessment metadata.
6. Migrate the scorer to the approved ratio and `[0,1]` contract; test matched, partial, complete no-match, confirmed no-preference, duplicates, unsupported IDs, incomplete retrieval, revoked mappings, and provenance.
7. Keep production CARS integration inactive until separate authorization and all evidence gates pass.

## 7. Eventual scorer-migration acceptance criteria

- Every scored preference uses a verified canonical UUID and reviewed crosswalk version.
- The complete relevant active-and-published activity set and destination relationship are verified; retrieval/pagination failures cannot yield `noMatch`.
- Confirmed no-preference scores `1.0`; null/empty arrays without confirmation, unconfirmed profiles, and missing profiles do not.
- The denominator counts all distinct confirmed preferences; duplicates count once; unsupported preferences yield no score.
- A complete supported no-match scores `0.0`, distinct from unavailable evidence.
- Required confirmation, mapping, activity, completeness, retrieval, assessment, numerator, denominator, and score provenance is retained; revoked mappings cannot support new assessments.
- No fixed freshness duration is imposed without evidence. Numeric scores are finite and accepted by `CarsScoreContract`.
- No weight redistribution, eligibility changes, or production provider activation occurs under this scorer migration.

**Status:** Six project-owner design decisions are recorded. Technical verification and implementation prerequisites remain unsatisfied; the Interest and Activity Match scorer migration is not complete.

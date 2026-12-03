# Task 83 — Interest/Activity Deployed Evidence Verification

## Status and scope

This document prepares a read-only verification pack for the project-owner-approved Task 80 decisions. It does not report deployed findings. No Supabase connection or query was made, and no database objects were changed.

The checked-in backup schema, data, and migration are local repository evidence only. They do not prove the schema, records, policies, or behavior of any deployed Supabase project.

## Execution prerequisites

1. Independently confirm the Supabase project reference is the intended **non-production** project before opening a SQL session. The SQL below cannot establish which Supabase project is selected.
2. Use an authorized read-only session. Do not paste credentials, tokens, or personal records into this evidence report.
3. Run Q1 and Q2 first. Run later queries only when their stated table and column prerequisites are verified. If deployed names differ, substitute only names confirmed by metadata; skip queries whose prerequisites are absent.
4. Q5 and Q6 assume the selected profile column is `text[]`. If the deployed type differs, adapt the read-only aggregation or stop for review.
5. Q6 assumes `categories.id` is a PostgreSQL `uuid`. If it is not, do not cast or claim UUID matching.
6. Catalog results and SQL-editor reads may not reflect the application’s actual JWT/RLS behavior. Verify app-path access separately using the authorized non-production read path; do not use privileged access as proof of app-visible completeness.
7. Q1–Q11 contain only `SELECT` or `WITH ... SELECT` statements (14 executable statements total; Q10 contains three). Do not add migration, DDL, DML, role-switching, or other state-changing statements.

### Execution order

1. Run Q1 and Q2 first to discover deployed relations, columns, types, and constraints.
2. Run Q3–Q7 only when their stated category/profile/column prerequisites are confirmed. If the deployed names or types differ, adapt only after confirming them in metadata; otherwise record the query as skipped.
3. Run Q8–Q9 only after identifying the authoritative activity relation, category column, and destination relationship. Run Q10 for the relevant relations/roles; these catalog results do not replace app-path verification.
4. Run Q11 only after confirming its source and join columns. Its current `WHERE TRUE` is deliberately unfiltered. Replace it with an owner-confirmed predicate only when that predicate is supported by deployed lifecycle fields.
5. Record app-role access and pagination evidence separately from SQL-editor/catalog results.

## Proposed SQL verification script

```sql
-- Task 83: proposed read-only verification script.
-- Confirm the non-production project reference outside SQL before running.
-- Do not infer publication criteria or category mappings from these results.

-- Q1. Candidate schema and relevant columns.
SELECT
    table_schema,
    table_name,
    column_name,
    data_type,
    udt_name,
    is_nullable,
    column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND (
      table_name ~* '(categor|activit|tourist|profile)'
      OR column_name ~* '(preferred|confirm|publish|archiv|categor|destination|active|status)'
  )
ORDER BY table_name, ordinal_position;

-- Q2. Primary, unique, foreign-key, and check constraints for relevant relations.
SELECT
    child.relname AS table_name,
    constraint_row.conname AS constraint_name,
    CASE constraint_row.contype
        WHEN 'p' THEN 'primary key'
        WHEN 'u' THEN 'unique'
        WHEN 'f' THEN 'foreign key'
        WHEN 'c' THEN 'check'
        ELSE constraint_row.contype::text
    END AS constraint_type,
    pg_get_constraintdef(constraint_row.oid) AS definition
FROM pg_constraint AS constraint_row
JOIN pg_class AS child
    ON child.oid = constraint_row.conrelid
JOIN pg_namespace AS child_schema
    ON child_schema.oid = child.relnamespace
LEFT JOIN pg_class AS parent
    ON parent.oid = constraint_row.confrelid
LEFT JOIN pg_namespace AS parent_schema
    ON parent_schema.oid = parent.relnamespace
WHERE child_schema.nspname = 'public'
  AND (
      child.relname ~* '(categor|activit|tourist|profile|destination)'
      OR (
          parent_schema.nspname = 'public'
          AND parent.relname ~* '(categor|activit|tourist|profile|destination)'
      )
  )
  AND constraint_row.contype IN ('p', 'u', 'f', 'c')
ORDER BY child.relname, constraint_row.contype, constraint_row.conname;

-- Q3. Category IDs and names. Run only if Q1 confirms this relation and columns.
SELECT id::text AS category_uuid, name
FROM public.categories
ORDER BY name, id;

-- Q4. Destination-to-category link health. Run only if Q1/Q2 confirm these columns.
-- Outputs counts only; it does not infer a category mapping from names.
SELECT
    COUNT(*) AS destination_rows,
    COUNT(*) FILTER (WHERE d.category_id IS NULL) AS without_category_id,
    COUNT(*) FILTER (
        WHERE d.category_id IS NOT NULL AND c.id IS NULL
    ) AS category_id_without_matching_category,
    COUNT(*) FILTER (WHERE c.id IS NOT NULL) AS linked_to_category
FROM public.destinations AS d
LEFT JOIN public.categories AS c
    ON c.id = d.category_id;

-- Q5. Candidate profile row and preference-array states.
-- Run only if metadata confirms public.tourist_details and preferred_categories
-- is text[]. Substitute the deployed profile relation/column if different.
SELECT
    COUNT(*) AS profile_rows,
    COUNT(*) FILTER (WHERE preferred_categories IS NULL) AS null_preference_arrays,
    COUNT(*) FILTER (
        WHERE preferred_categories IS NOT NULL
          AND cardinality(preferred_categories) = 0
    ) AS empty_preference_arrays,
    COUNT(*) FILTER (
        WHERE cardinality(preferred_categories) > 0
    ) AS nonempty_preference_arrays
FROM public.tourist_details;

-- Q6A. Aggregate preference value formats.
-- Run only after confirming the profile/category relations and text[] type.
-- If the profile key is not named id, substitute its verified primary key.
-- CASE reaches the row-dependent UUID cast only for the exact canonical,
-- hyphenated UUID shape; the check is case-insensitive.
-- The guarded cast does not depend on version-specific pg_input_is_valid().
-- No preference values or profile identifiers are returned.
WITH preference_tokens AS (
    SELECT p.id AS profile_id, token.value
    FROM public.tourist_details AS p
    CROSS JOIN LATERAL unnest(
        COALESCE(p.preferred_categories, ARRAY[]::text[])
    ) AS token(value)
),
parsed_tokens AS (
    SELECT
        profile_id,
        value,
        CASE
            WHEN value ~*
                $$\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\Z$$
                THEN value::uuid
            ELSE NULL::uuid
        END AS preference_uuid
    FROM preference_tokens
),
classified_tokens AS (
    SELECT
        token.profile_id,
        CASE
            WHEN token.value IS NULL THEN 'null array element'
            WHEN token.preference_uuid IS NOT NULL AND category.id IS NOT NULL
                THEN 'matches a categories.id UUID'
            WHEN token.preference_uuid IS NOT NULL
                THEN 'UUID-shaped, no matching categories.id'
            ELSE 'non-UUID text'
        END AS value_format
    FROM parsed_tokens AS token
    LEFT JOIN public.categories AS category
        ON category.id = token.preference_uuid
)
SELECT
    value_format,
    COUNT(*) AS preference_entries,
    COUNT(DISTINCT profile_id) AS profiles_with_format
FROM classified_tokens
GROUP BY value_format
ORDER BY value_format;

-- Q6B. Global duplicate statistics across all non-null preference values.
-- Duplicate counts are within each profile, aggregated globally across profiles.
-- Canonical hyphenated UUID strings are grouped by parsed UUID; other values
-- are grouped by exact original text. No category mapping or text
-- normalization is inferred. Counts are not broken down by value format.
-- No preference values or profile identifiers are returned.
WITH preference_tokens AS (
    SELECT p.id AS profile_id, token.value
    FROM public.tourist_details AS p
    CROSS JOIN LATERAL unnest(
        COALESCE(p.preferred_categories, ARRAY[]::text[])
    ) AS token(value)
    WHERE token.value IS NOT NULL
),
normalized_tokens AS (
    SELECT
        profile_id,
        (
            CASE
                WHEN value ~*
                    $$\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\Z$$
                    THEN (value::uuid)::text
                ELSE value
            END
        ) COLLATE "C" AS normalized_value
    FROM preference_tokens
),
per_profile_value AS (
    SELECT profile_id, normalized_value, COUNT(*) AS occurrences
    FROM normalized_tokens
    GROUP BY profile_id, normalized_value
)
SELECT
    COUNT(*) AS distinct_profile_normalized_value_pairs,
    COALESCE(SUM(occurrences), 0) AS nonnull_preference_entries,
    COUNT(*) FILTER (WHERE occurrences > 1)
        AS duplicate_profile_normalized_value_pairs,
    COALESCE(SUM(occurrences - 1), 0) AS duplicate_extra_entries
FROM per_profile_value;

-- Q7. Confirmation-field presence/state summary.
-- Run only after Q1 identifies the profile relation. Replace the relation and
-- JSON keys if deployed field names differ. Catalog results distinguish an
-- absent column from a present column whose value is NULL.
SELECT
    COUNT(*) AS profile_rows,
    COUNT(*) FILTER (
        WHERE NOT (to_jsonb(p) ? 'preferences_confirmed')
    ) AS rows_without_confirmation_field,
    COUNT(*) FILTER (
        WHERE to_jsonb(p)->>'preferences_confirmed' = 'true'
    ) AS explicitly_true_rows,
    COUNT(*) FILTER (
        WHERE to_jsonb(p)->>'preferences_confirmed' = 'false'
    ) AS explicitly_false_rows,
    COUNT(*) FILTER (
        WHERE (to_jsonb(p) ? 'preferences_confirmed')
          AND to_jsonb(p)->>'preferences_confirmed' IS NULL
    ) AS null_confirmation_rows,
    COUNT(*) FILTER (
        WHERE NOT (to_jsonb(p) ? 'preferences_confirmed_at')
    ) AS rows_without_confirmation_timestamp_field,
    COUNT(*) FILTER (
        WHERE (to_jsonb(p) ? 'preferences_confirmed_at')
          AND to_jsonb(p)->>'preferences_confirmed_at' IS NULL
    ) AS null_confirmation_timestamp_rows,
    COUNT(*) FILTER (
        WHERE to_jsonb(p)->>'preferences_confirmed' = 'true'
          AND to_jsonb(p)->>'preferences_confirmed_at' IS NULL
    ) AS true_without_timestamp_rows
FROM public.tourist_details AS p;

-- Q8. Activity category-code and lifecycle value counts.
-- Run only after Q1 identifies the authoritative relation and category column.
-- These are observed values, not approved publication criteria or mappings.
SELECT
    a.category AS observed_activity_category_code,
    COALESCE(to_jsonb(a)->>'is_active', '<null-or-absent>') AS is_active_value,
    COALESCE(to_jsonb(a)->>'is_published', '<null-or-absent>') AS is_published_value,
    COALESCE(to_jsonb(a)->>'publication_status', '<null-or-absent>')
        AS publication_status_value,
    COALESCE(to_jsonb(a)->>'status', '<null-or-absent>') AS status_value,
    CASE
        WHEN NOT (to_jsonb(a) ? 'archived_at') THEN 'field absent'
        WHEN to_jsonb(a)->>'archived_at' IS NULL THEN 'present, null'
        ELSE 'present, non-null'
    END AS archived_at_state,
    COUNT(*) AS activity_rows
FROM public.activities AS a
GROUP BY 1, 2, 3, 4, 5, 6
ORDER BY 1, 2, 3, 4, 5, 6;

-- Q9. Activity-to-destination relationship health.
-- Run only after Q1/Q2 confirm the relation and key columns.
SELECT
    COUNT(*) AS activity_rows,
    COUNT(DISTINCT a.id) AS distinct_activity_ids,
    COUNT(*) FILTER (WHERE a.destination_id IS NULL) AS missing_destination_ids,
    COUNT(*) FILTER (
        WHERE a.destination_id IS NOT NULL AND d.id IS NULL
    ) AS destination_ids_without_matching_destination
FROM public.activities AS a
LEFT JOIN public.destinations AS d
    ON d.id = a.destination_id;

-- Q10. RLS state, policies, and effective table SELECT grants.
-- Catalog results do not prove that the app's actual JWT/session can read rows.
SELECT
    relation.relname AS table_name,
    relation.relrowsecurity AS row_level_security_enabled,
    relation.relforcerowsecurity AS row_level_security_forced
FROM pg_class AS relation
JOIN pg_namespace AS schema_row
    ON schema_row.oid = relation.relnamespace
WHERE schema_row.nspname = 'public'
  AND relation.relkind IN ('r', 'p')
  AND relation.relname ~* '(categor|activit|tourist|profile|destination)'
ORDER BY relation.relname;

SELECT
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename ~* '(categor|activit|tourist|profile|destination)'
ORDER BY tablename, policyname;

SELECT
    relation.relname AS table_name,
    role_row.rolname AS role_name,
    has_table_privilege(role_row.rolname, relation.oid, 'SELECT')
        AS effective_select_privilege
FROM pg_class AS relation
JOIN pg_namespace AS schema_row
    ON schema_row.oid = relation.relnamespace
CROSS JOIN pg_roles AS role_row
WHERE schema_row.nspname = 'public'
  AND relation.relkind IN ('r', 'p')
  AND relation.relname ~* '(categor|activit|tourist|profile|destination)'
  AND role_row.rolname IN ('anon', 'authenticated', 'service_role')
ORDER BY relation.relname, role_row.rolname;

-- Q11. Candidate count for pagination comparison.
-- Run after confirming the source and key columns. As written, TRUE counts all
-- destination-linked rows; it is NOT an active-and-published count. Replace
-- TRUE only after the owner confirms the exact deployed predicate.
SELECT
    COUNT(*) AS candidate_rows,
    COUNT(DISTINCT a.id) AS candidate_distinct_activity_ids
FROM public.activities AS a
JOIN public.destinations AS d
    ON d.id = a.destination_id
WHERE TRUE;
```

## Query explanations and limits

- **Q1–Q2:** Discover candidate relations, column types, nullability, defaults, and declared constraints. They do not establish that records are semantically correct or that a source is authoritative.
- **Q3–Q4:** Inspect category UUIDs/names and aggregate destination links. Do not infer a mapping from similar names.
- **Q5:** Count null, empty, and nonempty preference arrays. These states do not establish preference confirmation.
- **Q6A:** Classify stored preference tokens using an exact, case-insensitive UUID-shape check before the row-dependent cast, then join on the parsed UUID type. Malformed strings do not reach the cast. This uses PostgreSQL's longstanding `CASE`, regular-expression, and UUID facilities rather than a version-specific input-validation helper. The query returns only aggregate format counts, never raw values or tourist identifiers.
- **Q6B:** Report duplicate counts within profiles, aggregated globally across profiles. Canonical hyphenated UUID strings are normalized through the UUID type, so letter-case variants count as the same value. Other values are grouped by exact, case-sensitive text; no aliases, mappings, or normalization are inferred. These totals are not broken down by value format, and the query returns no raw values or tourist identifiers.
- **Q7:** Summarize whether the expected confirmation fields exist and their aggregate state. The metadata query remains authoritative for column presence; the JSON-key checks support absent columns without referencing them directly.
- **Q8–Q9:** Inspect observed activity category/lifecycle values and destination-link integrity. A field named `is_active` alone is not proof of publication.
- **Q10:** Inspect catalog RLS settings, policy definitions, and effective table SELECT privileges for known roles. These do not prove that a real application request under its intended identity can see all rows.
- **Q11:** Count all activity rows joined to a destination unless the placeholder predicate is replaced after owner confirmation. As written, it is an **unfiltered candidate count**, not a qualifying published-activity count.

To establish pagination completeness later, compare the exact server count under the intended app read role and approved active-and-published predicate with the number of unique activity IDs collected across every page. Record each page outcome and any errors. A successful complete zero is distinct from a denied, failed, or partial retrieval.

## Results checklist

- [ ] Correct non-production Supabase project reference independently confirmed.
- [ ] Deployed category relation, UUID column, records, and destination relationship recorded.
- [ ] Deployed profile relation and preference column/type identified.
- [ ] Preference-value format and duplicate aggregates recorded without raw preference values or tourist IDs.
- [ ] Confirmation fields and aggregate states recorded; null/empty preference arrays remain unconfirmed.
- [ ] Authoritative activity relation, category-code column, destination relationship, and lifecycle fields identified.
- [ ] Owner-confirmed active **and** published predicate recorded; `is_active` alone is not treated as publication evidence.
- [ ] RLS policies and grants recorded; application-role access separately verified.
- [ ] Exact paginated query, page size, page outcomes, unique-ID count, and matching total recorded.
- [ ] A zero result is labeled verified-empty only after successful complete retrieval.
- [ ] No category crosswalk entries or name-based mappings inferred.

## Mapping to Task 80 decisions A–F

| Decision | Verification evidence |
|---|---|
| **A — Canonical identifiers** | Q1–Q4 and Q6A identify category UUIDs, destination links, and whether stored values parse and match deployed category IDs. They do not authorize mapping by label. |
| **B — Mapping governance** | Q1, Q2, and Q8 identify source identifiers only. No query establishes semantic mappings; each future crosswalk entry still requires separate review, versioning, and traceability. |
| **C — Published activity completeness** | Q1–Q2 and Q8–Q11 identify schema, lifecycle values, destination links, RLS indicators, and candidate counts. App-path access and complete pagination must be verified separately. |
| **D — Confirmed no-preference** | Q1, Q5, and Q7 identify profile fields and aggregate states. They cannot prove that a tourist explicitly confirmed a state. |
| **E — Distinct preference denominator** | Q5, Q6A, and Q6B characterize array states, value formats, and duplicate prevalence. Assessments must still retain all distinct confirmed preferences and their denominator. |
| **F — Provenance and freshness** | Q1–Q2 and Q8–Q11 identify available schema and access evidence. Retrieval, pagination, assessment-time, mapping-version/effective-date, and score provenance require additional application-level evidence. |

## Remaining owner/project confirmations

- Confirm the intended non-production project reference and authorize any later read-only access.
- Confirm which deployed activity source is authoritative and which fields/values mean “active” and “published.”
- Confirm the profile source and the minimum confirmation-state migration if fields are absent. Do not backfill confirmation from existing array contents.
- Confirm the intended read role and how app-visible completeness will be demonstrated.
- Review every future crosswalk entry individually; this verification pack creates none.

If confirmation fields are absent, the minimum schema change to evaluate is explicit confirmation state plus a confirmation timestamp on the verified profile relation. Existing records must remain unconfirmed unless an explicit confirmation event is recorded. Do not add defaults or backfills that imply confirmation. No migration SQL is included here.

## Results-recording template

Q1–Q11 results below are recorded from manually executed read-only checks against the MAIN project unless an entry states otherwise. Record aggregate counts or a controlled evidence reference only. Do not record credentials, tokens, raw preference values, tourist identifiers, or personal records.

### Project and execution context

- User-confirmed project reference: `Samal_Nav (MAIN Supabase project)`
- Environment: `MAIN Supabase project`
- Confirmation source and date/time: `Manually supplied Q1–Q11 results collected by the project operator; 29 November 2026`
- Read-only authorization confirmed: `Yes for the manually executed Q1–Q11 verification, as supplied by the project operator`
- SQL execution date/time and sanitized session role category: `Manually executed read-only queries; exact execution time and role category not recorded`

### Manually collected MAIN-project evidence

The following aggregate facts were manually collected from the MAIN Supabase project (`Samal_Nav`) using read-only Q1–Q11 evidence. These results are user-supplied and are not claimed as independently verified in this repository.

#### Q1–Q4: schema and category relationships

- Q1: The MAIN public schema inventory and relevant columns were inspected, including `activities`, `categories`, `destinations`, `profiles`, `tourist_details`, and `tourist_profiles`.
- Q2: `activities.category` has the CHECK values `water_sport`, `land_adventure`, `relaxation`, `cultural`, `dining`, `entertainment`, `nature`, and `general`; `activities.destination_id` has a destination foreign-key relationship; no activity `category_id` foreign key was observed; `destinations.category_id` references `categories.id`.
- Q3: Nine destination categories exist: Beach, Forest, Hotel, Island, Mountain, Nature Park, Other, Resort, and Waterfall.
- Q4: 31 destinations were inspected; 7 have `category_id`; 24 have NULL `category_id`.

#### Q5–Q7: profiles and preference confirmation

- Q5: `tourist_profiles` has 0 rows. `tourist_details` has 7 rows: 6 empty preference arrays and 1 nonempty array.
- Q6A: The one nonempty preference array is non-UUID-formatted.
- Q6B: No duplicate preferences were found in the checked profile arrays.
- Q7: No explicit preference-confirmation field was found in the inspected profile tables.

NULL or empty `preferred_categories` arrays do not prove explicit no-preference confirmation. The absence of a confirmation field means the owner-approved confirmed-no-preference state is not established.

#### Q8–Q11: activities and destination relationships

- Q8: 20 activity rows were found. All are `is_active = true`. The observed activity categories were `cultural`, `dining`, `entertainment`, `land_adventure`, `nature`, and `water_sport`.
- Q9: All 20 activities have a `destination_id`; they link to 7 distinct destinations.
- Q10: In the five inspected tables, anon and authenticated have broad table-level grants, including `TRUNCATE`; the profiles table also has a public SELECT policy. These are separate security observations and do not establish CARS evidence, publication approval, or app retrieval completeness.
- Q11:

- 20 total activity records.
- 7 distinct destination IDs.
- All 20 records have `is_active = true`.
- 0 inactive records.
- Per-destination activity counts, without destination identifiers: 3, 3, 2, 3, 3, 3, 3.

These facts are limited to aggregate counts and the specified table/field observations. `is_active = true` is not evidence of official publication approval. The `is_active` field may indicate active status, but publication status, publication lifecycle, and owner-approved publication criteria remain unresolved unless separately confirmed.

Complete application-side activity retrieval and pagination remain unverified. These Q11 aggregates do not establish app-role visibility, complete page coverage, publication completeness, or a verified-empty/no-match result.

### Q1–Q11 query results

Use only these query statuses: `not run`, `completed`, `failed/denied`, or `skipped`. For results, record aggregate summaries or a controlled reference to non-personal evidence; do not paste raw profile data.

| Query | Status | Aggregate result / controlled evidence reference | Notes or limitation |
|---|---|---|---|
| Q1 — relation/column metadata | completed | MAIN public schema inventory inspected for activities, categories, destinations, profiles, tourist_details, and tourist_profiles. | Manually executed, user-supplied result; not independently verified in this repository. |
| Q2 — constraints | completed | Activity category CHECK values, destination_id FK, no activity category_id FK, and destinations.category_id → categories.id relationship observed. | Manually executed, user-supplied result; not a category mapping. |
| Q3 — category records | completed | 9 destination categories: Beach, Forest, Hotel, Island, Mountain, Nature Park, Other, Resort, Waterfall. | Manually executed, user-supplied aggregate. |
| Q4 — destination/category links | completed | 31 destinations: 7 with category_id; 24 with NULL category_id. | Manually executed, user-supplied aggregate. |
| Q5 — preference-array states | completed | tourist_profiles: 0 rows. tourist_details: 7 rows, 6 empty and 1 nonempty preference array. | Manually executed, user-supplied aggregate. Empty/null arrays do not establish no-preference confirmation. |
| Q6A — preference value formats | completed | The 1 nonempty array is non-UUID-formatted. | Manually executed, user-supplied result. No mapping is inferred. |
| Q6B — global normalized duplicate counts | completed | No duplicate preferences found in checked profile arrays. | Manually executed, user-supplied aggregate. |
| Q7 — confirmation fields/states | completed | No explicit preference-confirmation field found in inspected profile tables. | Manually executed, user-supplied result. This is not proof of confirmed or unconfirmed tourist intent. |
| Q8 — activity categories/lifecycle values | completed | 20 active activity rows; all is_active=true; observed categories: cultural, dining, entertainment, land_adventure, nature, water_sport. | Manually executed, user-supplied aggregate. is_active is not publication evidence. |
| Q9 — activity/destination links | completed | All 20 activities have destination_id; 7 distinct destination IDs. | Manually executed, user-supplied aggregate. |
| Q10a — RLS enabled/forced state | completed | Not separately changed or altered. Broad grants/policy findings were supplied. | Security finding only; does not establish CARS evidence. |
| Q10b — RLS policies | completed | Profiles table also has a public SELECT policy in the inspected five-table scope. | Manually executed, user-supplied security finding. Policy change is out of scope. |
| Q10c — effective SELECT grants | completed | anon and authenticated have broad table-level grants on the five inspected tables, including TRUNCATE. | Manually executed, user-supplied security finding. Privilege observation does not prove app-visible retrieval or pagination. |
| Q11 — unfiltered candidate count | completed | Main project (`Samal_Nav`): 20 total records; 7 distinct destination IDs; 20 active; 0 inactive. Per-destination counts: 3, 3, 2, 3, 3, 3, 3. | Manually executed read-only result. It is not an official published-activity count and does not establish application-role or pagination completeness. |

### Skipped queries

| Query | Reason skipped (for example, relation/column absent or type unsupported) | Follow-up required |
|---|---|---|
| `[query]` |  |  |

### App-path access verification

- Intended app read-role category (no user identity or token): `[not verified]`
- Verified relation and approved query/predicate reference: `[not verified]`
- Result: `Not verified`
- Aggregate rows visible through that path: `[not recorded]`
- Sanitized error category, if any: `[not recorded]`
- Evidence reference and verifier/date: `[not recorded]`

### Pagination completeness

- Same app role and exact approved predicate used for count and pages: `[not verified]`
- Page size: `[not recorded]`
- Pages expected / received / successfully completed: `[not recorded]`
- Server total under the same role and predicate: `[not recorded]`
- Unique activity count collected across pages: `[not recorded]`
- Duplicate IDs or page errors (counts/categories only): `[not recorded]`
- Completeness status: `Not verified`
- Evidence reference and verifier/date: `[not recorded]`

### Owner-confirmed activity publication criteria

- Authoritative activity relation: `[not confirmed]`
- Destination relationship: `Q11 evidence uses destination-linked activity records, but a separate deployed relationship verification remains unresolved.`
- Owner-confirmed active field/value and predicate: `Main-project observation: is_active = true for all 20 records; owner confirmation of active semantics remains separate.`
- Owner-confirmed published field/value and predicate: `[not confirmed]`
- Archived/withdrawn handling: `[not confirmed]`
- Confirming project owner and date/evidence reference: `[not recorded]`

### Evidence classification

| Evidence class | Record |
|---|---|
| Query results | `Q1–Q11 manually executed and completed for the MAIN project from user-supplied results. No record-level values were added.` |
| App-path verification | `[not performed]` |
| Owner decisions | `[publication criteria not yet confirmed here]` |
| Unverified/unavailable evidence | `Official publication approval, application-side complete retrieval, pagination, and app-role visibility remain unavailable. Do not treat an active record as published.` |

## Repository evidence boundary

This pack was prepared from repository materials, including the project-owner decisions in [Task 80](./TASK_80_INTEREST_ACTIVITY_OWNER_DECISION_READINESS.md), the local [backup schema](../supabase/backup/schema.sql), [backup data](../supabase/backup/data.sql), and [migration 004](../supabase/migrations/004_full_schema_from_spec.sql). The Task 82 technical audit also inspected the current [matcher](../lib/algorithms/cars_interest_activity_matcher.dart), [scorer](../lib/algorithms/cars_interest_activity_scorer.dart), [assessment input preparer](../lib/algorithms/cars_assessment_input_preparer.dart), [profile model](../lib/models/tourist_planning_profile.dart), [profile service](../lib/services/tourist_planning_profile_service.dart), [destination model](../lib/models/destination_record.dart), and [destination service](../lib/services/destination_service.dart).

These are local artifacts, not deployed evidence. No live Supabase schema, rows, access behavior, or publication lifecycle has been verified.

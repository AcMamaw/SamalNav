-- Task 98: MAIN production-data qualification query pack.
-- READ ONLY: run statements individually in the MAIN Supabase SQL Editor only
-- after confirming the project banner and using an authorized read-only role.
-- This file contains SELECT statements only. It does not prove JWT/PostgREST
-- access, does not mutate objects/data, and must not be used with db push.
-- Never paste row-level tourist profile values, owner IDs/contact data,
-- credentials, tokens, or accreditation documents into a report.
-- Run Q0-Q2 first. Run later queries only when their relation/column
-- prerequisites are confirmed by the catalog output; skip absent relations.

-- Q0. Record the SQL session's PostgreSQL/database context. The project banner
-- must still be checked manually; this query cannot identify the Supabase ref.
SELECT current_setting('server_version') AS postgres_version,
       current_database() AS database_name,
       current_schema() AS session_schema,
       current_timestamp AS inspected_at;

-- Q1. Candidate relation/column/type/default inventory, including migration
-- history metadata and auth.uid() presence. No table rows are read.
SELECT n.nspname AS schema_name,
       c.relname AS relation_name,
       c.relkind AS relation_kind,
       a.attnum AS ordinal_position,
       a.attname AS column_name,
       pg_catalog.format_type(a.atttypid, a.atttypmod) AS formatted_type,
       NOT a.attnotnull AS is_nullable,
       pg_catalog.pg_get_expr(d.adbin, d.adrelid) AS column_default
FROM pg_catalog.pg_class AS c
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
JOIN pg_catalog.pg_attribute AS a ON a.attrelid = c.oid
LEFT JOIN pg_catalog.pg_attrdef AS d
       ON d.adrelid = c.oid AND d.adnum = a.attnum
WHERE n.nspname IN ('public', 'auth', 'supabase_migrations')
  AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
  AND a.attnum > 0 AND NOT a.attisdropped
  AND (c.relname ~* '(categor|activit|destination|establishment|review|tourist_details|tourist_profiles|profile|itinerary_draft|tourism_circuit|schema_migrations)'
       OR (n.nspname = 'auth' AND c.relname = 'users'))
ORDER BY n.nspname, c.relname, a.attnum;

-- Q2A. Constraints and referenced relationships for candidate catalog and
-- preference relations. Includes uniqueness needed to check AP-24 cardinality.
SELECT source_ns.nspname AS schema_name,
       source.relname AS table_name,
       con.conname AS constraint_name,
       CASE con.contype WHEN 'p' THEN 'primary key'
                        WHEN 'u' THEN 'unique'
                        WHEN 'f' THEN 'foreign key'
                        WHEN 'c' THEN 'check'
                        WHEN 'x' THEN 'exclusion'
                        ELSE con.contype::text END AS constraint_kind,
       con.convalidated AS validated,
       con.condeferrable AS deferrable,
       pg_catalog.pg_get_constraintdef(con.oid, true) AS definition
FROM pg_catalog.pg_constraint AS con
JOIN pg_catalog.pg_class AS source ON source.oid = con.conrelid
JOIN pg_catalog.pg_namespace AS source_ns ON source_ns.oid = source.relnamespace
WHERE source_ns.nspname = 'public'
  AND source.relname ~* '(categor|activit|destination|establishment|review|tourist_details|tourist_profiles|profile|itinerary_draft|tourism_circuit)'
ORDER BY source.relname, con.contype, con.conname;

-- Q2B. Trigger definitions and enablement for candidate data/security tables.
SELECT n.nspname AS schema_name,
       c.relname AS table_name,
       t.tgname AS trigger_name,
       t.tgenabled AS enabled_code,
       pg_catalog.pg_get_triggerdef(t.oid, true) AS trigger_definition,
       pns.nspname AS function_schema,
       p.proname AS function_name
FROM pg_catalog.pg_trigger AS t
JOIN pg_catalog.pg_class AS c ON c.oid = t.tgrelid
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
JOIN pg_catalog.pg_proc AS p ON p.oid = t.tgfoid
JOIN pg_catalog.pg_namespace AS pns ON pns.oid = p.pronamespace
WHERE NOT t.tgisinternal
  AND n.nspname = 'public'
  AND c.relname ~* '(activities|destinations|establishments|reviews|tourist_details|profiles|itinerary_drafts|tourism_circuits)'
ORDER BY c.relname, t.tgname;

-- Q2C. RLS enabled/forced state and policy predicates. Catalog visibility is
-- not proof of actual PostgREST/JWT access.
SELECT n.nspname AS schema_name,
       c.relname AS table_name,
       c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS rls_forced,
       pol.polname AS policy_name,
       pol.polpermissive AS permissive,
       pol.polcmd AS command_code,
       pol.polroles::regrole[] AS policy_roles,
       pg_catalog.pg_get_expr(pol.polqual, pol.polrelid) AS using_expression,
       pg_catalog.pg_get_expr(pol.polwithcheck, pol.polrelid) AS with_check_expression
FROM pg_catalog.pg_class AS c
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
LEFT JOIN pg_catalog.pg_policy AS pol ON pol.polrelid = c.oid
WHERE n.nspname = 'public'
  AND c.relname ~* '(activities|categories|destinations|establishments|reviews|tourist_details|tourist_profiles|profiles|itinerary_drafts|tourism_circuits|tourism_circuit_destinations)'
ORDER BY c.relname, pol.polname;

-- Q3. Canonical destination-category UUIDs and names. These are candidates for
-- crosswalk review only; no category-to-activity equivalence is inferred.
-- Run only if Q1 confirms public.categories(id UUID, name).
SELECT id::text AS category_uuid, name AS category_name
FROM public.categories
ORDER BY name, id;

-- Q4A. Destination/category relationship integrity. Run only after Q1/Q2
-- confirm destinations.category_id and categories.id have compatible types.
SELECT count(*) AS destination_rows,
       count(*) FILTER (WHERE d.category_id IS NULL) AS missing_category_id,
       count(*) FILTER (WHERE d.category_id IS NOT NULL AND c.id IS NULL)
         AS category_id_without_parent,
       count(*) FILTER (WHERE c.id IS NOT NULL) AS linked_rows
FROM public.destinations AS d
LEFT JOIN public.categories AS c ON c.id = d.category_id;

-- Q4B. Observed activity category codes and lifecycle-field presence/value.
-- Run only after Q1 confirms public.activities and category's type.
SELECT a.category AS observed_activity_category_code,
       coalesce(to_jsonb(a)->>'is_active', '<absent-or-null>') AS is_active,
       coalesce(to_jsonb(a)->>'is_published', '<absent-or-null>') AS is_published,
       coalesce(to_jsonb(a)->>'publication_status', '<absent-or-null>') AS publication_status,
       coalesce(to_jsonb(a)->>'status', '<absent-or-null>') AS status,
       CASE WHEN NOT (to_jsonb(a) ? 'archived_at') THEN 'absent'
            WHEN to_jsonb(a)->>'archived_at' IS NULL THEN 'present-null'
            ELSE 'present-nonnull' END AS archived_at_state,
       count(*) AS activity_rows
FROM public.activities AS a
GROUP BY 1, 2, 3, 4, 5, 6
ORDER BY 1, 2, 3, 4, 5, 6;

-- Q4C. Activity-to-destination and activity-to-establishment relationship
-- counts. Run only if Q1/Q2 confirm both FK columns and compatible ID types.
SELECT count(*) AS activity_rows,
       count(DISTINCT a.id) AS distinct_activity_ids,
       count(*) FILTER (WHERE a.destination_id IS NULL) AS missing_destination_id,
       count(*) FILTER (WHERE a.destination_id IS NOT NULL AND d.id IS NULL)
         AS destination_id_without_parent,
       count(*) FILTER (WHERE a.establishment_id IS NULL) AS missing_establishment_id,
       count(*) FILTER (WHERE a.establishment_id IS NOT NULL AND e.id IS NULL)
         AS establishment_id_without_parent
FROM public.activities AS a
LEFT JOIN public.destinations AS d ON d.id = a.destination_id
LEFT JOIN public.establishments AS e ON e.id = a.establishment_id;

-- Q5A. Establishment verification/accreditation/activity/publication value
-- counts. JSON extraction reports absent fields without exposing owners.
-- Run only if Q1 confirms public.establishments.
SELECT coalesce(to_jsonb(e)->>'is_verified', '<absent-or-null>') AS verification_value,
       coalesce(to_jsonb(e)->>'verification_status', '<absent-or-null>') AS verification_status,
       coalesce(to_jsonb(e)->>'is_accredited', '<absent-or-null>') AS accreditation_value,
       coalesce(to_jsonb(e)->>'accreditation_status', '<absent-or-null>') AS accreditation_status,
       coalesce(to_jsonb(e)->>'is_active', '<absent-or-null>') AS active_value,
       coalesce(to_jsonb(e)->>'publication_status', '<absent-or-null>') AS publication_status,
       coalesce(to_jsonb(e)->>'is_published', '<absent-or-null>') AS is_published,
       count(*) AS establishments
FROM public.establishments AS e
GROUP BY 1, 2, 3, 4, 5, 6, 7
ORDER BY 1, 2, 3, 4, 5, 6, 7;

-- Q5B. AP-24 owner cardinality, summarized without returning owner IDs.
-- Run only if Q1 confirms establishments.owner_id.
WITH per_owner AS (
  SELECT owner_id, count(*) AS establishment_count
  FROM public.establishments
  WHERE owner_id IS NOT NULL
  GROUP BY owner_id
)
SELECT establishment_count,
       count(*) AS owner_count
FROM per_owner
GROUP BY establishment_count
ORDER BY establishment_count;

-- Q5C. Establishment-to-destination relationship counts, without names,
-- owner IDs, contact details, or private business fields.
-- Run only if Q1/Q2 confirm destinations.establishment_id.
SELECT count(*) AS destination_rows,
       count(*) FILTER (WHERE establishment_id IS NULL) AS without_establishment,
       count(*) FILTER (WHERE establishment_id IS NOT NULL AND e.id IS NULL)
         AS establishment_id_without_parent,
       count(*) FILTER (WHERE e.id IS NOT NULL) AS linked_to_establishment
FROM public.destinations AS d
LEFT JOIN public.establishments AS e ON e.id = d.establishment_id;

-- Q6. Destination rating fields and review aggregates. No individual review,
-- reviewer ID, or text is returned. Run after confirming reviews.destination_id
-- and reviews.stars (or adapt from Q1/Q2 metadata).
SELECT d.id::text AS destination_id,
       coalesce(to_jsonb(d)->>'rating', '<absent-or-null>') AS rating_value,
       coalesce(to_jsonb(d)->>'rating_average', '<absent-or-null>') AS rating_average,
       coalesce(to_jsonb(d)->>'rating_is_verified', '<absent-or-null>') AS rating_is_verified,
       coalesce(to_jsonb(d)->>'rating_source', '<absent-or-null>') AS rating_source,
       coalesce(to_jsonb(d)->>'rating_retrieved_at', '<absent-or-null>') AS rating_retrieved_at,
       coalesce(to_jsonb(d)->>'rating_fresh_until', '<absent-or-null>') AS rating_fresh_until,
       coalesce(r.review_count, 0) AS review_count,
       r.average_stars
FROM public.destinations AS d
LEFT JOIN LATERAL (
  SELECT count(*) AS review_count, avg(rv.stars)::numeric(6,3) AS average_stars
  FROM public.reviews AS rv
  WHERE rv.destination_id = d.id
) AS r ON true
ORDER BY d.id;

-- Q7. Cost evidence inventory. Prices are business data but no owner identity
-- or contact information is returned. JSON makes absent metadata visible.
-- Run only after Q1 confirms the named relations/columns.
SELECT 'destination' AS evidence_kind,
       d.id::text AS record_id,
       NULL::text AS destination_id,
       to_jsonb(d)->>'entrance_fee' AS amount,
       to_jsonb(d)->>'entrance_fee_currency' AS currency,
       to_jsonb(d)->>'entrance_fee_unit' AS unit_or_basis,
       to_jsonb(d)->>'entrance_fee_is_mandatory' AS mandatory,
       to_jsonb(d)->>'entrance_fee_is_verified' AS verified,
       to_jsonb(d)->>'entrance_fee_source' AS source,
       to_jsonb(d)->>'entrance_fee_retrieved_at' AS retrieved_at,
       to_jsonb(d)->>'entrance_fee_fresh_until' AS fresh_until
FROM public.destinations AS d
UNION ALL
SELECT 'activity', a.id::text, a.destination_id::text,
       to_jsonb(a)->>'price', to_jsonb(a)->>'price_currency',
       coalesce(to_jsonb(a)->>'price_unit', to_jsonb(a)->>'pricing_basis'),
       coalesce(to_jsonb(a)->>'is_mandatory', to_jsonb(a)->>'price_is_mandatory'),
       coalesce(to_jsonb(a)->>'price_is_verified', to_jsonb(a)->>'is_price_verified'),
       to_jsonb(a)->>'price_source', to_jsonb(a)->>'price_retrieved_at',
       to_jsonb(a)->>'price_fresh_until'
FROM public.activities AS a
ORDER BY evidence_kind, record_id;

-- Q8. Visit-duration inventory. Default-like values remain unqualified unless
-- provenance/verification is explicitly present. No names or owner data.
-- Run only after Q1 confirms the referenced relations.
SELECT 'destination' AS evidence_kind,
       d.id::text AS record_id,
       to_jsonb(d)->>'average_stay_minutes' AS duration_value,
       'minutes (candidate; verify deployed type)' AS reported_unit,
       to_jsonb(d)->>'visit_duration_source' AS source,
       to_jsonb(d)->>'visit_duration_is_verified' AS is_verified,
       to_jsonb(d)->>'visit_duration_retrieved_at' AS retrieved_at
FROM public.destinations AS d
UNION ALL
SELECT 'activity', a.id::text,
       coalesce(to_jsonb(a)->>'duration_minutes', to_jsonb(a)->>'average_stay_minutes'),
       'minutes (candidate; verify deployed type)',
       to_jsonb(a)->>'duration_source',
       to_jsonb(a)->>'duration_is_verified',
       to_jsonb(a)->>'duration_retrieved_at'
FROM public.activities AS a
ORDER BY evidence_kind, record_id;

-- Q9A. Aggregate profile preference/confirmation state. Never returns profile
-- IDs, preference values, or other tourist data. Run only if tourist_details
-- exists; JSON distinguishes missing keys from present null values.
WITH rows AS (
  SELECT to_jsonb(t) AS row_json
  FROM public.tourist_details AS t
)
SELECT count(*) AS profile_rows,
       count(*) FILTER (WHERE NOT (row_json ? 'preferred_categories')) AS rows_without_preference_field,
       count(*) FILTER (WHERE row_json->'preferred_categories' = 'null'::jsonb) AS null_preference_arrays,
       count(*) FILTER (WHERE CASE
         WHEN jsonb_typeof(row_json->'preferred_categories') = 'array'
         THEN jsonb_array_length(row_json->'preferred_categories') = 0
         ELSE false END) AS empty_preference_arrays,
       count(*) FILTER (WHERE CASE
         WHEN jsonb_typeof(row_json->'preferred_categories') = 'array'
         THEN jsonb_array_length(row_json->'preferred_categories') > 0
         ELSE false END) AS nonempty_preference_arrays,
       count(*) FILTER (WHERE NOT (row_json ? 'preferences_confirmed')) AS rows_without_confirmation_field,
       count(*) FILTER (WHERE row_json->>'preferences_confirmed' = 'true') AS true_confirmations,
       count(*) FILTER (WHERE row_json->>'preferences_confirmed' = 'false') AS false_confirmations,
       count(*) FILTER (WHERE row_json ? 'preferences_confirmed'
                         AND row_json->'preferences_confirmed' = 'null'::jsonb) AS null_confirmations,
       count(*) FILTER (WHERE NOT (row_json ? 'preferences_confirmed_at')) AS rows_without_confirmation_timestamp,
       count(*) FILTER (WHERE row_json->>'preferences_confirmed' = 'true'
                         AND row_json->'preferences_confirmed_at' = 'null'::jsonb) AS true_without_timestamp
FROM rows;

-- Q9B. Aggregate canonical UUID-to-category compatibility without returning
-- preference tokens/profile IDs. Run only if preferred_categories is text[] or
-- JSON-array-compatible and categories.id is UUID.
WITH profile_rows AS (
  SELECT to_jsonb(t) AS row_json FROM public.tourist_details AS t
), tokens AS (
  SELECT token.value
  FROM profile_rows AS p
  CROSS JOIN LATERAL jsonb_array_elements_text(
    CASE WHEN jsonb_typeof(p.row_json->'preferred_categories') = 'array'
         THEN p.row_json->'preferred_categories' ELSE '[]'::jsonb END
  ) AS token(value)
), parsed AS (
  SELECT value,
         CASE WHEN value ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
              THEN value::uuid ELSE NULL::uuid END AS category_uuid
  FROM tokens
)
SELECT CASE WHEN p.category_uuid IS NULL THEN 'non-UUID preference text'
            WHEN c.id IS NULL THEN 'UUID-shaped preference without category row'
            ELSE 'matches categories.id' END AS preference_state,
       count(*) AS entries
FROM parsed AS p
LEFT JOIN public.categories AS c ON c.id = p.category_uuid
GROUP BY 1
ORDER BY 1;

-- Q10A. PostgreSQL roles and direct/inherited memberships relevant to RLS and
-- function/table grants. Only platform role names are returned.
SELECT role.rolname AS role_name,
       role.rolcanlogin AS can_login,
       role.rolinherit AS inherits_privileges,
       role.rolsuper AS is_superuser,
       role.rolbypassrls AS bypasses_rls
FROM pg_catalog.pg_roles AS role
WHERE role.rolname IN ('anon', 'authenticated', 'service_role', 'authenticator', 'postgres')
ORDER BY role.rolname;

SELECT parent.rolname AS granted_role,
       member.rolname AS member_role,
       membership.admin_option
FROM pg_catalog.pg_auth_members AS membership
JOIN pg_catalog.pg_roles AS parent ON parent.oid = membership.roleid
JOIN pg_catalog.pg_roles AS member ON member.oid = membership.member
WHERE parent.rolname IN ('anon', 'authenticated', 'service_role', 'authenticator')
   OR member.rolname IN ('anon', 'authenticated', 'service_role', 'authenticator')
ORDER BY parent.rolname, member.rolname;

-- Q10B. Effective table privileges; NULL means relation is absent/not visible.
-- RLS still determines row access and is reported separately by Q2C.
WITH targets(schema_name, relation_name) AS (
  VALUES ('public','profiles'), ('public','tourist_details'),
         ('public','categories'), ('public','destinations'),
         ('public','activities'), ('public','establishments'),
         ('public','reviews'), ('public','itinerary_drafts'),
         ('public','tourism_circuits'), ('public','tourism_circuit_destinations')
), objects AS (
  SELECT t.schema_name, t.relation_name,
         pg_catalog.to_regclass(format('%I.%I', t.schema_name, t.relation_name)) AS relation_oid
  FROM targets AS t
), roles AS (
  SELECT rolname FROM pg_catalog.pg_roles
  WHERE rolname IN ('anon','authenticated','service_role')
)
SELECT objects.schema_name, objects.relation_name, roles.rolname,
       objects.relation_oid IS NOT NULL AS relation_visible,
       pg_catalog.has_table_privilege(roles.rolname, objects.relation_oid, 'SELECT') AS can_select,
       pg_catalog.has_table_privilege(roles.rolname, objects.relation_oid, 'INSERT') AS can_insert,
       pg_catalog.has_table_privilege(roles.rolname, objects.relation_oid, 'UPDATE') AS can_update,
       pg_catalog.has_table_privilege(roles.rolname, objects.relation_oid, 'DELETE') AS can_delete,
       pg_catalog.has_table_privilege(roles.rolname, objects.relation_oid, 'TRUNCATE') AS can_truncate
FROM objects CROSS JOIN roles
ORDER BY objects.schema_name, objects.relation_name, roles.rolname;

-- Q10C. Focused effective column privileges for migrations 008/010. Missing
-- relations/columns return NULL flags, so this query also helps verify absence.
-- NULL does not mean false and does not assess RLS.
WITH targets(schema_name, relation_name, column_name) AS (
  VALUES ('public','profiles','role'),
         ('public','tourist_details','preferences_confirmed'),
         ('public','tourist_details','preferences_confirmed_at')
), objects AS (
  SELECT t.schema_name, t.relation_name, t.column_name,
         pg_catalog.to_regclass(format('%I.%I', t.schema_name, t.relation_name)) AS relation_oid
  FROM targets AS t
), attributes AS (
  SELECT objects.*,
         a.attnum
  FROM objects
  LEFT JOIN pg_catalog.pg_attribute AS a
    ON a.attrelid = objects.relation_oid
   AND a.attname = objects.column_name
   AND a.attnum > 0 AND NOT a.attisdropped
)
SELECT schema_name, relation_name, column_name,
       relation_oid IS NOT NULL AS relation_visible,
       attnum IS NOT NULL AS column_visible,
       CASE WHEN relation_oid IS NULL OR attnum IS NULL THEN NULL
            ELSE pg_catalog.has_column_privilege('anon', relation_oid, attnum, 'INSERT') END AS anon_insert,
       CASE WHEN relation_oid IS NULL OR attnum IS NULL THEN NULL
            ELSE pg_catalog.has_column_privilege('anon', relation_oid, attnum, 'UPDATE') END AS anon_update,
       CASE WHEN relation_oid IS NULL OR attnum IS NULL THEN NULL
            ELSE pg_catalog.has_column_privilege('authenticated', relation_oid, attnum, 'INSERT') END AS authenticated_insert,
       CASE WHEN relation_oid IS NULL OR attnum IS NULL THEN NULL
            ELSE pg_catalog.has_column_privilege('authenticated', relation_oid, attnum, 'UPDATE') END AS authenticated_update
FROM attributes
ORDER BY relation_name, column_name;

-- Q10D. Relevant function signatures, SECURITY DEFINER state, and effective
-- EXECUTE grants. No function is invoked by this query.
SELECT n.nspname AS function_schema,
       p.proname AS function_name,
       pg_catalog.pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       p.prosecdef AS security_definer,
       role.rolname AS checked_role,
       pg_catalog.has_function_privilege(role.rolname, p.oid, 'EXECUTE') AS can_execute
FROM pg_catalog.pg_proc AS p
JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
CROSS JOIN (VALUES ('anon'), ('authenticated'), ('service_role')) AS role(rolname)
WHERE (n.nspname = 'public' AND p.proname IN (
         'confirm_no_category_preferences', 'save_itinerary_draft',
         'remove_itinerary_draft', 'save_tourism_circuit'))
    OR (n.nspname = 'samal_nav_private' AND p.proname = 'is_tourism_circuit_administrator')
ORDER BY n.nspname, p.proname, identity_arguments, role.rolname;

-- Q11A. Discover the deployed migration-history relation and its columns.
-- Do not assume a history table/schema or repair/insert migration records.
SELECT table_schema, table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema IN ('supabase_migrations', 'public')
  AND table_name ~* '(schema_migrations|migration_history|migrations)'
ORDER BY table_schema, table_name, ordinal_position;

-- Q11B. OPTIONAL follow-up only after Q11A confirms this exact relation and
-- columns. Duplicate historical version 002 is deliberately shown, not fixed.
-- SELECT version, name
-- FROM supabase_migrations.schema_migrations
-- WHERE version IN ('002', '007', '008', '009', '010')
-- ORDER BY version, name;


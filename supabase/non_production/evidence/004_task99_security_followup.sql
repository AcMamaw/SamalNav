-- Task 99: minimal MAIN follow-up for security implementation readiness.
-- OWNER-RUN ONLY in the confirmed MAIN SQL Editor using read-only access.
-- This file is SELECT-only. Do not use migration tooling or db push.
--
-- Prerequisites: Task 98 Q11 confirmed supabase_migrations.schema_migrations
-- (version text, name text); Task 98 Q1 confirmed the named application
-- relations. Query results expose function source and schema metadata; keep
-- them within the authorized project team and redact any embedded secrets.
-- No query proves actual JWT/PostgREST exploitability. That requires separate
-- non-production authorization and negative-write tests, never MAIN writes.

-- Q12. Definitions, ownership, SECURITY DEFINER/search_path, ACL and effective
-- EXECUTE rights for role/profile/review/security routines, plus all trigger
-- functions attached to relevant deployed tables. This captures routines
-- absent from Task 98 Q10D and does not invoke them.
WITH trigger_functions AS (
  SELECT DISTINCT t.tgfoid AS function_oid
  FROM pg_catalog.pg_trigger AS t
  JOIN pg_catalog.pg_class AS c ON c.oid = t.tgrelid
  JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
  WHERE NOT t.tgisinternal
    AND ((n.nspname = 'auth' AND c.relname = 'users')
      OR (n.nspname = 'public' AND c.relname IN (
        'profiles', 'tourist_details', 'establishments', 'reviews',
        'itinerary_drafts', 'tourism_circuits', 'tourism_circuit_destinations'
      )))
), targets AS (
  SELECT p.oid AS function_oid
  FROM pg_catalog.pg_proc AS p
  JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
  WHERE n.nspname IN ('public', 'samal_nav_private')
    AND p.proname ~* '(role|profile|review|preference|itinerary_draft|tourism_circuit|handle_new_user)'
  UNION
  SELECT function_oid FROM trigger_functions
)
SELECT n.nspname AS function_schema,
       p.proname AS function_name,
       pg_catalog.pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_catalog.pg_get_userbyid(p.proowner) AS owner_name,
       l.lanname AS language,
       p.prosecdef AS security_definer,
       p.proconfig AS function_settings,
       p.proacl AS function_acl,
       pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
       pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_can_execute,
       pg_catalog.has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role_can_execute,
       pg_catalog.pg_get_functiondef(p.oid) AS function_definition
FROM targets AS target
JOIN pg_catalog.pg_proc AS p ON p.oid = target.function_oid
JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
JOIN pg_catalog.pg_language AS l ON l.oid = p.prolang
ORDER BY n.nspname, p.proname, identity_arguments;

-- Q13. Effective per-column privileges for all columns in sensitive/profile
-- and integrity tables. Also reports table ownership and RLS state. Effective
-- column checks include table-level grants; they distinguish no-column rows
-- from denied access and complement, rather than repeat, Task 98 Q10C.
WITH targets AS (
  SELECT n.nspname, c.relname, c.oid, c.relowner,
         c.relrowsecurity, c.relforcerowsecurity,
         a.attnum, a.attname
  FROM pg_catalog.pg_class AS c
  JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
  JOIN pg_catalog.pg_attribute AS a ON a.attrelid = c.oid
  WHERE n.nspname = 'public'
    AND c.relname IN ('profiles', 'tourist_details', 'establishments', 'reviews')
    AND c.relkind IN ('r', 'p')
    AND a.attnum > 0 AND NOT a.attisdropped
), roles AS (
  SELECT rolname FROM pg_catalog.pg_roles
  WHERE rolname IN ('anon', 'authenticated', 'service_role')
)
SELECT target.nspname AS schema_name,
       target.relname AS table_name,
       pg_catalog.pg_get_userbyid(target.relowner) AS table_owner,
       target.relrowsecurity AS rls_enabled,
       target.relforcerowsecurity AS rls_forced,
       target.attnum AS column_position,
       target.attname AS column_name,
       role.rolname AS checked_role,
       pg_catalog.has_column_privilege(role.rolname, target.oid, target.attnum, 'SELECT') AS can_select,
       pg_catalog.has_column_privilege(role.rolname, target.oid, target.attnum, 'INSERT') AS can_insert,
       pg_catalog.has_column_privilege(role.rolname, target.oid, target.attnum, 'UPDATE') AS can_update,
       pg_catalog.has_column_privilege(role.rolname, target.oid, target.attnum, 'REFERENCES') AS can_reference
FROM targets AS target
CROSS JOIN roles AS role
ORDER BY target.relname, target.attnum, role.rolname;

-- Q14. Full deployed migration ledger, not just Task 98's filtered versions.
-- Q11 confirmed this relation and these columns. Do not insert, delete, or
-- repair ledger rows based on this output.
SELECT version, name
FROM supabase_migrations.schema_migrations
ORDER BY version, name;

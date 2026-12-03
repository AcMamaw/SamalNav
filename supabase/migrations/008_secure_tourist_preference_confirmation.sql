-- LOCAL DRAFT ONLY — NOT APPROVED FOR DEPLOYMENT.
--
-- Corrective implementation for explicit no-category-preference confirmation.
-- This migration must not be applied until a database owner verifies the live
-- tourist_details schema, all role memberships/effective ACLs, RLS policies,
-- ownership, the already-applied state of migration 007, and migration history.
-- It intentionally fails closed when required roles/RLS/privilege assumptions
-- are not met. Do not use `supabase db push` to test this draft.

BEGIN;

DO $draft_role$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'samal_nav_preference_confirmation_executor'
  ) THEN
    EXECUTE 'CREATE ROLE samal_nav_preference_confirmation_executor '
         || 'NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT '
         || 'NOREPLICATION NOBYPASSRLS';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'anon')
     OR NOT EXISTS (
       SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'authenticated'
     )
     OR NOT EXISTS (
       SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'service_role'
     ) THEN
    RAISE EXCEPTION
      'Deployment prerequisite not met: expected Supabase API roles are absent.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'samal_nav_preference_confirmation_executor'
      AND NOT rolcanlogin
      AND NOT rolsuper
      AND NOT rolbypassrls
  ) THEN
    RAISE EXCEPTION
      'Confirmation executor role must be NOLOGIN, NOSUPERUSER, NOBYPASSRLS.';
  END IF;

  IF pg_catalog.to_regclass('public.tourist_details') IS NULL THEN
    RAISE EXCEPTION 'Deployment prerequisite not met: public.tourist_details is absent.';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_class c
    WHERE c.oid = 'public.tourist_details'::regclass
      AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION
      'Deployment prerequisite not met: tourist_details RLS must already be enabled.';
  END IF;

  IF pg_catalog.pg_has_role(
       'authenticated',
       'samal_nav_preference_confirmation_executor',
       'MEMBER'
     )
     OR pg_catalog.pg_has_role(
       'anon',
       'samal_nav_preference_confirmation_executor',
       'MEMBER'
     )
     OR pg_catalog.pg_has_role(
       'service_role',
       'samal_nav_preference_confirmation_executor',
       'MEMBER'
     ) THEN
    RAISE EXCEPTION
      'API roles must not be members of the confirmation executor role.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members m
    WHERE m.member = (
      SELECT oid FROM pg_catalog.pg_roles
      WHERE rolname = 'samal_nav_preference_confirmation_executor'
    )
  ) THEN
    RAISE EXCEPTION
      'Confirmation executor must not inherit or SET ROLE to another role.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members m
    JOIN pg_catalog.pg_roles member_role ON member_role.oid = m.member
    WHERE m.roleid = (
      SELECT oid FROM pg_catalog.pg_roles
      WHERE rolname = 'samal_nav_preference_confirmation_executor'
    )
      AND member_role.rolname IN ('anon', 'authenticated', 'service_role', 'authenticator')
  ) THEN
    RAISE EXCEPTION
      'An API role must not be able to SET ROLE to the confirmation executor.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_roles r ON r.oid = c.relowner
    WHERE c.oid = 'public.tourist_details'::regclass
      AND r.rolname = 'samal_nav_preference_confirmation_executor'
  ) THEN
    RAISE EXCEPTION
      'Confirmation executor must not own tourist_details or bypass its RLS.';
  END IF;
END;
$draft_role$;

-- Remove direct table/column grants for API roles. Column-level grants below
-- restore only fields used by ordinary profile writes. If inherited grants
-- remain effective, the verification block aborts the transaction; resolve
-- those memberships/grants only after inspecting the deployed ACLs.
-- service_role intentionally remains a privileged trusted-server role; its
-- service key must never be exposed to clients. It is not granted RPC EXECUTE.
REVOKE INSERT, UPDATE ON TABLE public.tourist_details
  FROM PUBLIC, anon, authenticated;
REVOKE INSERT (preferences_confirmed, preferences_confirmed_at)
  ON TABLE public.tourist_details FROM PUBLIC, anon, authenticated;
REVOKE UPDATE (preferences_confirmed, preferences_confirmed_at)
  ON TABLE public.tourist_details FROM PUBLIC, anon, authenticated;

-- Matches the current application INSERT and PATCH payloads. Confirm every
-- named column and any other deployed client write path before deployment.
GRANT INSERT (user_id) ON TABLE public.tourist_details TO authenticated;
GRANT UPDATE (
  budget_min,
  budget_max,
  available_hours_per_day,
  trip_duration_days,
  preferred_categories,
  current_lat,
  current_lng,
  number_of_tourists,
  children_count,
  elders_count
) ON TABLE public.tourist_details TO authenticated;

-- Privilege checks are effective checks, including inherited role grants.
DO $effective_privileges$
BEGIN
  IF pg_catalog.has_table_privilege(
       'authenticated', 'public.tourist_details', 'INSERT'
     )
     OR pg_catalog.has_table_privilege(
       'authenticated', 'public.tourist_details', 'UPDATE'
     )
     OR pg_catalog.has_column_privilege(
       'authenticated', 'public.tourist_details',
       'preferences_confirmed', 'INSERT'
     )
     OR pg_catalog.has_column_privilege(
       'authenticated', 'public.tourist_details',
       'preferences_confirmed_at', 'INSERT'
     )
     OR pg_catalog.has_column_privilege(
       'authenticated', 'public.tourist_details',
       'preferences_confirmed', 'UPDATE'
     )
     OR pg_catalog.has_column_privilege(
       'authenticated', 'public.tourist_details',
       'preferences_confirmed_at', 'UPDATE'
     ) THEN
    RAISE EXCEPTION
      'Effective authenticated INSERT/UPDATE access to protected confirmation fields remains.';
  END IF;

  IF pg_catalog.has_column_privilege(
       'anon', 'public.tourist_details',
       'preferences_confirmed', 'INSERT'
     )
     OR pg_catalog.has_column_privilege(
       'anon', 'public.tourist_details',
       'preferences_confirmed_at', 'INSERT'
     )
     OR pg_catalog.has_column_privilege(
       'anon', 'public.tourist_details',
       'preferences_confirmed', 'UPDATE'
     )
     OR pg_catalog.has_column_privilege(
       'anon', 'public.tourist_details',
       'preferences_confirmed_at', 'UPDATE'
     ) THEN
    RAISE EXCEPTION 'Effective anon access to protected confirmation fields remains.';
  END IF;
END;
$effective_privileges$;

GRANT USAGE ON SCHEMA public, auth
  TO samal_nav_preference_confirmation_executor;
GRANT EXECUTE ON FUNCTION auth.uid()
  TO samal_nav_preference_confirmation_executor;
GRANT SELECT (user_id, preferred_categories)
  ON TABLE public.tourist_details
  TO samal_nav_preference_confirmation_executor;
GRANT UPDATE (preferred_categories, preferences_confirmed, preferences_confirmed_at)
  ON TABLE public.tourist_details
  TO samal_nav_preference_confirmation_executor;

-- This dedicated policy does not replace or broaden authenticated-user policy.
-- Existing restrictive policies and the live table's policy composition must
-- be reviewed before deployment; this policy scopes the executor to auth.uid().
DROP POLICY IF EXISTS tourist_details_preference_confirmation_executor_select
  ON public.tourist_details;
CREATE POLICY tourist_details_preference_confirmation_executor_select
  ON public.tourist_details
  FOR SELECT TO samal_nav_preference_confirmation_executor
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS tourist_details_preference_confirmation_executor_update
  ON public.tourist_details;
CREATE POLICY tourist_details_preference_confirmation_executor_update
  ON public.tourist_details
  FOR UPDATE TO samal_nav_preference_confirmation_executor
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Unchanged category arrays preserve confirmation. A real category change
-- invalidates it. Ordinary inserts always start unconfirmed, even if an
-- elevated writer supplies confirmation values.
CREATE OR REPLACE FUNCTION public.normalize_tourist_preference_confirmation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $trigger$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.preferences_confirmed := FALSE;
    NEW.preferences_confirmed_at := NULL;
  ELSIF OLD.preferred_categories IS DISTINCT FROM NEW.preferred_categories THEN
    NEW.preferences_confirmed := FALSE;
    NEW.preferences_confirmed_at := NULL;
  END IF;
  RETURN NEW;
END;
$trigger$;

DROP TRIGGER IF EXISTS tourist_details_normalize_preference_confirmation
  ON public.tourist_details;
CREATE TRIGGER tourist_details_normalize_preference_confirmation
  BEFORE INSERT OR UPDATE OF preferred_categories
  ON public.tourist_details
  FOR EACH ROW
  EXECUTE FUNCTION public.normalize_tourist_preference_confirmation();

-- Prior confirmation values were client-writable under the previous contract
-- and therefore have no trustworthy confirmation provenance. Reset them once
-- during correction; callers can re-confirm no-preference through the RPC.
-- This is a deployment-time data change. A database owner must review and
-- explicitly approve this reset before applying the migration to any deployed
-- or shared database.
UPDATE public.tourist_details
SET preferences_confirmed = FALSE,
    preferences_confirmed_at = NULL
WHERE preferences_confirmed IS DISTINCT FROM FALSE
   OR preferences_confirmed_at IS NOT NULL;

-- Zero arguments: caller identity comes only from auth.uid(). The two updates
-- are one PostgreSQL function transaction. The first triggers invalidation;
-- the second confirms the explicit no-preference state using database time.
CREATE OR REPLACE FUNCTION public.confirm_no_category_preferences()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rpc$
DECLARE
  v_caller uuid := auth.uid();
  v_updated_user_id uuid;
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.tourist_details
  SET preferred_categories = '{}'
  WHERE user_id = v_caller
  RETURNING user_id INTO v_updated_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'No planning profile exists for the authenticated user.'
      USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.tourist_details
  SET preferences_confirmed = TRUE,
      preferences_confirmed_at = pg_catalog.clock_timestamp()
  WHERE user_id = v_caller;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The planning profile could not be confirmed.'
      USING ERRCODE = 'P0002';
  END IF;
END;
$rpc$;

-- PostgreSQL requires CREATE on the schema to transfer function ownership.
-- Grant it only for the ownership change, then remove it before commit.
GRANT CREATE ON SCHEMA public
  TO samal_nav_preference_confirmation_executor;
ALTER FUNCTION public.confirm_no_category_preferences()
  OWNER TO samal_nav_preference_confirmation_executor;
REVOKE CREATE ON SCHEMA public
  FROM samal_nav_preference_confirmation_executor;
REVOKE ALL ON FUNCTION public.confirm_no_category_preferences()
  FROM PUBLIC, anon, service_role, authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_no_category_preferences()
  TO authenticated;

REVOKE ALL ON FUNCTION public.normalize_tourist_preference_confirmation()
  FROM PUBLIC, anon, service_role, authenticated;

DO $rpc_privileges$
BEGIN
  IF pg_catalog.has_function_privilege(
       'anon', 'public.confirm_no_category_preferences()', 'EXECUTE'
     )
     OR pg_catalog.has_function_privilege(
       'service_role', 'public.confirm_no_category_preferences()', 'EXECUTE'
     )
     OR NOT pg_catalog.has_function_privilege(
       'authenticated', 'public.confirm_no_category_preferences()', 'EXECUTE'
     ) THEN
    RAISE EXCEPTION
      'RPC effective EXECUTE privileges do not match authenticated-only policy.';
  END IF;
END;
$rpc_privileges$;

COMMIT;

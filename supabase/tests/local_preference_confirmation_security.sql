-- Disposable local-only integration checks.
-- Prerequisite: in a fresh PostgreSQL database, run the fixture at
-- supabase/tests/fixtures/preference_confirmation_baseline.sql, then apply
-- supabase/migrations/008_secure_tourist_preference_confirmation.sql, then run
-- this file with psql -v ON_ERROR_STOP=1. This is not a MAIN migration test.

BEGIN;

DO $checks$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc p
    WHERE p.oid = 'public.confirm_no_category_preferences()'::regprocedure
      AND p.pronargs = 0
  ) THEN
    RAISE EXCEPTION 'confirmation RPC must have zero arguments';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'samal_nav_preference_confirmation_executor'
      AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls
  ) THEN
    RAISE EXCEPTION 'confirmation executor role is not restricted';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_class
    WHERE oid = 'public.tourist_details'::regclass AND relrowsecurity
  ) THEN
    RAISE EXCEPTION 'RLS is not enabled on tourist_details';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE preferences_confirmed
       OR preferences_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'legacy untrusted confirmations were not reset';
  END IF;
  IF pg_catalog.has_function_privilege(
       'anon', 'public.confirm_no_category_preferences()', 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'anon must not execute confirmation RPC';
  END IF;
  IF NOT pg_catalog.has_function_privilege(
       'authenticated', 'public.confirm_no_category_preferences()', 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'authenticated must execute confirmation RPC';
  END IF;
  IF pg_catalog.has_function_privilege(
       'service_role', 'public.confirm_no_category_preferences()', 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'service_role must not use the client confirmation RPC';
  END IF;
  IF pg_catalog.has_column_privilege(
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
    RAISE EXCEPTION 'authenticated can directly write confirmation fields';
  END IF;
  IF NOT pg_catalog.has_column_privilege(
       'service_role', 'public.tourist_details',
       'preferences_confirmed', 'UPDATE'
     ) THEN
    RAISE EXCEPTION 'fixture expects service_role to remain privileged';
  END IF;
END;
$checks$;

-- Unauthenticated RPC calls must fail even if a test claim is absent.
SET LOCAL ROLE anon;
DO $anonymous_call$
BEGIN
  BEGIN
    PERFORM public.confirm_no_category_preferences();
    RAISE EXCEPTION 'unauthenticated RPC unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$anonymous_call$;
RESET ROLE;

-- A caller can hold the authenticated SQL role but still has no user identity
-- without a JWT subject; the RPC itself must reject that case.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '', true);
DO $missing_subject$
BEGIN
  BEGIN
    PERFORM public.confirm_no_category_preferences();
    RAISE EXCEPTION 'RPC without auth.uid unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$missing_subject$;
RESET ROLE;

-- Authenticated ordinary insert can supply only user_id; confirmation starts
-- false/null. The fixture GUC simulates a verified PostgREST JWT claim only in
-- this disposable test database; it is not an application authorization rule.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true
);
INSERT INTO public.tourist_details (user_id)
VALUES ('10000000-0000-4000-8000-000000000003');
DO $insert_state$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = auth.uid()
      AND (preferences_confirmed OR preferences_confirmed_at IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'ordinary inserted profile must start unconfirmed';
  END IF;
END;
$insert_state$;

-- Authenticated attempts to set either protected column fail at the ACL layer.
DO $direct_write$
BEGIN
  BEGIN
    UPDATE public.tourist_details SET preferences_confirmed = true
    WHERE user_id = auth.uid();
    RAISE EXCEPTION 'direct confirmation UPDATE unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    INSERT INTO public.tourist_details (user_id, preferences_confirmed)
    VALUES (auth.uid(), true);
    RAISE EXCEPTION 'direct confirmation INSERT unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$direct_write$;

-- The function has no arguments, operates on the JWT caller's row, clears the
-- array, and produces a database timestamp. Another user's row is invisible.
SELECT public.confirm_no_category_preferences();
DO $confirmed_state$
DECLARE v_timestamp timestamptz;
BEGIN
  SELECT preferences_confirmed_at INTO v_timestamp
  FROM public.tourist_details WHERE user_id = auth.uid();
  IF NOT FOUND OR v_timestamp IS NULL THEN
    RAISE EXCEPTION 'confirmation timestamp was not persisted';
  END IF;
  IF v_timestamp < pg_catalog.transaction_timestamp()
     OR v_timestamp > pg_catalog.clock_timestamp() THEN
    RAISE EXCEPTION 'timestamp is outside the database transaction time window';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = auth.uid()
      AND preferred_categories = '{}'::text[]
      AND preferences_confirmed
      AND preferences_confirmed_at = v_timestamp
  ) THEN
    RAISE EXCEPTION 'no-preference confirmation state was not persisted';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = '10000000-0000-4000-8000-000000000002'
  ) THEN
    RAISE EXCEPTION 'caller can read a different tourist profile';
  END IF;
END;
$confirmed_state$;

-- Unchanged category updates and unrelated edits preserve valid confirmation.
DO $remember_timestamp$
DECLARE v_timestamp timestamptz;
BEGIN
  SELECT preferences_confirmed_at INTO v_timestamp
  FROM public.tourist_details WHERE user_id = auth.uid();
  UPDATE public.tourist_details SET preferred_categories = '{}'
  WHERE user_id = auth.uid();
  UPDATE public.tourist_details SET budget_max = 1234
  WHERE user_id = auth.uid();
  IF NOT EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = auth.uid()
      AND preferences_confirmed
      AND preferences_confirmed_at = v_timestamp
  ) THEN
    RAISE EXCEPTION 'unchanged/unrelated update lost confirmation';
  END IF;
END;
$remember_timestamp$;

-- A real preference change invalidates confirmation; empty/null by itself
-- never restores confirmation.
UPDATE public.tourist_details
SET preferred_categories = ARRAY['museum']::text[]
WHERE user_id = auth.uid();
DO $invalidated$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = auth.uid()
      AND (preferences_confirmed OR preferences_confirmed_at IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'changed preferences must invalidate confirmation';
  END IF;
END;
$invalidated$;
UPDATE public.tourist_details
SET preferred_categories = NULL
WHERE user_id = auth.uid();
DO $null_unconfirmed$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = auth.uid()
      AND (preferences_confirmed OR preferences_confirmed_at IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'null preferences must not establish confirmation';
  END IF;
END;
$null_unconfirmed$;

DO $missing_profile$
BEGIN
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000099', true
  );
  BEGIN
    PERFORM public.confirm_no_category_preferences();
    RAISE EXCEPTION 'confirmation without a profile unexpectedly succeeded';
  EXCEPTION WHEN no_data_found THEN
    NULL;
  END;
  PERFORM pg_catalog.set_config(
    'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true
  );
END;
$missing_profile$;

-- Simulate an error after the RPC has cleared categories. PostgreSQL must roll
-- back both updates in the function call atomically.
RESET ROLE;
UPDATE public.tourist_details
SET preferred_categories = ARRAY['rollback-check']::text[],
    preferences_confirmed = false,
    preferences_confirmed_at = NULL
WHERE user_id = '10000000-0000-4000-8000-000000000003';
CREATE FUNCTION public.test_reject_confirmation() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.preferences_confirmed THEN
    RAISE EXCEPTION 'synthetic failure for atomicity test' USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER test_reject_confirmation
  BEFORE UPDATE OF preferences_confirmed ON public.tourist_details
  FOR EACH ROW EXECUTE FUNCTION public.test_reject_confirmation();
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true
);
DO $rollback_test$
BEGIN
  BEGIN
    PERFORM public.confirm_no_category_preferences();
    RAISE EXCEPTION 'synthetic confirmation failure did not occur';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    NULL;
  END;
END;
$rollback_test$;
RESET ROLE;
DROP TRIGGER test_reject_confirmation ON public.tourist_details;
DROP FUNCTION public.test_reject_confirmation();
DO $rollback_state$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = '10000000-0000-4000-8000-000000000003'
      AND preferred_categories = ARRAY['rollback-check']::text[]
      AND NOT preferences_confirmed
      AND preferences_confirmed_at IS NULL
  ) THEN
    RAISE EXCEPTION 'failed RPC did not roll back its earlier category clear';
  END IF;
END;
$rollback_state$;

DO $other_row_unchanged$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.tourist_details
    WHERE user_id = '10000000-0000-4000-8000-000000000002'
      AND preferred_categories = ARRAY['museum']::text[]
      AND NOT preferences_confirmed
      AND preferences_confirmed_at IS NULL
  ) THEN
    RAISE EXCEPTION 'confirmation operation changed another tourist row';
  END IF;
END;
$other_row_unchanged$;

ROLLBACK;

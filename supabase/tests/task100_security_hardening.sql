-- Run only on a fresh disposable PostgreSQL 17-compatible database:
--   1. psql -v ON_ERROR_STOP=1 -f supabase/tests/fixtures/task100_security_baseline.sql
--   2. psql -v ON_ERROR_STOP=1 -f supabase/migrations/008_secure_tourist_preference_confirmation.sql
--   3. psql -v ON_ERROR_STOP=1 -f supabase/non_production/migrations/202612060001_task100_security_hardening.sql
--   4. psql -v ON_ERROR_STOP=1 -f supabase/migrations/009_server_persisted_itinerary_drafts.sql
--   5. psql -v ON_ERROR_STOP=1 -f supabase/migrations/010_tourism_circuit_catalog.sql
--   6. psql -v ON_ERROR_STOP=1 -f supabase/tests/task100_security_hardening.sql
-- Never run against MAIN/shared databases. Synthetic data only.

BEGIN;

DO $catalog_and_acl_checks$
BEGIN
  IF pg_catalog.has_column_privilege('authenticated','public.profiles','role','INSERT')
     OR pg_catalog.has_column_privilege('authenticated','public.profiles','role','UPDATE')
     OR pg_catalog.has_column_privilege('anon','public.profiles','role','UPDATE') THEN
    RAISE EXCEPTION 'Client can write profiles.role';
  END IF;
  IF pg_catalog.has_table_privilege('authenticated','public.profiles','TRUNCATE')
     OR pg_catalog.has_table_privilege('anon','public.profiles','TRUNCATE')
     OR pg_catalog.has_table_privilege('authenticated','public.establishments','TRUNCATE')
     OR pg_catalog.has_table_privilege('authenticated','public.reviews','TRUNCATE') THEN
    RAISE EXCEPTION 'Ordinary API role retains destructive TRUNCATE';
  END IF;
  IF pg_catalog.has_column_privilege('authenticated','public.tourist_details',
      'preferences_confirmed','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.tourist_details',
      'preferences_confirmed_at','UPDATE') THEN
    RAISE EXCEPTION 'Client can write confirmation fields';
  END IF;
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='public_profiles'
      AND column_name IN ('email','phone','role','preferences','budget','fcm_token')
  ) THEN
    RAISE EXCEPTION 'Public profile projection contains a private field';
  END IF;
  IF pg_catalog.has_column_privilege('authenticated','public.establishments',
      'is_verified','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.establishments',
      'owner_id','UPDATE') THEN
    RAISE EXCEPTION 'Establishment owner can modify protected ownership/verification fields';
  END IF;
  IF pg_catalog.has_column_privilege('authenticated','public.reviews','stars','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.reviews','review_text','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.reviews_legacy','rating','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.reviews_legacy','comment','UPDATE') THEN
    RAISE EXCEPTION 'Client can directly modify review content';
  END IF;
  IF pg_catalog.has_function_privilege('anon','public.admin_assign_user_role(uuid,text)','EXECUTE')
     OR NOT pg_catalog.has_function_privilege('authenticated',
         'public.admin_assign_user_role(uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Role assignment RPC ACL is incorrect';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    WHERE p.oid='public.admin_assign_user_role(uuid,text)'::regprocedure
      AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""']::text[]
      AND pg_catalog.pg_get_userbyid(p.proowner)='samal_nav_role_assignment_executor'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    WHERE p.oid='public.handle_new_user()'::regprocedure
      AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""']::text[]
      AND pg_catalog.pg_get_userbyid(p.proowner)='samal_nav_signup_executor'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    WHERE p.oid='public.current_user_role()'::regprocedure
      AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""']::text[]
      AND pg_catalog.pg_get_userbyid(p.proowner)='samal_nav_role_lookup_executor'
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles AS r
    WHERE r.rolname LIKE 'samal_nav_%_executor'
      AND (r.rolcanlogin OR r.rolsuper OR r.rolbypassrls)
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members AS m
    JOIN pg_catalog.pg_roles AS r ON r.oid=m.roleid OR r.oid=m.member
    WHERE r.rolname LIKE 'samal_nav_%_executor'
  ) THEN
    RAISE EXCEPTION 'Privileged function ownership/search_path or executor-role isolation is incorrect';
  END IF;
  IF pg_catalog.has_function_privilege('anon',
      'public.confirm_no_category_preferences()','EXECUTE')
     OR NOT pg_catalog.has_function_privilege('authenticated',
      'public.confirm_no_category_preferences()','EXECUTE') THEN
    RAISE EXCEPTION 'Explicit confirmation RPC ACL is incorrect';
  END IF;
END;
$catalog_and_acl_checks$;

-- Registration role metadata must not elevate the newly created account.
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('10000000-0000-4000-8000-000000000099','metadata@example.test',
  '{"role":"super_admin","display_name":"Metadata User"}');
DO $registration_check$
BEGIN
  IF (SELECT role FROM public.profiles
      WHERE id='10000000-0000-4000-8000-000000000099') <> 'tourist' THEN
    RAISE EXCEPTION 'Untrusted registration role metadata was honored';
  END IF;
END;
$registration_check$;

-- Anonymous users cannot read private profile columns, but can use the
-- intentionally limited display-name projection.
SET LOCAL ROLE anon;
DO $anonymous_profile_check$
DECLARE v_count integer;
BEGIN
  BEGIN
    PERFORM email FROM public.profiles LIMIT 1;
    RAISE EXCEPTION 'Anonymous private profile read unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  SELECT count(*) INTO v_count FROM public.public_profiles
    WHERE id='10000000-0000-4000-8000-000000000002';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Anonymous safe profile projection is unavailable'; END IF;
END;
$anonymous_profile_check$;
RESET ROLE;

-- The app's post-signup tourist-profile upsert may update only its own public
-- contact/profile fields; omitting role must leave the trigger-assigned role.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000099',true);
INSERT INTO public.profiles(id,email,display_name)
VALUES ('10000000-0000-4000-8000-000000000099','metadata@example.test','Updated Name')
ON CONFLICT (id) DO UPDATE SET email=EXCLUDED.email,display_name=EXCLUDED.display_name;
DO $post_signup_upsert$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.profiles
    WHERE id='10000000-0000-4000-8000-000000000099'
      AND role='tourist' AND display_name='Updated Name') THEN
    RAISE EXCEPTION 'Post-signup profile upsert changed role or did not update own fields';
  END IF;
END;
$post_signup_upsert$;
RESET ROLE;

-- Tourist can edit their own ordinary fields, cannot alter own/other role, and
-- cannot read another user's private profile data. Public names remain visible.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000001',true);
UPDATE public.profiles SET display_name='Tourist Updated'
WHERE id='10000000-0000-4000-8000-000000000001';
DO $tourist_checks$
DECLARE v_count integer;
BEGIN
  BEGIN
    UPDATE public.profiles SET role='super_admin'
    WHERE id='10000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Self role update unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.profiles SET role='administrator'
    WHERE id='10000000-0000-4000-8000-000000000002';
    RAISE EXCEPTION 'Other-user role update unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.admin_assign_user_role(
      '10000000-0000-4000-8000-000000000002','administrator');
    RAISE EXCEPTION 'Tourist role-assignment RPC unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  SELECT count(*) INTO v_count FROM public.profiles
    WHERE id='10000000-0000-4000-8000-000000000002';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Tourist read another private profile row'; END IF;
  SELECT count(*) INTO v_count FROM public.public_profiles
    WHERE id='10000000-0000-4000-8000-000000000002' AND display_name='Tourist Two';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Public display-name projection is unavailable'; END IF;
  BEGIN
    UPDATE public.tourist_details SET preferences_confirmed=true,
      preferences_confirmed_at=pg_catalog.clock_timestamp()
    WHERE user_id='10000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Direct preference confirmation unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$tourist_checks$;

-- Explicit no-category confirmation remains available through the 008 RPC and
-- uses the database timestamp. It is not inferred from an ordinary profile edit.
SELECT public.confirm_no_category_preferences();
DO $confirmed$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.tourist_details
    WHERE user_id='10000000-0000-4000-8000-000000000001'
      AND preferences_confirmed IS TRUE AND preferences_confirmed_at IS NOT NULL) THEN
    RAISE EXCEPTION 'Authorized explicit confirmation did not persist';
  END IF;
END;
$confirmed$;
RESET ROLE;

-- Owner profile edits work, but ownership transfer and self-verification fail.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000005',true);
UPDATE public.establishments SET name='Owner Edited Name'
WHERE id='20000000-0000-4000-8000-000000000001';
DO $establishment_checks$
BEGIN
  BEGIN
    UPDATE public.establishments SET is_verified=true
    WHERE id='20000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Owner self-verification unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.admin_set_establishment_verification(
      '20000000-0000-4000-8000-000000000001',true);
    RAISE EXCEPTION 'Owner verification RPC unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.establishments SET owner_id='10000000-0000-4000-8000-000000000001'
    WHERE id='20000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Owner transfer unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$establishment_checks$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000001',true);
UPDATE public.establishments SET name='Unauthorized Edit'
WHERE id='20000000-0000-4000-8000-000000000001';
DO $other_owner_check$
BEGIN
  IF (SELECT name FROM public.establishments
      WHERE id='20000000-0000-4000-8000-000000000001') IS NOT NULL THEN
    RAISE EXCEPTION 'Non-owner read another establishment base row';
  END IF;
END;
$other_owner_check$;
RESET ROLE;

-- Protected review content cannot be edited directly; the existing helpful
-- counter behavior remains available via the controlled increment function.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000001',true);
DO $review_checks$
BEGIN
  BEGIN
    UPDATE public.reviews SET stars=1 WHERE id='30000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Review rating edit unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.reviews_legacy SET comment='tampered'
    WHERE id='50000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Legacy review edit unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.reviews SET helpful_yes=helpful_yes+100
    WHERE id='30000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Direct helpfulness edit unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.increment_review_helpful(
    '30000000-0000-4000-8000-000000000001',true);
  INSERT INTO public.reviews(tourist_id,destination_id,stars,review_text)
  VALUES (auth.uid(),'40000000-0000-4000-8000-000000000001',
    5,'Own synthetic submission');
END;
$review_checks$;
RESET ROLE;

-- Existing super-admin role management and the administrator verification
-- operation remain available only to their authorized persisted roles.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000004',true);
SELECT public.admin_assign_user_role(
  '10000000-0000-4000-8000-000000000002','administrator');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000003',true);
SELECT public.admin_set_establishment_verification(
  '20000000-0000-4000-8000-000000000001',true);
RESET ROLE;

ROLLBACK;

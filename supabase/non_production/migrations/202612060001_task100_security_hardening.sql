-- Task 100 local security-hardening candidate.
-- NOT in Supabase CLI's migration discovery directory. Do not apply remotely.
-- Intended only for a disposable PostgreSQL 17/Supabase-compatible rehearsal
-- after the deployed baseline has been reconciled. This migration is additive
-- relative to the existing schema; it does not reset preference data or touch
-- migration history.

BEGIN;

DO $preflight$
DECLARE
  v_role record;
  v_required text[][] := ARRAY[
    ARRAY['public','profiles'], ARRAY['public','establishments'],
    ARRAY['public','reviews'], ARRAY['public','reviews_legacy'],
    ARRAY['public','tourist_details'], ARRAY['auth','users']
  ];
  v_item text[];
BEGIN
  IF current_setting('server_version_num')::integer < 150000 THEN
    RAISE EXCEPTION 'Task 100 requires PostgreSQL 15+ (target: PostgreSQL 17.11).';
  END IF;
  FOREACH v_item SLICE 1 IN ARRAY v_required LOOP
    IF pg_catalog.to_regclass(format('%I.%I', v_item[1], v_item[2])) IS NULL THEN
      RAISE EXCEPTION 'Task 100 baseline missing relation %.%', v_item[1], v_item[2];
    END IF;
  END LOOP;
  IF pg_catalog.to_regprocedure('auth.uid()') IS NULL THEN
    RAISE EXCEPTION 'Task 100 requires auth.uid().';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='profiles'
      AND column_name IN ('id','role','display_name','email','username','phone')
    GROUP BY table_schema, table_name
    HAVING count(DISTINCT column_name)=6
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='tourist_details'
      AND column_name IN ('user_id','preferred_categories',
        'preferences_confirmed','preferences_confirmed_at')
    GROUP BY table_schema, table_name
    HAVING count(DISTINCT column_name)=4
  ) THEN
    RAISE EXCEPTION 'Task 100 profile/preference columns do not match the reviewed contract.';
  END IF;
  SELECT r.rolsuper, r.rolbypassrls INTO v_role
  FROM pg_catalog.pg_roles AS r WHERE r.rolname = current_user;
  IF NOT COALESCE(v_role.rolsuper, false) THEN
    RAISE EXCEPTION 'Run the rehearsal as the controlled PostgreSQL superuser.';
  END IF;
END;
$preflight$;

-- Narrow SECURITY DEFINER ownership. API roles are never members of these
-- NOLOGIN/NOBYPASSRLS roles; each role receives only fields used by its RPC.
DO $executor_roles$
DECLARE v_name text;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'samal_nav_role_lookup_executor',
    'samal_nav_signup_executor',
    'samal_nav_role_assignment_executor',
    'samal_nav_establishment_verification_executor',
    'samal_nav_review_counter_executor'
  ] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname=v_name) THEN
      EXECUTE format(
        'CREATE ROLE %I NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE '
        || 'NOINHERIT NOREPLICATION NOBYPASSRLS', v_name
      );
    END IF;
    IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname=v_name
               AND (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls))
       OR EXISTS (
         SELECT 1 FROM pg_catalog.pg_auth_members AS m
         WHERE m.member=(SELECT oid FROM pg_catalog.pg_roles WHERE rolname=v_name)
            OR m.roleid=(SELECT oid FROM pg_catalog.pg_roles WHERE rolname=v_name)
       ) THEN
      RAISE EXCEPTION 'Security executor % has unsafe role attributes or membership.',v_name;
    END IF;
  END LOOP;
END;
$executor_roles$;
GRANT USAGE ON SCHEMA public,auth TO
  samal_nav_role_lookup_executor, samal_nav_signup_executor,
  samal_nav_role_assignment_executor, samal_nav_establishment_verification_executor,
  samal_nav_review_counter_executor;
GRANT EXECUTE ON FUNCTION auth.uid() TO
  samal_nav_role_lookup_executor, samal_nav_signup_executor,
  samal_nav_role_assignment_executor, samal_nav_establishment_verification_executor;

-- Task 99 found column-level grants as well as table grants. Clear both for
-- ordinary API roles before restoring the reviewed application projections.
DO $clear_column_grants$
DECLARE
  v_table text;
  v_column text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['profiles','establishments','reviews',
                                  'reviews_legacy','tourist_details'] LOOP
    FOR v_column IN
      SELECT a.attname FROM pg_catalog.pg_attribute AS a
      WHERE a.attrelid = format('public.%I',v_table)::regclass
        AND a.attnum > 0 AND NOT a.attisdropped
    LOOP
      EXECUTE format(
        'REVOKE ALL (%I) ON TABLE public.%I FROM PUBLIC, anon, authenticated',
        v_column, v_table
      );
    END LOOP;
  END LOOP;
END;
$clear_column_grants$;

-- Replace role resolution with a fixed-path, authenticated-only helper. Role
-- data is read from the protected profile row; user metadata is never trusted.
CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT COALESCE((SELECT p.role FROM public.profiles AS p
                   WHERE p.id = auth.uid()), 'tourist');
$function$;
REVOKE ALL ON FUNCTION public.current_user_role() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.current_user_role() TO
  authenticated, service_role, samal_nav_role_assignment_executor,
  samal_nav_establishment_verification_executor;

-- Signup always provisions the least-privileged tourist role. Metadata may
-- still supply a display name but cannot choose an application role.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.profiles (id, email, display_name, role)
  VALUES (
    NEW.id, NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'display_name',
             pg_catalog.split_part(COALESCE(NEW.email, ''), '@', 1)),
    'tourist'
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated, service_role;
GRANT CREATE ON SCHEMA public TO samal_nav_role_lookup_executor, samal_nav_signup_executor;
ALTER FUNCTION public.current_user_role() OWNER TO samal_nav_role_lookup_executor;
ALTER FUNCTION public.handle_new_user() OWNER TO samal_nav_signup_executor;
REVOKE CREATE ON SCHEMA public FROM samal_nav_role_lookup_executor, samal_nav_signup_executor;
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Replace all profile policies so permissive legacy policies cannot OR around
-- the private-row boundary. Public names are exposed separately below.
DO $drop_profile_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_catalog.pg_policies
           WHERE schemaname='public' AND tablename='profiles'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.profiles', p.policyname);
  END LOOP;
END;
$drop_profile_policies$;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY profiles_private_select ON public.profiles
  FOR SELECT TO authenticated
  USING (id = auth.uid() OR public.current_user_role() = 'super_admin');
CREATE POLICY profiles_self_insert ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY profiles_self_update ON public.profiles
  FOR UPDATE TO authenticated USING (id = auth.uid()) WITH CHECK (id = auth.uid());
CREATE POLICY profiles_admin_update ON public.profiles
  FOR UPDATE TO authenticated
  USING (public.current_user_role() = 'super_admin')
  WITH CHECK (public.current_user_role() = 'super_admin');
CREATE POLICY profiles_role_lookup_select ON public.profiles
  FOR SELECT TO samal_nav_role_lookup_executor USING (id=auth.uid());
CREATE POLICY profiles_role_assignment_executor_select ON public.profiles
  FOR SELECT TO samal_nav_role_assignment_executor
  USING (public.current_user_role()='super_admin');
CREATE POLICY profiles_signup_executor_insert ON public.profiles
  FOR INSERT TO samal_nav_signup_executor WITH CHECK (true);
CREATE POLICY profiles_role_assignment_executor_update ON public.profiles
  FOR UPDATE TO samal_nav_role_assignment_executor
  USING (public.current_user_role()='super_admin')
  WITH CHECK (public.current_user_role()='super_admin');

REVOKE ALL ON TABLE public.profiles FROM PUBLIC, anon, authenticated;
REVOKE INSERT (role), UPDATE (role) ON TABLE public.profiles
  FROM PUBLIC, anon, authenticated;
GRANT SELECT (id, display_name, email, username, phone, role)
  ON TABLE public.profiles TO authenticated;
GRANT INSERT (id, email, display_name, username, phone)
  ON TABLE public.profiles TO authenticated;
GRANT UPDATE (email, display_name, username, phone)
  ON TABLE public.profiles TO authenticated;
DO $optional_profile_columns$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public'
             AND table_name='profiles' AND column_name='mfa_email_enabled') THEN
    EXECUTE 'GRANT SELECT (mfa_email_enabled) ON TABLE public.profiles TO authenticated';
    EXECUTE 'GRANT UPDATE (mfa_email_enabled) ON TABLE public.profiles TO authenticated';
  END IF;
END;
$optional_profile_columns$;
GRANT SELECT (id,role) ON TABLE public.profiles TO samal_nav_role_lookup_executor;
GRANT INSERT (id,email,display_name,role) ON TABLE public.profiles TO samal_nav_signup_executor;
GRANT UPDATE (role) ON TABLE public.profiles TO samal_nav_role_assignment_executor;
GRANT SELECT (id) ON TABLE public.profiles TO samal_nav_role_assignment_executor;

-- Safe public projection. The view has no email, phone, role, preference,
-- budget, notification token, or location fields.
CREATE OR REPLACE VIEW public.public_profiles
  WITH (security_barrier = true, security_invoker = false)
AS SELECT id, display_name FROM public.profiles;
REVOKE ALL ON public.public_profiles FROM PUBLIC;
GRANT SELECT ON public.public_profiles TO anon, authenticated;

-- Only an authenticated super-admin can assign one of the application's
-- existing role values. Existing role rows are not rewritten or demoted.
CREATE OR REPLACE FUNCTION public.admin_assign_user_role(p_user_id uuid, p_role text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() <> 'super_admin' THEN
    RAISE EXCEPTION 'Super-admin authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_user_id IS NULL OR p_role NOT IN
     ('tourist','establishment','administrator','super_admin') THEN
    RAISE EXCEPTION 'A supported user and role are required.' USING ERRCODE='22023';
  END IF;
  UPDATE public.profiles SET role=p_role WHERE id=p_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profile was not found.' USING ERRCODE='P0002';
  END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_assign_user_role(uuid,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_assign_user_role(uuid,text) TO authenticated;
GRANT CREATE ON SCHEMA public TO samal_nav_role_assignment_executor;
ALTER FUNCTION public.admin_assign_user_role(uuid,text)
  OWNER TO samal_nav_role_assignment_executor;
REVOKE CREATE ON SCHEMA public FROM samal_nav_role_assignment_executor;

-- Establishment owners may edit public business details, but cannot transfer
-- ownership or self-verify. Existing is_verified values are preserved.
DO $drop_establishment_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_catalog.pg_policies
           WHERE schemaname='public' AND tablename='establishments'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.establishments', p.policyname);
  END LOOP;
END;
$drop_establishment_policies$;
ALTER TABLE public.establishments ENABLE ROW LEVEL SECURITY;
CREATE POLICY establishments_owner_select ON public.establishments
  FOR SELECT TO authenticated USING (
    owner_id=auth.uid() OR public.current_user_role() IN ('administrator','super_admin')
  );
CREATE POLICY establishments_owner_insert ON public.establishments
  FOR INSERT TO authenticated WITH CHECK (
    owner_id = auth.uid() OR public.current_user_role() = 'super_admin'
  );
CREATE POLICY establishments_owner_update ON public.establishments
  FOR UPDATE TO authenticated USING (
    owner_id = auth.uid() OR public.current_user_role() IN ('administrator','super_admin')
  ) WITH CHECK (
    owner_id = auth.uid() OR public.current_user_role() IN ('administrator','super_admin')
  );
CREATE POLICY establishments_verification_executor_update ON public.establishments
  FOR UPDATE TO samal_nav_establishment_verification_executor
  USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY establishments_verification_executor_select ON public.establishments
  FOR SELECT TO samal_nav_establishment_verification_executor
  USING (public.current_user_role() IN ('administrator','super_admin'));
REVOKE ALL ON TABLE public.establishments FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,name,description,address,lat,lng,category,category_id,is_verified)
  ON TABLE public.establishments TO anon, authenticated;
GRANT SELECT (id,owner_id,name,description,address,lat,lng,category,category_id,
              contact_phone,is_verified)
  ON TABLE public.establishments TO authenticated;
GRANT INSERT (owner_id,name,description,address,lat,lng,category,category_id,contact_phone)
  ON TABLE public.establishments TO authenticated;
GRANT UPDATE (name,description,address,lat,lng,category,category_id,contact_phone)
  ON TABLE public.establishments TO authenticated;

-- Public directory projection mirrors the existing directory query's fields;
-- it deliberately does not infer publication/accreditation eligibility.
CREATE OR REPLACE VIEW public.public_establishments
  WITH (security_barrier = true, security_invoker = false)
AS SELECT id,name,description,address,lat,lng,category,category_id,is_verified
   FROM public.establishments;
REVOKE ALL ON public.public_establishments FROM PUBLIC;
GRANT SELECT ON public.public_establishments TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_establishment_verification(
  p_establishment_id uuid, p_is_verified boolean
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin') THEN
    RAISE EXCEPTION 'Administrator authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_establishment_id IS NULL OR p_is_verified IS NULL THEN
    RAISE EXCEPTION 'An establishment and verification state are required.' USING ERRCODE='22023';
  END IF;
  UPDATE public.establishments SET is_verified=p_is_verified WHERE id=p_establishment_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Establishment was not found.' USING ERRCODE='P0002';
  END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_set_establishment_verification(uuid,boolean)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_establishment_verification(uuid,boolean)
  TO authenticated;
GRANT SELECT (id) ON TABLE public.establishments
  TO samal_nav_establishment_verification_executor;
GRANT UPDATE (is_verified) ON TABLE public.establishments
  TO samal_nav_establishment_verification_executor;
GRANT CREATE ON SCHEMA public TO samal_nav_establishment_verification_executor;
ALTER FUNCTION public.admin_set_establishment_verification(uuid,boolean)
  OWNER TO samal_nav_establishment_verification_executor;
REVOKE CREATE ON SCHEMA public FROM samal_nav_establishment_verification_executor;

-- Protect both review stores from direct content/count edits. Existing helpful
-- voting remains available through narrowly scoped counter RPCs with the same
-- yes/no increment behavior; no one-vote rule is introduced here.
DO $drop_review_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT schemaname, tablename, policyname FROM pg_catalog.pg_policies
           WHERE schemaname='public' AND tablename IN ('reviews','reviews_legacy')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END;
$drop_review_policies$;
ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reviews_legacy ENABLE ROW LEVEL SECURITY;
CREATE POLICY reviews_public_read ON public.reviews FOR SELECT TO anon,authenticated USING (true);
CREATE POLICY reviews_owner_insert ON public.reviews FOR INSERT TO authenticated
  WITH CHECK (tourist_id=auth.uid());
CREATE POLICY reviews_counter_executor_update ON public.reviews
  FOR UPDATE TO samal_nav_review_counter_executor USING (true) WITH CHECK (true);
CREATE POLICY reviews_counter_executor_select ON public.reviews
  FOR SELECT TO samal_nav_review_counter_executor USING (true);
CREATE POLICY reviews_legacy_public_read ON public.reviews_legacy
  FOR SELECT TO anon,authenticated USING (true);
CREATE POLICY reviews_legacy_insert ON public.reviews_legacy
  FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY reviews_legacy_counter_executor_update ON public.reviews_legacy
  FOR UPDATE TO samal_nav_review_counter_executor USING (true) WITH CHECK (true);
CREATE POLICY reviews_legacy_counter_executor_select ON public.reviews_legacy
  FOR SELECT TO samal_nav_review_counter_executor USING (true);
REVOKE ALL ON TABLE public.reviews, public.reviews_legacy FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,tourist_id,destination_id,establishment_id,stars,review_text,created_at,
              helpful_yes,helpful_no) ON TABLE public.reviews TO anon,authenticated;
GRANT INSERT (tourist_id,destination_id,establishment_id,stars,review_text)
  ON TABLE public.reviews TO authenticated;
GRANT SELECT (id,place_name,author_name,rating,comment,helpful_yes,helpful_no,date_string,created_at)
  ON TABLE public.reviews_legacy TO anon,authenticated;
GRANT INSERT (place_name,author_name,rating,comment,date_string)
  ON TABLE public.reviews_legacy TO authenticated;

CREATE OR REPLACE FUNCTION public.increment_review_helpful(review_id uuid, is_yes boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF review_id IS NULL OR is_yes IS NULL THEN
    RAISE EXCEPTION 'A review and vote direction are required.' USING ERRCODE='22023';
  END IF;
  IF is_yes THEN
    UPDATE public.reviews SET helpful_yes=helpful_yes+1 WHERE id=review_id;
  ELSE
    UPDATE public.reviews SET helpful_no=helpful_no+1 WHERE id=review_id;
  END IF;
  IF NOT FOUND THEN RAISE EXCEPTION 'Review was not found.' USING ERRCODE='P0002'; END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.increment_review_helpful(uuid,boolean)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.increment_review_helpful(uuid,boolean) TO anon,authenticated;
GRANT SELECT (id,helpful_yes,helpful_no) ON TABLE public.reviews,public.reviews_legacy
  TO samal_nav_review_counter_executor;
GRANT UPDATE (helpful_yes,helpful_no)
  ON TABLE public.reviews,public.reviews_legacy
  TO samal_nav_review_counter_executor;
GRANT CREATE ON SCHEMA public TO samal_nav_review_counter_executor;
ALTER FUNCTION public.increment_review_helpful(uuid,boolean)
  OWNER TO samal_nav_review_counter_executor;
ALTER FUNCTION public.increment_legacy_review_helpful(uuid,boolean)
  OWNER TO samal_nav_review_counter_executor;
REVOKE CREATE ON SCHEMA public FROM samal_nav_review_counter_executor;

CREATE OR REPLACE FUNCTION public.increment_legacy_review_helpful(review_id uuid, is_yes boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF review_id IS NULL OR is_yes IS NULL THEN
    RAISE EXCEPTION 'A review and vote direction are required.' USING ERRCODE='22023';
  END IF;
  IF is_yes THEN
    UPDATE public.reviews_legacy SET helpful_yes=helpful_yes+1 WHERE id=review_id;
  ELSE
    UPDATE public.reviews_legacy SET helpful_no=helpful_no+1 WHERE id=review_id;
  END IF;
  IF NOT FOUND THEN RAISE EXCEPTION 'Review was not found.' USING ERRCODE='P0002'; END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.increment_legacy_review_helpful(uuid,boolean)
  FROM PUBLIC, service_role;
GRANT EXECUTE ON FUNCTION public.increment_legacy_review_helpful(uuid,boolean)
  TO anon,authenticated;

-- The normalizer is trigger-only; API callers must not invoke it directly.
REVOKE ALL ON FUNCTION public.normalize_tourist_preference_confirmation()
  FROM PUBLIC, anon, authenticated, service_role;

-- Revoke direct API writes to tourist_details, then restore the exact ordinary
-- profile fields used by migration 008. Confirmation stays server-controlled;
-- this script performs no data reset and does not duplicate the 008 RPC.
DO $drop_preference_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname, cmd FROM pg_catalog.pg_policies
           WHERE schemaname='public' AND tablename='tourist_details'
             AND policyname NOT LIKE 'tourist_details_preference_confirmation_executor_%'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.tourist_details', p.policyname);
  END LOOP;
END;
$drop_preference_policies$;
ALTER TABLE public.tourist_details ENABLE ROW LEVEL SECURITY;
CREATE POLICY tourist_details_owner_select ON public.tourist_details
  FOR SELECT TO authenticated USING (user_id=auth.uid());
CREATE POLICY tourist_details_owner_insert ON public.tourist_details
  FOR INSERT TO authenticated WITH CHECK (user_id=auth.uid());
CREATE POLICY tourist_details_owner_update ON public.tourist_details
  FOR UPDATE TO authenticated USING (user_id=auth.uid()) WITH CHECK (user_id=auth.uid());
REVOKE ALL ON TABLE public.tourist_details FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.tourist_details TO authenticated;
GRANT INSERT (user_id) ON TABLE public.tourist_details TO authenticated;
GRANT UPDATE (budget_min,budget_max,available_hours_per_day,trip_duration_days,
              preferred_categories,current_lat,current_lng,number_of_tourists,
              children_count,elders_count)
  ON TABLE public.tourist_details TO authenticated;
REVOKE INSERT (preferences_confirmed,preferences_confirmed_at),
       UPDATE (preferences_confirmed,preferences_confirmed_at)
  ON TABLE public.tourist_details FROM PUBLIC,anon,authenticated;

-- ACL assertions include effective/inherited privileges and ensure the 010
-- role-write preflight can pass. No grants are made to client roles implicitly.
DO $security_assertions$
BEGIN
  IF pg_catalog.has_column_privilege('anon','public.profiles','role','INSERT')
     OR pg_catalog.has_column_privilege('anon','public.profiles','role','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.profiles','role','INSERT')
     OR pg_catalog.has_column_privilege('authenticated','public.profiles','role','UPDATE') THEN
    RAISE EXCEPTION 'Effective client role-write privilege remains.';
  END IF;
  IF pg_catalog.has_column_privilege('anon','public.tourist_details','preferences_confirmed','INSERT')
     OR pg_catalog.has_column_privilege('anon','public.tourist_details','preferences_confirmed','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.tourist_details','preferences_confirmed','INSERT')
     OR pg_catalog.has_column_privilege('authenticated','public.tourist_details','preferences_confirmed','UPDATE')
     OR pg_catalog.has_column_privilege('anon','public.tourist_details','preferences_confirmed_at','INSERT')
     OR pg_catalog.has_column_privilege('anon','public.tourist_details','preferences_confirmed_at','UPDATE')
     OR pg_catalog.has_column_privilege('authenticated','public.tourist_details','preferences_confirmed_at','INSERT')
     OR pg_catalog.has_column_privilege('authenticated','public.tourist_details','preferences_confirmed_at','UPDATE') THEN
    RAISE EXCEPTION 'Effective client confirmation-write privilege remains.';
  END IF;
  IF pg_catalog.has_table_privilege('anon','public.profiles','TRUNCATE')
     OR pg_catalog.has_table_privilege('authenticated','public.profiles','TRUNCATE')
     OR pg_catalog.has_table_privilege('anon','public.establishments','TRUNCATE')
     OR pg_catalog.has_table_privilege('authenticated','public.establishments','TRUNCATE')
     OR pg_catalog.has_table_privilege('anon','public.reviews','TRUNCATE')
     OR pg_catalog.has_table_privilege('authenticated','public.reviews','TRUNCATE') THEN
    RAISE EXCEPTION 'Client TRUNCATE privilege remains.';
  END IF;
  IF pg_catalog.has_function_privilege('anon','public.admin_assign_user_role(uuid,text)','EXECUTE')
     OR NOT pg_catalog.has_function_privilege('authenticated','public.admin_assign_user_role(uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Role assignment RPC ACL is incorrect.';
  END IF;
END;
$security_assertions$;

NOTIFY pgrst, 'reload schema';
COMMIT;

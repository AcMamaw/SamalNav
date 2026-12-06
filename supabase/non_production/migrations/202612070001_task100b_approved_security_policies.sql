-- Task 100B local candidate: approved security policies SEC-D01..D11.
-- NOT in Supabase CLI's migration discovery directory. Do not apply remotely.
-- Rehearse only after Task 100, 009, and 010 on a disposable synthetic DB.
-- This candidate intentionally fails closed on conflicting username data.

BEGIN;

DO $preflight$
BEGIN
  IF current_setting('server_version_num')::integer < 150000 THEN
    RAISE EXCEPTION 'Task 100B requires PostgreSQL 15+.';
  END IF;
  IF to_regclass('public.profiles') IS NULL
     OR to_regclass('public.establishments') IS NULL
     OR to_regclass('public.reviews') IS NULL
     OR to_regclass('public.reviews_legacy') IS NULL
     OR to_regclass('public.destinations') IS NULL
     OR to_regclass('public.location_verifications') IS NULL
     OR to_regclass('public.tourist_details') IS NULL
     OR to_regclass('auth.users') IS NULL
     OR to_regprocedure('auth.uid()') IS NULL THEN
    RAISE EXCEPTION 'Task 100B baseline is incomplete; apply the reviewed local sequence first.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema='public' AND table_name='profiles' AND column_name='username')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema='public' AND table_name='profiles' AND column_name='role')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema='public' AND table_name='establishments' AND column_name='owner_id')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema='public' AND table_name='destinations' AND column_name='is_active')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema='public' AND table_name='destinations' AND column_name='is_verified') THEN
    RAISE EXCEPTION 'Task 100B required profile or eligibility columns are absent.';
  END IF;
  IF EXISTS (
    SELECT lower(username) FROM public.profiles
    WHERE username IS NOT NULL GROUP BY lower(username) HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Username collision preflight failed; resolve collisions manually before rehearsal.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE username IS NOT NULL
             AND username !~ '^[A-Za-z0-9_.]{4,30}$') THEN
    RAISE EXCEPTION 'Invalid existing username preflight failed; do not auto-rename accounts.';
  END IF;
END;
$preflight$;

-- Small append-only security decision trail. It stores no credentials or OTPs.
CREATE TABLE IF NOT EXISTS public.security_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  actor_id uuid,
  target_id uuid,
  action text NOT NULL,
  old_value jsonb,
  new_value jsonb,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE public.security_audit_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.security_audit_events FROM PUBLIC, anon, authenticated, service_role;

DO $executor_role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='samal_nav_security_workflow_executor') THEN
    CREATE ROLE samal_nav_security_workflow_executor NOLOGIN NOSUPERUSER NOCREATEDB
      NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='samal_nav_security_workflow_executor'
             AND (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls))
     OR EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r
                ON r.oid=m.member OR r.oid=m.roleid
                WHERE r.rolname='samal_nav_security_workflow_executor') THEN
    RAISE EXCEPTION 'Task 100B security executor must be isolated, NOLOGIN and non-bypass.';
  END IF;
END;
$executor_role$;
GRANT USAGE ON SCHEMA public,auth TO samal_nav_security_workflow_executor;
GRANT EXECUTE ON FUNCTION auth.uid() TO samal_nav_security_workflow_executor;
GRANT EXECUTE ON FUNCTION public.current_user_role() TO samal_nav_security_workflow_executor;
GRANT CREATE ON SCHEMA public TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.task100b_has_aal2()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $function$
  SELECT COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb->>'aal' = 'aal2',
    false
  );
$function$;
REVOKE ALL ON FUNCTION public.task100b_has_aal2() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.task100b_has_aal2() TO samal_nav_security_workflow_executor;
GRANT INSERT ON public.security_audit_events TO samal_nav_security_workflow_executor;
GRANT USAGE,SELECT ON SEQUENCE public.security_audit_events_id_seq TO samal_nav_security_workflow_executor;
CREATE POLICY security_audit_executor_insert ON public.security_audit_events
  FOR INSERT TO samal_nav_security_workflow_executor WITH CHECK (true);

-- SEC-D01: support multiple establishments per owner; existing ownership and
-- verification values remain unchanged. Conflicting pending applications are
-- prevented per applicant and per establishment name (case-insensitive).
DO $owner_unique$
DECLARE c record;
BEGIN
  FOR c IN
    SELECT con.conname
    FROM pg_catalog.pg_constraint AS con
    WHERE con.conrelid='public.establishments'::regclass AND con.contype='u'
      AND (SELECT array_agg(a.attname ORDER BY k.ordinality)
           FROM unnest(con.conkey) WITH ORDINALITY k(attnum,ordinality)
           JOIN pg_catalog.pg_attribute a ON a.attrelid=con.conrelid AND a.attnum=k.attnum)
          = ARRAY['owner_id']::name[]
  LOOP
    EXECUTE format('ALTER TABLE public.establishments DROP CONSTRAINT %I', c.conname);
  END LOOP;
END;
$owner_unique$;
CREATE INDEX IF NOT EXISTS establishments_owner_id_idx ON public.establishments(owner_id);

CREATE TABLE IF NOT EXISTS public.establishment_owner_applications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  applicant_id uuid NOT NULL REFERENCES auth.users(id),
  establishment_name text NOT NULL CHECK (length(btrim(establishment_name)) > 0),
  application_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  decided_by uuid REFERENCES auth.users(id),
  decided_at timestamptz,
  decision_reason text,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK ((status='pending' AND decided_by IS NULL AND decided_at IS NULL)
      OR (status<>'pending' AND decided_by IS NOT NULL AND decided_at IS NOT NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS establishment_owner_one_pending_application
  ON public.establishment_owner_applications(applicant_id) WHERE status='pending';
CREATE UNIQUE INDEX IF NOT EXISTS establishment_name_one_pending_application
  ON public.establishment_owner_applications(lower(btrim(establishment_name))) WHERE status='pending';
ALTER TABLE public.establishment_owner_applications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS owner_application_select ON public.establishment_owner_applications;
CREATE POLICY owner_application_select ON public.establishment_owner_applications
  FOR SELECT TO authenticated USING (applicant_id=auth.uid() OR public.current_user_role() IN ('administrator','super_admin'));
REVOKE ALL ON public.establishment_owner_applications FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.establishment_owner_applications TO authenticated;
GRANT SELECT,INSERT,UPDATE ON public.establishment_owner_applications TO samal_nav_security_workflow_executor;
CREATE POLICY owner_application_executor_insert ON public.establishment_owner_applications
  FOR INSERT TO samal_nav_security_workflow_executor WITH CHECK (applicant_id=auth.uid());
CREATE POLICY owner_application_executor_review ON public.establishment_owner_applications
  FOR SELECT TO samal_nav_security_workflow_executor
  USING (applicant_id=auth.uid() OR public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY owner_application_executor_decide ON public.establishment_owner_applications
  FOR UPDATE TO samal_nav_security_workflow_executor
  USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));

CREATE OR REPLACE FUNCTION public.submit_establishment_owner_application(
  p_establishment_name text, p_application_data jsonb
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_establishment_name IS NULL
     OR length(btrim(p_establishment_name))=0
     OR p_application_data IS NULL OR jsonb_typeof(p_application_data)<>'object' THEN
    RAISE EXCEPTION 'A signed-in applicant and complete application are required.' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.establishment_owner_applications(applicant_id,establishment_name,application_data)
  VALUES(auth.uid(),btrim(p_establishment_name),p_application_data) RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.submit_establishment_owner_application(text,jsonb) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.submit_establishment_owner_application(text,jsonb) TO authenticated;
ALTER FUNCTION public.submit_establishment_owner_application(text,jsonb)
  OWNER TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.decide_establishment_owner_application(
  p_application_id uuid, p_approve boolean, p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_application public.establishment_owner_applications%ROWTYPE;
DECLARE v_old_role text;
DECLARE v_lat double precision;
DECLARE v_lng double precision;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role()<>'administrator'
     OR NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 Tourism Office Administrator authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_application_id IS NULL OR p_approve IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Application, decision, and reason are required.' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_application FROM public.establishment_owner_applications
    WHERE id=p_application_id AND status='pending' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Pending application not found.' USING ERRCODE='P0002'; END IF;
  SELECT role INTO v_old_role FROM public.profiles WHERE id=v_application.applicant_id FOR UPDATE;
  IF p_approve AND v_old_role IN ('administrator','super_admin') THEN
    RAISE EXCEPTION 'Administrative accounts require a separate reviewed ownership decision.' USING ERRCODE='42501';
  END IF;
  IF p_approve THEN
    IF NULLIF(btrim(v_application.application_data->>'address'),'') IS NULL
       OR NULLIF(btrim(v_application.application_data->>'category'),'') IS NULL THEN
      RAISE EXCEPTION 'Approved application must include address and category evidence.' USING ERRCODE='22023';
    END IF;
    BEGIN
      IF v_application.application_data ? 'lat' THEN v_lat := (v_application.application_data->>'lat')::double precision; END IF;
      IF v_application.application_data ? 'lng' THEN v_lng := (v_application.application_data->>'lng')::double precision; END IF;
    EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
      RAISE EXCEPTION 'Application coordinates are invalid.' USING ERRCODE='22023';
    END;
    IF (v_lat IS NULL) <> (v_lng IS NULL)
       OR v_lat IN ('Infinity'::float8,'-Infinity'::float8,'NaN'::float8)
       OR v_lng IN ('Infinity'::float8,'-Infinity'::float8,'NaN'::float8) THEN
      RAISE EXCEPTION 'Coordinates must be a finite pair or both absent.' USING ERRCODE='22023';
    END IF;
  END IF;
  UPDATE public.establishment_owner_applications
    SET status=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
        decided_by=auth.uid(), decided_at=clock_timestamp(), decision_reason=btrim(p_reason)
    WHERE id=p_application_id;
  IF p_approve THEN
    UPDATE public.profiles SET role='establishment' WHERE id=v_application.applicant_id;
    INSERT INTO public.establishments(
      id,owner_id,name,description,address,lat,lng,category,is_verified,is_active,is_published
    ) VALUES (
      gen_random_uuid(),v_application.applicant_id,v_application.establishment_name,
      NULLIF(v_application.application_data->>'description',''),
      btrim(v_application.application_data->>'address'),v_lat,v_lng,
      btrim(v_application.application_data->>'category'),false,false,false
    );
  END IF;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
  VALUES(auth.uid(),v_application.applicant_id,'establishment_owner_application_decision',
    jsonb_build_object('role',v_old_role,'application_status','pending'),
    jsonb_build_object('role',CASE WHEN p_approve THEN 'establishment' ELSE v_old_role END,
      'application_status',CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END),btrim(p_reason));
END;
$function$;
REVOKE ALL ON FUNCTION public.decide_establishment_owner_application(uuid,boolean,text) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.decide_establishment_owner_application(uuid,boolean,text) TO authenticated;
ALTER FUNCTION public.decide_establishment_owner_application(uuid,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

-- SEC-D02/D03: application-level role changes cannot create, remove, or
-- replace super-admins. Those operations remain controlled DB-owner work.
DROP FUNCTION IF EXISTS public.admin_assign_user_role(uuid,text);
CREATE FUNCTION public.admin_assign_user_role(p_user_id uuid, p_role text, p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_old_role text;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role()<>'super_admin'
     OR NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 SuperAdmin authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_user_id IS NULL OR p_role NOT IN ('tourist','establishment','administrator')
     OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Supported role, target, and an audit reason are required.' USING ERRCODE='22023';
  END IF;
  SELECT role INTO v_old_role FROM public.profiles WHERE id=p_user_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Profile not found.' USING ERRCODE='P0002'; END IF;
  IF v_old_role='super_admin' THEN
    RAISE EXCEPTION 'SuperAdmin provisioning and revocation require controlled database-owner action.' USING ERRCODE='42501';
  END IF;
  UPDATE public.profiles SET role=p_role WHERE id=p_user_id;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
  VALUES(auth.uid(),p_user_id,'role_change',jsonb_build_object('role',v_old_role),
    jsonb_build_object('role',p_role),btrim(p_reason));
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_assign_user_role(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.admin_assign_user_role(uuid,text,text) TO authenticated;
GRANT SELECT ON public.profiles TO samal_nav_security_workflow_executor;
GRANT UPDATE (role) ON public.profiles TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_profile_role_select ON public.profiles
  FOR SELECT TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY security_workflow_profile_role_update ON public.profiles
  FOR UPDATE TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
ALTER FUNCTION public.admin_assign_user_role(uuid,text,text)
  OWNER TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.prevent_last_super_admin_removal()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = ''
AS $function$
BEGIN
  IF OLD.role='super_admin' AND NEW.role IS DISTINCT FROM OLD.role
     AND (SELECT count(*) FROM public.profiles WHERE role='super_admin') <= 1 THEN
    RAISE EXCEPTION 'The final SuperAdmin cannot be removed.' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$function$;
DROP TRIGGER IF EXISTS profiles_last_super_admin_guard ON public.profiles;
CREATE TRIGGER profiles_last_super_admin_guard BEFORE UPDATE OF role ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.prevent_last_super_admin_removal();

-- SEC-D04/D08: reviews are unpublished until explicitly moderated. The
-- public profile projection contains only display_name and picture, and only
-- for authors of explicitly published, eligible reviews.
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS publication_state text NOT NULL DEFAULT 'pending'
  CHECK (publication_state IN ('pending','published','hidden'));
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS moderated_by uuid REFERENCES auth.users(id);
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS moderated_at timestamptz;
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS moderation_reason text;
CREATE INDEX IF NOT EXISTS reviews_published_author_idx ON public.reviews(tourist_id) WHERE publication_state='published';

DO $review_read_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='reviews'
  LOOP EXECUTE format('DROP POLICY %I ON public.reviews',p.policyname); END LOOP;
  FOR p IN SELECT policyname FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='reviews_legacy'
  LOOP EXECUTE format('DROP POLICY %I ON public.reviews_legacy',p.policyname); END LOOP;
END;
$review_read_policies$;
CREATE POLICY reviews_public_published_select ON public.reviews FOR SELECT TO anon,authenticated USING (publication_state='published');
CREATE POLICY reviews_admin_moderation_select ON public.reviews FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY reviews_owner_insert_pending ON public.reviews FOR INSERT TO authenticated
  WITH CHECK (tourist_id=auth.uid() AND publication_state='pending');
CREATE POLICY reviews_legacy_admin_select ON public.reviews_legacy FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('administrator','super_admin'));
ALTER TABLE public.reviews_legacy ADD COLUMN IF NOT EXISTS moderation_state text NOT NULL DEFAULT 'visible'
  CHECK (moderation_state IN ('visible','hidden'));
ALTER TABLE public.reviews_legacy ADD COLUMN IF NOT EXISTS moderated_by uuid REFERENCES auth.users(id);
ALTER TABLE public.reviews_legacy ADD COLUMN IF NOT EXISTS moderated_at timestamptz;
ALTER TABLE public.reviews_legacy ADD COLUMN IF NOT EXISTS moderation_reason text;
REVOKE ALL ON public.reviews, public.reviews_legacy FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,tourist_id,destination_id,establishment_id,stars,review_text,created_at,helpful_yes,helpful_no,publication_state)
  ON public.reviews TO anon,authenticated;
GRANT INSERT (tourist_id,destination_id,establishment_id,stars,review_text) ON public.reviews TO authenticated;
GRANT SELECT (id,place_name,author_name,rating,comment,helpful_yes,helpful_no,date_string,created_at)
  ON public.reviews_legacy TO authenticated;
GRANT SELECT (moderation_state,moderated_by,moderated_at,moderation_reason)
  ON public.reviews_legacy TO authenticated;

CREATE OR REPLACE VIEW public.public_published_reviews
  WITH (security_barrier=true,security_invoker=false)
AS SELECT r.id,r.tourist_id,r.destination_id,r.establishment_id,r.stars,r.review_text,r.created_at
   FROM public.reviews AS r
   JOIN public.destinations AS d ON d.id=r.destination_id AND d.is_active IS TRUE AND d.is_verified IS TRUE
   WHERE r.publication_state='published';
REVOKE ALL ON public.public_published_reviews FROM PUBLIC;
GRANT SELECT ON public.public_published_reviews TO anon,authenticated;
CREATE OR REPLACE VIEW public.public_legacy_reviews
  WITH (security_barrier=true,security_invoker=false)
AS SELECT id,place_name,author_name,rating,comment,
          helpful_yes AS historical_helpful_yes,
          helpful_no AS historical_helpful_no,date_string,created_at
   FROM public.reviews_legacy WHERE moderation_state='visible';
REVOKE ALL ON public.public_legacy_reviews FROM PUBLIC;
GRANT SELECT ON public.public_legacy_reviews TO anon,authenticated;
CREATE OR REPLACE VIEW public.public_profiles
  WITH (security_barrier=true,security_invoker=false)
AS SELECT p.id,p.display_name,
          COALESCE(to_jsonb(p)->>'profile_image_url',to_jsonb(p)->>'avatar_url') AS profile_image_url
   FROM public.profiles p
   WHERE EXISTS (SELECT 1 FROM public.public_published_reviews r WHERE r.tourist_id=p.id);
REVOKE ALL ON public.public_profiles FROM PUBLIC;
GRANT SELECT ON public.public_profiles TO anon,authenticated;

CREATE OR REPLACE FUNCTION public.moderate_review(p_review_id uuid,p_publish boolean,p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_review_id IS NULL OR p_publish IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Review, moderation outcome, and reason are required.' USING ERRCODE='22023';
  END IF;
  UPDATE public.reviews SET publication_state=CASE WHEN p_publish THEN 'published' ELSE 'hidden' END,
    moderated_by=auth.uid(),moderated_at=clock_timestamp(),moderation_reason=btrim(p_reason)
    WHERE id=p_review_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Review not found.' USING ERRCODE='P0002'; END IF;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,new_value,reason)
  VALUES(auth.uid(),p_review_id,'review_moderation',jsonb_build_object('published',p_publish),btrim(p_reason));
END;
$function$;
REVOKE ALL ON FUNCTION public.moderate_review(uuid,boolean,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.moderate_review(uuid,boolean,text) TO authenticated;
GRANT SELECT,UPDATE (publication_state,moderated_by,moderated_at,moderation_reason)
  ON public.reviews TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_review_select ON public.reviews
  FOR SELECT TO samal_nav_security_workflow_executor
  USING (publication_state='published' OR public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY security_workflow_review_update ON public.reviews
  FOR UPDATE TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
ALTER FUNCTION public.moderate_review(uuid,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.moderate_legacy_review(
  p_review_id uuid,p_hide boolean,p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_review_id IS NULL OR p_hide IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Legacy review, action, and reason are required.' USING ERRCODE='22023';
  END IF;
  UPDATE public.reviews_legacy SET moderation_state=CASE WHEN p_hide THEN 'hidden' ELSE 'visible' END,
    moderated_by=auth.uid(),moderated_at=clock_timestamp(),moderation_reason=btrim(p_reason)
    WHERE id=p_review_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Legacy review not found.' USING ERRCODE='P0002'; END IF;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,new_value,reason)
    VALUES(auth.uid(),p_review_id,'legacy_review_moderation',jsonb_build_object('hidden',p_hide),btrim(p_reason));
END;
$function$;
GRANT SELECT,UPDATE (moderation_state,moderated_by,moderated_at,moderation_reason)
  ON public.reviews_legacy TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_legacy_review_select ON public.reviews_legacy
  FOR SELECT TO samal_nav_security_workflow_executor
  USING (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY security_workflow_legacy_review_update ON public.reviews_legacy
  FOR UPDATE TO samal_nav_security_workflow_executor
  USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
REVOKE ALL ON FUNCTION public.moderate_legacy_review(uuid,boolean,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.moderate_legacy_review(uuid,boolean,text) TO authenticated;
ALTER FUNCTION public.moderate_legacy_review(uuid,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

-- SEC-D07: one vote per authenticated user/review, changeable/removable. Old
-- aggregate counters are retained as historical values and never fabricated
-- into individual votes.
CREATE TABLE IF NOT EXISTS public.review_votes (
  review_id uuid NOT NULL REFERENCES public.reviews(id) ON DELETE CASCADE,
  voter_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  is_helpful boolean NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY(review_id,voter_id)
);
ALTER TABLE public.review_votes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.review_votes FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.review_votes TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_review_vote_select ON public.review_votes
  FOR SELECT TO samal_nav_security_workflow_executor USING (true);
CREATE POLICY security_workflow_review_vote_insert ON public.review_votes
  FOR INSERT TO samal_nav_security_workflow_executor WITH CHECK (voter_id=auth.uid());
CREATE POLICY security_workflow_review_vote_update ON public.review_votes
  FOR UPDATE TO samal_nav_security_workflow_executor USING (voter_id=auth.uid())
  WITH CHECK (voter_id=auth.uid());
CREATE POLICY security_workflow_review_vote_delete ON public.review_votes
  FOR DELETE TO samal_nav_security_workflow_executor USING (voter_id=auth.uid());
CREATE OR REPLACE VIEW public.public_review_vote_totals
  WITH (security_barrier=true,security_invoker=false)
AS SELECT review_id,
       count(*) FILTER (WHERE is_helpful)::integer AS helpful_yes,
       count(*) FILTER (WHERE NOT is_helpful)::integer AS helpful_no
   FROM public.review_votes GROUP BY review_id;
REVOKE ALL ON public.public_review_vote_totals FROM PUBLIC;
GRANT SELECT ON public.public_review_vote_totals TO anon,authenticated;
CREATE OR REPLACE FUNCTION public.set_review_vote(p_review_id uuid,p_is_helpful boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_author uuid;
BEGIN
  IF auth.uid() IS NULL OR p_review_id IS NULL OR p_is_helpful IS NULL THEN
    RAISE EXCEPTION 'Authenticated vote and direction are required.' USING ERRCODE='42501';
  END IF;
  SELECT tourist_id INTO v_author FROM public.reviews
    WHERE id=p_review_id AND publication_state='published';
  IF NOT FOUND THEN RAISE EXCEPTION 'Published review not found.' USING ERRCODE='P0002'; END IF;
  IF v_author=auth.uid() THEN RAISE EXCEPTION 'Review authors cannot vote on their own review.' USING ERRCODE='42501'; END IF;
  INSERT INTO public.review_votes(review_id,voter_id,is_helpful)
    VALUES(p_review_id,auth.uid(),p_is_helpful)
    ON CONFLICT(review_id,voter_id) DO UPDATE SET is_helpful=EXCLUDED.is_helpful,updated_at=clock_timestamp();
END;
$function$;
CREATE OR REPLACE FUNCTION public.remove_review_vote(p_review_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR p_review_id IS NULL THEN RAISE EXCEPTION 'Authenticated voter required.' USING ERRCODE='42501'; END IF;
  DELETE FROM public.review_votes WHERE review_id=p_review_id AND voter_id=auth.uid();
END;
$function$;
REVOKE ALL ON FUNCTION public.set_review_vote(uuid,boolean),public.remove_review_vote(uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.set_review_vote(uuid,boolean),public.remove_review_vote(uuid) TO authenticated;
ALTER FUNCTION public.set_review_vote(uuid,boolean) OWNER TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.remove_review_vote(uuid) OWNER TO samal_nav_security_workflow_executor;
REVOKE ALL ON FUNCTION public.increment_review_helpful(uuid,boolean),public.increment_legacy_review_helpful(uuid,boolean)
  FROM PUBLIC,anon,authenticated,service_role;

-- SEC-D05: separate verified/active/published flags. Add false defaults so
-- existing establishments fail closed; existing verification is preserved.
ALTER TABLE public.establishments ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT false;
ALTER TABLE public.establishments ADD COLUMN IF NOT EXISTS is_published boolean NOT NULL DEFAULT false;
CREATE OR REPLACE VIEW public.public_establishments
  WITH (security_barrier=true,security_invoker=false)
AS SELECT id,name,description,address,lat,lng,category,category_id,is_verified
   FROM public.establishments
   WHERE is_verified IS TRUE AND is_active IS TRUE AND is_published IS TRUE;
REVOKE ALL ON public.public_establishments FROM PUBLIC;
GRANT SELECT ON public.public_establishments TO anon,authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_establishment_publication(
  p_establishment_id uuid,p_is_active boolean,p_is_published boolean,p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_old jsonb;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501'; END IF;
  IF p_establishment_id IS NULL OR p_is_active IS NULL OR p_is_published IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Establishment, separate state values, and reason are required.' USING ERRCODE='22023';
  END IF;
  SELECT jsonb_build_object('is_active',is_active,'is_published',is_published) INTO v_old
    FROM public.establishments WHERE id=p_establishment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Establishment not found.' USING ERRCODE='P0002'; END IF;
  UPDATE public.establishments SET is_active=p_is_active,is_published=p_is_published WHERE id=p_establishment_id;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
  VALUES(auth.uid(),p_establishment_id,'establishment_publication',v_old,
    jsonb_build_object('is_active',p_is_active,'is_published',p_is_published),btrim(p_reason));
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_set_establishment_publication(uuid,boolean,boolean,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_establishment_publication(uuid,boolean,boolean,text) TO authenticated;
GRANT SELECT (id,is_active,is_published), UPDATE (is_active,is_published)
  ON public.establishments TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_establishment_select ON public.establishments
  FOR SELECT TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY security_workflow_establishment_update ON public.establishments
  FOR UPDATE TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY security_workflow_establishment_insert ON public.establishments
  FOR INSERT TO samal_nav_security_workflow_executor
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
DROP POLICY IF EXISTS establishments_owner_insert ON public.establishments;
REVOKE INSERT ON public.establishments FROM anon,authenticated;
DO $revoke_owner_insert_columns$
DECLARE v_column text;
BEGIN
  FOR v_column IN SELECT attname FROM pg_catalog.pg_attribute
    WHERE attrelid='public.establishments'::regclass AND attnum>0 AND NOT attisdropped
  LOOP
    EXECUTE format('REVOKE INSERT (%I) ON public.establishments FROM PUBLIC,anon,authenticated',v_column);
  END LOOP;
END;
$revoke_owner_insert_columns$;
GRANT INSERT (id,owner_id,name,description,address,lat,lng,category,is_verified,is_active,is_published)
  ON public.establishments TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.admin_set_establishment_publication(uuid,boolean,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

DROP FUNCTION IF EXISTS public.admin_set_establishment_verification(uuid,boolean);
CREATE FUNCTION public.admin_set_establishment_verification(
  p_establishment_id uuid,p_is_verified boolean,p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_old boolean;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501'; END IF;
  IF p_establishment_id IS NULL OR p_is_verified IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Establishment, verification value, and reason are required.' USING ERRCODE='22023';
  END IF;
  SELECT is_verified INTO v_old FROM public.establishments WHERE id=p_establishment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Establishment not found.' USING ERRCODE='P0002'; END IF;
  UPDATE public.establishments SET is_verified=p_is_verified WHERE id=p_establishment_id;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
    VALUES(auth.uid(),p_establishment_id,'establishment_verification',jsonb_build_object('is_verified',v_old),
      jsonb_build_object('is_verified',p_is_verified),btrim(p_reason));
END;
$function$;
GRANT SELECT (id,is_verified),UPDATE (is_verified) ON public.establishments TO samal_nav_security_workflow_executor;
REVOKE ALL ON FUNCTION public.admin_set_establishment_verification(uuid,boolean,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_establishment_verification(uuid,boolean,text) TO authenticated;
ALTER FUNCTION public.admin_set_establishment_verification(uuid,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.admin_set_destination_eligibility(
  p_destination_id uuid,p_is_active boolean,p_is_verified boolean,p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_old jsonb;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501'; END IF;
  IF p_destination_id IS NULL OR p_is_active IS NULL OR p_is_verified IS NULL
     OR length(btrim(COALESCE(p_reason,'')))=0 THEN RAISE EXCEPTION 'Destination, eligibility states, and reason are required.' USING ERRCODE='22023'; END IF;
  SELECT jsonb_build_object('is_active',is_active,'is_verified',is_verified) INTO v_old
    FROM public.destinations WHERE id=p_destination_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Destination not found.' USING ERRCODE='P0002'; END IF;
  UPDATE public.destinations SET is_active=p_is_active,is_verified=p_is_verified WHERE id=p_destination_id;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
    VALUES(auth.uid(),p_destination_id,'destination_eligibility',v_old,
      jsonb_build_object('is_active',p_is_active,'is_verified',p_is_verified),btrim(p_reason));
END;
$function$;
GRANT SELECT (id,is_active,is_verified),UPDATE (is_active,is_verified)
  ON public.destinations TO samal_nav_security_workflow_executor;
CREATE POLICY destination_admin_executor_read ON public.destinations
  FOR SELECT TO samal_nav_security_workflow_executor
  USING (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY destination_admin_executor_update ON public.destinations
  FOR UPDATE TO samal_nav_security_workflow_executor
  USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
DO $create_circuit_executor_role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='samal_nav_tourism_circuit_executor') THEN
    CREATE ROLE samal_nav_tourism_circuit_executor NOLOGIN NOSUPERUSER NOCREATEDB
      NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
  END IF;
END;
$create_circuit_executor_role$;
CREATE POLICY tourism_circuit_executor_eligible_destinations ON public.destinations
  FOR SELECT TO samal_nav_tourism_circuit_executor
  USING (is_active IS TRUE AND is_verified IS TRUE);
REVOKE UPDATE (is_active,is_verified) ON public.destinations FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.admin_set_destination_eligibility(uuid,boolean,boolean,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_destination_eligibility(uuid,boolean,boolean,text) TO authenticated;
ALTER FUNCTION public.admin_set_destination_eligibility(uuid,boolean,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.admin_set_destination_active(
  p_destination_id uuid,p_is_active boolean,p_reason text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_old boolean;
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501'; END IF;
  IF p_destination_id IS NULL OR p_is_active IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Destination, active state, and reason are required.' USING ERRCODE='22023';
  END IF;
  SELECT is_active INTO v_old FROM public.destinations WHERE id=p_destination_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Destination not found.' USING ERRCODE='P0002'; END IF;
  UPDATE public.destinations SET is_active=p_is_active WHERE id=p_destination_id;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
    VALUES(auth.uid(),p_destination_id,'destination_active_state',jsonb_build_object('is_active',v_old),
      jsonb_build_object('is_active',p_is_active),btrim(p_reason));
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_set_destination_active(uuid,boolean,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_destination_active(uuid,boolean,text) TO authenticated;
ALTER FUNCTION public.admin_set_destination_active(uuid,boolean,text)
  OWNER TO samal_nav_security_workflow_executor;

CREATE OR REPLACE FUNCTION public.approve_location_verification(p_verification_id uuid,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_item jsonb; v_destination_id uuid := gen_random_uuid();
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501'; END IF;
  IF p_verification_id IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Verification request and reason are required.' USING ERRCODE='22023';
  END IF;
  SELECT to_jsonb(request) INTO v_item FROM public.location_verifications AS request
    WHERE id=p_verification_id AND status='pending' FOR UPDATE;
  IF v_item IS NULL THEN RAISE EXCEPTION 'Pending location verification was not found.' USING ERRCODE='P0002'; END IF;
  IF NULLIF(btrim(v_item->>'name'),'') IS NULL OR NULLIF(btrim(v_item->>'address'),'') IS NULL
     OR NULLIF(btrim(v_item->>'category'),'') IS NULL OR (v_item->>'lat') IS NULL OR (v_item->>'lng') IS NULL THEN
    RAISE EXCEPTION 'Location request is missing required evidence.' USING ERRCODE='22023';
  END IF;
  UPDATE public.location_verifications SET status='approved',reviewed_by=auth.uid(),reviewed_at=clock_timestamp()
    WHERE id=p_verification_id;
  INSERT INTO public.destinations(id,name,location,description,lat,lng,category,status,is_active,is_verified)
    VALUES(v_destination_id,v_item->>'name',v_item->>'address','Verified location in Samal Island.',
      (v_item->>'lat')::double precision,(v_item->>'lng')::double precision,v_item->>'category',
      'active',true,true);
  INSERT INTO public.security_audit_events(actor_id,target_id,action,new_value,reason)
    VALUES(auth.uid(),v_destination_id,'location_verification_approved',
      jsonb_build_object('verification_id',p_verification_id,'active',true,'verified',true),btrim(p_reason));
  RETURN v_destination_id;
END;
$function$;
GRANT SELECT,UPDATE ON public.location_verifications TO samal_nav_security_workflow_executor;
ALTER TABLE public.location_verifications ENABLE ROW LEVEL SECURITY;
DO $drop_location_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_catalog.pg_policies
    WHERE schemaname='public' AND tablename='location_verifications'
  LOOP EXECUTE format('DROP POLICY %I ON public.location_verifications',p.policyname); END LOOP;
END;
$drop_location_policies$;
CREATE POLICY security_workflow_location_verification_select ON public.location_verifications
  FOR SELECT TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY security_workflow_location_verification_update ON public.location_verifications
  FOR UPDATE TO samal_nav_security_workflow_executor USING (public.current_user_role() IN ('administrator','super_admin'))
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY location_verification_owner_read ON public.location_verifications
  FOR SELECT TO authenticated
  USING (submitted_by=auth.uid() OR public.current_user_role() IN ('administrator','super_admin'));
CREATE POLICY location_verification_owner_insert ON public.location_verifications
  FOR INSERT TO authenticated WITH CHECK (submitted_by=auth.uid() AND status='pending');
REVOKE ALL ON public.location_verifications FROM PUBLIC,anon,authenticated;
GRANT SELECT (id,name,address,lat,lng,category,status,submitted_by,reviewed_by,reviewed_at,created_at)
  ON public.location_verifications TO authenticated;
GRANT INSERT (id,name,address,lat,lng,category,status,submitted_by)
  ON public.location_verifications TO authenticated;
REVOKE UPDATE ON public.location_verifications FROM PUBLIC,anon,authenticated;
GRANT INSERT (id,name,location,description,lat,lng,category,status,is_active,is_verified)
  ON public.destinations TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_destination_insert ON public.destinations
  FOR INSERT TO samal_nav_security_workflow_executor
  WITH CHECK (public.current_user_role() IN ('administrator','super_admin'));
REVOKE INSERT ON public.destinations FROM PUBLIC,anon,authenticated;
DO $revoke_destination_protected_insert$
DECLARE v_column text;
BEGIN
  FOR v_column IN SELECT attname FROM pg_catalog.pg_attribute
    WHERE attrelid='public.destinations'::regclass AND attnum>0 AND NOT attisdropped
  LOOP
    EXECUTE format('REVOKE INSERT (%I) ON public.destinations FROM PUBLIC,anon,authenticated',v_column);
  END LOOP;
END;
$revoke_destination_protected_insert$;
REVOKE ALL ON FUNCTION public.approve_location_verification(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.approve_location_verification(uuid,text) TO authenticated;
ALTER FUNCTION public.approve_location_verification(uuid,text)
  OWNER TO samal_nav_security_workflow_executor;
CREATE OR REPLACE FUNCTION public.reject_location_verification(p_verification_id uuid,p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() NOT IN ('administrator','super_admin')
     OR NOT public.task100b_has_aal2() THEN RAISE EXCEPTION 'AAL2 administrator authorization is required.' USING ERRCODE='42501'; END IF;
  IF p_verification_id IS NULL OR length(btrim(COALESCE(p_reason,'')))=0 THEN
    RAISE EXCEPTION 'Verification request and reason are required.' USING ERRCODE='22023';
  END IF;
  UPDATE public.location_verifications SET status='rejected',reviewed_by=auth.uid(),reviewed_at=clock_timestamp()
    WHERE id=p_verification_id AND status='pending';
  IF NOT FOUND THEN RAISE EXCEPTION 'Pending location verification was not found.' USING ERRCODE='P0002'; END IF;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,new_value,reason)
    VALUES(auth.uid(),p_verification_id,'location_verification_rejected',jsonb_build_object('status','rejected'),btrim(p_reason));
END;
$function$;
REVOKE ALL ON FUNCTION public.reject_location_verification(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.reject_location_verification(uuid,text) TO authenticated;
ALTER FUNCTION public.reject_location_verification(uuid,text)
  OWNER TO samal_nav_security_workflow_executor;

-- SEC-D02: Task 010's protected circuit RPC remains role-gated; these table
-- triggers additionally require AAL2 for every mutation, including RPC writes.
DO $circuit_executor_role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='samal_nav_tourism_circuit_executor') THEN
    CREATE ROLE samal_nav_tourism_circuit_executor NOLOGIN NOSUPERUSER NOCREATEDB
      NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='samal_nav_tourism_circuit_executor'
      AND (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls))
     OR EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r
      ON r.oid=m.member OR r.oid=m.roleid WHERE r.rolname='samal_nav_tourism_circuit_executor') THEN
    RAISE EXCEPTION 'Tourism-circuit executor must be isolated and NOLOGIN.';
  END IF;
END;
$circuit_executor_role$;
GRANT USAGE ON SCHEMA public,samal_nav_private TO samal_nav_tourism_circuit_executor;
GRANT EXECUTE ON FUNCTION samal_nav_private.is_tourism_circuit_administrator()
  TO samal_nav_tourism_circuit_executor;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.tourism_circuits,public.tourism_circuit_destinations
  TO samal_nav_tourism_circuit_executor;
CREATE POLICY tourism_circuits_executor_manage ON public.tourism_circuits
  FOR ALL TO samal_nav_tourism_circuit_executor
  USING (samal_nav_private.is_tourism_circuit_administrator())
  WITH CHECK (samal_nav_private.is_tourism_circuit_administrator());
CREATE POLICY tourism_circuit_destinations_executor_manage ON public.tourism_circuit_destinations
  FOR ALL TO samal_nav_tourism_circuit_executor
  USING (samal_nav_private.is_tourism_circuit_administrator())
  WITH CHECK (samal_nav_private.is_tourism_circuit_administrator());
GRANT CREATE ON SCHEMA public TO samal_nav_tourism_circuit_executor;
ALTER FUNCTION public.save_tourism_circuit(uuid,text,text,text,uuid[],boolean)
  OWNER TO samal_nav_tourism_circuit_executor;
REVOKE CREATE ON SCHEMA public FROM samal_nav_tourism_circuit_executor;

CREATE OR REPLACE FUNCTION public.task100b_require_aal2_for_circuit_write()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 is required for tourism-circuit changes.' USING ERRCODE='42501';
  END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.task100b_require_aal2_for_circuit_write()
  OWNER TO samal_nav_security_workflow_executor;
DROP TRIGGER IF EXISTS task100b_circuit_aal2_guard ON public.tourism_circuits;
CREATE TRIGGER task100b_circuit_aal2_guard BEFORE INSERT OR UPDATE OR DELETE
  ON public.tourism_circuits FOR EACH ROW EXECUTE FUNCTION public.task100b_require_aal2_for_circuit_write();
DROP TRIGGER IF EXISTS task100b_circuit_destination_aal2_guard ON public.tourism_circuit_destinations;
CREATE TRIGGER task100b_circuit_destination_aal2_guard BEFORE INSERT OR UPDATE OR DELETE
  ON public.tourism_circuit_destinations FOR EACH ROW EXECUTE FUNCTION public.task100b_require_aal2_for_circuit_write();

-- SEC-D06: only active and verified destinations are visible to public roles.
-- Existing itinerary records are untouched and remain addressable through
-- their own owner-scoped paths. All previous permissive read policies go.
DO $destination_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_catalog.pg_policies
    WHERE schemaname='public' AND tablename='destinations'
      AND policyname NOT IN ('destination_admin_executor_read','destination_admin_executor_update',
        'tourism_circuit_executor_eligible_destinations','security_workflow_destination_insert')
  LOOP EXECUTE format('DROP POLICY %I ON public.destinations',p.policyname); END LOOP;
END;
$destination_policies$;
ALTER TABLE public.destinations ENABLE ROW LEVEL SECURITY;
CREATE POLICY destination_public_eligible_read ON public.destinations FOR SELECT TO anon,authenticated
  USING (is_active IS TRUE AND is_verified IS TRUE);
CREATE POLICY destination_admin_all_read ON public.destinations FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('administrator','super_admin'));
REVOKE ALL ON public.destinations FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.destinations TO anon,authenticated;

-- SEC-D10: preserve existing handles; no automatic rename. New rows require a
-- valid username; existing NULL usernames are retained pending completion.
CREATE TABLE IF NOT EXISTS public.reserved_usernames (
  normalized_username text PRIMARY KEY CHECK (normalized_username=lower(normalized_username)),
  reason text NOT NULL
);
INSERT INTO public.reserved_usernames(normalized_username,reason) VALUES
 ('admin','Reserved administrative role name'),('administrator','Reserved administrative role name'),
 ('superadmin','Reserved super-administrator role name'),('super_admin','Reserved super-administrator role name'),
 ('system','Reserved system name') ON CONFLICT DO NOTHING;
GRANT SELECT ON public.reserved_usernames TO samal_nav_security_workflow_executor;
CREATE UNIQUE INDEX IF NOT EXISTS profiles_username_case_insensitive_unique
  ON public.profiles(lower(username)) WHERE username IS NOT NULL;
CREATE OR REPLACE FUNCTION public.validate_profile_username()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF TG_OP='INSERT' AND NEW.username IS NULL
     AND COALESCE(current_setting('samal_nav.registration_provider',true),'email')='email' THEN
    RAISE EXCEPTION 'Email registration requires a username.' USING ERRCODE='22023';
  END IF;
  IF NEW.username IS NOT NULL AND NEW.username !~ '^[A-Za-z0-9_.]{4,30}$' THEN
    RAISE EXCEPTION 'Username must contain 4-30 ASCII letters, digits, underscores, or periods.' USING ERRCODE='22023';
  END IF;
  IF NEW.username IS NOT NULL THEN
    IF NEW.username !~ '^[A-Za-z0-9_.]{4,30}$' THEN
      RAISE EXCEPTION 'Username must contain 4-30 ASCII letters, digits, underscores, or periods.' USING ERRCODE='22023';
    END IF;
    IF EXISTS (SELECT 1 FROM public.reserved_usernames WHERE normalized_username=lower(NEW.username)) THEN
      RAISE EXCEPTION 'Username is reserved.' USING ERRCODE='22023';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
GRANT CREATE ON SCHEMA public TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.validate_profile_username() OWNER TO samal_nav_security_workflow_executor;
REVOKE CREATE ON SCHEMA public FROM samal_nav_security_workflow_executor;
DROP TRIGGER IF EXISTS profiles_username_guard ON public.profiles;
CREATE TRIGGER profiles_username_guard BEFORE INSERT OR UPDATE OF username ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.validate_profile_username();
REVOKE ALL ON public.reserved_usernames FROM PUBLIC,anon,authenticated,service_role;

-- Username-password resolution is server-only and fails closed until an
-- authorized deployment configures both rate dimensions. No rate threshold is
-- invented or enabled by this local migration.
CREATE TABLE IF NOT EXISTS public.username_signin_rate_config (
  dimension text PRIMARY KEY CHECK (dimension IN ('network','username')),
  attempt_limit integer CHECK (attempt_limit > 0),
  window_seconds integer CHECK (window_seconds > 0)
);
CREATE TABLE IF NOT EXISTS public.username_signin_rate_buckets (
  dimension text NOT NULL CHECK (dimension IN ('network','username')),
  key_digest text NOT NULL,
  window_started_at timestamptz NOT NULL,
  attempts integer NOT NULL CHECK (attempts > 0),
  PRIMARY KEY(dimension,key_digest)
);
ALTER TABLE public.username_signin_rate_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.username_signin_rate_buckets ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.username_signin_rate_config,public.username_signin_rate_buckets FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.username_signin_rate_config,public.username_signin_rate_buckets
  TO samal_nav_security_workflow_executor;
CREATE POLICY username_rate_executor_config ON public.username_signin_rate_config
  FOR ALL TO samal_nav_security_workflow_executor USING (true) WITH CHECK (true);
CREATE POLICY username_rate_executor_buckets ON public.username_signin_rate_buckets
  FOR ALL TO samal_nav_security_workflow_executor USING (true) WITH CHECK (true);
CREATE OR REPLACE FUNCTION public.consume_username_signin_rate_limit(
  p_network_digest text,p_username_digest text
) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_dimension text; v_digest text; v_limit integer; v_seconds integer; v_started timestamptz; v_count integer;
BEGIN
  IF p_network_digest IS NULL OR p_username_digest IS NULL
     OR p_network_digest !~ '^[a-f0-9]{64}$' OR p_username_digest !~ '^[a-f0-9]{64}$' THEN
    RETURN false;
  END IF;
  FOREACH v_dimension IN ARRAY ARRAY['network','username'] LOOP
    v_digest := CASE WHEN v_dimension='network' THEN p_network_digest ELSE p_username_digest END;
    SELECT attempt_limit,window_seconds INTO v_limit,v_seconds
      FROM public.username_signin_rate_config WHERE dimension=v_dimension;
    IF NOT FOUND OR v_limit IS NULL OR v_seconds IS NULL THEN RETURN false; END IF;
    INSERT INTO public.username_signin_rate_buckets(dimension,key_digest,window_started_at,attempts)
      VALUES(v_dimension,v_digest,clock_timestamp(),1)
    ON CONFLICT(dimension,key_digest) DO UPDATE SET
      window_started_at=CASE WHEN username_signin_rate_buckets.window_started_at
        + make_interval(secs=>v_seconds) <= clock_timestamp() THEN clock_timestamp()
        ELSE username_signin_rate_buckets.window_started_at END,
      attempts=CASE WHEN username_signin_rate_buckets.window_started_at
        + make_interval(secs=>v_seconds) <= clock_timestamp() THEN 1
        ELSE username_signin_rate_buckets.attempts+1 END
    RETURNING window_started_at,attempts INTO v_started,v_count;
    IF v_count > v_limit THEN RETURN false; END IF;
  END LOOP;
  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.consume_username_signin_rate_limit(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.consume_username_signin_rate_limit(text,text) TO service_role;
ALTER FUNCTION public.consume_username_signin_rate_limit(text,text)
  OWNER TO samal_nav_security_workflow_executor;
GRANT SELECT (username,email) ON public.profiles TO samal_nav_security_workflow_executor;
CREATE POLICY username_login_profile_lookup ON public.profiles
  FOR SELECT TO samal_nav_security_workflow_executor USING (true);
CREATE OR REPLACE FUNCTION public.resolve_username_signin_email(p_username text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT p.email FROM public.profiles AS p
  WHERE p.username IS NOT NULL AND lower(p.username)=lower(p_username)
  LIMIT 1;
$function$;
REVOKE ALL ON FUNCTION public.resolve_username_signin_email(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_username_signin_email(text) TO service_role;
ALTER FUNCTION public.resolve_username_signin_email(text)
  OWNER TO samal_nav_security_workflow_executor;

-- Carry the validated manual-signup username into the role-safe profile row.
-- OAuth identities remain incomplete until a username is supplied by the
-- authenticated profile-completion flow; they are never assigned a guessed ID.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_provider text := COALESCE(to_jsonb(NEW)->'raw_app_meta_data'->>'provider','email');
BEGIN
  PERFORM pg_catalog.set_config('samal_nav.registration_provider',v_provider,true);
  INSERT INTO public.profiles(id,email,display_name,username,role)
  VALUES(NEW.id,NEW.email,
    COALESCE(to_jsonb(NEW)->'raw_user_meta_data'->>'display_name',
      pg_catalog.split_part(COALESCE(NEW.email,''),'@',1)),
    to_jsonb(NEW)->'raw_user_meta_data'->>'username','tourist');
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.handle_new_user() OWNER TO samal_nav_signup_executor;
GRANT INSERT (id,email,display_name,username,role) ON public.profiles TO samal_nav_signup_executor;

-- SEC-D11: controlled local-candidate reset only. Preserve all profile arrays
-- and planning data. No confirmation is inferred from historical choices.
UPDATE public.tourist_details
SET preferences_confirmed=false, preferences_confirmed_at=NULL
WHERE preferences_confirmed IS DISTINCT FROM false OR preferences_confirmed_at IS NOT NULL;

REVOKE CREATE ON SCHEMA public FROM samal_nav_security_workflow_executor;

-- MFA gates for privileged operations introduced by Task 100 / 010. Circuit
-- write function is replaced with the existing body plus AAL2 enforcement in
-- a separately sequenced follow-up if its deployed signature differs. Fail
-- closed now through an execution wrapper check in this candidate is not
-- possible without replacing all business logic; see completion report.

NOTIFY pgrst,'reload schema';
COMMIT;

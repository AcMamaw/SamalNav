-- Task 100C local candidate: defense-in-depth AAL2 guards for privileged
-- state transitions. Keep outside normal migration discovery. Local synthetic
-- validation only; never apply to MAIN without separate authorization.
BEGIN;

DO $preflight$
BEGIN
  IF current_setting('server_version_num')::integer < 150000 THEN
    RAISE EXCEPTION 'Task 100C requires PostgreSQL 15+.';
  END IF;
  IF to_regclass('public.profiles') IS NULL
     OR to_regclass('public.establishments') IS NULL
     OR to_regclass('public.destinations') IS NULL
     OR to_regclass('public.reviews') IS NULL
     OR to_regclass('public.reviews_legacy') IS NULL
     OR to_regclass('public.location_verifications') IS NULL THEN
    RAISE EXCEPTION 'Task 100C requires the reviewed Task 100B baseline.';
  END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION public.task100c_guard_privileged_state_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_old jsonb;
  v_new jsonb;
  v_key text;
  v_keys text[];
  v_changed boolean := false;
  v_aal text;
BEGIN
  v_new := pg_catalog.to_jsonb(NEW);
  IF TG_OP = 'UPDATE' THEN v_old := pg_catalog.to_jsonb(OLD); END IF;

  CASE TG_TABLE_NAME
    WHEN 'profiles' THEN v_keys := ARRAY['role'];
    WHEN 'establishments' THEN v_keys := ARRAY['is_verified','is_active','is_published'];
    WHEN 'destinations' THEN v_keys := ARRAY['status','is_active','is_verified','location_verified'];
    WHEN 'reviews' THEN v_keys := ARRAY['moderation_state','publication_state','is_published'];
    WHEN 'reviews_legacy' THEN v_keys := ARRAY['moderation_state'];
    WHEN 'location_verifications' THEN v_keys := ARRAY['status','reviewed_by','reviewed_at','decision_reason'];
    ELSE RETURN NEW;
  END CASE;

  FOREACH v_key IN ARRAY v_keys LOOP
    IF TG_OP = 'UPDATE' THEN
      IF v_old->v_key IS DISTINCT FROM v_new->v_key THEN
        v_changed := true;
        EXIT;
      END IF;
    ELSIF v_new ? v_key THEN
      IF (TG_TABLE_NAME IN ('profiles') AND v_key='role'
          AND v_new->>v_key NOT IN ('tourist','establishment'))
         OR (TG_TABLE_NAME='establishments' AND v_new->>v_key='true')
         OR (TG_TABLE_NAME='destinations' AND v_new->>v_key IN ('true','active','verified','published'))
         OR (TG_TABLE_NAME IN ('reviews','reviews_legacy') AND v_new->>v_key IN ('approved','published','visible'))
         OR (TG_TABLE_NAME='location_verifications' AND v_key='status'
             AND v_new->>v_key IN ('approved','verified','rejected')) THEN
        v_changed := true;
        EXIT;
      END IF;
    END IF;
  END LOOP;

  IF v_changed THEN
    BEGIN
      v_aal := (NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb)->>'aal';
    EXCEPTION WHEN invalid_text_representation THEN
      v_aal := NULL;
    END;
    IF v_aal IS DISTINCT FROM 'aal2' THEN
      RAISE EXCEPTION 'AAL2 authentication is required for this privileged state change.'
        USING ERRCODE='42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.task100c_guard_privileged_state_change() FROM PUBLIC,anon,authenticated,service_role;

DO $install_guards$
DECLARE r record;
BEGIN
  FOR r IN SELECT * FROM (VALUES
    ('profiles','profiles_task100c_aal2_guard'),
    ('establishments','establishments_task100c_aal2_guard'),
    ('destinations','destinations_task100c_aal2_guard'),
    ('reviews','reviews_task100c_aal2_guard'),
    ('reviews_legacy','reviews_legacy_task100c_aal2_guard'),
    ('location_verifications','location_verifications_task100c_aal2_guard')
  ) AS targets(table_name,trigger_name)
  LOOP
    EXECUTE pg_catalog.format('DROP TRIGGER IF EXISTS %I ON public.%I',r.trigger_name,r.table_name);
    EXECUTE pg_catalog.format(
      'CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.task100c_guard_privileged_state_change()',
      r.trigger_name,r.table_name
    );
  END LOOP;
END;
$install_guards$;

NOTIFY pgrst,'reload schema';
COMMIT;

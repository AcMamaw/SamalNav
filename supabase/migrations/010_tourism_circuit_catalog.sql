-- Task 95 migration draft. Local only; do not apply to a shared or remote DB.
--
-- This migration does not depend on migration 008 or 009. It requires the
-- existing Supabase auth.users/auth.uid() contract, anon/authenticated roles,
-- public.profiles(id, role), and public.destinations(id, is_active, is_verified).
-- Checked-in migrations are not evidence that these objects exist remotely.
--
-- Fail closed if authenticated clients can directly assign a profile role.
-- Existing role-assignment hardening must be independently verified before
-- this circuit-administrator policy can be installed.

DO $preflight$
BEGIN
  IF pg_catalog.to_regclass('auth.users') IS NULL
     OR pg_catalog.to_regprocedure('auth.uid()') IS NULL
     OR pg_catalog.to_regclass('public.profiles') IS NULL
     OR pg_catalog.to_regclass('public.destinations') IS NULL THEN
    RAISE EXCEPTION 'Task 95 requires existing Auth, profile, and destination objects';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'profiles'
      AND column_name = 'id' AND data_type = 'uuid'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'profiles'
      AND column_name = 'role' AND data_type = 'text'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'destinations'
      AND column_name = 'id' AND data_type = 'uuid'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'destinations'
      AND column_name = 'is_active' AND data_type = 'boolean'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'destinations'
      AND column_name = 'is_verified' AND data_type = 'boolean'
  ) THEN
    RAISE EXCEPTION 'Task 95 existing profile/destination columns do not match this draft';
  END IF;
  IF pg_catalog.has_column_privilege(
       'authenticated', 'public.profiles', 'role', 'INSERT'
     ) OR pg_catalog.has_column_privilege(
       'authenticated', 'public.profiles', 'role', 'UPDATE'
     ) THEN
    RAISE EXCEPTION 'Circuit admin RLS is blocked until authenticated profile role writes are secured';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'anon')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'authenticated')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'service_role') THEN
    RAISE EXCEPTION 'Task 95 requires anon, authenticated, and service_role roles';
  END IF;
END;
$preflight$;

CREATE SCHEMA IF NOT EXISTS samal_nav_private;
REVOKE ALL ON SCHEMA samal_nav_private FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA samal_nav_private TO authenticated;

CREATE OR REPLACE FUNCTION samal_nav_private.is_tourism_circuit_administrator()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.profiles AS profile
    WHERE profile.id = auth.uid()
      AND profile.role = 'administrator'
  );
$function$;

REVOKE ALL ON FUNCTION samal_nav_private.is_tourism_circuit_administrator()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION samal_nav_private.is_tourism_circuit_administrator()
  TO authenticated;

CREATE TABLE public.tourism_circuits (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  name text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(name)) > 0),
  description text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(description)) > 0),
  publication_state text NOT NULL CHECK (
    publication_state IN ('unpublished', 'published', 'archived')
  ),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

CREATE TABLE public.tourism_circuit_destinations (
  circuit_id uuid NOT NULL REFERENCES public.tourism_circuits(id) ON DELETE CASCADE,
  destination_id uuid NOT NULL REFERENCES public.destinations(id) ON DELETE RESTRICT,
  position integer NOT NULL CHECK (position >= 0),
  PRIMARY KEY (circuit_id, destination_id),
  CONSTRAINT tourism_circuit_destination_position_unique UNIQUE (circuit_id, position)
);

CREATE INDEX tourism_circuits_publication_name_idx
  ON public.tourism_circuits (publication_state, name);
CREATE INDEX tourism_circuit_destinations_destination_idx
  ON public.tourism_circuit_destinations (destination_id);

ALTER TABLE public.tourism_circuits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tourism_circuit_destinations ENABLE ROW LEVEL SECURITY;

CREATE POLICY tourism_circuits_public_published_select
  ON public.tourism_circuits
  FOR SELECT TO anon, authenticated
  USING (publication_state = 'published');
CREATE POLICY tourism_circuits_admin_select
  ON public.tourism_circuits
  FOR SELECT TO authenticated
  USING (samal_nav_private.is_tourism_circuit_administrator());

CREATE POLICY tourism_circuit_destinations_public_select
  ON public.tourism_circuit_destinations
  FOR SELECT TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.tourism_circuits AS circuit
      WHERE circuit.id = tourism_circuit_destinations.circuit_id
        AND circuit.publication_state = 'published'
    )
  );

-- Keep the administrator branch separate from anonymous reads. If one policy
-- covers anon and authenticated with an OR, PostgreSQL may evaluate the
-- private helper for anon while checking destination visibility. The helper
-- is intentionally executable only by authenticated users.
CREATE POLICY tourism_circuit_destinations_admin_select
  ON public.tourism_circuit_destinations
  FOR SELECT TO authenticated
  USING (samal_nav_private.is_tourism_circuit_administrator());

REVOKE ALL ON TABLE public.tourism_circuits FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE public.tourism_circuit_destinations FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.tourism_circuits, public.tourism_circuit_destinations
  TO anon, authenticated;

-- A deferred invariant permits an atomic parent+membership write in one RPC,
-- but prevents a published circuit from committing with zero destinations.
CREATE OR REPLACE FUNCTION samal_nav_private.enforce_published_circuit_nonempty()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_circuit_id uuid;
BEGIN
  IF TG_TABLE_NAME = 'tourism_circuits' THEN
    v_circuit_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END;
  ELSE
    v_circuit_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.circuit_id ELSE NEW.circuit_id END;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.tourism_circuits AS circuit
    WHERE circuit.id = v_circuit_id
      AND circuit.publication_state = 'published'
  ) AND NOT EXISTS (
    SELECT 1 FROM public.tourism_circuit_destinations AS member
    WHERE member.circuit_id = v_circuit_id
  ) THEN
    RAISE EXCEPTION 'A published circuit must contain at least one destination'
      USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$function$;

REVOKE ALL ON FUNCTION samal_nav_private.enforce_published_circuit_nonempty()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE CONSTRAINT TRIGGER tourism_circuit_nonempty_after_parent_change
  AFTER INSERT OR UPDATE ON public.tourism_circuits
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION samal_nav_private.enforce_published_circuit_nonempty();
CREATE CONSTRAINT TRIGGER tourism_circuit_nonempty_after_membership_change
  AFTER INSERT OR UPDATE OR DELETE ON public.tourism_circuit_destinations
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION samal_nav_private.enforce_published_circuit_nonempty();

CREATE OR REPLACE FUNCTION public.save_tourism_circuit(
  p_circuit_id uuid,
  p_name text,
  p_description text,
  p_publication_state text,
  p_destination_ids uuid[],
  p_create boolean
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_existing public.tourism_circuits%ROWTYPE;
  v_circuit_id uuid;
  v_members jsonb;
BEGIN
  IF v_actor IS NULL
     OR NOT samal_nav_private.is_tourism_circuit_administrator() THEN
    RAISE EXCEPTION 'Tourism Office Administrator authorization is required'
      USING ERRCODE = '42501';
  END IF;
  IF p_circuit_id IS NULL
     OR p_name IS NULL OR pg_catalog.length(pg_catalog.btrim(p_name)) = 0
     OR p_description IS NULL OR pg_catalog.length(pg_catalog.btrim(p_description)) = 0
     OR p_publication_state NOT IN ('unpublished', 'published', 'archived')
     OR p_destination_ids IS NULL
     OR pg_catalog.cardinality(p_destination_ids) = 0
     OR pg_catalog.array_position(p_destination_ids, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'Circuit fields and at least one destination are required'
      USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.cardinality(p_destination_ids) <>
     (SELECT pg_catalog.count(DISTINCT destination_id)::integer
      FROM pg_catalog.unnest(p_destination_ids) AS listed(destination_id)) THEN
    RAISE EXCEPTION 'Circuit destination UUIDs must not contain duplicates'
      USING ERRCODE = '23505';
  END IF;
  IF (SELECT pg_catalog.count(*)
      FROM public.destinations AS destination
      WHERE destination.id = ANY(p_destination_ids)
        AND destination.is_active IS TRUE
        AND destination.is_verified IS TRUE)
     <> pg_catalog.cardinality(p_destination_ids) THEN
    RAISE EXCEPTION 'Every circuit destination must be an active, verified directory record'
      USING ERRCODE = '23503';
  END IF;

  SELECT * INTO v_existing
  FROM public.tourism_circuits
  WHERE id = p_circuit_id
  FOR UPDATE;

  IF FOUND THEN
    IF p_create THEN
      RAISE EXCEPTION 'Circuit identifier already exists'
        USING ERRCODE = '23505';
    END IF;
    IF v_existing.publication_state = 'archived'
       AND p_publication_state <> 'archived' THEN
      RAISE EXCEPTION 'Archived circuits cannot be restored through this operation'
        USING ERRCODE = '23514';
    END IF;
    UPDATE public.tourism_circuits
    SET name = p_name,
        description = p_description,
        publication_state = p_publication_state,
        updated_by = v_actor,
        updated_at = pg_catalog.clock_timestamp()
    WHERE id = p_circuit_id;
    v_circuit_id := p_circuit_id;
  ELSE
    IF NOT p_create THEN
      RAISE EXCEPTION 'Circuit was not found'
        USING ERRCODE = 'P0002';
    END IF;
    INSERT INTO public.tourism_circuits (
      id, name, description, publication_state, created_by, updated_by
    ) VALUES (
      p_circuit_id, p_name, p_description, p_publication_state, v_actor, v_actor
    ) RETURNING id INTO v_circuit_id;
  END IF;

  DELETE FROM public.tourism_circuit_destinations
  WHERE circuit_id = v_circuit_id;
  INSERT INTO public.tourism_circuit_destinations (
    circuit_id, destination_id, position
  )
  SELECT v_circuit_id, member.destination_id, (member.ordinality - 1)::integer
  FROM pg_catalog.unnest(p_destination_ids) WITH ORDINALITY
       AS member(destination_id, ordinality);

  SELECT COALESCE(
    pg_catalog.jsonb_agg(member.destination_id ORDER BY member.position),
    '[]'::jsonb
  ) INTO v_members
  FROM public.tourism_circuit_destinations AS member
  WHERE member.circuit_id = v_circuit_id;

  SELECT * INTO v_existing
  FROM public.tourism_circuits
  WHERE id = v_circuit_id;

  RETURN pg_catalog.jsonb_build_object(
    'id', v_existing.id,
    'name', v_existing.name,
    'description', v_existing.description,
    'publication_state', v_existing.publication_state,
    'created_by', v_existing.created_by,
    'updated_by', v_existing.updated_by,
    'created_at', v_existing.created_at,
    'updated_at', v_existing.updated_at,
    'destination_ids', v_members
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.save_tourism_circuit(uuid, text, text, text, uuid[], boolean)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.save_tourism_circuit(uuid, text, text, text, uuid[], boolean)
  TO authenticated;

COMMENT ON TABLE public.tourism_circuits IS
  'Tourism Office destination groupings; catalogue order is not a required itinerary sequence.';
COMMENT ON TABLE public.tourism_circuit_destinations IS
  'Ordered UUID membership for tourism_circuits; mutations are atomic through save_tourism_circuit.';

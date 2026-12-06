-- Task 95 migration draft. Local only; do not apply to a shared or remote DB.
--
-- This migration intentionally has no dependency on migration 008. It requires
-- the existing Supabase auth.users table, auth.uid(), and anon/authenticated
-- database roles. It adds only unfinished private draft storage; it does not
-- use public.reservations or create completed itinerary/history records.
--
-- Before any deployment, verify the target schema, migration history, grants,
-- PostgREST exposure, Auth lifecycle, retention policy, and PostgreSQL version.

DO $preflight$
BEGIN
  IF pg_catalog.to_regclass('auth.users') IS NULL
     OR pg_catalog.to_regprocedure('auth.uid()') IS NULL THEN
    RAISE EXCEPTION 'Task 95 requires Supabase auth.users and auth.uid()';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'authenticated')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'anon')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'service_role') THEN
    RAISE EXCEPTION 'Task 95 requires anon, authenticated, and service_role roles';
  END IF;
END;
$preflight$;

CREATE TABLE public.itinerary_drafts (
  id uuid PRIMARY KEY,
  tourist_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  planning_method text NOT NULL CHECK (
    planning_method IN ('manualSelection', 'circuitBased', 'systemGenerated')
  ),
  serialization_version integer NOT NULL CHECK (serialization_version = 1),
  draft_payload jsonb NOT NULL CHECK (pg_catalog.jsonb_typeof(draft_payload) = 'object'),
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT itinerary_drafts_payload_identity CHECK (
    draft_payload ->> 'id' = id::text
    AND draft_payload ->> 'method' = planning_method
    AND pg_catalog.jsonb_typeof(draft_payload -> 'trip') = 'object'
    AND pg_catalog.jsonb_typeof(draft_payload -> 'stops') = 'array'
    AND pg_catalog.jsonb_typeof(draft_payload -> 'selectedCircuits') = 'array'
    AND pg_catalog.jsonb_typeof(draft_payload -> 'preBookedReservations') = 'array'
  ),
  CONSTRAINT itinerary_drafts_unfinished_stage CHECK (
    (planning_method IN ('manualSelection', 'circuitBased')
      AND draft_payload ->> 'stage' = 'draftReview')
    OR (planning_method = 'systemGenerated'
      AND draft_payload ->> 'stage' IN ('recommendationReview', 'draftReview'))
  ),
  CONSTRAINT itinerary_drafts_method_provenance CHECK (
    (planning_method = 'circuitBased'
      AND pg_catalog.jsonb_array_length(draft_payload -> 'selectedCircuits') > 0
      AND draft_payload -> 'carsRunReference' = 'null'::jsonb)
    OR (planning_method <> 'circuitBased'
      AND pg_catalog.jsonb_array_length(draft_payload -> 'selectedCircuits') = 0)
  )
);

CREATE INDEX itinerary_drafts_tourist_updated_idx
  ON public.itinerary_drafts (tourist_id, updated_at DESC);

ALTER TABLE public.itinerary_drafts ENABLE ROW LEVEL SECURITY;

CREATE POLICY itinerary_drafts_tourist_select
  ON public.itinerary_drafts
  FOR SELECT TO authenticated
  USING (tourist_id = (SELECT auth.uid()));

-- Direct table writes are denied. Narrow functions below derive ownership from
-- auth.uid(), perform optimistic version checks, and make each write atomic.
REVOKE ALL ON TABLE public.itinerary_drafts
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.itinerary_drafts TO authenticated;

CREATE OR REPLACE FUNCTION public.save_itinerary_draft(
  p_draft_id uuid,
  p_planning_method text,
  p_serialization_version integer,
  p_draft_payload jsonb,
  p_expected_version integer
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_tourist_id uuid := auth.uid();
  v_row public.itinerary_drafts%ROWTYPE;
BEGIN
  IF v_tourist_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated tourist identity is required'
      USING ERRCODE = '42501';
  END IF;
  IF p_expected_version IS NULL OR p_expected_version < 0 THEN
    RAISE EXCEPTION 'Expected draft version is invalid'
      USING ERRCODE = '22023';
  END IF;
  IF p_serialization_version <> 1 OR p_draft_payload IS NULL
     OR pg_catalog.jsonb_typeof(p_draft_payload) <> 'object'
     OR p_draft_payload ->> 'id' IS DISTINCT FROM p_draft_id::text
     OR p_draft_payload ->> 'method' IS DISTINCT FROM p_planning_method THEN
    RAISE EXCEPTION 'Draft serialization is invalid or inconsistent'
      USING ERRCODE = '22023';
  END IF;
  IF p_planning_method NOT IN ('manualSelection', 'circuitBased', 'systemGenerated') THEN
    RAISE EXCEPTION 'Unsupported planning method'
      USING ERRCODE = '22023';
  END IF;
  IF p_expected_version = 0 THEN
    INSERT INTO public.itinerary_drafts (
      id, tourist_id, planning_method, serialization_version, draft_payload
    ) VALUES (
      p_draft_id, v_tourist_id, p_planning_method,
      p_serialization_version, p_draft_payload
    )
    ON CONFLICT (id) DO NOTHING
    RETURNING * INTO v_row;
    IF NOT FOUND THEN
      IF EXISTS (
        SELECT 1 FROM public.itinerary_drafts
        WHERE id = p_draft_id AND tourist_id = v_tourist_id
      ) THEN
        RAISE EXCEPTION 'Draft version conflict; reload before saving'
          USING ERRCODE = '40001';
      END IF;
      RAISE EXCEPTION 'Draft is unavailable'
        USING ERRCODE = 'P0002';
    END IF;
  ELSE
    UPDATE public.itinerary_drafts
    SET planning_method = p_planning_method,
        serialization_version = p_serialization_version,
        draft_payload = p_draft_payload,
        version = version + 1,
        updated_at = pg_catalog.clock_timestamp()
    WHERE id = p_draft_id
      AND tourist_id = v_tourist_id
      AND version = p_expected_version
    RETURNING * INTO v_row;
    IF NOT FOUND THEN
      IF EXISTS (
        SELECT 1 FROM public.itinerary_drafts
        WHERE id = p_draft_id AND tourist_id = v_tourist_id
      ) THEN
        RAISE EXCEPTION 'Draft version conflict; reload before saving'
          USING ERRCODE = '40001';
      END IF;
      RAISE EXCEPTION 'Draft is unavailable'
        USING ERRCODE = 'P0002';
    END IF;
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'id', v_row.id,
    'tourist_id', v_row.tourist_id,
    'planning_method', v_row.planning_method,
    'serialization_version', v_row.serialization_version,
    'draft_payload', v_row.draft_payload,
    'version', v_row.version,
    'created_at', v_row.created_at,
    'updated_at', v_row.updated_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.remove_itinerary_draft(
  p_draft_id uuid,
  p_expected_version integer
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_tourist_id uuid := auth.uid();
BEGIN
  IF v_tourist_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated tourist identity is required'
      USING ERRCODE = '42501';
  END IF;
  IF p_expected_version IS NULL OR p_expected_version < 1 THEN
    RAISE EXCEPTION 'Expected draft version is invalid'
      USING ERRCODE = '22023';
  END IF;
  DELETE FROM public.itinerary_drafts
  WHERE id = p_draft_id
    AND tourist_id = v_tourist_id
    AND version = p_expected_version;
  IF NOT FOUND THEN
    IF EXISTS (
      SELECT 1 FROM public.itinerary_drafts
      WHERE id = p_draft_id AND tourist_id = v_tourist_id
    ) THEN
      RAISE EXCEPTION 'Draft version conflict; reload before removing'
        USING ERRCODE = '40001';
    END IF;
    RAISE EXCEPTION 'Draft is unavailable'
      USING ERRCODE = 'P0002';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.save_itinerary_draft(uuid, text, integer, jsonb, integer)
  FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.remove_itinerary_draft(uuid, integer)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.save_itinerary_draft(uuid, text, integer, jsonb, integer)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.remove_itinerary_draft(uuid, integer)
  TO authenticated;

COMMENT ON TABLE public.itinerary_drafts IS
  'Private unfinished tourist planning drafts. Does not represent completed itineraries or external bookings.';
COMMENT ON COLUMN public.itinerary_drafts.draft_payload IS
  'Versioned ItineraryDraft JSON using the shared Hive-compatible serialization codec.';

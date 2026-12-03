-- Disposable PostgreSQL fixture only. Run in a newly created local database;
-- never run this fixture against MAIN or any shared/non-production project.
-- It supplies the minimum Supabase role/auth and tourist_details contracts
-- needed to test migration 008 without replaying/reconciling migrations 001-007.

CREATE ROLE anon NOLOGIN NOSUPERUSER NOBYPASSRLS;
CREATE ROLE authenticated NOLOGIN NOSUPERUSER NOBYPASSRLS;
CREATE ROLE service_role NOLOGIN NOSUPERUSER BYPASSRLS;

CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid
LANGUAGE sql STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO PUBLIC;

CREATE TABLE public.tourist_details (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE,
  budget_min numeric(10,2) NOT NULL DEFAULT 0,
  budget_max numeric(10,2) NOT NULL DEFAULT 5000,
  available_hours_per_day integer NOT NULL DEFAULT 9,
  trip_duration_days integer NOT NULL DEFAULT 1,
  preferred_categories text[] DEFAULT '{}'::text[],
  current_lat double precision,
  current_lng double precision,
  travel_mode text NOT NULL DEFAULT 'walking',
  created_at timestamptz NOT NULL DEFAULT now(),
  number_of_tourists integer DEFAULT 1,
  children_count integer DEFAULT 0,
  elders_count integer DEFAULT 0,
  preferences_confirmed boolean NOT NULL DEFAULT false,
  preferences_confirmed_at timestamptz,
  CONSTRAINT tourist_details_preference_confirmation_consistency
    CHECK (
      (preferences_confirmed = false AND preferences_confirmed_at IS NULL)
      OR (preferences_confirmed = true AND preferences_confirmed_at IS NOT NULL)
    )
);

ALTER TABLE public.tourist_details ENABLE ROW LEVEL SECURITY;
CREATE POLICY tourist_details_authenticated_test_owner
  ON public.tourist_details TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON public.tourist_details TO authenticated;
GRANT ALL ON public.tourist_details TO service_role;

INSERT INTO public.tourist_details (user_id, preferred_categories)
VALUES
  ('10000000-0000-4000-8000-000000000001', ARRAY['beach']::text[]),
  ('10000000-0000-4000-8000-000000000002', ARRAY['museum']::text[]);

-- Simulate a legacy client-set confirmation. Migration 008 should invalidate
-- it because its source cannot be distinguished from a forged client write.
UPDATE public.tourist_details
SET preferences_confirmed = true,
    preferences_confirmed_at = clock_timestamp()
WHERE user_id = '10000000-0000-4000-8000-000000000002';

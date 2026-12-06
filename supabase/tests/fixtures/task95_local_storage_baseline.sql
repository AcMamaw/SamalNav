-- Synthetic loopback-only Task 95 fixture for a fresh PostgreSQL database.
-- Do not run against MAIN or shared/non-production Supabase projects.
-- This creates only the minimum Auth/profile/destination contracts needed by
-- migration drafts 009 and 010. It is not an assertion about deployed schema.

CREATE ROLE anon NOLOGIN NOSUPERUSER NOBYPASSRLS;
CREATE ROLE authenticated NOLOGIN NOSUPERUSER NOBYPASSRLS;
CREATE ROLE service_role NOLOGIN NOSUPERUSER BYPASSRLS;

CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid
LANGUAGE sql STABLE
AS $$
  SELECT nullif(pg_catalog.current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO PUBLIC;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  role text NOT NULL CHECK (
    role IN ('tourist', 'establishment', 'administrator', 'super_admin')
  )
);
CREATE TABLE public.destinations (
  id uuid PRIMARY KEY,
  is_active boolean NOT NULL,
  is_verified boolean NOT NULL
);
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON public.profiles TO authenticated;
GRANT SELECT ON public.destinations TO anon, authenticated;

INSERT INTO auth.users (id) VALUES
  ('10000000-0000-4000-8000-000000000001'),
  ('10000000-0000-4000-8000-000000000002'),
  ('10000000-0000-4000-8000-000000000003'),
  ('10000000-0000-4000-8000-000000000004');
INSERT INTO public.profiles (id, role) VALUES
  ('10000000-0000-4000-8000-000000000001', 'tourist'),
  ('10000000-0000-4000-8000-000000000002', 'tourist'),
  ('10000000-0000-4000-8000-000000000003', 'administrator'),
  ('10000000-0000-4000-8000-000000000004', 'establishment');
INSERT INTO public.destinations (id, is_active, is_verified) VALUES
  ('30000000-0000-4000-8000-000000000001', true, true),
  ('30000000-0000-4000-8000-000000000002', true, true),
  ('30000000-0000-4000-8000-000000000003', false, true),
  ('30000000-0000-4000-8000-000000000004', true, false);

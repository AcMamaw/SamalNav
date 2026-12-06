-- Synthetic PostgreSQL 17/Supabase-compatible baseline for Task 100.
-- Fresh disposable database only. Never run against MAIN or shared projects.
CREATE ROLE anon NOLOGIN NOSUPERUSER NOBYPASSRLS;
CREATE ROLE authenticated NOLOGIN NOSUPERUSER NOBYPASSRLS;
CREATE ROLE service_role NOLOGIN NOSUPERUSER BYPASSRLS;

CREATE SCHEMA auth;
CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  email text,
  raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT nullif(pg_catalog.current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO PUBLIC;
GRANT USAGE ON SCHEMA public TO anon,authenticated,service_role;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id),
  display_name text,
  email text,
  username text,
  phone text,
  role text NOT NULL DEFAULT 'tourist'
    CHECK (role IN ('tourist','establishment','administrator','super_admin')),
  preferences text[], budget numeric, fcm_token text,
  mfa_email_enabled boolean DEFAULT false
);
CREATE TABLE public.establishments (
  id uuid PRIMARY KEY,
  owner_id uuid NOT NULL REFERENCES auth.users(id),
  name text NOT NULL,
  description text,
  address text,
  lat double precision,
  lng double precision,
  category text,
  category_id uuid,
  contact_phone text,
  is_verified boolean NOT NULL DEFAULT false
);
CREATE TABLE public.reviews (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  tourist_id uuid NOT NULL REFERENCES auth.users(id),
  destination_id uuid NOT NULL,
  establishment_id uuid,
  stars integer NOT NULL CHECK (stars BETWEEN 1 AND 5),
  review_text text,
  created_at timestamptz NOT NULL DEFAULT now(),
  helpful_yes integer NOT NULL DEFAULT 0,
  helpful_no integer NOT NULL DEFAULT 0
);
CREATE TABLE public.reviews_legacy (
  id uuid PRIMARY KEY,
  place_name text NOT NULL,
  author_name text NOT NULL,
  rating double precision NOT NULL,
  comment text NOT NULL,
  helpful_yes integer NOT NULL DEFAULT 0,
  helpful_no integer NOT NULL DEFAULT 0,
  date_string text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.destinations (
  id uuid PRIMARY KEY,
  is_active boolean NOT NULL,
  is_verified boolean NOT NULL
);
CREATE TABLE public.tourist_details (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id),
  budget_min numeric,
  budget_max numeric,
  available_hours_per_day integer,
  trip_duration_days integer,
  preferred_categories text[],
  current_lat double precision,
  current_lng double precision,
  number_of_tourists integer,
  children_count integer,
  elders_count integer,
  preferences_confirmed boolean NOT NULL DEFAULT false,
  preferences_confirmed_at timestamptz
);
ALTER TABLE public.tourist_details ENABLE ROW LEVEL SECURITY;
CREATE POLICY tourist_details_old_public_read ON public.tourist_details
  FOR SELECT TO authenticated USING (true);
CREATE POLICY tourist_details_old_self_write ON public.tourist_details
  FOR ALL TO authenticated USING (user_id=auth.uid()) WITH CHECK (user_id=auth.uid());

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('10000000-0000-4000-8000-000000000001','tourist1@example.test','{}'),
 ('10000000-0000-4000-8000-000000000002','tourist2@example.test','{}'),
 ('10000000-0000-4000-8000-000000000003','admin@example.test','{}'),
 ('10000000-0000-4000-8000-000000000004','super@example.test','{}'),
 ('10000000-0000-4000-8000-000000000005','owner@example.test','{}');
INSERT INTO public.profiles(id,display_name,email,username,phone,role) VALUES
 ('10000000-0000-4000-8000-000000000001','Tourist One','tourist1@example.test','tourist1','111','tourist'),
 ('10000000-0000-4000-8000-000000000002','Tourist Two','tourist2@example.test','tourist2','222','tourist'),
 ('10000000-0000-4000-8000-000000000003','Admin','admin@example.test','admin','333','administrator'),
 ('10000000-0000-4000-8000-000000000004','Super Admin','super@example.test','super','444','super_admin'),
 ('10000000-0000-4000-8000-000000000005','Owner','owner@example.test','owner','555','establishment');
INSERT INTO public.establishments(id,owner_id,name,is_verified) VALUES
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000005','Owned Place',false);
INSERT INTO public.reviews(id,tourist_id,destination_id,stars,review_text) VALUES
 ('30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',
  '40000000-0000-4000-8000-000000000001',4,'Original review');
INSERT INTO public.reviews_legacy(id,place_name,author_name,rating,comment,date_string) VALUES
 ('50000000-0000-4000-8000-000000000001','Old Place','Legacy Author',4.0,'Legacy','2026-01-01');
INSERT INTO public.destinations(id,is_active,is_verified) VALUES
 ('30000000-0000-4000-8000-000000000001',true,true),
 ('30000000-0000-4000-8000-000000000002',true,true),
 ('30000000-0000-4000-8000-000000000003',false,true),
 ('30000000-0000-4000-8000-000000000004',true,false),
 ('40000000-0000-4000-8000-000000000001',true,true);
INSERT INTO public.tourist_details(user_id,preferred_categories) VALUES
 ('10000000-0000-4000-8000-000000000001','{}'),
 ('10000000-0000-4000-8000-000000000002',ARRAY['museum']::text[]);

-- Baseline direct grants intentionally model the broad pre-hardening state.
GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER
  ON public.profiles,public.establishments,public.reviews,public.reviews_legacy,
     public.tourist_details TO anon,authenticated,service_role;
DO $broad_column_grants$
DECLARE v_table text; v_column text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['profiles','establishments','reviews',
                                  'reviews_legacy','tourist_details'] LOOP
    FOR v_column IN SELECT a.attname FROM pg_catalog.pg_attribute AS a
      WHERE a.attrelid=format('public.%I',v_table)::regclass
        AND a.attnum > 0 AND NOT a.attisdropped
    LOOP
      EXECUTE format(
        'GRANT SELECT (%1$I), INSERT (%1$I), UPDATE (%1$I), REFERENCES (%1$I) '
        || 'ON TABLE public.%2$I TO anon,authenticated,service_role',
        v_column,v_table
      );
    END LOOP;
  END LOOP;
END;
$broad_column_grants$;

-- Task 100B synthetic schema extension: production-like destination fields
-- and reviewable tourist-submitted location verification requests.
ALTER TABLE public.destinations
  ADD COLUMN name text,
  ADD COLUMN location text,
  ADD COLUMN description text,
  ADD COLUMN lat double precision,
  ADD COLUMN lng double precision,
  ADD COLUMN category text,
  ADD COLUMN status text NOT NULL DEFAULT 'inactive';
CREATE TABLE public.location_verifications (
  id uuid PRIMARY KEY,
  name text NOT NULL,
  address text NOT NULL,
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  category text NOT NULL,
  submitted_by uuid NOT NULL REFERENCES auth.users(id),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  reviewed_by uuid REFERENCES auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.location_verifications ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.location_verifications TO anon,authenticated,service_role;
INSERT INTO public.location_verifications(id,name,address,lat,lng,category,submitted_by)
VALUES ('60000000-0000-4000-8000-000000000001','Pending Site','Example address',6.9,125.7,
  'Nature','10000000-0000-4000-8000-000000000001');

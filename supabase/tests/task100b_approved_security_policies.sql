-- Synthetic tests for Task 100B only. Run after fixture, migration 008,
-- Task 100, migrations 009/010, then candidate Task 100B. Never use MAIN.
BEGIN;

DO $baseline_checks$
BEGIN
  IF EXISTS (SELECT 1 FROM public.tourist_details WHERE preferences_confirmed OR preferences_confirmed_at IS NOT NULL) THEN
    RAISE EXCEPTION 'Task 100B reset failed to conservatively invalidate local confirmation state';
  END IF;
  IF (SELECT count(*) FROM pg_constraint WHERE conrelid='public.establishments'::regclass
      AND contype='u' AND pg_get_constraintdef(oid) LIKE '%owner_id%') > 0 THEN
    RAISE EXCEPTION 'Establishments remain single-owner unique';
  END IF;
  IF public.consume_username_signin_rate_limit(repeat('a',64),repeat('b',64)) THEN
    RAISE EXCEPTION 'Username sign-in must fail closed without configured rate limits';
  END IF;
END;
$baseline_checks$;

-- Public directory projections fail closed until records have each explicit state.
SET LOCAL ROLE anon;
DO $anonymous_checks$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.public_establishments;
  IF v_count<>0 THEN RAISE EXCEPTION 'Unqualified establishment became public'; END IF;
  SELECT count(*) INTO v_count FROM public.public_profiles;
  IF v_count<>0 THEN RAISE EXCEPTION 'No-review profile became public'; END IF;
  SELECT count(*) INTO v_count FROM public.public_legacy_reviews;
  IF v_count<>1 THEN RAISE EXCEPTION 'Historical read-only legacy review projection unavailable'; END IF;
  BEGIN
    PERFORM * FROM public.reviews_legacy;
    RAISE EXCEPTION 'Anonymous user read legacy reviews';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END;
$anonymous_checks$;
RESET ROLE;

-- Tourist submits an application; approval creates a linked but unverified,
-- inactive, unpublished establishment and records actor/reason history.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"aal":"aal1"}',true);
SELECT public.submit_establishment_owner_application(
  'Approved Synthetic Lodge',
  '{"address":"Synthetic Road","category":"Accommodation","description":"test"}'::jsonb
);
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.decide_establishment_owner_application(
  (SELECT id FROM public.establishment_owner_applications
   WHERE establishment_name='Approved Synthetic Lodge'),true,'Synthetic approval evidence reviewed'
);
RESET ROLE;
DO $owner_application_checks$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id='10000000-0000-4000-8000-000000000001' AND role='establishment') THEN
    RAISE EXCEPTION 'Approved applicant role not assigned';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.establishments WHERE owner_id='10000000-0000-4000-8000-000000000001'
      AND name='Approved Synthetic Lodge' AND NOT is_verified AND NOT is_active AND NOT is_published) THEN
    RAISE EXCEPTION 'New establishment was verified or published on approval';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.security_audit_events WHERE action='establishment_owner_application_decision'
      AND actor_id='10000000-0000-4000-8000-000000000003' AND reason='Synthetic approval evidence reviewed') THEN
    RAISE EXCEPTION 'Owner application decision audit missing';
  END IF;
END;
$owner_application_checks$;

-- Privileged role operations require AAL2 and cannot manage SuperAdmin accounts.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT set_config('request.jwt.claims','{"aal":"aal1"}',true);
DO $mfa_role_check$
BEGIN
  BEGIN
    PERFORM public.admin_assign_user_role('10000000-0000-4000-8000-000000000002','administrator','test');
    RAISE EXCEPTION 'Role change succeeded below AAL2';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END;
$mfa_role_check$;
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $super_admin_guard$
BEGIN
  BEGIN
    PERFORM public.admin_assign_user_role('10000000-0000-4000-8000-000000000004','tourist','test');
    RAISE EXCEPTION 'Application RPC revoked SuperAdmin';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    PERFORM public.admin_assign_user_role('10000000-0000-4000-8000-000000000002','super_admin','test');
    RAISE EXCEPTION 'Application RPC provisioned SuperAdmin';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
END;
$super_admin_guard$;
RESET ROLE;

-- AAL2 review moderation is explicit. Public author profile appears only once
-- an eligible review is explicitly published.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.moderate_review('30000000-0000-4000-8000-000000000001',true,'Synthetic review approval');
RESET ROLE;
SET LOCAL ROLE anon;
DO $published_review_projection$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.public_profiles
    WHERE id='10000000-0000-4000-8000-000000000001';
  IF v_count<>1 THEN RAISE EXCEPTION 'Eligible review author projection absent'; END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public'
      AND table_name='public_profiles' AND column_name IN ('email','phone','role','username')) THEN
    RAISE EXCEPTION 'Sensitive profile field exposed';
  END IF;
END;
$published_review_projection$;
RESET ROLE;

-- Votes are identity-scoped, changeable, removable, and do not modify historical counters.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT public.set_review_vote('30000000-0000-4000-8000-000000000001',true);
SELECT public.set_review_vote('30000000-0000-4000-8000-000000000001',false);
DO $vote_checks$
BEGIN
  IF (SELECT helpful_yes FROM public.public_review_vote_totals WHERE review_id='30000000-0000-4000-8000-000000000001')<>0
     OR (SELECT helpful_no FROM public.public_review_vote_totals WHERE review_id='30000000-0000-4000-8000-000000000001')<>1 THEN
    RAISE EXCEPTION 'Vote change did not leave one effective vote';
  END IF;
  IF (SELECT helpful_yes FROM public.reviews WHERE id='30000000-0000-4000-8000-000000000001')<>0 THEN
    RAISE EXCEPTION 'New vote changed the historical counter';
  END IF;
END;
$vote_checks$;
SELECT public.remove_review_vote('30000000-0000-4000-8000-000000000001');
RESET ROLE;

-- Legacy review remains administrator-only and read-only; AAL2 moderator can hide it.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.moderate_legacy_review('50000000-0000-4000-8000-000000000001',true,'Synthetic legacy moderation');
DO $legacy_hidden$
BEGIN
  IF (SELECT moderation_state FROM public.reviews_legacy WHERE id='50000000-0000-4000-8000-000000000001')<>'hidden' THEN
    RAISE EXCEPTION 'Legacy review moderation did not persist';
  END IF;
END;
$legacy_hidden$;
RESET ROLE;
SET LOCAL ROLE anon;
DO $legacy_visibility$
BEGIN
  IF EXISTS (SELECT 1 FROM public.public_legacy_reviews
      WHERE id='50000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Admin-hidden legacy review remains public';
  END IF;
END;
$legacy_visibility$;
RESET ROLE;

-- Establishment must be explicitly verified, active, and published. Each state
-- remains an independently audited administrator action.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.admin_set_establishment_verification(
  (SELECT id FROM public.establishments WHERE name='Approved Synthetic Lodge'),true,'Synthetic identity review'
);
SELECT public.admin_set_establishment_publication(
  (SELECT id FROM public.establishments WHERE name='Approved Synthetic Lodge'),true,true,'Synthetic publication review'
);
RESET ROLE;
SET LOCAL ROLE anon;
DO $directory_check$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.public_establishments WHERE name='Approved Synthetic Lodge') THEN
    RAISE EXCEPTION 'Qualified establishment not in public directory';
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public'
      AND table_name='public_establishments' AND column_name='owner_id') THEN
    RAISE EXCEPTION 'Owner identity column leaked in public establishment view';
  END IF;
END;
$directory_check$;
RESET ROLE;

-- Tourist cannot directly write protected destination state. Admin's approved
-- request path creates a verified, active destination atomically.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
DO $destination_direct_write$
BEGIN
  BEGIN
    UPDATE public.destinations SET is_verified=true WHERE id='30000000-0000-4000-8000-000000000003';
    RAISE EXCEPTION 'Tourist directly verified destination';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END;
$destination_direct_write$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.approve_location_verification('60000000-0000-4000-8000-000000000001','Synthetic location review');
RESET ROLE;
SET LOCAL ROLE anon;
DO $destination_public_read$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.destinations WHERE name='Pending Site' AND is_active AND is_verified) THEN
    RAISE EXCEPTION 'Approved eligible destination not visible';
  END IF;
  IF EXISTS (SELECT 1 FROM public.destinations WHERE id='30000000-0000-4000-8000-000000000003') THEN
    RAISE EXCEPTION 'Inactive destination exposed';
  END IF;
END;
$destination_public_read$;
RESET ROLE;

-- Username input format and uniqueness are checked server-side; old usernames
-- are not rewritten, and the authentication function exposes no email.
DO $username_checks$
DECLARE v_email text;
BEGIN
  INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
    ('70000000-0000-4000-8000-000000000001','new@example.test','{"username":"New_User"}');
  SELECT username INTO v_email FROM public.profiles WHERE id='70000000-0000-4000-8000-000000000001';
  IF v_email<>'New_User' THEN RAISE EXCEPTION 'Signup did not preserve chosen username'; END IF;
  BEGIN
    INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
      ('70000000-0000-4000-8000-000000000002','duplicate@example.test','{"username":"new_user"}');
    RAISE EXCEPTION 'Case-insensitive username duplicate accepted';
  EXCEPTION WHEN unique_violation THEN NULL; END;
  BEGIN
    INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
      ('70000000-0000-4000-8000-000000000003','bad@example.test','{"username":"bad name"}');
    RAISE EXCEPTION 'Invalid username accepted';
  EXCEPTION WHEN check_violation OR invalid_parameter_value THEN NULL; END;
  BEGIN
    INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
      ('70000000-0000-4000-8000-000000000004','reserved@example.test','{"username":"admin"}');
    RAISE EXCEPTION 'Reserved username accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
  v_email := public.resolve_username_signin_email('NEW_USER');
  IF v_email<>'new@example.test' THEN RAISE EXCEPTION 'Server-only case-insensitive username resolution failed'; END IF;
END;
$username_checks$;

-- Circuit mutations are protected even though the existing RPC remains.
INSERT INTO public.tourism_circuits(id,name,description,publication_state,created_by,updated_by)
VALUES ('80000000-0000-4000-8000-000000000001','Synthetic Circuit','Area grouping','unpublished',
  '10000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000003');
INSERT INTO public.tourism_circuit_destinations(circuit_id,destination_id,position)
VALUES ('80000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',0);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal1"}',true);
DO $circuit_mfa$
BEGIN
  BEGIN
    PERFORM public.save_tourism_circuit(
      '80000000-0000-4000-8000-000000000001','Synthetic Circuit','Area grouping','unpublished',
      ARRAY['40000000-0000-4000-8000-000000000001'::uuid],false
    );
    RAISE EXCEPTION 'AAL1 circuit mutation unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END;
$circuit_mfa$;
RESET ROLE;

ROLLBACK;

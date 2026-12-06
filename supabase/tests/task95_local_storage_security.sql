-- Run only on a fresh disposable loopback PostgreSQL database:
--   1. psql -v ON_ERROR_STOP=1 -f supabase/tests/fixtures/task95_local_storage_baseline.sql
--   2. psql -v ON_ERROR_STOP=1 -f supabase/migrations/009_server_persisted_itinerary_drafts.sql
--   3. psql -v ON_ERROR_STOP=1 -f supabase/migrations/010_tourism_circuit_catalog.sql
--   4. psql -v ON_ERROR_STOP=1 -f supabase/tests/task95_local_storage_security.sql
-- This script is not a MAIN/non-production migration test and does not use
-- deployed credentials, tables, data, or policy assumptions.

BEGIN;

DO $circuit_authorization_helper_privileges$
DECLARE v_helper pg_catalog.pg_proc;
BEGIN
  SELECT * INTO v_helper
  FROM pg_catalog.pg_proc
  WHERE oid = 'samal_nav_private.is_tourism_circuit_administrator()'::regprocedure;
  IF NOT v_helper.prosecdef OR v_helper.pronargs <> 0 THEN
    RAISE EXCEPTION 'circuit authorization helper must be zero-argument SECURITY DEFINER';
  END IF;
  IF NOT pg_catalog.has_function_privilege(
       'authenticated', v_helper.oid, 'EXECUTE'
     ) OR pg_catalog.has_function_privilege(
       'anon', v_helper.oid, 'EXECUTE'
     ) OR pg_catalog.has_function_privilege(
       'service_role', v_helper.oid, 'EXECUTE'
     ) OR EXISTS (
       SELECT 1 FROM pg_catalog.aclexplode(
         COALESCE(v_helper.proacl, pg_catalog.acldefault('f', v_helper.proowner))
       ) AS acl
       WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'circuit authorization helper has an unexpected effective EXECUTE grant';
  END IF;
END;
$circuit_authorization_helper_privileges$;

DO $service_role_has_no_private_draft_access$
BEGIN
  IF pg_catalog.has_table_privilege(
       'service_role', 'public.itinerary_drafts', 'SELECT'
     ) OR pg_catalog.has_table_privilege(
       'service_role', 'public.itinerary_drafts', 'INSERT'
     ) OR pg_catalog.has_table_privilege(
       'service_role', 'public.itinerary_drafts', 'UPDATE'
     ) OR pg_catalog.has_table_privilege(
       'service_role', 'public.itinerary_drafts', 'DELETE'
     ) OR pg_catalog.has_function_privilege(
       'service_role',
       'public.save_itinerary_draft(uuid,text,integer,jsonb,integer)',
       'EXECUTE'
     ) OR pg_catalog.has_function_privilege(
       'service_role',
       'public.remove_itinerary_draft(uuid,integer)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'service_role has unauthorized direct or RPC draft access';
  END IF;
END;
$service_role_has_no_private_draft_access$;

-- Circuit catalogue: only published records and their members are public.
SET LOCAL ROLE anon;
DO $anon_visibility$
DECLARE v_count integer;
BEGIN
  SELECT pg_catalog.count(*) INTO v_count FROM public.tourism_circuits;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'anonymous user saw unpublished circuit rows';
  END IF;
  BEGIN
    PERFORM public.save_tourism_circuit(
      '20000000-0000-4000-8000-000000000001', 'x', 'x', 'published',
      ARRAY['30000000-0000-4000-8000-000000000001']::uuid[], true
    );
    RAISE EXCEPTION 'anonymous circuit management unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$anon_visibility$;
RESET ROLE;

-- Tourists and establishment owners cannot manage circuits, even with direct
-- RPC invocation. Their profile role is loaded from the fixture, not a client
-- parameter; no Super Administrator branch is included.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true
);
DO $tourist_cannot_manage$
BEGIN
  BEGIN
    PERFORM public.save_tourism_circuit(
      '20000000-0000-4000-8000-000000000001', 'x', 'x', 'published',
      ARRAY['30000000-0000-4000-8000-000000000001']::uuid[], true
    );
    RAISE EXCEPTION 'tourist circuit management unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    UPDATE public.tourism_circuits SET name = 'direct write';
    RAISE EXCEPTION 'direct circuit update unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    UPDATE public.profiles SET role = 'administrator' WHERE id = auth.uid();
    RAISE EXCEPTION 'tourist profile role update unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$tourist_cannot_manage$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true
);
DO $establishment_cannot_manage$
BEGIN
  BEGIN
    PERFORM public.save_tourism_circuit(
      '20000000-0000-4000-8000-000000000001', 'x', 'x', 'published',
      ARRAY['30000000-0000-4000-8000-000000000001']::uuid[], true
    );
    RAISE EXCEPTION 'establishment owner circuit management unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$establishment_cannot_manage$;
RESET ROLE;

-- The Tourism Office Administrator can create/update/publish atomically.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true
);
SELECT public.save_tourism_circuit(
  '20000000-0000-4000-8000-000000000001', 'North grouping', 'Synthetic test grouping',
  'published', ARRAY[
    '30000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002'
  ]::uuid[], true
);
SELECT public.save_tourism_circuit(
  '20000000-0000-4000-8000-000000000002', 'Hidden grouping', 'Unpublished test grouping',
  'unpublished', ARRAY['30000000-0000-4000-8000-000000000001']::uuid[], true
);
SELECT public.save_tourism_circuit(
  '20000000-0000-4000-8000-000000000003', 'Archived grouping', 'Archived test grouping',
  'archived', ARRAY['30000000-0000-4000-8000-000000000002']::uuid[], true
);
DO $circuit_integrity$
BEGIN
  IF (SELECT pg_catalog.array_agg(member.destination_id ORDER BY member.position)
      FROM public.tourism_circuit_destinations AS member
      WHERE member.circuit_id = '20000000-0000-4000-8000-000000000001')
     <> ARRAY[
       '30000000-0000-4000-8000-000000000001'::uuid,
       '30000000-0000-4000-8000-000000000002'::uuid
     ] THEN
    RAISE EXCEPTION 'circuit UUID order was not retained';
  END IF;
  IF pg_catalog.has_table_privilege(
       'authenticated', 'public.tourism_circuit_destinations', 'INSERT'
     ) THEN
    RAISE EXCEPTION 'authenticated can bypass atomic circuit membership RPC';
  END IF;
  IF (SELECT pg_catalog.count(*) FROM public.tourism_circuits) <> 3
     OR NOT EXISTS (
       SELECT 1 FROM public.tourism_circuits
       WHERE id = '20000000-0000-4000-8000-000000000002'
         AND publication_state = 'unpublished'
     )
     OR NOT EXISTS (
       SELECT 1 FROM public.tourism_circuits
       WHERE id = '20000000-0000-4000-8000-000000000003'
         AND publication_state = 'archived'
     ) THEN
    RAISE EXCEPTION 'administrator could not inspect all management states';
  END IF;
END;
$circuit_integrity$;
RESET ROLE;

SET LOCAL ROLE anon;
DO $published_only$
DECLARE v_public_count integer;
DECLARE v_hidden_count integer;
DECLARE v_member_count integer;
DECLARE v_archived_count integer;
BEGIN
  SELECT pg_catalog.count(*) INTO v_public_count
  FROM public.tourism_circuits;
  SELECT pg_catalog.count(*) INTO v_hidden_count
  FROM public.tourism_circuits
  WHERE id = '20000000-0000-4000-8000-000000000002';
  SELECT pg_catalog.count(*) INTO v_member_count
  FROM public.tourism_circuit_destinations;
  SELECT pg_catalog.count(*) INTO v_archived_count
  FROM public.tourism_circuits
  WHERE publication_state = 'archived';
  IF v_public_count <> 1 OR v_hidden_count <> 0 OR v_member_count <> 2
     OR v_archived_count <> 0 THEN
    RAISE EXCEPTION 'anonymous visibility included unpublished or archived circuit data';
  END IF;
END;
$published_only$;
RESET ROLE;

-- A failing membership replacement leaves the prior circuit and its ordered
-- members intact because the RPC executes in one transaction.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true
);
DO $atomic_circuit_update$
BEGIN
  BEGIN
    PERFORM public.save_tourism_circuit(
      '20000000-0000-4000-8000-000000000001', 'Must roll back', 'Bad replacement',
      'published', ARRAY['30000000-0000-4000-8000-000000000003']::uuid[], false
    );
    RAISE EXCEPTION 'inactive destination unexpectedly accepted';
  EXCEPTION WHEN foreign_key_violation THEN
    NULL;
  END;
  IF (SELECT name FROM public.tourism_circuits
      WHERE id = '20000000-0000-4000-8000-000000000001') <> 'North grouping'
     OR (SELECT pg_catalog.count(*) FROM public.tourism_circuit_destinations
         WHERE circuit_id = '20000000-0000-4000-8000-000000000001') <> 2 THEN
    RAISE EXCEPTION 'failed circuit update did not roll back atomically';
  END IF;
  BEGIN
    PERFORM public.save_tourism_circuit(
      '20000000-0000-4000-8000-000000000001', 'Duplicate', 'Duplicate membership',
      'published', ARRAY[
        '30000000-0000-4000-8000-000000000001',
        '30000000-0000-4000-8000-000000000001'
      ]::uuid[], false
    );
    RAISE EXCEPTION 'duplicate circuit membership unexpectedly accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
END;
$atomic_circuit_update$;
RESET ROLE;

-- The deferred invariant prevents any published parent from committing empty.
DO $published_nonempty_constraint$
DECLARE v_id uuid := '20000000-0000-4000-8000-000000000099';
BEGIN
  BEGIN
    INSERT INTO public.tourism_circuits (
      id, name, description, publication_state, created_by, updated_by
    ) VALUES (
      v_id, 'Empty', 'Should fail at constraint boundary', 'published',
      '10000000-0000-4000-8000-000000000003',
      '10000000-0000-4000-8000-000000000003'
    );
    SET CONSTRAINTS ALL IMMEDIATE;
    RAISE EXCEPTION 'empty published circuit unexpectedly committed';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
  IF EXISTS (SELECT 1 FROM public.tourism_circuits WHERE id = v_id) THEN
    RAISE EXCEPTION 'empty published circuit remained after failed transaction';
  END IF;
END;
$published_nonempty_constraint$;

-- Drafts are private, authenticated, versioned, and method-compatible. The
-- embedded Pre-Booked record remains JSON within this tourist-owned draft and
-- never enters public.reservations or payment tables.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true
);
SELECT public.save_itinerary_draft(
  '50000000-0000-4000-8000-000000000001', 'manualSelection', 1,
  '{
    "id":"50000000-0000-4000-8000-000000000001",
    "method":"manualSelection",
    "stage":"draftReview",
    "createdAt":"2026-12-01T00:00:00Z",
    "updatedAt":"2026-12-01T00:00:00Z",
    "trip":{"durationDays":1,"availableHoursPerDay":8},
    "stops":[],"selectedCircuits":[],"carsRunReference":null,
    "preBookedReservations":[{"id":"prebooked-synthetic-1","type":"dining"}]
  }'::jsonb,
  0
);
DO $draft_isolation$
DECLARE v_count integer;
BEGIN
  SELECT pg_catalog.count(*) INTO v_count FROM public.itinerary_drafts;
  IF v_count <> 1 THEN RAISE EXCEPTION 'tourist could not read own draft'; END IF;
  IF pg_catalog.has_table_privilege('authenticated', 'public.itinerary_drafts', 'UPDATE')
     OR pg_catalog.has_table_privilege('authenticated', 'public.itinerary_drafts', 'DELETE') THEN
    RAISE EXCEPTION 'tourist can bypass versioned server-draft RPCs';
  END IF;
  BEGIN
    UPDATE public.itinerary_drafts SET tourist_id = '10000000-0000-4000-8000-000000000002';
    RAISE EXCEPTION 'direct draft owner reassignment unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$draft_isolation$;
SELECT public.save_itinerary_draft(
  '50000000-0000-4000-8000-000000000001', 'manualSelection', 1,
  '{
    "id":"50000000-0000-4000-8000-000000000001",
    "method":"manualSelection",
    "stage":"draftReview",
    "createdAt":"2026-12-01T00:00:00Z",
    "updatedAt":"2026-12-02T00:00:00Z",
    "trip":{"durationDays":1,"availableHoursPerDay":8},
    "stops":[],"selectedCircuits":[],"carsRunReference":null,
    "preBookedReservations":[{"id":"prebooked-synthetic-1","type":"dining"}]
  }'::jsonb,
  1
);
DO $draft_conflict$
BEGIN
  BEGIN
    PERFORM public.save_itinerary_draft(
      '50000000-0000-4000-8000-000000000001', 'manualSelection', 1,
      '{
        "id":"50000000-0000-4000-8000-000000000001",
        "method":"manualSelection","stage":"draftReview",
        "trip":{"durationDays":1,"availableHoursPerDay":8},
        "stops":[],"selectedCircuits":[],"carsRunReference":null,
        "preBookedReservations":[]
      }'::jsonb,
      1
    );
    RAISE EXCEPTION 'stale draft version unexpectedly overwrote saved data';
  EXCEPTION WHEN serialization_failure THEN
    NULL;
  END;
END;
$draft_conflict$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000002', true
);
DO $cross_account_draft_denied$
DECLARE v_count integer;
BEGIN
  SELECT pg_catalog.count(*) INTO v_count FROM public.itinerary_drafts;
  IF v_count <> 0 THEN RAISE EXCEPTION 'tourist read another account draft'; END IF;
  BEGIN
    PERFORM public.remove_itinerary_draft(
      '50000000-0000-4000-8000-000000000001', 2
    );
    RAISE EXCEPTION 'cross-account draft delete unexpectedly succeeded';
  EXCEPTION WHEN no_data_found THEN
    NULL;
  END;
END;
$cross_account_draft_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true
);
DO $admin_private_draft_denied$
DECLARE v_count integer;
BEGIN
  SELECT pg_catalog.count(*) INTO v_count FROM public.itinerary_drafts;
  IF v_count <> 0 THEN RAISE EXCEPTION 'administrator read a private tourist draft'; END IF;
END;
$admin_private_draft_denied$;
RESET ROLE;

SET LOCAL ROLE anon;
DO $anonymous_draft_denied$
BEGIN
  BEGIN
    PERFORM 1 FROM public.itinerary_drafts;
    RAISE EXCEPTION 'anonymous draft access unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$anonymous_draft_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true
);
SELECT public.remove_itinerary_draft(
  '50000000-0000-4000-8000-000000000001', 2
);
DO $draft_removed$
BEGIN
  IF EXISTS (SELECT 1 FROM public.itinerary_drafts
             WHERE id = '50000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'owner draft removal failed';
  END IF;
END;
$draft_removed$;
RESET ROLE;

ROLLBACK;

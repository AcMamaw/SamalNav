-- Task 100D synthetic security assertions. Run only after the Task 100/100B/
-- 100C local candidate sequence on a fresh disposable database. Never use MAIN.
BEGIN;

DO $fixture$
BEGIN
  PERFORM pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
  INSERT INTO auth.users(id, email, raw_user_meta_data)
  VALUES ('10000000-0000-4000-8000-000000000006', 'super2@example.test',
          '{"username":"super2"}');
  UPDATE public.profiles SET role='super_admin'
  WHERE id='10000000-0000-4000-8000-000000000006';
END;
$fixture$;

-- AAL2 Super Administrator may submit a Tourism Administrator request, but
-- the unresolved ownership-verification policy keeps execution blocked.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
DO $authorized_blocked$
DECLARE v_result text;
BEGIN
  v_result := public.task100d_request_admin_mfa_recovery(
    '10000000-0000-4000-8000-000000000003',
    '60000000-0000-4000-8000-000000000001'
  );
  IF v_result <> 'blocked_ownership_verification_policy_unconfigured' THEN
    RAISE EXCEPTION 'Recovery did not remain fail-closed.';
  END IF;
END;
$authorized_blocked$;
RESET ROLE;

DO $audit_check$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.security_audit_events
    WHERE actor_id='10000000-0000-4000-8000-000000000004'
      AND target_id='10000000-0000-4000-8000-000000000003'
      AND action='admin_mfa_recovery_blocked'
      AND new_value->>'request_id'='60000000-0000-4000-8000-000000000001'
      AND new_value->>'status'='blocked'
      AND new_value->>'reason_code'='ownership_verification_policy_unconfigured'
  ) THEN
    RAISE EXCEPTION 'Blocked recovery attempt was not recorded.';
  END IF;
END;
$audit_check$;

-- Repeating the same request identifier cannot create a second operation or
-- duplicate audit record.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
DO $duplicate_request$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000001'
    );
    RAISE EXCEPTION 'Repeated request identifier was accepted.';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END;
$duplicate_request$;
RESET ROLE;

-- AAL1 and non-Super-Administrator actors are denied.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal1"}', true);
DO $aal1_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000002'
    );
    RAISE EXCEPTION 'AAL1 recovery request was accepted.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$aal1_denied$;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
DO $administrator_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000003'
    );
    RAISE EXCEPTION 'Tourism Administrator initiated recovery.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$administrator_denied$;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000005', true);
DO $owner_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'Establishment Owner initiated recovery.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$owner_denied$;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
DO $tourist_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000010'
    );
    RAISE EXCEPTION 'Tourist initiated recovery.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$tourist_denied$;
RESET ROLE;

-- Self-recovery, Super Administrator targets, missing targets, and changed
-- target roles are rejected by server-side profile checks.
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
DO $self_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000004',
      '60000000-0000-4000-8000-000000000005'
    );
    RAISE EXCEPTION 'Super Administrator self-recovery was accepted.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$self_denied$;
DO $superadmin_target_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000006',
      '60000000-0000-4000-8000-000000000006'
    );
    RAISE EXCEPTION 'Super Administrator target was accepted.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$superadmin_target_denied$;
DO $missing_target_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000099',
      '60000000-0000-4000-8000-000000000007'
    );
    RAISE EXCEPTION 'Missing target was accepted.';
  EXCEPTION WHEN no_data_found THEN NULL;
  END;
END;
$missing_target_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
DO $null_target_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      NULL,
      '60000000-0000-4000-8000-000000000008'
    );
    RAISE EXCEPTION 'Null target was accepted.';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
END;
$null_target_denied$;
RESET ROLE;

-- The request re-reads the target's current role. A role changed away from
-- administrator is not eligible; no factor operation exists after this guard.
UPDATE public.profiles SET role='tourist'
WHERE id='10000000-0000-4000-8000-000000000003';
SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000004', true);
SELECT pg_catalog.set_config('request.jwt.claims', '{"aal":"aal2"}', true);
DO $changed_role_denied$
BEGIN
  BEGIN
    PERFORM public.task100d_request_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000009'
    );
    RAISE EXCEPTION 'Changed target role was accepted.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$changed_role_denied$;
RESET ROLE;
UPDATE public.profiles SET role='administrator'
WHERE id='10000000-0000-4000-8000-000000000003';

-- Password recovery remains outside this RPC; deleting an MFA factor is never
-- exposed through this boundary, and therefore cannot itself restore access.
ROLLBACK;

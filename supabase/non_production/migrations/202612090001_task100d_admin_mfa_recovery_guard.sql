-- Task 100D candidate: SEC-D12 guarded administrator MFA recovery request.
-- Local synthetic validation only. Keep outside normal migration discovery.
-- This records and blocks requests until an approved account-ownership
-- verification procedure is implemented. It never mutates Supabase Auth.

BEGIN;

DO $preflight$
BEGIN
  IF current_setting('server_version_num')::integer < 150000
     OR to_regclass('public.profiles') IS NULL
     OR to_regclass('public.security_audit_events') IS NULL
     OR to_regprocedure('auth.uid()') IS NULL
     OR to_regprocedure('public.current_user_role()') IS NULL
     OR to_regprocedure('public.task100b_has_aal2()') IS NULL THEN
    RAISE EXCEPTION 'Task 100D requires the reviewed Task 100B/100C security baseline.';
  END IF;
END;
$preflight$;

-- A stable request id makes a retried request idempotent in the audit trail.
CREATE UNIQUE INDEX IF NOT EXISTS security_audit_admin_mfa_recovery_request_uidx
  ON public.security_audit_events ((new_value->>'request_id'))
  WHERE action = 'admin_mfa_recovery_blocked';

CREATE OR REPLACE FUNCTION public.task100d_request_admin_mfa_recovery(
  p_target_user_id uuid,
  p_request_id uuid
) RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid;
  v_target_role text;
BEGIN
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'super_admin'
     OR NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 Super Administrator authorization is required.'
      USING ERRCODE = '42501';
  END IF;

  IF p_target_user_id IS NULL OR p_request_id IS NULL THEN
    RAISE EXCEPTION 'Target account and request identifier are required.'
      USING ERRCODE = '22023';
  END IF;
  IF p_target_user_id = v_actor_id THEN
    RAISE EXCEPTION 'Self-approved MFA recovery is prohibited.'
      USING ERRCODE = '42501';
  END IF;

  SELECT profile.role INTO v_target_role
  FROM public.profiles AS profile
  WHERE profile.id = p_target_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Target account was not found.' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_role IS DISTINCT FROM 'administrator' THEN
    RAISE EXCEPTION 'Application recovery is limited to Tourism Administrator accounts.'
      USING ERRCODE = '42501';
  END IF;

  -- SEC-D12 has no approved ownership-verification procedure yet. Record the
  -- authorized attempt, but do not permit any factor-management operation.
  INSERT INTO public.security_audit_events (
    actor_id, target_id, action, old_value, new_value, reason
  ) VALUES (
    v_actor_id,
    p_target_user_id,
    'admin_mfa_recovery_blocked',
    pg_catalog.jsonb_build_object('role', v_target_role),
    pg_catalog.jsonb_build_object(
      'request_id', p_request_id,
      'status', 'blocked',
      'reason_code', 'ownership_verification_policy_unconfigured'
    ),
    'Recovery blocked: account-ownership verification procedure is not configured.'
  );

  RETURN 'blocked_ownership_verification_policy_unconfigured';
END;
$function$;

REVOKE ALL ON FUNCTION public.task100d_request_admin_mfa_recovery(uuid, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.task100d_request_admin_mfa_recovery(uuid, uuid)
  TO authenticated;
GRANT SELECT ON public.profiles TO samal_nav_security_workflow_executor;
GRANT INSERT ON public.security_audit_events TO samal_nav_security_workflow_executor;
GRANT USAGE, SELECT ON SEQUENCE public.security_audit_events_id_seq
  TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.task100d_request_admin_mfa_recovery(uuid, uuid)
  OWNER TO samal_nav_security_workflow_executor;

COMMIT;

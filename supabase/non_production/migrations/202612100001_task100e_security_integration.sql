-- Task 100E candidate extension. Local/disposable validation only.
-- Not for normal migration discovery, production, or MAIN.

BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('public.review_votes') IS NULL
     OR to_regclass('public.security_audit_events') IS NULL
     OR to_regclass('public.profiles') IS NULL
     OR to_regprocedure('auth.uid()') IS NULL
     OR to_regprocedure('public.task100b_has_aal2()') IS NULL THEN
    RAISE EXCEPTION 'Task 100E requires the reviewed Task 100B/100C/100D baseline.';
  END IF;
END;
$preflight$;

-- SEC-D07: voters may read only their own effective vote through this RPC;
-- individual vote rows remain private. Public totals continue through the
-- aggregate view and no historical counter is rewritten.
CREATE OR REPLACE FUNCTION public.get_my_review_vote_states(p_review_ids uuid[])
RETURNS TABLE(review_id uuid,is_helpful boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT vote.review_id,vote.is_helpful
  FROM public.review_votes AS vote
  WHERE auth.uid() IS NOT NULL
    AND vote.voter_id=auth.uid()
    AND vote.review_id=ANY(COALESCE(p_review_ids,ARRAY[]::uuid[]));
$function$;
REVOKE ALL ON FUNCTION public.get_my_review_vote_states(uuid[]) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_review_vote_states(uuid[]) TO authenticated;
ALTER FUNCTION public.get_my_review_vote_states(uuid[]) OWNER TO samal_nav_security_workflow_executor;

-- SEC-D13: owner-managed allowlist records who may attest/approve recovery.
-- It is empty by default. No app role can add or edit authorizers.
CREATE TABLE IF NOT EXISTS public.admin_mfa_recovery_authorizers (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  may_verify boolean NOT NULL DEFAULT false,
  may_approve boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (may_verify OR may_approve)
);
ALTER TABLE public.admin_mfa_recovery_authorizers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.admin_mfa_recovery_authorizers FROM PUBLIC,anon,authenticated,service_role;
CREATE POLICY security_workflow_recovery_authorizer_select
  ON public.admin_mfa_recovery_authorizers FOR SELECT
  TO samal_nav_security_workflow_executor USING (true);

CREATE TABLE IF NOT EXISTS public.admin_mfa_recovery_verifications (
  request_id uuid PRIMARY KEY,
  target_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  request_created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  verification_method text,
  email_ownership_verified boolean,
  institutional_identity_verified boolean,
  current_admin_authorization_verified boolean,
  verified_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  verified_at timestamptz,
  approved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  approved_at timestamptz,
  execution_outcome text NOT NULL DEFAULT 'not_executed'
    CHECK (execution_outcome IN ('not_executed','succeeded','failed','partial')),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (target_user_id<>requested_by),
  CHECK (verified_by IS NULL OR target_user_id<>verified_by),
  CHECK (approved_by IS NULL OR target_user_id<>approved_by),
  CHECK (
    (verified_at IS NULL AND verified_by IS NULL)
    OR (verified_at IS NOT NULL AND verified_by IS NOT NULL)
  ),
  CHECK (
    (approved_at IS NULL AND approved_by IS NULL)
    OR (approved_at IS NOT NULL AND approved_by IS NOT NULL)
  )
);
ALTER TABLE public.admin_mfa_recovery_verifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.admin_mfa_recovery_verifications FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE ON public.admin_mfa_recovery_verifications TO samal_nav_security_workflow_executor;
CREATE POLICY security_workflow_admin_mfa_recovery_select
  ON public.admin_mfa_recovery_verifications FOR SELECT
  TO samal_nav_security_workflow_executor USING (true);
CREATE POLICY security_workflow_admin_mfa_recovery_insert
  ON public.admin_mfa_recovery_verifications FOR INSERT
  TO samal_nav_security_workflow_executor WITH CHECK (true);
CREATE POLICY security_workflow_admin_mfa_recovery_update
  ON public.admin_mfa_recovery_verifications FOR UPDATE
  TO samal_nav_security_workflow_executor USING (true) WITH CHECK (true);

CREATE OR REPLACE FUNCTION public.task100e_begin_admin_mfa_recovery(
  p_target_user_id uuid,p_request_id uuid
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_actor uuid; v_role text;
BEGIN
  v_actor:=auth.uid();
  IF v_actor IS NULL OR public.current_user_role() IS DISTINCT FROM 'super_admin'
     OR NOT public.task100b_has_aal2() THEN
    RAISE EXCEPTION 'AAL2 Super Administrator authorization is required.' USING ERRCODE='42501';
  END IF;
  IF p_target_user_id IS NULL OR p_request_id IS NULL OR p_target_user_id=v_actor THEN
    RAISE EXCEPTION 'A distinct target and request identifier are required.' USING ERRCODE='22023';
  END IF;
  SELECT profile.role INTO v_role FROM public.profiles AS profile WHERE profile.id=p_target_user_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Target account was not found.' USING ERRCODE='P0002'; END IF;
  IF v_role IS DISTINCT FROM 'administrator' THEN
    RAISE EXCEPTION 'Application recovery is limited to Tourism Administrators.' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.admin_mfa_recovery_verifications(request_id,target_user_id,requested_by)
    VALUES(p_request_id,p_target_user_id,v_actor);
  INSERT INTO public.security_audit_events(actor_id,target_id,action,old_value,new_value,reason)
    VALUES(v_actor,p_target_user_id,'admin_mfa_recovery_requested',
      pg_catalog.jsonb_build_object('role',v_role),
      pg_catalog.jsonb_build_object('request_id',p_request_id,'status','pending_verification'),
      'Administrative MFA recovery request opened; no Auth operation is authorized.');
END;
$function$;

CREATE OR REPLACE FUNCTION public.task100e_record_admin_mfa_verification(
  p_request_id uuid,p_target_user_id uuid,p_verification_method text,
  p_email_ownership_verified boolean,p_institutional_identity_verified boolean,
  p_current_admin_authorization_verified boolean
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_actor uuid; v_request public.admin_mfa_recovery_verifications%ROWTYPE;
BEGIN
  v_actor:=auth.uid();
  IF v_actor IS NULL OR NOT public.task100b_has_aal2()
     OR NOT EXISTS (SELECT 1 FROM public.admin_mfa_recovery_authorizers a
       WHERE a.user_id=v_actor AND a.may_verify AND a.is_active) THEN
    RAISE EXCEPTION 'AAL2 authorized recovery verifier is required.' USING ERRCODE='42501';
  END IF;
  IF p_request_id IS NULL OR p_target_user_id IS NULL OR p_verification_method IS NULL
     OR length(pg_catalog.btrim(p_verification_method))=0
     OR p_email_ownership_verified IS NULL OR p_institutional_identity_verified IS NULL
     OR p_current_admin_authorization_verified IS NULL THEN
    RAISE EXCEPTION 'Complete request-bound verification attestation is required.' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_request FROM public.admin_mfa_recovery_verifications r
    WHERE r.request_id=p_request_id AND r.target_user_id=p_target_user_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Recovery request/account binding not found.' USING ERRCODE='P0002'; END IF;
  IF v_request.verified_at IS NOT NULL THEN
    RAISE EXCEPTION 'Recovery verification is immutable once recorded.' USING ERRCODE='23505';
  END IF;
  IF p_target_user_id=v_actor OR p_target_user_id=v_request.requested_by
     OR v_request.requested_by=v_actor THEN
    RAISE EXCEPTION 'Requester or target cannot certify ownership.' USING ERRCODE='42501';
  END IF;
  UPDATE public.admin_mfa_recovery_verifications SET
    verification_method=pg_catalog.btrim(p_verification_method),
    email_ownership_verified=p_email_ownership_verified,
    institutional_identity_verified=p_institutional_identity_verified,
    current_admin_authorization_verified=p_current_admin_authorization_verified,
    verified_by=v_actor,verified_at=clock_timestamp(),updated_at=clock_timestamp()
  WHERE request_id=p_request_id;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,new_value,reason)
    VALUES(v_actor,p_target_user_id,'admin_mfa_recovery_verification_recorded',
      pg_catalog.jsonb_build_object('request_id',p_request_id,
        'email_ownership_verified',p_email_ownership_verified,
        'institutional_identity_verified',p_institutional_identity_verified,
        'current_admin_authorization_verified',p_current_admin_authorization_verified),
      'Authorized verifier recorded request-bound verification outcomes.');
END;
$function$;

CREATE OR REPLACE FUNCTION public.task100e_approve_admin_mfa_recovery(
  p_request_id uuid,p_target_user_id uuid
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_actor uuid; v_request public.admin_mfa_recovery_verifications%ROWTYPE; v_role text;
BEGIN
  v_actor:=auth.uid();
  IF v_actor IS NULL OR NOT public.task100b_has_aal2()
     OR NOT EXISTS (SELECT 1 FROM public.admin_mfa_recovery_authorizers a
       WHERE a.user_id=v_actor AND a.may_approve AND a.is_active) THEN
    RAISE EXCEPTION 'AAL2 authorized recovery approver is required.' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_request FROM public.admin_mfa_recovery_verifications r
    WHERE r.request_id=p_request_id AND r.target_user_id=p_target_user_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Recovery request/account binding not found.' USING ERRCODE='P0002'; END IF;
  IF v_request.requested_by=v_actor OR v_request.verified_by=v_actor
     OR p_target_user_id=v_actor THEN
    RAISE EXCEPTION 'Requester, verifier, or target cannot approve recovery.' USING ERRCODE='42501';
  END IF;
  IF v_request.verified_at IS NULL OR v_request.email_ownership_verified IS DISTINCT FROM true
     OR v_request.institutional_identity_verified IS DISTINCT FROM true
     OR v_request.current_admin_authorization_verified IS DISTINCT FROM true THEN
    RETURN 'blocked_verification_incomplete';
  END IF;
  SELECT profile.role INTO v_role FROM public.profiles AS profile WHERE profile.id=p_target_user_id;
  IF NOT FOUND OR v_role IS DISTINCT FROM 'administrator' THEN
    RETURN 'blocked_target_role_changed';
  END IF;
  UPDATE public.admin_mfa_recovery_verifications SET
    approved_by=v_actor,approved_at=clock_timestamp(),updated_at=clock_timestamp()
  WHERE request_id=p_request_id AND approved_at IS NULL;
  IF NOT FOUND THEN RETURN 'already_approved_execution_disabled'; END IF;
  INSERT INTO public.security_audit_events(actor_id,target_id,action,new_value,reason)
    VALUES(v_actor,p_target_user_id,'admin_mfa_recovery_approved',
      pg_catalog.jsonb_build_object('request_id',p_request_id,
        'status','approved_execution_disabled'),
      'Approval recorded; Auth factor execution remains disabled pending validated server integration.');
  RETURN 'approved_execution_disabled';
END;
$function$;

REVOKE ALL ON FUNCTION public.task100e_begin_admin_mfa_recovery(uuid,uuid),
  public.task100e_record_admin_mfa_verification(uuid,uuid,text,boolean,boolean,boolean),
  public.task100e_approve_admin_mfa_recovery(uuid,uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.task100e_begin_admin_mfa_recovery(uuid,uuid),
  public.task100e_record_admin_mfa_verification(uuid,uuid,text,boolean,boolean,boolean),
  public.task100e_approve_admin_mfa_recovery(uuid,uuid) TO authenticated;
GRANT SELECT ON public.profiles TO samal_nav_security_workflow_executor;
GRANT INSERT ON public.security_audit_events TO samal_nav_security_workflow_executor;
GRANT USAGE,SELECT ON SEQUENCE public.security_audit_events_id_seq TO samal_nav_security_workflow_executor;
GRANT SELECT ON public.admin_mfa_recovery_authorizers TO samal_nav_security_workflow_executor;
GRANT SELECT,INSERT,UPDATE ON public.admin_mfa_recovery_verifications TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.task100e_begin_admin_mfa_recovery(uuid,uuid) OWNER TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.task100e_record_admin_mfa_verification(uuid,uuid,text,boolean,boolean,boolean) OWNER TO samal_nav_security_workflow_executor;
ALTER FUNCTION public.task100e_approve_admin_mfa_recovery(uuid,uuid) OWNER TO samal_nav_security_workflow_executor;

COMMIT;

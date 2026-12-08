-- Task 100E local synthetic assertions. Run only after Task 100/100B/100C/100D
-- candidates and this candidate migration on a fresh disposable database.
BEGIN;

SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
UPDATE public.reviews SET
  helpful_yes=4,helpful_no=2,publication_state='published'
WHERE id='30000000-0000-4000-8000-000000000001';

-- SEC-D07: private vote-state reads are scoped to auth.uid(); public totals
-- reflect the new vote while historical review counters remain unchanged.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT public.set_review_vote('30000000-0000-4000-8000-000000000001',true);
DO $my_vote$
BEGIN
  IF (SELECT is_helpful FROM public.get_my_review_vote_states(
      ARRAY['30000000-0000-4000-8000-000000000001'::uuid])) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Voter could not read own effective vote.';
  END IF;
END;
$my_vote$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
DO $other_vote_hidden$
BEGIN
  IF EXISTS (SELECT 1 FROM public.get_my_review_vote_states(
      ARRAY['30000000-0000-4000-8000-000000000001'::uuid])) THEN
    RAISE EXCEPTION 'Another vote was exposed across user accounts.';
  END IF;
END;
$other_vote_hidden$;
RESET ROLE;

-- Yes/no transitions, repeated identical setting, and removal maintain one
-- effective vote and never alter the preserved historical count.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT public.set_review_vote('30000000-0000-4000-8000-000000000001',true);
SELECT public.set_review_vote('30000000-0000-4000-8000-000000000001',true);
DO $same_vote_idempotent$
BEGIN
  IF (SELECT helpful_yes FROM public.public_review_vote_totals
      WHERE review_id='30000000-0000-4000-8000-000000000001')<>1 THEN
    RAISE EXCEPTION 'Repeated identical vote was not idempotent.';
  END IF;
END;
$same_vote_idempotent$;
SELECT public.set_review_vote('30000000-0000-4000-8000-000000000001',false);
DO $vote_changed$
BEGIN
  IF (SELECT helpful_no FROM public.public_review_vote_totals
      WHERE review_id='30000000-0000-4000-8000-000000000001')<>1
     OR (SELECT helpful_yes FROM public.public_review_vote_totals
      WHERE review_id='30000000-0000-4000-8000-000000000001')<>0 THEN
    RAISE EXCEPTION 'Changing vote did not replace the effective vote.';
  END IF;
END;
$vote_changed$;
SELECT public.remove_review_vote('30000000-0000-4000-8000-000000000001');
DO $vote_removed$
BEGIN
  IF EXISTS (SELECT 1 FROM public.public_review_vote_totals
      WHERE review_id='30000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Vote removal did not remove the effective vote.';
  END IF;
  IF (SELECT helpful_yes FROM public.reviews
      WHERE id='30000000-0000-4000-8000-000000000001')<>4
     OR (SELECT helpful_no FROM public.reviews
      WHERE id='30000000-0000-4000-8000-000000000001')<>2 THEN
    RAISE EXCEPTION 'Vote actions changed a historical helpfulness count.';
  END IF;
END;
$vote_removed$;
RESET ROLE;

SET LOCAL ROLE anon;
DO $guest_denied$
BEGIN
  BEGIN
    PERFORM public.set_review_vote('30000000-0000-4000-8000-000000000001',true);
    RAISE EXCEPTION 'Guest vote was accepted.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$guest_denied$;
RESET ROLE;

-- A review author cannot vote on their own published review.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
DO $self_vote_denied$
BEGIN
  BEGIN
    PERFORM public.set_review_vote('30000000-0000-4000-8000-000000000001',true);
    RAISE EXCEPTION 'Review author could vote on their own review.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$self_vote_denied$;
RESET ROLE;

-- SEC-D13: owner-managed authorized verifiers/approvers are distinct, their
-- attestations bind to one request/account, and approval never executes Auth.
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
  ('10000000-0000-4000-8000-000000000007','verifier@example.test','{"username":"verifier"}'),
  ('10000000-0000-4000-8000-000000000008','approver@example.test','{"username":"approver"}'),
  ('10000000-0000-4000-8000-000000000006','super2@example.test','{"username":"super2"}');
UPDATE public.profiles SET role='administrator'
  WHERE id IN ('10000000-0000-4000-8000-000000000007','10000000-0000-4000-8000-000000000008');
UPDATE public.profiles SET role='super_admin'
  WHERE id='10000000-0000-4000-8000-000000000006';
INSERT INTO public.admin_mfa_recovery_authorizers(user_id,may_verify,may_approve)
VALUES ('10000000-0000-4000-8000-000000000007',true,false),
       ('10000000-0000-4000-8000-000000000008',false,true),
       ('10000000-0000-4000-8000-000000000003',true,false),
       ('10000000-0000-4000-8000-000000000004',true,false);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.task100e_begin_admin_mfa_recovery(
  '10000000-0000-4000-8000-000000000003',
  '60000000-0000-4000-8000-000000000020');
DO $duplicate_recovery_request$
BEGIN
  BEGIN
    PERFORM public.task100e_begin_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000003',
      '60000000-0000-4000-8000-000000000020');
    RAISE EXCEPTION 'Duplicate recovery request was accepted.';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END;
$duplicate_recovery_request$;
DO $superadmin_recovery_target_denied$
BEGIN
  BEGIN
    PERFORM public.task100e_begin_admin_mfa_recovery(
      '10000000-0000-4000-8000-000000000006',
      '60000000-0000-4000-8000-000000000021');
    RAISE EXCEPTION 'Super Administrator recovery target was accepted.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$superadmin_recovery_target_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $requester_self_certification_denied$
BEGIN
  BEGIN
    PERFORM public.task100e_record_admin_mfa_verification(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003',
      'controlled_attestation',true,true,true);
    RAISE EXCEPTION 'Recovery requester also verified the same request.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$requester_self_certification_denied$;
RESET ROLE;

-- A target cannot certify itself even if an erroneous owner fixture lists it;
-- AAL1 cannot attest, and incomplete email evidence cannot be approved.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $target_self_certification_denied$
BEGIN
  BEGIN
    PERFORM public.task100e_record_admin_mfa_verification(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003',
      'controlled_attestation',true,true,true);
    RAISE EXCEPTION 'Target account self-certified recovery evidence.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$target_self_certification_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000007',true);
SELECT set_config('request.jwt.claims','{"aal":"aal1"}',true);
DO $aal1_verifier_denied$
BEGIN
  BEGIN
    PERFORM public.task100e_record_admin_mfa_verification(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003',
      'controlled_attestation',true,true,true);
    RAISE EXCEPTION 'AAL1 verifier recorded evidence.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$aal1_verifier_denied$;
RESET ROLE;

-- An unlisted account cannot attest, despite supplying all true outcomes.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $unauthorized_verifier$
BEGIN
  BEGIN
    PERFORM public.task100e_record_admin_mfa_verification(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003',
      'controlled_attestation',true,true,true);
    RAISE EXCEPTION 'Unlisted verifier recorded recovery evidence.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$unauthorized_verifier$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000007',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $wrong_binding$
BEGIN
  BEGIN
    PERFORM public.task100e_record_admin_mfa_verification(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000001',
      'controlled_attestation',true,true,true);
    RAISE EXCEPTION 'Verification was accepted for a different account.';
  EXCEPTION WHEN no_data_found THEN NULL;
  END;
END;
$wrong_binding$;
SELECT public.task100e_record_admin_mfa_verification(
  '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003',
  'authorized_personnel_attestation',true,true,true);
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000008',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $approval_result$
BEGIN
  IF public.task100e_approve_admin_mfa_recovery(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003')
     <> 'approved_execution_disabled' THEN
    RAISE EXCEPTION 'Qualified request did not remain execution-disabled.';
  END IF;
END;
$approval_result$;
DO $duplicate_approval$
BEGIN
  IF public.task100e_approve_admin_mfa_recovery(
      '60000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003')
     <> 'already_approved_execution_disabled' THEN
    RAISE EXCEPTION 'Duplicate approval did not remain execution-disabled.';
  END IF;
END;
$duplicate_approval$;
RESET ROLE;

-- A separate request missing live registered-email verification remains blocked.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.task100e_begin_admin_mfa_recovery(
  '10000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000022');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000007',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.task100e_record_admin_mfa_verification(
  '60000000-0000-4000-8000-000000000022','10000000-0000-4000-8000-000000000003',
  'authorized_personnel_attestation',false,true,true);
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000008',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $incomplete_evidence_blocked$
BEGIN
  IF public.task100e_approve_admin_mfa_recovery(
      '60000000-0000-4000-8000-000000000022','10000000-0000-4000-8000-000000000003')
     <> 'blocked_verification_incomplete' THEN
    RAISE EXCEPTION 'Incomplete recovery evidence reached approval.';
  END IF;
END;
$incomplete_evidence_blocked$;
RESET ROLE;

-- Approval rechecks the live target role rather than trusting the role that
-- existed when the request was opened or verified.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.task100e_begin_admin_mfa_recovery(
  '10000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000024');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000007',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
SELECT public.task100e_record_admin_mfa_verification(
  '60000000-0000-4000-8000-000000000024','10000000-0000-4000-8000-000000000003',
  'authorized_personnel_attestation',true,true,true);
RESET ROLE;
UPDATE public.profiles SET role='tourist'
WHERE id='10000000-0000-4000-8000-000000000003';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000008',true);
SELECT set_config('request.jwt.claims','{"aal":"aal2"}',true);
DO $target_role_changed_before_approval$
BEGIN
  IF public.task100e_approve_admin_mfa_recovery(
      '60000000-0000-4000-8000-000000000024','10000000-0000-4000-8000-000000000003')
     <> 'blocked_target_role_changed' THEN
    RAISE EXCEPTION 'Recovery approval ignored the target role change.';
  END IF;
END;
$target_role_changed_before_approval$;
RESET ROLE;

DO $audit$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.security_audit_events
      WHERE target_id='10000000-0000-4000-8000-000000000003'
        AND action='admin_mfa_recovery_verification_recorded'
        AND new_value->>'request_id'='60000000-0000-4000-8000-000000000020')
     OR NOT EXISTS (SELECT 1 FROM public.security_audit_events
      WHERE target_id='10000000-0000-4000-8000-000000000003'
        AND action='admin_mfa_recovery_approved'
        AND new_value->>'status'='approved_execution_disabled')
     OR (SELECT execution_outcome FROM public.admin_mfa_recovery_verifications
         WHERE request_id='60000000-0000-4000-8000-000000000020')<>'not_executed' THEN
    RAISE EXCEPTION 'Recovery evidence/audit or execution boundary is incorrect.';
  END IF;
END;
$audit$;
ROLLBACK;

-- Run after the Task 100/100B candidate sequence and Task 100C candidate on a
-- fresh disposable local database only. All changes are rolled back.
BEGIN;

-- Create a self-contained inactive resource inside this rollback-only test;
-- the Task 100B approval fixture is scoped to its own rolled-back transaction.
INSERT INTO public.establishments(
  id, owner_id, name, is_verified, is_active, is_published
) VALUES (
  '60000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000005',
  'Task 100C Synthetic Lodge', false, false, false
);

DO $aal1_denial$
BEGIN
  PERFORM set_config('request.jwt.claims','{"aal":"aal1"}',true);
  BEGIN
    UPDATE public.establishments SET is_active=true
      WHERE name='Task 100C Synthetic Lodge';
    RAISE EXCEPTION 'AAL1 changed establishment publication state';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    UPDATE public.profiles SET role='tourist'
      WHERE id='10000000-0000-4000-8000-000000000003';
    RAISE EXCEPTION 'AAL1 changed a profile role';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    UPDATE public.reviews_legacy SET moderation_state='hidden'
      WHERE id='50000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'AAL1 moderated a legacy review';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END;
$aal1_denial$;

DO $aal2_allowance$
BEGIN
  PERFORM set_config('request.jwt.claims','{"aal":"aal2"}',true);
  UPDATE public.establishments SET is_active=true
    WHERE name='Task 100C Synthetic Lodge';
  IF NOT FOUND THEN RAISE EXCEPTION 'AAL2 state transition did not apply'; END IF;
END;
$aal2_allowance$;

ROLLBACK;

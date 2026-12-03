-- Add explicit preference confirmation to the application planning profile.
-- Existing records remain unconfirmed; no preference values are inferred.

ALTER TABLE public.tourist_details
  ADD COLUMN IF NOT EXISTS preferences_confirmed BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS preferences_confirmed_at TIMESTAMPTZ NULL;

ALTER TABLE public.tourist_details
  ALTER COLUMN preferences_confirmed SET DEFAULT FALSE;

UPDATE public.tourist_details
SET preferences_confirmed = FALSE,
    preferences_confirmed_at = NULL
WHERE preferences_confirmed IS NOT TRUE
   OR preferences_confirmed_at IS NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'tourist_details_preference_confirmation_consistency'
      AND conrelid = 'public.tourist_details'::regclass
  ) THEN
    ALTER TABLE public.tourist_details
      ADD CONSTRAINT tourist_details_preference_confirmation_consistency
      CHECK (
        (preferences_confirmed = FALSE AND preferences_confirmed_at IS NULL)
        OR
        (preferences_confirmed = TRUE AND preferences_confirmed_at IS NOT NULL)
      );
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.normalize_tourist_preference_confirmation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.preferences_confirmed IS DISTINCT FROM TRUE THEN
    NEW.preferences_confirmed := FALSE;
    NEW.preferences_confirmed_at := NULL;
  ELSE
    NEW.preferences_confirmed_at := clock_timestamp();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tourist_details_normalize_preference_confirmation
ON public.tourist_details;

CREATE TRIGGER tourist_details_normalize_preference_confirmation
BEFORE INSERT OR UPDATE OF preferred_categories, preferences_confirmed, preferences_confirmed_at
ON public.tourist_details
FOR EACH ROW
EXECUTE FUNCTION public.normalize_tourist_preference_confirmation();

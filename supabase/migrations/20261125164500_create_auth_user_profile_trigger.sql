-- PHASE-03.3.2: Auth signup trigger creating public.profiles rows.
--
-- Scope notes:
-- - Creates public.handle_new_user() and an AFTER INSERT trigger on auth.users.
-- - Normalizes optional raw_user_meta_data -> 'username' to match
--   public.profiles.profiles_username_valid (NULL when absent, JSON null,
--   non-string, empty/whitespace, < 3 chars, or > 64 chars).
-- - Does NOT swallow database insertion errors (no EXCEPTION WHEN OTHERS).
-- - Does NOT create bank_accounts, seed balances, or add RLS/GRANTs.

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_username_json jsonb;
  v_trimmed_username text;
  v_username text := NULL;
BEGIN
  IF NEW.raw_user_meta_data IS NOT NULL
     AND jsonb_typeof(NEW.raw_user_meta_data) = 'object' THEN
    v_username_json := NEW.raw_user_meta_data -> 'username';

    IF v_username_json IS NOT NULL
       AND jsonb_typeof(v_username_json) = 'string' THEN
      v_trimmed_username := btrim(v_username_json #>> '{}');

      IF char_length(v_trimmed_username) BETWEEN 3 AND 64 THEN
        v_username := v_trimmed_username;
      END IF;
    END IF;
  END IF;

  INSERT INTO public.profiles (id, username)
  VALUES (NEW.id, v_username)
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

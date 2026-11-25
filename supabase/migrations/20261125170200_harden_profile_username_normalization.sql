-- PHASE-03.3.2.2: Harden profile username whitespace & control-character policy.
--
-- Policy semantics:
-- - Strips leading/trailing ASCII space, tab, LF, VT, FF, CR, and explicit
--   Unicode whitespace characters (U+0085, U+00A0, U+1680, U+2000..U+200A,
--   U+2028, U+2029, U+202F, U+205F, U+3000, U+FEFF) using locale-independent
--   Unicode escape literals (U&'...').
-- - Rejects embedded ASCII/C1 control characters (U+0001..U+001F,
--   U+007F..U+009F) and zero-width invisible characters (U+200B..U+200D,
--   U+FEFF) while preserving legitimate international Unicode letters.
-- - Enforces effective trimmed length between 3 and 64 characters.
-- - Invalid optional signup metadata resolves to NULL; direct writes to
--   public.profiles must satisfy the identical profiles_username_valid check.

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
      v_trimmed_username := btrim(
        v_username_json #>> '{}',
        U&' \0009\000A\000B\000C\000D\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'
      );

      IF char_length(v_trimmed_username) BETWEEN 3 AND 64
         AND v_trimmed_username !~ U&'[\0001-\001F\007F-\009F\200B-\200D\FEFF]' THEN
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

ALTER TABLE public.profiles
  DROP CONSTRAINT profiles_username_valid;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_username_valid CHECK (
    username IS NULL
    OR (
      username = btrim(
        username,
        U&' \0009\000A\000B\000C\000D\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'
      )
      AND username !~ U&'[\0001-\001F\007F-\009F\200B-\200D\FEFF]'
      AND char_length(username) BETWEEN 3 AND 64
    )
  );

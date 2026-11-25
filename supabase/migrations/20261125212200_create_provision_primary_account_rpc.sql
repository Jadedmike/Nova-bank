-- PHASE-03.4.2.1: Primary bank account provisioning RPC and uniqueness index.
--
-- Scope notes:
-- - Adds is_primary flag and partial unique index enforcing at most one primary
--   account per user while preserving future multi-account support.
-- - Creates SECURITY DEFINER RPC public.provision_primary_account(text) with
--   empty search_path, explicit auth.uid() & profile verification, USD-only
--   initial currency validation, per-user transaction-scoped advisory lock,
--   and cryptographically random NB-XXXXXXXX account number generation.
-- - Revokes EXECUTE from PUBLIC and anon; grants EXECUTE only to authenticated.
-- - Preserves all existing RLS policies and direct-write denials on
--   public.bank_accounts.

ALTER TABLE public.bank_accounts
  ADD COLUMN is_primary boolean NOT NULL DEFAULT false;

CREATE UNIQUE INDEX uq_bank_accounts_one_primary_per_user
  ON public.bank_accounts (owner_user_id)
  WHERE is_primary = true;

CREATE OR REPLACE FUNCTION public.provision_primary_account(
  p_currency_code text DEFAULT 'USD'
)
RETURNS public.bank_accounts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid;
  v_currency_code text;
  v_account public.bank_accounts%ROWTYPE;
  v_random_bytes bytea;
  v_random_value bigint;
  v_account_number text;
  v_constraint_name text;
  v_attempt integer;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '28000', DETAIL = 'unauthenticated';
  END IF;

  IF p_currency_code IS NULL THEN
    RAISE EXCEPTION 'Unsupported currency code'
      USING ERRCODE = '22023', DETAIL = 'unsupported_currency';
  END IF;

  v_currency_code := pg_catalog.upper(pg_catalog.btrim(p_currency_code));
  IF v_currency_code <> 'USD' THEN
    RAISE EXCEPTION 'Unsupported currency code'
      USING ERRCODE = '22023', DETAIL = 'unsupported_currency';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:provision_primary_account:' || v_user_id::text,
      0
    )
  );

  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = v_user_id
  ) THEN
    RAISE EXCEPTION 'User profile not found'
      USING ERRCODE = 'P0002', DETAIL = 'profile_not_found';
  END IF;

  SELECT *
  INTO v_account
  FROM public.bank_accounts
  WHERE owner_user_id = v_user_id
    AND is_primary = true
  LIMIT 1;

  IF FOUND THEN
    IF v_account.currency_code <> v_currency_code::char(3) THEN
      RAISE EXCEPTION 'Primary account already exists with a different currency'
        USING ERRCODE = '23505', DETAIL = 'primary_account_currency_conflict';
    END IF;
    RETURN v_account;
  END IF;

  FOR v_attempt IN 1..16 LOOP
    v_random_bytes := extensions.gen_random_bytes(4);
    v_random_value := (
      (pg_catalog.get_byte(v_random_bytes, 0)::bigint << 24)
      | (pg_catalog.get_byte(v_random_bytes, 1)::bigint << 16)
      | (pg_catalog.get_byte(v_random_bytes, 2)::bigint << 8)
      | pg_catalog.get_byte(v_random_bytes, 3)::bigint
    );
    v_account_number := 'NB-' || pg_catalog.lpad(
      ((v_random_value % 90000000) + 10000000)::text,
      8,
      '0'
    );

    BEGIN
      INSERT INTO public.bank_accounts (
        owner_user_id,
        account_number,
        currency_code,
        fractional_digits,
        balance_minor_units,
        status,
        is_primary
      )
      VALUES (
        v_user_id,
        v_account_number,
        'USD',
        2,
        0,
        'active',
        true
      )
      RETURNING * INTO v_account;

      RETURN v_account;
    EXCEPTION
      WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
        IF v_constraint_name <> 'bank_accounts_account_number_key' THEN
          RAISE;
        END IF;
    END;
  END LOOP;

  RAISE EXCEPTION 'Unable to allocate unique account number'
    USING ERRCODE = '53000', DETAIL = 'account_number_generation_failed';
END;
$$;

ALTER FUNCTION public.provision_primary_account(text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.provision_primary_account(text)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.provision_primary_account(text)
  TO authenticated;

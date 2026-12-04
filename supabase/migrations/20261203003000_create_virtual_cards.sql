-- PHASE-04.1: Virtual cards schema, RLS, default card provisioning, and
-- idempotent custom virtual card creation RPC.
--
-- Scope notes:
-- - Additive migration only: preserves all existing tables, constraints,
--   indexes, RLS policies, and existing RPC signatures/contracts.
-- - Creates public.virtual_cards with strictly non-payment synthetic demo
--   identifiers (NV-DEMO-XXXX-XXXX) and NO CVV column (plaintext CVV is never
--   stored in PostgreSQL; display-only demo CVV is derived client-side).
-- - Enforces at most one 'default' card per user via partial unique index
--   uq_virtual_cards_one_default_per_user, with cardholder_name strictly NULL
--   for 'default' cards and validated 2..64 trimmed chars for 'custom' cards.
-- - Integrates default card provisioning atomically inside
--   public.provision_primary_account(text) (both existing-account and
--   new-account paths) and backfills existing primary bank accounts.
-- - Extends public.idempotency_keys.operation to support 'create_virtual_card'
--   and adds SECURITY DEFINER RPC public.create_virtual_card(uuid, text, uuid)
--   enforcing a maximum of 5 non-closed ('active' or 'frozen') custom cards
--   per user.

-- ============================================================================
-- 1. Virtual Cards Table (public.virtual_cards)
-- ============================================================================
CREATE TABLE public.virtual_cards (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL REFERENCES public.profiles (id),
  account_id uuid NOT NULL REFERENCES public.bank_accounts (id),
  card_kind text NOT NULL,
  cardholder_name text NULL,
  display_number text NOT NULL,
  last4 char(4) NOT NULL,
  expiry_month smallint NOT NULL,
  expiry_year smallint NOT NULL,
  status text NOT NULL DEFAULT 'active',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT virtual_cards_display_number_key UNIQUE (display_number),
  CONSTRAINT virtual_cards_card_kind_valid CHECK (
    card_kind IN ('default', 'custom')
  ),
  CONSTRAINT virtual_cards_cardholder_kind_consistency CHECK (
    (
      card_kind = 'default'
      AND cardholder_name IS NULL
    )
    OR (
      card_kind = 'custom'
      AND cardholder_name IS NOT NULL
      AND cardholder_name = btrim(
        cardholder_name,
        U&' \0009\000A\000B\000C\000D\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'
      )
      AND cardholder_name !~ U&'[\0001-\001F\007F-\009F\200B-\200D\FEFF]'
      AND char_length(cardholder_name) BETWEEN 2 AND 64
    )
  ),
  CONSTRAINT virtual_cards_display_number_format CHECK (
    display_number ~ '^NV-DEMO-[0-9]{4}-[0-9]{4}$'
  ),
  CONSTRAINT virtual_cards_last4_consistency CHECK (
    last4 ~ '^[0-9]{4}$'
    AND right(display_number, 4) = last4
  ),
  CONSTRAINT virtual_cards_expiry_month_range CHECK (
    expiry_month BETWEEN 1 AND 12
  ),
  CONSTRAINT virtual_cards_expiry_year_range CHECK (
    expiry_year BETWEEN 2025 AND 2100
  ),
  CONSTRAINT virtual_cards_status_valid CHECK (
    status IN ('active', 'frozen', 'closed')
  )
);

-- Enforce at most one pre-created default virtual card per user.
CREATE UNIQUE INDEX uq_virtual_cards_one_default_per_user
  ON public.virtual_cards (owner_user_id)
  WHERE card_kind = 'default';

CREATE INDEX idx_virtual_cards_owner_created
  ON public.virtual_cards (owner_user_id, created_at ASC, id ASC);

CREATE INDEX idx_virtual_cards_account_id
  ON public.virtual_cards (account_id);

-- ============================================================================
-- 2. Row Level Security & Least-Privilege Grants
-- ============================================================================
ALTER TABLE public.virtual_cards ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.virtual_cards FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.virtual_cards TO authenticated;

CREATE POLICY virtual_cards_select_own
  ON public.virtual_cards
  FOR SELECT
  TO authenticated
  USING (
    owner_user_id = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.bank_accounts AS a
      WHERE a.id = account_id
        AND a.owner_user_id = auth.uid()
    )
  );

-- ============================================================================
-- 3. Extend Idempotency Operations for Virtual Card Creation
-- ============================================================================
ALTER TABLE public.idempotency_keys
  DROP CONSTRAINT idempotency_keys_operation_valid;

ALTER TABLE public.idempotency_keys
  ADD CONSTRAINT idempotency_keys_operation_valid CHECK (
    operation IN (
      'admin_deposit',
      'withdraw',
      'transfer',
      'create_virtual_card'
    )
  );

-- ============================================================================
-- 4. Internal Helper: Synthetic Non-Payment Demo Card Identifier Generator
-- ============================================================================
CREATE OR REPLACE FUNCTION public._generate_virtual_card_display_number()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_random_bytes bytea;
  v_random_value bigint;
  v_digits text;
BEGIN
  v_random_bytes := extensions.gen_random_bytes(4);
  v_random_value := (
    (pg_catalog.get_byte(v_random_bytes, 0)::bigint << 24)
    | (pg_catalog.get_byte(v_random_bytes, 1)::bigint << 16)
    | (pg_catalog.get_byte(v_random_bytes, 2)::bigint << 8)
    | pg_catalog.get_byte(v_random_bytes, 3)::bigint
  );
  v_digits := pg_catalog.lpad((v_random_value % 100000000)::text, 8, '0');
  RETURN 'NV-DEMO-'
    || pg_catalog.substr(v_digits, 1, 4)
    || '-'
    || pg_catalog.substr(v_digits, 5, 4);
END;
$$;

ALTER FUNCTION public._generate_virtual_card_display_number() OWNER TO postgres;

REVOKE ALL ON FUNCTION public._generate_virtual_card_display_number()
  FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 5. Internal Helper: Idempotent Default Virtual Card Provisioning
-- ============================================================================
CREATE OR REPLACE FUNCTION public._ensure_default_virtual_card(
  p_owner_user_id uuid,
  p_account_id uuid
)
RETURNS public.virtual_cards
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_card public.virtual_cards%ROWTYPE;
  v_display_number text;
  v_expiry_ts timestamp;
  v_expiry_month smallint;
  v_expiry_year smallint;
  v_constraint_name text;
  v_attempt integer;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:default_virtual_card:' || p_owner_user_id::text,
      0
    )
  );

  SELECT *
  INTO v_card
  FROM public.virtual_cards
  WHERE owner_user_id = p_owner_user_id
    AND card_kind = 'default'
  LIMIT 1;

  IF FOUND THEN
    RETURN v_card;
  END IF;

  v_expiry_ts := (pg_catalog.now() AT TIME ZONE 'UTC') + interval '4 years';
  v_expiry_month := EXTRACT(MONTH FROM v_expiry_ts)::smallint;
  v_expiry_year := EXTRACT(YEAR FROM v_expiry_ts)::smallint;

  FOR v_attempt IN 1..16 LOOP
    v_display_number := public._generate_virtual_card_display_number();

    BEGIN
      INSERT INTO public.virtual_cards (
        owner_user_id,
        account_id,
        card_kind,
        cardholder_name,
        display_number,
        last4,
        expiry_month,
        expiry_year,
        status
      )
      VALUES (
        p_owner_user_id,
        p_account_id,
        'default',
        NULL,
        v_display_number,
        pg_catalog.right(v_display_number, 4),
        v_expiry_month,
        v_expiry_year,
        'active'
      )
      RETURNING * INTO v_card;

      RETURN v_card;
    EXCEPTION
      WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
        IF v_constraint_name = 'virtual_cards_display_number_key' THEN
          CONTINUE;
        ELSIF v_constraint_name = 'uq_virtual_cards_one_default_per_user' THEN
          SELECT *
          INTO v_card
          FROM public.virtual_cards
          WHERE owner_user_id = p_owner_user_id
            AND card_kind = 'default'
          LIMIT 1;
          RETURN v_card;
        ELSE
          RAISE;
        END IF;
    END;
  END LOOP;

  RAISE EXCEPTION 'Unable to allocate unique virtual card identifier'
    USING ERRCODE = '53000', DETAIL = 'virtual_card_number_generation_failed';
END;
$$;

ALTER FUNCTION public._ensure_default_virtual_card(uuid, uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public._ensure_default_virtual_card(uuid, uuid)
  FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 6. Integrate Default Card Provisioning into public.provision_primary_account
-- ============================================================================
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
  v_account_created boolean := false;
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

    PERFORM public._ensure_default_virtual_card(v_user_id, v_account.id);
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

      v_account_created := true;
      EXIT;
    EXCEPTION
      WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
        IF v_constraint_name <> 'bank_accounts_account_number_key' THEN
          RAISE;
        END IF;
    END;
  END LOOP;

  IF NOT v_account_created THEN
    RAISE EXCEPTION 'Unable to allocate unique account number'
      USING ERRCODE = '53000', DETAIL = 'account_number_generation_failed';
  END IF;

  PERFORM public._ensure_default_virtual_card(v_user_id, v_account.id);
  RETURN v_account;
END;
$$;

ALTER FUNCTION public.provision_primary_account(text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.provision_primary_account(text)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.provision_primary_account(text)
  TO authenticated;

-- ============================================================================
-- 7. Backfill Default Virtual Cards for Existing Primary Bank Accounts
-- ============================================================================
DO $$
DECLARE
  v_primary_account RECORD;
BEGIN
  FOR v_primary_account IN
    SELECT a.owner_user_id, a.id AS account_id
    FROM public.bank_accounts AS a
    WHERE a.is_primary = true
      AND NOT EXISTS (
        SELECT 1
        FROM public.virtual_cards AS vc
        WHERE vc.owner_user_id = a.owner_user_id
          AND vc.card_kind = 'default'
      )
  LOOP
    PERFORM public._ensure_default_virtual_card(
      v_primary_account.owner_user_id,
      v_primary_account.account_id
    );
  END LOOP;
END;
$$;

-- ============================================================================
-- 8. Custom Virtual Card Creation RPC: public.create_virtual_card(...)
-- ============================================================================
-- Custom card cap policy:
-- - Enforces a maximum of 5 non-closed ('active' or 'frozen') custom virtual
--   cards per user. Permanently 'closed' custom cards do not count toward the
--   limit, while 'frozen' cards still count so users cannot bypass the cap by
--   temporarily freezing cards.
CREATE OR REPLACE FUNCTION public.create_virtual_card(
  p_account_id uuid,
  p_cardholder_name text,
  p_idempotency_key uuid
)
RETURNS public.virtual_cards
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid;
  v_cardholder_name text;
  v_canonical_payload text;
  v_request_hash text;
  v_existing_idem public.idempotency_keys%ROWTYPE;
  v_account public.bank_accounts%ROWTYPE;
  v_custom_card_count integer;
  v_display_number text;
  v_expiry_ts timestamp;
  v_expiry_month smallint;
  v_expiry_year smallint;
  v_card public.virtual_cards%ROWTYPE;
  v_constraint_name text;
  v_attempt integer;
BEGIN
  -- 1. Authenticate caller via trusted auth.uid().
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '28000', DETAIL = 'unauthenticated';
  END IF;

  -- 2. Validate and normalize inputs.
  IF p_account_id IS NULL THEN
    RAISE EXCEPTION 'Account ID is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_account_id';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_idempotency_key';
  END IF;

  IF p_cardholder_name IS NULL THEN
    RAISE EXCEPTION 'Invalid cardholder name'
      USING ERRCODE = '22023', DETAIL = 'invalid_cardholder_name';
  END IF;

  v_cardholder_name := pg_catalog.btrim(
    p_cardholder_name,
    U&' \0009\000A\000B\000C\000D\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'
  );

  IF pg_catalog.char_length(v_cardholder_name) < 2
     OR pg_catalog.char_length(v_cardholder_name) > 64
     OR v_cardholder_name ~ U&'[\0001-\001F\007F-\009F\200B-\200D\FEFF]' THEN
    RAISE EXCEPTION 'Invalid cardholder name'
      USING ERRCODE = '22023', DETAIL = 'invalid_cardholder_name';
  END IF;

  -- 3. Serialize per-user custom card creation to enforce both idempotency
  --    and the 5-card limit safely under concurrent requests.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:create_virtual_card:' || v_user_id::text,
      0
    )
  );

  -- 4. Enforce canonical SHA-256 payload idempotency via public.idempotency_keys.
  v_canonical_payload := pg_catalog.jsonb_build_array(
    'create_virtual_card',
    p_account_id::text,
    v_cardholder_name
  )::text;
  v_request_hash := pg_catalog.encode(
    extensions.digest(
      pg_catalog.convert_to(v_canonical_payload, 'UTF8'),
      'sha256'
    ),
    'hex'
  );

  SELECT *
  INTO v_existing_idem
  FROM public.idempotency_keys
  WHERE user_id = v_user_id
    AND operation = 'create_virtual_card'
    AND idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_idem.request_hash <> v_request_hash THEN
      RAISE EXCEPTION 'Idempotency key reused with a different request payload'
        USING ERRCODE = '23505', DETAIL = 'idempotency_key_reused';
    END IF;
    RETURN pg_catalog.jsonb_populate_record(
      NULL::public.virtual_cards,
      v_existing_idem.response_payload
    );
  END IF;

  -- 5. Verify profile exists, account is owned by caller, and account is active.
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
  WHERE id = p_account_id
    AND owner_user_id = v_user_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found'
      USING ERRCODE = 'P0002', DETAIL = 'account_not_found';
  END IF;

  IF v_account.status <> 'active' THEN
    RAISE EXCEPTION 'Account is not active'
      USING ERRCODE = '22023', DETAIL = 'account_not_active';
  END IF;

  -- 6. Enforce maximum of 5 non-closed ('active' or 'frozen') custom cards per user.
  SELECT pg_catalog.count(*)::integer
  INTO v_custom_card_count
  FROM public.virtual_cards
  WHERE owner_user_id = v_user_id
    AND card_kind = 'custom'
    AND status IN ('active', 'frozen');

  IF v_custom_card_count >= 5 THEN
    RAISE EXCEPTION 'Maximum custom virtual card limit reached'
      USING ERRCODE = '22023', DETAIL = 'custom_card_limit_reached';
  END IF;

  -- 7. Allocate unique synthetic demo identifier, insert custom card, and
  --    persist the idempotency record atomically.
  v_expiry_ts := (pg_catalog.now() AT TIME ZONE 'UTC') + interval '4 years';
  v_expiry_month := EXTRACT(MONTH FROM v_expiry_ts)::smallint;
  v_expiry_year := EXTRACT(YEAR FROM v_expiry_ts)::smallint;

  FOR v_attempt IN 1..16 LOOP
    v_display_number := public._generate_virtual_card_display_number();

    BEGIN
      INSERT INTO public.virtual_cards (
        owner_user_id,
        account_id,
        card_kind,
        cardholder_name,
        display_number,
        last4,
        expiry_month,
        expiry_year,
        status
      )
      VALUES (
        v_user_id,
        v_account.id,
        'custom',
        v_cardholder_name,
        v_display_number,
        pg_catalog.right(v_display_number, 4),
        v_expiry_month,
        v_expiry_year,
        'active'
      )
      RETURNING * INTO v_card;

      INSERT INTO public.idempotency_keys (
        user_id,
        operation,
        idempotency_key,
        request_hash,
        response_payload
      )
      VALUES (
        v_user_id,
        'create_virtual_card',
        p_idempotency_key,
        v_request_hash,
        pg_catalog.to_jsonb(v_card)
      );

      RETURN v_card;
    EXCEPTION
      WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
        IF v_constraint_name <> 'virtual_cards_display_number_key' THEN
          RAISE;
        END IF;
    END;
  END LOOP;

  RAISE EXCEPTION 'Unable to allocate unique virtual card identifier'
    USING ERRCODE = '53000', DETAIL = 'virtual_card_number_generation_failed';
END;
$$;

ALTER FUNCTION public.create_virtual_card(uuid, text, uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.create_virtual_card(uuid, text, uuid)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.create_virtual_card(uuid, text, uuid)
  TO authenticated;

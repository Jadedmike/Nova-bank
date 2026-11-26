-- PHASE-03.5.2: Financial operations RPCs, trusted Admin roles, idempotency,
-- and ledger audit attribution.
--
-- Scope notes:
-- - Additive migration only: preserves all existing tables, constraints,
--   indexes, RLS policies, and public.provision_primary_account(text).
-- - Adds public.user_roles (RLS enabled, zero direct client grants) for
--   trusted database-controlled Admin authorization.
-- - Adds public.idempotency_keys (RLS enabled, zero direct client grants)
--   for durable, atomic, SHA-256 canonical-payload idempotency enforcement.
-- - Adds nullable public.transactions.performed_by_user_id with FK to
--   public.profiles(id) and partial index for audit attribution.
-- - Adds SECURITY DEFINER RPCs (SET search_path = '', OWNER TO postgres,
--   EXECUTE granted only to authenticated):
--     1. public.is_current_user_admin()
--     2. public.admin_deposit(text, bigint, text, uuid, text)
--     3. public.withdraw_funds(bigint, text, uuid, uuid, text)
--     4. public.transfer_funds(text, bigint, text, uuid, uuid, text)
-- - Does NOT hardcode or seed any Admin user.

-- ============================================================================
-- 1. Trusted Admin Role Storage (public.user_roles)
-- ============================================================================
CREATE TABLE public.user_roles (
  user_id uuid NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
  role text NOT NULL,
  granted_at timestamptz NOT NULL DEFAULT now(),
  granted_by uuid NULL REFERENCES public.profiles (id),
  PRIMARY KEY (user_id, role),
  CONSTRAINT user_roles_role_valid CHECK (role IN ('admin'))
);

ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.user_roles FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 2. Durable Idempotency Storage (public.idempotency_keys)
-- ============================================================================
CREATE TABLE public.idempotency_keys (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
  operation text NOT NULL,
  idempotency_key uuid NOT NULL,
  request_hash text NOT NULL,
  response_payload jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT idempotency_keys_operation_valid CHECK (
    operation IN ('admin_deposit', 'withdraw', 'transfer')
  ),
  CONSTRAINT idempotency_keys_user_op_key_unique UNIQUE (
    user_id,
    operation,
    idempotency_key
  )
);

ALTER TABLE public.idempotency_keys ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.idempotency_keys FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 3. Ledger Audit Attribution (public.transactions.performed_by_user_id)
-- ============================================================================
ALTER TABLE public.transactions
  ADD COLUMN performed_by_user_id uuid NULL REFERENCES public.profiles (id);

CREATE INDEX idx_transactions_performed_by_user_id
  ON public.transactions (performed_by_user_id)
  WHERE performed_by_user_id IS NOT NULL;

-- ============================================================================
-- 4. Admin Capability Discovery Helper: public.is_current_user_admin()
-- ============================================================================
CREATE OR REPLACE FUNCTION public.is_current_user_admin()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RETURN false;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.user_roles
    WHERE user_id = v_user_id
      AND role = 'admin'
  );
END;
$$;

ALTER FUNCTION public.is_current_user_admin() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.is_current_user_admin()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_current_user_admin()
  TO authenticated;

-- ============================================================================
-- 5. Administrative Deposit RPC: public.admin_deposit(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_deposit(
  p_target_account_number text,
  p_amount_minor_units bigint,
  p_currency_code text,
  p_idempotency_key uuid,
  p_description text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_target_account_number text;
  v_currency_code text;
  v_description text;
  v_canonical_payload text;
  v_request_hash text;
  v_existing_idem public.idempotency_keys%ROWTYPE;
  v_account public.bank_accounts%ROWTYPE;
  v_new_balance bigint;
  v_tx_id uuid;
  v_tx_created_at timestamptz;
  v_response jsonb;
BEGIN
  -- 1. Authenticate caller via trusted auth.uid().
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '28000', DETAIL = 'unauthenticated';
  END IF;

  -- 2. Verify and FOR SHARE lock the Admin role row to prevent mid-operation
  --    revocation races.
  PERFORM 1
  FROM public.user_roles
  WHERE user_id = v_actor_id
    AND role = 'admin'
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Admin authorization required'
      USING ERRCODE = '42501', DETAIL = 'admin_required';
  END IF;

  -- 3. Validate and normalize business inputs.
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_idempotency_key';
  END IF;

  IF p_amount_minor_units IS NULL
     OR p_amount_minor_units <= 0
     OR p_amount_minor_units > 9007199254740991 THEN
    RAISE EXCEPTION 'Amount must be a positive safe integer'
      USING ERRCODE = '22023', DETAIL = 'invalid_amount';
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

  IF p_target_account_number IS NULL THEN
    RAISE EXCEPTION 'Invalid target account number'
      USING ERRCODE = '22023', DETAIL = 'invalid_account_number';
  END IF;

  v_target_account_number := pg_catalog.upper(
    pg_catalog.btrim(p_target_account_number)
  );
  IF v_target_account_number !~ '^NB-[0-9]{6,}$' THEN
    RAISE EXCEPTION 'Invalid target account number'
      USING ERRCODE = '22023', DETAIL = 'invalid_account_number';
  END IF;

  v_description := NULLIF(pg_catalog.btrim(p_description), '');

  -- 4. Serialize concurrent requests sharing (actor, operation, key) and
  --    enforce canonical SHA-256 payload idempotency.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:idem:' || v_actor_id::text || ':admin_deposit:' || p_idempotency_key::text,
      0
    )
  );

  v_canonical_payload := pg_catalog.jsonb_build_array(
    'admin_deposit',
    v_target_account_number,
    p_amount_minor_units,
    v_currency_code,
    v_description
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
  WHERE user_id = v_actor_id
    AND operation = 'admin_deposit'
    AND idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_idem.request_hash <> v_request_hash THEN
      RAISE EXCEPTION 'Idempotency key reused with a different request payload'
        USING ERRCODE = '23505', DETAIL = 'idempotency_key_reused';
    END IF;
    RETURN v_existing_idem.response_payload;
  END IF;

  -- 5. Lock target account by public account number and validate invariants.
  SELECT *
  INTO v_account
  FROM public.bank_accounts
  WHERE account_number = v_target_account_number
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Target account not found'
      USING ERRCODE = 'P0002', DETAIL = 'target_account_not_found';
  END IF;

  IF v_account.status <> 'active' THEN
    RAISE EXCEPTION 'Target account is not active'
      USING ERRCODE = '22023', DETAIL = 'account_not_active';
  END IF;

  IF v_account.currency_code <> 'USD'::char(3) THEN
    RAISE EXCEPTION 'Account currency mismatch'
      USING ERRCODE = '22023', DETAIL = 'currency_mismatch';
  END IF;

  IF v_account.fractional_digits <> 2 THEN
    RAISE EXCEPTION 'Account fractional precision mismatch'
      USING ERRCODE = '22023', DETAIL = 'fractional_precision_mismatch';
  END IF;

  IF p_amount_minor_units > (9007199254740991 - v_account.balance_minor_units) THEN
    RAISE EXCEPTION 'Account balance overflow'
      USING ERRCODE = '22003', DETAIL = 'balance_overflow';
  END IF;

  -- 6. Apply atomic balance update, ledger entry, and idempotency record.
  UPDATE public.bank_accounts
  SET balance_minor_units = balance_minor_units + p_amount_minor_units,
      updated_at = pg_catalog.now()
  WHERE id = v_account.id
  RETURNING balance_minor_units
  INTO v_new_balance;

  INSERT INTO public.transactions (
    account_id,
    type,
    amount_minor_units,
    currency_code,
    fractional_digits,
    description,
    status,
    transfer_id,
    performed_by_user_id
  )
  VALUES (
    v_account.id,
    'deposit',
    p_amount_minor_units,
    'USD',
    2,
    COALESCE(v_description, 'Administrative deposit'),
    'completed',
    NULL,
    v_actor_id
  )
  RETURNING id, created_at
  INTO v_tx_id, v_tx_created_at;

  v_response := pg_catalog.jsonb_build_object(
    'transaction_id', v_tx_id,
    'account_number', v_account.account_number,
    'amount_minor_units', p_amount_minor_units,
    'balance_minor_units', v_new_balance,
    'currency_code', 'USD',
    'fractional_digits', 2,
    'performed_by_user_id', v_actor_id,
    'created_at', v_tx_created_at
  );

  INSERT INTO public.idempotency_keys (
    user_id,
    operation,
    idempotency_key,
    request_hash,
    response_payload
  )
  VALUES (
    v_actor_id,
    'admin_deposit',
    p_idempotency_key,
    v_request_hash,
    v_response
  );

  RETURN v_response;
END;
$$;

ALTER FUNCTION public.admin_deposit(text, bigint, text, uuid, text)
  OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_deposit(text, bigint, text, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_deposit(text, bigint, text, uuid, text)
  TO authenticated;

-- ============================================================================
-- 6. Customer Withdrawal RPC: public.withdraw_funds(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.withdraw_funds(
  p_amount_minor_units bigint,
  p_currency_code text,
  p_idempotency_key uuid,
  p_account_id uuid DEFAULT NULL,
  p_description text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_currency_code text;
  v_description text;
  v_canonical_payload text;
  v_request_hash text;
  v_existing_idem public.idempotency_keys%ROWTYPE;
  v_account public.bank_accounts%ROWTYPE;
  v_new_balance bigint;
  v_tx_id uuid;
  v_tx_created_at timestamptz;
  v_response jsonb;
BEGIN
  -- 1. Authenticate caller via trusted auth.uid().
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '28000', DETAIL = 'unauthenticated';
  END IF;

  -- 2. Validate and normalize business inputs.
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_idempotency_key';
  END IF;

  IF p_amount_minor_units IS NULL
     OR p_amount_minor_units <= 0
     OR p_amount_minor_units > 9007199254740991 THEN
    RAISE EXCEPTION 'Amount must be a positive safe integer'
      USING ERRCODE = '22023', DETAIL = 'invalid_amount';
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

  v_description := NULLIF(pg_catalog.btrim(p_description), '');

  -- 3. Serialize concurrent requests sharing (actor, operation, key) and
  --    enforce canonical SHA-256 payload idempotency.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:idem:' || v_actor_id::text || ':withdraw:' || p_idempotency_key::text,
      0
    )
  );

  v_canonical_payload := pg_catalog.jsonb_build_array(
    'withdraw',
    COALESCE(p_account_id::text, 'PRIMARY'),
    p_amount_minor_units,
    v_currency_code,
    v_description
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
  WHERE user_id = v_actor_id
    AND operation = 'withdraw'
    AND idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_idem.request_hash <> v_request_hash THEN
      RAISE EXCEPTION 'Idempotency key reused with a different request payload'
        USING ERRCODE = '23505', DETAIL = 'idempotency_key_reused';
    END IF;
    RETURN v_existing_idem.response_payload;
  END IF;

  -- 4. Resolve and lock source account strictly owned by v_actor_id.
  --    Using owner_user_id = v_actor_id in the predicate prevents callers
  --    from probing the existence of another user's internal account UUID.
  IF p_account_id IS NOT NULL THEN
    SELECT *
    INTO v_account
    FROM public.bank_accounts
    WHERE id = p_account_id
      AND owner_user_id = v_actor_id
    FOR UPDATE;
  ELSE
    SELECT *
    INTO v_account
    FROM public.bank_accounts
    WHERE owner_user_id = v_actor_id
      AND is_primary = true
    FOR UPDATE;
  END IF;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Source account not found'
      USING ERRCODE = 'P0002', DETAIL = 'source_account_not_found';
  END IF;

  IF v_account.status <> 'active' THEN
    RAISE EXCEPTION 'Source account is not active'
      USING ERRCODE = '22023', DETAIL = 'account_not_active';
  END IF;

  IF v_account.currency_code <> 'USD'::char(3) THEN
    RAISE EXCEPTION 'Account currency mismatch'
      USING ERRCODE = '22023', DETAIL = 'currency_mismatch';
  END IF;

  IF v_account.fractional_digits <> 2 THEN
    RAISE EXCEPTION 'Account fractional precision mismatch'
      USING ERRCODE = '22023', DETAIL = 'fractional_precision_mismatch';
  END IF;

  IF v_account.balance_minor_units < p_amount_minor_units THEN
    RAISE EXCEPTION 'Insufficient funds'
      USING ERRCODE = 'P0001',
            DETAIL = 'insufficient_funds',
            HINT = v_account.balance_minor_units::text;
  END IF;

  -- 5. Apply atomic debit, withdrawal ledger entry, and idempotency record.
  UPDATE public.bank_accounts
  SET balance_minor_units = balance_minor_units - p_amount_minor_units,
      updated_at = pg_catalog.now()
  WHERE id = v_account.id
  RETURNING balance_minor_units
  INTO v_new_balance;

  INSERT INTO public.transactions (
    account_id,
    type,
    amount_minor_units,
    currency_code,
    fractional_digits,
    description,
    status,
    transfer_id,
    performed_by_user_id
  )
  VALUES (
    v_account.id,
    'withdrawal',
    p_amount_minor_units,
    'USD',
    2,
    v_description,
    'completed',
    NULL,
    v_actor_id
  )
  RETURNING id, created_at
  INTO v_tx_id, v_tx_created_at;

  v_response := pg_catalog.jsonb_build_object(
    'transaction_id', v_tx_id,
    'account_id', v_account.id,
    'account_number', v_account.account_number,
    'amount_minor_units', p_amount_minor_units,
    'balance_minor_units', v_new_balance,
    'currency_code', 'USD',
    'fractional_digits', 2,
    'performed_by_user_id', v_actor_id,
    'created_at', v_tx_created_at
  );

  INSERT INTO public.idempotency_keys (
    user_id,
    operation,
    idempotency_key,
    request_hash,
    response_payload
  )
  VALUES (
    v_actor_id,
    'withdraw',
    p_idempotency_key,
    v_request_hash,
    v_response
  );

  RETURN v_response;
END;
$$;

ALTER FUNCTION public.withdraw_funds(bigint, text, uuid, uuid, text)
  OWNER TO postgres;
REVOKE ALL ON FUNCTION public.withdraw_funds(bigint, text, uuid, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.withdraw_funds(bigint, text, uuid, uuid, text)
  TO authenticated;

-- ============================================================================
-- 7. Customer Transfer RPC: public.transfer_funds(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.transfer_funds(
  p_recipient_account_number text,
  p_amount_minor_units bigint,
  p_currency_code text,
  p_idempotency_key uuid,
  p_sender_account_id uuid DEFAULT NULL,
  p_description text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_recipient_account_number text;
  v_currency_code text;
  v_description text;
  v_canonical_payload text;
  v_request_hash text;
  v_existing_idem public.idempotency_keys%ROWTYPE;
  v_sender_id uuid;
  v_recipient_id uuid;
  v_sender_account public.bank_accounts%ROWTYPE;
  v_recipient_account public.bank_accounts%ROWTYPE;
  v_new_sender_balance bigint;
  v_transfer_id uuid;
  v_transfer_created_at timestamptz;
  v_sender_tx_id uuid;
  v_recipient_tx_id uuid;
  v_response jsonb;
BEGIN
  -- 1. Authenticate caller via trusted auth.uid().
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '28000', DETAIL = 'unauthenticated';
  END IF;

  -- 2. Validate and normalize business inputs.
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_idempotency_key';
  END IF;

  IF p_amount_minor_units IS NULL
     OR p_amount_minor_units <= 0
     OR p_amount_minor_units > 9007199254740991 THEN
    RAISE EXCEPTION 'Amount must be a positive safe integer'
      USING ERRCODE = '22023', DETAIL = 'invalid_amount';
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

  IF p_recipient_account_number IS NULL THEN
    RAISE EXCEPTION 'Invalid recipient account number'
      USING ERRCODE = '22023', DETAIL = 'invalid_account_number';
  END IF;

  v_recipient_account_number := pg_catalog.upper(
    pg_catalog.btrim(p_recipient_account_number)
  );
  IF v_recipient_account_number !~ '^NB-[0-9]{6,}$' THEN
    RAISE EXCEPTION 'Invalid recipient account number'
      USING ERRCODE = '22023', DETAIL = 'invalid_account_number';
  END IF;

  v_description := NULLIF(pg_catalog.btrim(p_description), '');

  -- 3. Serialize concurrent requests sharing (actor, operation, key) and
  --    enforce canonical SHA-256 payload idempotency.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:idem:' || v_actor_id::text || ':transfer:' || p_idempotency_key::text,
      0
    )
  );

  v_canonical_payload := pg_catalog.jsonb_build_array(
    'transfer',
    COALESCE(p_sender_account_id::text, 'PRIMARY'),
    v_recipient_account_number,
    p_amount_minor_units,
    v_currency_code,
    v_description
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
  WHERE user_id = v_actor_id
    AND operation = 'transfer'
    AND idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_idem.request_hash <> v_request_hash THEN
      RAISE EXCEPTION 'Idempotency key reused with a different request payload'
        USING ERRCODE = '23505', DETAIL = 'idempotency_key_reused';
    END IF;
    RETURN v_existing_idem.response_payload;
  END IF;

  -- 4. Resolve internal UUIDs for sender (owned by v_actor_id) and recipient
  --    (by public account_number) prior to deterministic-order row locking.
  IF p_sender_account_id IS NOT NULL THEN
    SELECT id
    INTO v_sender_id
    FROM public.bank_accounts
    WHERE id = p_sender_account_id
      AND owner_user_id = v_actor_id;
  ELSE
    SELECT id
    INTO v_sender_id
    FROM public.bank_accounts
    WHERE owner_user_id = v_actor_id
      AND is_primary = true;
  END IF;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Source account not found'
      USING ERRCODE = 'P0002', DETAIL = 'source_account_not_found';
  END IF;

  SELECT id
  INTO v_recipient_id
  FROM public.bank_accounts
  WHERE account_number = v_recipient_account_number;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recipient account not found'
      USING ERRCODE = 'P0002', DETAIL = 'recipient_account_not_found';
  END IF;

  IF v_sender_id = v_recipient_id THEN
    RAISE EXCEPTION 'Cannot transfer to the same account'
      USING ERRCODE = '23505', DETAIL = 'self_transfer';
  END IF;

  -- 5. Lock both accounts in deterministic ascending internal UUID order to
  --    prevent lock-inversion deadlocks between opposite concurrent transfers.
  IF v_sender_id < v_recipient_id THEN
    SELECT *
    INTO v_sender_account
    FROM public.bank_accounts
    WHERE id = v_sender_id
    FOR UPDATE;

    SELECT *
    INTO v_recipient_account
    FROM public.bank_accounts
    WHERE id = v_recipient_id
    FOR UPDATE;
  ELSE
    SELECT *
    INTO v_recipient_account
    FROM public.bank_accounts
    WHERE id = v_recipient_id
    FOR UPDATE;

    SELECT *
    INTO v_sender_account
    FROM public.bank_accounts
    WHERE id = v_sender_id
    FOR UPDATE;
  END IF;

  -- 6. Revalidate ownership, status, currency, precision, funds, and overflow
  --    while both row locks are held.
  IF v_sender_account.id IS NULL
     OR v_sender_account.owner_user_id <> v_actor_id THEN
    RAISE EXCEPTION 'Source account not found'
      USING ERRCODE = 'P0002', DETAIL = 'source_account_not_found';
  END IF;

  IF v_recipient_account.id IS NULL
     OR v_recipient_account.account_number <> v_recipient_account_number THEN
    RAISE EXCEPTION 'Recipient account not found'
      USING ERRCODE = 'P0002', DETAIL = 'recipient_account_not_found';
  END IF;

  IF v_sender_account.status <> 'active' THEN
    RAISE EXCEPTION 'Source account is not active'
      USING ERRCODE = '22023', DETAIL = 'account_not_active';
  END IF;

  IF v_recipient_account.status <> 'active' THEN
    RAISE EXCEPTION 'Recipient account is not active'
      USING ERRCODE = '22023', DETAIL = 'recipient_account_not_active';
  END IF;

  IF v_sender_account.currency_code <> 'USD'::char(3)
     OR v_recipient_account.currency_code <> 'USD'::char(3) THEN
    RAISE EXCEPTION 'Account currency mismatch'
      USING ERRCODE = '22023', DETAIL = 'currency_mismatch';
  END IF;

  IF v_sender_account.fractional_digits <> 2
     OR v_recipient_account.fractional_digits <> 2 THEN
    RAISE EXCEPTION 'Account fractional precision mismatch'
      USING ERRCODE = '22023', DETAIL = 'fractional_precision_mismatch';
  END IF;

  IF v_sender_account.balance_minor_units < p_amount_minor_units THEN
    RAISE EXCEPTION 'Insufficient funds'
      USING ERRCODE = 'P0001',
            DETAIL = 'insufficient_funds',
            HINT = v_sender_account.balance_minor_units::text;
  END IF;

  IF p_amount_minor_units > (9007199254740991 - v_recipient_account.balance_minor_units) THEN
    RAISE EXCEPTION 'Recipient account balance overflow'
      USING ERRCODE = '22003', DETAIL = 'balance_overflow';
  END IF;

  -- 7. Apply atomic two-sided balance updates, transfer record, two-leg
  --    ledger entries, and idempotency record.
  UPDATE public.bank_accounts
  SET balance_minor_units = balance_minor_units - p_amount_minor_units,
      updated_at = pg_catalog.now()
  WHERE id = v_sender_account.id
  RETURNING balance_minor_units
  INTO v_new_sender_balance;

  UPDATE public.bank_accounts
  SET balance_minor_units = balance_minor_units + p_amount_minor_units,
      updated_at = pg_catalog.now()
  WHERE id = v_recipient_account.id;

  INSERT INTO public.transfers (
    sender_account_id,
    recipient_account_id,
    amount_minor_units,
    currency_code,
    fractional_digits
  )
  VALUES (
    v_sender_account.id,
    v_recipient_account.id,
    p_amount_minor_units,
    'USD',
    2
  )
  RETURNING id, created_at
  INTO v_transfer_id, v_transfer_created_at;

  INSERT INTO public.transactions (
    account_id,
    type,
    amount_minor_units,
    currency_code,
    fractional_digits,
    description,
    status,
    transfer_id,
    performed_by_user_id
  )
  VALUES (
    v_sender_account.id,
    'transfer_debit',
    p_amount_minor_units,
    'USD',
    2,
    COALESCE(
      v_description,
      'Transfer to ' || v_recipient_account.account_number
    ),
    'completed',
    v_transfer_id,
    v_actor_id
  )
  RETURNING id
  INTO v_sender_tx_id;

  INSERT INTO public.transactions (
    account_id,
    type,
    amount_minor_units,
    currency_code,
    fractional_digits,
    description,
    status,
    transfer_id,
    performed_by_user_id
  )
  VALUES (
    v_recipient_account.id,
    'transfer_credit',
    p_amount_minor_units,
    'USD',
    2,
    COALESCE(
      v_description,
      'Transfer from ' || v_sender_account.account_number
    ),
    'completed',
    v_transfer_id,
    v_actor_id
  )
  RETURNING id
  INTO v_recipient_tx_id;

  -- Return minimal transfer receipt without exposing recipient internal UUID.
  v_response := pg_catalog.jsonb_build_object(
    'transfer_id', v_transfer_id,
    'sender_account_id', v_sender_account.id,
    'sender_account_number', v_sender_account.account_number,
    'recipient_account_number', v_recipient_account.account_number,
    'sender_transaction_id', v_sender_tx_id,
    'recipient_transaction_id', v_recipient_tx_id,
    'amount_minor_units', p_amount_minor_units,
    'sender_balance_minor_units', v_new_sender_balance,
    'currency_code', 'USD',
    'fractional_digits', 2,
    'performed_by_user_id', v_actor_id,
    'created_at', v_transfer_created_at
  );

  INSERT INTO public.idempotency_keys (
    user_id,
    operation,
    idempotency_key,
    request_hash,
    response_payload
  )
  VALUES (
    v_actor_id,
    'transfer',
    p_idempotency_key,
    v_request_hash,
    v_response
  );

  RETURN v_response;
END;
$$;

ALTER FUNCTION public.transfer_funds(text, bigint, text, uuid, uuid, text)
  OWNER TO postgres;
REVOKE ALL ON FUNCTION public.transfer_funds(text, bigint, text, uuid, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.transfer_funds(text, bigint, text, uuid, uuid, text)
  TO authenticated;

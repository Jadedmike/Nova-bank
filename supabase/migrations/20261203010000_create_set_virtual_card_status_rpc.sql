-- PHASE-04.1C: Virtual card freeze/unfreeze RPC (public.set_virtual_card_status).
--
-- Scope notes:
-- - Additive migration only: preserves all existing tables, constraints,
--   indexes, RLS policies, and existing RPC signatures/contracts.
-- - Extends public.idempotency_keys.operation to allow 'set_virtual_card_status'
--   while retaining all previously allowed operations.
-- - Adds SECURITY DEFINER RPC public.set_virtual_card_status(uuid, text, uuid)
--   with SET search_path = '', OWNER TO postgres, and EXECUTE granted only to
--   authenticated.
-- - Direct INSERT/UPDATE/DELETE privileges on public.virtual_cards remain
--   revoked from PUBLIC, anon, and authenticated.

-- ============================================================================
-- 1. Extend Idempotency Operations for Virtual Card Status Changes
-- ============================================================================
ALTER TABLE public.idempotency_keys
  DROP CONSTRAINT idempotency_keys_operation_valid;

ALTER TABLE public.idempotency_keys
  ADD CONSTRAINT idempotency_keys_operation_valid CHECK (
    operation IN (
      'admin_deposit',
      'withdraw',
      'transfer',
      'create_virtual_card',
      'set_virtual_card_status'
    )
  );

-- ============================================================================
-- 2. Virtual Card Freeze / Unfreeze RPC: public.set_virtual_card_status(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.set_virtual_card_status(
  p_card_id uuid,
  p_status text,
  p_idempotency_key uuid
)
RETURNS public.virtual_cards
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid;
  v_target_status text;
  v_canonical_payload text;
  v_request_hash text;
  v_existing_idem public.idempotency_keys%ROWTYPE;
  v_card public.virtual_cards%ROWTYPE;
BEGIN
  -- 1. Authenticate caller via trusted auth.uid().
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '28000', DETAIL = 'unauthenticated';
  END IF;

  -- 2. Validate and normalize inputs.
  IF p_card_id IS NULL THEN
    RAISE EXCEPTION 'Card ID is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_card_id';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key is required'
      USING ERRCODE = '22023', DETAIL = 'invalid_idempotency_key';
  END IF;

  IF p_status IS NULL THEN
    RAISE EXCEPTION 'Invalid virtual card status'
      USING ERRCODE = '22023', DETAIL = 'invalid_card_status';
  END IF;

  v_target_status := pg_catalog.lower(pg_catalog.btrim(p_status));
  IF v_target_status NOT IN ('active', 'frozen') THEN
    RAISE EXCEPTION 'Invalid virtual card status'
      USING ERRCODE = '22023', DETAIL = 'invalid_card_status';
  END IF;

  -- 3. Serialize concurrent status updates and retries for the same (user, card).
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'nova_bank:set_virtual_card_status:'
        || v_user_id::text
        || ':'
        || p_card_id::text,
      0
    )
  );

  -- 4. Enforce canonical SHA-256 payload idempotency via public.idempotency_keys.
  v_canonical_payload := pg_catalog.jsonb_build_array(
    'set_virtual_card_status',
    p_card_id::text,
    v_target_status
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
    AND operation = 'set_virtual_card_status'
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

  -- 5. Lock target card FOR UPDATE and verify ownership (card + linked account).
  SELECT vc.*
  INTO v_card
  FROM public.virtual_cards AS vc
  WHERE vc.id = p_card_id
    AND vc.owner_user_id = v_user_id
    AND EXISTS (
      SELECT 1
      FROM public.bank_accounts AS a
      WHERE a.id = vc.account_id
        AND a.owner_user_id = v_user_id
    )
  FOR UPDATE OF vc;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Virtual card not found'
      USING ERRCODE = 'P0002', DETAIL = 'virtual_card_not_found';
  END IF;

  IF v_card.status = 'closed' THEN
    RAISE EXCEPTION 'Closed virtual card cannot change status'
      USING ERRCODE = '22023', DETAIL = 'virtual_card_closed';
  END IF;

  -- 6. Apply status change when needed (already-matching status is a safe no-op).
  IF v_card.status <> v_target_status THEN
    UPDATE public.virtual_cards
    SET status = v_target_status,
        updated_at = pg_catalog.now()
    WHERE id = v_card.id
    RETURNING * INTO v_card;
  END IF;

  -- 7. Persist idempotency record atomically with the status change.
  INSERT INTO public.idempotency_keys (
    user_id,
    operation,
    idempotency_key,
    request_hash,
    response_payload
  )
  VALUES (
    v_user_id,
    'set_virtual_card_status',
    p_idempotency_key,
    v_request_hash,
    pg_catalog.to_jsonb(v_card)
  );

  RETURN v_card;
END;
$$;

ALTER FUNCTION public.set_virtual_card_status(uuid, text, uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.set_virtual_card_status(uuid, text, uuid)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.set_virtual_card_status(uuid, text, uuid)
  TO authenticated;

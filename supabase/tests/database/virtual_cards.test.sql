-- =============================================================================
-- Nova Bank — Virtual Cards Schema, RLS, Provisioning & Creation pgTAP Suite
-- =============================================================================
-- Repeatable single-transaction pgTAP test suite covering:
--   1. Table schema, strict absence of CVV columns, indexes, RLS & function ACLs
--   2. anon privilege denial (42501) and authenticated NULL auth.uid() (28000)
--   3. Default card provisioning via provision_primary_account (new & existing
--      primary account paths), NULL cardholder_name, and repeated-call idempotency
--   4. Database CHECK and partial UNIQUE index constraints
--   5. RLS cross-user isolation and direct INSERT/UPDATE/DELETE denial (42501)
--   6. create_virtual_card RPC: ownership, active status, name normalization &
--      validation, 5 non-closed custom card limit, and SHA-256 idempotency
-- =============================================================================

BEGIN;

SELECT plan(65);

-- ===========================================================================
-- 1. Schema, No CVV Column, Indexes, RLS & Function Security/ACLs
-- ===========================================================================
SELECT has_table(
  'public',
  'virtual_cards',
  'public.virtual_cards table exists'
);

SELECT hasnt_column(
  'public',
  'virtual_cards',
  'cvv',
  'public.virtual_cards does not contain a cvv column'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'virtual_cards'
      AND (
        column_name ILIKE '%cvv%'
        OR column_name ILIKE '%cvc%'
        OR column_name ILIKE '%security_code%'
      )
  ),
  'public.virtual_cards has no CVV, CVC, or security_code column'
);

SELECT has_index(
  'public',
  'virtual_cards',
  'uq_virtual_cards_one_default_per_user',
  'Partial unique index uq_virtual_cards_one_default_per_user exists'
);

SELECT has_index(
  'public',
  'virtual_cards',
  'idx_virtual_cards_owner_created',
  'Owner/created index idx_virtual_cards_owner_created exists'
);

SELECT has_index(
  'public',
  'virtual_cards',
  'idx_virtual_cards_account_id',
  'Account lookup index idx_virtual_cards_account_id exists'
);

SELECT is(
  (
    SELECT c.relrowsecurity
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'virtual_cards'
  ),
  true,
  'Row Level Security is enabled on public.virtual_cards'
);

SELECT ok(
  has_table_privilege('authenticated', 'public.virtual_cards', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.virtual_cards', 'INSERT')
  AND NOT has_table_privilege('authenticated', 'public.virtual_cards', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.virtual_cards', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.virtual_cards', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.virtual_cards', 'INSERT'),
  'public.virtual_cards grants SELECT only to authenticated and zero privileges to anon'
);

SELECT has_function(
  'public',
  'create_virtual_card',
  ARRAY['uuid', 'text', 'uuid'],
  'public.create_virtual_card(uuid, text, uuid) exists with exact signature'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'create_virtual_card',
        'provision_primary_account',
        '_ensure_default_virtual_card',
        '_generate_virtual_card_display_number'
      )
      AND p.prosecdef = true
      AND p.proconfig = ARRAY['search_path=""']::text[]
      AND pg_get_userbyid(p.proowner) = 'postgres'
  ),
  4,
  'virtual card and provisioning functions are SECURITY DEFINER, search_path="", owned by postgres'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) a
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'create_virtual_card',
        'provision_primary_account',
        '_ensure_default_virtual_card',
        '_generate_virtual_card_display_number'
      )
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  ),
  'PUBLIC does not have EXECUTE on any virtual card or provisioning function'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.create_virtual_card(uuid, text, uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public._ensure_default_virtual_card(uuid, uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public._generate_virtual_card_display_number()',
    'EXECUTE'
  ),
  'anon has no EXECUTE privilege on create_virtual_card or internal helpers'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.create_virtual_card(uuid, text, uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public._ensure_default_virtual_card(uuid, uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public._generate_virtual_card_display_number()',
    'EXECUTE'
  ),
  'authenticated has EXECUTE on create_virtual_card only and not on internal helpers'
);

-- ===========================================================================
-- Fixtures: Alice, Bob, and Carol (Carol has a pre-existing primary account)
-- ===========================================================================
INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES
  (
    'd1111111-1111-4111-8111-111111111111'::uuid,
    'cards-alice@novabank.test',
    '{"username": "CardsAlice"}'::jsonb
  ),
  (
    'd2222222-2222-4222-8222-222222222222'::uuid,
    'cards-bob@novabank.test',
    '{"username": "CardsBob"}'::jsonb
  ),
  (
    'd3333333-3333-4333-8333-333333333333'::uuid,
    'cards-carol@novabank.test',
    '{"username": "CardsCarol"}'::jsonb
  );

-- Pre-existing primary account for Carol (simulates existing account prior to
-- default card provisioning/backfill).
INSERT INTO public.bank_accounts (
  id,
  owner_user_id,
  account_number,
  currency_code,
  fractional_digits,
  balance_minor_units,
  status,
  is_primary
)
VALUES (
  'e3333333-3333-4333-8333-333333333333'::uuid,
  'd3333333-3333-4333-8333-333333333333'::uuid,
  'NB-33333333',
  'USD',
  2,
  10000,
  'active',
  true
);

-- Frozen and closed secondary accounts for Alice to test status enforcement.
INSERT INTO public.bank_accounts (
  id,
  owner_user_id,
  account_number,
  currency_code,
  fractional_digits,
  balance_minor_units,
  status,
  is_primary
)
VALUES
  (
    'e1111111-1111-4111-8111-111111111112'::uuid,
    'd1111111-1111-4111-8111-111111111111'::uuid,
    'NB-11111112',
    'USD',
    2,
    0,
    'frozen',
    false
  ),
  (
    'e1111111-1111-4111-8111-111111111113'::uuid,
    'd1111111-1111-4111-8111-111111111111'::uuid,
    'NB-11111113',
    'USD',
    2,
    0,
    'closed',
    false
  );

-- ===========================================================================
-- 2. anon Privilege Denial (42501) & Authenticated NULL auth.uid() (28000)
-- ===========================================================================
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    'e3333333-3333-4333-8333-333333333333'::uuid,
    'Anon Card',
    'f0000000-0000-4000-8000-000000000001'::uuid
  )$$,
  '42501',
  NULL,
  'anon call to create_virtual_card is rejected with 42501'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    'e3333333-3333-4333-8333-333333333333'::uuid,
    'No Session',
    'f0000000-0000-4000-8000-000000000002'::uuid
  )$$,
  '28000',
  NULL,
  'authenticated call with NULL auth.uid() is rejected with 28000'
);

-- ===========================================================================
-- 3. Default Card Provisioning & Repeated-Call Idempotency (Alice & Carol)
-- ===========================================================================
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT lives_ok(
  $$SELECT public.provision_primary_account('USD')$$,
  'Alice provisions primary account and default virtual card atomically'
);

SELECT is(
  (SELECT count(*)::integer FROM public.virtual_cards),
  1,
  'Alice sees exactly 1 virtual card after primary account provisioning'
);

SELECT ok(
  (
    SELECT card_kind = 'default' AND cardholder_name IS NULL
    FROM public.virtual_cards
  ),
  'Default virtual card has card_kind = default and NULL cardholder_name'
);

SELECT ok(
  (
    SELECT vc.account_id = ba.id
      AND vc.status = 'active'
      AND vc.display_number ~ '^NV-DEMO-[0-9]{4}-[0-9]{4}$'
      AND vc.last4 = right(vc.display_number, 4)
    FROM public.virtual_cards vc
    JOIN public.bank_accounts ba
      ON ba.id = vc.account_id
      AND ba.is_primary = true
  ),
  'Default card links to primary account with valid synthetic NV-DEMO identifier and last4'
);

SELECT ok(
  (
    SELECT expiry_month BETWEEN 1 AND 12
      AND expiry_year >= 2025
    FROM public.virtual_cards
  ),
  'Default card has valid expiry_month and expiry_year'
);

DO $$
BEGIN
  PERFORM set_config(
    'app.alice_default_card_id',
    (
      SELECT id::text
      FROM public.virtual_cards
      WHERE card_kind = 'default'
      LIMIT 1
    ),
    true
  );
  PERFORM public.provision_primary_account('USD');
END;
$$;

SELECT is(
  (
    SELECT count(*)::integer
    FROM public.virtual_cards
    WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
      AND card_kind = 'default'
  ),
  1,
  'Repeated provision_primary_account calls do not create duplicate default cards'
);

SELECT is(
  (
    SELECT id::text
    FROM public.virtual_cards
    WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
      AND card_kind = 'default'
    LIMIT 1
  ),
  current_setting('app.alice_default_card_id'),
  'Repeated provision_primary_account calls preserve the exact same default virtual card ID'
);

-- Switch to Carol (who already had a primary account before provisioning)
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd3333333-3333-4333-8333-333333333333',
    'role', 'authenticated'
  )::text,
  true
);

DO $$
BEGIN
  PERFORM public.provision_primary_account('USD');
END;
$$;

SELECT ok(
  (
    SELECT (public.provision_primary_account('USD')).id
      = 'e3333333-3333-4333-8333-333333333333'::uuid
    AND (
      SELECT count(*)::integer
      FROM public.virtual_cards
      WHERE owner_user_id = 'd3333333-3333-4333-8333-333333333333'::uuid
        AND account_id = 'e3333333-3333-4333-8333-333333333333'::uuid
        AND card_kind = 'default'
        AND cardholder_name IS NULL
    ) = 1
  ),
  'Existing primary account receives exactly one default card with NULL cardholder_name'
);

-- ===========================================================================
-- 4. Database Constraint Enforcement (as postgres)
-- ===========================================================================
RESET ROLE;

SELECT throws_ok(
  $$INSERT INTO public.virtual_cards (
      owner_user_id, account_id, card_kind, cardholder_name,
      display_number, last4, expiry_month, expiry_year, status
    )
    SELECT
      owner_user_id, id, 'default', NULL,
      'NV-DEMO-9000-0001', '0001', 12, 2030, 'active'
    FROM public.bank_accounts
    WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
      AND is_primary = true$$,
  '23505',
  NULL,
  'Partial unique index rejects a second default card for the same user'
);

SELECT throws_ok(
  $$INSERT INTO public.virtual_cards (
      owner_user_id, account_id, card_kind, cardholder_name,
      display_number, last4, expiry_month, expiry_year, status
    )
    VALUES (
      'd2222222-2222-4222-8222-222222222222'::uuid,
      'e3333333-3333-4333-8333-333333333333'::uuid,
      'default',
      'Should Not Exist',
      'NV-DEMO-9000-0002',
      '0002',
      12,
      2030,
      'active'
    )$$,
  '23514',
  NULL,
  'CHECK constraint rejects default card with non-NULL cardholder_name'
);

SELECT throws_ok(
  $$INSERT INTO public.virtual_cards (
      owner_user_id, account_id, card_kind, cardholder_name,
      display_number, last4, expiry_month, expiry_year, status
    )
    VALUES (
      'd1111111-1111-4111-8111-111111111111'::uuid,
      'e1111111-1111-4111-8111-111111111112'::uuid,
      'custom',
      NULL,
      'NV-DEMO-9000-0003',
      '0003',
      12,
      2030,
      'active'
    )$$,
  '23514',
  NULL,
  'CHECK constraint rejects custom card with NULL cardholder_name'
);

SELECT throws_ok(
  $$INSERT INTO public.virtual_cards (
      owner_user_id, account_id, card_kind, cardholder_name,
      display_number, last4, expiry_month, expiry_year, status
    )
    VALUES (
      'd1111111-1111-4111-8111-111111111111'::uuid,
      'e1111111-1111-4111-8111-111111111112'::uuid,
      'custom',
      'Valid Name',
      '4111111111111111',
      '1111',
      12,
      2030,
      'active'
    )$$,
  '23514',
  NULL,
  'CHECK constraint rejects Visa/PAN-like display_number format'
);

SELECT throws_ok(
  $$INSERT INTO public.virtual_cards (
      owner_user_id, account_id, card_kind, cardholder_name,
      display_number, last4, expiry_month, expiry_year, status
    )
    VALUES (
      'd1111111-1111-4111-8111-111111111111'::uuid,
      'e1111111-1111-4111-8111-111111111112'::uuid,
      'custom',
      'Valid Name',
      'NV-DEMO-9000-0004',
      '9999',
      12,
      2030,
      'active'
    )$$,
  '23514',
  NULL,
  'CHECK constraint rejects mismatched last4'
);

-- ===========================================================================
-- 5. RLS Cross-User Isolation & Direct Write Denial
-- ===========================================================================
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT throws_ok(
  $$INSERT INTO public.virtual_cards (
      owner_user_id, account_id, card_kind, cardholder_name,
      display_number, last4, expiry_month, expiry_year, status
    )
    VALUES (
      'd1111111-1111-4111-8111-111111111111'::uuid,
      'e1111111-1111-4111-8111-111111111112'::uuid,
      'custom',
      'Direct Insert',
      'NV-DEMO-9000-0005',
      '0005',
      12,
      2030,
      'active'
    )$$,
  '42501',
  NULL,
  'Direct INSERT on public.virtual_cards is denied for authenticated'
);

SELECT throws_ok(
  $$UPDATE public.virtual_cards SET status = 'frozen'$$,
  '42501',
  NULL,
  'Direct UPDATE on public.virtual_cards is denied for authenticated'
);

SELECT throws_ok(
  $$DELETE FROM public.virtual_cards$$,
  '42501',
  NULL,
  'Direct DELETE on public.virtual_cards is denied for authenticated'
);

RESET ROLE;
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT throws_ok(
  $$SELECT count(*) FROM public.virtual_cards$$,
  '42501',
  NULL,
  'Direct SELECT on public.virtual_cards is denied for anon'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd2222222-2222-4222-8222-222222222222',
    'role', 'authenticated'
  )::text,
  true
);

DO $$
BEGIN
  PERFORM public.provision_primary_account('USD');
END;
$$;

SELECT ok(
  (SELECT count(*)::integer FROM public.virtual_cards) = 1
  AND NOT EXISTS (
    SELECT 1
    FROM public.virtual_cards
    WHERE owner_user_id <> 'd2222222-2222-4222-8222-222222222222'::uuid
  ),
  'Bob sees only his own card and cannot read Alice or Carol cards via RLS'
);

-- ===========================================================================
-- 6. Custom Card Creation RPC: Ownership, Validation, Cap & Idempotency
-- ===========================================================================
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT lives_ok(
  $$SELECT public.create_virtual_card(
    (
      SELECT id FROM public.bank_accounts
      WHERE is_primary = true
      LIMIT 1
    ),
    '  Alice Nova  ',
    'f1111111-1111-4111-8111-111111111101'::uuid
  )$$,
  'Alice creates a custom virtual card on her owned active primary account'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.virtual_cards
    WHERE card_kind = 'custom'
      AND cardholder_name = 'Alice Nova'
      AND display_number ~ '^NV-DEMO-[0-9]{4}-[0-9]{4}$'
      AND last4 = right(display_number, 4)
      AND status = 'active'
  ),
  'Custom card stores normalized cardholder_name and valid synthetic identifier'
);

SELECT ok(
  (
    SELECT (
      public.create_virtual_card(
        (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
        'Alice Nova',
        'f1111111-1111-4111-8111-111111111101'::uuid
      )
    ).id = (
      SELECT id FROM public.virtual_cards WHERE card_kind = 'custom' LIMIT 1
    )
    AND (
      SELECT count(*)::integer FROM public.virtual_cards WHERE card_kind = 'custom'
    ) = 1
  ),
  'Idempotent retry with same key and normalized payload returns exact original card'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    'Different Holder',
    'f1111111-1111-4111-8111-111111111101'::uuid
  )$$,
  '23505',
  NULL,
  'Reusing an idempotency key with a different payload is rejected with 23505'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    'e3333333-3333-4333-8333-333333333333'::uuid,
    'Cross User Attempt',
    'f1111111-1111-4111-8111-111111111102'::uuid
  )$$,
  'P0002',
  NULL,
  'Creating a custom card for another user account is rejected with P0002'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    'e1111111-1111-4111-8111-111111111112'::uuid,
    'Frozen Account Card',
    'f1111111-1111-4111-8111-111111111103'::uuid
  )$$,
  '22023',
  NULL,
  'Creating a custom card for a frozen account is rejected with 22023'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    'e1111111-1111-4111-8111-111111111113'::uuid,
    'Closed Account Card',
    'f1111111-1111-4111-8111-111111111104'::uuid
  )$$,
  '22023',
  NULL,
  'Creating a custom card for a closed account is rejected with 22023'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    '   ',
    'f1111111-1111-4111-8111-111111111105'::uuid
  )$$,
  '22023',
  NULL,
  'Whitespace-only cardholder_name is rejected with 22023'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    'A',
    'f1111111-1111-4111-8111-111111111106'::uuid
  )$$,
  '22023',
  NULL,
  'Too-short (1-char) cardholder_name is rejected with 22023'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    U&'Alice\200BNova',
    'f1111111-1111-4111-8111-111111111107'::uuid
  )$$,
  '22023',
  NULL,
  'Cardholder name containing zero-width character is rejected with 22023'
);

-- Verify none of the failed create_virtual_card attempts left idempotency records
RESET ROLE;

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM public.idempotency_keys
    WHERE user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
      AND operation = 'create_virtual_card'
      AND idempotency_key IN (
        'f1111111-1111-4111-8111-111111111102'::uuid,
        'f1111111-1111-4111-8111-111111111103'::uuid,
        'f1111111-1111-4111-8111-111111111104'::uuid,
        'f1111111-1111-4111-8111-111111111105'::uuid,
        'f1111111-1111-4111-8111-111111111106'::uuid,
        'f1111111-1111-4111-8111-111111111107'::uuid
      )
  ),
  'Failed create_virtual_card operations do not leave idempotency records'
);

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

-- Create custom cards #2 through #5 to reach the 5-card cap
DO $$
DECLARE
  v_primary_account_id uuid;
BEGIN
  SELECT id
  INTO v_primary_account_id
  FROM public.bank_accounts
  WHERE is_primary = true
  LIMIT 1;

  PERFORM public.create_virtual_card(
    v_primary_account_id,
    'Alice Travel',
    'f1111111-1111-4111-8111-111111111108'::uuid
  );
  PERFORM public.create_virtual_card(
    v_primary_account_id,
    'Alice Online',
    'f1111111-1111-4111-8111-111111111109'::uuid
  );
  PERFORM public.create_virtual_card(
    v_primary_account_id,
    'Alice Bills',
    'f1111111-1111-4111-8111-111111111110'::uuid
  );
  PERFORM public.create_virtual_card(
    v_primary_account_id,
    'Alice Dining',
    'f1111111-1111-4111-8111-111111111111'::uuid
  );
END;
$$;

SELECT is(
  (SELECT count(*)::integer FROM public.virtual_cards WHERE card_kind = 'custom'),
  5,
  'Alice can create up to 5 active custom virtual cards'
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    'Alice Sixth Card',
    'f1111111-1111-4111-8111-111111111112'::uuid
  )$$,
  '22023',
  NULL,
  'Creating a 6th non-closed custom virtual card is rejected with 22023'
);

-- Freeze one custom card as postgres and verify frozen cards still count toward the 5-card cap
RESET ROLE;
UPDATE public.virtual_cards
SET status = 'frozen', updated_at = now()
WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
  AND card_kind = 'custom'
  AND cardholder_name = 'Alice Travel';

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT throws_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    'Alice Frozen Cap Check',
    'f1111111-1111-4111-8111-111111111114'::uuid
  )$$,
  '22023',
  NULL,
  'Frozen custom cards still count toward the 5 non-closed custom card cap'
);

-- Close one custom card as postgres and verify a replacement can be created
RESET ROLE;
UPDATE public.virtual_cards
SET status = 'closed', updated_at = now()
WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
  AND card_kind = 'custom'
  AND cardholder_name = 'Alice Dining';

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT lives_ok(
  $$SELECT public.create_virtual_card(
    (SELECT id FROM public.bank_accounts WHERE is_primary = true LIMIT 1),
    'Alice Replacement',
    'f1111111-1111-4111-8111-111111111113'::uuid
  )$$,
  'Closed custom cards do not count against the 5 non-closed custom card cap'
);

-- ===========================================================================
-- 7. Virtual Card Freeze / Unfreeze RPC: public.set_virtual_card_status(...)
-- ===========================================================================
RESET ROLE;

SELECT has_function(
  'public',
  'set_virtual_card_status',
  ARRAY['uuid', 'text', 'uuid'],
  'public.set_virtual_card_status(uuid, text, uuid) exists with exact signature'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'set_virtual_card_status'
      AND p.prosecdef = true
      AND p.proconfig = ARRAY['search_path=""']::text[]
      AND pg_get_userbyid(p.proowner) = 'postgres'
  ),
  1,
  'public.set_virtual_card_status is SECURITY DEFINER, search_path="", owned by postgres'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) a
    WHERE n.nspname = 'public'
      AND p.proname = 'set_virtual_card_status'
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.set_virtual_card_status(uuid, text, uuid)',
    'EXECUTE'
  )
  AND has_function_privilege(
    'authenticated',
    'public.set_virtual_card_status(uuid, text, uuid)',
    'EXECUTE'
  ),
  'public.set_virtual_card_status grants EXECUTE only to authenticated (not PUBLIC or anon)'
);

-- Capture Alice's active custom card ('Alice Nova'), Alice's closed custom card
-- ('Alice Dining'), and Bob's active default card for status mutation tests.
DO $$
BEGIN
  PERFORM set_config(
    'app.alice_active_card_id',
    (
      SELECT id::text
      FROM public.virtual_cards
      WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
        AND cardholder_name = 'Alice Nova'
      LIMIT 1
    ),
    true
  );
  PERFORM set_config(
    'app.alice_closed_card_id',
    (
      SELECT id::text
      FROM public.virtual_cards
      WHERE owner_user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
        AND cardholder_name = 'Alice Dining'
      LIMIT 1
    ),
    true
  );
  PERFORM set_config(
    'app.bob_default_card_id',
    (
      SELECT id::text
      FROM public.virtual_cards
      WHERE owner_user_id = 'd2222222-2222-4222-8222-222222222222'::uuid
        AND card_kind = 'default'
      LIMIT 1
    ),
    true
  );
END;
$$;

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.alice_active_card_id')::uuid,
    'frozen',
    'a2222222-2222-4222-8222-222222222201'::uuid
  )$$,
  '42501',
  NULL,
  'anon call to set_virtual_card_status is rejected with 42501'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.alice_active_card_id')::uuid,
    'frozen',
    'a2222222-2222-4222-8222-222222222202'::uuid
  )$$,
  '28000',
  NULL,
  'authenticated call with NULL auth.uid() to set_virtual_card_status is rejected with 28000'
);

-- Authenticate as Alice
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'd1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT is(
  (
    public.set_virtual_card_status(
      current_setting('app.alice_active_card_id')::uuid,
      '  FROZEN  ',
      'a2222222-2222-4222-8222-222222222203'::uuid
    )
  ).status,
  'frozen',
  'Alice can freeze her active card with case/whitespace normalization'
);

SELECT is(
  (
    SELECT status
    FROM public.virtual_cards
    WHERE id = current_setting('app.alice_active_card_id')::uuid
  ),
  'frozen',
  'Frozen status is persisted in public.virtual_cards'
);

SELECT ok(
  (
    SELECT (
      public.set_virtual_card_status(
        current_setting('app.alice_active_card_id')::uuid,
        'frozen',
        'a2222222-2222-4222-8222-222222222203'::uuid
      )
    ).id = current_setting('app.alice_active_card_id')::uuid
    AND (
      public.set_virtual_card_status(
        current_setting('app.alice_active_card_id')::uuid,
        'frozen',
        'a2222222-2222-4222-8222-222222222203'::uuid
      )
    ).status = 'frozen'
  ),
  'Idempotent retry with same key and normalized payload replays safely'
);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.alice_active_card_id')::uuid,
    'active',
    'a2222222-2222-4222-8222-222222222203'::uuid
  )$$,
  '23505',
  NULL,
  'Reusing set_virtual_card_status idempotency key with different payload is rejected with 23505'
);

SELECT is(
  (
    public.set_virtual_card_status(
      current_setting('app.alice_active_card_id')::uuid,
      'frozen',
      'a2222222-2222-4222-8222-222222222204'::uuid
    )
  ).status,
  'frozen',
  'Requesting an already-matching status (frozen -> frozen) succeeds consistently'
);

SELECT is(
  (
    public.set_virtual_card_status(
      current_setting('app.alice_active_card_id')::uuid,
      'active',
      'a2222222-2222-4222-8222-222222222205'::uuid
    )
  ).status,
  'active',
  'Alice can unfreeze her frozen card back to active'
);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.alice_active_card_id')::uuid,
    'closed',
    'a2222222-2222-4222-8222-222222222206'::uuid
  )$$,
  '22023',
  NULL,
  'Requesting closed status through set_virtual_card_status is rejected with 22023'
);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.alice_active_card_id')::uuid,
    'suspended',
    'a2222222-2222-4222-8222-222222222207'::uuid
  )$$,
  '22023',
  NULL,
  'Invalid target status is rejected with 22023'
);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    '99999999-9999-4999-8999-999999999999'::uuid,
    'frozen',
    'a2222222-2222-4222-8222-222222222208'::uuid
  )$$,
  'P0002',
  NULL,
  'Missing card ID is rejected with P0002'
);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.bob_default_card_id')::uuid,
    'frozen',
    'a2222222-2222-4222-8222-222222222209'::uuid
  )$$,
  'P0002',
  NULL,
  'Alice cannot freeze Bob card (cross-user access rejected with P0002)'
);

SELECT throws_ok(
  $$SELECT public.set_virtual_card_status(
    current_setting('app.alice_closed_card_id')::uuid,
    'active',
    'a2222222-2222-4222-8222-222222222210'::uuid
  )$$,
  '22023',
  NULL,
  'Attempting to change status of a closed card is rejected with 22023'
);

RESET ROLE;

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM public.idempotency_keys
    WHERE user_id = 'd1111111-1111-4111-8111-111111111111'::uuid
      AND operation = 'set_virtual_card_status'
      AND idempotency_key IN (
        'a2222222-2222-4222-8222-222222222206'::uuid,
        'a2222222-2222-4222-8222-222222222207'::uuid,
        'a2222222-2222-4222-8222-222222222208'::uuid,
        'a2222222-2222-4222-8222-222222222209'::uuid,
        'a2222222-2222-4222-8222-222222222210'::uuid
      )
  )
  AND (
    SELECT status
    FROM public.virtual_cards
    WHERE id = current_setting('app.bob_default_card_id')::uuid
  ) = 'active'
  AND (
    SELECT status
    FROM public.virtual_cards
    WHERE id = current_setting('app.alice_closed_card_id')::uuid
  ) = 'closed',
  'Failed set_virtual_card_status calls leave no idempotency records or partial status changes'
);

SELECT * FROM finish();

ROLLBACK;

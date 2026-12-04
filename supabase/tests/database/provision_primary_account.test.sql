-- =============================================================================
-- Nova Bank — Primary Account Provisioning RPC pgTAP Test Suite
-- =============================================================================
-- Repeatable single-transaction pgTAP test suite covering:
--   1. Function signature, SECURITY DEFINER, empty search_path, ACLs & index
--   2. anon privilege denial (42501) and authenticated NULL auth.uid() (28000)
--   3. USD provisioning, normalization, zero balance, NB-XXXXXXXX format
--   4. Repeated-call idempotency & non-USD/NULL/blank currency rejection (22023)
--   5. Missing-profile rejection (P0002)
--   6. Cross-user isolation, distinct account numbers, direct write denial (42501)
--   7. Partial unique index enforcing at most one primary account per user
-- =============================================================================

BEGIN;

SELECT plan(34);

-- ===========================================================================
-- 1. Function Definition, Security Context, ACLs & Index
-- ===========================================================================
SELECT has_function(
  'public',
  'provision_primary_account',
  ARRAY['text'],
  'public.provision_primary_account(text) exists with exact signature'
);

SELECT is(
  (
    SELECT p.prosecdef
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'provision_primary_account'
  ),
  true,
  'public.provision_primary_account(text) is SECURITY DEFINER'
);

SELECT is(
  (
    SELECT p.proconfig
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'provision_primary_account'
  ),
  ARRAY['search_path=""']::text[],
  'public.provision_primary_account(text) sets empty search_path'
);

-- Verify PUBLIC (grantee OID 0 in aclexplode) does not have EXECUTE
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(
      COALESCE(p.proacl, acldefault('f', p.proowner))
    ) a
    WHERE n.nspname = 'public'
      AND p.proname = 'provision_primary_account'
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  ),
  'PUBLIC does not have EXECUTE in function ACL'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.provision_primary_account(text)',
    'EXECUTE'
  ),
  'anon does not have EXECUTE on public.provision_primary_account(text)'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.provision_primary_account(text)',
    'EXECUTE'
  ),
  'authenticated has EXECUTE on public.provision_primary_account(text)'
);

SELECT has_index(
  'public',
  'bank_accounts',
  'uq_bank_accounts_one_primary_per_user',
  'Partial unique index uq_bank_accounts_one_primary_per_user exists'
);

-- ===========================================================================
-- Fixtures: Three Isolated Test Users (User C has profile removed)
-- ===========================================================================
INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES
  (
    'a1111111-1111-4111-8111-111111111111'::uuid,
    'prov-alice@novabank.test',
    '{"username": "ProvAlice"}'::jsonb
  ),
  (
    'b2222222-2222-4222-8222-222222222222'::uuid,
    'prov-bob@novabank.test',
    '{"username": "ProvBob"}'::jsonb
  ),
  (
    'c3333333-3333-4333-8333-333333333333'::uuid,
    'prov-no-profile@novabank.test',
    '{"username": "ProvNoProfile"}'::jsonb
  );

DELETE FROM public.profiles
WHERE id = 'c3333333-3333-4333-8333-333333333333'::uuid;

-- ===========================================================================
-- 2. anon Privilege Denial (42501) & Authenticated NULL auth.uid() (28000)
-- ===========================================================================
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT throws_ok(
  $$SELECT public.provision_primary_account('USD')$$,
  '42501',
  NULL,
  'anon execution is rejected at EXECUTE privilege boundary with 42501'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT is(
  auth.uid(),
  NULL::uuid,
  'auth.uid() is NULL when request.jwt.claims is empty JSON object'
);

SELECT throws_ok(
  $$SELECT public.provision_primary_account('USD')$$,
  '28000',
  NULL,
  'authenticated call with NULL auth.uid() is rejected inside RPC with 28000'
);

-- ===========================================================================
-- 3. Successful USD Provisioning, Normalization & Idempotency (User A)
-- ===========================================================================
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'a1111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT lives_ok(
  $$SELECT public.provision_primary_account(' usd ')$$,
  'User A can provision primary USD account with case/whitespace normalization'
);

SELECT is(
  (SELECT count(*)::int FROM public.bank_accounts),
  1,
  'User A owns exactly 1 bank account after provisioning'
);

SELECT is(
  (SELECT balance_minor_units FROM public.bank_accounts),
  0::bigint,
  'Newly provisioned account has zero balance'
);

SELECT is(
  (SELECT currency_code::text FROM public.bank_accounts),
  'USD',
  'Newly provisioned account has normalized USD currency code'
);

SELECT is(
  (SELECT fractional_digits FROM public.bank_accounts),
  2::smallint,
  'Newly provisioned USD account has 2 fractional digits'
);

SELECT is(
  (SELECT status FROM public.bank_accounts),
  'active',
  'Newly provisioned account has active status'
);

SELECT is(
  (SELECT is_primary FROM public.bank_accounts),
  true,
  'Newly provisioned account has is_primary = true'
);

SELECT ok(
  (SELECT account_number ~ '^NB-[0-9]{8}$' FROM public.bank_accounts),
  'Newly provisioned account number matches NB-XXXXXXXX format'
);

SELECT ok(
  (SELECT id::text <> account_number FROM public.bank_accounts),
  'Internal UUID id is distinct from user-facing account_number'
);

SELECT is(
  (SELECT (public.provision_primary_account('USD')).id),
  (SELECT id FROM public.bank_accounts),
  'Repeated provision_primary_account(USD) returns the same account id'
);

SELECT is(
  (SELECT (public.provision_primary_account('usd')).account_number),
  (SELECT account_number FROM public.bank_accounts),
  'Repeated provision_primary_account(usd) returns the same account_number'
);

SELECT is(
  (SELECT count(*)::int FROM public.bank_accounts),
  1,
  'Repeated provisioning calls do not create duplicate accounts'
);

-- ===========================================================================
-- 4. Currency Validation (22023) & Missing Profile Rejection (P0002)
-- ===========================================================================
SELECT throws_ok(
  $$SELECT public.provision_primary_account('EUR')$$,
  '22023',
  NULL,
  'Non-USD currency EUR is rejected with SQLSTATE 22023'
);

SELECT throws_ok(
  $$SELECT public.provision_primary_account(NULL)$$,
  '22023',
  NULL,
  'NULL currency is rejected with SQLSTATE 22023'
);

SELECT throws_ok(
  $$SELECT public.provision_primary_account('   ')$$,
  '22023',
  NULL,
  'Blank currency is rejected with SQLSTATE 22023'
);

-- Switch to User C (missing public.profiles row)
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'c3333333-3333-4333-8333-333333333333',
    'role', 'authenticated'
  )::text,
  true
);

SELECT throws_ok(
  $$SELECT public.provision_primary_account('USD')$$,
  'P0002',
  NULL,
  'Missing profile is rejected with SQLSTATE P0002'
);

SELECT is(
  (SELECT count(*)::int FROM public.bank_accounts),
  0,
  'No bank account is created when profile is missing'
);

-- ===========================================================================
-- 5. Cross-User Isolation, Direct Write Denial & Primary Uniqueness
-- ===========================================================================
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'b2222222-2222-4222-8222-222222222222',
    'role', 'authenticated'
  )::text,
  true
);

SELECT lives_ok(
  $$SELECT public.provision_primary_account()$$,
  'User B provisions primary account using default USD parameter'
);

SELECT is(
  (SELECT count(*)::int FROM public.bank_accounts),
  1,
  'User B sees only own provisioned account (isolated from User A)'
);

SELECT throws_ok(
  $$
    INSERT INTO public.bank_accounts (
      owner_user_id,
      account_number,
      currency_code,
      fractional_digits,
      balance_minor_units
    )
    VALUES (
      'b2222222-2222-4222-8222-222222222222'::uuid,
      'NB-99999999',
      'USD',
      2,
      1000
    )
  $$,
  '42501',
  NULL,
  'Direct authenticated INSERT on public.bank_accounts remains denied'
);

SELECT throws_ok(
  $$UPDATE public.bank_accounts SET balance_minor_units = 999999$$,
  '42501',
  NULL,
  'Direct authenticated UPDATE on public.bank_accounts remains denied'
);

SELECT throws_ok(
  $$DELETE FROM public.bank_accounts$$,
  '42501',
  NULL,
  'Direct authenticated DELETE on public.bank_accounts remains denied'
);

RESET ROLE;
SELECT set_config('request.jwt.claims', '{}', true);

SELECT ok(
  (
    SELECT count(DISTINCT account_number) = 2
    FROM public.bank_accounts
    WHERE owner_user_id IN (
      'a1111111-1111-4111-8111-111111111111'::uuid,
      'b2222222-2222-4222-8222-222222222222'::uuid
    )
  ),
  'User A and User B receive distinct account numbers'
);

SELECT throws_ok(
  $$
    INSERT INTO public.bank_accounts (
      owner_user_id,
      account_number,
      currency_code,
      fractional_digits,
      balance_minor_units,
      is_primary
    )
    VALUES (
      'a1111111-1111-4111-8111-111111111111'::uuid,
      'NB-88888888',
      'USD',
      2,
      0,
      true
    )
  $$,
  '23505',
  NULL,
  'Partial unique index enforces at most one primary account per user'
);

SELECT * FROM finish();

ROLLBACK;

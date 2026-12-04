-- =============================================================================
-- Nova Bank — Financial Operations RPCs, Admin Auth & Idempotency pgTAP Suite
-- =============================================================================
-- Repeatable single-transaction pgTAP test suite covering:
--   1. Function signatures, SECURITY DEFINER, empty search_path, owner, ACLs
--   2. Table RLS & direct write/read denial on user_roles & idempotency_keys
--   3. Trusted Admin authorization, metadata-spoof rejection & role revocation
--   4. admin_deposit correctness, bounds, overflow & audit attribution
--   5. withdraw_funds correctness, ownership enforcement & insufficient funds
--   6. transfer_funds two-leg ledger, privacy (no recipient UUID leak), & bounds
--   7. Idempotency replay, payload-mismatch rejection, user/op isolation, &
--      no stale records on failed operations
-- =============================================================================

BEGIN;

SELECT plan(80);

-- ===========================================================================
-- 1. Function Definitions, Security Context, Ownership & ACLs
-- ===========================================================================
SELECT has_function(
  'public', 'is_current_user_admin', ARRAY[]::text[],
  'public.is_current_user_admin() exists'
);
SELECT has_function(
  'public', 'admin_deposit', ARRAY['text', 'bigint', 'text', 'uuid', 'text'],
  'public.admin_deposit(text, bigint, text, uuid, text) exists'
);
SELECT has_function(
  'public', 'withdraw_funds', ARRAY['bigint', 'text', 'uuid', 'uuid', 'text'],
  'public.withdraw_funds(bigint, text, uuid, uuid, text) exists'
);
SELECT has_function(
  'public', 'transfer_funds', ARRAY['text', 'bigint', 'text', 'uuid', 'uuid', 'text'],
  'public.transfer_funds(text, bigint, text, uuid, uuid, text) exists'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'is_current_user_admin', 'admin_deposit', 'withdraw_funds', 'transfer_funds'
      )
      AND p.prosecdef = true
      AND p.proconfig = ARRAY['search_path=""']::text[]
      AND pg_get_userbyid(p.proowner) = 'postgres'
  ),
  4,
  'all 4 financial/admin RPCs are SECURITY DEFINER, search_path="", owned by postgres'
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
        'is_current_user_admin', 'admin_deposit', 'withdraw_funds', 'transfer_funds'
      )
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  ),
  'PUBLIC does not have EXECUTE on any financial/admin RPC'
);

SELECT ok(
  NOT has_function_privilege('anon', 'public.is_current_user_admin()', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.admin_deposit(text, bigint, text, uuid, text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.withdraw_funds(bigint, text, uuid, uuid, text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.transfer_funds(text, bigint, text, uuid, uuid, text)', 'EXECUTE'),
  'anon does not have EXECUTE on any financial/admin RPC'
);

SELECT ok(
  has_function_privilege('authenticated', 'public.is_current_user_admin()', 'EXECUTE')
  AND has_function_privilege('authenticated', 'public.admin_deposit(text, bigint, text, uuid, text)', 'EXECUTE')
  AND has_function_privilege('authenticated', 'public.withdraw_funds(bigint, text, uuid, uuid, text)', 'EXECUTE')
  AND has_function_privilege('authenticated', 'public.transfer_funds(text, bigint, text, uuid, uuid, text)', 'EXECUTE'),
  'authenticated has EXECUTE on all 4 financial/admin RPCs'
);

SELECT ok(
  NOT has_table_privilege('anon', 'public.user_roles', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.user_roles', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.user_roles', 'INSERT')
  AND NOT has_table_privilege('authenticated', 'public.user_roles', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.user_roles', 'DELETE'),
  'anon and authenticated have zero direct privileges on public.user_roles'
);

SELECT ok(
  NOT has_table_privilege('anon', 'public.idempotency_keys', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.idempotency_keys', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.idempotency_keys', 'INSERT')
  AND NOT has_table_privilege('authenticated', 'public.idempotency_keys', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.idempotency_keys', 'DELETE'),
  'anon and authenticated have zero direct privileges on public.idempotency_keys'
);

-- ===========================================================================
-- 2. Fixtures: Admin, Customer A, Customer B, Spoofed-Metadata Customer C
-- ===========================================================================
INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES
  (
    '10000000-0000-4000-8000-000000000001'::uuid,
    'admin@novabank.test',
    '{"username": "AdminUser"}'::jsonb
  ),
  (
    '20000000-0000-4000-8000-000000000002'::uuid,
    'alice@novabank.test',
    '{"username": "AliceUser"}'::jsonb
  ),
  (
    '30000000-0000-4000-8000-000000000003'::uuid,
    'bob@novabank.test',
    '{"username": "BobUser"}'::jsonb
  ),
  (
    '40000000-0000-4000-8000-000000000004'::uuid,
    'spoof@novabank.test',
    '{"username": "SpoofUser", "role": "admin", "is_admin": true}'::jsonb
  );

-- Grant trusted Admin role to AdminUser via privileged operator session
INSERT INTO public.user_roles (user_id, role)
VALUES ('10000000-0000-4000-8000-000000000001'::uuid, 'admin');

-- Provision test accounts covering active, frozen, closed, non-USD, wrong-precision, near-max
INSERT INTO public.bank_accounts (
  id, owner_user_id, account_number, currency_code, fractional_digits,
  balance_minor_units, status, is_primary
)
VALUES
  (
    'a1000000-0000-4000-8000-000000000001'::uuid,
    '10000000-0000-4000-8000-000000000001'::uuid,
    'NB-900001', 'USD', 2, 10000, 'active', true
  ),
  (
    'a2000000-0000-4000-8000-000000000002'::uuid,
    '20000000-0000-4000-8000-000000000002'::uuid,
    'NB-900002', 'USD', 2, 50000, 'active', true
  ),
  (
    'a2000000-0000-4000-8000-000000000022'::uuid,
    '20000000-0000-4000-8000-000000000002'::uuid,
    'NB-900022', 'USD', 2, 20000, 'frozen', false
  ),
  (
    'a2000000-0000-4000-8000-000000000023'::uuid,
    '20000000-0000-4000-8000-000000000002'::uuid,
    'NB-900023', 'EUR', 2, 10000, 'active', false
  ),
  (
    'a2000000-0000-4000-8000-000000000024'::uuid,
    '20000000-0000-4000-8000-000000000002'::uuid,
    'NB-900024', 'USD', 3, 10000, 'active', false
  ),
  (
    'a3000000-0000-4000-8000-000000000003'::uuid,
    '30000000-0000-4000-8000-000000000003'::uuid,
    'NB-900003', 'USD', 2, 25000, 'active', true
  ),
  (
    'a3000000-0000-4000-8000-000000000033'::uuid,
    '30000000-0000-4000-8000-000000000003'::uuid,
    'NB-900033', 'USD', 2, 9007199254740990, 'active', false
  ),
  (
    'a4000000-0000-4000-8000-000000000004'::uuid,
    '40000000-0000-4000-8000-000000000004'::uuid,
    'NB-900004', 'USD', 2, 10000, 'closed', true
  );

-- ===========================================================================
-- 3. Unauthenticated & Anon Denials
-- ===========================================================================
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 1000, 'USD', '11111111-1111-4111-8111-111111111111'::uuid)$$,
  '42501', NULL, 'anon cannot execute admin_deposit'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '11111111-1111-4111-8111-111111111112'::uuid)$$,
  '42501', NULL, 'anon cannot execute withdraw_funds'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900003', 1000, 'USD', '11111111-1111-4111-8111-111111111113'::uuid)$$,
  '42501', NULL, 'anon cannot execute transfer_funds'
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is(public.is_current_user_admin(), false, 'NULL auth.uid() is not admin');
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 1000, 'USD', '11111111-1111-4111-8111-111111111111'::uuid)$$,
  '28000', NULL, 'authenticated with NULL auth.uid() rejected by admin_deposit'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '11111111-1111-4111-8111-111111111112'::uuid)$$,
  '28000', NULL, 'authenticated with NULL auth.uid() rejected by withdraw_funds'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900003', 1000, 'USD', '11111111-1111-4111-8111-111111111113'::uuid)$$,
  '28000', NULL, 'authenticated with NULL auth.uid() rejected by transfer_funds'
);

-- ===========================================================================
-- 4. Customer Role, Metadata Spoofing & Self-Promotion Denials
-- ===========================================================================
SELECT set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);

SELECT is(public.is_current_user_admin(), false, 'ordinary customer is not admin');
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 1000, 'USD', '22222222-2222-4222-8222-222222222201'::uuid)$$,
  '42501', NULL, 'ordinary customer cannot deposit into own account'
);
SELECT throws_ok(
  $$INSERT INTO public.user_roles (user_id, role) VALUES ('20000000-0000-4000-8000-000000000002'::uuid, 'admin')$$,
  '42501', NULL, 'ordinary customer cannot self-promote in public.user_roles'
);
SELECT throws_ok(
  $$SELECT * FROM public.user_roles$$,
  '42501', NULL, 'ordinary customer cannot read public.user_roles'
);
SELECT throws_ok(
  $$SELECT * FROM public.idempotency_keys$$,
  '42501', NULL, 'ordinary customer cannot read public.idempotency_keys'
);
SELECT throws_ok(
  $$UPDATE public.bank_accounts SET balance_minor_units = 999999 WHERE account_number = 'NB-900002'$$,
  '42501', NULL, 'ordinary customer cannot directly update bank_accounts balance'
);

-- Spoofed metadata user still denied
SELECT set_config('request.jwt.claim.sub', '40000000-0000-4000-8000-000000000004', true);
SELECT is(public.is_current_user_admin(), false, 'raw_user_meta_data role=admin does not grant admin');
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 1000, 'USD', '22222222-2222-4222-8222-222222222202'::uuid)$$,
  '42501', NULL, 'metadata-spoofed user cannot execute admin_deposit'
);

-- ===========================================================================
-- 5. Admin Deposit Correctness, Validation, Audit & Idempotency
-- ===========================================================================
SELECT set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
SELECT is(public.is_current_user_admin(), true, 'trusted Admin returns true from is_current_user_admin()');

-- Admin deposits into own active account
SELECT is(
  (public.admin_deposit('NB-900001', 5000, 'USD', '33333333-3333-4333-8333-333333333301'::uuid, 'Own funding') ->> 'balance_minor_units')::bigint,
  15000::bigint,
  'admin can deposit into own active account'
);

-- Admin deposits into Alice's active account by public account number
CREATE TEMP TABLE _dep_res AS
SELECT public.admin_deposit(
  '  nb-900002 ',
  12500,
  ' usd ',
  '33333333-3333-4333-8333-333333333302'::uuid,
  'Treasury credit'
) AS payload;

SELECT is(
  (SELECT (payload ->> 'balance_minor_units')::bigint FROM _dep_res),
  62500::bigint,
  'admin deposit into another user account updates balance to 62500'
);
SELECT is(
  (SELECT payload ->> 'account_number' FROM _dep_res),
  'NB-900002',
  'admin deposit returns normalized public account_number'
);
SELECT ok(
  NOT (SELECT payload ? 'owner_user_id' FROM _dep_res)
  AND NOT (SELECT payload ? 'account_id' FROM _dep_res),
  'admin deposit returns minimal payload without target owner_user_id or internal account_id'
);

-- Idempotent replay with same key & normalized payload returns exact original result
SELECT is(
  public.admin_deposit(
    'NB-900002',
    12500,
    'USD',
    '33333333-3333-4333-8333-333333333302'::uuid,
    'Treasury credit'
  ),
  (SELECT payload FROM _dep_res),
  'admin_deposit idempotent replay returns identical stored payload'
);

-- Same key with altered amount / target / description rejected (23505)
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 12501, 'USD', '33333333-3333-4333-8333-333333333302'::uuid, 'Treasury credit')$$,
  '23505', NULL, 'admin_deposit rejects reused idempotency key with altered amount'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900003', 12500, 'USD', '33333333-3333-4333-8333-333333333302'::uuid, 'Treasury credit')$$,
  '23505', NULL, 'admin_deposit rejects reused idempotency key with altered target account'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 12500, 'USD', '33333333-3333-4333-8333-333333333302'::uuid, 'Different memo')$$,
  '23505', NULL, 'admin_deposit rejects reused idempotency key with altered description'
);

-- Admin deposit validation errors
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-999999', 1000, 'USD', '33333333-3333-4333-8333-333333333310'::uuid)$$,
  'P0002', NULL, 'admin_deposit rejects nonexistent target account'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900022', 1000, 'USD', '33333333-3333-4333-8333-333333333311'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects frozen account'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900004', 1000, 'USD', '33333333-3333-4333-8333-333333333312'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects closed account'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 0, 'USD', '33333333-3333-4333-8333-333333333313'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects zero amount'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', -500, 'USD', '33333333-3333-4333-8333-333333333314'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects negative amount'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 1000, 'EUR', '33333333-3333-4333-8333-333333333315'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects non-USD request currency'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900023', 1000, 'USD', '33333333-3333-4333-8333-333333333316'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects non-USD target account'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900024', 1000, 'USD', '33333333-3333-4333-8333-333333333317'::uuid)$$,
  '22023', NULL, 'admin_deposit rejects target account with non-2 fractional_digits'
);
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900033', 2, 'USD', '33333333-3333-4333-8333-333333333318'::uuid)$$,
  '22003', NULL, 'admin_deposit rejects balance overflow'
);

-- Verify failed deposit left no idempotency record (same key succeeds with valid payload)
SELECT is(
  (public.admin_deposit('NB-900002', 500, 'USD', '33333333-3333-4333-8333-333333333310'::uuid) ->> 'balance_minor_units')::bigint,
  63000::bigint,
  'failed admin_deposit left no stale idempotency record so valid retry succeeds'
);

-- Verify ledger audit attribution & no duplicate deposit rows (inspect as postgres)
RESET ROLE;
SELECT is(
  (SELECT balance_minor_units FROM public.bank_accounts WHERE account_number = 'NB-900002'),
  63000::bigint,
  'NB-900002 balance reflects only successful non-replayed deposits (50000 + 12500 + 500)'
);
SELECT is(
  (SELECT count(*)::integer FROM public.transactions WHERE account_id = 'a2000000-0000-4000-8000-000000000002'::uuid AND type = 'deposit' AND performed_by_user_id = '10000000-0000-4000-8000-000000000001'::uuid AND transfer_id IS NULL),
  2,
  'exactly 2 deposit ledger entries recorded with admin performed_by_user_id and NULL transfer_id'
);

-- ===========================================================================
-- 6. Customer Withdrawal Correctness, Ownership & Idempotency
-- ===========================================================================
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);

CREATE TEMP TABLE _wd_res AS
SELECT public.withdraw_funds(
  13000,
  'USD',
  '44444444-4444-4444-8444-444444444401'::uuid,
  NULL,
  'ATM cash'
) AS payload;

SELECT is(
  (SELECT (payload ->> 'balance_minor_units')::bigint FROM _wd_res),
  50000::bigint,
  'withdraw_funds debits Alice primary account from 63000 to 50000'
);

-- Replay with same key returns exact same result
SELECT is(
  public.withdraw_funds(13000, 'USD', '44444444-4444-4444-8444-444444444401'::uuid, NULL, 'ATM cash'),
  (SELECT payload FROM _wd_res),
  'withdraw_funds idempotent replay returns original payload without double debit'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(13001, 'USD', '44444444-4444-4444-8444-444444444401'::uuid, NULL, 'ATM cash')$$,
  '23505', NULL, 'withdraw_funds rejects reused key with altered amount'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(13000, 'USD', '44444444-4444-4444-8444-444444444401'::uuid, NULL, 'Other memo')$$,
  '23505', NULL, 'withdraw_funds rejects reused key with altered description'
);

-- Ownership, insufficient funds, inactive, precision & currency rejections
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '44444444-4444-4444-8444-444444444410'::uuid, 'a3000000-0000-4000-8000-000000000003'::uuid)$$,
  'P0002', NULL, 'withdraw_funds rejects another user account UUID'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '44444444-4444-4444-8444-444444444411'::uuid, 'ffffffff-ffff-4fff-8fff-ffffffffffff'::uuid)$$,
  'P0002', NULL, 'withdraw_funds rejects forged nonexistent account UUID'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(50001, 'USD', '44444444-4444-4444-8444-444444444412'::uuid)$$,
  'P0001', NULL, 'withdraw_funds rejects insufficient funds'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '44444444-4444-4444-8444-444444444413'::uuid, 'a2000000-0000-4000-8000-000000000022'::uuid)$$,
  '22023', NULL, 'withdraw_funds rejects frozen account'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '44444444-4444-4444-8444-444444444414'::uuid, 'a2000000-0000-4000-8000-000000000023'::uuid)$$,
  '22023', NULL, 'withdraw_funds rejects EUR account'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(1000, 'USD', '44444444-4444-4444-8444-444444444415'::uuid, 'a2000000-0000-4000-8000-000000000024'::uuid)$$,
  '22023', NULL, 'withdraw_funds rejects account with fractional_digits=3'
);
SELECT throws_ok(
  $$SELECT public.withdraw_funds(0, 'USD', '44444444-4444-4444-8444-444444444416'::uuid)$$,
  '22023', NULL, 'withdraw_funds rejects zero amount'
);

RESET ROLE;
SELECT is(
  (SELECT count(*)::integer FROM public.transactions WHERE account_id = 'a2000000-0000-4000-8000-000000000002'::uuid AND type = 'withdrawal' AND performed_by_user_id = '20000000-0000-4000-8000-000000000002'::uuid),
  1,
  'exactly 1 withdrawal ledger entry recorded with Alice performed_by_user_id'
);

-- ===========================================================================
-- 7. Customer Transfer Two-Leg Ledger, Privacy, Bounds & Idempotency
-- ===========================================================================
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);

-- Same UUID key across different operation ('transfer' vs 'withdraw') does NOT collide!
CREATE TEMP TABLE _trf_res AS
SELECT public.transfer_funds(
  'nb-900003',
  15000,
  'USD',
  '44444444-4444-4444-8444-444444444401'::uuid,
  NULL,
  'Rent split'
) AS payload;

SELECT is(
  (SELECT (payload ->> 'sender_balance_minor_units')::bigint FROM _trf_res),
  35000::bigint,
  'transfer_funds debits Alice from 50000 to 35000 (and allows same UUID across different operations)'
);
SELECT is(
  (SELECT payload ->> 'recipient_account_number' FROM _trf_res),
  'NB-900003',
  'transfer_funds returns public recipient_account_number'
);
SELECT ok(
  NOT (SELECT payload ? 'recipient_account_id' FROM _trf_res),
  'transfer_funds does NOT expose recipient internal UUID in return payload'
);

-- Replay with same key returns identical receipt
SELECT is(
  public.transfer_funds('NB-900003', 15000, 'USD', '44444444-4444-4444-8444-444444444401'::uuid, NULL, 'Rent split'),
  (SELECT payload FROM _trf_res),
  'transfer_funds idempotent replay returns original receipt without double transfer'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900003', 15001, 'USD', '44444444-4444-4444-8444-444444444401'::uuid, NULL, 'Rent split')$$,
  '23505', NULL, 'transfer_funds rejects reused key with altered amount'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900001', 15000, 'USD', '44444444-4444-4444-8444-444444444401'::uuid, NULL, 'Rent split')$$,
  '23505', NULL, 'transfer_funds rejects reused key with altered recipient'
);

-- Different user using the exact same UUID key succeeds independently
SELECT set_config('request.jwt.claim.sub', '30000000-0000-4000-8000-000000000003', true);
SELECT is(
  (public.transfer_funds('NB-900002', 5000, 'USD', '44444444-4444-4444-8444-444444444401'::uuid) ->> 'sender_balance_minor_units')::bigint,
  35000::bigint,
  'different user can use same idempotency UUID independently (Bob 25000+15000-5000 = 35000)'
);

-- Transfer rejection cases as Alice (current balance = 35000 + 5000 = 40000)
SELECT set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);

SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900002', 1000, 'USD', '55555555-5555-4555-8555-555555555501'::uuid)$$,
  '23505', NULL, 'transfer_funds rejects self-transfer'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-999999', 1000, 'USD', '55555555-5555-4555-8555-555555555502'::uuid)$$,
  'P0002', NULL, 'transfer_funds rejects unknown recipient account number'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900001', 1000, 'USD', '55555555-5555-4555-8555-555555555503'::uuid, 'a3000000-0000-4000-8000-000000000003'::uuid)$$,
  'P0002', NULL, 'transfer_funds rejects sender account owned by another user'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900004', 1000, 'USD', '55555555-5555-4555-8555-555555555504'::uuid)$$,
  '22023', NULL, 'transfer_funds rejects closed recipient account'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900003', 1000, 'USD', '55555555-5555-4555-8555-555555555505'::uuid, 'a2000000-0000-4000-8000-000000000022'::uuid)$$,
  '22023', NULL, 'transfer_funds rejects frozen sender account'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900023', 1000, 'USD', '55555555-5555-4555-8555-555555555506'::uuid)$$,
  '22023', NULL, 'transfer_funds rejects EUR recipient account'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900024', 1000, 'USD', '55555555-5555-4555-8555-555555555507'::uuid)$$,
  '22023', NULL, 'transfer_funds rejects recipient account with fractional_digits=3'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900003', 40001, 'USD', '55555555-5555-4555-8555-555555555508'::uuid)$$,
  'P0001', NULL, 'transfer_funds rejects insufficient sender funds'
);
SELECT throws_ok(
  $$SELECT public.transfer_funds('NB-900033', 2, 'USD', '55555555-5555-4555-8555-555555555509'::uuid)$$,
  '22003', NULL, 'transfer_funds rejects recipient balance overflow'
);

-- Verify two-leg transfer rows, shared transfer_id, actor attribution, and intact balances
RESET ROLE;
SELECT is(
  (SELECT balance_minor_units FROM public.bank_accounts WHERE account_number = 'NB-900002'),
  40000::bigint,
  'Alice final balance is 40000 after transfers and failed-transfer rollbacks'
);
SELECT is(
  (SELECT balance_minor_units FROM public.bank_accounts WHERE account_number = 'NB-900003'),
  35000::bigint,
  'Bob final balance is 35000 after transfers and failed-transfer rollbacks'
);
SELECT is(
  (
    SELECT count(*)::integer
    FROM public.transactions
    WHERE transfer_id = (SELECT (payload ->> 'transfer_id')::uuid FROM _trf_res)
      AND performed_by_user_id = '20000000-0000-4000-8000-000000000002'::uuid
      AND type IN ('transfer_debit', 'transfer_credit')
  ),
  2,
  'transfer created exactly 2 ledger legs (transfer_debit & transfer_credit) sharing transfer_id and performed_by_user_id'
);
SELECT is(
  (
    SELECT count(*)::integer
    FROM public.transfers
    WHERE id = (SELECT (payload ->> 'transfer_id')::uuid FROM _trf_res)
      AND sender_account_id = 'a2000000-0000-4000-8000-000000000002'::uuid
      AND recipient_account_id = 'a3000000-0000-4000-8000-000000000003'::uuid
      AND amount_minor_units = 15000
  ),
  1,
  'exactly 1 parent row exists in public.transfers matching sender, recipient, and amount'
);

-- ===========================================================================
-- 8. Admin Role Revocation Immediately Blocks Subsequent Deposits
-- ===========================================================================
DELETE FROM public.user_roles
WHERE user_id = '10000000-0000-4000-8000-000000000001'::uuid
  AND role = 'admin';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);

SELECT is(public.is_current_user_admin(), false, 'revoked Admin returns false from is_current_user_admin()');
SELECT throws_ok(
  $$SELECT public.admin_deposit('NB-900002', 1000, 'USD', '66666666-6666-4666-8666-666666666601'::uuid)$$,
  '42501', NULL, 'revoked Admin is immediately rejected by admin_deposit'
);

RESET ROLE;

SELECT * FROM finish();

ROLLBACK;

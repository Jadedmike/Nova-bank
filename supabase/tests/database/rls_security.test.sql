-- =============================================================================
-- Nova Bank — PostgreSQL Security, RLS, Privilege & Signup Trigger Test Suite
-- =============================================================================
-- Repeatable pgTAP test suite covering:
--   1. public.profiles RLS & column-scoped UPDATE (username) privileges
--   2. public.bank_accounts RLS & write denial
--   3. public.transactions RLS & write denial
--   4. public.transfers RLS (sender, recipient, unrelated) & write denial
--   5. public.handle_new_user() EXECUTE privilege revocation
--   6. auth.users -> on_auth_user_created signup trigger normalization & safety
--
-- Runs inside a single transaction and rolls back all fixtures on completion.
-- =============================================================================

BEGIN;

SELECT plan(45);

-- ---------------------------------------------------------------------------
-- Fixtures: Deterministic Test Users, Accounts, Transfers, and Transactions
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES
  (
    '11111111-1111-4111-8111-111111111111'::uuid,
    'alice@novabank.test',
    '{"username": "Alice"}'::jsonb
  ),
  (
    '22222222-2222-4222-8222-222222222222'::uuid,
    'bob@novabank.test',
    '{"username": "Bob"}'::jsonb
  ),
  (
    '33333333-3333-4333-8333-333333333333'::uuid,
    'carol@novabank.test',
    '{"username": "Carol"}'::jsonb
  );

INSERT INTO public.bank_accounts (
  id,
  owner_user_id,
  account_number,
  currency_code,
  fractional_digits,
  balance_minor_units,
  status
)
VALUES
  (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    '11111111-1111-4111-8111-111111111111'::uuid,
    'NB-100001',
    'USD',
    2,
    50000,
    'active'
  ),
  (
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid,
    '22222222-2222-4222-8222-222222222222'::uuid,
    'NB-100002',
    'USD',
    2,
    25000,
    'active'
  ),
  (
    'cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid,
    '33333333-3333-4333-8333-333333333333'::uuid,
    'NB-100003',
    'USD',
    2,
    10000,
    'active'
  );

-- Transfer 1: User A (sender) -> User B (recipient)
-- Transfer 2: User B (sender) -> User A (recipient)
INSERT INTO public.transfers (
  id,
  sender_account_id,
  recipient_account_id,
  amount_minor_units,
  currency_code,
  fractional_digits
)
VALUES
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid,
    5000,
    'USD',
    2
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'::uuid,
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    2500,
    'USD',
    2
  );

INSERT INTO public.transactions (
  account_id,
  type,
  amount_minor_units,
  currency_code,
  fractional_digits,
  description,
  status,
  transfer_id
)
VALUES
  (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
    'transfer_debit',
    5000,
    'USD',
    2,
    'Transfer to Bob',
    'completed',
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid
  ),
  (
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid,
    'transfer_credit',
    5000,
    'USD',
    2,
    'Transfer from Alice',
    'completed',
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid
  ),
  (
    'cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid,
    'deposit',
    10000,
    'USD',
    2,
    'Initial deposit',
    'completed',
    NULL
  );

-- ===========================================================================
-- 1. Profiles RLS & Column-Scoped Privileges (User A)
-- ===========================================================================
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '11111111-1111-4111-8111-111111111111',
    'role', 'authenticated'
  )::text,
  true
);

SELECT is(
  (SELECT count(*)::int FROM public.profiles),
  1,
  'User A sees exactly 1 profile row'
);

SELECT is(
  (SELECT id FROM public.profiles),
  '11111111-1111-4111-8111-111111111111'::uuid,
  'User A sees only own profile ID'
);

SELECT is(
  (
    SELECT count(*)::int
    FROM public.profiles
    WHERE id = '22222222-2222-4222-8222-222222222222'::uuid
  ),
  0,
  'User A cannot read User B profile'
);

SELECT lives_ok(
  $$
    UPDATE public.profiles
    SET username = 'Alice Updated'
    WHERE id = '11111111-1111-4111-8111-111111111111'::uuid
  $$,
  'User A can update own username'
);

SELECT is(
  (
    SELECT username
    FROM public.profiles
    WHERE id = '11111111-1111-4111-8111-111111111111'::uuid
  ),
  'Alice Updated',
  'User A username update persisted'
);

-- Cross-user UPDATE is permitted by column grant but filtered to 0 rows by RLS
SELECT lives_ok(
  $$
    UPDATE public.profiles
    SET username = 'Hacked'
    WHERE id = '22222222-2222-4222-8222-222222222222'::uuid
  $$,
  'Cross-user profile UPDATE affects 0 rows without permission error'
);

-- Column-restricted and table-restricted operations fail with SQLSTATE 42501
SELECT throws_ok(
  $$
    UPDATE public.profiles
    SET id = '22222222-2222-4222-8222-222222222222'::uuid
    WHERE id = '11111111-1111-4111-8111-111111111111'::uuid
  $$,
  '42501',
  NULL,
  'User A cannot update profiles.id'
);

SELECT throws_ok(
  $$
    UPDATE public.profiles
    SET created_at = now()
    WHERE id = '11111111-1111-4111-8111-111111111111'::uuid
  $$,
  '42501',
  NULL,
  'User A cannot update profiles.created_at'
);

SELECT throws_ok(
  $$
    UPDATE public.profiles
    SET updated_at = now()
    WHERE id = '11111111-1111-4111-8111-111111111111'::uuid
  $$,
  '42501',
  NULL,
  'User A cannot update profiles.updated_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (id, username)
    VALUES ('99999999-9999-4999-8999-999999999999'::uuid, 'Fake')
  $$,
  '42501',
  NULL,
  'authenticated cannot INSERT into public.profiles'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id = '11111111-1111-4111-8111-111111111111'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot DELETE from public.profiles'
);

-- ===========================================================================
-- 2. Bank Accounts RLS & Write Denial (User A)
-- ===========================================================================
SELECT is(
  (SELECT count(*)::int FROM public.bank_accounts),
  1,
  'User A sees exactly 1 bank account'
);

SELECT is(
  (SELECT id FROM public.bank_accounts),
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
  'User A sees only own bank account'
);

SELECT is(
  (
    SELECT count(*)::int
    FROM public.bank_accounts
    WHERE owner_user_id = '22222222-2222-4222-8222-222222222222'::uuid
  ),
  0,
  'User A cannot read User B bank account'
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
      '11111111-1111-4111-8111-111111111111'::uuid,
      'NB-999999',
      'USD',
      2,
      999999
    )
  $$,
  '42501',
  NULL,
  'authenticated cannot INSERT into public.bank_accounts'
);

SELECT throws_ok(
  $$
    UPDATE public.bank_accounts
    SET balance_minor_units = 9999999
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot UPDATE bank_accounts.balance_minor_units'
);

SELECT throws_ok(
  $$
    UPDATE public.bank_accounts
    SET owner_user_id = '22222222-2222-4222-8222-222222222222'::uuid
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot UPDATE bank_accounts.owner_user_id'
);

SELECT throws_ok(
  $$
    DELETE FROM public.bank_accounts
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot DELETE from public.bank_accounts'
);

-- ===========================================================================
-- 3. Transactions RLS & Write Denial (User A)
-- ===========================================================================
SELECT is(
  (SELECT count(*)::int FROM public.transactions),
  1,
  'User A direct query on public.transactions sees exactly 1 row'
);

SELECT is(
  (SELECT account_id FROM public.transactions),
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
  'User A sees only transactions for own bank account'
);

SELECT is(
  (
    SELECT count(*)::int
    FROM public.transactions
    WHERE account_id IN (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid,
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid
    )
  ),
  0,
  'User A cannot read User B or User C transactions'
);

SELECT throws_ok(
  $$
    INSERT INTO public.transactions (
      account_id,
      type,
      amount_minor_units,
      currency_code,
      fractional_digits,
      description
    )
    VALUES (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
      'deposit',
      1000,
      'USD',
      2,
      'Forged'
    )
  $$,
  '42501',
  NULL,
  'authenticated cannot INSERT into public.transactions'
);

SELECT throws_ok(
  $$
    UPDATE public.transactions
    SET amount_minor_units = 999999
    WHERE account_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot UPDATE public.transactions'
);

SELECT throws_ok(
  $$
    DELETE FROM public.transactions
    WHERE account_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot DELETE from public.transactions'
);

-- ===========================================================================
-- 4. Transfers Direct Access Denial (Option A Privacy) & Write Denial
-- ===========================================================================
SELECT throws_ok(
  $$
    SELECT id, sender_account_id, recipient_account_id
    FROM public.transfers
  $$,
  '42501',
  NULL,
  'Sender User A cannot directly SELECT public.transfers (hides recipient internal UUID)'
);

SELECT throws_ok(
  $$
    INSERT INTO public.transfers (
      sender_account_id,
      recipient_account_id,
      amount_minor_units,
      currency_code,
      fractional_digits
    )
    VALUES (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid,
      100,
      'USD',
      2
    )
  $$,
  '42501',
  NULL,
  'authenticated cannot INSERT into public.transfers'
);

SELECT throws_ok(
  $$
    UPDATE public.transfers
    SET amount_minor_units = 1
    WHERE id = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot UPDATE public.transfers'
);

SELECT throws_ok(
  $$
    DELETE FROM public.transfers
    WHERE id = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid
  $$,
  '42501',
  NULL,
  'authenticated cannot DELETE from public.transfers'
);

-- Switch to User B (recipient in Transfer 1, sender in Transfer 2)
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '22222222-2222-4222-8222-222222222222',
    'role', 'authenticated'
  )::text,
  true
);

SELECT throws_ok(
  $$
    SELECT id, sender_account_id, recipient_account_id
    FROM public.transfers
  $$,
  '42501',
  NULL,
  'Recipient User B cannot directly SELECT public.transfers (hides sender internal UUID)'
);

SELECT is(
  (SELECT count(*)::int FROM public.transactions),
  1,
  'User B sees only own transaction'
);

SELECT is(
  (SELECT transfer_id FROM public.transactions),
  'dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid,
  'User B transfer history via public.transactions retains shared transfer_id'
);

-- Switch to User C (unrelated to Transfer 1 and Transfer 2)
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '33333333-3333-4333-8333-333333333333',
    'role', 'authenticated'
  )::text,
  true
);

SELECT throws_ok(
  $$
    SELECT count(*)::int FROM public.transfers
  $$,
  '42501',
  NULL,
  'Unrelated User C cannot directly SELECT public.transfers'
);

SELECT is(
  (SELECT count(*)::int FROM public.transactions),
  1,
  'User C sees only own deposit transaction'
);

RESET ROLE;
SELECT set_config('request.jwt.claims', '', true);

SELECT ok(
  NOT has_table_privilege('anon', 'public.transfers', 'SELECT'),
  'Unauthenticated anon role cannot SELECT public.transfers'
);

SELECT ok(
  NOT has_table_privilege('public', 'public.transfers', 'SELECT'),
  'PUBLIC role cannot SELECT public.transfers'
);

SELECT is(
  (
    SELECT username
    FROM public.profiles
    WHERE id = '22222222-2222-4222-8222-222222222222'::uuid
  ),
  'Bob',
  'User B username remained unchanged after cross-user UPDATE attempt by User A'
);

-- ===========================================================================
-- 5. Function Privilege Tests (public.handle_new_user)
-- ===========================================================================
SELECT ok(
  NOT has_function_privilege('public', 'public.handle_new_user()', 'EXECUTE'),
  'PUBLIC cannot execute public.handle_new_user()'
);

SELECT ok(
  NOT has_function_privilege('anon', 'public.handle_new_user()', 'EXECUTE'),
  'anon cannot execute public.handle_new_user()'
);

SELECT ok(
  NOT has_function_privilege('authenticated', 'public.handle_new_user()', 'EXECUTE'),
  'authenticated cannot execute public.handle_new_user()'
);

-- ===========================================================================
-- 6. Signup Trigger Runtime Tests (on_auth_user_created)
-- ===========================================================================
INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES
  (
    '44444444-4444-4444-8444-444444444444'::uuid,
    'dana@novabank.test',
    '{"username": "  Dana White  "}'::jsonb
  ),
  (
    '55555555-5555-4555-8555-555555555555'::uuid,
    'eli@novabank.test',
    '{"username": "  ab  "}'::jsonb
  );

SELECT is(
  (
    SELECT count(*)::int
    FROM public.profiles
    WHERE id = '44444444-4444-4444-8444-444444444444'::uuid
  ),
  1,
  'Signup trigger creates 1 profile row for valid trimmed username'
);

SELECT is(
  (
    SELECT username
    FROM public.profiles
    WHERE id = '44444444-4444-4444-8444-444444444444'::uuid
  ),
  'Dana White',
  'Signup trigger trims leading and trailing whitespace from valid username'
);

SELECT is(
  (
    SELECT count(*)::int
    FROM public.bank_accounts
    WHERE owner_user_id = '44444444-4444-4444-8444-444444444444'::uuid
  ),
  0,
  'Signup trigger does not create any bank_accounts for new user Dana'
);

SELECT is(
  (
    SELECT count(*)::int
    FROM public.profiles
    WHERE id = '55555555-5555-4555-8555-555555555555'::uuid
  ),
  1,
  'Signup trigger creates 1 profile row even when optional username is invalid'
);

SELECT is(
  (
    SELECT username
    FROM public.profiles
    WHERE id = '55555555-5555-4555-8555-555555555555'::uuid
  ),
  NULL::text,
  'Signup trigger sets invalid optional username to NULL'
);

SELECT is(
  (
    SELECT count(*)::int
    FROM public.bank_accounts
    WHERE owner_user_id = '55555555-5555-4555-8555-555555555555'::uuid
  ),
  0,
  'Signup trigger does not create any bank_accounts for new user Eli'
);

SELECT * FROM finish();

ROLLBACK;

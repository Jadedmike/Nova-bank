-- PHASE-03.3.1: Core banking PostgreSQL schema, constraints, and indexes.
--
-- Scope notes:
-- - Defines public.profiles, public.bank_accounts, public.transfers, and
--   public.transactions with PostgreSQL-native types and local CHECK/UNIQUE
--   invariants matching the Dart Domain layer (Money, BankAccount,
--   BankTransaction, TransferReceipt).
-- - Cross-table account-currency consistency (ensuring a transaction or
--   transfer currency matches the referenced bank_account currency) cannot be
--   enforced by a PostgreSQL CHECK constraint and will be enforced by trusted
--   PostgreSQL RPC logic in a later phase.
-- - Signup triggers, RLS policies, role privileges, and financial RPCs are
--   intentionally omitted from this migration and deferred to subsequent
--   PHASE-03.3 / PHASE-03.5 migrations.

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  username text NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT profiles_username_valid CHECK (
    username IS NULL
    OR (
      username = btrim(username)
      AND char_length(username) BETWEEN 3 AND 64
    )
  )
);

CREATE TABLE public.bank_accounts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL REFERENCES public.profiles (id),
  account_number text NOT NULL,
  currency_code char(3) NOT NULL,
  fractional_digits smallint NOT NULL,
  balance_minor_units bigint NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'active',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT bank_accounts_account_number_key UNIQUE (account_number),
  CONSTRAINT bank_accounts_account_number_format CHECK (
    account_number ~ '^NB-[0-9]{6,}$'
  ),
  CONSTRAINT bank_accounts_currency_code_format CHECK (
    currency_code ~ '^[A-Z]{3}$'
  ),
  CONSTRAINT bank_accounts_fractional_digits_range CHECK (
    fractional_digits BETWEEN 0 AND 4
  ),
  CONSTRAINT bank_accounts_balance_range CHECK (
    balance_minor_units >= 0
    AND balance_minor_units <= 9007199254740991
  ),
  CONSTRAINT bank_accounts_status_valid CHECK (
    status IN ('active', 'frozen', 'closed')
  )
);

CREATE INDEX idx_bank_accounts_owner_user_id
  ON public.bank_accounts (owner_user_id);

-- Parent transfer entity created before public.transactions so
-- transactions.transfer_id can reference transfers.id without circular FKs.
CREATE TABLE public.transfers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_account_id uuid NOT NULL REFERENCES public.bank_accounts (id),
  recipient_account_id uuid NOT NULL REFERENCES public.bank_accounts (id),
  amount_minor_units bigint NOT NULL,
  currency_code char(3) NOT NULL,
  fractional_digits smallint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT transfers_distinct_accounts CHECK (
    sender_account_id <> recipient_account_id
  ),
  CONSTRAINT transfers_amount_range CHECK (
    amount_minor_units > 0
    AND amount_minor_units <= 9007199254740991
  ),
  CONSTRAINT transfers_currency_code_format CHECK (
    currency_code ~ '^[A-Z]{3}$'
  ),
  CONSTRAINT transfers_fractional_digits_range CHECK (
    fractional_digits BETWEEN 0 AND 4
  )
);

CREATE TABLE public.transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.bank_accounts (id),
  type text NOT NULL,
  amount_minor_units bigint NOT NULL,
  currency_code char(3) NOT NULL,
  fractional_digits smallint NOT NULL,
  description text NULL,
  status text NOT NULL DEFAULT 'completed',
  transfer_id uuid NULL REFERENCES public.transfers (id),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT transactions_type_valid CHECK (
    type IN ('deposit', 'withdrawal', 'transfer_debit', 'transfer_credit')
  ),
  CONSTRAINT transactions_amount_range CHECK (
    amount_minor_units > 0
    AND amount_minor_units <= 9007199254740991
  ),
  CONSTRAINT transactions_currency_code_format CHECK (
    currency_code ~ '^[A-Z]{3}$'
  ),
  CONSTRAINT transactions_fractional_digits_range CHECK (
    fractional_digits BETWEEN 0 AND 4
  ),
  CONSTRAINT transactions_status_valid CHECK (
    status IN ('completed')
  ),
  CONSTRAINT transactions_transfer_id_consistency CHECK (
    (
      type IN ('transfer_debit', 'transfer_credit')
      AND transfer_id IS NOT NULL
    )
    OR (
      type IN ('deposit', 'withdrawal')
      AND transfer_id IS NULL
    )
  )
);

CREATE INDEX idx_transactions_account_created_id
  ON public.transactions (account_id, created_at DESC, id DESC);

CREATE INDEX idx_transactions_transfer_id
  ON public.transactions (transfer_id)
  WHERE transfer_id IS NOT NULL;

CREATE UNIQUE INDEX uq_transactions_transfer_type
  ON public.transactions (transfer_id, type)
  WHERE transfer_id IS NOT NULL;

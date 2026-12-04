-- PHASE-03.3.3: Enable Row Level Security and least-privilege SQL grants.
--
-- Scope notes:
-- - Enables RLS (without FORCE ROW LEVEL SECURITY) on public.profiles,
--   public.bank_accounts, public.transactions, and public.transfers.
-- - Revokes all table privileges from PUBLIC, anon, and authenticated, then
--   grants only minimum required SELECT (and column-scoped UPDATE(username) on
--   public.profiles) to authenticated.
-- - Revokes direct EXECUTE on public.handle_new_user() from PUBLIC, anon, and
--   authenticated; in PostgreSQL, AFTER INSERT triggers on auth.users continue
--   to fire normally without client EXECUTE privileges on the trigger function.
-- - Assumes standard Supabase default schema USAGE grants on public and auth
--   remain intact for authenticated PostgREST evaluation of auth.uid().
-- - Does NOT create financial RPCs, SECURITY DEFINER helpers, idempotency
--   tables, or service_role policies.

-- 1. Enable Row Level Security on the four banking tables.
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bank_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transfers ENABLE ROW LEVEL SECURITY;

-- 2. Revoke all table privileges from PUBLIC, anon, and authenticated.
REVOKE ALL ON TABLE public.profiles FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.bank_accounts FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.transactions FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.transfers FROM PUBLIC, anon, authenticated;

-- 3. Grant least-privilege table access to authenticated only.
GRANT SELECT, UPDATE (username) ON TABLE public.profiles TO authenticated;
GRANT SELECT ON TABLE public.bank_accounts TO authenticated;
GRANT SELECT ON TABLE public.transactions TO authenticated;
GRANT SELECT ON TABLE public.transfers TO authenticated;

-- 4. Restrict direct client execution of the signup trigger function.
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;

-- 5. RLS policies for public.profiles.
CREATE POLICY profiles_select_own
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (id = auth.uid());

CREATE POLICY profiles_update_own
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- 6. RLS policies for public.bank_accounts.
CREATE POLICY bank_accounts_select_own
  ON public.bank_accounts
  FOR SELECT
  TO authenticated
  USING (owner_user_id = auth.uid());

-- 7. RLS policies for public.transactions.
CREATE POLICY transactions_select_own
  ON public.transactions
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.bank_accounts AS a
      WHERE a.id = account_id
        AND a.owner_user_id = auth.uid()
    )
  );

-- 8. RLS policies for public.transfers.
CREATE POLICY transfers_select_participant
  ON public.transfers
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.bank_accounts AS a
      WHERE a.id IN (sender_account_id, recipient_account_id)
        AND a.owner_user_id = auth.uid()
    )
  );

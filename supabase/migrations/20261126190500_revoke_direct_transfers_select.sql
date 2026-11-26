-- PHASE-03.7.1 (F-L1): Enforce Option A counterparty UUID privacy on
-- public.transfers by revoking direct authenticated/anon/PUBLIC SELECT access.
--
-- Scope notes:
-- - Additive migration only: preserves public.transfers schema, foreign keys,
--   and existing financial RPCs (public.transfer_funds runs as SECURITY DEFINER
--   owned by postgres and continues to record transfers atomically).
-- - Flutter never queries public.transfers directly; sender and recipient
--   transfer history is served via RLS-enforced public.transactions (which
--   exposes each user's own debit/credit ledger leg and shared transfer_id
--   without exposing the counterparty's internal bank_accounts.id UUID).
-- - Keeps RLS enabled on public.transfers and drops the obsolete
--   transfers_select_participant policy so direct PostgREST queries cannot
--   read sender_account_id or recipient_account_id internal UUIDs.

DROP POLICY IF EXISTS transfers_select_participant ON public.transfers;

REVOKE ALL ON TABLE public.transfers FROM PUBLIC, anon, authenticated;

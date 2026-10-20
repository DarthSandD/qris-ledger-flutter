-- QRIS Ledger — Supabase initial migration (001_init.sql)
--
-- Run in: Supabase Dashboard → SQL Editor → paste this file → Run.
-- Requires the hosted Supabase project (auth.users exists there).
-- Idempotent where practical: safe to re-run (IF NOT EXISTS / DROP POLICY IF EXISTS
-- / DROP TRIGGER IF EXISTS / CREATE OR REPLACE FUNCTION).
--
-- SECURITY MODEL:
-- - The anon key is PUBLIC by design. Row Level Security (RLS) is the security boundary.
-- - A service-role bypass exists by design in Supabase, but it is NEVER used in the app.
-- - Raw QRIS payloads are NEVER stored and NEVER sent to the backend. Only parsed,
--   user-visible fields (merchant, city, nmid, mcc, amount, category, wallet, note)
--   are stored. See the comment on the transactions table below.
--
-- TIMESTAMP CONTRACT (reconciled 2026-10-20):
-- - Client-owned time fields (transactions.ts, transactions.updated_at,
--   salary_configs.updated_at, strict_logs.ts) are EPOCH MILLISECONDS (bigint).
--   The shipped app (v2.3.0) writes and compares them as ints for last-write-wins
--   sync, so the schema must match the client, not the other way round.
-- - Server-owned fields (created_at) stay timestamptz; the client never reads them.

-- ---------------------------------------------------------------------------
-- Extensions
-- ---------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- transactions
-- ---------------------------------------------------------------------------
-- Raw QRIS payloads are never stored.
CREATE TABLE IF NOT EXISTS public.transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  ts bigint NOT NULL,
  merchant text NOT NULL,
  city text NOT NULL DEFAULT '',
  nmid text NOT NULL DEFAULT '',
  mcc text NOT NULL DEFAULT '',
  amount numeric NOT NULL CHECK (amount >= 0),
  category text NOT NULL,
  wallet text NOT NULL DEFAULT '',
  note text NOT NULL DEFAULT '',
  status text NOT NULL CHECK (status IN ('Pending', 'Paid', 'Cancelled')),
  device_id text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at bigint NOT NULL DEFAULT 0
);
COMMENT ON TABLE public.transactions IS 'Raw QRIS payloads are never stored.';

-- ---------------------------------------------------------------------------
-- salary_configs
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.salary_configs (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  salary numeric NOT NULL DEFAULT 0 CHECK (salary >= 0),
  payday int NOT NULL DEFAULT 1 CHECK (payday BETWEEN 1 AND 31),
  splits jsonb NOT NULL DEFAULT '{"Needs": 50, "Wants": 30, "Savings": 20}'::jsonb
    CHECK (
      (splits ? 'Needs')
      AND (splits ? 'Wants')
      AND (splits ? 'Savings')
      AND ((splits ->> 'Needs')::numeric BETWEEN 0 AND 100)
      AND ((splits ->> 'Wants')::numeric BETWEEN 0 AND 100)
      AND ((splits ->> 'Savings')::numeric BETWEEN 0 AND 100)
      AND (
        (splits ->> 'Needs')::numeric
        + (splits ->> 'Wants')::numeric
        + (splits ->> 'Savings')::numeric
      ) = 100
    ),
  goal jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at bigint NOT NULL DEFAULT 0
);

-- ---------------------------------------------------------------------------
-- strict_logs
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.strict_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  ts bigint NOT NULL,
  bucket text NOT NULL,
  over_amount numeric NOT NULL DEFAULT 0 CHECK (over_amount >= 0),
  reason text NOT NULL DEFAULT ''
);

-- ---------------------------------------------------------------------------
-- Indexes
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_transactions_user_ts
  ON public.transactions (user_id, ts DESC);
CREATE INDEX IF NOT EXISTS idx_transactions_user_status
  ON public.transactions (user_id, status);
CREATE INDEX IF NOT EXISTS idx_strict_logs_user_ts
  ON public.strict_logs (user_id, ts DESC);

-- ---------------------------------------------------------------------------
-- updated_at ownership (reconciled 2026-10-20)
-- ---------------------------------------------------------------------------
-- updated_at is CLIENT-OWNED epoch milliseconds: the app sets it on every
-- write and sync compares it for last-write-wins. There is deliberately NO
-- touch trigger: a server-side now() would break the bigint type and the
-- LWW comparison. (The old touch_updated_at trigger was removed for this.)

-- ---------------------------------------------------------------------------
-- profiles auto-create on signup
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (user_id)
  VALUES (NEW.id)
  ON CONFLICT DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Row Level Security (RLS)
-- ---------------------------------------------------------------------------
-- Every table: ENABLE RLS + 4 policies (SELECT / INSERT / UPDATE / DELETE),
-- each scoped to auth.uid() = user_id. No GRANTs to anon: anon gets no direct
-- table access beyond what RLS + auth allow; the anon key alone grants nothing
-- without a signed-in user whose uid matches the row's user_id.

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salary_configs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.strict_logs ENABLE ROW LEVEL SECURITY;

-- profiles
DROP POLICY IF EXISTS profiles_select_own ON public.profiles;
CREATE POLICY profiles_select_own ON public.profiles
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS profiles_insert_own ON public.profiles;
CREATE POLICY profiles_insert_own ON public.profiles
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS profiles_update_own ON public.profiles;
CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS profiles_delete_own ON public.profiles;
CREATE POLICY profiles_delete_own ON public.profiles
  FOR DELETE USING (auth.uid() = user_id);

-- transactions
DROP POLICY IF EXISTS transactions_select_own ON public.transactions;
CREATE POLICY transactions_select_own ON public.transactions
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS transactions_insert_own ON public.transactions;
CREATE POLICY transactions_insert_own ON public.transactions
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS transactions_update_own ON public.transactions;
CREATE POLICY transactions_update_own ON public.transactions
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS transactions_delete_own ON public.transactions;
CREATE POLICY transactions_delete_own ON public.transactions
  FOR DELETE USING (auth.uid() = user_id);

-- salary_configs
DROP POLICY IF EXISTS salary_configs_select_own ON public.salary_configs;
CREATE POLICY salary_configs_select_own ON public.salary_configs
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS salary_configs_insert_own ON public.salary_configs;
CREATE POLICY salary_configs_insert_own ON public.salary_configs
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS salary_configs_update_own ON public.salary_configs;
CREATE POLICY salary_configs_update_own ON public.salary_configs
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS salary_configs_delete_own ON public.salary_configs;
CREATE POLICY salary_configs_delete_own ON public.salary_configs
  FOR DELETE USING (auth.uid() = user_id);

-- strict_logs
DROP POLICY IF EXISTS strict_logs_select_own ON public.strict_logs;
CREATE POLICY strict_logs_select_own ON public.strict_logs
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS strict_logs_insert_own ON public.strict_logs;
CREATE POLICY strict_logs_insert_own ON public.strict_logs
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS strict_logs_update_own ON public.strict_logs;
CREATE POLICY strict_logs_update_own ON public.strict_logs
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS strict_logs_delete_own ON public.strict_logs;
CREATE POLICY strict_logs_delete_own ON public.strict_logs
  FOR DELETE USING (auth.uid() = user_id);

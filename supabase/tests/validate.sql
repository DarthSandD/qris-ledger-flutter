-- QRIS Ledger — DB verification (tests/validate.sql)
--
-- Run AFTER migrations/001_init.sql has been applied to a scratch DB
-- (see tests/rls_check.sh, which creates a stub auth schema, applies the
-- migration, then runs this file). Run as a superuser: superusers bypass
-- RLS, so these checks verify schema/constraints, not RLS enforcement per se.
-- RLS enforcement (auth.uid() scoping) is verified by the policy-presence
-- checks below + the grep checks in rls_check.sh.
--
-- Any failed check raises an exception; psql with -v ON_ERROR_STOP=1 stops.

-- ---------------------------------------------------------------------------
-- 0. Test user for FK targets (stub auth.users in scratch DB only)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, email)
VALUES ('11111111-1111-1111-1111-111111111111', 'validate@example.com')
ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 1. Tables exist
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['profiles', 'transactions', 'salary_configs', 'strict_logs'] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = t
    ) THEN
      RAISE EXCEPTION 'missing table: %', t;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: all 4 tables exist';
END $$;

-- ---------------------------------------------------------------------------
-- 2. RLS enabled on all 4 tables
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT tablename FROM pg_tables
    WHERE schemaname = 'public'
      AND tablename IN ('profiles', 'transactions', 'salary_configs', 'strict_logs')
      AND rowsecurity = false
  LOOP
    RAISE EXCEPTION 'RLS NOT enabled on: %', r.tablename;
  END LOOP;
  RAISE NOTICE 'PASS: RLS enabled on all 4 tables';
END $$;

-- ---------------------------------------------------------------------------
-- 3. Exactly 4 policies per table, each scoped to auth.uid() = user_id
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  r record;
  c int;
BEGIN
  FOR r IN
    SELECT unnest(ARRAY['profiles', 'transactions', 'salary_configs', 'strict_logs']) AS t
  LOOP
    SELECT count(*) INTO c FROM pg_policies
    WHERE schemaname = 'public' AND tablename = r.t;
    IF c <> 4 THEN
      RAISE EXCEPTION 'expected 4 policies on %, found %', r.t, c;
    END IF;
    SELECT count(*) INTO c FROM pg_policies
    WHERE schemaname = 'public' AND tablename = r.t
      AND (qual LIKE '%auth.uid() = user_id%' OR with_check LIKE '%auth.uid() = user_id%');
    IF c <> 4 THEN
      RAISE EXCEPTION 'not all 4 policies on % reference auth.uid() = user_id (found %)', r.t, c;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: 4 auth.uid()-scoped policies per table';
END $$;

-- ---------------------------------------------------------------------------
-- 4. No raw/payload column anywhere (raw QRIS is never stored)
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  c int;
BEGIN
  SELECT count(*) INTO c FROM information_schema.columns
  WHERE table_schema = 'public'
    AND (column_name ILIKE '%raw%' OR column_name ILIKE '%payload%');
  IF c <> 0 THEN
    RAISE EXCEPTION 'forbidden raw/payload column(s) found: %', c;
  END IF;
  RAISE NOTICE 'PASS: no raw/payload columns';
END $$;

-- ---------------------------------------------------------------------------
-- 5. Splits CHECK: sum 100 OK, sum 90 FAILS
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  -- sum = 100 must succeed
  INSERT INTO public.salary_configs (user_id, salary, payday, splits, goal)
  VALUES ('11111111-1111-1111-1111-111111111111', 5000000, 1,
          '{"Needs": 50, "Wants": 30, "Savings": 20}'::jsonb, '{}'::jsonb)
  ON CONFLICT (user_id) DO UPDATE
    SET splits = EXCLUDED.splits;
  RAISE NOTICE 'PASS: splits sum=100 accepted';
END $$;

DO $$
BEGIN
  -- sum = 90 must fail with check_violation
  BEGIN
    UPDATE public.salary_configs
    SET splits = '{"Needs": 50, "Wants": 30, "Savings": 10}'::jsonb
    WHERE user_id = '11111111-1111-1111-1111-111111111111';
    RAISE EXCEPTION 'splits sum=90 was ACCEPTED but must be rejected';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: splits sum=90 rejected (check_violation)';
  END;
END $$;

DO $$
BEGIN
  -- out-of-range component must fail
  BEGIN
    UPDATE public.salary_configs
    SET splits = '{"Needs": 120, "Wants": -10, "Savings": -10}'::jsonb
    WHERE user_id = '11111111-1111-1111-1111-111111111111';
    RAISE EXCEPTION 'splits out-of-range was ACCEPTED but must be rejected';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: splits out-of-range rejected (check_violation)';
  END;
END $$;

-- ---------------------------------------------------------------------------
-- 6. Indexes exist
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  i text;
BEGIN
  FOREACH i IN ARRAY ARRAY[
    'idx_transactions_user_ts',
    'idx_transactions_user_status',
    'idx_strict_logs_user_ts'
  ] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_indexes WHERE indexname = i) THEN
      RAISE EXCEPTION 'missing index: %', i;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: all 3 indexes exist';
END $$;

-- ---------------------------------------------------------------------------
-- 7. Triggers / functions exist
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'touch_updated_at') THEN
    RAISE EXCEPTION 'touch_updated_at must be absent (removed in 2026-10-20 timestamp reconciliation)';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'handle_new_user') THEN
    RAISE EXCEPTION 'missing function handle_new_user';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.triggers
    WHERE trigger_name = 'on_auth_user_created'
  ) THEN
    RAISE EXCEPTION 'missing trigger on_auth_user_created';
  END IF;
  RAISE NOTICE 'PASS: functions + triggers exist';
END $$;

-- ---------------------------------------------------------------------------
-- 8. Status + amount CHECKs: invalid status fails, negative amount fails
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  BEGIN
    INSERT INTO public.transactions
      (user_id, ts, merchant, amount, category, status)
    VALUES ('11111111-1111-1111-1111-111111111111', (extract(epoch from now()) * 1000)::bigint, 'Test', 1000, 'Food', 'Bogus');
    RAISE EXCEPTION 'invalid status was ACCEPTED but must be rejected';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: invalid status rejected (check_violation)';
  END;
  BEGIN
    INSERT INTO public.transactions
      (user_id, ts, merchant, amount, category, status)
    VALUES ('11111111-1111-1111-1111-111111111111', (extract(epoch from now()) * 1000)::bigint, 'Test', -1, 'Food', 'Paid');
    RAISE EXCEPTION 'negative amount was ACCEPTED but must be rejected';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: negative amount rejected (check_violation)';
  END;
END $$;

-- ---------------------------------------------------------------------------
-- Cleanup test rows (keep schema; drop only what this file inserted)
-- ---------------------------------------------------------------------------
DELETE FROM public.salary_configs WHERE user_id = '11111111-1111-1111-1111-111111111111';
DELETE FROM public.profiles WHERE user_id = '11111111-1111-1111-1111-111111111111';
DELETE FROM auth.users WHERE id = '11111111-1111-1111-1111-111111111111';

SELECT 'VALIDATE.SQL: ALL CHECKS PASSED' AS result;

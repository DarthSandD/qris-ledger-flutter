#!/usr/bin/env bash
# QRIS Ledger — offline RLS / migration checks (tests/rls_check.sh)
#
# Runs WITHOUT a live Supabase project:
#   (a) grep: auth.uid() = user_id policies on every table
#   (b) grep: no raw/payload column defined
#   (c) grep: ENABLE ROW LEVEL SECURITY on all 4 tables
#   (d) if psql + local Postgres available: apply migration to a scratch DB
#       with a stubbed auth schema, then run tests/validate.sql
#   (e) if `supabase` CLI available: `supabase db lint`
#
# Usage: bash tests/rls_check.sh   (from supabase/ dir, or anywhere)
# Exit 0 = all runnable checks passed. Checks that cannot run are reported
# as NOT RUN with a reason — never faked.

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUPABASE_DIR="$(dirname "$SCRIPT_DIR")"
MIGRATION="$SUPABASE_DIR/migrations/001_init.sql"
VALIDATE="$SCRIPT_DIR/validate.sql"

PASS=0
FAIL=0
NOTRUN=()

ok()   { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }

echo "== QRIS Ledger rls_check.sh =="
echo "Migration: $MIGRATION"
echo ""

if [[ ! -f "$MIGRATION" ]]; then
  fail "migration file missing: $MIGRATION"
  echo "RESULT: $PASS passed, $FAIL failed"
  exit 1
fi

# --- (a) auth.uid() = user_id policies on every table ---
# Expect 20 occurrences in policy bodies: per table SELECT(1) + INSERT(1)
# + UPDATE(2) + DELETE(1) = 5. Comment lines excluded from the count.
UID_COUNT=$(grep -v '^\s*--' "$MIGRATION" | grep -o "auth.uid() = user_id" | wc -l || true)
UID_COUNT=$(echo "$UID_COUNT" | tr -d ' ')
if [[ "$UID_COUNT" -ge 20 ]]; then
  ok "(a) auth.uid() = user_id appears $UID_COUNT times in policy bodies (>=20 expected)"
else
  fail "(a) auth.uid() = user_id appears only $UID_COUNT times in policy bodies (expected >=20)"
fi
for T in profiles transactions salary_configs strict_logs; do
  # Count CREATE POLICY lines naming this table.
  POLICY_COUNT=$(grep -c "CREATE POLICY ${T}_" "$MIGRATION" || true)
  if [[ "$POLICY_COUNT" -eq 4 ]]; then
    ok "(a) table $T has 4 policies"
  else
    fail "(a) table $T has $POLICY_COUNT policies (expected 4)"
  fi
done

# --- (b) no raw/payload column defined ---
# Ignore comment lines (which legitimately say "never stored").
NONCOMMENT=$(grep -v '^\s*--' "$MIGRATION" || true)
if echo "$NONCOMMENT" | grep -qiE '^\s*(raw|payload|qr_payload|qr_raw)\s+(text|varchar|bytea|jsonb|uuid|numeric)'; then
  fail "(b) found a raw/payload column definition"
else
  ok "(b) no raw/payload column defined"
fi
if echo "$NONCOMMENT" | grep -qiE '\b(raw_qr|raw_payload|qr_raw)\b'; then
  fail "(b) found raw_qr/raw_payload identifier"
else
  ok "(b) no raw_qr/raw_payload identifier"
fi

# --- (c) ENABLE ROW LEVEL SECURITY on all 4 tables ---
for T in profiles transactions salary_configs strict_logs; do
  if grep -q "ALTER TABLE public.${T} ENABLE ROW LEVEL SECURITY" "$MIGRATION"; then
    ok "(c) RLS enabled on $T"
  else
    fail "(c) RLS NOT enabled on $T"
  fi
done

# --- (c2) no GRANT to anon (anon gets no direct table access) ---
if echo "$NONCOMMENT" | grep -qiE 'GRANT[^;]*\bTO\s+anon\b'; then
  fail "(c2) GRANT to anon found (must not exist)"
else
  ok "(c2) no GRANT to anon"
fi

# --- (d) scratch-DB run with stubbed auth schema, if psql available ---
if command -v psql >/dev/null 2>&1 && (psql -lqt 2>/dev/null | grep -q . || pg_isready >/dev/null 2>&1); then
  SCRATCH_DB="qris_ledger_validate"
  echo ""
  echo "-- (d) scratch-DB check (psql available) --"
  # Drop + recreate scratch DB. Requires a working local Postgres superuser.
  if dropdb --if-exists "$SCRATCH_DB" >/dev/null 2>&1 && createdb "$SCRATCH_DB" >/dev/null 2>&1; then
    # Stub auth schema BEFORE the migration (migration REFERENCES auth.users).
    if psql -v ON_ERROR_STOP=1 -q -d "$SCRATCH_DB" <<'SQL' >/dev/null 2>&1
CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (
  id uuid PRIMARY KEY,
  email text
);
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid $$;
SQL
    then
      echo "stub auth schema created"
    else
      fail "(d) could not create stub auth schema"
      dropdb --if-exists "$SCRATCH_DB" >/dev/null 2>&1 || true
      echo ""
      echo "RESULT: $PASS passed, $FAIL failed, NOT RUN: ${NOTRUN[*]:-none}"
      [[ "$FAIL" -eq 0 ]]
      exit $?
    fi
    # Apply migration, then validate.sql.
    if psql -v ON_ERROR_STOP=1 -q -d "$SCRATCH_DB" -f "$MIGRATION" > /tmp/qris_migration.log 2>&1; then
      ok "(d) migration applies cleanly to scratch DB"
    else
      fail "(d) migration FAILED on scratch DB (see /tmp/qris_migration.log)"
      cat /tmp/qris_migration.log
    fi
    if psql -v ON_ERROR_STOP=1 -d "$SCRATCH_DB" -f "$VALIDATE" > /tmp/qris_validate.log 2>&1; then
      ok "(d) validate.sql all checks passed"
      grep -E "PASS|ALL CHECKS" /tmp/qris_validate.log || true
    else
      fail "(d) validate.sql FAILED (see /tmp/qris_validate.log)"
      cat /tmp/qris_validate.log
    fi
    dropdb --if-exists "$SCRATCH_DB" >/dev/null 2>&1 || true
  else
    NOTRUN+=("scratch-DB (could not create scratch database — no usable local Postgres superuser)")
    echo "NOT RUN: (d) scratch-DB — could not create scratch database"
  fi
else
  NOTRUN+=("scratch-DB (psql and/or local Postgres not available)")
  echo "NOT RUN: (d) scratch-DB — psql and/or local Postgres not available"
fi

# --- (e) supabase db lint, if CLI available ---
if command -v supabase >/dev/null 2>&1; then
  echo ""
  echo "-- (e) supabase db lint --"
  if (cd "$SUPABASE_DIR" && supabase db lint --local 2>&1 | tee /tmp/qris_lint.log); then
    ok "(e) supabase db lint ran"
  else
    fail "(e) supabase db lint reported issues (see /tmp/qris_lint.log)"
  fi
else
  NOTRUN+=("supabase db lint (Supabase CLI not installed)")
  echo "NOT RUN: (e) supabase db lint — Supabase CLI not installed"
fi

echo ""
echo "RESULT: $PASS passed, $FAIL failed"
if [[ "${#NOTRUN[@]}" -gt 0 ]]; then
  echo "NOT RUN:"
  for n in "${NOTRUN[@]}"; do echo "  - $n"; done
fi
[[ "$FAIL" -eq 0 ]]

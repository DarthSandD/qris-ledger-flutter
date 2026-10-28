#!/usr/bin/env bash
# QRIS Ledger — Supabase apply pack (APPLY.sh)
#
# Applies the backend to Darren's hosted Supabase project in 3 steps:
#   1. migrations/001_init.sql   (tables, indexes, trigger, RLS policies)
#   2. Realtime                  (transactions, salary_configs, strict_logs)
#   3. tests/validate.sql        (ONLY when RUN_VALIDATE=1 — see warning below)
#
# Darren's only part: create the Supabase project (free tier, name qris-ledger)
# and hand over the Project URL + anon key by secure flow. The DB password is
# the one he set at project creation; he types it at run time, never in chat.
#
# Inputs come from the ENVIRONMENT at run time. Nothing is hardcoded, nothing
# is echoed back, and no value is written to disk by this script.
#
#   Required:
#     SUPABASE_URL          e.g. https://abcdefgh.supabase.co
#     SUPABASE_ANON_KEY     anon / public key (safe to expose; RLS is the wall)
#     SUPABASE_DB_PASSWORD  database password set at project creation
#   Optional overrides (direct DB connection defaults derive from the URL):
#     SUPABASE_DB_HOST      default db.<project-ref>.supabase.co
#                           (use the pooler host aws-0-<region>.pooler.supabase.com
#                            if the direct host does not resolve from your network)
#     SUPABASE_DB_PORT      default 5432 (pooler session mode is also 5432)
#     SUPABASE_DB_USER      default postgres
#     SUPABASE_DB_NAME      default postgres
#     RUN_VALIDATE          default 0. Set to 1 to also run tests/validate.sql.
#
# WARNING on step 3: validate.sql was written for a SCRATCH database. It
# inserts and later deletes a stub row in auth.users and exercises constraint
# violations. Against the live hosted project that stub insert can fail on
# real auth-schema constraints, and it is not needed there. The hosted proof
# is: migration applies clean, Table Editor shows the 4 tables, and the app
# sign-up + sync check in README step (e) passes. Run validate.sql locally
# via tests/rls_check.sh instead. RUN_VALIDATE=1 exists for scratch DBs only.
#
# Usage:
#   export SUPABASE_URL=... SUPABASE_ANON_KEY=... SUPABASE_DB_PASSWORD=...
#   bash supabase/APPLY.sh
#
# Requires: psql (PostgreSQL client) and curl on PATH.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MIGRATION="$SCRIPT_DIR/migrations/001_init.sql"
VALIDATE="$SCRIPT_DIR/tests/validate.sql"
RUN_VALIDATE="${RUN_VALIDATE:-0}"

fail() { echo "APPLY: FAIL: $1" >&2; exit 1; }

# --- Preflight -------------------------------------------------------------
command -v psql >/dev/null 2>&1 || fail "psql not found on PATH (install the PostgreSQL client first)"
command -v curl >/dev/null 2>&1 || fail "curl not found on PATH"
[[ -f "$MIGRATION" ]] || fail "migration missing: $MIGRATION"
[[ -n "${SUPABASE_URL:-}" ]] || fail "SUPABASE_URL is not set"
[[ -n "${SUPABASE_ANON_KEY:-}" ]] || fail "SUPABASE_ANON_KEY is not set"
[[ -n "${SUPABASE_DB_PASSWORD:-}" ]] || fail "SUPABASE_DB_PASSWORD is not set"

# Derive project ref + DB host from the Project URL (no secrets involved).
PROJECT_REF="$(printf '%s' "$SUPABASE_URL" | sed -E 's#^https?://([^.]+)\.supabase\.co.*$#\1#')"
[[ -n "$PROJECT_REF" && "$PROJECT_REF" != "$SUPABASE_URL" ]] \
  || fail "could not parse a project ref from SUPABASE_URL (expected https://<ref>.supabase.co)"

DB_HOST="${SUPABASE_DB_HOST:-db.$PROJECT_REF.supabase.co}"
DB_PORT="${SUPABASE_DB_PORT:-5432}"
DB_USER="${SUPABASE_DB_USER:-postgres}"
DB_NAME="${SUPABASE_DB_NAME:-postgres}"

# PGPASSWORD is read by psql from the environment; the password never appears
# in a command line, a file, or this script's output.
export PGPASSWORD="$SUPABASE_DB_PASSWORD"
PSQL=(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -v ON_ERROR_STOP=1)

echo "== QRIS Ledger APPLY =="
echo "Project ref: $PROJECT_REF"
echo "DB target:   $DB_USER@$DB_HOST:$DB_PORT/$DB_NAME"
echo ""

# --- Step 1: migration -----------------------------------------------------
echo "-- Step 1/3: applying migrations/001_init.sql"
"${PSQL[@]}" -f "$MIGRATION"
echo "PASS: migration applied (idempotent; safe to re-run)"
echo ""

# --- Step 2: Realtime on the 3 sync tables ---------------------------------
# Idempotent: adds each table to the supabase_realtime publication only if
# the publication exists and the table is not already a member.
# profiles is deliberately excluded (README: profiles does not need Realtime).
echo "-- Step 2/3: enabling Realtime (transactions, salary_configs, strict_logs)"
"${PSQL[@]}" <<'SQL'
DO $$
DECLARE
  t text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    RAISE NOTICE 'supabase_realtime publication not found; skipping (enable Realtime in Dashboard > Database > Replication)';
    RETURN;
  END IF;
  FOREACH t IN ARRAY ARRAY['transactions', 'salary_configs', 'strict_logs'] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = t
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
      RAISE NOTICE 'Realtime enabled for public.%', t;
    ELSE
      RAISE NOTICE 'Realtime already enabled for public.%', t;
    END IF;
  END LOOP;
END $$;
SQL
echo "PASS: Realtime step complete"
echo ""

# --- Step 3: validate.sql (scratch DBs only) -------------------------------
echo "-- Step 3/3: tests/validate.sql"
if [[ "$RUN_VALIDATE" == "1" ]]; then
  [[ -f "$VALIDATE" ]] || fail "validate file missing: $VALIDATE"
  echo "RUN_VALIDATE=1: running validate.sql (designed for a scratch DB; see header warning)"
  "${PSQL[@]}" -f "$VALIDATE"
  echo "PASS: validate.sql completed"
else
  echo "SKIPPED by default: validate.sql targets a scratch DB (it stubs auth.users)."
  echo "Run it locally via tests/rls_check.sh, or re-run this script with RUN_VALIDATE=1"
  echo "against a scratch database only. Hosted proof = migration clean + README step (e)."
fi
echo ""

# --- Sanity: REST endpoint answers with the anon key ------------------------
# Proves the Project URL + anon key pair is live. Prints only the HTTP code.
echo "-- Sanity: REST endpoint check (GET $SUPABASE_URL/rest/v1/)"
HTTP_CODE="$(curl -s -o /dev/null -w '%{http_code}' \
  -H "apikey: $SUPABASE_ANON_KEY" \
  -H "Authorization: Bearer $SUPABASE_ANON_KEY" \
  "$SUPABASE_URL/rest/v1/" || true)"
echo "REST HTTP status: $HTTP_CODE (expect 200)"
[[ "$HTTP_CODE" == "200" ]] || fail "REST endpoint did not return 200; check SUPABASE_URL and SUPABASE_ANON_KEY"

unset PGPASSWORD
echo ""
echo "APPLY: DONE. Next: README step (e) in the app: sign up, salary setup, one test transaction."

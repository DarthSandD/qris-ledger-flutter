# QRIS Ledger — Supabase Backend

Postgres + Auth + RLS backend for the QRIS Ledger Flutter app. No raw QRIS
payloads are ever stored or sent to this backend — only parsed, user-visible
fields (merchant, city, nmid, mcc, amount, category, wallet, note).

**No live Supabase project was created by the agent.** Darren creates the
project himself following the steps below. No credentials are in this repo.

## Darren's setup steps

### (a) Create the project

1. Go to [supabase.com](https://supabase.com) → **New Project**.
2. Pick the **free tier**. Name it `qris-ledger` (or any name you like).
3. Set a strong database password (store it in your password manager — do not
   paste it in chat).
4. Wait for the project to finish provisioning.

### (b) Run the migration

1. In the Supabase Dashboard, open **SQL Editor** → **New query**.
2. Paste the entire contents of `migrations/001_init.sql`.
3. Click **Run**. It should complete with no errors (safe to re-run).
4. Verify in **Table Editor**: the tables `profiles`, `transactions`,
   `salary_configs`, `strict_logs` exist.
5. Verify RLS: open each table → the RLS indicator / policies list should show
   4 policies per table (`*_select_own`, `*_insert_own`, `*_update_own`,
   `*_delete_own`). Alternatively run in SQL Editor:
   `SELECT tablename, rowsecurity FROM pg_tables WHERE schemaname = 'public';`
   — `rowsecurity` must be `true` for all four tables.

### (c) Copy URL + anon key (secure flow only)

1. Dashboard → **Project Settings** → **API**.
2. Copy **Project URL** and the **anon / public key**.
3. Never paste them in chat, never commit them. Pass them to the Flutter run
   via `--dart-define` (next step) or store them in a local `.env` that is
   gitignored (see `.env.example`).

### (d) Run the Flutter app with the keys

```sh
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY_HERE
```

Replace the placeholders with the values from step (c).

### (e) Sign up + verify sync

1. In the app, **sign up** (email auth). A `profiles` row is auto-created by
   the `on_auth_user_created` trigger.
2. Complete **salary setup** (salary, payday, Needs/Wants/Savings splits —
   splits must sum to 100).
3. The sync indicator should show **Synced**. Add one test transaction and
   confirm it appears in Table Editor → `transactions` under your user id.

## RLS summary

| Table | RLS | Policies |
|---|---|---|
| `profiles` | ON | SELECT / INSERT / UPDATE / DELETE, `auth.uid() = user_id` |
| `transactions` | ON | SELECT / INSERT / UPDATE / DELETE, `auth.uid() = user_id` |
| `salary_configs` | ON | SELECT / INSERT / UPDATE / DELETE, `auth.uid() = user_id` |
| `strict_logs` | ON | SELECT / INSERT / UPDATE / DELETE, `auth.uid() = user_id` |

Every policy scopes rows to the signed-in user: a user can only read or write
rows whose `user_id` equals their own `auth.uid()`. There is **no anon access**
to tables — no `GRANT … TO anon` in the migration. An unauthenticated request
sees nothing.

## Security notes

- **Anon key is public by design.** It identifies the project; it grants no
  data by itself. RLS is the security boundary.
- **Service-role key is NEVER used in the app.** It bypasses RLS by design.
  Keep it in the Dashboard only; never embed it in Flutter code, never commit
  it, never paste it in chat.
- **Raw QRIS never stored / sent.** The `transactions` table has no
  raw/payload/qr column at all. The app parses the QR code on-device and sends
  only the parsed fields listed above.
- **Splits must sum to 100.** `salary_configs` has a DB `CHECK` enforcing
  `Needs + Wants + Savings = 100`, each 0–100. The app must enforce the same
  before sending; the DB check is the backstop.
- **Cascades:** deleting an `auth.users` account deletes that user's rows in
  all four tables (`ON DELETE CASCADE`).

## Realtime

If live cross-device sync is wanted, enable Realtime for the three sync tables:

Dashboard → **Database** → **Replication** → enable replication for
`transactions`, `salary_configs`, `strict_logs`
(`profiles` does not need Realtime).

If Realtime is already on by default for these tables, no action is needed.

## Local dev (optional)

Local dev is optional — the hosted Dashboard path above is the real setup.
If you ever want a local stack:

```sh
supabase start   # API :54321, DB :54322, Studio :54323 (see config.toml)
supabase db push # apply migrations/ to the local DB
supabase stop
```

Requires the Supabase CLI + Docker. Do not use local-dev keys in the real app.

## If a policy blocks a query

1. Confirm the app is signed in: the failing request must carry a valid user
   session (not anon-only).
2. Confirm `auth.uid()` equals the row's `user_id`: in SQL Editor, check
   `SELECT auth.uid();` while signed in as that user, and compare with the
   row's `user_id` in Table Editor.
3. Confirm the row was written with the same `user_id` — writes with a
   mismatched or null `user_id` are rejected by the `WITH CHECK` policy.
4. Re-run `migrations/001_init.sql` — it is idempotent and restores any
   missing/drifted policy.
5. If the block persists, capture the exact Supabase error (message + code)
   and the query — do not paste keys alongside it.

## Files

- `migrations/001_init.sql` — tables, indexes, triggers, RLS policies.
- `config.toml` — minimal local-dev ports (optional).
- `.env.example` — placeholders only (never real values).
- `.gitignore` — ignores `.env` and CLI local state.
- `tests/validate.sql` — DB verification queries (run after migration on a
  scratch DB; see `tests/rls_check.sh`).
- `tests/rls_check.sh` — offline grep checks + optional scratch-DB + lint.

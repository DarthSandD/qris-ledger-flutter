# QRIS Ledger

Local-first personal finance ledger for QRIS payments in Indonesia.

Scan a QRIS code once, parse it offline (EMVCo TLV + CRC16 CCITT-FALSE),
confirm, hand off to your own e-wallet / bank app, record locally
(Pending, then Paid / Cancelled) with ledger, insights, salary split,
limits, and Strict Mode.

Capture modes (v2.4.0), chosen at first setup: Scan Dulu (default,
scan in Saku, pocket check before paying, handoff, one-tap
"Sudah bayar?" confirmation on return, 10-minute fallback reminder,
24-hour pending expiry) or Otomatis (opt-in: reads payment-success
notifications only from apps the user selected, parses on-device,
raw notification text never stored; dedup confirms a matching
pending record instead of double-counting). Daily pocket-cap
heads-ups at 80%/100%, 21:00 evening recap, weekly pattern note in
Insights. Never screen recording, never SMS reading.

**What it is NOT:** not a bank, not a payment processor. No money moves here.
No bank login, no auto-pay, no auto-debit, no credentials. No QRIS payload
ever leaves the device — never persisted, never synced, never exported.

## Structure

- `app/` — Flutter app (Flutter 3.47.7, Dart, Material 3). `mobile_scanner`
  for camera QR, Hive for offline storage, `fl_chart` for insights,
  Supabase Auth + sync (optional, local-only when unconfigured).
- `supabase/` — Supabase backend: `migrations/001_init.sql` (4 tables,
  Row Level Security per user, no raw QRIS column), setup guide in
  `supabase/README.md`.
- `.github/workflows/build-apk.yml` — CI: analyze + test + `flutter build apk --release`.

## Run locally

```sh
cd app
flutter pub get
flutter run
```

## Build a release APK (CI, official toolchain)

Push to `main` — GitHub Actions runs `flutter analyze`, `flutter test`,
then `flutter build apk --release` and uploads the APK as the
`qris-ledger-apk` artifact (14-day retention).

The CI APK is **debug-signed** (release build type, debug signing config)
for sideloading — it is not a Play Store release. Uninstall any older
`com.darren.qrisledger` build signed with a different key first.

## Supabase (optional, for multi-device sync)

The app works fully offline without Supabase. To enable sync:

1. Create a free project at supabase.com.
2. SQL Editor → paste `supabase/migrations/001_init.sql` → Run.
3. Project Settings → API → copy URL + anon key **via a secure flow**
   (never in chat, never committed).
4. Rebuild with `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`

The anon key is public by design; Row Level Security is the security —
each user sees only rows where `auth.uid() = user_id`. The service-role
key must never go in the app. See `supabase/README.md`.

## Security

- No secrets in this repo: no `.env`, no keystore, no APK, no keys.
- `.gitignore` covers all of them. CI needs no secrets.
- Strict Mode reads only the foreground **package name** via
  `UsageStatsManager` — never app content, keystrokes, screenshots, or
  notification content. No `AccessibilityService` anywhere.

# Saku

QRIS expense ledger by Darren Labs.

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

## Run locally

```sh
cd app
flutter pub get
flutter run
```

## Android build

Saku is currently distributed as an Android APK by Darren Labs for sideloading. It is not a Play Store release. Uninstall any older `com.darren.qrisledger` build signed with a different key first.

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
- `.gitignore` covers local secret and signing files.
- Strict Mode reads only the foreground **package name** via
  `UsageStatsManager` — never app content, keystrokes, screenshots, or
  notification content. No `AccessibilityService` anywhere.

## Support

Saku is maintained by Darren Labs. Use [GitHub Issues](https://github.com/DarthSandD/qris-ledger-flutter/issues) for bugs and feature requests. For Darren Labs projects and contact routes, see [darrenlabs.pages.dev](https://darrenlabs.pages.dev/).

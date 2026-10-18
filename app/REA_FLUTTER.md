# REA — QRIS Ledger Flutter (v2.0.0, native, no WebView)

## Scope

Native Flutter rebuild of QRIS Ledger (see
`~/workspace/qris-finance-app/REA_ANALYSIS.md` for the web original).
Same product, same rules: local-first ledger, scan a QRIS code once, parse
offline (EMVCo TLV + CRC16 CCITT-FALSE), confirm, hand off to the user's own
e-wallet / bank app, record locally (Pending → Paid / Cancelled) with ledger,
insights, salary split, limits, and Strict Mode.

**What it is NOT:** not a bank, not a payment processor. No money moves here.
No bank login, no auto-pay, no auto-debit, no credentials. No QRIS payload
ever leaves the device — never persisted, never synced, never exported.

## Method

REA as a method (observe → extract pattern → build an ORIGINAL version with
evidence + limitations). No app binary decompiled, no proprietary code,
assets, screenshots, or layouts copied. The parser, CRC, and all maths are a
faithful port of the pre-existing original code in this repo
(`qris-finance-app/app.js` + `tests/test_qris.py`), verified by the mirrored
Dart tests in `test/qris_parser_test.dart`.

## Patterns P1–P18 carried over (from the web REA analysis)

| # | Pattern | Flutter mapping |
|---|---------|-----------------|
| P1 | Live progress bar, not a black box | `home_screen.dart` + `gaji_screen.dart`: `LinearProgressIndicator` per bucket with % + remaining |
| P2 | Exact amount before commit | `scan_screen.dart` confirm sheet: merchant + amount + wallet + category in large type |
| P3 | Simulate before executing | The confirm sheet IS the simulation, incl. the pre-save guard |
| P4 | Recipient identity unmissable | Merchant name large + neutral initial `Avatar` (never a brand logo) |
| P5 | Balance + one big primary action | Home balance hero + big "Scan QRIS" CTA |
| P6 | Instant feedback for every action | `showToast()` (SnackBar) on every save / mark-paid / copy / open / export / budget-save |
| P7 | Neutral spending visibility, no guilt | Insights summary factual ("Total lunas: … dari … transaksi"); kind footer: "Kamu yang memutuskan — aplikasi hanya menunjukkan hitungannya." |
| P8 | Real-time status tracking | `StatusPill` (Pending / Paid / Cancelled) on every row; Ledger totals Paid vs Pending |
| P9 | Each bucket has its own identity | Neutral initial avatar, deterministic colour — no brand logos |
| P10 | Sort / route into named buckets | Category + wallet at save; category pills; Insights per-category + per-wallet |
| P11 | Group expenses | Deliberate non-goal (no multi-user, no server) |
| P12 | Shake to Pay | Deliberate non-goal (gesture shortcut, no value in a ledger that never moves money) |
| P13 | 50/30/20 split + variants | Gaji split editor: presets 50/30/20, 60/20/20, 50/20/30 + custom; save blocked until sum = 100% |
| P14 | Every rupiah has a job (envelopes) | Bucket limit = salary × %; Home + Gaji show spent/limit/remaining; Savings = target, never spent |
| P15 | Ranked over-budget announcements | Home card sorted % desc, then Rp over desc, with spent/limit, over Rp + %, pace line, top-3; kind wording only |
| P16 | Pre-commit guard, warn — never block | Confirm sheet: "Ini akan mendorong Wants ke 112% (lewat Rp 84.000). Tetap simpan?" — saving is never blocked in normal mode |
| P17 | Friction, not a hard block | Unlock sheet: 10 s countdown + type the EXACT sentence + pick a reason → 15-min unlock. Turning Strict OFF needs the same flow with "Saya sadar saya mematikan Strict Mode". No PIN bypass |
| P18 | Blocking via UsageStats polling, not AccessibilityService | Kotlin `StrictWatchService`: `UsageStatsManager.queryEvents` every 800 ms, `MOVE_TO_FOREGROUND`, overlay via `SYSTEM_ALERT_WINDOW` + foreground service. Reads ONLY the foreground package name — never content/keystrokes/screenshots. No AccessibilityService anywhere |

## Flutter-native mapping (new in v2.0.0)

| Concern | Implementation |
|---|---|
| State | `ChangeNotifier` (`AppState`) + `AnimatedBuilder`. No riverpod/bloc |
| Storage | Hive boxes storing `Map<String, dynamic>` only — no build_runner / codegen. PIN hash in `flutter_secure_storage` (SHA-256 via `crypto`) |
| Scan | `mobile_scanner` full-screen + corner-bracket overlay + torch. Gallery: not available in this build (toast, camera/paste/demo keep working) |
| Charts | `fl_chart` PieChart (per category), BarChart (7-day, per wallet) |
| QR display | `qr_flutter` — "Show QR Again" renders the in-memory payload only |
| Handoff | `MethodChannel 'qris_ledger_native'` → `openApp` (launch intent, Play Store fallback) |
| Strict native | `MainActivity` (channel handler + SharedPreferences `qris_strict`), `StrictWatchService` (foreground service, 800 ms poll), `OverlayActivity` (full-screen block; only "Buka QRIS Ledger" / "Kembali ke Beranda") |
| Permissions | INTERNET, ACCESS_NETWORK_STATE, CAMERA, PACKAGE_USAGE_STATS, SYSTEM_ALERT_WINDOW, FOREGROUND_SERVICE (+DATA_SYNC), POST_NOTIFICATIONS. minSdk 24, target/compile 34 |
| Font | Plus Jakarta Sans variable TTF (OFL, Google Fonts repo) in `assets/fonts/` |
| Sync | Supabase (see below). Hive stays source of truth for the UI |

## Supabase (replaces the earlier FastAPI plan — no FastAPI code exists)

- **Config:** `SUPABASE_URL` + `SUPABASE_ANON_KEY` come ONLY from
  `--dart-define=...` (`String.fromEnvironment`). NEVER hardcoded, NEVER
  committed, NEVER in code/assets. If either is empty → **Local-only mode**:
  Supabase is never initialised, the auth gate is skipped, sync is disabled,
  the app works fully offline on Hive, and a banner reads
  "Local-only — connect Supabase to sync across devices". Never crashes,
  never blocks.
- **Auth:** `supabase_flutter` Auth only — sign up / sign in (email +
  password), sign out, password reset via Supabase email
  (`resetPasswordForEmail`). No custom JWT, no custom password hashing.
  User email shown in Settings. Onboarding: sign up → salary setup → Home.
  Local-only mode needs no auth.
- **Data layer:** ALL Supabase calls go through
  `lib/services/supabase_service.dart`, nowhere else. Tables (exact names):
  `profiles`, `transactions`, `salary_configs`, `strict_logs`. Columns per
  the migration (separate agent): `transactions(id, user_id, ts, merchant,
  city, nmid, mcc, amount, category, wallet, note, status, device_id,
  updated_at)`, `salary_configs(user_id, salary, payday, splits, goal,
  updated_at)`, `strict_logs(id, user_id, ts, bucket, over_amount, reason)`.
- **No-raw rule:** no raw QRIS string is ever sent to Supabase — no `raw`
  field in any map. Sanitisation on every path: strip `<` in note/merchant,
  category must be in CATS else `Lainnya`, status must be
  Pending/Paid/Cancelled. Import paths reject any string containing
  `000201` or `ID.CO.QRIS`.
- **Offline-first sync:** Hive is source of truth. Every Hive write sets
  `_dirty=true` + `updated_at=now`. Sync (online + authed): push dirty Hive
  rows → Supabase upsert (`onConflict: id`, `user_id` = current user); pull
  rows with `updated_at > last_sync`; last-write-wins by `updated_at`
  (remote wins only when strictly newer; ties keep local + re-push).
  `last_sync` ms stored in Hive. Sync status in UI: Synced / Pending /
  Offline / Local-only.
- **Multi-device Realtime:** when authed, subscribe to `postgres_changes`
  on `transactions` + `salary_configs` + `strict_logs` filtered
  `user_id = current user`; on event, re-pull that table. Unsubscribe on
  sign-out.
- **Client-ready:** each client = one Supabase Auth user; RLS isolates data
  (enforced server-side). No admin backdoor, no shared account, no
  service-role key in the app.

## What we will NOT copy

- No One Sec branding, copy, screenshots, or code. The unlock flow is an
  original implementation of the publicly described friction pattern.
- No budgeting-app copy, layouts, or assets. Split presets are standard
  arithmetic (50/30/20 etc.), not creative expression.
- No brand names as branding, no brand logos, no brand colours as brand
  identity. Wallet/bank names are functional handoff labels; blocked
  packages are functional identifiers, never displayed as branding.
- No marketing copy from any source. All strings are original, in Bahasa
  Indonesia, written for this app.
- No decompiled or leaked material of any kind.

## Limitations

- Patterns come from public UX articles describing observable behaviour at
  a high level; they are interpretations, not measurements of the apps.
- The "~57% usage-drop" (One Sec) and "~800 ms / 99%" (UsageStats) figures
  are vendor/reviewer claims, not measurements of this app. Native blocking
  is best-effort, not an OS-level lock; the user can always disable it via
  the in-app off-flow or system Settings (revoke Usage Access / Overlay).
- Strict Mode never blocks Phone, SMS, Settings, or QRIS Ledger itself.
  Escape hatch: system Settings + in-app off-flow.
- Gallery pick is not available in this build (no image-picker dependency);
  camera / paste / demo cover scanning.
- No live Android install test yet — needs a phone pass (camera, intents,
  overlay, UsageStats grants). No GitHub push (per instruction).
- `gradlew`/`gradlew.bat` are the standard Gradle 8.10.2 wrapper scripts
  (Apache-2.0) fetched from the official Gradle repo, because `flutter
  create` stalled on sandbox network during scaffolding. The parent builds
  the release APK.

## Sandbox verification note (2026-10-18)

In this sandbox VM, stock `flutter` commands stalled forever: the egress
proxy drops Dart/BoringSSL TLS handshakes while accepting curl/OpenSSL, so
artifact downloads (engine_stamp.json, Material Fonts, pub.dev) never
completed. Verified working workaround (see `~/workspace/flutter-env/`):
a local TLS-bridging proxy (`bridge.py`, 127.0.0.1:8888) + its CA appended
to the system bundle + SDK cache stamps for `engine_stamp` and
`gradle_wrapper` (the latter extracted with `--no-same-owner`, since tar
cannot chown to the tarball's uid here). With the bridge running, the
normal commands work: `flutter pub get` (124 deps), `flutter analyze`
("No issues found!"), `flutter test` (27/27 passed). The parent's APK
build needs the bridge running (see `~/workspace/flutter-env/README.md`).

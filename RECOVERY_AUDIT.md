# Saku blended fix pass — RECOVERY AUDIT (2026-10-20, post daemon restart)

Scope: working tree of `qris-ledger-flutter` after three parallel workers
(layout / wording / handoff) died in a daemon restart. Local edits only.
No Flutter SDK in this VM, so verification here is static (full diff read,
brace/paren balance per file, cross-reference greps). CI is the compiler
gate. The `supabase/` diffs are a separate, already-verified schema
reconciliation and were NOT touched by this audit.

## Per-file classification

| File | Class | Notes |
|---|---|---|
| app/android/app/src/main/AndroidManifest.xml | handoff | `<queries>` added, 10 packages |
| app/android/.../MainActivity.kt | handoff | openApp store-fallback removed; isAppInstalled + openStoreListing added |
| app/lib/handoff_launch.dart (new) | handoff | pure decision function + enum |
| app/lib/native.dart | handoff | isAppInstalled (bool?) + openStoreListing bridge methods |
| app/lib/screens/handoff_sheet.dart | handoff + wording | decide-then-launch flow; toast copy humanized; +1 audit fix (below) |
| app/test/handoff_launch_test.dart (new) | handoff test | 4 pure decision tests + 2 widget routing tests |
| app/lib/brand.dart | wording | brand + Kenapa Aman copy humanized |
| app/lib/coach.dart | wording | coach contents humanized |
| app/lib/main.dart | wording | 1 string (local-mode banner) |
| app/lib/theme.dart | wording | kindToneFooter only |
| app/lib/screens/auth_gate.dart | wording | 4 strings |
| app/lib/screens/gaji_screen.dart | wording | bucket meaning, headers, ranked lines |
| app/lib/screens/home_screen.dart | wording | + layout fixes added by this audit (below) |
| app/lib/screens/insights_screen.dart | wording | 1 string (subtitle) |
| app/lib/screens/ledger_screen.dart | wording | + layout fix added by this audit (below) |
| app/lib/screens/onboarding_screen.dart | wording | intro pages + toasts |
| app/lib/screens/scan_screen.dart | wording | CRC toast, guard dialog, helper texts |
| app/lib/screens/settings_screen.dart | wording | sync line, strict explainer, privacy bullets |
| app/lib/screens/unlock_sheet.dart | wording | instruction line only; the awareness sentence itself untouched |
| app/test/onboarding_test.dart | wording (test sync) | intro titles updated to match new copy |
| app/test/layout_overflow_test.dart (new) | layout test | written by this audit (see Layout) |
| supabase/migrations/001_init.sql, supabase/tests/validate.sql | other (out of scope) | pre-verified schema reconciliation; untouched here |

No file contains changes from two workers that conflict. No duplicated
definitions (`isAppInstalled` / `openStoreListing` exist exactly once in
Dart and once in Kotlin). No TODO/FIXME debris in the new code.

## Handoff verification (end to end)

- Manifest `<queries>` lists exactly the 10 non-empty packages from the
  Dart wallets list in `lib/qris_parser.dart` (GoPay com.gojek.app, OVO
  ovo.id, DANA id.dana, ShopeePay com.shopee.id, BCA com.bca, BRImo
  com.bri.brimo, Mandiri com.bankmandiri.mandiri, Jago com.bankjago,
  SeaBank com.seabank, LinkAja com.telkom.linkaja). "Custom / Lainnya"
  has an empty package and exits earlier with the manual message, and
  `decideHandoffLaunch` returns manualOnly for it. Full coverage.
- MainActivity: `openApp` now returns true ONLY when the app's own
  launch intent started (the old market:// fallback that caused
  "always lands on Play Store" is gone). `openStoreListing` (market,
  then web) is a separate method, called only from the Dart decision
  paths. `isAppInstalled` uses getPackageInfo, reliable on Android 11+
  given the `<queries>` declarations.
- Dart bridge mirrors the native side 1:1; `isAppInstalled` returns
  null on channel failure so "unknown" never reads as "absent".
- Sheet flow unchanged in structure: tap wallet → explicit confirmation
  dialog ("Kirim ke [Dompet]?", [Batal] / [Buka Wallet]) → Strict Mode
  gate → only then any launch call. No auto-launch anywhere; Strict
  Mode gate logic untouched (only its toast wording changed).
- `handoff_launch_test.dart` genuinely tests the decision logic: 4 pure
  tests cover installed / known-absent / unknown / empty-package, and
  2 widget tests drive the REAL sheet against a mocked native channel
  (same harness as `handoff_confirm_test.dart`) asserting installed →
  openApp called + store never called; absent → store called + app
  never called + the "belum terpasang" toast text.

## Wording verification

Mechanical checks:
- Strict Mode awareness sentence: single definition in
  `lib/qris_parser.dart` (`Saya sadar $bucket sudah lewat
  ${formatIdr(overAmount)} dan saya tetap memilih lanjut` plus
  `strictOffSentence`). qris_parser.dart was NOT edited; the sentence
  is byte-identical at every use, and `test/qris_parser_test.dart`
  pins both strings. Only descriptive mentions ("kalimat kesadaran")
  around it were reworded.
- Placeholders: every interpolated variable in changed strings is
  preserved ($label, $bucket, ${newPct.round()}, ${formatIdr(over)},
  ${ranked[i].pct.round()} appear in matched -/+ pairs).
- No other test pins a reworded string: `saku_copy_test.dart` checks
  tab labels only (unchanged); `onboarding_test.dart` was updated in
  the same pass for the two renamed intro pages.
- No string found half-rewritten (all hunks read individually).

Before → after samples (natural Bahasa Indonesia, facts preserved):
1. brand: "Saku membantumu tahu ke mana gajimu pergi — sebelum habis."
   → "Saku bantu kamu lihat ke mana gajimu pergi, sebelum habis."
2. brand (Kenapa Aman): "Scan = periksa + catat, bukan bayar"
   → "Scan itu buat cek dan catat, bukan buat bayar"
3. coach (scan): "Periksa + Catat — kenali pengeluaranmu sebelum
   membayar." → "Cek dulu pengeluaranmu sebelum bayar, lalu catat."
4. onboarding: "Catat otomatis" / "Tercatat ke buku kasmu otomatis —
   tanpa tulis manual." → "Langsung tercatat" / "Langsung masuk ke
   catatanmu, tanpa kamu catat sendiri."
5. scan (CRC): "CRC TIDAK VALID — jangan bayar dari QR ini"
   → "Kode QR ini tidak valid. Jangan bayar pakai QR ini."
6. settings (sync): "Hanya lokal — hubungkan Supabase untuk sinkron
   antar perangkat" → "Baru tersimpan di HP ini. Hubungkan Supabase
   biar bisa sinkron ke perangkat lain."
7. theme (kind footer): "Kamu yang memutuskan — aplikasi hanya
   menunjukkan hitungannya." → "Keputusan tetap milikmu. Saku hanya
   menunjukkan angkanya."

Process note: brand.dart's header previously said "Exact strings — do
not reword." The wording worker rewrote both the strings AND that
comment ("Plain, human wording (humanized 2026-10-20 per CEO)"). The
change matches the CEO's explicit human-wording order, but the
guardrail comment was silently rewritten rather than flagged.

## Layout

FINDING: the layout worker's edits are entirely absent from the tree.
A token sweep of every added line in the diff (Expanded, Flexible,
ellipsis, Wrap, SingleChildScrollView, maxLines, FittedBox, structural
Row/Column changes) returned ZERO hits outside the handoff/wording
changes. Every screen diff was strings only. The planned small-screen
overflow widget test was also missing.

Static overflow analysis at 360px wide, textScaler 2.0 (type scale
from theme.dart: heroLabel 13, heroAmount 38, sectionTitle 17, pills
11) identified four concrete RenderFlex overflow sites, fixed by this
audit with minimal, compile-safe changes:

1. home_screen.dart, hero label row: label Text + Spacer + icon
   (~342px needed vs ~280px available). Label now in Expanded,
   Spacer removed.
2. home_screen.dart, "Hari ini" header row: title + "Lihat semua →"
   (~334px vs 320px). Title now in Expanded, Spacer removed.
3. home_screen.dart, today-row pills: CategoryPill + StatusPill in a
   Row inside a narrow Expanded column (~343px vs ~93-160px). Row
   changed to Wrap (spacing 6, runSpacing 4).
4. ledger_screen.dart, transaction subtitle: same pill pair in a
   ListTile subtitle Row. Row changed to Wrap identically.

Gaji & Kantong needed no fix: headers already use Expanded, preset
pills already sit in a Wrap, bucket rows already use Expanded, and
the screen scrolls. Ledger header and total chips were checked and
are safe (Expanded title; chip values are wrapping Texts).

New test written: `app/test/layout_overflow_test.dart` — pumps Home,
Riwayat and Gaji at 360x640 with TextScaler 2.0 against seeded state
(salary + one long-merchant, long-category transaction dated today),
mirrors the repo's established harness (channel mocks, init in setUp,
bounded 200ms pumps, coach flags pre-seen via the Hive mirror, drain
pumps so the 1s CoachTrigger timer fires as a no-op), and asserts
takeException() == null per screen.

## Issues found and fixed by this audit (6)

1. Layout pass missing entirely → 4 targeted overflow fixes above.
2. Missing overflow test → written (above).
3. Stale doc comment, onboarding_screen.dart header: still listed
   old intro titles → updated to "Langsung tercatat" / "Jaga gajimu".
4. Stale doc comment, coach.dart: still quoted old tooltip
   "Pelajari fitur ini" → updated to "Cara pakai fitur ini".
5. Stale doc comment, test/onboarding_test.dart header: same old
   titles → updated.
6. handoff_sheet.dart fallback toast: when openApp failed after an
   "installed/unknown" decision, the store fallback announced
   "$label belum terpasang" (claims not installed — possibly false).
   Now neutral: "Membuka halaman Play Store $label."

## Found but NOT fixable statically

- Nothing here was compiled or run: no Flutter SDK in the VM. Kotlin
  changes, the new Dart file, and both new/updated tests are
  unverified by any compiler. Brace/paren/bracket balance passes on
  all 21 edited/new Dart+Kotlin files, and every hunk was eyeballed,
  but that is not a type check.
- Layout proof is analytical (font metrics estimated from the theme
  type scale), not rendered. The new overflow test is the real proof
  and has never run.
- Residual test risk (low): if a coach sheet still manages to open in
  the drain phase of layout_overflow_test (e.g. Hive 'meta' box name
  differs at runtime), the test could end with a sheet mid-animation.
  Mitigated by pre-seen flags + bounded pumps, flagged for CI triage.
- Manifest `<queries>` behavior is device-level; no unit test can
  prove an installed wallet opens on a real phone.

## CI-readiness verdict

CI-READY (with the layout caveat owned below). The blended tree is
coherent: handoff fix is complete end to end, wording is consistent
and placeholder-safe, the Strict sentence is untouched, and the
previously-missing layout work now exists as 4 minimal fixes plus a
regression test.

CI must prove:
1. `flutter analyze` clean (esp. handoff_launch.dart, new tests,
   edited Kotlin cannot be checked by analyze — needs the APK build).
2. Full test suite green, including handoff_launch_test (6 tests),
   layout_overflow_test (3 tests), and the updated onboarding_test.
3. APK builds (validates MainActivity.kt + AndroidManifest together).
4. Emulator smoke: app boots, handoff sheet opens.
Still on the CEO/device side afterwards: on a real phone, handoff to
an installed wallet (e.g. GoPay) must open the app itself, and only a
genuinely absent wallet may land on the Play Store.

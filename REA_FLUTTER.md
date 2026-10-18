# REA — QRIS Ledger Flutter (v2.0.1 UI redesign)

Reverse-Engineer-Anything note: observable patterns from references, then an
ORIGINAL implementation. No brand, logo, marketing copy, assets, or
proprietary code was copied from any reference.

## References (patterns only)
- Revolut (wavespace.agency / gummble.com): lots of white space, heavy icons,
  bold CTAs with clear hierarchy, card-based navigation + spending analytics.
- Monzo: human tone, playful microcopy, ONE distinctive color, ring charts,
  real-time feel.
- Stripe / Brex (ffnext.io): ultra-clean hierarchy, playful microinteractions,
  bold typography, confident dark + single accent palette.
- Liquid Glass / Glassmorphism (Apple Liquid Glass + Telegram fluid;
  congfandi.com, dev.to frosted-ui-kit, pub.dev/liquidum): translucent blurred
  cards, rim highlight, floating capsule bottom nav with sliding bubble +
  springy pop, glass sheets/dialogs, BackdropFilter blur.
- Premium themes (Codecanyon multi-theme bundle): Midnight Neon (vibrant
  glows on deep indigo), Luxury Gold (charcoal + gold).

## Design direction (v2.0.1) — "Midnight Ledger"
Deep ink navy hero + light paper content. ONE hero gradient (navy → violet,
hero card ONLY). QRIS red as the single action accent (Scan CTA + over-budget).
Teal = Paid/positive, amber = warning. Plus Jakarta Sans, ExtraBold (w800)
big numbers, tight letter-spacing (-0.5) on hero. Glass capsule nav + glass
sheets with rim highlight. Soft layered shadows, no flat grey borders.
Motion: springy Scan FAB scale, animated hero amount, staggered list entrance.

## Before → after tokens
| Token | v2.0.0 (before) | v2.0.1 (after) |
|---|---|---|
| Hero | flat ink card, "No gradients" rule | ONE gradient navy→violet + glass orbs + glass eye-toggle |
| Action accent | red flat buttons | red Scan CTA 56dp + FAB shadow + spring press scale |
| Nav | standard Material NavigationBar | floating glass capsule, BackdropFilter blur, sliding pill, center Scan FAB |
| Cards | flat Card + grey border | LedgerCard 20px + soft layered shadow + soft border; GlassCard for sheets |
| Sheets | opaque Material bottom sheet | glass sheets (96% white, rim highlight, grab handle, 28px top radius) |
| Type | default weights | w800 hero/section numbers, -0.5 hero letter-spacing |
| Category color | flat avatar palette | 8 saturated category colors, consistent donut + pills + icons |
| Insights | flat pie, square legend, square bars | donut with center total, round legend dots, rounded-top violet bars |
| Gaji | ActionChip presets, LinearProgressIndicator | ink preset pills, GradientBar (single hue per bucket) |
| Empty states | plain text | CustomPainter illustration (scan brackets + ledger card) + CTA |
| Motion | none | StaggerIn fade/slide, AnimatedAmount, spring FAB |

## Rules kept
- ALL logic unchanged: parser, models, store APIs, salary, strict, Supabase
  service, Hive, PIN, handoff. No new permissions. No webfonts (bundled font).
- NO hardcoded colors outside `theme.dart` (verified by grep).
- Hero contrast: white on lightest gradient stop #7C3AED ≈ 5.7:1 ≥ 4.5:1
  (computed from sRGB relative luminance; not a device measurement).
- Kind tone, never shaming; over-budget footer is factual.

## Build (v2.0.1+2)
- `flutter analyze`: no issues. `flutter test`: 27/27 pass.
- APK assembled via manual path (Gradle dead in sandbox): frontend_server
  kernel snapshot (`--target flutter --aot --tfa -Ddart.vm.product=true`) →
  gen_snapshot (android-arm64) → aapt2 link → kotlinc + R8 → manual 16KB
  alignment → apksigner. Note: `flutter build bundle` in Flutter 3.47 emits
  assets only (no kernel snapshot), so the kernel step uses frontend_server
  directly — see `~/workspace/_build/qris-v2/` (stage_aapt version 2.0.1+2).
- Output: `QRIS-Ledger-v2.0.1-release.apk`, 39,087,841 bytes,
  md5 `b51ce6c9984223205fb9dbeb4038e6f0`, package `com.darren.qrisledger`,
  versionCode 2, versionName 2.0.1, apksigner v2+v3 true, 1 signer,
  zipalign 16KB check PASS, libflutter.so 11.7MB + libapp.so 9.9MB.
- Local-only build (no Supabase keys). Must uninstall v1.2 first (new keystore).
- No live Android visual test yet — needs Darren's phone pass.

## Fix (v2.0.2+3) — blank-black on S23 Ultra

Root cause (proven, not guessed): v2.0.1's kernel was built with an
incomplete frontend_server command:
`frontend_server --target flutter --aot --tfa -Ddart.vm.product=true`.
Compared against the Flutter tool's own command (read from
`flutter_tools/lib/src/compile.dart` + `build_system/targets/common.dart`),
it was missing `--target-os android` and the `--source`
dart_plugin_registrant args. Evidence: rebuilding with the tool's exact
flags produced a 40,649,960-byte kernel (vs v2.0.1's 38,897,656) containing
the Dart plugin registrant (6 `registerPlugins`/`dart_plugin_registrant`
markers vs 0 in v2.0.1). Dart code itself was proven innocent: a widget
test pumping the REAL main() renders Home (`decisive_render_test.dart`,
kept in the suite) — the earlier 10-min test hang was a flutter_test
harness quirk (first init call in a testWidgets body stalls; first init
in setUp completes), NOT an app bug.

Fixes in v2.0.2:
- Kernel rebuilt with the tool's exact flags: `--sdk-root
  <flutter_patched_sdk>/ --target=flutter
  --no-print-incremental-dependencies -DFLUTTER_BUILD_NAME=2.0.2
  -DFLUTTER_BUILD_NUMBER=3 ... -Ddart.vm.profile=false
  -Ddart.vm.product=true --delete-tostring-package-uri=dart:ui
  --delete-tostring-package-uri=package:flutter --aot --tfa
  --target-os android --packages ... --output-dill ... --depfile ...
  --source <dart_plugin_registrant.dart> --source
  package:flutter/src/dart_plugin_registrant.dart
  -Dflutter.dart_plugin_registrant=<uri> --verbosity=error
  package:qris_ledger/main.dart` → gen_snapshot
  `--deterministic --snapshot_kind=app-aot-elf --elf=app.so`.
- main() hardening (`lib/main.dart`): runApp(BootstrapApp) FIRST (light
  paper loading shell, never black), then init async with timeouts
  (Supabase 10s, AppState 20s) + try/catch; on failure show the real
  exception + Retry (`_InitErrorScreen`). QrisLedgerApp/HomeShell untouched.
- Dex step now scripted (`~/workspace/_build/qris-v2/stage_dex.py`): D8 via
  R8 9.5.26 jar (`com.android.tools.r8.D8 --release --min-api 24`), no
  shrinking/tree-shaking. Previously run interactively and unsaved.
- Version bump: pubspec `2.0.2+3`, aapt2 `--version-code 3
  --version-name 2.0.2`.

Verification (v2.0.2): `flutter analyze` no issues; `flutter test` 28/28
pass (27 original + decisive render test); APK 39,121,265 bytes, md5
`3956576345065b1d6bd587b58fca2e57`, aapt vCode 3 / vName 2.0.2 /
minSdk 24 / targetSdk 34 / same 9 permissions, apksigner v2+v3 true /
1 signer, `zipalign -c -p 4` PASS, libapp.so md5 in APK matches the new
correct .so, secret scan 0 `eyJ`. v2.0.1 APK untouched (md5 still
`b51ce6c9984223205fb9dbeb4038e6f0`).

NOT verified: no emulator screenshot — the Android Emulator cannot boot
in this sandbox (no /dev/kvm; arm64 AVD FATAL "not supported by QEMU2
on x86_64 host"; x86_64 AVD ERROR "requires hardware acceleration").
The decisive widget test is the render proof instead (real main() +
first frame complete, Home texts found). A test-harness PNG capture via
RenderRepaintBoundary.toImage() deadlocks in flutter_test (rasterizer
never runs) and was abandoned — do not retry without a different capture
mechanism. The APK has NOT run on a real device yet.

library;

/// Saku copy test: NO English user-facing strings on the redesigned screens.
///
/// Pumps the real app shell (same setup pattern as decisive_render_test)
/// and walks the tabs + Settings + handoff sheet, asserting:
/// * banned exact English labels NEVER appear: Ledger, Insights, Salary,
///   Strict Mode, Handoff, Settings.
/// * the Bahasa labels DO appear: Saku, Riwayat, Ringkasan,
///   Gaji & Kantong, Mode Tegas, Bayar dengan.
///
/// Notes:
/// * `find.text` matches exact strings only, so the brand text
///   "QRIS Ledger" does NOT trip the "Ledger" ban.
/// * Tabs are reached by tapping the nav label when present, otherwise
///   by tapping the nav icon (last match = the floating nav, since the
///   nav renders after the tab body in the Stack).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/main.dart' as app;
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/screens/handoff_sheet.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

/// Exact English labels that must not appear anywhere user-facing.
const _bannedEnglish = [
  'Ledger',
  'Insights',
  'Salary',
  'Strict Mode',
  'Handoff',
  'Settings',
];

void _expectNoEnglish() {
  for (final banned in _bannedEnglish) {
    expect(
      find.text(banned),
      findsNothing,
      reason: 'English label "$banned" must not appear on a Saku screen',
    );
  }
}

/// Bounded pumps (same spirit as decisive_render_test): avoids
/// pumpAndSettle timeouts if a screen has a looping animation.
/// Small incremental pumps only — one big pump(Duration) jump can trip
/// the framework's `elapsedInSeconds >= 0` assertion when an animation
/// controller starts mid-sequence.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Advance fake time by [total] in small steps (see _settle).
Future<void> _pumpFor(WidgetTester tester, Duration total) async {
  var remaining = total;
  while (remaining > Duration.zero) {
    final step = remaining > const Duration(milliseconds: 200)
        ? const Duration(milliseconds: 200)
        : remaining;
    await tester.pump(step);
    remaining -= step;
  }
}

/// Tap a bottom-nav tab by its Bahasa label when visible, else by icon.
/// The nav icon is the LAST icon match: the floating nav renders after
/// the tab body in the Stack, and offstage tabs are skipped by finders.
Future<void> _goToTab(
  WidgetTester tester, {
  required String label,
  required IconData icon,
}) async {
  final byLabel = find.text(label);
  if (byLabel.evaluate().isNotEmpty) {
    await tester.tap(byLabel);
  } else {
    await tester.tap(find.byIcon(icon).last);
  }
  await _settle(tester);
}

Future<void> _openSettings(WidgetTester tester) async {
  final byPengaturan = find.byTooltip('Pengaturan');
  if (byPengaturan.evaluate().isNotEmpty) {
    await tester.tap(byPengaturan);
  } else {
    final bySettings = find.byTooltip('Settings');
    if (bySettings.evaluate().isNotEmpty) {
      await tester.tap(bySettings);
    } else {
      await tester.tap(find.byIcon(Icons.settings_outlined).first);
    }
  }
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('qris_saku_copy');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') return dir.path;
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (MethodCall call) async {
        if (call.method == 'getAll') return <String, Object>{};
        return true;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('qris_ledger_native'),
      (MethodCall call) async {
        if (call.method == 'isUsageGranted' ||
            call.method == 'isOverlayGranted') {
          return false;
        }
        return null;
      },
    );
    await AppState.instance.init();
  });

  /// Pumps the full app via app.main() (decisive_render_test pattern:
  /// first init in setUp, app.main() + pump in the body renders Home).
  Future<void> pumpApp(WidgetTester tester) async {
    await app.main();
    await tester.pump();
    await _pumpFor(tester, const Duration(seconds: 2));
    // Saku first-run shows Onboarding — skip it to reach Home.
    if (find.text('Lewati').evaluate().isNotEmpty) {
      await tester.tap(find.text('Lewati'));
      await tester.pump();
      await _pumpFor(tester, const Duration(seconds: 1));
    }
  }

  // ONE navigation test (not one per tab): pumping the full app in
  // separate tests leaks tickers across the fake-clock reset between
  // tests and trips the framework's `elapsedInSeconds >= 0` assertion.
  // A single tree with a monotonic clock avoids that harness artifact.
  testWidgets('Saku screens show Bahasa copy, no English', (tester) async {
    await pumpApp(tester);
    // Home.
    expect(find.text('Saku'), findsWidgets);
    _expectNoEnglish();
    // Riwayat.
    await _goToTab(
      tester,
      label: 'Riwayat',
      icon: Icons.receipt_long_rounded,
    );
    expect(find.text('Riwayat'), findsWidgets);
    _expectNoEnglish();
    // Ringkasan.
    await _goToTab(
      tester,
      label: 'Ringkasan',
      icon: Icons.pie_chart_rounded,
    );
    expect(find.text('Ringkasan'), findsWidgets);
    _expectNoEnglish();
    // Gaji & Kantong.
    await _goToTab(
      tester,
      label: 'Gaji & Kantong',
      icon: Icons.account_balance_wallet_rounded,
    );
    expect(find.text('Gaji & Kantong'), findsWidgets);
    _expectNoEnglish();
    // Back to Beranda, then Settings via the profile button.
    await _goToTab(
      tester,
      label: 'Beranda',
      icon: Icons.home_rounded,
    );
    await _openSettings(tester);
    expect(find.text('Mode Tegas'), findsWidgets);
    _expectNoEnglish();
  });

  testWidgets('Handoff sheet shows Bayar dengan, no English',
      (tester) async {
    final tx = Transaction(
      id: 'test-tx-1',
      ts: DateTime.now().millisecondsSinceEpoch,
      merchant: 'Toko Uji',
      city: 'Jakarta',
      nmid: 'ID123456789',
      mcc: '5411',
      amount: 50000,
      category: 'Makanan',
      wallet: 'GoPay',
      note: '',
      status: 'Pending',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(body: HandoffSheet(tx: tx)),
      ),
    );
    await _settle(tester);
    expect(find.textContaining('Bayar dengan'), findsWidgets);
    _expectNoEnglish();
  });
}

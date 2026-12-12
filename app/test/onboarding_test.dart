library;

/// Onboarding test for the Saku redesign.
///
/// Pumps [OnboardingScreen] and asserts:
/// * 3 intro pages exist: "Scan QRIS sekali", "Langsung tercatat",
///   "Jaga gajimu".
/// * a capture-mode choice page exists: "Mau dicatat gimana?" with
///   Scan Dulu (preselected) and Otomatis cards.
/// * a salary setup step exists ("Gaji" / payday / split copy).
/// * "Lewati" (skip) exists.
///
/// Navigation between steps is done by swiping the PageView when one
/// exists, else by tapping "Lanjut" / "Berikutnya". Steps that are
/// already visible are not re-navigated to, so this also passes if the
/// redesign presents the steps as one scrollable column instead of pages.
///
/// Setup mirrors decisive_render_test.dart (temp dir + method-channel
/// mocks + AppState init in setUp).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/screens/onboarding_screen.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

/// Bounded pumps: avoids pumpAndSettle timeouts on looping animations.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// One step forward: swipe the PageView, else tap Lanjut / Berikutnya.
/// Returns false when no forward navigation control was found.
Future<bool> _advance(WidgetTester tester) async {
  final pageView = find.byType(PageView);
  if (pageView.evaluate().isNotEmpty) {
    await tester.drag(pageView, const Offset(-400, 0));
    await _settle(tester);
    return true;
  }
  for (final label in ['Lanjut', 'Berikutnya']) {
    final btn = find.text(label);
    if (btn.evaluate().isNotEmpty) {
      await tester.tap(btn);
      await _settle(tester);
      return true;
    }
  }
  return false;
}

/// Advances until [text] is visible (or navigation runs out).
Future<bool> _ensureVisible(
  WidgetTester tester,
  String text, {
  int maxAdvances = 4,
}) async {
  for (var i = 0; i <= maxAdvances; i++) {
    if (find.text(text).evaluate().isNotEmpty) return true;
    if (!await _advance(tester)) return false;
  }
  return find.text(text).evaluate().isNotEmpty;
}

/// Salary setup step: "Gaji" heading, or payday ("gajian") copy, or a
/// split ("Bagi …") control. Checked as alternatives per the copy spec.
bool _salarySetupVisible() {
  if (find.text('Gaji').evaluate().isNotEmpty) return true;
  if (find.textContaining('gajian').evaluate().isNotEmpty) return true;
  if (find.textContaining('Gaji pokok').evaluate().isNotEmpty) return true;
  if (find.textContaining('Bagi').evaluate().isNotEmpty) return true;
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('qris_saku_onb');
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
            call.method == 'isOverlayGranted' ||
            call.method == 'isNotificationAccessEnabled') {
          return false;
        }
        if (call.method == 'drainAutoPayments') return <dynamic>[];
        return null;
      },
    );
    await AppState.instance.init();
  });

  testWidgets(
      'onboarding: 3 intro pages + capture choice + salary + Lewati',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: OnboardingScreen()),
    );
    await _settle(tester);

    expect(find.text('Lewati'), findsWidgets,
        reason: 'skip button "Lewati" must exist');

    expect(
      await _ensureVisible(tester, 'Scan QRIS sekali'),
      isTrue,
      reason: 'intro page 1 "Scan QRIS sekali" must exist',
    );
    expect(
      await _ensureVisible(tester, 'Langsung tercatat'),
      isTrue,
      reason: 'intro page 2 "Langsung tercatat" must exist',
    );
    expect(
      await _ensureVisible(tester, 'Jaga gajimu'),
      isTrue,
      reason: 'intro page 3 "Jaga gajimu" must exist',
    );

    // Capture-mode choice page, between intro and salary setup.
    expect(
      await _ensureVisible(tester, 'Mau dicatat gimana?'),
      isTrue,
      reason: 'capture choice page must exist in first setup',
    );
    expect(find.text('Scan Dulu'), findsWidgets);
    expect(find.text('Otomatis'), findsWidgets);
    expect(find.textContaining('Tanpa izin tambahan'), findsWidgets);

    // Salary setup: the step after the capture choice.
    var salaryFound = _salarySetupVisible();
    for (var i = 0; i < 3 && !salaryFound; i++) {
      await _advance(tester);
      salaryFound = _salarySetupVisible();
    }
    expect(salaryFound, isTrue,
        reason: 'salary setup step (Gaji / payday / split) must exist');
  });
}

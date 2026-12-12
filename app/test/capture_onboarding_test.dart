library;

/// First-setup capture choice widget test (v2.4.0): the
/// "Mau dicatat gimana?" page, Otomatis setup sheet, and the decline
/// fallback to Scan Dulu with no dead end.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/capture.dart';
import 'package:qris_ledger/screens/onboarding_screen.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('qris_capture_onb');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return dir.path;
        }
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async {
        if (call.method == 'getAll') return <String, Object>{};
        return true;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('qris_ledger_native'),
      (call) async {
        // Notification access NOT granted: Otomatis cannot finish,
        // decline must fall back to Scan Dulu.
        if (call.method == 'isNotificationAccessEnabled' ||
            call.method == 'isUsageGranted' ||
            call.method == 'isOverlayGranted') {
          return false;
        }
        if (call.method == 'drainAutoPayments') return <dynamic>[];
        return null;
      },
    );
    await AppState.instance.init();
  });

  testWidgets(
      'capture page: Otomatis decline falls back to Scan Dulu, '
      'setup continues to salary', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const OnboardingScreen()),
    );
    await _settle(tester);

    // Advance past the 3 intro pages to the capture choice.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Lanjut'));
      await _settle(tester);
    }
    expect(find.text('Mau dicatat gimana?'), findsOneWidget);
    expect(find.text('Scan Dulu'), findsOneWidget);
    expect(find.text('Otomatis'), findsOneWidget);

    // Pick Otomatis, continue: setup sheet explains read/never-read.
    await tester.tap(find.text('Otomatis'));
    await _settle(tester);
    await tester.tap(find.text('Lanjut'));
    await _settle(tester);
    expect(find.text('Nyalakan Otomatis'), findsOneWidget);
    expect(find.textContaining('Yang TIDAK pernah dibaca'), findsOneWidget);
    expect(find.textContaining('Kode OTP'), findsOneWidget);

    // Decline: back to setup, mode Scan Dulu, choice marked seen,
    // salary page reached (no dead end).
    await tester.ensureVisible(find.text('Nanti saja, pakai Scan Dulu'));
    await _settle(tester);
    await tester.tap(find.text('Nanti saja, pakai Scan Dulu'));
    await _settle(tester);
    await _settle(tester);
    expect(AppState.instance.captureMode, CaptureMode.scanFirst);
    expect(AppState.instance.captureChoiceSeen, isTrue);
    expect(find.textContaining('gajian'), findsWidgets);
  });

  testWidgets('capture page: skip means Scan Dulu', (tester) async {
    // Reset the choice fields directly: the previous test already
    // proved persistence, and re-clearing Hive mid-file can stall.
    AppState.instance.captureMode = CaptureMode.automatic;
    AppState.instance.captureChoiceSeen = false;
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: OnboardingScreen(onDone: () => done = true),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('Lewati'));
    await _settle(tester);
    expect(done, isTrue);
    expect(AppState.instance.captureMode, CaptureMode.scanFirst);
    expect(AppState.instance.captureChoiceSeen, isTrue);
  });
}

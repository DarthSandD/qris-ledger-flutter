/// Probe test — Home shell at the CI emulator's exact size.
///
/// The CI smoke gate (GitHub-hosted emulator, Nexus 5X profile:
/// 1080x1920 px at 420 dpi = 411x731 logical, devicePixelRatio 2.625)
/// dies on every run shortly after the onboarding-to-Home transition,
/// and the guest dies with it, so the smoke logs can never show whether
/// Home itself is the problem. The existing layout tests only cover
/// 360x640 at 1.0/2.0 scale. This probe pumps the real HomeShell at
/// the emulator's size and scale in the BUILD job (no emulator) and
/// asserts the frame loop settles: if Home perpetually schedules
/// frames or throws at this size, this test fails and reproduces the
/// suspect locally; if it passes, the app is cleared at this size and
/// the smoke deaths are the emulator host, full stop.
///
/// State setup mirrors layout_overflow_test.dart (mocked channels,
/// real AppState init, seeded salary + one transaction).
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:qris_ledger/main.dart';
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('qris_emu_size');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return dir.path;
        }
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
    await AppState.instance.saveSalary(SalaryConfig(
      salary: 5000000,
      payday: 1,
      splits: const {'Needs': 50, 'Wants': 30, 'Savings': 20},
      goalName: '',
      goalTarget: 0,
      goalSaved: 0,
      goalDeadline: '',
    ));
    await AppState.instance.addTransaction(Transaction(
      id: 'emu-size-1',
      ts: DateTime.now().millisecondsSinceEpoch,
      merchant: 'Warung Makan Sederhana Barokah Jaya Abadi',
      city: 'Jakarta',
      nmid: 'ID123456789',
      mcc: '5812',
      amount: 75000,
      category: 'Makanan & Minuman',
      wallet: 'GoPay',
      note: '',
      status: 'Paid',
    ));
    if (Hive.isBoxOpen('meta')) {
      await Hive.box('meta').put('coachSeen_riwayat', true);
      await Hive.box('meta').put('coachSeen_gaji', true);
    }
  });

  testWidgets('HomeShell settles at Nexus 5X emulator size (411x731 @2.625)',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    // Capture framework errors at report time: takeException() only
    // holds a one-line summary, but FlutterError.onError receives the
    // full diagnostics, including the error-causing widget and its
    // source line. Print them so the CI log names the exact culprit.
    final captured = <String>[];
    final oldOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      captured.add(details.exception.toString());
      // Full diagnostics (error-causing widget, source line) go to the
      // console here; the captured summary only drives the assertion.
      FlutterError.dumpErrorToConsole(details);
    };
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: const HomeShell(),
        ),
      );
      await tester.pump();
      // The strict bar: the frame loop must SETTLE at this size. A
      // perpetual rebuild or animation makes pumpAndSettle time out,
      // which is exactly the reproduction we want if Home is the killer.
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );
    } finally {
      FlutterError.onError = oldOnError;
    }
    tester.takeException(); // drain the held summary; we assert on captured.
    if (captured.isNotEmpty) {
      // ignore: avoid_print
      print('PROBE_EXCEPTION_BEGIN\n${captured.join('\n---\n')}\nPROBE_EXCEPTION_END');
    }
    expect(captured, isEmpty);
    expect(find.text('Riwayat'), findsWidgets);
  });
}

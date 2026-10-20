/// Layout overflow test — small screen, big text.
///
/// Pumps Home, Riwayat and Gaji & Kantong at 360x640 (small Android)
/// with text scaled 2.0x (largest system font setting) and asserts no
/// framework exception — a RenderFlex overflow IS an exception in
/// tests, so takeException() == null is the pass bar.
///
/// This is the regression net for the "offside layout" fix round:
/// hero label row, section-header rows, and the category/status pill
/// rows were the overflow sites (pills now Wrap; header labels now
/// Expanded). State setup mirrors handoff_launch_test.dart: mocked
/// channels, first init in setUp, bounded incremental pumps only.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/screens/gaji_screen.dart';
import 'package:qris_ledger/screens/home_screen.dart';
import 'package:qris_ledger/screens/ledger_screen.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('qris_layout_overflow');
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
    // Seed a salary (hero + bucket rows render with real amounts) and
    // one long-named transaction from today (the widest row content:
    // long merchant + long category pill + status pill + amount).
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
      id: 'layout-overflow-1',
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
    // Coaches pre-seen via the Hive mirror, so no coach sheet can
    // interrupt the layout assertions.
    if (Hive.isBoxOpen('meta')) {
      await Hive.box('meta').put('coachSeen_riwayat', true);
      await Hive.box('meta').put('coachSeen_gaji', true);
    }
  });

  Future<void> pumpSmall(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: Scaffold(body: screen),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
  }

  /// Let the 1s CoachTrigger timer fire (coach is pre-seen, so it is
  /// a no-op) and short animations finish, leaving no pending timers.
  Future<void> drain(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('Home: no overflow at 360x640 with 2.0x text',
      (tester) async {
    await pumpSmall(tester, HomeScreen(onGoTab: (_) {}));
    expect(find.text('SISA GAJI BULAN INI'), findsOneWidget);
    expect(find.text('Kantongmu'), findsOneWidget);
    expect(
      tester.takeException(),
      isNull,
      reason: 'Home must not overflow at 360 wide with 2.0x text',
    );
    await drain(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Riwayat: no overflow at 360x640 with 2.0x text',
      (tester) async {
    await pumpSmall(tester, const LedgerScreen());
    expect(find.text('Riwayat'), findsWidgets);
    expect(find.text('Ekspor & Impor'), findsOneWidget);
    expect(
      tester.takeException(),
      isNull,
      reason: 'Riwayat must not overflow at 360 wide with 2.0x text',
    );
    await drain(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gaji & Kantong: no overflow at 360x640 with 2.0x text',
      (tester) async {
    await pumpSmall(tester, const GajiScreen());
    expect(find.text('Gaji & Kantong'), findsWidgets);
    expect(find.text('Simpan pengaturan gaji'), findsOneWidget);
    expect(
      tester.takeException(),
      isNull,
      reason: 'Gaji must not overflow at 360 wide with 2.0x text',
    );
    await drain(tester);
    expect(tester.takeException(), isNull);
  });
}

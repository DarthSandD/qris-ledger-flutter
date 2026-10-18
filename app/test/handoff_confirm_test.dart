library;

/// Handoff confirmation test (v2.2.0 — handoff is explicit, never auto):
/// * tapping a wallet does NOT call the native openApp intent;
///   it only opens the confirmation dialog.
/// * tapping [Batal] in that dialog still does NOT launch.
/// * tapping [Buka Wallet] DOES launch — exactly once, for that wallet.
/// * the sheet carries the "Saku tidak pernah mengirim uang sendiri."
///   line, plus the copy-payload / show-QR explicit alternatives.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/screens/handoff_sheet.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final openAppCalls = <String>[];

  setUp(() async {
    openAppCalls.clear();
    final dir = await Directory.systemTemp.createTemp('qris_handoff_confirm');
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
        if (call.method == 'openApp') {
          openAppCalls.add(call.arguments['package'] as String);
          return true;
        }
        if (call.method == 'isUsageGranted' ||
            call.method == 'isOverlayGranted') {
          return false;
        }
        return null;
      },
    );
    await AppState.instance.init();
  });

  Transaction makeTx() => Transaction(
        id: 'test-handoff-1',
        ts: DateTime.now().millisecondsSinceEpoch,
        merchant: 'Toko Uji',
        city: 'Jakarta',
        nmid: 'ID123456789',
        mcc: '5411',
        amount: 50000,
        category: 'Makanan & Minuman',
        wallet: 'GoPay',
        note: '',
        status: 'Pending',
      );

  Future<void> pumpSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(body: HandoffSheet(tx: makeTx(), payload: '000201test')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('tapping a wallet opens confirmation, does NOT launch',
      (tester) async {
    await pumpSheet(tester);
    expect(openAppCalls, isEmpty);

    await tester.ensureVisible(find.text('GoPay'));
    await tester.pump();
    await tester.tap(find.text('GoPay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Confirmation dialog appears with the exact skepticism copy.
    expect(find.text('Kirim ke GoPay?'), findsOneWidget);
    expect(
      find.textContaining('Saku tidak memindahkan uang'),
      findsOneWidget,
    );
    expect(find.text('Batal'), findsWidgets);
    expect(find.text('Buka Wallet'), findsOneWidget);
    // Still no intent while the dialog is open.
    expect(openAppCalls, isEmpty);

    // Batal → still no intent, dialog closes.
    await tester.tap(find.text('Batal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(openAppCalls, isEmpty);
    expect(find.text('Kirim ke GoPay?'), findsNothing);
  });

  testWidgets('confirming DOES launch exactly once, for that wallet',
      (tester) async {
    await pumpSheet(tester);

    // GoPay (the wallet from the scan).
    await tester.ensureVisible(find.text('GoPay'));
    await tester.pump();
    await tester.tap(find.text('GoPay'));
    await tester.pump();
    await tester.tap(find.text('Buka Wallet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(openAppCalls, ['com.gojek.app']);

    // DANA (a different wallet from the list) → its own package.
    await tester.ensureVisible(find.text('DANA'));
    await tester.pump();
    await tester.tap(find.text('DANA'));
    await tester.pump();
    expect(find.text('Kirim ke DANA?'), findsOneWidget);
    await tester.tap(find.text('Buka Wallet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(openAppCalls, ['com.gojek.app', 'id.dana']);
  });

  testWidgets('sheet states Saku never sends money itself', (tester) async {
    await pumpSheet(tester);
    expect(
      find.text('Saku tidak pernah mengirim uang sendiri.'),
      findsOneWidget,
    );
    // Explicit alternatives stay available, never auto-launching.
    expect(find.text('Salin Kode Bayar'), findsOneWidget);
    expect(find.text('Tampilkan QR'), findsOneWidget);
  });
}

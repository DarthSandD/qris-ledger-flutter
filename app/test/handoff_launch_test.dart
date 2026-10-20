/// Handoff launch-decision tests (bug: forwarding landed on the Play
/// Store instead of opening the installed wallet app).
///
/// Root cause chain: Android 11+ package visibility hid the wallet
/// apps from PackageManager (no `<queries>` in the manifest), so
/// getLaunchIntentForPackage() returned null for INSTALLED apps and
/// the native openApp fell back to market:// — the Store — and still
/// reported success. The decision now is:
///   installed → open the app; known-absent → open the Store;
///   unknown → try the app first (never guess "absent").
///
/// Pure decision tests run without a widget tree; the widget tests
/// drive the real sheet against a mocked native channel, mirroring
/// handoff_confirm_test.dart.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/handoff_launch.dart';
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/screens/handoff_sheet.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

void main() {
  group('decideHandoffLaunch', () {
    test('installed app opens the app, not the store', () {
      expect(
        decideHandoffLaunch(packageName: 'com.gojek.app', installed: true),
        HandoffLaunchAction.openApp,
      );
    });

    test('known-absent app opens the store', () {
      expect(
        decideHandoffLaunch(packageName: 'com.gojek.app', installed: false),
        HandoffLaunchAction.openStore,
      );
    });

    test('unknown install state tries the app first, never the store', () {
      expect(
        decideHandoffLaunch(packageName: 'id.dana', installed: null),
        HandoffLaunchAction.openApp,
      );
    });

    test('empty package has no launch target at all', () {
      expect(
        decideHandoffLaunch(packageName: '', installed: true),
        HandoffLaunchAction.manualOnly,
      );
      expect(
        decideHandoffLaunch(packageName: '', installed: false),
        HandoffLaunchAction.manualOnly,
      );
      expect(
        decideHandoffLaunch(packageName: '', installed: null),
        HandoffLaunchAction.manualOnly,
      );
    });
  });

  group('handoff sheet launch routing', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    final openAppCalls = <String>[];
    final openStoreCalls = <String>[];
    bool? mockInstalled;

    setUp(() async {
      openAppCalls.clear();
      openStoreCalls.clear();
      mockInstalled = true;
      final dir = await Directory.systemTemp.createTemp('qris_handoff_launch');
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
          if (call.method == 'openApp') {
            openAppCalls.add(call.arguments['package'] as String);
            return true;
          }
          if (call.method == 'openStoreListing') {
            openStoreCalls.add(call.arguments['package'] as String);
            return true;
          }
          if (call.method == 'isAppInstalled') return mockInstalled;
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
          id: 'test-handoff-launch-1',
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

    Future<void> pumpSheetAndConfirm(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: HandoffSheet(tx: makeTx(), payload: '000201test'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.ensureVisible(find.text('GoPay'));
      await tester.pump();
      await tester.tap(find.text('GoPay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Buka Wallet'), findsOneWidget);
      await tester.tap(find.text('Buka Wallet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('installed wallet: confirm opens the app, never the store',
        (tester) async {
      mockInstalled = true;
      await pumpSheetAndConfirm(tester);
      expect(openAppCalls, ['com.gojek.app']);
      expect(openStoreCalls, isEmpty);
    });

    testWidgets('missing wallet: confirm opens the store, never the app',
        (tester) async {
      mockInstalled = false;
      await pumpSheetAndConfirm(tester);
      expect(openAppCalls, isEmpty);
      expect(openStoreCalls, ['com.gojek.app']);
      expect(
        find.text('GoPay belum terpasang — membuka halaman Play Store-nya.'),
        findsOneWidget,
      );
    });
  });
}

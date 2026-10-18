library;

/// Decisive test: if the "first init must be in setUp" quirk is a
/// test-harness artifact, then doing the FIRST init in setUp and calling
/// app.main() (2nd init + runApp) in the body should render Home.
/// If it still hangs, the hang is real (runApp / first frame).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/main.dart' as app;
import 'package:qris_ledger/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('qris_decisive');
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
    // FIRST init in setUp (the context where init is known to complete).
    await AppState.instance.init();
    // ignore: avoid_print
    print('DECISIVE: setUp init done');
  });

  testWidgets('app.main() + pump renders Home', (tester) async {
    // ignore: avoid_print
    print('DECISIVE: BEFORE app.main()');
    await app.main();
    // ignore: avoid_print
    print('DECISIVE: AFTER app.main(), BEFORE pump');
    await tester.pump();
    // ignore: avoid_print
    print('DECISIVE: AFTER pump');
    // Small incremental pumps only — one big pump(Duration) jump can trip
    // the framework's `elapsedInSeconds >= 0` assertion.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    // Saku first-run shows Onboarding — skip it to reach Home.
    if (find.text('Lewati').evaluate().isNotEmpty) {
      await tester.tap(find.text('Lewati'));
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }
    // ignore: avoid_print
    print('DECISIVE: AFTER pump2, checking texts');
    expect(find.text('Saku'), findsWidgets);
    expect(find.text('Scan QRIS'), findsWidgets);
    expect(find.text('Beranda'), findsWidgets);
    expect(find.text('Riwayat'), findsWidgets);
    expect(find.text('Ringkasan'), findsWidgets);
    expect(find.text('Gaji'), findsWidgets);
  });
}

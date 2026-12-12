/// Bantu Isi Nominal tests.
///
/// Pure-logic tests pin the verification contract: the digits read
/// back from the wallet app's amount field must equal the digits the
/// user confirmed in Saku, regardless of the wallet's own thousand
/// separators or Rp prefix. Widget tests pin the Pengaturan section's
/// three states (izin belum aktif, izin aktif, saklar menyala) against
/// a mocked native channel — the same mocking pattern as
/// handoff_confirm_test.dart.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/a11y_autofill.dart';
import 'package:qris_ledger/screens/settings_screen.dart';
import 'package:qris_ledger/store.dart';
import 'package:qris_ledger/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('digitsOnly / normalizeDigits', () {
    test('strips separators, prefix, and spaces', () {
      expect(digitsOnly('Rp 50.000'), '50000');
      expect(digitsOnly('1.000.000'), '1000000');
      expect(digitsOnly(''), '');
    });

    test('normalize drops leading zeros and maps empty to 0', () {
      expect(normalizeDigits('00050000'), '50000');
      expect(normalizeDigits('000'), '0');
      expect(normalizeDigits(''), '0');
      expect(normalizeDigits('Rp 0'), '0');
    });
  });

  group('amountMatches', () {
    test('raw digits match', () {
      expect(amountMatches('50000', 50000), isTrue);
    });

    test('wallet-formatted text matches (dots, Rp, spaces)', () {
      expect(amountMatches('50.000', 50000), isTrue);
      expect(amountMatches('Rp 50.000', 50000), isTrue);
      expect(amountMatches('Rp50.000 ', 50000), isTrue);
      expect(amountMatches('1.000.000', 1000000), isTrue);
    });

    test('different digits do not match', () {
      expect(amountMatches('50.001', 50000), isFalse);
      expect(amountMatches('5000', 50000), isFalse);
      expect(amountMatches('500000', 50000), isFalse);
    });

    test('empty or missing read-back never matches a real amount', () {
      expect(amountMatches('', 50000), isFalse);
      expect(amountMatches('Rp', 50000), isFalse);
    });

    test('zero field matches only a zero expectation', () {
      expect(amountMatches('0', 0), isTrue);
      expect(amountMatches('0', 50000), isFalse);
    });

    test('negative expectation is rejected outright', () {
      expect(amountMatches('-5000', -5000), isFalse);
    });
  });

  group('AutofillSession payload', () {
    test('channel map carries package, amount, and the 3-minute TTL', () {
      const s = AutofillSession(
        packageName: 'com.gojek.app',
        amountRupiah: 50000,
      );
      final map = s.toChannelMap();
      expect(map['package'], 'com.gojek.app');
      expect(map['amountRupiah'], 50000);
      expect(map['ttlMs'], const Duration(minutes: 3).inMilliseconds);
    });
  });

  group('AutofillStatus.fromWire', () {
    test('known statuses round-trip', () {
      expect(AutofillStatus.fromWire('armed'), AutofillStatus.armed);
      expect(AutofillStatus.fromWire('searching'), AutofillStatus.searching);
      expect(AutofillStatus.fromWire('filledVerified'),
          AutofillStatus.filledVerified);
      expect(AutofillStatus.fromWire('filledMismatch'),
          AutofillStatus.filledMismatch);
      expect(AutofillStatus.fromWire('notFound'), AutofillStatus.notFound);
      expect(AutofillStatus.fromWire('expired'), AutofillStatus.expired);
    });

    test('unknown or missing values fail safe to expired', () {
      expect(AutofillStatus.fromWire('filled'), AutofillStatus.expired);
      expect(AutofillStatus.fromWire(null), AutofillStatus.expired);
      expect(AutofillStatus.fromWire(''), AutofillStatus.expired);
    });
  });

  group('Pengaturan — Bantu Isi Nominal section', () {
    var a11yGranted = false;

    setUp(() async {
      a11yGranted = false;
      final dir = await Directory.systemTemp.createTemp('qris_a11y_test');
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
          if (call.method == 'isAccessibilityEnabled') return a11yGranted;
          return false;
        },
      );
      await AppState.instance.init();
      await AppState.instance.setAutofillEnabled(false);
    });

    Future<void> pumpSettings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: const SettingsScreen(),
        ),
      );
      // Let _refreshGrants complete.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    Finder sectionCard() => find.ancestor(
          of: find.text('Bantu Isi Nominal'),
          matching: find.byType(Card),
        );

    testWidgets('permission not granted: honest copy, BELUM AKTIF, '
        'toggle present and off', (tester) async {
      await pumpSettings(tester);
      expect(find.text('Bantu Isi Nominal'), findsOneWidget);
      expect(find.textContaining('Status izin Aksesibilitas: BELUM AKTIF'), findsOneWidget);
      expect(find.text('Buka Pengaturan Aksesibilitas'), findsOneWidget);
      // The rails are stated in the UI, not just in code comments.
      expect(find.textContaining('TIDAK pernah dilakukan'), findsOneWidget);
      expect(find.textContaining('Mengetuk tombol Bayar'), findsOneWidget);
      final toggle = tester.widget<Switch>(
        find.descendant(of: sectionCard(), matching: find.byType(Switch)),
      );
      expect(toggle.value, isFalse);
      expect(AppState.instance.autofillEnabled, isFalse);
    });

    testWidgets('permission granted: status shows AKTIF', (tester) async {
      a11yGranted = true;
      await pumpSettings(tester);
      expect(find.textContaining('Status izin Aksesibilitas: AKTIF'),
          findsOneWidget);
    });

    testWidgets('toggling on persists the opt-in on AppState',
        (tester) async {
      await pumpSettings(tester);
      final toggleFinder =
          find.descendant(of: sectionCard(), matching: find.byType(Switch));
      await tester.tap(toggleFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(AppState.instance.autofillEnabled, isTrue);
      final toggle = tester.widget<Switch>(toggleFinder);
      expect(toggle.value, isTrue);
      // Flush the toast SnackBar timer.
      await tester.pump(const Duration(seconds: 3));
    });
  });
}

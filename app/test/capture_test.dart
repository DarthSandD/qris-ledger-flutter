library;

/// Capture modes (Cara mencatat) tests, v2.4.0.
///
/// Pure logic: notification parsers per wallet (SYNTHETIC fixture
/// strings, labelled as such: real wallet notifications can only be
/// proven on a real phone), amount parsing edge cases, dedup,
/// pending expiry, impulse check, daily-cap reminders, weekly note.
/// Store integration: pending lifecycle (confirm once, discard,
/// 24h expiry), auto apply + dedup, one-time choice flag.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/capture.dart';
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/qris_parser.dart';
import 'package:qris_ledger/store.dart';

Transaction _tx({
  String id = 'tx1',
  int ts = 1000000,
  String merchant = 'Kopi Kenangan',
  int amount = 28000,
  String category = 'Makanan & Minuman',
  String status = 'Pending',
  String source = 'scan',
  String sourceApp = '',
}) =>
    Transaction(
      id: id,
      ts: ts,
      merchant: merchant,
      city: '',
      nmid: '',
      mcc: '',
      amount: amount,
      category: category,
      wallet: 'GoPay',
      note: '',
      status: status,
      source: source,
      sourceApp: sourceApp,
    );

ParsedPayment _payment({
  int amount = 28000,
  String merchant = 'Kopi Kenangan',
  String sourceApp = 'GoPay',
  int ts = 1000000 + 5 * 60 * 1000,
}) =>
    ParsedPayment(
      amount: amount,
      merchant: merchant,
      sourceApp: sourceApp,
      packageName: 'com.gojek.app',
      ts: ts,
    );

void main() {
  group('amount parsing edge cases', () {
    test('Rp variants', () {
      expect(parseNotificationAmount('Rp28.000'), 28000);
      expect(parseNotificationAmount('Rp 28.000'), 28000);
      expect(parseNotificationAmount('Rp28000'), 28000);
      expect(parseNotificationAmount('IDR 1.250.000'), 1250000);
      expect(parseNotificationAmount('Rp28.000,00'), 28000);
      expect(parseNotificationAmount('sebesar Rp 150.500 di Toko'), 150500);
      expect(parseNotificationAmount('tidak ada nominal'), isNull);
      expect(parseNotificationAmount('Rp0'), isNull);
    });
  });

  group('notification parsers per wallet (synthetic fixtures)', () {
    // SYNTHETIC sample strings modelled on typical Indonesian wallet
    // payment-success notifications. Not captured from real devices.
    final fixtures = <String, Map<String, String>>{
      'GoPay': {
        'package': 'com.gojek.app',
        'title': 'Pembayaran berhasil',
        'text': 'Pembayaran QRIS sebesar Rp28.000 di Kopi Kenangan berhasil.',
      },
      'OVO': {
        'package': 'ovo.id',
        'title': 'Transaksi berhasil',
        'text': 'Pembayaran sebesar Rp45.000 ke Warung Bu Tini berhasil.',
      },
      'DANA': {
        'package': 'id.dana',
        'title': 'Pembayaran sukses',
        'text': 'Kamu membayar Rp18.500 di Indomaret.',
      },
      'ShopeePay': {
        'package': 'com.shopee.id',
        'title': 'Pembayaran berhasil',
        'text': 'Pembayaran QRIS Rp120.000 di Superindo berhasil.',
      },
      'BCA': {
        'package': 'com.bca',
        'title': 'Transaksi berhasil',
        'text': 'Pembayaran QRIS sebesar Rp75.000 kepada Bakso Solo berhasil.',
      },
      'BRImo': {
        'package': 'com.bri.brimo',
        'title': 'Pembayaran berhasil',
        'text': 'Transaksi berhasil, pembayaran sebesar Rp32.000 di Alfamart.',
      },
      "Livin'": {
        'package': 'com.bankmandiri.mandiri',
        'title': 'Pembayaran QRIS berhasil',
        'text': 'Pembayaran sebesar Rp200.000 di Pertamina berhasil.',
      },
      'Jago': {
        'package': 'com.bankjago',
        'title': 'Payment successful',
        'text': 'Pembayaran sebesar Rp55.000 di Janji Jiwa berhasil.',
      },
      'SeaBank': {
        'package': 'com.seabank',
        'title': 'Transaksi sukses',
        'text': 'Pembayaran QRIS Rp9.000 di Mixue berhasil.',
      },
      'LinkAja': {
        'package': 'com.telkom.linkaja',
        'title': 'Pembayaran berhasil',
        'text': 'Kamu membayar Rp25.000 di Chatime.',
      },
    };

    fixtures.forEach((app, f) {
      test('$app success notification parses amount + merchant', () {
        final parsed = parsePaymentNotification(
          packageName: f['package']!,
          sourceApp: app,
          title: f['title']!,
          text: f['text']!,
          ts: 123,
        );
        expect(parsed, isNotNull, reason: '$app fixture must parse');
        expect(parsed!.amount, greaterThan(0));
        expect(parsed.merchant, isNotEmpty);
        expect(parsed.merchant.contains('Rp'), isFalse);
        expect(parsed.sourceApp, app);
      });
    });

    test('exact values for the GoPay fixture', () {
      final parsed = parsePaymentNotification(
        packageName: 'com.gojek.app',
        sourceApp: 'GoPay',
        title: 'Pembayaran berhasil',
        text: 'Pembayaran QRIS sebesar Rp28.000 di Kopi Kenangan berhasil.',
        ts: 123,
      );
      expect(parsed!.amount, 28000);
      expect(parsed.merchant, 'Kopi Kenangan');
    });

    test('rejects OTP, promo, top-up, incoming, refund, failure', () {
      final rejected = [
        'Kode OTP kamu 123456, jangan bagikan ke siapa pun.',
        'Promo! Diskon 50% pembayaran QRIS Rp10.000 hari ini.',
        'Top up berhasil, saldo kamu bertambah Rp100.000.',
        'Transfer masuk Rp500.000 dari Budi.',
        'Refund pembayaran Rp28.000 sudah dikembalikan.',
        'Pembayaran gagal, saldo tidak cukup untuk Rp28.000.',
        'Sisa saldo kamu Rp1.200.000.',
        'Halo, ada yang baru di aplikasi kami.',
      ];
      for (final text in rejected) {
        expect(
          parsePaymentNotification(
            packageName: 'com.gojek.app',
            sourceApp: 'GoPay',
            title: 'GoPay',
            text: text,
            ts: 123,
          ),
          isNull,
          reason: 'must reject: $text',
        );
      }
    });
  });

  group('dedup', () {
    test('matching pending is found (amount + merchant + window)', () {
      final pending = _tx();
      expect(findPendingMatch([pending], _payment())?.id, 'tx1');
    });

    test('different amount does not match', () {
      expect(findPendingMatch([_tx()], _payment(amount: 30000)), isNull);
    });

    test('different merchant does not match', () {
      expect(
          findPendingMatch([_tx()], _payment(merchant: 'Indomaret')), isNull);
    });

    test('outside the window does not match', () {
      final late = _payment(ts: 1000000 + dedupWindowMs + 1);
      expect(findPendingMatch([_tx()], late), isNull);
    });

    test('already-paid record does not match', () {
      expect(findPendingMatch([_tx(status: 'Paid')], _payment()), isNull);
    });

    test('alreadyLogged guards listener re-delivery', () {
      final logged = _tx(
        id: 'auto1',
        status: 'Paid',
        source: 'auto',
        sourceApp: 'GoPay',
        ts: 1000000 + 5 * 60 * 1000,
      );
      expect(alreadyLogged([logged], _payment()), isTrue);
      expect(alreadyLogged([logged], _payment(amount: 9999)), isFalse);
    });
  });

  group('pending lifecycle (pure)', () {
    test('fresh pending excludes expired and answered', () {
      const now = 1000000 + pendingExpiryMs;
      final txs = [
        _tx(id: 'old', ts: 1000000),
        _tx(id: 'fresh', ts: now - 1000),
        _tx(id: 'paid', ts: now - 1000, status: 'Paid'),
      ];
      expect(freshPending(txs, now).map((t) => t.id), ['fresh']);
      expect(isPendingExpired(txs[0], now), isTrue);
      expect(isPendingExpired(txs[1], now), isFalse);
    });

    test('nextPendingToAsk skips snoozed', () {
      const now = 2000000;
      final txs = [
        _tx(id: 'a', ts: now - 2000),
        _tx(id: 'b', ts: now - 1000),
      ];
      expect(nextPendingToAsk(txs, now)?.id, 'b');
      expect(nextPendingToAsk(txs, now, snoozedIds: {'b'})?.id, 'a');
      expect(nextPendingToAsk(txs, now, snoozedIds: {'a', 'b'}), isNull);
    });
  });

  group('impulse check', () {
    test('today total and purchase number include this purchase', () {
      final now = DateTime(2026, 12, 12, 14, 32);
      final today = DateTime(2026, 12, 12, 9).millisecondsSinceEpoch;
      final txs = [
        _tx(id: '1', ts: today, amount: 40000, status: 'Paid'),
        _tx(id: '2', ts: today, amount: 28000, status: 'Paid'),
        _tx(id: '3', ts: today, amount: 99999, status: 'Pending'),
      ];
      final check = impulseCheck(
        txs: txs,
        category: 'Makanan & Minuman',
        amount: 28000,
        statuses: const [],
        hasSalary: false,
        now: now,
      );
      expect(check.todayTotalAfter, 96000);
      expect(check.purchaseNumberToday, 3);
      expect(check.todayLine, 'Hari ini sudah Rp 96.000. Ini pembelian ke-3.');
      expect(check.pocketLine, isNull);
    });

    test('pocket remaining after purchase', () {
      final statuses = calcBucketStatus(
        10000000,
        {'Needs': 50, 'Wants': 30, 'Savings': 20},
        const [],
        DateTime(2026, 12, 12),
      );
      final check = impulseCheck(
        txs: const [],
        category: 'Makanan & Minuman',
        amount: 28000,
        statuses: statuses,
        hasSalary: true,
        now: DateTime(2026, 12, 12),
      );
      expect(check.bucketLabel, 'Keinginan');
      expect(check.pocketRemainingAfter, 3000000 - 28000);
      expect(
          check.pocketLine, 'Kantong Keinginan: sisa Rp 2.972.000 setelah ini');
    });
  });

  group('reminders', () {
    test('daily cap from monthly limit', () {
      expect(dailyCap(3100000, DateTime(2026, 12, 12)), 100000);
      expect(dailyCap(0, DateTime(2026, 12, 12)), 0);
    });

    test('heads-ups fire once each, max two a day', () {
      expect(
          capHeadsUpsDue(todaySpent: 85000, cap: 100000, alreadyFiredToday: {}),
          [80]);
      expect(
          capHeadsUpsDue(
              todaySpent: 85000, cap: 100000, alreadyFiredToday: {80}),
          isEmpty);
      expect(
          capHeadsUpsDue(
              todaySpent: 120000, cap: 100000, alreadyFiredToday: {80}),
          [100]);
      // Straight past 100: only the 100 heads-up, never both.
      expect(
          capHeadsUpsDue(
              todaySpent: 120000, cap: 100000, alreadyFiredToday: {}),
          [100]);
      expect(
          capHeadsUpsDue(todaySpent: 50000, cap: 100000, alreadyFiredToday: {}),
          isEmpty);
    });

    test('evening recap: total, biggest, pocket', () {
      final now = DateTime(2026, 12, 12, 21);
      final today = DateTime(2026, 12, 12, 12).millisecondsSinceEpoch;
      final txs = [
        _tx(
            id: '1',
            ts: today,
            merchant: 'Makan Siang',
            amount: 45000,
            status: 'Paid'),
        _tx(
            id: '2',
            ts: today,
            merchant: 'Kopi',
            amount: 28000,
            status: 'Paid'),
      ];
      final statuses = calcBucketStatus(
        10000000,
        {'Needs': 50, 'Wants': 30, 'Savings': 20},
        txs.map((t) => t.toTxMap()).toList(),
        now,
      );
      final recap = eveningRecapText(txs: txs, statuses: statuses, now: now);
      expect(recap, contains('Rp 73.000'));
      expect(recap, contains('Makan Siang'));
      expect(recap, contains('Kantong Keinginan sisa'));
    });

    test('weekly pattern note needs 3+ repeats', () {
      final now = DateTime(2026, 12, 12);
      final base = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      final two = [
        _tx(id: '1', ts: base, status: 'Paid'),
        _tx(id: '2', ts: base, status: 'Paid'),
      ];
      expect(weeklyPatternNote(two, now: now), isNull);
      final six = [
        for (var i = 0; i < 6; i++) _tx(id: '$i', ts: base, status: 'Paid'),
      ];
      expect(weeklyPatternNote(six, now: now),
          'Kopi Kenangan 6 kali minggu ini, Rp 168.000.');
    });
  });

  group('store integration', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final nativeCalls = <String>[];

    setUpAll(() async {
      final dir = await Directory.systemTemp.createTemp('qris_capture');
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
          nativeCalls.add(call.method);
          if (call.method == 'drainAutoPayments') return <dynamic>[];
          return null;
        },
      );
      await AppState.instance.init();
    });

    setUp(() async {
      await AppState.instance.clearAll();
      nativeCalls.clear();
    });

    test('confirm counts exactly once; discard never counts', () async {
      final state = AppState.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      await state.addTransaction(_tx(id: 'p1', ts: now));
      expect(state.todayPaidTotal, 0);
      expect(nativeCalls, contains('schedulePendingReminder'));

      expect(await state.confirmPending('p1'), isTrue);
      expect(state.todayPaidTotal, 28000);
      // Double confirm is a no-op: never double-count.
      expect(await state.confirmPending('p1'), isFalse);
      expect(state.todayPaidTotal, 28000);

      await state.addTransaction(_tx(id: 'p2', ts: now));
      expect(await state.discardPending('p2'), isTrue);
      expect(state.todayPaidTotal, 28000);
      expect(
        state.transactions.firstWhere((t) => t.id == 'p2').status,
        'Cancelled',
      );
    });

    test('pending older than 24h expires uncounted as Cancelled', () async {
      final state = AppState.instance;
      final old =
          DateTime.now().millisecondsSinceEpoch - pendingExpiryMs - 1000;
      await state.addTransaction(_tx(id: 'old1', ts: old));
      expect(await state.expirePending(), 1);
      final tx = state.transactions.firstWhere((t) => t.id == 'old1');
      expect(tx.status, 'Cancelled');
      expect(state.todayPaidTotal, 0);
      expect(state.pendingWaiting, isEmpty);
    });

    test('auto payment confirms pending instead of duplicating', () async {
      final state = AppState.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      await state.addTransaction(_tx(id: 'p1', ts: now));
      final result =
          await state.applyAutoPayment(_payment(ts: now + 5 * 60 * 1000));
      expect(result?.id, 'p1');
      expect(state.transactions.length, 1);
      expect(state.transactions.first.status, 'Paid');
      expect(state.todayPaidTotal, 28000);
    });

    test('auto payment without pending creates one auto entry', () async {
      final state = AppState.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      final result = await state.applyAutoPayment(_payment(ts: now));
      expect(result?.source, 'auto');
      expect(result?.sourceApp, 'GoPay');
      expect(result?.status, 'Paid');
      expect(state.autoTransactions.length, 1);
      // Re-delivery of the same notification: no second entry.
      final again = await state.applyAutoPayment(_payment(ts: now));
      expect(again, isNull);
      expect(state.transactions.length, 1);
    });

    test('capture choice persists and marks seen once', () async {
      final state = AppState.instance;
      expect(state.captureMode, CaptureMode.scanFirst);
      expect(state.captureChoiceSeen, isFalse);
      await state.setCaptureMode(CaptureMode.automatic);
      expect(state.captureMode, CaptureMode.automatic);
      expect(state.captureChoiceSeen, isTrue);
      expect(nativeCalls, contains('setCaptureConfig'));
      await state.setAutoWalletPackages({'com.gojek.app', 'id.dana'});
      expect(state.autoWalletPackages, {'com.gojek.app', 'id.dana'});
    });
  });
}

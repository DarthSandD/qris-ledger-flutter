/// Parser tests — mirrors ~/workspace/qris-finance-app/tests/test_qris.py
/// exactly (same vectors, same thresholds, same sentences).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/qris_parser.dart';

Map<String, dynamic> tx(int ts, num amount, String category, String status,
        [String merchant = 'M']) =>
    {'ts': ts, 'amount': amount, 'category': category, 'status': status, 'merchant': merchant};

int ts(int y, int m, int d) =>
    DateTime(y, m, d).millisecondsSinceEpoch;

void main() {
  test('CRC known vector 123456789 -> 29B1', () {
    expect(crc16('123456789'), '29B1');
  });

  test('dynamic parses amount/merchant/nmid', () {
    final p = parseQRIS(buildSampleQRIS(true));
    expect(p.crcValid, isTrue);
    expect(p.amount, 50000.00);
    expect(p.merchantName, 'WARUNG KOPI DARREN');
    expect(p.nmid, 'ID1024312345678');
    expect(p.isDynamic, isTrue);
    expect(p.mcc, '5411');
    expect(p.guid, 'ID.CO.QRIS.WWW');
  });

  test('static has no amount', () {
    final p = parseQRIS(buildSampleQRIS(false));
    expect(p.crcValid, isTrue);
    expect(p.amount, isNull);
    expect(p.isStatic, isTrue);
  });

  test('bad CRC rejected', () {
    final good = buildSampleQRIS(true);
    final bad = '${good.substring(0, good.length - 1)}${good.endsWith('0') ? '1' : '0'}';
    expect(parseQRIS(bad).crcValid, isFalse);
  });

  test('missing CRC tag throws', () {
    expect(
        () => parseQRIS(buildSampleQRIS(true).substring(
            0, buildSampleQRIS(true).length - 8)),
        throwsArgumentError);
  });

  test('empty and too-short throw', () {
    expect(() => parseQRIS(''), throwsArgumentError);
    expect(() => parseQRIS('123'), throwsArgumentError);
  });

  test('split valid/invalid', () {
    expect(validateSplit({'Needs': 50, 'Wants': 30, 'Savings': 20}).valid, isTrue);
    expect(validateSplit({'Needs': 50, 'Wants': 30, 'Savings': 20}).sum, 100);
    expect(validateSplit({'Needs': 50, 'Wants': 30, 'Savings': 10}).valid, isFalse);
    expect(validateSplit({'Needs': 50, 'Wants': 30, 'Savings': 10}).sum, 90);
    expect(validateSplit({'Needs': -5, 'Wants': 30, 'Savings': 75}).valid, isFalse);
  });

  test('bucket mapping Pendidikan/Lainnya', () {
    expect(bucketForCategory('Pendidikan'), 'Needs');
    expect(bucketForCategory('Lainnya'), 'Wants');
    expect(bucketForCategory('Tagihan'), 'Needs');
    expect(bucketForCategory('Makanan & Minuman'), 'Wants');
    expect(bucketForCategory('Tidak dikenal'), isNull);
  });

  test('bucket status thresholds + Savings', () {
    final now = DateTime(2026, 10, 18, 12);
    final txs = [
      tx(ts(2026, 10, 5), 400000, 'Tagihan', 'Paid', 'PLN'),
      tx(ts(2026, 10, 6), 250000, 'Makanan & Minuman', 'Paid', 'WARUNG'),
      tx(ts(2026, 10, 7), 100000, 'Hiburan', 'Paid', 'BIOSKOP'),
      tx(ts(2026, 10, 8), 999999, 'Hiburan', 'Pending', 'PENDING-IGNORED'),
      tx(ts(2026, 9, 8), 999999, 'Hiburan', 'Paid', 'LAST-MONTH-IGNORED'),
    ];
    final st = {
      for (final s in calcBucketStatus(
          1000000, {'Needs': 50, 'Wants': 30, 'Savings': 20}, txs, now))
        s.bucket: s
    };
    expect(st['Needs']!.spent, 400000);
    expect(st['Needs']!.status, 'warning'); // exactly 80%
    expect(st['Wants']!.spent, 350000);
    expect(st['Wants']!.status, 'over');
    expect(st['Wants']!.over, 50000);
    expect(st['Savings']!.spent, 0);
    expect(st['Savings']!.status, 'target');
    final st100 = {
      for (final s in calcBucketStatus(1000000, {'Needs': 50, 'Wants': 30, 'Savings': 20},
          [tx(ts(2026, 10, 18), 500000, 'Tagihan', 'Paid', 'X')], now))
        s.bucket: s
    };
    expect(st100['Needs']!.pct, 100);
    expect(st100['Needs']!.status, 'over');
  });

  test('rank most-over first + tie by Rp', () {
    final ranked = rankOverBuckets([
      BucketStatus(bucket: 'Needs', limit: 0, spent: 0, remaining: 0, over: 50000, pct: 120, status: 'over', top3: []),
      BucketStatus(bucket: 'Wants', limit: 0, spent: 0, remaining: 0, over: 100000, pct: 150, status: 'over', top3: []),
      BucketStatus(bucket: 'Savings', limit: 0, spent: 0, remaining: 0, over: 999, pct: 999, status: 'target', top3: []),
      BucketStatus(bucket: 'Needs', limit: 0, spent: 0, remaining: 0, over: 0, pct: 50, status: 'ok', top3: []),
    ]);
    expect(ranked.map((r) => r.bucket).toList(), ['Wants', 'Needs']);
    final tie = rankOverBuckets([
      BucketStatus(bucket: 'Needs', limit: 0, spent: 0, remaining: 0, over: 10000, pct: 120, status: 'over', top3: []),
      BucketStatus(bucket: 'Wants', limit: 0, spent: 0, remaining: 0, over: 50000, pct: 120, status: 'over', top3: []),
    ]);
    expect(tie.first.bucket, 'Wants');
  });

  test('unlock sentence exact + trim + wrong amount + case', () {
    const exp = 'Saya sadar Wants sudah lewat Rp 84.000 dan saya tetap memilih lanjut';
    expect(buildUnlockSentence('Wants', 84000), exp);
    expect(validateUnlockInput(exp, exp), isTrue);
    expect(validateUnlockInput('  $exp  ', exp), isTrue);
    expect(validateUnlockInput(exp.replaceAll('84.000', '85.000'), exp), isFalse);
    expect(validateUnlockInput(exp.toLowerCase(), exp), isFalse);
    expect(strictOffSentence, 'Saya sadar saya mematikan Strict Mode');
  });

  test('pace info', () {
    final p = paceInfo(12, 30, 112);
    expect(p.elapsedPctRounded, 40);
    expect(p.ahead, isTrue);
    expect(paceInfo(5, 30, 10).ahead, isFalse);
  });

  test('strict locked conditions (all 6 cases)', () {
    final over = [
      BucketStatus(bucket: 'Needs', limit: 0, spent: 0, remaining: 0, over: 84000, pct: 112, status: 'over', top3: []),
      BucketStatus(bucket: 'Wants', limit: 0, spent: 0, remaining: 0, over: 0, pct: 50, status: 'ok', top3: []),
    ];
    expect(
        isStrictLocked(over, {'enabled': true, 'buckets': {'Needs': true, 'Wants': true}}, 0, 1000).locked,
        isTrue);
    expect(
        isStrictLocked(over, {'enabled': false, 'buckets': {'Needs': true, 'Wants': true}}, 0, 1000).locked,
        isFalse);
    expect(
        isStrictLocked([BucketStatus(bucket: 'Needs', limit: 0, spent: 0, remaining: 0, over: 0, pct: 50, status: 'ok', top3: [])],
                {'enabled': true, 'buckets': {'Needs': true, 'Wants': true}}, 0, 1000)
            .locked,
        isFalse);
    expect(
        isStrictLocked(over, {'enabled': true, 'buckets': {'Needs': false, 'Wants': true}}, 0, 1000).locked,
        isFalse);
    expect(
        isStrictLocked(over, {'enabled': true, 'buckets': {'Needs': true, 'Wants': true}}, 5000, 1000).locked,
        isFalse);
    expect(
        isStrictLocked(over, {'enabled': true, 'buckets': {'Needs': true, 'Wants': true}}, 500, 1000).locked,
        isTrue);
  });

  test('IDR format', () {
    expect(formatIdr(84000), 'Rp 84.000');
    expect(formatIdr(0), 'Rp 0');
    expect(formatIdr(1500000), 'Rp 1.500.000');
  });

  test('legacy salary migration', () {
    final norm = normalizeSalaryConfig({
      'salary': 1000000,
      'payday': 1,
      'splits': {'kebutuhan': 50, 'keinginan': 25, 'darurat': 10, 'tujuan': 15},
      'goal': {},
    });
    final data = norm['data'] as Map;
    expect((data['splits'] as Map)['Savings'], 25);
    expect(norm['valid'], isTrue);
  });
}

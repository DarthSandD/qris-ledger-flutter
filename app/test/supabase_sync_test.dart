/// Supabase sync contract tests — pure helpers only, no network, no
/// Supabase initialisation, no Flutter bindings beyond flutter_test.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/models.dart';
import 'package:qris_ledger/services/supabase_service.dart';

void main() {
  Transaction sampleTx() => Transaction(
        id: 'tx_1',
        ts: 1760745600000,
        merchant: 'WARUNG KOPI DARREN',
        city: 'JAKARTA',
        nmid: 'ID1024312345678',
        mcc: '5411',
        amount: 50000,
        category: 'Makanan & Minuman',
        wallet: 'GoPay',
        note: 'test',
        status: 'Pending',
        deviceId: 'dev_1',
        updatedAt: 1000,
      );

  test('transaction row has no raw field + user_id attached + updated_at', () {
    final row = SupabaseService.buildTransactionRow(sampleTx(), 'user-123');
    expect(row.containsKey('raw'), isFalse);
    expect(row.containsKey('rawPayload'), isFalse);
    expect(row['user_id'], 'user-123');
    expect(row['updated_at'], isNotNull);
    expect(row['merchant'], 'WARUNG KOPI DARREN');
    expect(row['amount'], 50000);
    expect(row['status'], 'Pending');
    // And the row passes the no-raw assertion.
    SupabaseService.assertNoRawPayload(row);
  });

  test('assertNoRawPayload rejects smuggled payloads', () {
    expect(
      () => SupabaseService.assertNoRawPayload(
          {'id': 'x', 'raw': '000201010212...'}),
      throwsArgumentError,
    );
    expect(
      () => SupabaseService.assertNoRawPayload(
          {'id': 'x', 'note': '00020101021238570010ID.CO.QRIS.WWW'}),
      throwsArgumentError,
    );
  });

  test('conflict resolution: newer updated_at wins, older loses, tie keeps local', () {
    expect(SupabaseService.remoteWins(1000, 2000), isTrue);
    expect(SupabaseService.remoteWins(2000, 1000), isFalse);
    expect(SupabaseService.remoteWins(1000, 1000), isFalse);
    expect(SupabaseService.remoteWins(null, 5), isTrue);
    expect(SupabaseService.remoteWins(5, null), isFalse);
  });

  test('salary row carries user_id and no raw', () {
    final cfg = SalaryConfig(
      salary: 5000000,
      payday: 1,
      splits: {'Needs': 50, 'Wants': 30, 'Savings': 20},
      goalName: 'Tujuan Akhir',
      goalTarget: 10000000,
      goalSaved: 1000000,
      goalDeadline: '2027-12-31',
    );
    final row = SupabaseService.buildSalaryRow(cfg, 'user-123');
    expect(row['user_id'], 'user-123');
    expect(row.containsKey('raw'), isFalse);
    expect((row['splits'] as Map)['Needs'], 50);
  });

  test('strict log row maps over_amount + user_id', () {
    final log = StrictLog(
        ts: 1000, bucket: 'Wants', overAmount: 84000, reason: 'Kebutuhan mendesak');
    final row = SupabaseService.buildStrictLogRow(log, 'user-123');
    expect(row['user_id'], 'user-123');
    expect(row['over_amount'], 84000);
    expect(row['bucket'], 'Wants');
  });

  test('local-only mode: empty dart-define means not configured', () {
    // These tests run WITHOUT --dart-define, so config must be empty.
    // This is the exact local-only precondition: app must work offline.
    expect(SupabaseConfig.url, isEmpty);
    expect(SupabaseConfig.anonKey, isEmpty);
    expect(SupabaseConfig.isConfigured, isFalse);
    // The service singleton reports local-only without initialisation.
    expect(SupabaseService.instance.isInitialized, isFalse);
    expect(SupabaseService.instance.isLocalOnly, isTrue);
  });

  test('inbound sanitisation rejects raw and fixes category/status', () {
    expect(
      () => SupabaseService.sanitizeInboundTransaction({
        'id': 'x',
        'raw': '000201...',
      }),
      throwsArgumentError,
    );
    final fixed = SupabaseService.sanitizeInboundTransaction({
      'id': 'x',
      'ts': 1000,
      'merchant': 'A<B',
      'amount': -5,
      'category': 'Tidak dikenal',
      'status': 'Bogus',
    });
    expect(fixed.merchant, 'A‹B');
    expect(fixed.amount, 0);
    expect(fixed.category, 'Lainnya');
    expect(fixed.status, 'Pending');
  });
}

/// Store sanitisation tests: category fallback, `<` stripping, raw reject.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/models.dart';

void main() {
  test('category fallback to Lainnya', () {
    final tx = Transaction.fromMap({
      'id': 'x',
      'ts': 1000,
      'merchant': 'M',
      'amount': 100,
      'category': 'Nope',
      'status': 'Paid',
    });
    expect(tx.category, 'Lainnya');
  });

  test('angle brackets stripped in note/merchant', () {
    final tx = Transaction.fromMap({
      'id': 'x',
      'ts': 1000,
      'merchant': '<script>',
      'amount': 100,
      'category': 'Tagihan',
      'note': 'a<b',
      'status': 'Paid',
    });
    expect(tx.merchant.contains('<'), isFalse);
    expect(tx.note, 'a‹b');
  });

  test('negative amount clamped to 0', () {
    final tx = Transaction.fromMap({
      'id': 'x',
      'ts': 1000,
      'merchant': 'M',
      'amount': -50,
      'category': 'Tagihan',
      'status': 'Paid',
    });
    expect(tx.amount, 0);
  });

  test('invalid status falls back to Pending', () {
    final tx = Transaction.fromMap({
      'id': 'x',
      'ts': 1000,
      'merchant': 'M',
      'amount': 100,
      'category': 'Tagihan',
      'status': 'Whatever',
    });
    expect(tx.status, 'Pending');
  });

  test('transaction map never contains raw', () {
    final tx = Transaction(
      id: 'x',
      ts: 1000,
      merchant: 'M',
      city: '',
      nmid: '',
      mcc: '',
      amount: 100,
      category: 'Tagihan',
      wallet: 'GoPay',
      note: '',
      status: 'Pending',
    );
    expect(tx.toMap().containsKey('raw'), isFalse);
    expect(tx.toSupabaseRow().containsKey('raw'), isFalse);
    expect(tx.toSupabaseRow().containsKey('user_id'), isFalse,
        reason: 'user_id is attached by the sync layer, not the model');
  });
}

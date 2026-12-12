/// Data models for QRIS Ledger.
///
/// Privacy rule enforced here: a [Transaction] NEVER stores the raw QRIS
/// payload — only parsed fields. The raw string lives in memory only for the
/// handoff sheet and is never persisted, never synced, never exported.
library;

import 'qris_parser.dart';

String _cleanText(String s, int max) =>
    s.replaceAll('<', '‹').substring(0, s.length > max ? max : s.length);

String sanitizeText(String? value, int max, [String fallback = '']) {
  final s = (value ?? '').trim();
  if (s.isEmpty) return fallback;
  return _cleanText(s, max);
}

int _clampAmount(num? v) {
  final n = (v is num ? v : num.tryParse('$v') ?? 0).toDouble();
  if (n.isNaN || n < 0) return 0;
  return n.floor();
}

/// A ledger transaction. `raw` is intentionally absent.
class Transaction {
  Transaction({
    required this.id,
    required this.ts,
    required this.merchant,
    required this.city,
    required this.nmid,
    required this.mcc,
    required this.amount,
    required this.category,
    required this.wallet,
    required this.note,
    required this.status,
    this.deviceId = '',
    this.updatedAt,
    this.dirty = false,
    this.source = 'scan',
    this.sourceApp = '',
  });

  final String id;
  final int ts; // epoch ms
  final String merchant;
  final String city;
  final String nmid;
  final String mcc;
  final int amount; // whole IDR
  final String category;
  final String wallet;
  final String note;
  final String status; // Pending | Paid | Cancelled
  // How this record was captured: 'scan' (Scan Dulu), 'manual', or
  // 'auto' (Otomatis notification). Local-only: never sent to Supabase,
  // so sync keeps working against the existing schema.
  final String source;
  // For source == 'auto': the app whose payment notification was read,
  // e.g. 'GoPay'. Shown in Riwayat as "Otomatis - GoPay".
  final String sourceApp;
  final String deviceId;
  final int? updatedAt; // epoch ms, for sync last-write-wins
  final bool dirty;

  Transaction copyWith({
    String? status,
    String? note,
    String? category,
    String? wallet,
    int? amount,
    int? updatedAt,
    bool? dirty,
    String? deviceId,
    String? source,
    String? sourceApp,
    String? merchant,
  }) =>
      Transaction(
        id: id,
        ts: ts,
        merchant: merchant ?? this.merchant,
        city: city,
        nmid: nmid,
        mcc: mcc,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        wallet: wallet ?? this.wallet,
        note: note ?? this.note,
        status: status ?? this.status,
        source: source ?? this.source,
        sourceApp: sourceApp ?? this.sourceApp,
        deviceId: deviceId ?? this.deviceId,
        updatedAt: updatedAt ?? this.updatedAt,
        dirty: dirty ?? this.dirty,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'ts': ts,
        'merchant': merchant,
        'city': city,
        'nmid': nmid,
        'mcc': mcc,
        'amount': amount,
        'category': category,
        'wallet': wallet,
        'note': note,
        'status': status,
        'source': source,
        'sourceApp': sourceApp,
        'deviceId': deviceId,
        'updatedAt': updatedAt,
        'dirty': dirty,
      };

  /// Sanitises on the way in. Any map containing a raw QRIS payload is
  /// rejected by the caller (see store / supabase import paths) — fromMap
  /// itself never reads a `raw` key.
  factory Transaction.fromMap(Map<String, dynamic> m) {
    final category = (m['category'] ?? '').toString();
    final status = (m['status'] ?? '').toString();
    return Transaction(
      id: (m['id'] ?? '').toString().substring(
          0, (m['id'] ?? '').toString().length > 64 ? 64 : (m['id'] ?? '').toString().length),
      ts: (m['ts'] is num) ? (m['ts'] as num).toInt() : DateTime.now().millisecondsSinceEpoch,
      merchant: sanitizeText(m['merchant']?.toString(), 120, '-'),
      city: sanitizeText(m['city']?.toString(), 80),
      nmid: sanitizeText(m['nmid']?.toString(), 64),
      mcc: sanitizeText(m['mcc']?.toString(), 16),
      amount: _clampAmount(m['amount']),
      category: cats.contains(category) ? category : 'Lainnya',
      wallet: sanitizeText(m['wallet']?.toString(), 40, 'Custom / Lainnya'),
      note: sanitizeText(m['note']?.toString(), 120),
      status: ['Pending', 'Paid', 'Cancelled'].contains(status) ? status : 'Pending',
      source: ['scan', 'manual', 'auto'].contains(m['source'])
          ? m['source'].toString()
          : 'scan',
      sourceApp: sanitizeText(m['sourceApp']?.toString(), 40),
      deviceId: (m['deviceId'] ?? m['device_id'] ?? '').toString(),
      updatedAt: (m['updatedAt'] ?? m['updated_at']) is num
          ? ((m['updatedAt'] ?? m['updated_at']) as num).toInt()
          : null,
      dirty: m['dirty'] == true,
    );
  }

  /// Map for the Supabase `transactions` table. No raw field, ever.
  /// `user_id` is attached by the sync layer, never by the model.
  Map<String, dynamic> toSupabaseRow() => {
        'id': id,
        'ts': ts,
        'merchant': merchant,
        'city': city,
        'nmid': nmid,
        'mcc': mcc,
        'amount': amount,
        'category': category,
        'wallet': wallet,
        'note': note,
        'status': status,
        'device_id': deviceId,
        'updated_at': updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      };

  Map<String, dynamic> toTxMap() => {
        'ts': ts,
        'amount': amount,
        'category': category,
        'status': status,
        'merchant': merchant,
      };
}

class SalaryConfig {
  SalaryConfig({
    required this.salary,
    required this.payday,
    required this.splits,
    required this.goalName,
    required this.goalTarget,
    required this.goalSaved,
    required this.goalDeadline,
  });

  final double salary;
  final int payday;
  final Map<String, int> splits; // Needs/Wants/Savings
  final String goalName;
  final double goalTarget;
  final double goalSaved;
  final String goalDeadline; // yyyy-MM-dd or ''

  factory SalaryConfig.defaults() => SalaryConfig(
        salary: 0,
        payday: 1,
        splits: {'Needs': 50, 'Wants': 30, 'Savings': 20},
        goalName: '',
        goalTarget: 0,
        goalSaved: 0,
        goalDeadline: '',
      );

  factory SalaryConfig.fromMap(Map<String, dynamic> m) {
    final norm = normalizeSalaryConfig(m);
    final data = norm['data'] as Map<String, dynamic>;
    final goal = data['goal'] as Map<String, dynamic>;
    final splits = <String, int>{};
    (data['splits'] as Map).forEach((k, v) {
      splits[k.toString()] = (v is num) ? v.toInt() : 0;
    });
    return SalaryConfig(
      salary: (data['salary'] as num).toDouble(),
      payday: (data['payday'] as num).toInt(),
      splits: splits,
      goalName: goal['name'].toString(),
      goalTarget: (goal['target'] as num).toDouble(),
      goalSaved: (goal['saved'] as num).toDouble(),
      goalDeadline: goal['deadline'].toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'salary': salary,
        'payday': payday,
        'splits': splits,
        'goal': {
          'name': goalName,
          'target': goalTarget,
          'saved': goalSaved,
          'deadline': goalDeadline,
        },
      };

  Map<String, dynamic> toSupabaseRow() => {
        'salary': salary,
        'payday': payday,
        'splits': splits,
        'goal': {
          'name': goalName,
          'target': goalTarget,
          'saved': goalSaved,
          'deadline': goalDeadline,
        },
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      };

  SalaryConfig copyWith({
    double? salary,
    int? payday,
    Map<String, int>? splits,
    String? goalName,
    double? goalTarget,
    double? goalSaved,
    String? goalDeadline,
  }) =>
      SalaryConfig(
        salary: salary ?? this.salary,
        payday: payday ?? this.payday,
        splits: splits ?? this.splits,
        goalName: goalName ?? this.goalName,
        goalTarget: goalTarget ?? this.goalTarget,
        goalSaved: goalSaved ?? this.goalSaved,
        goalDeadline: goalDeadline ?? this.goalDeadline,
      );
}

class StrictLog {
  StrictLog({
    required this.ts,
    required this.bucket,
    required this.overAmount,
    required this.reason,
  });

  final int ts;
  final String bucket;
  final int overAmount;
  final String reason;

  Map<String, dynamic> toMap() => {
        'ts': ts,
        'bucket': bucket,
        'overAmount': overAmount,
        'reason': reason,
      };

  factory StrictLog.fromMap(Map<String, dynamic> m) => StrictLog(
        ts: (m['ts'] is num) ? (m['ts'] as num).toInt() : 0,
        bucket: (m['bucket'] ?? '').toString(),
        overAmount: _clampAmount(m['overAmount'] ?? m['over_amount']),
        reason: sanitizeText(m['reason']?.toString(), 120),
      );

  Map<String, dynamic> toSupabaseRow() => {
        'ts': ts,
        'bucket': bucket,
        'over_amount': overAmount,
        'reason': reason,
      };
}

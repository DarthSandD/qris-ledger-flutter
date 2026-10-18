/// QRIS Ledger — pure-Dart logic (no Flutter imports).
///
/// Faithful port of the verified logic in
/// `~/workspace/qris-finance-app/app.js` + `tests/test_qris.py`:
/// CRC16 CCITT-FALSE, EMVCo TLV, sample-QRIS construction, salary-split /
/// bucket-status / ranking / unlock-sentence / pace / Strict-lock maths.
/// Same numbers, same sentences, same thresholds. Nothing here moves money,
/// logs in to a bank, or sends a payload anywhere.
library;

// ignore_for_file: constant_identifier_names, prefer_interpolation_to_compose_strings

// ---------------------------------------------------------------- constants

const List<String> cats = [
  'Makanan & Minuman',
  'Transport',
  'Belanja / Groceries',
  'Tagihan',
  'Hiburan',
  'Kesehatan',
  'Pendidikan',
  'Lainnya',
];
const List<String> CATS = cats;

/// Wallet / bank handoff targets. Names are functional labels the user needs
/// to pick a handoff target; they are not branding, logos, or endorsements.
const List<Map<String, String>> wallets = [
  {'name': 'GoPay', 'package': 'com.gojek.app'},
  {'name': 'OVO', 'package': 'ovo.id'},
  {'name': 'DANA', 'package': 'id.dana'},
  {'name': 'ShopeePay', 'package': 'com.shopee.id'},
  {'name': 'BCA Mobile', 'package': 'com.bca'},
  {'name': 'BRImo', 'package': 'com.bri.brimo'},
  {'name': "Livin' by Mandiri", 'package': 'com.bankmandiri.mandiri'},
  {'name': 'Jago', 'package': 'com.bankjago'},
  {'name': 'SeaBank', 'package': 'com.seabank'},
  {'name': 'LinkAja', 'package': 'com.telkom.linkaja'},
  {'name': 'Custom / Lainnya', 'package': ''},
];
const List<Map<String, String>> WALLETS = wallets;

const List<String> limitBuckets = ['Needs', 'Wants', 'Savings'];
const List<String> LIMIT_BUCKETS = limitBuckets;

/// Category -> limit-bucket mapping. Savings has no spend mapping: it is a
/// locked target, never counted as spent.
const Map<String, List<String>> limitCats = {
  'Needs': ['Tagihan', 'Belanja / Groceries', 'Transport', 'Kesehatan', 'Pendidikan'],
  'Wants': ['Makanan & Minuman', 'Hiburan', 'Lainnya'],
  'Savings': [],
};
const Map<String, List<String>> LIMIT_CATS = limitCats;

/// Functional package identifiers the native layer needs to match a
/// foreground app. Never displayed as branding.
const List<String> blockedPackages = [
  'com.gojek.app',
  'ovo.id',
  'id.dana',
  'com.shopee.id',
  'com.bca',
  'com.bri.brimo',
  'com.bankmandiri.mandiri',
  'com.bankjago',
  'com.seabank',
  'com.telkom.linkaja',
];
const List<String> BLOCKED_PACKAGES = blockedPackages;

const String strictOffSentence = 'Saya sadar saya mematikan Strict Mode';
const String STRICT_OFF_SENTENCE = strictOffSentence;

const int strictUnlockMinutes = 15;
const int strictCountdownSeconds = 10;

const List<String> unlockReasons = [
  'Kebutuhan mendesak',
  'Sudah direncanakan',
  'Saya akan kurangi besok',
  'Lainnya',
];

// ---------------------------------------------------------------- formatting

/// IDR with dot thousands grouping, e.g. `Rp 84.000`.
/// NBSP is intentionally NOT used here: the unlock sentence is compared after
/// NBSP-normalisation, and plain spaces keep typed input matching.
String formatIdr(num value) {
  final negative = value < 0;
  final digits = value.abs().round().toString();
  final parts = <String>[];
  var rest = digits;
  while (rest.length > 3) {
    parts.insert(0, rest.substring(rest.length - 3));
    rest = rest.substring(0, rest.length - 3);
  }
  parts.insert(0, rest);
  return '${negative ? '-Rp ' : 'Rp '}${parts.join('.')}';
}

/// Backwards-compatible alias (JS `fmt`).
String fmt(num value) => formatIdr(value);

// ---------------------------------------------------------------- CRC + TLV

/// CRC16 CCITT-FALSE (init 0xFFFF, poly 0x1021). Check value:
/// crc16('123456789') == '29B1'.
String crc16(String input) {
  var crc = 0xFFFF;
  for (var i = 0; i < input.length; i++) {
    crc ^= input.codeUnitAt(i) << 8;
    for (var j = 0; j < 8; j++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

String _tlv(String tag, String value) =>
    '$tag${value.length.toString().padLeft(2, '0')}$value';

/// Parse EMVCo TLV. Stops at the first truncated entry (same as JS).
Map<String, String> parseTLV(String input) {
  final out = <String, String>{};
  var i = 0;
  while (i + 4 <= input.length) {
    final tag = input.substring(i, i + 2);
    final len = int.tryParse(input.substring(i + 2, i + 4));
    if (len == null || i + 4 + len > input.length) break;
    out[tag] = input.substring(i + 4, i + 4 + len);
    i += 4 + len;
  }
  return out;
}

// ---------------------------------------------------------------- QRIS parse

class QrisParsed {
  QrisParsed({
    required this.raw,
    required this.crcValid,
    required this.calcCrc,
    required this.givenCrc,
    required this.merchantName,
    required this.city,
    required this.nmid,
    required this.guid,
    required this.merchantId,
    required this.mcc,
    required this.currency,
    required this.amount,
    required this.amountLocked,
    required this.isDynamic,
    required this.isStatic,
    required this.country,
    required this.postal,
    required this.bill,
    required this.store,
    required this.pointOfInitiation,
  });

  final String raw;
  final bool crcValid;
  final String calcCrc;
  final String givenCrc;
  final String merchantName;
  final String city;
  final String nmid;
  final String guid;
  final String merchantId;
  final String mcc;
  final String currency;
  final double? amount;
  final bool amountLocked;
  final bool isDynamic;
  final bool isStatic;
  final String country;
  final String postal;
  final String bill;
  final String store;
  final String pointOfInitiation;
}

/// Parse a QRIS payload. Throws [ArgumentError] on empty / too-short input
/// or a missing `6304` CRC tag — exactly like the JS `parseQRIS`.
QrisParsed parseQRIS(String rawInput) {
  final s = rawInput.trim();
  if (s.isEmpty) throw ArgumentError('String QRIS kosong');
  if (s.length < 20) throw ArgumentError('String QRIS terlalu pendek');
  final given = s.substring(s.length - 4);
  final body = s.substring(0, s.length - 4);
  if (!body.endsWith('6304')) {
    throw ArgumentError('Tag CRC (63) tidak ditemukan');
  }
  final calc = crc16(body);
  final t = parseTLV(body.substring(0, body.length - 4)); // exclude 6304
  final mai = parseTLV(t['26'] ?? '');
  final mai51 = parseTLV(t['51'] ?? '');
  final add = parseTLV(t['62'] ?? '');
  final amt = t['54'] != null ? double.tryParse(t['54']!) : null;
  return QrisParsed(
    raw: s,
    crcValid: calc == given.toUpperCase(),
    calcCrc: calc,
    givenCrc: given,
    merchantName: t['59'] ?? '',
    city: t['60'] ?? '',
    nmid: mai['01'] ?? mai51['01'] ?? '',
    guid: mai['00'] ?? mai51['00'] ?? '',
    merchantId: mai['02'] ?? mai51['02'] ?? '',
    mcc: t['52'] ?? '',
    currency: t['53'] ?? '',
    amount: amt,
    amountLocked: t.containsKey('54'),
    isDynamic: t['01'] == '12',
    isStatic: t['01'] == '11',
    country: t['58'] ?? '',
    postal: t['61'] ?? '',
    bill: add['01'] ?? '',
    store: add['03'] ?? '',
    pointOfInitiation: t['01'] ?? '',
  );
}

/// Build the canonical demo QRIS payload (same construction as JS).
/// Dynamic => amount 50000.00, point-of-initiation 12; static => 11, no 54.
String buildSampleQRIS([bool withAmount = true]) {
  final mai = _tlv('00', 'ID.CO.QRIS.WWW') +
      _tlv('01', 'ID1024312345678') +
      _tlv('02', '9360081400001234');
  var s = _tlv('00', '02') +
      _tlv('01', withAmount ? '12' : '11') +
      _tlv('26', mai) +
      _tlv('52', '5411') +
      _tlv('53', '360');
  if (withAmount) s += _tlv('54', '50000.00');
  s += _tlv('58', 'ID') +
      _tlv('59', 'WARUNG KOPI DARREN') +
      _tlv('60', 'JAKARTA') +
      _tlv('61', '12190') +
      _tlv('62', _tlv('01', 'INV-001') + _tlv('03', '001')) +
      '6304';
  return '$s${crc16(s)}';
}

// ---------------------------------------------------------------- buckets

String? bucketForCategory(String category) {
  for (final b in limitBuckets) {
    if ((limitCats[b] ?? []).contains(category)) return b;
  }
  return null;
}

class SplitValidation {
  SplitValidation({
    required this.splits,
    required this.sum,
    required this.valid,
    required this.error,
  });
  final Map<String, double> splits;
  final double sum;
  final bool valid;
  final String error;
}

double _toNum(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

/// Split must total exactly 100, each bucket 0–100.
SplitValidation validateSplit(Map<String, dynamic>? splits) {
  final s = <String, double>{};
  for (final b in limitBuckets) {
    s[b] = _toNum((splits ?? {})[b]);
  }
  final sum = s['Needs']! + s['Wants']! + s['Savings']!;
  final inRange = limitBuckets.every((b) => s[b]! >= 0 && s[b]! <= 100);
  final error = sum != 100
      ? 'Split harus total 100% (saat ini ${sum % 1 == 0 ? sum.toInt() : sum}%)'
      : (!inRange ? 'Tiap split harus 0–100%.' : '');
  return SplitValidation(
    splits: s,
    sum: sum,
    valid: sum == 100 && inRange,
    error: error,
  );
}

class BucketStatus {
  BucketStatus({
    required this.bucket,
    required this.limit,
    required this.spent,
    required this.remaining,
    required this.over,
    required this.pct,
    required this.status,
    required this.top3,
  });
  final String bucket;
  final int limit;
  final int spent;
  final int remaining;
  final int over;
  final double pct;
  final String status; // ok | warning | over | target
  final List<Map<String, dynamic>> top3; // {merchant, amount}

  Map<String, dynamic> toMap() => {
        'bucket': bucket,
        'limit': limit,
        'spent': spent,
        'remaining': remaining,
        'over': over,
        'pct': pct,
        'status': status,
        'top3': top3,
      };
}

/// Bucket status for the current month of [now].
/// Spent counts Paid only. Savings spent is always 0 (locked target).
/// [txs] are maps with keys: ts (epoch ms), amount, category, status.
List<BucketStatus> calcBucketStatus(
  double salary,
  Map<String, dynamic>? splits,
  List<Map<String, dynamic>>? txs,
  DateTime now,
) {
  final v = validateSplit(splits);
  final list = (txs ?? []).where((t) {
    if (t['status'] != 'Paid') return false;
    final ts = t['ts'];
    if (ts is! num) return false;
    final d = DateTime.fromMillisecondsSinceEpoch(ts.toInt());
    return d.year == now.year && d.month == now.month;
  }).toList();
  return limitBuckets.map((bucket) {
    final limit = (salary * v.splits[bucket]! / 100).round();
    var spent = 0;
    final inBucket = <Map<String, dynamic>>[];
    if (bucket != 'Savings') {
      for (final t in list) {
        if ((limitCats[bucket] ?? []).contains(t['category'])) {
          spent += _toNum(t['amount']).round();
          inBucket.add(t);
        }
      }
    }
    final over = spent - limit < 0 ? 0 : spent - limit;
    final pct = limit > 0
        ? spent / limit * 100
        : (spent > 0 ? double.infinity : 0);
    final status = bucket == 'Savings'
        ? 'target'
        : (pct >= 100 ? 'over' : (pct >= 80 ? 'warning' : 'ok'));
    inBucket.sort(
        (a, b) => _toNum(b['amount']).compareTo(_toNum(a['amount'])));
    final top3 = inBucket.take(3).map((t) => {
          'merchant': (t['merchant'] ?? '-').toString(),
          'amount': _toNum(t['amount']).round(),
        }).toList();
    return BucketStatus(
      bucket: bucket,
      limit: limit,
      spent: spent,
      remaining: limit - spent,
      over: over,
      pct: pct.toDouble(),
      status: status,
      top3: top3,
    );
  }).toList();
}

/// Over/warning buckets ranked most-over first: % desc, then Rp over desc.
/// Savings and buckets below 80% are excluded.
List<BucketStatus> rankOverBuckets(List<BucketStatus>? statuses) {
  final cand = (statuses ?? [])
      .where((s) => s.bucket != 'Savings' && s.pct >= 80)
      .toList();
  cand.sort((a, b) {
    if (b.pct != a.pct) return b.pct.compareTo(a.pct);
    return b.over.compareTo(a.over);
  });
  return cand;
}

/// Exact unlock sentence for the worst-over bucket.
String buildUnlockSentence(String bucket, num overAmount) =>
    'Saya sadar $bucket sudah lewat ${formatIdr(overAmount)} dan saya tetap memilih lanjut';

/// Exact match after trim only. Case-sensitive, amount must match exactly.
/// NBSP is normalised to a regular space first.
String _normUnlock(String? s) =>
    (s ?? '').trim().replaceAll('\u00A0', ' ');

bool validateUnlockInput(String? input, String? expected) =>
    _normUnlock(input) == _normUnlock(expected);

class PaceInfo {
  PaceInfo({
    required this.dayOfMonth,
    required this.daysInMonth,
    required this.pct,
    required this.elapsedPct,
    required this.elapsedPctRounded,
    required this.ahead,
  });
  final int dayOfMonth;
  final int daysInMonth;
  final double pct;
  final double elapsedPct;
  final int elapsedPctRounded;
  final bool ahead;
}

PaceInfo paceInfo(num dayOfMonth, num daysInMonth, num pct) {
  final day = dayOfMonth.toInt();
  final dim = daysInMonth.toInt() < 1 ? 1 : daysInMonth.toInt();
  final p = pct.toDouble();
  final elapsed = day / dim * 100;
  return PaceInfo(
    dayOfMonth: day,
    daysInMonth: dim,
    pct: p,
    elapsedPct: elapsed,
    elapsedPctRounded: elapsed.round(),
    ahead: p > elapsed,
  );
}

class StrictLockResult {
  StrictLockResult({required this.locked, required this.overBuckets});
  final bool locked;
  final List<BucketStatus> overBuckets;
}

/// Strict lock: enabled + at least one SELECTED bucket at >=100% + not in a
/// 15-minute unlock window. [strictCfg] shape:
/// `{enabled: bool, buckets: {Needs: bool, Wants: bool}}`.
StrictLockResult isStrictLocked(
  List<BucketStatus>? statuses,
  Map<String, dynamic>? strictCfg,
  int? unlockedUntilMs,
  int? nowMs,
) {
  final cfg = strictCfg ?? {};
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final buckets = (cfg['buckets'] as Map?) ?? {};
  final over = (statuses ?? [])
      .where((s) => buckets[s.bucket] == true && s.pct >= 100)
      .toList();
  final unlocked = (unlockedUntilMs ?? 0) > now;
  return StrictLockResult(
    locked: cfg['enabled'] == true && !unlocked && over.isNotEmpty,
    overBuckets: rankOverBuckets(over),
  );
}

/// Sanitise a raw strict config map (defaults: enabled false, both on).
Map<String, dynamic> sanitizeStrict(Map<String, dynamic>? raw) {
  final r = raw ?? {};
  final b = (r['buckets'] is Map) ? (r['buckets'] as Map) : {};
  return {
    'enabled': r['enabled'] == true,
    'buckets': {
      'Needs': b['Needs'] != false,
      'Wants': b['Wants'] != false,
    },
  };
}

// ---------------------------------------------------------------- salary

/// Accepts BOTH the new {Needs,Wants,Savings} shape and the legacy 4-bucket
/// {kebutuhan,keinginan,darurat,tujuan} shape (Savings = darurat + tujuan).
/// Returned splits are always the new 3-bucket shape.
Map<String, dynamic> normalizeSalaryConfig(Map<String, dynamic>? raw) {
  final r = raw ?? {};
  Map<String, int> splits;
  final rs = r['splits'];
  if (rs is Map) {
    if (rs.containsKey('Needs') ||
        rs.containsKey('Wants') ||
        rs.containsKey('Savings')) {
      splits = {
        'Needs': _toNum(rs['Needs']).toInt(),
        'Wants': _toNum(rs['Wants']).toInt(),
        'Savings': _toNum(rs['Savings']).toInt(),
      };
    } else if (rs.containsKey('kebutuhan') ||
        rs.containsKey('keinginan') ||
        rs.containsKey('darurat') ||
        rs.containsKey('tujuan')) {
      splits = {
        'Needs': _toNum(rs['kebutuhan']).toInt(),
        'Wants': _toNum(rs['keinginan']).toInt(),
        'Savings': _toNum(rs['darurat']).toInt() + _toNum(rs['tujuan']).toInt(),
      };
    } else {
      splits = {'Needs': 50, 'Wants': 30, 'Savings': 20};
    }
  } else {
    splits = {'Needs': 50, 'Wants': 30, 'Savings': 20};
  }
  var salary = _toNum(r['salary']);
  if (salary < 0) salary = 0;
  var payday = _toNum(r['payday']).toInt();
  if (payday < 1) payday = 1;
  if (payday > 31) payday = 31;
  final g = (r['goal'] is Map) ? (r['goal'] as Map) : {};
  var deadline = (g['deadline'] ?? '').toString();
  if (deadline.length > 10) deadline = deadline.substring(0, 10);
  if (deadline.isNotEmpty &&
      !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(deadline)) {
    deadline = '';
  }
  final goal = {
    'name': (g['name'] ?? '').toString().replaceAll('<', '‹'),
    'target': _toNum(g['target']) < 0 ? 0.0 : _toNum(g['target']),
    'saved': _toNum(g['saved']) < 0 ? 0.0 : _toNum(g['saved']),
    'deadline': deadline,
  };
  final v = validateSplit(
      splits.map((k, val) => MapEntry(k, val.toDouble())));
  return {
    'data': {
      'salary': salary,
      'payday': payday,
      'splits': v.splits.map((k, val) => MapEntry(k, val.toInt())),
      'goal': goal,
    },
    'valid': v.valid,
    'error': v.error,
  };
}

int monthsLeft(String? deadline, [DateTime? now]) {
  if (deadline == null || deadline.isEmpty) return 0;
  final d = DateTime.tryParse('${deadline}T00:00:00');
  if (d == null) return 0;
  final n = now ?? DateTime.now();
  final n0 = DateTime(n.year, n.month, n.day);
  if (d.isBefore(n0)) return 0;
  return (d.year - n0.year) * 12 + (d.month - n0.month) + 1;
}

int requiredMonthly(num target, num saved, String? deadline, [DateTime? now]) {
  final need = (target - (saved < 0 ? 0 : saved)) < 0
      ? 0.0
      : (target - (saved < 0 ? 0 : saved)).toDouble();
  final m = monthsLeft(deadline, now) < 1 ? 1 : monthsLeft(deadline, now);
  return (need / m).round();
}

/// Pace of total spending vs salary for the current month.
Map<String, dynamic> calcPace(num spent, num salary, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final daysInMonth = DateTime(n.year, n.month + 1, 0).day;
  final day = n.day;
  final daysLeft = (daysInMonth - day + 1) < 1 ? 1 : (daysInMonth - day + 1);
  final remaining = (salary - spent) < 0 ? 0.0 : (salary - spent).toDouble();
  final elapsedRatio = day / daysInMonth;
  final spentRatio = salary > 0 ? spent / salary : 0.0;
  return {
    'daysElapsed': day,
    'daysInMonth': daysInMonth,
    'daysLeft': daysLeft,
    'remaining': remaining.round(),
    'dailyBudgetLeft': (remaining / daysLeft).round(),
    'elapsedRatio': elapsedRatio,
    'spentRatio': spentRatio,
    'overPace': spentRatio > elapsedRatio,
  };
}

bool isPaydayWindow(DateTime now, int payday) {
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
  var eff = payday < 1 ? 1 : payday;
  if (eff > daysInMonth) eff = daysInMonth;
  final diff = now.day - eff;
  return diff >= 0 && diff <= 2;
}

/// Top-3 categories + small-transaction leaks for the current month.
Map<String, dynamic> calcLeaks(
    List<Map<String, dynamic>>? txs, DateTime now) {
  final list = (txs ?? []).where((t) {
    if (t['status'] != 'Paid') return false;
    final ts = t['ts'];
    if (ts is! num) return false;
    final d = DateTime.fromMillisecondsSinceEpoch(ts.toInt());
    return d.year == now.year && d.month == now.month;
  }).toList();
  final byCat = <String, double>{};
  for (final t in list) {
    final c = (t['category'] ?? 'Lainnya').toString();
    byCat[c] = (byCat[c] ?? 0) + _toNum(t['amount']);
  }
  final entries = byCat.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final top3 = entries.take(3).map((e) => {
        'category': e.key,
        'total': e.value.round(),
      }).toList();
  final small = list.where((t) => _toNum(t['amount']) < 50000).toList();
  return {
    'top3': top3,
    'smallCount': small.length,
    'smallTotal':
        small.fold(0, (a, t) => a + _toNum(t['amount']).round()),
    'monthTotal': list.fold(0, (a, t) => a + _toNum(t['amount']).round()),
  };
}

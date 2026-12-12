/// Cara mencatat (capture modes) - pure-Dart logic, no Flutter imports.
///
/// Two modes, chosen by the user at first setup and changeable anytime:
/// * [CaptureMode.scanFirst] "Scan Dulu" (default, no extra permission):
///   scan in Saku, pocket check before paying, handoff to the wallet,
///   record waits as Pending, one tap "Sudah bayar?" on return.
/// * [CaptureMode.automatic] "Otomatis" (opt-in): Saku reads payment
///   success notifications from apps the user picked and logs them.
///
/// Never: screen recording, reading payment screens, SMS reading.
/// The notification parser here is the canonical, unit-tested logic;
/// the Kotlin listener mirrors it on-device and queues ONLY parsed
/// fields (amount, merchant, source app, time). Raw notification text
/// is never stored or uploaded, on either side.
library;

import 'format/rupiah.dart';
import 'models.dart';
import 'qris_parser.dart';

enum CaptureMode {
  scanFirst('scan'),
  automatic('otomatis');

  const CaptureMode(this.wire);
  final String wire;

  String get label => this == CaptureMode.scanFirst ? 'Scan Dulu' : 'Otomatis';

  static CaptureMode fromWire(String? raw) => raw == CaptureMode.automatic.wire
      ? CaptureMode.automatic
      : CaptureMode.scanFirst;
}

/// Pending records expire uncounted after 24 hours (marked Cancelled,
/// auditable in Riwayat, never counted in any total).
const int pendingExpiryMs = 24 * 60 * 60 * 1000;

/// Fallback reminder for an unanswered pending record: 10 minutes.
const int pendingReminderDelayMs = 10 * 60 * 1000;

/// A payment notification may confirm a pending record created at most
/// this long before it (amount + merchant must also match).
const int dedupWindowMs = 2 * 60 * 60 * 1000;

bool isPendingExpired(Transaction tx, int nowMs) =>
    tx.status == 'Pending' && nowMs - tx.ts >= pendingExpiryMs;

/// Pending records that are still fresh (not expired), newest first.
List<Transaction> freshPending(List<Transaction> txs, int nowMs) => txs
    .where((t) => t.status == 'Pending' && !isPendingExpired(t, nowMs))
    .toList()
  ..sort((a, b) => b.ts.compareTo(a.ts));

/// The pending record the "Sudah bayar?" sheet should ask about on
/// return: the newest fresh one, or null. Records the user already
/// answered "Nanti" for in this session are skipped by the caller.
Transaction? nextPendingToAsk(
  List<Transaction> txs,
  int nowMs, {
  Set<String> snoozedIds = const {},
}) {
  for (final t in freshPending(txs, nowMs)) {
    if (!snoozedIds.contains(t.id)) return t;
  }
  return null;
}

// ------------------------------------------------------------ impulse check

/// Pre-payment facts for the scan confirm sheet. Facts, no guilt copy.
class ImpulseCheck {
  const ImpulseCheck({
    required this.bucketLabel,
    required this.pocketRemainingAfter,
    required this.todayTotalAfter,
    required this.purchaseNumberToday,
  });

  /// Bahasa pocket label, e.g. "Keinginan". Empty when no pocket applies.
  final String bucketLabel;

  /// Pocket remaining after this purchase (may be negative). Null when
  /// salary is not set up yet, so no pocket maths exists to show.
  final int? pocketRemainingAfter;

  /// Today's Paid total including this purchase.
  final int todayTotalAfter;

  /// 1-based count of today's purchases including this one.
  final int purchaseNumberToday;

  String get todayLine => 'Hari ini sudah ${formatIdr(todayTotalAfter)}. '
      'Ini pembelian ke-$purchaseNumberToday.';

  String? get pocketLine => pocketRemainingAfter == null
      ? null
      : 'Kantong $bucketLabel: sisa ${formatIdr(pocketRemainingAfter!)} '
          'setelah ini';
}

const _bucketLabelsId = {
  'Needs': 'Kebutuhan',
  'Wants': 'Keinginan',
  'Savings': 'Tabungan',
};

ImpulseCheck impulseCheck({
  required List<Transaction> txs,
  required String category,
  required int amount,
  required List<BucketStatus> statuses,
  required bool hasSalary,
  DateTime? now,
}) {
  final n = now ?? DateTime.now();
  var todayTotal = 0;
  var todayCount = 0;
  for (final t in txs) {
    if (t.status != 'Paid') continue;
    final d = DateTime.fromMillisecondsSinceEpoch(t.ts);
    if (d.year == n.year && d.month == n.month && d.day == n.day) {
      todayTotal += t.amount;
      todayCount++;
    }
  }
  final bucket = bucketForCategory(category);
  int? remainingAfter;
  if (hasSalary && bucket != null && bucket != 'Savings') {
    for (final s in statuses) {
      if (s.bucket == bucket) {
        remainingAfter = s.remaining - amount;
        break;
      }
    }
  }
  return ImpulseCheck(
    bucketLabel: _bucketLabelsId[bucket] ?? '',
    pocketRemainingAfter: remainingAfter,
    todayTotalAfter: todayTotal + amount,
    purchaseNumberToday: todayCount + 1,
  );
}

// ------------------------------------------------- notification parsing

/// Parsed fields from one payment-success notification. This is ALL
/// that ever leaves the parser: no raw title, no raw body.
class ParsedPayment {
  const ParsedPayment({
    required this.amount,
    required this.merchant,
    required this.sourceApp,
    required this.packageName,
    required this.ts,
  });

  final int amount;
  final String merchant;
  final String sourceApp;
  final String packageName;
  final int ts;

  Map<String, dynamic> toMap() => {
        'amount': amount,
        'merchant': merchant,
        'sourceApp': sourceApp,
        'packageName': packageName,
        'ts': ts,
      };

  factory ParsedPayment.fromMap(Map<String, dynamic> m) => ParsedPayment(
        amount: (m['amount'] as num?)?.toInt() ?? 0,
        merchant: sanitizeText(m['merchant']?.toString(), 120, '-'),
        sourceApp: sanitizeText(m['sourceApp']?.toString(), 40),
        packageName: (m['packageName'] ?? '').toString(),
        ts: (m['ts'] as num?)?.toInt() ?? 0,
      );
}

/// Words that mean "this notification is NOT a payment the user made".
/// Checked first, before any amount is read: OTP, promos, top-ups,
/// incoming transfers, refunds, failures, balance info.
const _rejectWords = [
  'otp',
  'kode verifikasi',
  'jangan bagikan',
  'promo',
  'diskon',
  'cashback',
  'top up',
  'topup',
  'isi saldo',
  'transfer masuk',
  'dana masuk',
  'uang masuk',
  'kamu menerima',
  'anda menerima',
  'refund',
  'pengembalian dana',
  'gagal',
  'dibatalkan',
  'saldo kamu',
  'saldo anda',
  'sisa saldo',
  'tagihan',
  'jatuh tempo',
  'pengingat',
];

/// Words that mean "a payment succeeded". At least one must be present.
const _successWords = [
  'pembayaran berhasil',
  'pembayaran sukses',
  'transaksi berhasil',
  'transaksi sukses',
  'berhasil dibayar',
  'telah dibayar',
  'pembayaran qris',
  'qris berhasil',
  'payment successful',
  'payment success',
  'berhasil membayar',
  'pembayaran sebesar',
  'kamu membayar',
  'anda membayar',
];

final _amountPattern = RegExp(
  r'(?:rp|idr)\s*\.?\s*([0-9]{1,3}(?:[.,][0-9]{3})+|[0-9]+)(?:[.,][0-9]{2})?',
  caseSensitive: false,
);

/// Extracts a whole-Rupiah amount from notification text.
/// "Rp28.000" -> 28000, "Rp 28.000" -> 28000, "IDR 1.250.000" -> 1250000,
/// "Rp28.000,00" -> 28000, "Rp28000" -> 28000. Null when absent or zero.
int? parseNotificationAmount(String text) {
  final m = _amountPattern.firstMatch(text);
  if (m == null) return null;
  final digits = m.group(1)!.replaceAll(RegExp(r'[.,]'), '');
  final value = int.tryParse(digits) ?? 0;
  return value > 0 ? value : null;
}

String _cleanMerchant(String raw) {
  var s = raw.trim();
  // Cut trailing clauses that are not part of the merchant name.
  for (final cut in [
    ' sebesar',
    ' senilai',
    ' pada ',
    ' tanggal',
    ' ref',
    ' id ',
    ' berhasil',
    ' sukses',
    '.',
    ','
  ]) {
    final i = s.toLowerCase().indexOf(cut);
    if (i > 0) s = s.substring(0, i);
  }
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length > 60) s = s.substring(0, 60).trim();
  return s;
}

final _merchantPatterns = [
  RegExp(
      r'(?:pembayaran|transaksi|bayar)(?:\s+qris)?(?:\s+berhasil)?\s+(?:di|ke|kepada)\s+(.+)',
      caseSensitive: false),
  RegExp(
      r'(?:di|ke|kepada)\s+([A-Za-z0-9&.\- ]{2,60}?)(?:\s+sebesar|\s+senilai|\s+pada|\.|,|$)',
      caseSensitive: false),
  RegExp(r'(?:merchant|toko|penjual)\s*[:\-]?\s+(.+)', caseSensitive: false),
];

String? _extractMerchant(String text) {
  for (final p in _merchantPatterns) {
    final m = p.firstMatch(text);
    if (m != null) {
      final name = _cleanMerchant(m.group(1) ?? '');
      // Reject captures that are really amounts or filler.
      if (name.length >= 2 &&
          !RegExp(r'^(rp|idr|[0-9])', caseSensitive: false).hasMatch(name)) {
        return name;
      }
    }
  }
  return null;
}

/// Parses one notification into a [ParsedPayment], or null when it is
/// not a payment-success notification from a selected app. [title],
/// [text] and [bigText] are read in memory only and never returned,
/// stored, or logged by this function.
ParsedPayment? parsePaymentNotification({
  required String packageName,
  required String sourceApp,
  required String title,
  required String text,
  String bigText = '',
  required int ts,
}) {
  final combined = '$title $text $bigText'.trim();
  if (combined.isEmpty) return null;
  final lower = combined.toLowerCase();
  for (final w in _rejectWords) {
    if (lower.contains(w)) return null;
  }
  var success = false;
  for (final w in _successWords) {
    if (lower.contains(w)) {
      success = true;
      break;
    }
  }
  if (!success) return null;
  final amount = parseNotificationAmount(combined);
  if (amount == null) return null;
  final merchant = _extractMerchant(combined) ?? 'Pembayaran $sourceApp';
  return ParsedPayment(
    amount: amount,
    merchant: sanitizeText(merchant, 120, 'Pembayaran $sourceApp'),
    sourceApp: sourceApp,
    packageName: packageName,
    ts: ts,
  );
}

/// Category guess for an auto-logged payment, from merchant keywords.
/// Falls back to 'Lainnya' (Keinginan pocket), always editable later.
String guessCategory(String merchant) {
  final m = merchant.toLowerCase();
  bool has(List<String> words) => words.any(m.contains);
  if (has([
    'kopi',
    'coffee',
    'resto',
    'makan',
    'warung',
    'bakso',
    'mie',
    'ayam',
    'burger',
    'pizza',
    'sushi',
    'cafe',
    'kafe',
    'kenangan',
    'starbucks',
    'janji jiwa',
    'fore',
    'chatime',
    'mixue'
  ])) {
    return 'Makanan & Minuman';
  }
  if (has([
    'gojek',
    'grab',
    'pertamina',
    'spbu',
    'parkir',
    'tol',
    'krl',
    'mrt',
    'transjakarta',
    'bensin'
  ])) {
    return 'Transport';
  }
  if (has([
    'indomaret',
    'alfamart',
    'superindo',
    'hypermart',
    'tokopedia',
    'shopee',
    'lazada',
    'blibli',
    'pasar',
    'supermarket',
    'minimarket'
  ])) {
    return 'Belanja / Groceries';
  }
  if (has([
    'pln',
    'pdam',
    'telkom',
    'indihome',
    'telkomsel',
    'pulsa',
    'listrik',
    'internet'
  ])) {
    return 'Tagihan';
  }
  if (has(['bioskop', 'cgv', 'xxi', 'netflix', 'spotify', 'game', 'steam'])) {
    return 'Hiburan';
  }
  if (has(['apotek', 'klinik', 'rumah sakit', 'halodoc', 'kimia farma'])) {
    return 'Kesehatan';
  }
  return 'Lainnya';
}

// ---------------------------------------------------------------- dedup

String normalizeMerchant(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool merchantsMatch(String a, String b) {
  final na = normalizeMerchant(a);
  final nb = normalizeMerchant(b);
  if (na.isEmpty || nb.isEmpty) return false;
  if (na == nb || na.contains(nb) || nb.contains(na)) return true;
  final tokensA = na.split(' ').where((t) => t.length > 2).toSet();
  final tokensB = nb.split(' ').where((t) => t.length > 2).toSet();
  if (tokensA.isEmpty || tokensB.isEmpty) return false;
  final shared = tokensA.intersection(tokensB).length;
  return shared >= 1 && shared / tokensA.length >= 0.5;
}

/// Finds the pending record a payment notification confirms, if any:
/// same amount, matching merchant, created within [dedupWindowMs]
/// before the notification. Returns null when the payment is new and
/// should become its own entry. Exactly one entry per payment.
Transaction? findPendingMatch(
  List<Transaction> txs,
  ParsedPayment payment,
) {
  Transaction? best;
  for (final t in txs) {
    if (t.status != 'Pending') continue;
    if (t.amount != payment.amount) continue;
    final age = payment.ts - t.ts;
    if (age < 0 || age > dedupWindowMs) continue;
    if (!merchantsMatch(t.merchant, payment.merchant)) continue;
    if (best == null || t.ts > best.ts) best = t;
  }
  return best;
}

/// True when an identical auto payment was already logged (listener
/// re-delivery, app restart re-drain): same amount, merchant, source
/// app, within 10 minutes. Guards against double-counting.
bool alreadyLogged(List<Transaction> txs, ParsedPayment payment) {
  for (final t in txs) {
    if (t.source != 'auto') continue;
    if (t.amount != payment.amount) continue;
    if (t.sourceApp != payment.sourceApp) continue;
    if ((payment.ts - t.ts).abs() > 10 * 60 * 1000) continue;
    if (merchantsMatch(t.merchant, payment.merchant)) return true;
  }
  return false;
}

// ------------------------------------------------------------ reminders

/// Daily pocket cap: monthly limit spread over the days in the month.
int dailyCap(int monthlyLimit, DateTime now) {
  if (monthlyLimit <= 0) return 0;
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
  return (monthlyLimit / daysInMonth).round();
}

/// Highest heads-up level crossed today: 0, 80, or 100 (percent of cap).
int capLevelCrossed(int todaySpent, int cap) {
  if (cap <= 0) return 0;
  final pct = todaySpent / cap * 100;
  if (pct >= 100) return 100;
  if (pct >= 80) return 80;
  return 0;
}

/// Levels that still need a heads-up today, given what already fired.
/// Max two a day: 80 once, 100 once. Crossing straight past 100 fires
/// only the 100 heads-up, never both back to back.
List<int> capHeadsUpsDue({
  required int todaySpent,
  required int cap,
  required Set<int> alreadyFiredToday,
}) {
  final level = capLevelCrossed(todaySpent, cap);
  if (level == 0) return const [];
  if (alreadyFiredToday.contains(level)) return const [];
  return [level];
}

String capHeadsUpText({
  required String bucketLabel,
  required int level,
  required int todaySpent,
  required int cap,
}) {
  if (level >= 100) {
    return 'Kantong $bucketLabel hari ini sudah ${formatIdr(todaySpent)}, '
        'lewat batas harian ${formatIdr(cap)}. Besok mulai lagi dari awal.';
  }
  return 'Kantong $bucketLabel hari ini sudah ${formatIdr(todaySpent)} '
      'dari batas harian ${formatIdr(cap)}. Masih ada ruang, pelan-pelan saja.';
}

/// One evening recap line: total today, biggest spend, pocket status.
String eveningRecapText({
  required List<Transaction> txs,
  required List<BucketStatus> statuses,
  DateTime? now,
}) {
  final n = now ?? DateTime.now();
  final today = txs.where((t) {
    if (t.status != 'Paid') return false;
    final d = DateTime.fromMillisecondsSinceEpoch(t.ts);
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }).toList();
  if (today.isEmpty) {
    return 'Hari ini belum ada pengeluaran tercatat. Kantongmu utuh.';
  }
  final total = today.fold(0, (a, t) => a + t.amount);
  today.sort((a, b) => b.amount.compareTo(a.amount));
  final biggest = today.first;
  BucketStatus? wants;
  for (final s in statuses) {
    if (s.bucket == 'Wants') wants = s;
  }
  final pocket = wants == null
      ? ''
      : wants.remaining >= 0
          ? ' Kantong Keinginan sisa ${formatIdr(wants.remaining)}.'
          : ' Kantong Keinginan lewat ${formatIdr(wants.over)} bulan ini.';
  return 'Hari ini ${formatIdr(total)}. Terbesar: ${biggest.merchant} '
      '${formatIdr(biggest.amount)}.$pocket';
}

/// Weekly pattern note for Insights (never a notification): the most
/// repeated merchant of the last 7 days, when it repeats 3+ times.
/// Facts, no shaming. Null when there is no clear pattern.
String? weeklyPatternNote(List<Transaction> txs, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final since = n.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
  final byMerchant = <String, List<Transaction>>{};
  for (final t in txs) {
    if (t.status != 'Paid' || t.ts < since) continue;
    byMerchant.putIfAbsent(normalizeMerchant(t.merchant), () => []).add(t);
  }
  MapEntry<String, List<Transaction>>? best;
  for (final e in byMerchant.entries) {
    if (e.value.length < 3) continue;
    if (best == null || e.value.length > best.value.length) best = e;
  }
  if (best == null) return null;
  final total = best.value.fold(0, (a, t) => a + t.amount);
  final name = best.value.first.merchant;
  return '$name ${best.value.length} kali minggu ini, ${formatIdr(total)}.';
}

/// Re-export so callers formatting amounts in capture copy share the
/// one grouping logic.
String formatCaptureIdr(int value) => formatIdr(value);

/// Whole-Rupiah parse shared with amount fields (see format/rupiah.dart).
int parseCaptureRupiah(String s) => parseRupiah(s);

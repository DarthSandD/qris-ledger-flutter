/// App state + Hive persistence + Supabase sync orchestration.
///
/// Hive is the source of truth for the UI. Every Hive write marks the row
/// dirty with `updated_at = now`. Sync (when configured + authed + online)
/// pushes dirty rows and pulls remote rows newer than `last_sync`,
/// last-write-wins by `updated_at`. All Supabase calls go through
/// [SupabaseService]; this file never touches Supabase directly except via
/// that service.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'capture.dart';
import 'models.dart';
import 'native.dart';
import 'qris_parser.dart';
import 'services/supabase_service.dart';

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  late Box _txBox;
  late Box _salaryBox;
  late Box _strictBox;
  late Box _logBox;
  late Box _metaBox;

  /// Nullable on purpose: SharedPreferences is used for exactly one flag
  /// (hideAmounts). If the prefs plugin ever fails (e.g. the 2026-10-18
  /// Pigeon-JNI / R8 NoSuchMethodError), init falls back to the Hive meta
  /// box instead of failing app startup.
  SharedPreferences? _prefs;
  bool _prefsAvailable = true;
  final _secure = const FlutterSecureStorage();

  bool _ready = false;
  bool get ready => _ready;

  List<Transaction> transactions = [];
  SalaryConfig salary = SalaryConfig.defaults();
  Map<String, dynamic> strictCfg = sanitizeStrict(null);
  int unlockedUntilMs = 0;
  List<StrictLog> strictLogs = [];
  bool amountsHidden = false;
  bool autofillEnabled = false;
  // Cara mencatat (capture modes). Default Scan Dulu; Otomatis is
  // opt-in at first setup or in Settings. See lib/capture.dart.
  CaptureMode captureMode = CaptureMode.scanFirst;
  Set<String> autoWalletPackages = {};
  bool captureChoiceSeen = false;
  bool pinSet = false;
  String deviceId = '';
  SyncStatus syncStatus = SyncStatus.localOnly;
  int lastSyncMs = 0;

  // ------------------------------------------------------------ lifecycle

  Future<void> init() async {
    await Hive.initFlutter();
    _txBox = await Hive.openBox('transactions');
    _salaryBox = await Hive.openBox('salary');
    _strictBox = await Hive.openBox('strict');
    _logBox = await Hive.openBox('strictLogs');
    _metaBox = await Hive.openBox('meta');
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      // Prefs plugin unavailable — Hive fallback (see _readHideAmounts)
      // covers the one flag kept there. Never fail startup over this.
      _prefsAvailable = false;
      _prefs = null;
    }

    deviceId = (_metaBox.get('deviceId') as String?) ?? '';
    if (deviceId.isEmpty) {
      deviceId =
          'dev_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1 << 32)}';
      await _metaBox.put('deviceId', deviceId);
    }
    lastSyncMs = (_metaBox.get('lastSyncMs') as int?) ?? 0;

    _reloadFromHive();
    amountsHidden = _readHideAmounts();
    autofillEnabled = _readAutofillEnabled();
    captureMode = CaptureMode.fromWire(_readMetaString('captureMode'));
    autoWalletPackages = _readMetaStringList('autoWalletPackages').toSet();
    captureChoiceSeen = _readMetaBool('captureChoiceSeen');
    pinSet = (await _secure.read(key: 'qris_pin_hash')) != null;
    unlockedUntilMs = (_strictBox.get('unlockedUntil') as int?) ?? 0;

    _ready = true;
    notifyListeners();
    await refreshSyncStatus();
    await _pushStrictStateToNative();
    // Cara mencatat: expire stale pending, push config to the native
    // listener, drain any auto payments queued while the app was
    // dead, and refresh the reminder snapshots. All fail-safe.
    await expirePending();
    await _pushCaptureConfigToNative();
    await drainAutoPayments();
    await _pushCaptureSnapshot();
  }

  void _reloadFromHive() {
    transactions = _txBox.values
        .whereType<Map>()
        .map((m) => Transaction.fromMap(
            Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => b.ts.compareTo(a.ts));
    final salaryMap = _salaryBox.get('config');
    if (salaryMap is Map) {
      salary = SalaryConfig.fromMap(Map<String, dynamic>.from(salaryMap));
    }
    final strictMap = _strictBox.get('config');
    if (strictMap is Map) {
      strictCfg = sanitizeStrict(Map<String, dynamic>.from(strictMap));
    }
    strictLogs = _logBox.values
        .whereType<Map>()
        .map((m) => StrictLog.fromMap(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => b.ts.compareTo(a.ts));
  }

  Future<void> _persistTx(Transaction tx) async {
    await _txBox.put(tx.id, tx.toMap());
  }

  // ------------------------------------------------------------ derived

  List<BucketStatus> bucketStatuses([DateTime? now]) =>
      calcBucketStatus(
        salary.salary,
        salary.splits.map((k, v) => MapEntry(k, v.toDouble())),
        transactions.map((t) => t.toTxMap()).toList(),
        now ?? DateTime.now(),
      );

  StrictLockResult strictLock([DateTime? now]) {
    final n = now ?? DateTime.now();
    return isStrictLocked(
      bucketStatuses(n),
      strictCfg,
      unlockedUntilMs,
      n.millisecondsSinceEpoch,
    );
  }

  bool get strictLockedNow => strictLock().locked;

  int get monthPaidTotal {
    final now = DateTime.now();
    return transactions
        .where((t) =>
            t.status == 'Paid' &&
            DateTime.fromMillisecondsSinceEpoch(t.ts).year == now.year &&
            DateTime.fromMillisecondsSinceEpoch(t.ts).month == now.month)
        .fold(0, (a, t) => a + t.amount);
  }

  int get todayPaidTotal {
    final now = DateTime.now();
    return transactions.where((t) {
      if (t.status != 'Paid') return false;
      final d = DateTime.fromMillisecondsSinceEpoch(t.ts);
      return d.year == now.year && d.month == now.month && d.day == now.day;
    }).fold(0, (a, t) => a + t.amount);
  }

  // ------------------------------------------------------------ mutations

  Future<void> addTransaction(Transaction tx) async {
    final stamped = tx.copyWith(
      deviceId: deviceId,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      dirty: true,
    );
    await _persistTx(stamped);
    _reloadFromHive();
    notifyListeners();
    await _pushStrictStateToNative();
    if (stamped.status == 'Pending') {
      // Fallback "Sudah bayar?" reminder in 10 minutes. Cancelled the
      // moment the record is answered, confirmed by Otomatis, or
      // expires. In Otomatis mode the notification usually confirms
      // first and this never fires.
      await NativeBridge.schedulePendingReminder(
        txId: stamped.id,
        merchant: stamped.merchant,
        amount: stamped.amount,
        delayMs: pendingReminderDelayMs,
      );
    }
    if (stamped.status == 'Paid') {
      await checkDailyCapReminders();
    }
    await _pushCaptureSnapshot();
    unawaited(sync());
  }

  Future<void> updateTransaction(Transaction tx) async {
    final stamped = tx.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      dirty: true,
    );
    await _persistTx(stamped);
    _reloadFromHive();
    notifyListeners();
    await _pushStrictStateToNative();
    if (stamped.status != 'Pending') {
      await NativeBridge.cancelPendingReminder(stamped.id);
    }
    if (stamped.status == 'Paid') {
      await checkDailyCapReminders();
    }
    await _pushCaptureSnapshot();
    unawaited(sync());
  }

  Future<void> deleteTransaction(String id) async {
    await _txBox.delete(id);
    _reloadFromHive();
    notifyListeners();
    await NativeBridge.cancelPendingReminder(id);
    await _pushStrictStateToNative();
    await _pushCaptureSnapshot();
    unawaited(sync());
  }

  Future<void> saveSalary(SalaryConfig cfg) async {
    salary = cfg;
    await _salaryBox.put('config', cfg.toMap());
    await _metaBox.put('salaryDirty', true);
    await _metaBox.put(
        'salaryUpdatedAt', DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
    await _pushStrictStateToNative();
    unawaited(sync());
  }

  Future<void> saveStrictCfg(Map<String, dynamic> cfg) async {
    strictCfg = sanitizeStrict(cfg);
    await _strictBox.put('config', strictCfg);
    notifyListeners();
    await _pushStrictStateToNative();
    unawaited(sync());
  }

  Future<void> setUnlockedUntil(int ms) async {
    unlockedUntilMs = ms;
    await _strictBox.put('unlockedUntil', ms);
    notifyListeners();
    await _pushStrictStateToNative();
  }

  Future<void> addStrictLog(StrictLog log) async {
    strictLogs = [log, ...strictLogs].take(50).toList();
    await _logBox.clear();
    for (var i = 0; i < strictLogs.length; i++) {
      await _logBox.put(i, strictLogs[i].toMap());
    }
    await _metaBox.put('strictLogsDirty', true);
    notifyListeners();
    unawaited(sync());
  }

  Future<void> toggleHideAmounts() async {
    amountsHidden = !amountsHidden;
    await _writeHideAmounts(amountsHidden);
    notifyListeners();
  }

  /// hideAmounts lives in SharedPreferences when the plugin works; falls
  /// back to the Hive meta box if prefs failed at init or throws at
  /// read/write time. A prefs failure must never break the app.
  bool _readHideAmounts() {
    if (_prefsAvailable && _prefs != null) {
      try {
        return _prefs!.getBool('hideAmounts') ?? false;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    return (_metaBox.get('hideAmounts') as bool?) ?? false;
  }

  Future<void> _writeHideAmounts(bool value) async {
    if (_prefsAvailable && _prefs != null) {
      try {
        await _prefs!.setBool('hideAmounts', value);
        return;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    await _metaBox.put('hideAmounts', value);
  }

  // ------------------------------------------------- Bantu Isi (opt-in)

  /// Pilihan pengguna untuk Bantu Isi Nominal (helper Aksesibilitas).
  /// Default MATI. Disimpan persis seperti hideAmounts: SharedPreferences
  /// bila plugin sehat, kotak meta Hive sebagai cadangan. Ini hanya
  /// preferensi di perangkat; mengaktifkannya tidak memberi izin apa
  /// pun — izin Aksesibilitas tetap diberikan pengguna di Pengaturan
  /// sistem, dan setiap pengisian tetap butuh konfirmasi handoff.
  bool _readAutofillEnabled() {
    if (_prefsAvailable && _prefs != null) {
      try {
        return _prefs!.getBool('autofillEnabled') ?? false;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    return (_metaBox.get('autofillEnabled') as bool?) ?? false;
  }

  Future<void> setAutofillEnabled(bool value) async {
    autofillEnabled = value;
    if (_prefsAvailable && _prefs != null) {
      try {
        await _prefs!.setBool('autofillEnabled', value);
        notifyListeners();
        return;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    await _metaBox.put('autofillEnabled', value);
    notifyListeners();
  }

  String displayAmt(num n) =>
      amountsHidden ? 'Rp ••••••' : formatIdr(n);


  // ------------------------------------------------- Cara mencatat

  // Generic meta prefs with the same prefs-primary, Hive-fallback
  // pattern as hideAmounts: a prefs-plugin failure never breaks the app.
  bool _readMetaBool(String key) {
    if (_prefsAvailable && _prefs != null) {
      try {
        final v = _prefs!.getBool(key);
        if (v != null) return v;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    return (_metaBox.get(key) as bool?) ?? false;
  }

  String? _readMetaString(String key) {
    if (_prefsAvailable && _prefs != null) {
      try {
        final v = _prefs!.getString(key);
        if (v != null) return v;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    return _metaBox.get(key) as String?;
  }

  List<String> _readMetaStringList(String key) {
    if (_prefsAvailable && _prefs != null) {
      try {
        final v = _prefs!.getStringList(key);
        if (v != null) return v;
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    final raw = _metaBox.get(key);
    if (raw is List) return raw.map((e) => e.toString()).toList();
    return const [];
  }

  Future<void> _writeMeta(String key, Object value) async {
    // Write both backends; either can answer on read.
    if (_prefsAvailable && _prefs != null) {
      try {
        if (value is bool) await _prefs!.setBool(key, value);
        if (value is String) await _prefs!.setString(key, value);
        if (value is List<String>) {
          await _prefs!.setStringList(key, value);
        }
      } catch (_) {
        _prefsAvailable = false;
      }
    }
    await _metaBox.put(key, value);
  }

  /// Persist the capture-mode choice (first setup or Settings) and
  /// push it to the native listener immediately.
  Future<void> setCaptureMode(CaptureMode mode) async {
    captureMode = mode;
    captureChoiceSeen = true;
    await _writeMeta('captureMode', mode.wire);
    await _writeMeta('captureChoiceSeen', true);
    await _pushCaptureConfigToNative();
    notifyListeners();
  }

  /// Mark the one-time choice as seen without changing the mode
  /// (existing users who skip the post-update prompt stay Scan Dulu).
  Future<void> markCaptureChoiceSeen() async {
    captureChoiceSeen = true;
    await _writeMeta('captureChoiceSeen', true);
    notifyListeners();
  }

  Future<void> setAutoWalletPackages(Set<String> packages) async {
    autoWalletPackages = packages;
    await _writeMeta('autoWalletPackages', packages.toList());
    await _pushCaptureConfigToNative();
    notifyListeners();
  }

  Future<void> _pushCaptureConfigToNative() async {
    await NativeBridge.setCaptureConfig(
      mode: captureMode,
      packages: autoWalletPackages.toList(),
    );
  }

  /// Fresh pending records waiting for a "Sudah bayar?" answer.
  List<Transaction> get pendingWaiting =>
      freshPending(transactions, DateTime.now().millisecondsSinceEpoch);

  /// Auto-logged entries, newest first (transparency list source).
  List<Transaction> get autoTransactions =>
      transactions.where((t) => t.source == 'auto').toList();

  /// "Sudah": count the pending record exactly once. Idempotent: a
  /// record that is no longer Pending is left untouched, so double
  /// taps and Otomatis confirmation can never double-count.
  Future<bool> confirmPending(String id) async {
    final tx = transactions.where((t) => t.id == id).firstOrNullTx;
    if (tx == null || tx.status != 'Pending') return false;
    await updateTransaction(tx.copyWith(status: 'Paid'));
    return true;
  }

  /// "Belum jadi": discard the pending record (Cancelled, uncounted,
  /// still visible in Riwayat as Dibatalkan).
  Future<bool> discardPending(String id) async {
    final tx = transactions.where((t) => t.id == id).firstOrNullTx;
    if (tx == null || tx.status != 'Pending') return false;
    await updateTransaction(tx.copyWith(status: 'Cancelled'));
    return true;
  }

  /// Expire pending records older than 24 hours: Cancelled, never
  /// counted, reminder cancelled. Returns how many expired.
  Future<int> expirePending([DateTime? now]) async {
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    var count = 0;
    for (final tx in transactions.toList()) {
      if (isPendingExpired(tx, nowMs)) {
        await _persistTx(tx.copyWith(
          status: 'Cancelled',
          updatedAt: nowMs,
          dirty: true,
        ));
        await NativeBridge.cancelPendingReminder(tx.id);
        count++;
      }
    }
    if (count > 0) {
      _reloadFromHive();
      notifyListeners();
      unawaited(sync());
    }
    return count;
  }

  /// Apply one parsed payment notification. Dedup first: a matching
  /// pending record is confirmed instead of creating a second entry.
  /// Returns the resulting transaction, or null when this exact
  /// payment was already logged (listener re-delivery).
  Future<Transaction?> applyAutoPayment(ParsedPayment payment) async {
    if (alreadyLogged(transactions, payment)) return null;
    final match = findPendingMatch(transactions, payment);
    if (match != null) {
      final confirmed = match.copyWith(
        status: 'Paid',
        sourceApp: payment.sourceApp,
      );
      await updateTransaction(confirmed);
      return confirmed;
    }
    final category = guessCategory(payment.merchant);
    final tx = Transaction(
      id: 'tx_auto_${payment.ts}_${payment.amount}',
      ts: payment.ts,
      merchant: payment.merchant,
      city: '',
      nmid: '',
      mcc: '',
      amount: payment.amount,
      category: category,
      wallet: payment.sourceApp,
      note: '',
      status: 'Paid',
      source: 'auto',
      sourceApp: payment.sourceApp,
    );
    await addTransaction(tx);
    return tx;
  }

  /// Drain the native listener queue (parsed fields only) and apply
  /// each payment. Called at init and on every app resume.
  Future<int> drainAutoPayments() async {
    if (captureMode != CaptureMode.automatic) return 0;
    final queued = await NativeBridge.drainAutoPayments();
    var applied = 0;
    for (final payment in queued) {
      if (await applyAutoPayment(payment) != null) applied++;
    }
    return applied;
  }

  /// Daily pocket cap heads-ups: 80% and 100% of today's cap, max
  /// two a day, fired once each. Calm copy, no shaming.
  Future<void> checkDailyCapReminders([DateTime? now]) async {
    if (salary.salary <= 0) return;
    final n = now ?? DateTime.now();
    final dateKey = '${n.year}-${n.month}-${n.day}';
    final firedRaw = _metaBox.get('capFired');
    final fired = <String, dynamic>{
      if (firedRaw is Map)
        for (final e in firedRaw.entries) e.key.toString(): e.value,
    };
    final todayFired = <int>{
      if (fired[dateKey] is List)
        for (final v in fired[dateKey] as List)
          if (v is num) v.toInt(),
    };
    var changed = false;
    for (final status in bucketStatuses(n)) {
      if (status.bucket == 'Savings') continue;
      final cap = dailyCap(status.limit, n);
      if (cap <= 0) continue;
      final todaySpent = transactions.where((t) {
        if (t.status != 'Paid') return false;
        if (bucketForCategory(t.category) != status.bucket) return false;
        final d = DateTime.fromMillisecondsSinceEpoch(t.ts);
        return d.year == n.year && d.month == n.month && d.day == n.day;
      }).fold(0, (a, t) => a + t.amount);
      final due = capHeadsUpsDue(
        todaySpent: todaySpent,
        cap: cap,
        alreadyFiredToday: todayFired,
      );
      for (final level in due) {
        todayFired.add(level);
        changed = true;
        final label =
            status.bucket == 'Needs' ? 'Kebutuhan' : 'Keinginan';
        await NativeBridge.showLocalNotification(
          id: 7000 + level + (status.bucket == 'Needs' ? 0 : 1),
          title: 'Kantong $label hari ini',
          body: capHeadsUpText(
            bucketLabel: label,
            level: level,
            todaySpent: todaySpent,
            cap: cap,
          ),
          action: 'open',
        );
      }
    }
    if (changed) {
      fired[dateKey] = todayFired.toList();
      // Keep only today: yesterday's flags are useless.
      fired.removeWhere((k, _) => k != dateKey);
      await _metaBox.put('capFired', fired);
    }
  }

  /// Refresh native snapshots: pocket remaining (for the listener's
  /// "Tercatat" notification) and the 21:00 evening recap text.
  Future<void> _pushCaptureSnapshot() async {
    final statuses = bucketStatuses();
    int remainingOf(String bucket) {
      for (final s in statuses) {
        if (s.bucket == bucket) return s.remaining;
      }
      return 0;
    }

    await NativeBridge.pushPocketSnapshot(
      needsRemaining: remainingOf('Needs'),
      wantsRemaining: remainingOf('Wants'),
    );
    await NativeBridge.scheduleEveningRecap(
      body: eveningRecapText(txs: transactions, statuses: statuses),
    );
  }

  Future<void> pushCaptureSnapshot() => _pushCaptureSnapshot();

  // ------------------------------------------------------------ PIN

  Future<void> setPin(String pin) async {
    final hash = sha256.convert(pin.codeUnits).toString();
    await _secure.write(key: 'qris_pin_hash', value: hash);
    pinSet = true;
    notifyListeners();
  }

  Future<void> removePin() async {
    await _secure.delete(key: 'qris_pin_hash');
    pinSet = false;
    notifyListeners();
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _secure.read(key: 'qris_pin_hash');
    if (stored == null) return false;
    return sha256.convert(pin.codeUnits).toString() == stored;
  }

  // ------------------------------------------------------------ export/import

  String exportCsv() {
    final buf = StringBuffer('id,ts,merchant,city,nmid,mcc,amount,category,wallet,note,status,source,sourceApp\n');
    String esc(String s) =>
        '"${s.replaceAll('"', '""')}"';
    for (final t in transactions) {
      buf.writeln([
        esc(t.id),
        t.ts,
        esc(t.merchant),
        esc(t.city),
        esc(t.nmid),
        esc(t.mcc),
        t.amount,
        esc(t.category),
        esc(t.wallet),
        esc(t.note),
        esc(t.status),
        esc(t.source),
        esc(t.sourceApp),
      ].join(','));
    }
    return buf.toString();
  }

  String exportJson() {
    final data = {
      'txs': transactions.map((t) => t.toMap()).toList(),
      'salary': salary.toMap(),
      'strict': strictCfg,
    };
    return jsonEncode(data);
  }

  /// Import JSON backup. Returns a human-readable result message.
  /// Throws [ArgumentError] if any entry smuggles a raw QRIS payload.
  Future<String> importJson(String text) async {
    final decoded = jsonDecode(text);
    if (decoded is! Map) throw ArgumentError('Format tidak valid');
    final txsRaw = decoded['txs'];
    if (txsRaw is! List) throw ArgumentError('Format tidak valid');
    final cleaned = <Transaction>[];
    for (final raw in txsRaw) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      SupabaseService.assertNoRawPayload(m);
      final tx = Transaction.fromMap(m);
      if (tx.id.isEmpty) continue;
      cleaned.add(tx);
    }
    await _txBox.clear();
    for (final tx in cleaned) {
      await _persistTx(tx.copyWith(dirty: true,
          updatedAt: DateTime.now().millisecondsSinceEpoch));
    }
    if (decoded['salary'] is Map) {
      final norm = normalizeSalaryConfig(
          Map<String, dynamic>.from(decoded['salary'] as Map));
      if (norm['valid'] == true) {
        salary = SalaryConfig.fromMap(
            Map<String, dynamic>.from(decoded['salary'] as Map));
        await _salaryBox.put('config', salary.toMap());
      }
    }
    if (decoded['strict'] is Map) {
      strictCfg =
          sanitizeStrict(Map<String, dynamic>.from(decoded['strict'] as Map));
      await _strictBox.put('config', strictCfg);
    }
    _reloadFromHive();
    notifyListeners();
    await _pushStrictStateToNative();
    unawaited(sync());
    return 'Backup diimpor: ${cleaned.length} transaksi.';
  }

  Future<void> clearAll() async {
    await _txBox.clear();
    await _salaryBox.clear();
    await _strictBox.clear();
    await _logBox.clear();
    await _metaBox.clear();
    await removePin();
    salary = SalaryConfig.defaults();
    strictCfg = sanitizeStrict(null);
    captureMode = CaptureMode.scanFirst;
    autoWalletPackages = {};
    captureChoiceSeen = false;
    await _pushCaptureConfigToNative();
    unlockedUntilMs = 0;
    transactions = [];
    strictLogs = [];
    deviceId =
        'dev_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1 << 32)}';
    await _metaBox.put('deviceId', deviceId);
    notifyListeners();
  }

  // ------------------------------------------------------------ sync

  Future<void> refreshSyncStatus() async {
    final svc = SupabaseService.instance;
    if (!svc.isConfigured) {
      syncStatus = SyncStatus.localOnly;
    } else if (!svc.isAuthed) {
      syncStatus = SyncStatus.offline;
    } else if (!await svc.isOnline) {
      syncStatus = SyncStatus.offline;
    } else if (transactions.any((t) => t.dirty) ||
        (_metaBox.get('salaryDirty') == true) ||
        (_metaBox.get('strictLogsDirty') == true)) {
      syncStatus = SyncStatus.pending;
    } else {
      syncStatus = SyncStatus.synced;
    }
    notifyListeners();
  }

  /// Full sync: push dirty, pull newer, last-write-wins by updated_at.
  /// Safe to call any time; no-op when local-only / signed-out / offline.
  /// NOTE: deletions are local-only in this version (no tombstones yet) —
  /// a deleted row is not removed from Supabase.
  Future<void> sync() async {
    final svc = SupabaseService.instance;
    if (svc.isLocalOnly || !svc.isAuthed) {
      await refreshSyncStatus();
      return;
    }
    if (!await svc.isOnline) {
      await refreshSyncStatus();
      return;
    }
    try {
      // Push dirty transactions.
      final dirty = transactions.where((t) => t.dirty).toList();
      if (dirty.isNotEmpty) {
        await svc.pushTransactions(dirty);
        for (final tx in dirty) {
          await _persistTx(tx.copyWith(dirty: false));
        }
      }
      // Push salary if dirty.
      if (_metaBox.get('salaryDirty') == true) {
        await svc.pushSalary(salary);
        await _metaBox.put('salaryDirty', false);
      }
      // Push strict logs if dirty (append-only; push all, server dedupes by id? logs have no id — push then clear flag).
      if (_metaBox.get('strictLogsDirty') == true) {
        // Only push logs newer than last sync to avoid duplicates.
        final fresh =
            strictLogs.where((l) => l.ts > lastSyncMs).toList();
        if (fresh.isNotEmpty) await svc.pushStrictLogs(fresh);
        await _metaBox.put('strictLogsDirty', false);
      }
      // Pull newer transactions.
      final remote = await svc.pullTransactions(lastSyncMs);
      for (final r in remote) {
        final local = transactions.where((t) => t.id == r.id).toList();
        if (local.isEmpty) {
          await _persistTx(r.copyWith(dirty: false));
        } else if (SupabaseService.remoteWins(
            local.first.updatedAt, r.updatedAt)) {
          await _persistTx(r.copyWith(dirty: false));
        }
        // Else: local is newer — it was already pushed above.
      }
      // Pull salary.
      final remoteSalary = await svc.pullSalary(lastSyncMs);
      if (remoteSalary != null) {
        final localUpdatedAt =
            (_metaBox.get('salaryUpdatedAt') as int?) ?? 0;
        // Salary rows carry updated_at inside toSupabaseRow at push time;
        // compare against our stored marker.
        if (remoteSalary.toMap().isNotEmpty &&
            _salaryRemoteIsNewer(localUpdatedAt)) {
          salary = remoteSalary;
          await _salaryBox.put('config', salary.toMap());
        }
      }
      lastSyncMs = DateTime.now().millisecondsSinceEpoch;
      await _metaBox.put('lastSyncMs', lastSyncMs);
      _reloadFromHive();
      await refreshSyncStatus();
      notifyListeners();
    } catch (_) {
      await refreshSyncStatus();
    }
  }

  // Salary pull has no per-row updated_at exposed by the model; treat any
  // remotely returned row as newer only when local salary was NOT just
  // pushed in this same sync (flag cleared above means push happened, so a
  // pull in the same run would echo our own row). We therefore only apply
  // the remote salary when the local dirty flag was already clear at pull
  // time — approximated here by checking the flag is false now AND the
  // local marker predates lastSync.
  bool _salaryRemoteIsNewer(int localUpdatedAt) {
    if (_metaBox.get('salaryDirty') == true) return false;
    return localUpdatedAt <= lastSyncMs;
  }

  void subscribeRealtime() {
    SupabaseService.instance.subscribe(
      onTransactions: () => unawaited(sync()),
      onSalary: () => unawaited(sync()),
      onStrictLogs: () => unawaited(sync()),
    );
  }

  // ------------------------------------------------------------ native

  Future<void> _pushStrictStateToNative() async {
    final lock = strictLock();
    await NativeBridge.updateStrictState(
      enabled: strictCfg['enabled'] == true,
      overBuckets: lock.overBuckets
          .map((s) => {'bucket': s.bucket, 'overAmount': s.over})
          .toList(),
      unlockedUntil: unlockedUntilMs,
    );
    if (strictCfg['enabled'] == true) {
      await NativeBridge.startStrictService();
    } else {
      await NativeBridge.stopStrictService();
    }
  }

  Future<void> pushStrictStateToNative() => _pushStrictStateToNative();
}

extension _FirstOrNullTx on Iterable<Transaction> {
  Transaction? get firstOrNullTx {
    for (final t in this) {
      return t;
    }
    return null;
  }
}

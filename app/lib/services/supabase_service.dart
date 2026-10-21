/// Supabase layer — the ONLY file that talks to Supabase.
///
/// Rules (see REA_FLUTTER.md):
/// - URL + anon key come ONLY from `--dart-define=SUPABASE_URL=...` /
///   `--dart-define=SUPABASE_ANON_KEY=...`, read via [String.fromEnvironment].
///   NEVER hardcoded, NEVER committed, NEVER in code/assets.
/// - If either is empty -> Local-only mode: Supabase is never initialised,
///   the auth gate is skipped, sync is disabled, Hive runs everything.
///   The app must never crash or block in this mode.
/// - NEVER send a raw QRIS string to Supabase. No `raw` field exists in any
///   row map built here. Sanitisation mirrors [Transaction.fromMap].
/// - Hive is the source of truth for the UI. Sync is last-write-wins by
///   `updated_at`. RLS isolation is enforced server-side; the app only ever
///   queries with `user_id == current user` and never uses a service-role key.
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

/// Dart-define config. Empty => local-only mode.
class SupabaseConfig {
  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Google OAuth **web** client ID (Google Cloud Console), passed via
  /// `--dart-define=GOOGLE_WEB_CLIENT_ID=...`. Used as the serverClientId
  /// for the native Google account picker so the returned ID token is
  /// minted for this client and Supabase can verify it. Empty => Google
  /// sign-in is not configured (the Akun UI disables itself calmly).
  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  /// Google sign-in needs BOTH the Supabase backend (to exchange the ID
  /// token for a session) and the web client ID (to mint the token).
  static bool get isGoogleConfigured =>
      isConfigured && googleWebClientId.isNotEmpty;
}

enum SyncStatus { synced, pending, offline, localOnly }

class SupabaseService {
  SupabaseService._();
  static final SupabaseService instance = SupabaseService._();

  bool _initialized = false;
  bool get isInitialized => _initialized;
  bool get isConfigured => SupabaseConfig.isConfigured;

  /// Local-only when Supabase is not configured (or not initialised).
  bool get isLocalOnly => !isConfigured || !_initialized;

  SupabaseClient? get client =>
      (_initialized && isConfigured) ? Supabase.instance.client : null;

  String? get currentUserId => client?.auth.currentUser?.id;
  String? get currentUserEmail => client?.auth.currentUser?.email;
  bool get isAuthed => currentUserId != null;

  Stream<AuthState> get authStateChanges =>
      client?.auth.onAuthStateChange ?? const Stream.empty();

  /// Initialise once. No-op in local-only mode. Never throws.
  Future<void> init() async {
    if (_initialized || !isConfigured) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
      );
      _initialized = true;
    } catch (_) {
      // Stay in local-only mode; the UI shows the banner, nothing blocks.
      _initialized = false;
    }
  }

  // -------------------------------------------------------------- auth

  Future<String?> signUp(String email, String password) async {
    final c = client;
    if (c == null) return 'Supabase belum dikonfigurasi (mode local-only).';
    try {
      final res = await c.auth.signUp(email: email, password: password);
      if (res.user == null) {
        return 'Pendaftaran gagal. Coba lagi.';
      }
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Pendaftaran gagal. Periksa koneksi.';
    }
  }

  Future<String?> signIn(String email, String password) async {
    final c = client;
    if (c == null) return 'Supabase belum dikonfigurasi (mode local-only).';
    try {
      await c.auth.signInWithPassword(email: email, password: password);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Masuk gagal. Periksa koneksi.';
    }
  }

  /// Exchange a Google ID token (from the native account picker) for a
  /// Supabase session. No browser redirect; the token path only.
  /// Returns null on success, or a Bahasa error string (same convention
  /// as [signIn] / [signUp]).
  Future<String?> signInWithGoogleIdToken(String idToken) async {
    final c = client;
    if (c == null) return 'Supabase belum dikonfigurasi (mode local-only).';
    try {
      final res = await c.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      if (res.user == null) {
        return 'Masuk dengan Google gagal. Coba lagi.';
      }
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Masuk dengan Google gagal. Periksa koneksi.';
    }
  }

  Future<void> signOut() async {
    await unsubscribeAll();
    try {
      await client?.auth.signOut();
    } catch (_) {}
  }

  Future<String?> resetPassword(String email) async {
    final c = client;
    if (c == null) return 'Supabase belum dikonfigurasi (mode local-only).';
    try {
      await c.auth.resetPasswordForEmail(email);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Gagal mengirim email reset. Periksa koneksi.';
    }
  }

  // ---------------------------------------------------------- pure helpers
  // These are static + dependency-free so unit tests can verify the sync
  // contract without network, Supabase, or Flutter bindings.

  /// Build a `transactions` row for Supabase. Asserts the no-raw rule:
  /// the returned map never contains `raw` / `rawPayload` / QRIS markers.
  static Map<String, dynamic> buildTransactionRow(
      Transaction tx, String userId) {
    final row = tx.toSupabaseRow();
    row['user_id'] = userId;
    return row;
  }

  static Map<String, dynamic> buildSalaryRow(
      SalaryConfig cfg, String userId) {
    final row = cfg.toSupabaseRow();
    row['user_id'] = userId;
    return row;
  }

  static Map<String, dynamic> buildStrictLogRow(StrictLog log, String userId) {
    final row = log.toSupabaseRow();
    row['user_id'] = userId;
    return row;
  }

  /// Last-write-wins: remote wins only when its updated_at is strictly
  /// newer. Ties keep local (then local re-pushes).
  static bool remoteWins(int? localUpdatedAt, int? remoteUpdatedAt) =>
      (remoteUpdatedAt ?? 0) > (localUpdatedAt ?? 0);

  /// Reject any map that smuggles a raw QRIS payload. Throws on violation.
  static void assertNoRawPayload(Map<String, dynamic> row) {
    for (final key in row.keys) {
      final k = key.toLowerCase();
      if (k == 'raw' || k == 'rawpayload' || k == 'raw_qris') {
        throw ArgumentError('Raw QRIS payload must never leave the device');
      }
      final v = row[key];
      if (v is String &&
          (v.contains('000201') || v.contains('ID.CO.QRIS'))) {
        throw ArgumentError('Value looks like a raw QRIS payload');
      }
    }
  }

  /// Sanitise an inbound row the same way local import does.
  static Transaction sanitizeInboundTransaction(Map<String, dynamic> row) {
    assertNoRawPayload(row);
    return Transaction.fromMap(row);
  }

  // ------------------------------------------------------------ connectivity

  Future<bool> get isOnline async {
    try {
      final res = await Connectivity().checkConnectivity();
      return res.isNotEmpty && !res.contains(ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------- sync

  /// Push dirty transactions. Returns number pushed.
  Future<int> pushTransactions(List<Transaction> dirty) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null || dirty.isEmpty) return 0;
    var pushed = 0;
    for (final tx in dirty) {
      final row = buildTransactionRow(tx, uid);
      assertNoRawPayload(row);
      await c.from('transactions').upsert(row, onConflict: 'id');
      pushed++;
    }
    return pushed;
  }

  /// Pull transactions updated after [sinceMs] (0 = all).
  Future<List<Transaction>> pullTransactions(int sinceMs) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null) return [];
    final res = await c
        .from('transactions')
        .select()
        .eq('user_id', uid)
        .gt('updated_at', sinceMs)
        .order('updated_at', ascending: true);
    final list = (res as List).cast<Map<String, dynamic>>();
    return list.map(sanitizeInboundTransaction).toList();
  }

  Future<void> pushSalary(SalaryConfig cfg) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null) return;
    final row = buildSalaryRow(cfg, uid);
    assertNoRawPayload(row);
    await c.from('salary_configs').upsert(row, onConflict: 'user_id');
  }

  Future<SalaryConfig?> pullSalary(int sinceMs) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null) return null;
    final res = await c
        .from('salary_configs')
        .select()
        .eq('user_id', uid)
        .gt('updated_at', sinceMs)
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (res == null) return null;
    final map = Map<String, dynamic>.from(res as Map);
    return SalaryConfig.fromMap(map);
  }

  Future<int> pushStrictLogs(List<StrictLog> logs) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null || logs.isEmpty) return 0;
    final rows = logs.map((l) => buildStrictLogRow(l, uid)).toList();
    for (final r in rows) {
      assertNoRawPayload(r);
    }
    await c.from('strict_logs').insert(rows);
    return rows.length;
  }

  Future<List<StrictLog>> pullStrictLogs(int sinceMs) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null) return [];
    final res = await c
        .from('strict_logs')
        .select()
        .eq('user_id', uid)
        .gt('ts', sinceMs)
        .order('ts', ascending: true);
    final list = (res as List).cast<Map<String, dynamic>>();
    return list.map((m) => StrictLog.fromMap({
          'ts': m['ts'],
          'bucket': m['bucket'],
          'overAmount': m['over_amount'],
          'reason': m['reason'],
        })).toList();
  }

  // ------------------------------------------------------------- realtime

  RealtimeChannel? _txChannel;
  RealtimeChannel? _salaryChannel;
  RealtimeChannel? _logChannel;

  /// Subscribe to per-user postgres_changes. Each callback re-pulls its
  /// table (single source of truth for merge = the store's sync routine).
  void subscribe({
    required void Function() onTransactions,
    required void Function() onSalary,
    required void Function() onStrictLogs,
  }) {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null) return;
    unsubscribeAll();
    _txChannel = c
        .channel('qris_tx_$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'transactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => onTransactions(),
        )
        .subscribe();
    _salaryChannel = c
        .channel('qris_salary_$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salary_configs',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => onSalary(),
        )
        .subscribe();
    _logChannel = c
        .channel('qris_logs_$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'strict_logs',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => onStrictLogs(),
        )
        .subscribe();
  }

  Future<void> unsubscribeAll() async {
    final c = client;
    try {
      if (_txChannel != null) await c?.removeChannel(_txChannel!);
      if (_salaryChannel != null) await c?.removeChannel(_salaryChannel!);
      if (_logChannel != null) await c?.removeChannel(_logChannel!);
    } catch (_) {}
    _txChannel = null;
    _salaryChannel = null;
    _logChannel = null;
  }
}

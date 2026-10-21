/// Native bridge — MethodChannel 'qris_ledger_native'.
///
/// Every call is wrapped in try/catch and degrades to a safe fallback
/// (false / no-op) when the native side is missing, so the Dart UI can never
/// crash because native code is absent.
library;

import 'package:flutter/services.dart';

import 'a11y_autofill.dart';

class NativeBridge {
  static const MethodChannel _ch =
      MethodChannel('qris_ledger_native');

  /// Handler status Bantu Isi yang dipasang Dart (lembar handoff).
  /// Dipanggil native lewat metode 'onAutofillStatus'.
  static void Function(AutofillStatus status)? onAutofillStatus;

  static bool _autofillHandlerInstalled = false;

  /// Pasang handler MethodChannel masuk untuk callback native.
  /// Idempoten: aman dipanggil berkali-kali.
  static void installAutofillStatusHandler() {
    if (_autofillHandlerInstalled) return;
    _autofillHandlerInstalled = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onAutofillStatus') {
        final args = call.arguments;
        final raw = args is Map ? args['status'] as String? : null;
        onAutofillStatus?.call(AutofillStatus.fromWire(raw));
      }
      return null;
    });
  }

  /// Open another app by package name. Returns true ONLY when the app
  /// itself was launched — never when a store page was opened instead.
  static Future<bool> openApp(String packageName) async {
    if (packageName.isEmpty) return false;
    try {
      final ok = await _ch.invokeMethod<bool>(
          'openApp', {'package': packageName});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Whether [packageName] is installed. Returns null when the check
  /// itself is unavailable (missing native side / channel error), so
  /// the caller can try opening the app first instead of assuming the
  /// app is absent and landing on the store.
  static Future<bool?> isAppInstalled(String packageName) async {
    if (packageName.isEmpty) return false;
    try {
      return await _ch.invokeMethod<bool>(
          'isAppInstalled', {'package': packageName});
    } catch (_) {
      return null;
    }
  }

  /// Open the Play Store listing for [packageName]. Only to be called
  /// when the app is known to be absent. Returns true if a store page
  /// (market app or web) was opened.
  static Future<bool> openStoreListing(String packageName) async {
    if (packageName.isEmpty) return false;
    try {
      final ok = await _ch.invokeMethod<bool>(
          'openStoreListing', {'package': packageName});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openUsageSettings() async {
    try {
      await _ch.invokeMethod<void>('openUsageSettings');
    } catch (_) {}
  }

  static Future<void> openOverlaySettings() async {
    try {
      await _ch.invokeMethod<void>('openOverlaySettings');
    } catch (_) {}
  }

  static Future<bool> isUsageGranted() async {
    try {
      final v = await _ch.invokeMethod<bool>('isUsageGranted');
      return v == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isOverlayGranted() async {
    try {
      final v = await _ch.invokeMethod<bool>('isOverlayGranted');
      return v == true;
    } catch (_) {
      return false;
    }
  }

  /// Push the current Strict state to native storage + service.
  /// [overBuckets] entries: {bucket, overAmount}.
  static Future<void> updateStrictState({
    required bool enabled,
    required List<Map<String, dynamic>> overBuckets,
    required int unlockedUntil,
  }) async {
    try {
      await _ch.invokeMethod<void>('updateStrictState', {
        'enabled': enabled,
        'overBuckets': overBuckets,
        'unlockedUntil': unlockedUntil,
      });
    } catch (_) {}
  }

  static Future<void> startStrictService() async {
    try {
      await _ch.invokeMethod<void>('startStrictService');
    } catch (_) {}
  }

  static Future<void> stopStrictService() async {
    try {
      await _ch.invokeMethod<void>('stopStrictService');
    } catch (_) {}
  }

  // ------------------------------------------------------ Bantu Isi
  // Helper Aksesibilitas opt-in (lib/a11y_autofill.dart). Semua metode
  // gagal aman: tanpa sisi native, fitur ini dianggap tidak tersedia.

  /// Apakah layanan Aksesibilitas Saku sedang aktif di Pengaturan
  /// sistem. Ini izin yang diberikan pengguna sendiri di layar sistem;
  /// aplikasi tidak bisa memberikannya sendiri.
  static Future<bool> isAccessibilityEnabled() async {
    try {
      final v = await _ch.invokeMethod<bool>('isAccessibilityEnabled');
      return v == true;
    } catch (_) {
      return false;
    }
  }

  /// Buka layar Pengaturan Aksesibilitas sistem agar pengguna bisa
  /// mengaktifkan layanan Saku sendiri.
  static Future<void> openAccessibilitySettings() async {
    try {
      await _ch.invokeMethod<void>('openAccessibilitySettings');
    } catch (_) {}
  }

  /// Persenjatai satu sesi pengisian untuk [session]. Mengembalikan
  /// true hanya bila native menerima sesi itu (layanan aktif dan
  /// payload valid). Sesi tetap di memori native dan kedaluwarsa
  /// sendiri; tidak ada yang ditulis ke disk.
  static Future<bool> armAutofill(AutofillSession session) async {
    if (session.packageName.isEmpty || session.amountRupiah <= 0) {
      return false;
    }
    try {
      final ok =
          await _ch.invokeMethod<bool>('armAutofill', session.toChannelMap());
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Batalkan sesi yang sedang berjalan (mis. pengguna kembali ke
  /// Saku atau memilih dompet lain).
  static Future<void> disarmAutofill() async {
    try {
      await _ch.invokeMethod<void>('disarmAutofill');
    } catch (_) {}
  }
}

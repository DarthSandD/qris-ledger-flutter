/// Native bridge — MethodChannel 'qris_ledger_native'.
///
/// Every call is wrapped in try/catch and degrades to a safe fallback
/// (false / no-op) when the native side is missing, so the Dart UI can never
/// crash because native code is absent.
library;

import 'package:flutter/services.dart';

import 'a11y_autofill.dart';
import 'capture.dart';

class NativeBridge {
  static const MethodChannel _ch =
      MethodChannel('qris_ledger_native');

  /// Handler status Bantu Isi yang dipasang Dart (lembar handoff).
  /// Dipanggil native lewat metode 'onAutofillStatus'.
  static void Function(AutofillStatus status)? onAutofillStatus;

  /// Pasang handler MethodChannel masuk untuk callback native.
  /// Idempoten: aman dipanggil berkali-kali.
  static void installAutofillStatusHandler() {
    // One combined incoming handler (autofill status + notification
    // tap actions) so the two never overwrite each other.
    installIncomingHandler();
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

  // ------------------------------------------------------ Cara mencatat
  // Mode Otomatis (opt-in): NotificationListenerService membaca hanya
  // notifikasi pembayaran berhasil dari aplikasi yang dipilih
  // pengguna, mem-parsingnya di perangkat, dan mengantrekan HANYA
  // field hasil parse (nominal, toko, aplikasi sumber, waktu). Teks
  // notifikasi mentah tidak pernah disimpan atau dikirim.
  // Mode Scan Dulu: pengingat "Sudah bayar?" terjadwal + rekap malam.

  /// Callback saat aplikasi dibuka dari ketukan notifikasi Saku
  /// (pengingat pending / tercatat / rekap). Payload: {action, txId}.
  static void Function(Map<String, dynamic> action)? onLaunchAction;

  static bool _launchHandlerInstalled = false;

  /// Pasang handler gabungan untuk callback native masuk (status
  /// Bantu Isi + aksi ketukan notifikasi). Idempoten.
  static void installIncomingHandler() {
    if (_launchHandlerInstalled) return;
    _launchHandlerInstalled = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onAutofillStatus') {
        final args = call.arguments;
        final raw = args is Map ? args['status'] as String? : null;
        onAutofillStatus?.call(AutofillStatus.fromWire(raw));
      } else if (call.method == 'onLaunchAction') {
        final args = call.arguments;
        if (args is Map) {
          onLaunchAction?.call(Map<String, dynamic>.from(args));
        }
      }
      return null;
    });
  }

  /// Aksi ketukan notifikasi yang membuka aplikasi dari keadaan mati
  /// (cold start), atau null. Sekali baca: native mengosongkannya.
  static Future<Map<String, dynamic>?> takeLaunchAction() async {
    try {
      final v = await _ch.invokeMethod<Map<dynamic, dynamic>>(
          'takeLaunchAction');
      if (v == null) return null;
      return Map<String, dynamic>.from(v);
    } catch (_) {
      return null;
    }
  }

  /// Apakah akses notifikasi Saku aktif di Pengaturan sistem. Izin
  /// ini hanya bisa diberikan pengguna sendiri di layar sistem.
  static Future<bool> isNotificationAccessEnabled() async {
    try {
      final v = await _ch.invokeMethod<bool>('isNotificationAccessEnabled');
      return v == true;
    } catch (_) {
      return false;
    }
  }

  /// Buka layar Pengaturan akses notifikasi sistem.
  static Future<void> openNotificationAccessSettings() async {
    try {
      await _ch.invokeMethod<void>('openNotificationAccessSettings');
    } catch (_) {}
  }

  /// Kirim konfigurasi cara mencatat ke native: mode + paket aplikasi
  /// yang boleh dibaca notifikasinya. Listener menolak semua paket
  /// lain, dan menolak semuanya saat mode bukan Otomatis.
  static Future<void> setCaptureConfig({
    required CaptureMode mode,
    required List<String> packages,
  }) async {
    try {
      await _ch.invokeMethod<void>('setCaptureConfig', {
        'mode': mode.wire,
        'packages': packages,
      });
    } catch (_) {}
  }

  /// Ambil antrean pembayaran hasil parse listener (field saja, tanpa
  /// teks mentah) dan kosongkan antrean native.
  static Future<List<ParsedPayment>> drainAutoPayments() async {
    try {
      final v = await _ch.invokeMethod<List<dynamic>>('drainAutoPayments');
      if (v == null) return const [];
      return v
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => ParsedPayment.fromMap(Map<String, dynamic>.from(m)))
          .where((p) => p.amount > 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Jadwalkan pengingat "Sudah bayar?" untuk satu record pending.
  /// [delayMs] dari sekarang. Ketukan membuka lembar konfirmasi.
  static Future<void> schedulePendingReminder({
    required String txId,
    required String merchant,
    required int amount,
    required int delayMs,
  }) async {
    try {
      await _ch.invokeMethod<void>('schedulePendingReminder', {
        'txId': txId,
        'merchant': merchant,
        'amount': amount,
        'delayMs': delayMs,
      });
    } catch (_) {}
  }

  /// Batalkan pengingat pending (sudah dijawab / kedaluwarsa).
  static Future<void> cancelPendingReminder(String txId) async {
    try {
      await _ch.invokeMethod<void>(
          'cancelPendingReminder', {'txId': txId});
    } catch (_) {}
  }

  /// Tampilkan notifikasi lokal Saku sekarang (tercatat otomatis,
  /// heads-up batas harian). [action] dibawa saat diketuk.
  static Future<void> showLocalNotification({
    required int id,
    required String title,
    required String body,
    String action = '',
    String txId = '',
  }) async {
    try {
      await _ch.invokeMethod<void>('showLocalNotification', {
        'id': id,
        'title': title,
        'body': body,
        'action': action,
        'txId': txId,
      });
    } catch (_) {}
  }

  /// Jadwalkan rekap malam harian (21:00) dengan snapshot teks
  /// terakhir dari Dart. Dipanggil ulang setiap data berubah, jadi
  /// snapshot selalu segar; native menjadwalkan ulang tiap hari.
  static Future<void> scheduleEveningRecap({
    required String body,
  }) async {
    try {
      await _ch.invokeMethod<void>('scheduleEveningRecap', {
        'hour': 21,
        'minute': 0,
        'body': body,
      });
    } catch (_) {}
  }

  /// Kirim snapshot sisa kantong ke native, supaya notifikasi
  /// "Tercatat" dari listener bisa menyebut sisa kantong walau
  /// aplikasi sedang mati. Hanya angka sisa per kantong.
  static Future<void> pushPocketSnapshot({
    required int needsRemaining,
    required int wantsRemaining,
  }) async {
    try {
      await _ch.invokeMethod<void>('pushPocketSnapshot', {
        'needsRemaining': needsRemaining,
        'wantsRemaining': wantsRemaining,
      });
    } catch (_) {}
  }
}

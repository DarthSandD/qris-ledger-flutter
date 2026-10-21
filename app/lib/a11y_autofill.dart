/// Bantu Isi Nominal — helper Aksesibilitas untuk handoff QRIS (opt-in).
///
/// Aturan desain (tidak bisa ditawar):
/// * Fitur ini MATI secara default dan hanya bekerja selama satu sesi
///   yang dipersenjatai pengguna dari lembar handoff SETELAH konfirmasi
///   eksplisit [Buka Wallet] (dan gerbang Mode Tegas bila aktif). Di
///   luar sesi itu, layanan Aksesibilitas tidak melakukan apa-apa.
/// * Tugasnya sempit: mengisi SATU kolom nominal di aplikasi
///   dompet/bank tujuan dengan nominal yang sudah dikonfirmasi
///   pengguna di Saku, lalu membaca balik kolom itu untuk verifikasi.
/// * TIDAK PERNAH klik apa pun. Tombol Bayar, PIN, dan biometrik di
///   aplikasi tujuan selalu ditekan pengguna sendiri.
/// * TIDAK PERNAH menyentuh kolom kata sandi / PIN, TIDAK PERNAH
///   mencatat isi layar, TIDAK ADA jaringan. Nominal yang terisi
///   diverifikasi digit-per-digit sebelum sesi dilaporkan berhasil.
/// * Beberapa aplikasi bank memblokir Aksesibilitas secara sengaja.
///   Itu hak mereka: helper ini menyerah diam-diam, dan pengguna
///   mengisi nominal secara manual seperti biasa.
library;

/// Status satu sesi Bantu Isi, dilaporkan layanan Aksesibilitas dari
/// sisi native lewat MethodChannel yang sama ('qris_ledger_native',
/// metode 'onAutofillStatus').
enum AutofillStatus {
  /// Sesi dipersenjatai; menunggu aplikasi tujuan tampil.
  armed,

  /// Layanan sedang mencari kolom nominal di layar tujuan.
  searching,

  /// Nominal terisi dan hasil baca-baliknya sama persis.
  filledVerified,

  /// Kolom terisi, tetapi digit baca-baliknya berbeda dari nominal
  /// yang dikonfirmasi. Sesi berhenti; pengguna memeriksa sendiri.
  filledMismatch,

  /// Tidak ada kolom nominal yang cocok ditemukan di jendela tujuan.
  notFound,

  /// Sesi berakhir tanpa hasil (kedaluwarsa 3 menit, dibatalkan, atau
  /// pengguna meninggalkan aplikasi tujuan sebelum pengisian).
  expired;

  /// Parse nilai status dari native. Nilai tak dikenal diperlakukan
  /// sebagai [expired] (gagal aman: jangan pernah tampilkan sukses
  /// untuk sesuatu yang tidak dipahami).
  static AutofillStatus fromWire(String? raw) {
    return switch (raw) {
      'armed' => AutofillStatus.armed,
      'searching' => AutofillStatus.searching,
      'filledVerified' => AutofillStatus.filledVerified,
      'filledMismatch' => AutofillStatus.filledMismatch,
      'notFound' => AutofillStatus.notFound,
      _ => AutofillStatus.expired,
    };
  }
}

/// Satu sesi pengisian: dibuat saat pengguna mengonfirmasi handoff,
/// dikirim ke native lewat NativeBridge.armAutofill, dan tidak pernah
/// disimpan ke disk di sisi Dart (sesi hanya hidup di memori native
/// selama maksimal [sessionTtl]).
class AutofillSession {
  const AutofillSession({
    required this.packageName,
    required this.amountRupiah,
  });

  /// Paket aplikasi dompet/bank tujuan (dari daftar `wallets`).
  final String packageName;

  /// Nominal yang dikonfirmasi pengguna, dalam Rupiah bulat.
  final int amountRupiah;

  /// Umur maksimal satu sesi. Setelah ini layanan berhenti sendiri,
  /// apa pun yang terjadi di layar tujuan.
  static const Duration sessionTtl = Duration(minutes: 3);

  /// Payload persis seperti yang dikirim ke native. Kunci-kunci ini
  /// adalah kontrak dengan MainActivity.kt; jangan diubah sepihak.
  Map<String, dynamic> toChannelMap() => {
        'package': packageName,
        'amountRupiah': amountRupiah,
        'ttlMs': sessionTtl.inMilliseconds,
      };
}

/// Menghapus semua karakter selain digit: 'Rp 50.000' -> '50000'.
String digitsOnly(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

/// Normalisasi digit untuk perbandingan: buang nol di depan, dan
/// string kosong / semua-nol menjadi '0'.
String normalizeDigits(String s) {
  final d = digitsOnly(s).replaceFirst(RegExp(r'^0+'), '');
  return d.isEmpty ? '0' : d;
}

/// Verifikasi inti helper ini: teks yang terbaca balik dari kolom
/// nominal di aplikasi tujuan harus mewakili nominal yang sama persis
/// dengan yang dikonfirmasi pengguna di Saku. Acuan pemisah ribuan
/// diabaikan karena aplikasi tujuan memformat dengan caranya sendiri;
/// yang dibandingkan adalah urutan digit maknanya.
bool amountMatches(String readBackText, int expectedRupiah) {
  if (expectedRupiah < 0) return false;
  return normalizeDigits(readBackText) ==
      normalizeDigits(expectedRupiah.toString());
}

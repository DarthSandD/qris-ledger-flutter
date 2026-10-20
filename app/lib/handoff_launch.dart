/// Keputusan buka aplikasi untuk handoff dompet/bank — logika murni,
/// tanpa Flutter, supaya bisa diuji langsung.
///
/// Aturan (memperbaiki bug "selalu mendarat di Play Store"):
/// * Paket kosong → tidak ada tujuan sama sekali: manual saja.
/// * Terpasang (installed == true) → buka aplikasinya.
/// * Yakin TIDAK terpasang (installed == false) → baru buka Play Store.
/// * Pemeriksaan tidak tersedia (installed == null, mis. sisi native
///   lama) → coba buka aplikasinya dulu. TIDAK PERNAH menganggap
///   "tidak tahu" sebagai "tidak terpasang": itulah kegagalan lama di
///   Android 11+, ketika PackageManager tidak bisa melihat aplikasi
///   dompet tanpa deklarasi `<queries>` di AndroidManifest, sehingga
///   semua handoff jatuh ke halaman Play Store.
library;

enum HandoffLaunchAction {
  /// Buka aplikasi dompet/bank itu sendiri.
  openApp,

  /// Aplikasi yakin tidak terpasang: buka halaman Play Store-nya.
  openStore,

  /// Tidak ada tujuan buka apa pun: sarankan buka manual.
  manualOnly,
}

HandoffLaunchAction decideHandoffLaunch({
  required String packageName,
  required bool? installed,
}) {
  if (packageName.isEmpty) return HandoffLaunchAction.manualOnly;
  if (installed == false) return HandoffLaunchAction.openStore;
  return HandoffLaunchAction.openApp;
}

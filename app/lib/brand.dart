/// Saku brand copy — single source of truth for user-facing brand strings.
///
/// v2.2.0: "Scan untuk tahu. Scan untuk lindungi."
/// Scan is for KNOWING (periksa + catat) and for PROTECTION (spot a
/// mismatched merchant before paying) — never for moving money.
/// Tone: Bahasa Indonesia, kind, never shaming. Saku shows the numbers;
/// the user always decides.
///
/// Screens must use these constants — never retype brand strings.
/// (AppBrand in theme.dart keeps the identity constants for compat;
/// the user-facing copy lives HERE.)
library;

import 'package:flutter/material.dart';

/// Brand identity + core promises (exact strings — do not reword).
class SakuBrand {
  static const name = 'Saku';
  static const tagline = 'kantong gajimu';
  static const fullTagline = 'Saku — kantong gajimu';
  static const package = 'com.darren.qrisledger';

  /// v2.2.0 headline: scan to know, scan to protect.
  static const headline = 'Scan untuk tahu. Scan untuk lindungi.';

  /// Core promises — kind, never shaming, exact tone.
  static const knowBeforeGone =
      'Saku membantumu tahu ke mana gajimu pergi — sebelum habis.';
  static const neverMovesMoney = 'Saku tidak pernah memindahkan uangmu.';
  static const checkFirst = 'Periksa dulu, baru bayar.';
  static const neverAsksBankLogin = 'Tidak pernah minta login bank.';
  static const neverAutoPay = 'Tidak pernah auto-bayar.';
  static const dataOnYourPhone = 'Data di HP-mu, hapus kapan saja.';

  /// All six promises, in display order.
  static const List<String> promises = [
    knowBeforeGone,
    neverMovesMoney,
    checkFirst,
    neverAsksBankLogin,
    neverAutoPay,
    dataOnYourPhone,
  ];

  /// Route name for the "Kenapa Aman?" page, so onboarding / Scan /
  /// Settings can all link to the same page.
  static const kenapaAmanRoute = '/kenapa-aman';

  /// Handoff promise: money only moves when the user taps Kirim in
  /// their own bank / wallet app. Saku never moves it.
  static const handoffPromise =
      'Saku tidak memindahkan uang. Kamu yang mengetuk Kirim di aplikasi bank atau dompetmu.';
}

/// One trust point on the "Kenapa Aman?" page: icon + title + body.
class KenapaAmanPoint {
  const KenapaAmanPoint({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;
}

/// "Kenapa Aman?" content — 4 trust points + the merchant-mismatch
/// danger line. Exact strings — do not reword.
class KenapaAmanContent {
  static const title = 'Kenapa Aman?';
  static const subtitle =
      'Saku dibuat supaya kamu bisa memeriksa sebelum membayar — '
      'tanpa pernah menyerahkan kendali atas uangmu.';

  static const List<KenapaAmanPoint> points = [
    KenapaAmanPoint(
      icon: Icons.qr_code_scanner,
      title: 'Scan = periksa + catat, bukan bayar',
      body: 'Scan membaca kode QR untuk memeriksa pedagang, nominal, '
          'dan kategori — lalu mencatatnya. Scan bukan pembayaran. '
          'Tidak ada uang yang berpindah saat kamu scan.',
    ),
    KenapaAmanPoint(
      icon: Icons.lock_outline,
      title: 'Tidak pernah minta login bank / PIN / OTP',
      body: 'Saku tidak pernah meminta login bank, PIN, atau OTP. '
          'Kalau ada yang memintanya atas nama Saku, itu bukan dari kami — '
          'jangan berikan.',
    ),
    KenapaAmanPoint(
      icon: Icons.touch_app,
      title: 'Tidak pernah memindahkan uang sendiri — kamu yang tap Kirim',
      body: 'Saku tidak pernah memindahkan uangmu. Uang hanya berpindah '
          'kalau kamu sendiri yang mengetuk Kirim di aplikasi bank '
          'atau dompetmu.',
    ),
    KenapaAmanPoint(
      icon: Icons.smartphone,
      title: 'Data di HP-mu, ekspor / hapus kapan saja',
      body: 'Datamu tersimpan di HP-mu. Ekspor ke CSV atau JSON, '
          'atau hapus semuanya kapan saja dari Pengaturan. '
          'Tidak ada yang terkunci di dalam aplikasi.',
    ),
  ];

  /// Merchant-mismatch danger line — shown with an amber warning icon,
  /// always with icon + text (never color alone).
  static const dangerLine =
      'Kalau QR bilang pedagang yang berbeda dari toko tempatmu berdiri — '
      'itu tanda bahaya. Saku menunjukkannya sebelum kamu bayar.';
}

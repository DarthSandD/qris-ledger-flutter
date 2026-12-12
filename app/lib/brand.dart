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
      'Saku bantu kamu lihat ke mana gajimu pergi, sebelum habis.';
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
      'Saku tidak memindahkan uang. Kamu sendiri yang tap Kirim di aplikasi bank atau dompetmu.';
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
/// danger line. Plain, human wording (humanized 2026-10-20 per CEO);
/// keep the facts and the never-shaming tone when editing.
class KenapaAmanContent {
  static const title = 'Kenapa Aman?';
  static const subtitle =
      'Saku ada supaya kamu bisa cek dulu sebelum bayar. '
      'Uangmu tetap kamu yang pegang.';

  static const List<KenapaAmanPoint> points = [
    KenapaAmanPoint(
      icon: Icons.qr_code_scanner,
      title: 'Scan itu buat cek dan catat, bukan buat bayar',
      body: 'Waktu kamu scan, Saku baca kode QR-nya: nama tokonya, '
          'nominalnya, kategorinya. Lalu dicatat. Itu saja. '
          'Tidak ada uang yang pindah waktu kamu scan.',
    ),
    KenapaAmanPoint(
      icon: Icons.lock_outline,
      title: 'Tidak pernah minta login bank / PIN / OTP',
      body: 'Saku tidak pernah meminta login bank, PIN, atau OTP. '
          'Kalau ada yang memintanya atas nama Saku, itu bukan dari kami. '
          'Jangan berikan.',
    ),
    KenapaAmanPoint(
      icon: Icons.touch_app,
      title: 'Uang pindah cuma kalau kamu tap Kirim',
      body: 'Saku tidak pernah memindahkan uangmu. Uang baru pindah '
          'kalau kamu sendiri yang tap Kirim di aplikasi bank '
          'atau dompetmu.',
    ),
    KenapaAmanPoint(
      icon: Icons.smartphone,
      title: 'Data di HP-mu, ekspor / hapus kapan saja',
      body: 'Datamu tersimpan di HP-mu. Ekspor ke CSV atau JSON, '
          'atau hapus semuanya kapan saja dari Pengaturan. '
          'Datamu tetap milikmu.',
    ),
  ];

  /// Merchant-mismatch danger line — shown with an amber warning icon,
  /// always with icon + text (never color alone).
  static const dangerLine =
      'Kalau nama toko di QR beda dari toko tempat kamu berdiri, '
      'hati-hati. Saku kasih tahu kamu sebelum kamu bayar.';
}

/// Saku mark (v2.4.1 logo): jeans pocket with an amber coin peeking out.
/// Same geometry as the launcher icon (ic_launcher_foreground.xml), drawn
/// with CustomPaint so the in-app tile and the home-screen icon match.
/// Colors are the fixed brand mark colors, identical in light/dark.
class SakuMark extends StatelessWidget {
  const SakuMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0B1220),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: CustomPaint(
        size: Size(size, size),
        painter: _SakuMarkPainter(),
      ),
    );
  }
}

class _SakuMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 108;
    Offset p(double x, double y) => Offset(x * u, y * u);
    final coin = Paint()..color = const Color(0xFFF59E0B);
    canvas.drawCircle(p(54, 30), 12 * u, coin);
    final ring = Paint()
      ..color = const Color(0xFF0B1220)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * u;
    canvas.drawCircle(p(54, 30), 6.4 * u, ring);
    final pocket = Path()
      ..moveTo(32.8 * u, 41.1 * u)
      ..lineTo(75.2 * u, 41.1 * u)
      ..lineTo(75.2 * u, 62.3 * u)
      ..lineTo(54 * u, 83.4 * u)
      ..lineTo(32.8 * u, 62.3 * u)
      ..close();
    canvas.drawPath(pocket, Paint()..color = const Color(0xFFD9F0EE));
    canvas.drawRect(
      Rect.fromLTRB(32.8 * u, 41.1 * u, 75.2 * u, 48.5 * u),
      Paint()..color = const Color(0xFF0E7C7B),
    );
    final stitch = Path()
      ..moveTo(37.4 * u, 53.1 * u)
      ..lineTo(70.6 * u, 53.1 * u)
      ..lineTo(70.6 * u, 60.4 * u)
      ..lineTo(54 * u, 77 * u)
      ..lineTo(37.4 * u, 60.4 * u)
      ..close();
    canvas.drawPath(
      stitch,
      Paint()
        ..color = const Color(0xFF0E7C7B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9 * u
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

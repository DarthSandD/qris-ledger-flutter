/// Lembar bayar: pilih dompet → konfirmasi eksplisit → baru buka aplikasi /
/// Salin Kode / Tampilkan QR Lagi / Tandai Lunas / Tutup.
///
/// Aturan handoff (skeptisisme soal uang — selalu konfirmasi eksplisit):
/// * Mengetuk dompet TIDAK PERNAH langsung membuka aplikasi.
///   Ketukan hanya membuka dialog konfirmasi:
///   "Kirim ke [Dompet]? Saku tidak memindahkan uang — [Dompet] akan
///   terbuka dan kamu yang menyelesaikan pembayaran."
///   Hanya tombol [Buka Wallet] yang memanggil intent buka aplikasi.
///   [Batal] membatalkan tanpa memanggil apa pun.
/// * TIDAK ADA auto-launch di mana pun: scan / simpan / build / init
///   tidak pernah memanggil NativeBridge.openApp. Satu-satunya pemanggil
///   adalah [_confirmAndOpen], dan itu hanya berjalan setelah
///   konfirmasi [Buka Wallet].
/// * TIDAK ADA pengaturan "auto-handoff".
/// * Kode QRIS hanya di memori untuk lembar ini — TIDAK PERNAH disimpan,
///   disinkronkan, atau diekspor.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../coach.dart';
import '../handoff_launch.dart';
import '../models.dart';
import '../motion.dart';
import '../native.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';
import 'unlock_sheet.dart';

/// Nama dompet/bank untuk tampilan. Nilai tersimpan tidak berubah.
String _walletLabel(String raw) {
  switch (raw) {
    case 'BCA Mobile':
      return 'BCA';
    case "Livin' by Mandiri":
      return "Livin'";
    case 'Custom / Lainnya':
      return 'Lainnya';
    default:
      return raw;
  }
}

Future<void> showHandoffSheet(
  BuildContext context, {
  required Transaction tx,
  String? payload,
}) async {
  // Handoff coach first (one sheet at a time), then the handoff sheet.
  await maybeShowCoach(context, CoachFeature.handoff);
  if (!context.mounted) return;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => HandoffSheet(tx: tx, payload: payload),
  );
}

class HandoffSheet extends StatefulWidget {
  const HandoffSheet({super.key, required this.tx, this.payload});
  final Transaction tx;
  final String? payload;

  @override
  State<HandoffSheet> createState() => _HandoffSheetState();
}

class _HandoffSheetState extends State<HandoffSheet> {
  bool _showQr = false;

  Transaction get tx => widget.tx;

  /// Satu-satunya jalur yang memanggil NativeBridge.openApp di seluruh
  /// aplikasi (lihat audit di laporan): hanya berjalan setelah pengguna
  /// mengetuk dompet, lalu mengetuk [Buka Wallet] di dialog konfirmasi.
  Future<void> _confirmAndOpen(Map<String, String> wallet) async {
    final label = _walletLabel(wallet['name'] ?? '');
    final pkg = wallet['package'] ?? '';
    if (pkg.isEmpty) {
      showToast(
        context,
        'Dompet ini belum bisa dibuka dari Saku. Pilih dompet atau bank lain, atau buka sendiri dari layar utama.',
        isError: true,
      );
      return;
    }
    // Langkah 1 — konfirmasi eksplisit. TIDAK ADA intent di sini.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kirim ke $label?'),
        content: Text(
          'Saku tidak memindahkan uang — $label akan terbuka dan kamu yang menyelesaikan pembayaran.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Buka Wallet'),
          ),
        ],
      ),
    );
    // Batal / dialog ditutup tanpa konfirmasi → tidak ada intent.
    if (confirmed != true) return;
    if (!mounted) return;
    // Langkah 2 — gerbang Mode Tegas (perilaku lama, kini sesudah
    // konfirmasi, bukan sebelum). Tetap eksplisit: buka kunci dulu.
    final state = AppState.instance;
    if (state.strictLockedNow) {
      showToast(
        context,
        'Mode Tegas lagi mengunci tombol ini. Buka kuncinya dulu, pakai jeda dan kalimatnya.',
        isError: true,
      );
      final lock = state.strictLock();
      final worst = lock.overBuckets.isNotEmpty ? lock.overBuckets.first : null;
      if (worst != null) {
        final ok = await runStrictUnlock(
          context,
          expectedSentence: buildUnlockSentence(worst.bucket, worst.over),
          title: 'Buka Mode Tegas',
          bucket: worst.bucket,
          overAmount: worst.over,
        );
        if (!mounted) return;
        if (!ok) return;
      } else {
        return;
      }
    }
    // Langkah 3 — HANYA di sini intent buka aplikasi dipanggil.
    // Keputusan app-vs-store ada di decideHandoffLaunch: Play Store
    // hanya dibuka bila aplikasi YAKIN tidak terpasang.
    final installed = await NativeBridge.isAppInstalled(pkg);
    if (!mounted) return;
    final action =
        decideHandoffLaunch(packageName: pkg, installed: installed);
    final manualMsg =
        'Kalau $label tidak terbuka, buka sendiri dari layar utama, lalu tempel kode bayarnya atau pindai QR di atas.';
    if (action == HandoffLaunchAction.openStore) {
      final store = await NativeBridge.openStoreListing(pkg);
      if (!mounted) return;
      showToast(
        context,
        store
            ? '$label belum terpasang — membuka halaman Play Store-nya.'
            : manualMsg,
        isError: !store,
      );
      return;
    }
    var opened = await NativeBridge.openApp(pkg);
    if (!opened) {
      // Aplikasi tidak mau terbuka (intent gagal / pemeriksaan tadi
      // tidak tersedia): cadangan terakhir adalah halaman Play Store.
      // Di titik ini status terpasangnya TIDAK pasti, jadi pesannya
      // netral — jangan mengklaim "belum terpasang".
      opened = await NativeBridge.openStoreListing(pkg);
      if (!mounted) return;
      showToast(
        context,
        opened ? 'Membuka halaman Play Store $label.' : manualMsg,
        isError: !opened,
      );
      return;
    }
    if (!mounted) return;
    showToast(context, 'Membuka $label…');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final walletLabel = _walletLabel(tx.wallet);
    return Container(
      decoration: BoxDecoration(
        color: context.palette.card.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        border: Border.all(color: context.palette.glassBorder),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: SakuSheetHandle()),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Bayar dengan…',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                const CoachHelpButton(feature: CoachFeature.handoff),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'Pilih dompet buat bayar. Sebelum dompetnya dibuka, Saku tanya dulu ke kamu.',
              style: TextStyle(color: context.palette.muted),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Avatar(name: tx.merchant),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.merchant,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${state.displayAmt(tx.amount)} · $walletLabel',
                        style: TextStyle(color: context.palette.muted),
                      ),
                    ],
                  ),
                ),
                StatusPill(status: tx.status),
              ],
            ),
            const SizedBox(height: 16),
            if (_showQr && widget.payload != null) ...[
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  // QR quiet zone: stays white in both themes —
                  // scanners need the white border to read the code.
                  color: Colors.white,
                  child: QrImageView(
                    data: widget.payload!,
                    size: 200,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tunjukkan QR ini ke kasir, atau pindai dari aplikasi dompetmu.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
            ],
            // Daftar dompet. Mengetuk salah satu HANYA membuka dialog
            // konfirmasi — tidak pernah langsung membuka aplikasi.
            const Text(
              'Dompet / Bank',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: context.palette.border),
                borderRadius: BorderRadius.circular(AppRadii.row),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < wallets.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, color: context.palette.border),
                    Material(
                      color: Colors.transparent,
                      child: ListTile(
                        key: ValueKey(
                            'wallet-tile-${wallets[i]['name']}'),
                        leading: Avatar(name: _walletLabel(wallets[i]['name']!)),
                        title: Text(_walletLabel(wallets[i]['name']!)),
                        subtitle: wallets[i]['name'] == tx.wallet
                            ? const Text('Dipilih dari scan')
                            : null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _confirmAndOpen(wallets[i]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.payload == null
                        ? null
                        : () async {
                            await Clipboard.setData(
                                ClipboardData(text: widget.payload!));
                            SakuHaptics.tap();
                            if (context.mounted) {
                              showToast(context, 'Kode bayar disalin.');
                            }
                          },
                    icon: const Icon(Icons.copy),
                    label: const Text('Salin Kode Bayar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.payload == null
                        ? null
                        : () => setState(() => _showQr = !_showQr),
                    icon: const Icon(Icons.qr_code),
                    label: Text(_showQr ? 'Sembunyikan QR' : 'Tampilkan QR'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: context.palette.teal,
                    ),
                    onPressed: tx.status == 'Paid'
                        ? null
                        : () async {
                            await state.updateTransaction(
                                tx.copyWith(status: 'Paid'));
                            await HapticFeedback.lightImpact();
                            if (context.mounted) {
                              showToast(context, 'Ditandai lunas.');
                              Navigator.of(context).pop();
                            }
                          },
                    child: const Text('Tandai Lunas'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Tutup'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Saku tidak pernah mengirim uang sendiri.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.palette.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Kode QRIS tidak pernah disimpan atau dikirim ke server.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lembar bayar: Buka Aplikasi / Salin Kode / Tampilkan QR Lagi /
/// Tandai Lunas / Tutup. Kode QRIS hanya di memori untuk lembar ini —
/// TIDAK PERNAH disimpan, disinkronkan, atau diekspor.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models.dart';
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
}) {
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

  Future<void> _openApp() async {
    final state = AppState.instance;
    if (state.strictLockedNow) {
      showToast(context,
          'Mode Tegas mengunci Buka Aplikasi — buka kunci dulu dengan jeda kesadaran.',
          isError: true);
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
    final wallet = wallets.firstWhere(
      (w) => w['name'] == tx.wallet,
      orElse: () => wallets.last,
    );
    final pkg = wallet['package'] ?? '';
    if (pkg.isEmpty) {
      showToast(context,
          'Pilih dompet/bank dengan package Android, atau buka manual.',
          isError: true);
      return;
    }
    final opened = await NativeBridge.openApp(pkg);
    if (!mounted) return;
    showToast(context, opened
        ? 'Membuka ${_walletLabel(tx.wallet)}…'
        : 'Jika aplikasi tidak terbuka, buka manual ${_walletLabel(tx.wallet)} lalu tempel kode atau pindai QR yang ditampilkan.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final walletLabel = _walletLabel(tx.wallet);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        border: Border.all(color: AppColors.glassBorder),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Bayar dengan…',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          const Text(
            'Pilih dompetmu untuk menyelesaikan pembayaran.',
            style: TextStyle(color: AppColors.muted),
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
                      style: const TextStyle(color: AppColors.muted),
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
                color: Colors.white,
                child: QrImageView(
                  data: widget.payload!,
                  size: 200,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tunjukkan QR ini ke kasir / pindai dari aplikasi dompetmu.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: _openApp,
            icon: const Icon(Icons.open_in_new),
            label: Text('Buka $walletLabel'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.payload == null
                      ? null
                      : () async {
                          await Clipboard.setData(
                              ClipboardData(text: widget.payload!));
                          await HapticFeedback.lightImpact();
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
                    backgroundColor: AppColors.teal,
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
          const SizedBox(height: 8),
          const Text(
            'Kode QRIS tidak pernah disimpan atau dikirim ke server.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

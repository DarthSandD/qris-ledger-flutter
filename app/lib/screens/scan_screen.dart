/// Scan QRIS: kamera + tempel kode + demo + catat manual.
/// Alur: Scan → Konfirmasi → Selesai (maksimal 3 ketukan).
/// Pada scan: cek CRC dulu; CRC tidak valid tidak pernah lanjut.
/// Catat manual adalah satu lembar: nominal + kategori + dompet
/// (+ penjual / catatan opsional), tanpa QR.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';
import 'handoff_sheet.dart';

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

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController();
  final _paste = TextEditingController();
  bool _torchOn = false;
  bool _handling = false;
  String? _payload; // hanya di memori, tidak pernah disimpan

  @override
  void dispose() {
    _controller.dispose();
    _paste.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handling) return;
    final raw = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
    if (raw == null || raw.isEmpty) return;
    _handling = true;
    _handlePayload(raw);
  }

  void _handlePayload(String raw) {
    QrisParsed parsed;
    try {
      parsed = parseQRIS(raw);
    } catch (e) {
      _handling = false;
      showToast(context, 'QR tidak valid: $e', isError: true);
      return;
    }
    if (!parsed.crcValid) {
      _handling = false;
      showToast(
        context,
        'CRC TIDAK VALID — jangan bayar dari QR ini',
        isError: true,
      );
      return;
    }
    _payload = raw;
    _showConfirm(parsed);
  }

  Future<void> _saveAndHandoff(Transaction tx) async {
    await AppState.instance.addTransaction(tx);
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    showToast(context, 'Disimpan sebagai Menunggu.');
    await showHandoffSheet(
      context,
      tx: tx,
      payload: _payload,
    );
    _payload = null;
    _handling = false;
  }

  void _showConfirm(QrisParsed parsed) {
    final amountCtrl = TextEditingController(
      text: parsed.amount != null ? parsed.amount!.toInt().toString() : '',
    );
    String wallet = wallets.first['name']!;
    String category = cats.first;
    final noteCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final amount =
                double.tryParse(amountCtrl.text.replaceAll(',', '')) ?? 0;
            // Penjaga pra-simpan: simulasi mendorong kantong melewati batas.
            String? guard;
            if (amount > 0) {
              final state = AppState.instance;
              final bucket = bucketForCategory(category);
              if (bucket != null && bucket != 'Savings') {
                final statuses = state.bucketStatuses();
                final st = statuses.firstWhere((s) => s.bucket == bucket);
                final newSpent = st.spent + amount.round();
                if (st.limit > 0 && newSpent > st.limit) {
                  final newPct = newSpent / st.limit * 100;
                  final over = newSpent - st.limit;
                  guard =
                      'Ini akan mendorong $bucket ke ${newPct.round()}% (lewat ${formatIdr(over)}). Tetap simpan?';
                }
              }
            }
            return Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.sheet),
                ),
                border: Border.all(color: AppColors.glassBorder),
              ),
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 12,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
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
                    Row(
                      children: [
                        Avatar(name: parsed.merchantName, radius: 26),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            parsed.merchantName.isEmpty
                                ? '(Penjual tidak dikenal)'
                                : parsed.merchantName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${parsed.city} · NMID ${parsed.nmid} · MCC ${parsed.mcc}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountCtrl,
                      enabled: !parsed.amountLocked,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Nominal (Rp)',
                        helperText: parsed.amountLocked
                            ? 'Nominal terkunci dari QR (dinamis)'
                            : 'QR statis — isi nominal sendiri',
                      ),
                      onChanged: (_) => setSheet(() {}),
                    ),
                    if (!parsed.amountLocked) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [10000, 20000, 50000, 100000, 200000]
                            .map((v) => ActionChip(
                                  label: Text(formatIdr(v)),
                                  onPressed: () {
                                    amountCtrl.text = v.toString();
                                    setSheet(() {});
                                  },
                                ))
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: wallet,
                      items: wallets
                          .map((w) => DropdownMenuItem(
                                value: w['name']!,
                                child: Text(_walletLabel(w['name']!)),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setSheet(() => wallet = v ?? wallet),
                      decoration:
                          const InputDecoration(labelText: 'Dompet / Bank'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      items: cats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setSheet(() => category = v ?? category),
                      decoration:
                          const InputDecoration(labelText: 'Kategori'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Catatan (opsional)'),
                    ),
                    if (guard != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          guard,
                          style: const TextStyle(
                              color: AppColors.amberDark),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        final amt =
                            double.tryParse(amountCtrl.text) ?? 0;
                        if (amt <= 0) {
                          showToast(context, 'Isi nominal dulu.',
                              isError: true);
                          return;
                        }
                        final tx = Transaction(
                          id: 'tx_${DateTime.now().millisecondsSinceEpoch}',
                          ts: DateTime.now().millisecondsSinceEpoch,
                          merchant: parsed.merchantName,
                          city: parsed.city,
                          nmid: parsed.nmid,
                          mcc: parsed.mcc,
                          amount: amt.round(),
                          category: category,
                          wallet: wallet,
                          note: noteCtrl.text,
                          status: 'Pending',
                        );
                        Navigator.of(ctx).pop();
                        _saveAndHandoff(tx);
                      },
                      child: const Text('Simpan sebagai Menunggu'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _handling = false;
                      },
                      child: const Text('Batal'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).then((_) {
      if (mounted && _handling) _handling = false;
    });
  }

  /// Catat manual: satu lembar — nominal + kategori + dompet
  /// (+ penjual / catatan opsional). Tanpa QR, tanpa payload.
  void _showManual() {
    final merchantCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String wallet = wallets.first['name']!;
    String category = cats.first;
    final noteCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            return Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.sheet),
                ),
                border: Border.all(color: AppColors.glassBorder),
              ),
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 12,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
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
                      'Catat manual',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tanpa scan — isi nominal, kategori, dan dompet.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: merchantCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Penjual (opsional)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Nominal (Rp)'),
                      onChanged: (_) => setSheet(() {}),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [10000, 20000, 50000, 100000, 200000]
                          .map((v) => ActionChip(
                                label: Text(formatIdr(v)),
                                onPressed: () {
                                  amountCtrl.text = v.toString();
                                  setSheet(() {});
                                },
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: wallet,
                      items: wallets
                          .map((w) => DropdownMenuItem(
                                value: w['name']!,
                                child: Text(_walletLabel(w['name']!)),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setSheet(() => wallet = v ?? wallet),
                      decoration:
                          const InputDecoration(labelText: 'Dompet / Bank'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      items: cats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setSheet(() => category = v ?? category),
                      decoration:
                          const InputDecoration(labelText: 'Kategori'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Catatan (opsional)'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        final amt =
                            double.tryParse(amountCtrl.text) ?? 0;
                        if (amt <= 0) {
                          showToast(context, 'Isi nominal dulu.',
                              isError: true);
                          return;
                        }
                        final merchant =
                            merchantCtrl.text.trim().isEmpty
                                ? 'Catatan manual'
                                : merchantCtrl.text.trim();
                        final tx = Transaction(
                          id: 'tx_${DateTime.now().millisecondsSinceEpoch}',
                          ts: DateTime.now().millisecondsSinceEpoch,
                          merchant: merchant,
                          city: '',
                          nmid: '',
                          mcc: '',
                          amount: amt.round(),
                          category: category,
                          wallet: wallet,
                          note: noteCtrl.text,
                          status: 'Pending',
                        );
                        _payload = null;
                        Navigator.of(ctx).pop();
                        _saveAndHandoff(tx);
                      },
                      child: const Text('Simpan'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Batal'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              MobileScanner(
                controller: _controller,
                onDetect: _onDetect,
              ),
              // Judul + subjudul layar, di atas pratinjau kamera.
              Positioned(
                top: 16,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scan QRIS',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Arahkan kamera ke kode QRIS.',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              // Bingkai sudut (elemen pahlawan scan).
              Center(
                child: SizedBox(
                  width: 260,
                  height: 260,
                  child: CustomPaint(painter: _CornerPainter()),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: FloatingActionButton.small(
                  heroTag: 'torch',
                  onPressed: () async {
                    await _controller.toggleTorch();
                    setState(() => _torchOn = !_torchOn);
                  },
                  child: Icon(
                      _torchOn ? Icons.flash_on : Icons.flash_off),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _paste,
                decoration: InputDecoration(
                  labelText: 'Tempel kode QRIS',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () {
                      if (_paste.text.trim().isEmpty) return;
                      _handlePayload(_paste.text.trim());
                    },
                  ),
                ),
                onSubmitted: _handlePayload,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          _handlePayload(buildSampleQRIS(true)),
                      child: const Text('Demo QRIS (dinamis)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          _handlePayload(buildSampleQRIS(false)),
                      child: const Text('Demo QRIS (statis)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _showManual,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Catat manual'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 32.0;
    final corners = [
      [const Offset(0, len), const Offset(0, 0), const Offset(len, 0)],
      [
        Offset(size.width - len, 0),
        Offset(size.width, 0),
        Offset(size.width, len)
      ],
      [
        Offset(size.width, size.height - len),
        Offset(size.width, size.height),
        Offset(size.width, size.height - len)
      ],
      [
        Offset(len, size.height),
        Offset(0, size.height),
        Offset(0, size.height - len)
      ],
    ];
    for (final c in corners) {
      final path = Path()
        ..moveTo(c[0].dx, c[0].dy)
        ..lineTo(c[1].dx, c[1].dy)
        ..lineTo(c[2].dx, c[2].dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

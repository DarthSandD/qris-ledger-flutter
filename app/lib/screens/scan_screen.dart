/// Scan QRIS: kamera + tempel kode + demo + catat manual.
/// Alur: Scan → Konfirmasi → Selesai (maksimal 3 ketukan).
/// Pada scan: cek CRC dulu; CRC tidak valid tidak pernah lanjut.
/// Catat manual adalah satu lembar: nominal + kategori + dompet
/// (+ penjual / catatan opsional), tanpa QR.
library;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../capture.dart';
import '../coach.dart';
import '../format/rupiah.dart';
import '../models.dart';
import '../motion.dart';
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
        'Kode QR ini tidak valid. Jangan bayar pakai QR ini.',
        isError: true,
      );
      return;
    }
    _payload = raw;
    _showConfirm(parsed);
  }

  Future<void> _saveAndHandoff(Transaction tx) async {
    // Android 13+: the 10-minute "Sudah bayar?" fallback reminder
    // needs the runtime notification permission. Ask once, in context.
    try {
      await Permission.notification.request();
    } catch (_) {}
    await AppState.instance.addTransaction(tx);
    SakuHaptics.scanSuccess();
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
      text: parsed.amount != null ? formatRupiah(parsed.amount!.toInt()) : '',
    );
    String wallet = wallets.first['name']!;
    String category = cats.first;
    final noteCtrl = TextEditingController();
    // Tracks whether the over-limit guard has already buzzed, so the
    // heavy limit haptic fires once per appearance, not per rebuild.
    var guardBuzzed = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final amount =
                parseRupiah(amountCtrl.text).toDouble();
            // Cek impuls pra-bayar: sisa kantong setelah ini + total
            // hari ini + pembelian ke berapa. Fakta saja, tanpa
            // kalimat menghakimi.
            ImpulseCheck? impulse;
            if (amount > 0) {
              final state = AppState.instance;
              impulse = impulseCheck(
                txs: state.transactions,
                category: category,
                amount: amount.round(),
                statuses: state.bucketStatuses(),
                hasSalary: state.salary.salary > 0,
              );
            }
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
                      'Simpan ini bikin $bucket naik ke ${newPct.round()}% (lewat ${formatIdr(over)}). Tetap simpan?';
                }
              }
            }
            // Limit moment: the guard just appeared → one heavy buzz.
            // Post-frame so no side effect runs during build; resets
            // when the guard clears so it can buzz again if it returns.
            if (guard != null && !guardBuzzed) {
              guardBuzzed = true;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => SakuHaptics.limitReached(),
              );
            } else if (guard == null) {
              guardBuzzed = false;
            }
            return Container(
              decoration: BoxDecoration(
                color: context.palette.card.withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.sheet),
                ),
                border: Border.all(color: context.palette.glassBorder),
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
                    const Center(child: SakuSheetHandle()),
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
                      style: TextStyle(color: context.palette.muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountCtrl,
                      enabled: !parsed.amountLocked,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: const [ThousandSeparatorInputFormatter()],
                      decoration: InputDecoration(
                        labelText: 'Nominal (Rp)',
                        helperText: parsed.amountLocked
                            ? 'Nominal dari QR, tidak bisa diubah'
                            : 'QR ini tidak ada nominalnya, isi sendiri ya',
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
                                    amountCtrl.text = formatRupiah(v);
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
                    if (impulse != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.palette.teal
                              .withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (impulse.pocketLine != null)
                              Text(
                                impulse.pocketLine!,
                                style: TextStyle(
                                  color: context.palette.tealDark,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            Text(
                              impulse.todayLine,
                              style: TextStyle(
                                color: context.palette.tealDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (guard != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.palette.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          guard,
                          style: TextStyle(
                              color: context.palette.amberDark),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        final amt =
                            parseRupiah(amountCtrl.text).toDouble();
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
                color: context.palette.card.withValues(alpha: 0.96),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.sheet),
                ),
                border: Border.all(color: context.palette.glassBorder),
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
                    const Center(child: SakuSheetHandle()),
                    const SizedBox(height: 14),
                    const Text(
                      'Catat manual',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Isi sendiri: nominal, kategori, dan dompet.',
                      style: TextStyle(color: context.palette.muted),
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
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: const [ThousandSeparatorInputFormatter()],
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
                                  amountCtrl.text = formatRupiah(v);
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
                            parseRupiah(amountCtrl.text).toDouble();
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
                          source: 'manual',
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
    return CoachTrigger(
      feature: CoachFeature.scan,
      child: Column(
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
              // Scan-bracket corners (Saku motif, shared widget).
              const Center(
                child: SakuScanFrame(),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CoachHelpButton(
                      feature: CoachFeature.scan,
                      onDark: true,
                    ),
                    const SizedBox(width: 8),
                    FloatingActionButton.small(
                      heroTag: 'torch',
                      onPressed: () async {
                        await _controller.toggleTorch();
                        setState(() => _torchOn = !_torchOn);
                      },
                      child: Icon(
                          _torchOn ? Icons.flash_on : Icons.flash_off),
                    ),
                  ],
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
      ),
    );
  }
}

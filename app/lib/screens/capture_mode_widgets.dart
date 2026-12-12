/// Cara mencatat UI: mode cards, Otomatis explanation, wallet picker.
///
/// Shared by first-setup onboarding, the one-time post-update prompt,
/// and Settings, so the choice reads identically everywhere. Bahasa
/// first, calm copy, red never used here (Scan/urgent only).
library;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../capture.dart';
import '../motion.dart';
import '../native.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';

/// Display label for a wallet (stored names never change).
String captureWalletLabel(String raw) {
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

/// Wallets the Otomatis listener may read: every handoff target with
/// a real package name.
List<Map<String, String>> get autoWalletOptions =>
    wallets.where((w) => (w['package'] ?? '').isNotEmpty).toList();

class CaptureModeCards extends StatelessWidget {
  const CaptureModeCards({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final CaptureMode selected;
  final void Function(CaptureMode mode) onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ModeCard(
          icon: Icons.qr_code_scanner_rounded,
          title: 'Scan Dulu',
          badge: 'Dipilih',
          body: 'Scan QRIS di Saku sebelum bayar. Saku ingatkan sisa '
              'kantongmu, lalu buka aplikasi pembayaranmu.',
          footnote: 'Tanpa izin tambahan.',
          selected: selected == CaptureMode.scanFirst,
          onTap: () => onSelect(CaptureMode.scanFirst),
        ),
        const SizedBox(height: 12),
        _ModeCard(
          icon: Icons.notifications_active_outlined,
          title: 'Otomatis',
          body: 'Bayar seperti biasa di aplikasi mana pun. Saku baca '
              'notifikasi pembayaran berhasil dan catat sendiri.',
          footnote: 'Perlu izin akses notifikasi. '
              'Hanya aplikasi yang kamu pilih.',
          selected: selected == CaptureMode.automatic,
          onTap: () => onSelect(CaptureMode.automatic),
        ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    this.badge,
    required this.body,
    required this.footnote,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? badge;
  final String body;
  final String footnote;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? palette.teal.withValues(alpha: 0.10) : palette.card,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: selected ? palette.teal : palette.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: selected ? palette.tealDark : palette.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
                if (badge != null && selected)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: palette.teal.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        color: palette.tealDark,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle_rounded, color: palette.tealDark),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: TextStyle(color: palette.muted)),
            const SizedBox(height: 6),
            Text(
              footnote,
              style: TextStyle(
                color: palette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plain-language read / never-read lists for Otomatis. Mirrors the
/// Bantu Isi card pattern users already trust.
class OtomatisExplanation extends StatelessWidget {
  const OtomatisExplanation({super.key});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: context.palette.muted, fontSize: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Yang dibaca Saku, hanya dari aplikasi yang kamu pilih:\n'
          '• Nominal pembayaran yang berhasil.\n'
          '• Nama toko atau penjualnya.\n'
          '• Aplikasi sumbernya, misalnya GoPay.',
          style: style,
        ),
        const SizedBox(height: 8),
        Text(
          'Yang TIDAK pernah dibaca:\n'
          '• Isi chat dan pesan pribadi.\n'
          '• Kode OTP dan kata sandi.\n'
          '• Saldo rekening atau dompetmu.\n'
          '• Notifikasi aplikasi lain di luar pilihanmu.\n'
          'Teks notifikasi aslinya tidak disimpan dan tidak dikirim '
          'ke mana pun. Yang dicatat hanya nominal, toko, dan '
          'aplikasi sumbernya, di HP ini.',
          style: style,
        ),
      ],
    );
  }
}

/// Wallet picker checkboxes for Otomatis. Controlled by the caller.
class AutoWalletPicker extends StatelessWidget {
  const AutoWalletPicker({
    super.key,
    required this.selectedPackages,
    required this.onToggle,
  });

  final Set<String> selectedPackages;
  final void Function(String package, bool selected) onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Aplikasi yang boleh dibaca notifikasinya:',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        for (final w in autoWalletOptions)
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(captureWalletLabel(w['name']!)),
            value: selectedPackages.contains(w['package']),
            onChanged: (v) => onToggle(w['package']!, v ?? false),
          ),
      ],
    );
  }
}

/// Full Otomatis setup flow as a sheet: explanation, system
/// notification-access grant, wallet picker. Returns true when the
/// user finished with Otomatis active (permission granted and at
/// least the picker confirmed). Declining at any point returns false
/// and leaves the mode untouched, so callers fall back to Scan Dulu
/// with no dead end.
Future<bool> showOtomatisSetup(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _OtomatisSetupSheet(),
  );
  return result ?? false;
}

class _OtomatisSetupSheet extends StatefulWidget {
  const _OtomatisSetupSheet();

  @override
  State<_OtomatisSetupSheet> createState() => _OtomatisSetupSheetState();
}

class _OtomatisSetupSheetState extends State<_OtomatisSetupSheet>
    with WidgetsBindingObserver {
  bool _granted = false;
  bool _checking = true;
  late Set<String> _packages;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _packages = {...AppState.instance.autoWalletPackages};
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from system Settings: re-check the grant.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final granted = await NativeBridge.isNotificationAccessEnabled();
    if (mounted) {
      setState(() {
        _granted = granted;
        _checking = false;
      });
    }
  }

  Future<void> _finish() async {
    // Android 13+: Saku's own "Tercatat" notification needs the
    // runtime notification permission. Ask once, here, in context.
    try {
      await Permission.notification.request();
    } catch (_) {}
    final state = AppState.instance;
    await state.setAutoWalletPackages(_packages);
    await state.setCaptureMode(CaptureMode.automatic);
    await state.drainAutoPayments();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Material(
        color: Colors.transparent,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SakuSheetHandle()),
              const SizedBox(height: 14),
              const Text(
                'Nyalakan Otomatis',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const OtomatisExplanation(),
              const SizedBox(height: 16),
              Text(
                _checking
                    ? 'Memeriksa izin akses notifikasi...'
                    : _granted
                        ? 'Status izin akses notifikasi: AKTIF.'
                        : 'Status izin akses notifikasi: BELUM AKTIF. '
                            'Izin ini kamu berikan sendiri di Pengaturan '
                            'sistem; Saku tidak bisa menyalakannya sendiri.',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _granted ? palette.tealDark : palette.muted,
                ),
              ),
              if (!_granted) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () =>
                      NativeBridge.openNotificationAccessSettings(),
                  child: const Text('Buka Pengaturan Akses Notifikasi'),
                ),
              ],
              const SizedBox(height: 16),
              AutoWalletPicker(
                selectedPackages: _packages,
                onToggle: (pkg, selected) => setState(() {
                  if (selected) {
                    _packages.add(pkg);
                  } else {
                    _packages.remove(pkg);
                  }
                }),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _granted && _packages.isNotEmpty ? _finish : null,
                child: const Text('Pakai Otomatis'),
              ),
              if (_granted && _packages.isEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Pilih minimal satu aplikasi dulu ya.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.muted, fontSize: 12),
                ),
              ],
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Nanti saja, pakai Scan Dulu'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

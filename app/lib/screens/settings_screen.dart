/// Pengaturan: Mode Tegas, PIN, cadangan, privasi, akun, sinkron.
/// Semua label berbahasa Indonesia. "Strict Mode" disebut "Mode Tegas".
library;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../brand.dart';
import '../capture.dart';
import '../coach.dart';
import '../native.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';
import 'akun_section.dart';
import 'capture_mode_widgets.dart';
import 'pending_confirm_sheet.dart';
import 'unlock_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _usageGranted = false;
  bool _overlayGranted = false;
  bool _a11yGranted = false;
  bool _notifGranted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshGrants();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshGrants();
  }

  Future<void> _refreshGrants() async {
    final u = await NativeBridge.isUsageGranted();
    final o = await NativeBridge.isOverlayGranted();
    final a = await NativeBridge.isAccessibilityEnabled();
    final n = await NativeBridge.isNotificationAccessEnabled();
    if (mounted) {
      setState(() {
        _usageGranted = u;
        _overlayGranted = o;
        _a11yGranted = a;
        _notifGranted = n;
      });
    }
  }

  Future<void> _toggleAutofill(bool value) async {
    await AppState.instance.setAutofillEnabled(value);
    if (mounted) {
      showToast(
        context,
        value
            ? 'Bantu Isi Nominal aktif. Saku tetap bertanya dulu sebelum dompet dibuka.'
            : 'Bantu Isi Nominal dimatikan.',
      );
    }
  }

  Future<void> _toggleStrict(bool value) async {
    // Mode Tegas coach first (one sheet at a time), then the toggle.
    await maybeShowCoach(context, CoachFeature.strict);
    if (!mounted) return;
    final state = AppState.instance;
    if (!value) {
      // Mematikan butuh alur kesadaran.
      final ok = await runStrictUnlock(
        context,
        expectedSentence: strictOffSentence,
        title: 'Matikan Mode Tegas',
        bucket: 'Strict',
        overAmount: 0,
      );
      if (!ok) return;
    }
    await state.saveStrictCfg({
      'enabled': value,
      'buckets': state.strictCfg['buckets'],
    });
    if (mounted) {
      showToast(context,
          value ? 'Mode Tegas aktif.' : 'Mode Tegas dimatikan.');
    }
  }

  Future<void> _toggleBucket(String bucket, bool value) async {
    final state = AppState.instance;
    final buckets = Map<String, dynamic>.from(
        (state.strictCfg['buckets'] as Map?) ?? {});
    buckets[bucket] = value;
    await state.saveStrictCfg({
      'enabled': state.strictCfg['enabled'],
      'buckets': buckets,
    });
  }

  Future<void> _pinDialog() async {
    // PIN coach first (one sheet at a time), then the PIN dialog.
    await maybeShowCoach(context, CoachFeature.pin);
    if (!mounted) return;
    final state = AppState.instance;
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(state.pinSet ? 'Ubah PIN' : 'Buat PIN'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(
              labelText: 'PIN (4–6 digit)', counterText: ''),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok == true && ctrl.text.length >= 4) {
      await state.setPin(ctrl.text);
      if (mounted) showToast(context, 'PIN disimpan di perangkat.');
    } else if (ok == true) {
      if (mounted) showToast(context, 'PIN minimal 4 digit.', isError: true);
    }
  }

  Future<void> _importDialog() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Impor JSON'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Tempel isi file cadangan JSON',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Impor')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final msg = await AppState.instance.importJson(ctrl.text);
      if (mounted) showToast(context, msg);
    } catch (e) {
      if (mounted) showToast(context, 'Gagal impor: $e', isError: true);
    }
  }

  Future<void> _clearDialog() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus semua data?'),
        content: const Text(
            'Semua transaksi, gaji, dan log di perangkat ini akan dihapus. Tindakan ini tidak dapat dibatalkan.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal')),
          FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.palette.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Hapus semua')),
        ],
      ),
    );
    if (ok == true) {
      await AppState.instance.clearAll();
      if (mounted) showToast(context, 'Semua data dihapus.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pengaturan'),
            Text(
              'PIN, ekspor, dan akunmu.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.palette.muted,
              ),
            ),
          ],
        ),
      ),
      body: AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final strictEnabled = state.strictCfg['enabled'] == true;
          final buckets = (state.strictCfg['buckets'] as Map?) ?? {};
          final lock = state.strictLock();
          final nativeActive =
              strictEnabled && _usageGranted && _overlayGranted;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Akun + sinkron (Google sign-in lives in AkunSection).
                const AkunSection(),
                const SizedBox(height: 12),
                // Keamanan — brand promise + "Kenapa Aman?" entry point.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: context.palette.teal.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.shield_outlined,
                                color: context.palette.tealDark,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                SakuBrand.headline,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          SakuBrand.knowBeforeGone,
                          style: TextStyle(color: context.palette.muted),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => openKenapaAman(context),
                          icon: const Icon(Icons.verified_user_outlined),
                          label: const Text(KenapaAmanContent.title),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Tampilan — Terang / Gelap / Ikuti Sistem (v2.3.0).
                const TampilanSection(),
                const SizedBox(height: 12),
                // Mode Tegas.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Mode Tegas',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ),
                            const CoachHelpButton(
                              feature: CoachFeature.strict,
                              compact: true,
                            ),
                            Switch(
                              value: strictEnabled,
                              onChanged: _toggleStrict,
                            ),
                          ],
                        ),
                        Text(
                          'Saku mengunci aplikasi dompet kalau kantongnya sudah habis. '
                          'Bukanya: tunggu jeda, lalu ketik kalimat kesadaranmu.',
                          style: TextStyle(
                              color: context.palette.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Status saat ini: ${lock.locked ? 'TERKUNCI' : 'tidak terkunci'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: lock.locked
                                ? context.palette.primaryDark
                                : context.palette.tealDark,
                          ),
                        ),
                        Text(
                          'Pemblokiran di perangkat: ${nativeActive ? 'AKTIF' : 'TIDAK AKTIF'}'
                          ' (Usage Access: ${_usageGranted ? 'diberikan' : 'belum'} · '
                          'Overlay: ${_overlayGranted ? 'diberikan' : 'belum'})',
                          style: TextStyle(
                              color: context.palette.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () async {
                                await NativeBridge.openUsageSettings();
                                await _refreshGrants();
                              },
                              child: const Text('Beri Usage Access'),
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                await NativeBridge.openOverlaySettings();
                                await _refreshGrants();
                              },
                              child: const Text('Beri Izin Overlay'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text('Kantong yang dikunci:'),
                        CheckboxListTile(
                          title: const Text('Kebutuhan'),
                          value: buckets['Needs'] != false,
                          onChanged: (v) => _toggleBucket('Needs', v ?? true),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                        CheckboxListTile(
                          title: const Text('Keinginan'),
                          value: buckets['Wants'] != false,
                          onChanged: (v) => _toggleBucket('Wants', v ?? true),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                        if (state.strictLogs.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          const Text('Riwayat buka kunci:',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          for (final log in state.strictLogs.take(5))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                  '${log.bucket} · ${formatIdr(log.overAmount)}'),
                              subtitle: Text(log.reason),
                              trailing: Text(
                                DateTime.fromMillisecondsSinceEpoch(log.ts)
                                    .toString()
                                    .substring(0, 16),
                                style: TextStyle(
                                    color: context.palette.muted, fontSize: 11),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Bantu Isi Nominal — helper Aksesibilitas opt-in.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Bantu Isi Nominal',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ),
                            Switch(
                              value: state.autofillEnabled,
                              onChanged: _toggleAutofill,
                            ),
                          ],
                        ),
                        Text(
                          'Kalau kamu mengonfirmasi kirim ke dompet, Saku bisa '
                          'sekalian mengisikan nominalnya di aplikasi dompet itu, '
                          'jadi kamu tidak perlu mengetik ulang. Saku hanya mengisi '
                          'kolom nominal, lalu memeriksa digitnya sama dengan yang '
                          'kamu setujui di sini.',
                          style: TextStyle(
                              color: context.palette.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Yang TIDAK pernah dilakukan fitur ini:\n'
                          '• Mengetuk tombol Bayar atau tombol apa pun.\n'
                          '• Membaca atau mengisi kata sandi, PIN, atau kode OTP. '
                          'PIN dan biometrik di aplikasi dompet selalu kamu sendiri.\n'
                          '• Mengirim isi layar ke mana pun. Semua proses di HP ini, '
                          'tanpa jaringan, dan nominal yang terisi tidak disimpan.\n'
                          '• Bekerja tanpa konfirmasi. Setiap pengisian tetap mulai '
                          'dari ketukan dan konfirmasimu di Saku, dan cuma berlaku '
                          '3 menit untuk satu pembayaran.',
                          style: TextStyle(
                              color: context.palette.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Status izin Aksesibilitas: ${_a11yGranted ? 'AKTIF' : 'BELUM AKTIF'}. '
                          'Izin ini kamu berikan sendiri di Pengaturan sistem; '
                          'Saku tidak bisa menyalakannya sendiri.',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _a11yGranted
                                ? context.palette.tealDark
                                : context.palette.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () async {
                            await NativeBridge.openAccessibilitySettings();
                            await _refreshGrants();
                          },
                          child: const Text('Buka Pengaturan Aksesibilitas'),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Sebagian aplikasi bank memang memblokir bantuan '
                          'Aksesibilitas. Kalau begitu Saku berhenti membantu '
                          'diam-diam, dan kamu mengisi nominal seperti biasa.',
                          style: TextStyle(
                              color: context.palette.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),
                // Cara mencatat: Scan Dulu / Otomatis (capture modes).
                // Mirrors the Bantu Isi card pattern above.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Cara mencatat',
                            style:
                                TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(
                          'Sekarang: ${state.captureMode.label}. '
                          'Scan Dulu mencatat sebelum kamu bayar. '
                          'Otomatis mencatat dari notifikasi pembayaran '
                          'berhasil di aplikasi pilihanmu.',
                          style: TextStyle(
                              color: context.palette.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        CaptureModeCards(
                          selected: state.captureMode,
                          onSelect: (mode) async {
                            if (mode == state.captureMode) return;
                            if (mode == CaptureMode.automatic) {
                              final ok =
                                  await showOtomatisSetup(context);
                              if (!context.mounted) return;
                              showToast(
                                context,
                                ok
                                    ? 'Otomatis aktif. Pembayaran berikutnya tercatat sendiri.'
                                    : 'Tetap pakai Scan Dulu.',
                              );
                            } else {
                              await state
                                  .setCaptureMode(CaptureMode.scanFirst);
                              if (context.mounted) {
                                showToast(context,
                                    'Scan Dulu aktif. Saku berhenti membaca notifikasi.');
                              }
                            }
                            await _refreshGrants();
                          },
                        ),
                        const SizedBox(height: 12),
                        const OtomatisExplanation(),
                        const SizedBox(height: 8),
                        Text(
                          'Status izin akses notifikasi: '
                          '${_notifGranted ? 'AKTIF' : 'BELUM AKTIF'}. '
                          'Izin ini kamu berikan sendiri di Pengaturan '
                          'sistem; Saku tidak bisa menyalakannya sendiri.',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _notifGranted
                                ? context.palette.tealDark
                                : context.palette.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () async {
                            await NativeBridge
                                .openNotificationAccessSettings();
                            await _refreshGrants();
                          },
                          child: const Text(
                              'Buka Pengaturan Akses Notifikasi'),
                        ),
                        if (state.captureMode ==
                            CaptureMode.automatic) ...[
                          const SizedBox(height: 12),
                          AutoWalletPicker(
                            selectedPackages: state.autoWalletPackages,
                            onToggle: (pkg, selected) async {
                              final next = {
                                ...state.autoWalletPackages
                              };
                              if (selected) {
                                next.add(pkg);
                              } else {
                                next.remove(pkg);
                              }
                              await state.setAutoWalletPackages(next);
                            },
                          ),
                        ],
                        const SizedBox(height: 12),
                        const Text('Yang Saku baca',
                            style:
                                TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        if (state.autoTransactions.isEmpty)
                          Text(
                            'Belum ada catatan Otomatis. Nanti setiap '
                            'catatan otomatis muncul di sini: nominal, '
                            'toko, dan aplikasi sumbernya saja.',
                            style: TextStyle(
                                color: context.palette.muted,
                                fontSize: 12),
                          )
                        else
                          for (final tx
                              in state.autoTransactions.take(20))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                  '${tx.merchant} - ${state.displayAmt(tx.amount)}'),
                              subtitle: Text(
                                  'Otomatis - ${tx.sourceApp} - ${tx.category}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Hapus catatan ini',
                                onPressed: () async {
                                  await state.deleteTransaction(tx.id);
                                  if (context.mounted) {
                                    showToast(
                                        context, 'Catatan dihapus.');
                                  }
                                },
                              ),
                              onTap: () =>
                                  showEditEntrySheet(context, tx),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // PIN.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('PIN Aplikasi',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ),
                            const CoachHelpButton(
                              feature: CoachFeature.pin,
                              compact: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          state.pinSet
                              ? 'PIN aktif, dan cuma tersimpan di perangkat ini.'
                              : 'Belum ada PIN.',
                          style: TextStyle(color: context.palette.muted),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton(
                              onPressed: _pinDialog,
                              child: Text(
                                  state.pinSet ? 'Ubah PIN' : 'Buat PIN'),
                            ),
                            const SizedBox(width: 8),
                            if (state.pinSet)
                              OutlinedButton(
                                onPressed: () async {
                                  await state.removePin();
                                  if (context.mounted) {
                                    showToast(context, 'PIN dihapus.');
                                  }
                                },
                                child: const Text('Hapus PIN'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Cadangan.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Cadangan',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ),
                            const CoachHelpButton(
                              feature: CoachFeature.export,
                              compact: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                // Ekspor coach first (one sheet at a
                                // time), then the share sheet.
                                await maybeShowCoach(
                                    context, CoachFeature.export);
                                if (!context.mounted) return;
                                SharePlus.instance.share(
                                  ShareParams(
                                    text: state.exportCsv(),
                                    subject: 'Saku — cadangan CSV',
                                  ),
                                );
                              },
                              icon: const Icon(Icons.download),
                              label: const Text('Ekspor CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await maybeShowCoach(
                                    context, CoachFeature.export);
                                if (!context.mounted) return;
                                SharePlus.instance.share(
                                  ShareParams(
                                    text: state.exportJson(),
                                    subject: 'Saku — cadangan JSON',
                                  ),
                                );
                              },
                              icon: const Icon(Icons.download),
                              label: const Text('Ekspor JSON'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _importDialog,
                              icon: const Icon(Icons.upload),
                              label: const Text('Impor JSON'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _clearDialog,
                              icon: const Icon(Icons.delete_forever),
                              label: const Text('Hapus semua'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: context.palette.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Panduan: replay any per-feature coach on demand.
                const CoachGuideSection(),
                const SizedBox(height: 12),
                // Privasi.
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Privasi',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text(
                          '• Saku tidak pernah minta login bank. Tidak ada auto-pay, tidak ada auto-debit.\n'
                          '• Kode QRIS tidak disimpan dan tidak dikirim ke server.\n'
                          '• Mode Tegas cuma tahu aplikasi apa yang kamu buka. '
                          'Isi layar, ketikan, dan tangkapan layarmu tidak pernah dibaca.\n'
                          '• Otomatis hanya aktif kalau kamu memilihnya, dan hanya '
                          'membaca notifikasi pembayaran berhasil dari aplikasi '
                          'pilihanmu: nominal, nama toko, aplikasi sumber. Isi chat, '
                          'OTP, dan saldo tidak pernah dibaca, teks notifikasi '
                          'aslinya tidak disimpan.\n'
                          '• Bantu Isi Nominal hanya aktif kalau kamu menyalakannya, dan '
                          'hanya membaca balik kolom nominal yang baru diisinya untuk '
                          'memeriksa digitnya. Isi layar lain tidak dibaca, tidak dicatat.\n'
                          '• Data yang tersinkron cuma bisa dibuka akunmu sendiri. '
                          'Mode Tegas bisa kamu matikan kapan pun: lewat jeda dan kalimat tadi, '
                          'atau dari Pengaturan sistem (cabut Usage Access / Overlay).',
                          style: TextStyle(color: context.palette.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Tentang Saku — brand promises (from brand.dart).
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Tentang Saku',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(
                          SakuBrand.fullTagline,
                          style: TextStyle(color: context.palette.muted),
                        ),
                        const SizedBox(height: 12),
                        for (final promise in SakuBrand.promises)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                  color: context.palette.tealDark,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(promise)),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => openKenapaAman(context),
                          icon: const Icon(Icons.verified_user_outlined),
                          label: const Text(KenapaAmanContent.title),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  kindToneFooter(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: context.palette.muted, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Opens the "Kenapa Aman?" page. Shared entry point for Settings,
/// onboarding, and Scan — all link to this same page.
void openKenapaAman(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute(
      settings: const RouteSettings(name: SakuBrand.kenapaAmanRoute),
      builder: (_) => const KenapaAmanPage(),
    ),
  );
}

/// "Kenapa Aman?" — trust page (v2.2.0).
///
/// 4 trust points with icons + the merchant-mismatch danger line.
/// Content comes from [KenapaAmanContent] in brand.dart (exact strings).
/// Semantic states are icon + text (color-blind safe); the danger line
/// pairs amber + a warning icon + text, never color alone.
class KenapaAmanPage extends StatelessWidget {
  const KenapaAmanPage({super.key});

  static const routeName = '/kenapa-aman';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(KenapaAmanContent.title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: shield + headline + subtitle.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.palette.teal.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        color: context.palette.tealDark,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      SakuBrand.headline,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 19),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      KenapaAmanContent.subtitle,
                      style: TextStyle(color: context.palette.muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // 4 trust points.
            for (final point in KenapaAmanContent.points) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.palette.teal.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(point.icon, color: context.palette.tealDark),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              point.title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              point.body,
                              style: TextStyle(
                                  color: context.palette.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            // Merchant-mismatch danger line: amber + icon + text.
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.palette.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadii.card),
                border: Border.all(
                  color: context.palette.amber.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: context.palette.amberDark,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      KenapaAmanContent.dangerLine,
                      style: TextStyle(
                        color: context.palette.amberDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              kindToneFooter(),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Settings → Tampilan (v2.3.0): Terang / Gelap / Ikuti Sistem.
///
/// The picker's state lives in [AppThemeController] (single source of
/// truth); this widget only renders it and forwards taps. The whole app
/// re-themes immediately because every MaterialApp listens to the
/// controller. No coach: theme is not one of the 8 coached features.
class TampilanSection extends StatelessWidget {
  const TampilanSection({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ListenableBuilder(
      listenable: AppThemeController.instance,
      builder: (context, _) {
        final current = AppThemeController.instance.mode;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tampilan',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  'Terang untuk siang, Gelap untuk malam, atau ikuti sistem.',
                  style: TextStyle(color: palette.muted),
                ),
                const SizedBox(height: 12),
                for (final mode in AppThemeMode.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TampilanOption(
                      mode: mode,
                      selected: mode == current,
                      onTap: () async {
                        await AppThemeController.instance.setMode(mode);
                        if (context.mounted) {
                          showToast(context, 'Tampilan: ${mode.label}.');
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TampilanOption extends StatelessWidget {
  const _TampilanOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });
  final AppThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final icon = switch (mode) {
      AppThemeMode.light => Icons.light_mode_outlined,
      AppThemeMode.dark => Icons.dark_mode_outlined,
      AppThemeMode.system => Icons.brightness_auto_outlined,
    };
    final subtitle = switch (mode) {
      AppThemeMode.light => 'Latar terang, seperti kertas.',
      AppThemeMode.dark => 'Latar gelap, nyaman di malam hari.',
      AppThemeMode.system => 'Mengikuti pengaturan perangkat.',
    };
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? palette.teal.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? palette.teal : palette.border,
          ),
        ),
        child: Row(
          children: [
            Icon(icon,
                color: selected ? palette.tealDark : palette.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mode.label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(color: palette.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: palette.tealDark),
          ],
        ),
      ),
    );
  }
}

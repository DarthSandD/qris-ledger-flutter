/// Pengaturan: Mode Tegas, PIN, cadangan, privasi, akun, sinkron.
/// Semua label berbahasa Indonesia. "Strict Mode" disebut "Mode Tegas".
library;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../native.dart';
import '../qris_parser.dart';
import '../services/supabase_service.dart';
import '../store.dart';
import '../theme.dart';
import 'unlock_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _usageGranted = false;
  bool _overlayGranted = false;

  @override
  void initState() {
    super.initState();
    _refreshGrants();
  }

  Future<void> _refreshGrants() async {
    final u = await NativeBridge.isUsageGranted();
    final o = await NativeBridge.isOverlayGranted();
    if (mounted) {
      setState(() {
        _usageGranted = u;
        _overlayGranted = o;
      });
    }
  }

  Future<void> _toggleStrict(bool value) async {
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

  String _syncLabel() {
    switch (AppState.instance.syncStatus) {
      case SyncStatus.synced:
        return 'Tersinkron';
      case SyncStatus.pending:
        return 'Menunggu sinkron';
      case SyncStatus.offline:
        return 'Luring';
      case SyncStatus.localOnly:
        return 'Hanya lokal';
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final svc = SupabaseService.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pengaturan'),
            Text(
              'PIN, ekspor, dan akunmu.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.muted,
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
                // Akun + sinkron.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Akun & Sinkron',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text(
                          svc.isConfigured
                              ? (svc.currentUserEmail ?? 'Belum masuk')
                              : 'Hanya lokal — hubungkan Supabase untuk sinkron antar perangkat',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Text('Status sinkron: ',
                                style: TextStyle(color: AppColors.muted)),
                            Text(_syncLabel(),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                await state.sync();
                                if (context.mounted) {
                                  showToast(context, 'Sinkron dicoba.');
                                }
                              },
                              icon: const Icon(Icons.sync),
                              label: const Text('Sinkron sekarang'),
                            ),
                            const SizedBox(width: 8),
                            if (svc.isAuthed)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await svc.signOut();
                                  await state.refreshSyncStatus();
                                  if (context.mounted) {
                                    showToast(context, 'Keluar.');
                                  }
                                },
                                icon: const Icon(Icons.logout),
                                label: const Text('Keluar'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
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
                            Switch(
                              value: strictEnabled,
                              onChanged: _toggleStrict,
                            ),
                          ],
                        ),
                        const Text(
                          'Saku mengunci aplikasi dompet saat kantong sudah habis — '
                          'buka kunci dengan jeda + kalimat kesadaran.',
                          style: TextStyle(
                              color: AppColors.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Status saat ini: ${lock.locked ? 'TERKUNCI' : 'tidak terkunci'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: lock.locked
                                ? AppColors.primary
                                : AppColors.teal,
                          ),
                        ),
                        Text(
                          'Pemblokiran di perangkat: ${nativeActive ? 'AKTIF' : 'TIDAK AKTIF'}'
                          ' (Usage Access: ${_usageGranted ? 'diberikan' : 'belum'} · '
                          'Overlay: ${_overlayGranted ? 'diberikan' : 'belum'})',
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 12),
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
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 11),
                              ),
                            ),
                        ],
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
                        const Text('PIN Aplikasi',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(
                          state.pinSet
                              ? 'PIN aktif (hash SHA-256, hanya di perangkat).'
                              : 'Belum ada PIN.',
                          style: const TextStyle(color: AppColors.muted),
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
                        const Text('Cadangan',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => SharePlus.instance.share(
                                ShareParams(
                                  text: state.exportCsv(),
                                  subject: 'Saku — cadangan CSV',
                                ),
                              ),
                              icon: const Icon(Icons.download),
                              label: const Text('Ekspor CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => SharePlus.instance.share(
                                ShareParams(
                                  text: state.exportJson(),
                                  subject: 'Saku — cadangan JSON',
                                ),
                              ),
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
                                foregroundColor: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Privasi.
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Privasi',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text(
                          '• Tanpa login bank, tanpa auto-pay, tanpa auto-debit.\n'
                          '• Kode QRIS tidak pernah disimpan, tidak pernah dikirim ke server.\n'
                          '• Mode Tegas hanya membaca nama package aplikasi yang dibuka — '
                          'tidak pernah membaca isi layar, ketikan, atau tangkapan layar.\n'
                          '• Data sinkron milik akunmu sendiri (RLS Supabase). '
                          'Kamu bisa mematikan Mode Tegas kapan pun lewat alur kesadaran, '
                          'atau lewat Pengaturan sistem (cabut Usage Access / Overlay).',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  kindToneFooter(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

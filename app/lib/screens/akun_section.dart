/// Pengaturan -> Akun & Sinkron.
///
/// Optional Google sign-in (identity for future sync) + sync status.
/// Local-first: nothing here gates the app. Signed out, Saku works in
/// full; unconfigured (no Supabase / no Google web client ID yet), the
/// Google button shows a calm disabled "belum dikonfigurasi" state.
///
/// The widget talks only to the [AuthService] abstraction, so tests
/// inject a fake and never touch the network.
library;

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../store.dart';
import '../theme.dart';

class AkunSection extends StatefulWidget {
  const AkunSection({super.key, this.auth});

  /// Injectable for tests; defaults to the production service.
  final AuthService? auth;

  @override
  State<AkunSection> createState() => _AkunSectionState();
}

class _AkunSectionState extends State<AkunSection> {
  bool _busy = false;

  AuthService get _auth => widget.auth ?? SupabaseGoogleAuthService.instance;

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

  Future<void> _signInWithGoogle() async {
    setState(() => _busy = true);
    final result = await _auth.signInWithGoogle();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result.outcome) {
      case GoogleSignInOutcome.success:
        await AppState.instance.refreshSyncStatus();
        if (mounted) {
          showToast(context, 'Masuk sebagai ${_auth.currentUserEmail}.');
        }
      case GoogleSignInOutcome.cancelled:
        // User backed out of the account picker; stay silent.
        break;
      case GoogleSignInOutcome.error:
        showToast(context, result.message ?? 'Masuk gagal.', isError: true);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await _auth.signOut();
    await AppState.instance.refreshSyncStatus();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, 'Keluar.');
  }

  @override
  Widget build(BuildContext context) {
    final auth = _auth;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder<String?>(
          stream: auth.userEmailStream,
          initialData: auth.currentUserEmail,
          builder: (context, snap) {
            final email = snap.data;
            final signedIn = email != null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Akun & Sinkron',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (signedIn) ...[
                  Text('Masuk sebagai',
                      style: TextStyle(color: context.palette.muted)),
                  const SizedBox(height: 2),
                  Text(email,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ] else if (auth.isGoogleConfigured) ...[
                  Text(
                    'Belum masuk. Masuk dengan Google untuk menyiapkan '
                    'sinkron ke perangkat lain. Tanpa masuk pun, Saku '
                    'tetap berfungsi penuh dari HP ini.',
                    style: TextStyle(color: context.palette.muted),
                  ),
                ] else ...[
                  Text(
                    'Baru tersimpan di HP ini. Hubungkan Supabase biar '
                    'bisa sinkron ke perangkat lain.',
                    style: TextStyle(color: context.palette.muted),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('Status sinkron: ',
                        style: TextStyle(color: context.palette.muted)),
                    Expanded(
                      child: Text(_syncLabel(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!signedIn && auth.isGoogleConfigured)
                      FilledButton.icon(
                        onPressed: _busy ? null : _signInWithGoogle,
                        icon: const Icon(Icons.account_circle_outlined),
                        label: Text(
                            _busy ? 'Memproses…' : 'Masuk dengan Google'),
                      ),
                    if (!signedIn && !auth.isGoogleConfigured)
                      FilledButton.icon(
                        // Disabled on purpose: backend belum dikonfigurasi.
                        onPressed: null,
                        icon: const Icon(Icons.account_circle_outlined),
                        label: const Text('Masuk dengan Google'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await AppState.instance.sync();
                        if (context.mounted) {
                          showToast(context, 'Sinkron dijalankan.');
                        }
                      },
                      icon: const Icon(Icons.sync),
                      label: const Text('Sinkron sekarang'),
                    ),
                    if (signedIn)
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _signOut,
                        icon: const Icon(Icons.logout),
                        label: const Text('Keluar'),
                      ),
                  ],
                ),
                if (!signedIn && !auth.isGoogleConfigured) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Masuk dengan Google belum dikonfigurasi.',
                    style: TextStyle(
                        color: context.palette.muted, fontSize: 12),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

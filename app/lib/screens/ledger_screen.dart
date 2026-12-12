/// Riwayat: semua pengeluaran tercatat — cari + filter + ekspor/impor.
///
/// Satu aksi utama: "Ekspor & Impor" membuka satu lembar berisi
/// Ekspor CSV / Ekspor JSON / Impor JSON. Status tersimpan
/// (Pending/Paid/Cancelled) tidak diubah — hanya label tampilannya
/// yang berbahasa Indonesia.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../coach.dart';
import '../models.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';
import 'handoff_sheet.dart';
import 'pending_confirm_sheet.dart';
import 'scan_screen.dart';

const _statusLabels = {
  'Pending': 'Menunggu',
  'Paid': 'Lunas',
  'Cancelled': 'Dibatalkan',
};

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  String _query = '';
  String? _cat;
  String? _wallet;
  String? _status;

  Widget _motion(int index, Widget child) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return StaggerIn(index: index, child: child);
  }

  Future<void> _showExportImport() async {
    // Ekspor coach first (one sheet at a time), then the export sheet.
    await maybeShowCoach(context, CoachFeature.export);
    if (!mounted) return;
    final state = AppState.instance;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Ekspor CSV'),
              onTap: () {
                Navigator.of(ctx).pop();
                SharePlus.instance.share(ShareParams(
                  text: state.exportCsv(),
                  subject: 'Saku — cadangan CSV',
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Ekspor JSON'),
              onTap: () {
                Navigator.of(ctx).pop();
                SharePlus.instance.share(ShareParams(
                  text: state.exportJson(),
                  subject: 'Saku — cadangan JSON',
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload),
              title: const Text('Impor JSON'),
              onTap: () {
                Navigator.of(ctx).pop();
                _importDialog();
              },
            ),
          ],
        ),
      ),
    );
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

  void _resetFilters() => setState(() {
        _cat = null;
        _wallet = null;
        _status = null;
      });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final all = state.transactions;
        final paid = all
            .where((t) => t.status == 'Paid')
            .fold(0, (a, t) => a + t.amount);
        final pending = all
            .where((t) => t.status == 'Pending')
            .fold(0, (a, t) => a + t.amount);
        final filtered = all.where((t) {
          if (_query.isNotEmpty &&
              !t.merchant.toLowerCase().contains(_query.toLowerCase()) &&
              !t.note.toLowerCase().contains(_query.toLowerCase())) {
            return false;
          }
          if (_cat != null && t.category != _cat) return false;
          if (_wallet != null && t.wallet != _wallet) return false;
          if (_status != null && t.status != _status) return false;
          return true;
        }).toList();
        return CoachTrigger(
          feature: CoachFeature.riwayat,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Riwayat', style: AppType.sectionTitle),
                              SizedBox(height: 2),
                              Text(
                                'Semua pengeluaran yang sudah kamu catat.',
                                style:
                                    TextStyle(color: context.palette.muted),
                              ),
                            ],
                          ),
                        ),
                        const CoachHelpButton(
                            feature: CoachFeature.riwayat),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _showExportImport,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.import_export, size: 18),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Ekspor & Impor',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ),
              SliverToBoxAdapter(
                child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Cari penjual / catatan',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterChip(
                          label: 'Kategori',
                          value: _cat,
                          options: cats,
                          onPick: (v) => setState(() => _cat = v),
                        ),
                        const SizedBox(width: 8),
                        _FilterChip(
                          label: 'Dompet',
                          value: _wallet,
                          options: wallets.map((w) => w['name']!).toList(),
                          onPick: (v) => setState(() => _wallet = v),
                        ),
                        const SizedBox(width: 8),
                        _FilterChip(
                          label: 'Status',
                          value: _status,
                          options: const ['Pending', 'Paid', 'Cancelled'],
                          displayNames: _statusLabels,
                          onPick: (v) => setState(() => _status = v),
                        ),
                        if (_cat != null ||
                            _wallet != null ||
                            _status != null)
                          TextButton(
                            onPressed: _resetFilters,
                            child: const Text('Atur ulang filter'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _TotalChip(
                            label: 'Lunas',
                            value: state.displayAmt(paid),
                            color: context.palette.tealDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _TotalChip(
                            label: 'Menunggu',
                            value: state.displayAmt(pending),
                            color: context.palette.amberDark),
                      ),
                    ],
                  ),
                ],
              ),
            ),
              ),
            if (all.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: EmptyState(
                          title: 'Belum ada pengeluaran',
                          subtitle:
                              'Scan QRIS pertamamu, nanti tercatat di sini.',
                          actionLabel: 'Scan QRIS',
                          onAction: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ScanScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Tidak ada transaksi yang cocok.',
                                style:
                                    TextStyle(color: context.palette.muted),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _resetFilters,
                                child: const Text('Atur ulang filter'),
                              ),
                            ],
                          ),
                        ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) {
                            final tx = filtered[i];
                            return _motion(
                              i,
                              Card(
                                child: ListTile(
                                  leading: Avatar(name: tx.merchant),
                                  title: Text(tx.merchant,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      CategoryPill(
                                          category: tx.category),
                                      StatusPill(status: tx.status),
                                      if (tx.source == 'auto')
                                        Chip(
                                          label: Text(
                                              'Otomatis - ${tx.sourceApp}'),
                                          visualDensity:
                                              VisualDensity.compact,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize
                                                  .shrinkWrap,
                                        ),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        state.displayAmt(tx.amount),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (action) => _onAction(
                                            context, tx, action),
                                        itemBuilder: (_) => [
                                          if (tx.status != 'Paid')
                                            const PopupMenuItem(
                                                value: 'paid',
                                                child:
                                                    Text('Tandai Lunas')),
                                          if (tx.status == 'Pending')
                                            const PopupMenuItem(
                                                value: 'cancel',
                                                child: Text('Batalkan')),
                                          const PopupMenuItem(
                                              value: 'edit',
                                              child: Text('Ubah kategori')),
                                          const PopupMenuItem(
                                              value: 'handoff',
                                              child: Text('Bayar')),
                                          const PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Hapus')),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                    },
                    childCount: filtered.length,
                  ),
                ),
              ),
          ],
          ),
        );
      },
    );
  }

  Future<void> _onAction(
      BuildContext context, Transaction tx, String action) async {
    final state = AppState.instance;
    switch (action) {
      case 'paid':
        await state.updateTransaction(tx.copyWith(status: 'Paid'));
        await HapticFeedback.lightImpact();
        if (context.mounted) showToast(context, 'Ditandai lunas.');
        break;
      case 'cancel':
        await state.updateTransaction(tx.copyWith(status: 'Cancelled'));
        if (context.mounted) showToast(context, 'Transaksi dibatalkan.');
        break;
      case 'edit':
        await showEditEntrySheet(context, tx);
        break;
      case 'handoff':
        await showHandoffSheet(context, tx: tx);
        break;
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Hapus transaksi?'),
            content: Text('Hapus "${tx.merchant}" dari riwayat?'),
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
                  child: const Text('Hapus')),
            ],
          ),
        );
        if (ok == true) {
          await state.deleteTransaction(tx.id);
          if (context.mounted) showToast(context, 'Transaksi dihapus.');
        }
        break;
    }
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.value,
    required this.options,
    required this.onPick,
    this.displayNames,
  });
  final String label;
  final String? value;
  final List<String> options;
  final void Function(String?) onPick;
  final Map<String, String>? displayNames;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String>(
      value: value,
      hint: Text(label),
      items: [
        DropdownMenuItem<String>(
            value: null, child: Text('Semua $label')),
        ...options.map((o) => DropdownMenuItem<String>(
            value: o, child: Text(displayNames?[o] ?? o))),
      ],
      onChanged: onPick,
    );
  }
}

class _TotalChip extends StatelessWidget {
  const _TotalChip(
      {required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: color, fontSize: 12)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
    );
  }
}

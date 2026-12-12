/// Lembar "Sudah bayar?": closes the Scan Dulu loop on return.
///
/// Shown on app resume (and from the 10-minute fallback notification)
/// for the newest fresh Pending record. Sudah counts it once, Belum
/// jadi discards it, Nanti snoozes it for this session only. The
/// record itself expires uncounted after 24 hours either way.
library;

import 'package:flutter/material.dart';

import '../models.dart';
import '../qris_parser.dart';
import '../motion.dart';
import '../store.dart';
import '../theme.dart';

enum PendingAnswer { paid, discarded, later }

String _timeLabel(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

Future<PendingAnswer> showPendingConfirmSheet(
  BuildContext context,
  Transaction tx,
) async {
  final result = await showModalBottomSheet<PendingAnswer>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PendingConfirmSheet(tx: tx),
  );
  return result ?? PendingAnswer.later;
}

class _PendingConfirmSheet extends StatelessWidget {
  const _PendingConfirmSheet({required this.tx});
  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: SakuSheetHandle()),
          const SizedBox(height: 14),
          const Text(
            'Sudah bayar?',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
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
                          fontSize: 16, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${state.displayAmt(tx.amount)} - ${_timeLabel(tx.ts)}',
                      style: TextStyle(color: palette.muted),
                    ),
                  ],
                ),
              ),
              StatusPill(status: tx.status),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Catatan ini belum dihitung. Konfirmasi dulu ya, '
            'biar kantongmu akurat.',
            style: TextStyle(color: palette.muted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.teal,
            ),
            onPressed: () async {
              final counted = await state.confirmPending(tx.id);
              if (context.mounted) {
                showToast(
                  context,
                  counted
                      ? 'Tercatat. Kantongmu sudah diperbarui.'
                      : 'Catatan ini sudah dijawab sebelumnya.',
                );
                Navigator.of(context).pop(PendingAnswer.paid);
              }
            },
            child: const Text('Sudah'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    await state.discardPending(tx.id);
                    if (context.mounted) {
                      showToast(context, 'Oke, catatan ini tidak dihitung.');
                      Navigator.of(context).pop(PendingAnswer.discarded);
                    }
                  },
                  child: const Text('Belum jadi'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pop(PendingAnswer.later),
                  child: const Text('Nanti'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Edit sheet for an auto-logged entry (tap on the "Tercatat"
/// notification, or from the transparency list): change category
/// (which moves it between pockets) or delete it.
Future<void> showEditEntrySheet(BuildContext context, Transaction tx) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _EditEntrySheet(tx: tx),
  );
}

class _EditEntrySheet extends StatefulWidget {
  const _EditEntrySheet({required this.tx});
  final Transaction tx;

  @override
  State<_EditEntrySheet> createState() => _EditEntrySheetState();
}

class _EditEntrySheetState extends State<_EditEntrySheet> {
  late String _category;

  @override
  void initState() {
    super.initState();
    _category = widget.tx.category;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final palette = context.palette;
    final tx = widget.tx;
    return Container(
      decoration: BoxDecoration(
        color: palette.card.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: SakuSheetHandle()),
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
                          fontSize: 16, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${state.displayAmt(tx.amount)} - ${_timeLabel(tx.ts)}'
                      '${tx.source == 'auto' ? ' - Otomatis - ${tx.sourceApp}' : ''}',
                      style: TextStyle(color: palette.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _category,
            items: cats
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) => setState(() => _category = v ?? _category),
            decoration: const InputDecoration(
              labelText: 'Kategori (menentukan kantong)',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              await state.updateTransaction(tx.copyWith(category: _category));
              if (context.mounted) {
                showToast(context, 'Catatan diperbarui.');
                Navigator.of(context).pop();
              }
            },
            child: const Text('Simpan'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await state.deleteTransaction(tx.id);
              if (context.mounted) {
                showToast(context, 'Catatan dihapus.');
                Navigator.of(context).pop();
              }
            },
            child: const Text('Hapus catatan'),
          ),
        ],
      ),
    );
  }
}

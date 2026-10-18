/// Strict Mode unlock sheet (P17): 10-second countdown + type the EXACT
/// sentence + pick a reason. Unlock lasts 15 minutes. No PIN bypass.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';

/// Shows the unlock sheet. [expectedSentence] is generated from the real
/// worst-over bucket (or [STRICT_OFF_SENTENCE] when turning Strict off).
/// Returns the chosen reason, or null if cancelled.
Future<String?> showUnlockSheet(
  BuildContext context, {
    required String expectedSentence,
    required String title,
  }) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) => UnlockSheet(
      expectedSentence: expectedSentence,
      title: title,
    ),
  );
}

class UnlockSheet extends StatefulWidget {
  const UnlockSheet({
    super.key,
    required this.expectedSentence,
    required this.title,
  });
  final String expectedSentence;
  final String title;

  @override
  State<UnlockSheet> createState() => _UnlockSheetState();
}

class _UnlockSheetState extends State<UnlockSheet> {
  int _secondsLeft = strictCountdownSeconds;
  Timer? _timer;
  final _text = TextEditingController();
  String _reason = unlockReasons.first;
  String _freeText = '';

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canConfirm = _secondsLeft == 0;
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
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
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
            Text(
              widget.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Jeda kesadaran 10 detik. Ketik kalimat berikut persis sama '
              '(peka huruf besar/kecil) untuk lanjut.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                widget.expectedSentence,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              decoration: const InputDecoration(
                labelText: 'Ketik kalimat di atas persis sama',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _reason,
              items: unlockReasons
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (v) => setState(() => _reason = v ?? _reason),
              decoration: const InputDecoration(labelText: 'Alasan'),
            ),
            if (_reason == 'Lainnya') ...[
              const SizedBox(height: 12),
              TextField(
                decoration:
                    const InputDecoration(labelText: 'Tulis alasanmu'),
                onChanged: (v) => _freeText = v,
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: !canConfirm
                  ? null
                  : () {
                      if (!validateUnlockInput(
                          _text.text, widget.expectedSentence)) {
                        showToast(context,
                            'Kalimat belum sama persis. Coba lagi.',
                            isError: true);
                        return;
                      }
                      final reason = _reason == 'Lainnya' && _freeText.trim().isNotEmpty
                          ? _freeText.trim()
                          : _reason;
                      Navigator.of(context).pop(reason);
                    },
              child: Text(canConfirm
                  ? 'Lanjut'
                  : 'Tunggu $_secondsLeft detik…'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('Batal'),
            ),
            const SizedBox(height: 4),
            Text(
              kindToneFooter(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Runs the full unlock: sheet -> 15-min window -> log -> native push.
/// Returns true when unlocked.
Future<bool> runStrictUnlock(
  BuildContext context, {
  required String expectedSentence,
  required String title,
  required String bucket,
  required int overAmount,
}) async {
  final reason = await showUnlockSheet(
    context,
    expectedSentence: expectedSentence,
    title: title,
  );
  if (reason == null) return false;
  final state = AppState.instance;
  await state.setUnlockedUntil(
    DateTime.now().millisecondsSinceEpoch +
        strictUnlockMinutes * 60 * 1000,
  );
  await state.addStrictLog(StrictLog(
    ts: DateTime.now().millisecondsSinceEpoch,
    bucket: bucket,
    overAmount: overAmount,
    reason: reason,
  ));
  return true;
}

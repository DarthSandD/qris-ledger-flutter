/// Gaji: salary + payday + split editor (presets + custom, sum must be
/// 100) + per-bucket limit/spent/remaining + goal + required monthly.
library;

import 'package:flutter/material.dart';

import '../models.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';

class GajiScreen extends StatefulWidget {
  const GajiScreen({super.key});

  @override
  State<GajiScreen> createState() => _GajiScreenState();
}

class _GajiScreenState extends State<GajiScreen> {
  late TextEditingController _salaryCtrl;
  late TextEditingController _paydayCtrl;
  late TextEditingController _needsCtrl;
  late TextEditingController _wantsCtrl;
  late TextEditingController _savingsCtrl;
  late TextEditingController _goalNameCtrl;
  late TextEditingController _goalTargetCtrl;
  late TextEditingController _goalSavedCtrl;
  late TextEditingController _goalDeadlineCtrl;

  @override
  void initState() {
    super.initState();
    final s = AppState.instance.salary;
    _salaryCtrl =
        TextEditingController(text: s.salary > 0 ? s.salary.toInt().toString() : '');
    _paydayCtrl = TextEditingController(text: s.payday.toString());
    _needsCtrl =
        TextEditingController(text: (s.splits['Needs'] ?? 50).toString());
    _wantsCtrl =
        TextEditingController(text: (s.splits['Wants'] ?? 30).toString());
    _savingsCtrl =
        TextEditingController(text: (s.splits['Savings'] ?? 20).toString());
    _goalNameCtrl = TextEditingController(text: s.goalName);
    _goalTargetCtrl = TextEditingController(
        text: s.goalTarget > 0 ? s.goalTarget.toInt().toString() : '');
    _goalSavedCtrl = TextEditingController(
        text: s.goalSaved > 0 ? s.goalSaved.toInt().toString() : '');
    _goalDeadlineCtrl = TextEditingController(text: s.goalDeadline);
  }

  @override
  void dispose() {
    _salaryCtrl.dispose();
    _paydayCtrl.dispose();
    _needsCtrl.dispose();
    _wantsCtrl.dispose();
    _savingsCtrl.dispose();
    _goalNameCtrl.dispose();
    _goalTargetCtrl.dispose();
    _goalSavedCtrl.dispose();
    _goalDeadlineCtrl.dispose();
    super.dispose();
  }

  Map<String, double> _currentSplits() => {
        'Needs': double.tryParse(_needsCtrl.text) ?? 0,
        'Wants': double.tryParse(_wantsCtrl.text) ?? 0,
        'Savings': double.tryParse(_savingsCtrl.text) ?? 0,
      };

  void _applyPreset(int needs, int wants, int savings) {
    setState(() {
      _needsCtrl.text = needs.toString();
      _wantsCtrl.text = wants.toString();
      _savingsCtrl.text = savings.toString();
    });
  }

  Future<void> _save() async {
    final state = AppState.instance;
    final splits = _currentSplits();
    final v = validateSplit(splits);
    if (!v.valid) {
      showToast(context, v.error, isError: true);
      return;
    }
    final cfg = SalaryConfig(
      salary: double.tryParse(_salaryCtrl.text) ?? 0,
      payday: int.tryParse(_paydayCtrl.text) ?? 1,
      splits: {
        'Needs': v.splits['Needs']!.toInt(),
        'Wants': v.splits['Wants']!.toInt(),
        'Savings': v.splits['Savings']!.toInt(),
      },
      goalName: _goalNameCtrl.text,
      goalTarget: double.tryParse(_goalTargetCtrl.text) ?? 0,
      goalSaved: double.tryParse(_goalSavedCtrl.text) ?? 0,
      goalDeadline: _goalDeadlineCtrl.text,
    );
    await state.saveSalary(cfg);
    if (mounted) showToast(context, 'Pengaturan gaji disimpan.');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final splits = _currentSplits();
        final v = validateSplit(splits);
        final salary = double.tryParse(_salaryCtrl.text) ?? 0;
        final statuses = state.bucketStatuses();
        final goalDeadline = _goalDeadlineCtrl.text;
        final needMonthly = requiredMonthly(
          double.tryParse(_goalTargetCtrl.text) ?? 0,
          double.tryParse(_goalSavedCtrl.text) ?? 0,
          goalDeadline.isEmpty ? null : goalDeadline,
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Gaji take-home',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _salaryCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Gaji bersih per bulan (Rp)'),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _paydayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Tanggal gajian (1–31)'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bagi gaji',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          _PresetPill(
                            label: '50 / 30 / 20',
                            active: _needsCtrl.text == '50' &&
                                _wantsCtrl.text == '30',
                            onTap: () => _applyPreset(50, 30, 20),
                          ),
                          _PresetPill(
                            label: '60 / 20 / 20',
                            active: _needsCtrl.text == '60' &&
                                _wantsCtrl.text == '20',
                            onTap: () => _applyPreset(60, 20, 20),
                          ),
                          _PresetPill(
                            label: '50 / 20 / 30',
                            active: _needsCtrl.text == '50' &&
                                _wantsCtrl.text == '20',
                            onTap: () => _applyPreset(50, 20, 30),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                              child: TextField(
                            controller: _needsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Needs %'),
                            onChanged: (_) => setState(() {}),
                          )),
                          const SizedBox(width: 8),
                          Expanded(
                              child: TextField(
                            controller: _wantsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Wants %'),
                            onChanged: (_) => setState(() {}),
                          )),
                          const SizedBox(width: 8),
                          Expanded(
                              child: TextField(
                            controller: _savingsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Savings %'),
                            onChanged: (_) => setState(() {}),
                          )),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Total: ${v.sum % 1 == 0 ? v.sum.toInt() : v.sum}%'
                        '${v.valid ? ' ✓' : ' — harus 100% untuk disimpan'}',
                        style: TextStyle(
                          color: v.valid ? AppColors.teal : AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final b in limitBuckets)
                        Text(
                          '$b: ${state.displayAmt(salary * (v.splits[b] ?? 0) / 100)}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tujuan akhir',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _goalNameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Nama tujuan'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _goalTargetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Target (Rp)'),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _goalSavedCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Sudah terkumpul (Rp)'),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _goalDeadlineCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Deadline (yyyy-MM-dd)'),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Perlu disisihkan: ${state.displayAmt(needMonthly)}/bulan',
                        style: const TextStyle(
                            color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: v.valid ? _save : null,
                child: const Text('Simpan pengaturan gaji'),
              ),
              const SizedBox(height: 16),
              const Text('Batas bulan ini',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              for (final st in statuses)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                                child: Text(st.bucket,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600))),
                            Text(
                              '${st.pct.isInfinite ? 999 : st.pct.round()}%',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GradientBar(
                          value: ((st.pct.isInfinite ? 100 : st.pct) / 100)
                              .clamp(0.0, 1.0),
                          color: st.status == 'over'
                              ? AppColors.primary
                              : st.status == 'warning'
                                  ? AppColors.amber
                                  : AppColors.teal,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          st.bucket == 'Savings'
                              ? 'Target disisihkan: ${state.displayAmt(st.limit)}'
                              : 'Terpakai ${state.displayAmt(st.spent)} dari ${state.displayAmt(st.limit)} · sisa ${state.displayAmt(st.remaining)}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Preset split pill — filled ink when active, outlined when not.
class _PresetPill extends StatelessWidget {
  const _PresetPill({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppColors.ink : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? AppColors.ink : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : AppColors.ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

/// Gaji & Kantong: gaji + tanggal gajian + bagi gaji (preset atau
/// kustom, total harus 100%) + arti tiap kantong + batas bulan ini +
/// pengumuman kantong yang mendekati / melewati batas, diurutkan dari
/// yang paling lewat (rankOverBuckets). Nada baik, tidak menyalahkan.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../coach.dart';
import '../format/rupiah.dart';
import '../models.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';

const _bucketLabels = {
  'Needs': 'Kebutuhan',
  'Wants': 'Keinginan',
  'Savings': 'Tabungan',
};

const _bucketMeanings = {
  'Needs':
      'Kebutuhan hidup: tagihan, belanja, transport, kesehatan, pendidikan.',
  'Wants': 'Keinginan: makanan & minuman, hiburan, lainnya.',
  'Savings': 'Tabungan: uang yang disisihkan, bukan buat dibelanjakan.',
};

String _bucketLabel(String bucket) => _bucketLabels[bucket] ?? bucket;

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
        TextEditingController(text: s.salary > 0 ? formatRupiah(s.salary.toInt()) : '');
    _paydayCtrl = TextEditingController(text: s.payday.toString());
    _needsCtrl =
        TextEditingController(text: (s.splits['Needs'] ?? 50).toString());
    _wantsCtrl =
        TextEditingController(text: (s.splits['Wants'] ?? 30).toString());
    _savingsCtrl =
        TextEditingController(text: (s.splits['Savings'] ?? 20).toString());
    _goalNameCtrl = TextEditingController(text: s.goalName);
    _goalTargetCtrl = TextEditingController(
        text: s.goalTarget > 0 ? formatRupiah(s.goalTarget.toInt()) : '');
    _goalSavedCtrl = TextEditingController(
        text: s.goalSaved > 0 ? formatRupiah(s.goalSaved.toInt()) : '');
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
      salary: parseRupiah(_salaryCtrl.text).toDouble(),
      payday: int.tryParse(_paydayCtrl.text) ?? 1,
      splits: {
        'Needs': v.splits['Needs']!.toInt(),
        'Wants': v.splits['Wants']!.toInt(),
        'Savings': v.splits['Savings']!.toInt(),
      },
      goalName: _goalNameCtrl.text,
      goalTarget: parseRupiah(_goalTargetCtrl.text).toDouble(),
      goalSaved: parseRupiah(_goalSavedCtrl.text).toDouble(),
      goalDeadline: _goalDeadlineCtrl.text,
    );
    await state.saveSalary(cfg);
    await HapticFeedback.lightImpact();
    if (mounted) showToast(context, 'Pengaturan gaji disimpan.');
  }

  Widget _motion(int index, Widget child) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return StaggerIn(index: index, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final splits = _currentSplits();
        final v = validateSplit(splits);
        final salary = parseRupiah(_salaryCtrl.text).toDouble();
        final statuses = state.bucketStatuses();
        final ranked = rankOverBuckets(statuses);
        final goalDeadline = _goalDeadlineCtrl.text;
        final needMonthly = requiredMonthly(
          parseRupiah(_goalTargetCtrl.text).toDouble(),
          parseRupiah(_goalSavedCtrl.text).toDouble(),
          goalDeadline.isEmpty ? null : goalDeadline,
        );
        return CoachTrigger(
          feature: CoachFeature.gaji,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gaji & Kantong', style: AppType.sectionTitle),
                          SizedBox(height: 2),
                          Text(
                            'Isi gajimu, lalu bagi ke kantong-kantong ini.',
                            style: TextStyle(color: context.palette.muted),
                          ),
                        ],
                      ),
                    ),
                    const CoachHelpButton(feature: CoachFeature.gaji),
                  ],
                ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Gaji bersih',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _salaryCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: const [ThousandSeparatorInputFormatter()],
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
                                labelText: 'Kebutuhan %'),
                            onChanged: (_) => setState(() {}),
                          )),
                          const SizedBox(width: 8),
                          Expanded(
                              child: TextField(
                            controller: _wantsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Keinginan %'),
                            onChanged: (_) => setState(() {}),
                          )),
                          const SizedBox(width: 8),
                          Expanded(
                              child: TextField(
                            controller: _savingsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Tabungan %'),
                            onChanged: (_) => setState(() {}),
                          )),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Total: ${v.sum % 1 == 0 ? v.sum.toInt() : v.sum}%'
                        '${v.valid ? ' ✓' : ' — harus 100% untuk disimpan'}',
                        style: TextStyle(
                          color: v.valid ? context.palette.tealDark : context.palette.primaryDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final b in limitBuckets)
                        Text(
                          '${_bucketLabel(b)}: ${state.displayAmt(salary * (v.splits[b] ?? 0) / 100)}',
                          style: TextStyle(color: context.palette.muted),
                        ),
                      const SizedBox(height: 8),
                      for (final b in limitBuckets)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '• ${_bucketLabel(b)} — ${_bucketMeanings[b]}',
                            style: TextStyle(
                                color: context.palette.muted, fontSize: 12),
                          ),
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
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: const [ThousandSeparatorInputFormatter()],
                        decoration: const InputDecoration(
                            labelText: 'Target (Rp)'),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _goalSavedCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: const [ThousandSeparatorInputFormatter()],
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
                        style: TextStyle(
                            color: context.palette.muted),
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
              if (ranked.isNotEmpty) ...[
                for (var i = 0; i < ranked.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _motion(
                      i,
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ranked[i].status == 'over'
                              ? context.palette.primary.withValues(alpha: 0.10)
                              : context.palette.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          ranked[i].status == 'over'
                              ? '${_bucketLabel(ranked[i].bucket)} sudah lewat '
                                  '${state.displayAmt(ranked[i].over)} dari batas '
                                  'bulan ini (${ranked[i].pct.round()}%). '
                                  'Tidak apa-apa. Pembagiannya bisa kamu ubah.'
                              : '${_bucketLabel(ranked[i].bucket)} sudah '
                                  '${ranked[i].pct.round()}% dari batas bulan ini. '
                                  'Sedikit lagi.',
                          style: TextStyle(
                            color: ranked[i].status == 'over'
                                ? context.palette.primaryDark
                                : context.palette.amberDark,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                Text(
                  kindToneFooter(),
                  style: TextStyle(
                      color: context.palette.muted, fontSize: 12),
                ),
                const SizedBox(height: 8),
              ],
              for (var i = 0; i < statuses.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _motion(
                    i,
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                    child: Text(
                                        _bucketLabel(statuses[i].bucket),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600))),
                                Text(
                                  '${statuses[i].pct.isInfinite ? 999 : statuses[i].pct.round()}%',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _bucketMeanings[statuses[i].bucket] ?? '',
                              style: TextStyle(
                                  color: context.palette.muted, fontSize: 12),
                            ),
                            const SizedBox(height: 10),
                            GradientBar(
                              value: ((statuses[i].pct.isInfinite
                                          ? 100
                                          : statuses[i].pct) /
                                      100)
                                  .clamp(0.0, 1.0),
                              color: statuses[i].status == 'over'
                                  ? context.palette.primary
                                  : statuses[i].status == 'warning'
                                      ? context.palette.amber
                                      : context.palette.teal,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              statuses[i].bucket == 'Savings'
                                  ? 'Target disisihkan: ${state.displayAmt(statuses[i].limit)}'
                                  : 'Terpakai ${state.displayAmt(statuses[i].spent)} dari ${state.displayAmt(statuses[i].limit)} · sisa ${state.displayAmt(statuses[i].remaining)}',
                              style:
                                  TextStyle(color: context.palette.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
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

/// Preset split pill — filled ink when active, outlined when not.
class _PresetPill extends StatelessWidget {
  const _PresetPill({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: reduceMotion ? Duration.zero : AppMotion.medium,
        curve: AppMotion.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? context.palette.ink : context.palette.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? context.palette.ink : context.palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? context.palette.onInk : context.palette.ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

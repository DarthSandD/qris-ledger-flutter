/// Saku onboarding — first run only.
///
/// 3 intro pages (one job each) + capture-mode choice + salary setup
/// BEFORE Home:
///   1) Scan QRIS sekali
///   2) Langsung tercatat
///   3) Jaga gajimu
///   4) Mau dicatat gimana? (Scan Dulu default / Otomatis opt-in)
///   5) Salary setup (gaji + tanggal gajian 1-31 + split presets/custom,
///      must sum 100%, one plain-language line per bucket).
///
/// First-run flag: SharedPreferences primary, Hive `meta` box fallback —
/// the same pattern store.dart uses for hideAmounts, so a prefs-plugin
/// failure (Pigeon-JNI / R8) can never block onboarding or startup.
/// "Lewati" skips without saving salary (set later from Gaji).
/// [salaryOnly] reuses the salary step standalone (Home "no salary" card).
/// All user-facing strings are Bahasa Indonesia. Kind, never-shaming tone.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../capture.dart';
import '../format/rupiah.dart';
import '../models.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';
import 'capture_mode_widgets.dart';

/// First-run flag storage. Both backends are written; either can answer.
class OnboardingPrefs {
  static const _key = 'sakuOnboardingDone';

  static Future<bool> isDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(_key)) return prefs.getBool(_key) ?? false;
    } catch (_) {
      // Prefs plugin unavailable — fall through to Hive.
    }
    try {
      if (Hive.isBoxOpen('meta')) {
        return Hive.box('meta').get(_key) as bool? ?? false;
      }
    } catch (_) {}
    return false;
  }

  static Future<void> markDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {}
    // Hive mirror: fire-and-forget. A slow or hung Hive write must never
    // block navigation — prefs is primary, Hive is only a fallback mirror.
    try {
      if (Hive.isBoxOpen('meta')) {
        unawaited(Hive.box('meta').put(_key, true).catchError((_) {}));
      }
    } catch (_) {}
  }
}

class _IntroPage {
  const _IntroPage({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;
}

const _introPages = [
  _IntroPage(
    icon: Icons.qr_code_scanner_rounded,
    title: 'Scan QRIS sekali',
    subtitle: 'Cukup sekali scan. Saku langsung baca nominal '
        'dan nama tokonya.',
  ),
  _IntroPage(
    icon: Icons.receipt_long_rounded,
    title: 'Langsung tercatat',
    subtitle: 'Langsung masuk ke catatanmu, tanpa kamu catat sendiri.',
  ),
  _IntroPage(
    icon: Icons.favorite_rounded,
    title: 'Jaga gajimu',
    subtitle: 'Saku cuma mengingatkan, tidak menghakimi. '
        'Keputusan tetap di kamu.',
  ),
];

/// Bucket labels + one-line plain-language meanings (Bahasa Indonesia).
const _bucketLabels = {
  'Needs': 'Kebutuhan',
  'Wants': 'Keinginan',
  'Savings': 'Tabungan',
};
const _bucketMeanings = {
  'Needs': 'Tagihan & belanja pokok',
  'Wants': 'Jajan & hiburan',
  'Savings': 'Disisihkan dari awal',
};

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.onDone, this.salaryOnly = false});
  final VoidCallback? onDone;
  final bool salaryOnly;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final PageController _pager;
  int _page = 0;
  late final TextEditingController _salaryCtrl;
  late final TextEditingController _paydayCtrl;
  late final TextEditingController _needsCtrl;
  late final TextEditingController _wantsCtrl;
  late final TextEditingController _savingsCtrl;
  bool _saving = false;
  // Capture-mode choice: Scan Dulu preselected, Otomatis opt-in.
  CaptureMode _captureMode = CaptureMode.scanFirst;

  @override
  void initState() {
    super.initState();
    _pager = PageController();
    final s = AppState.instance.salary;
    _salaryCtrl = TextEditingController(
        text: s.salary > 0 ? formatRupiah(s.salary.toInt()) : '');
    _paydayCtrl = TextEditingController(text: s.payday.toString());
    _needsCtrl =
        TextEditingController(text: (s.splits['Needs'] ?? 50).toString());
    _wantsCtrl =
        TextEditingController(text: (s.splits['Wants'] ?? 30).toString());
    _savingsCtrl =
        TextEditingController(text: (s.splits['Savings'] ?? 20).toString());
  }

  @override
  void dispose() {
    _pager.dispose();
    _salaryCtrl.dispose();
    _paydayCtrl.dispose();
    _needsCtrl.dispose();
    _wantsCtrl.dispose();
    _savingsCtrl.dispose();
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

  bool get _onCapturePage => !widget.salaryOnly && _page == _introPages.length;

  bool get _onSalaryPage =>
      widget.salaryOnly || _page == _introPages.length + 1;

  Future<void> _skip() async {
    // Skip without saving salary: it can be set later from Gaji.
    // Skipping the capture choice means Scan Dulu, marked as seen so
    // the one-time prompt never appears for this user.
    if (!widget.salaryOnly) {
      // State flips synchronously inside setCaptureMode; persistence
      // must never block leaving onboarding.
      unawaited(AppState.instance.setCaptureMode(CaptureMode.scanFirst));
      await OnboardingPrefs.markDone();
    }
    widget.onDone?.call();
  }

  /// Lanjut from the capture page. Otomatis runs its setup sheet
  /// (explanation, system grant, wallet picker); declining there
  /// continues setup in Scan Dulu, never a dead end.
  Future<void> _captureNext() async {
    if (_captureMode == CaptureMode.automatic) {
      final ok = await showOtomatisSetup(context);
      if (!mounted) return;
      if (!ok) {
        setState(() => _captureMode = CaptureMode.scanFirst);
        unawaited(
            AppState.instance.setCaptureMode(CaptureMode.scanFirst));
        if (mounted) {
          showToast(context,
              'Tidak apa-apa, kita pakai Scan Dulu. Bisa diganti kapan saja di Pengaturan.');
        }
      }
    } else {
      unawaited(AppState.instance.setCaptureMode(CaptureMode.scanFirst));
    }
    if (mounted) _next();
  }

  Future<void> _finish() async {
    if (_saving) return;
    final salary = parseRupiah(_salaryCtrl.text).toDouble();
    final payday = int.tryParse(_paydayCtrl.text) ?? 0;
    final v = validateSplit(_currentSplits());
    if (salary <= 0) {
      showToast(context, 'Isi gajimu dulu ya. Perkiraan juga boleh.',
          isError: true);
      return;
    }
    if (payday < 1 || payday > 31) {
      showToast(context, 'Tanggal gajian harus 1–31.', isError: true);
      return;
    }
    if (!v.valid) {
      showToast(context, v.error, isError: true);
      return;
    }
    setState(() => _saving = true);
    final cur = AppState.instance.salary;
    await AppState.instance.saveSalary(SalaryConfig(
      salary: salary,
      payday: payday,
      splits: {
        'Needs': v.splits['Needs']!.toInt(),
        'Wants': v.splits['Wants']!.toInt(),
        'Savings': v.splits['Savings']!.toInt(),
      },
      goalName: cur.goalName,
      goalTarget: cur.goalTarget,
      goalSaved: cur.goalSaved,
      goalDeadline: cur.goalDeadline,
    ));
    if (!widget.salaryOnly) await OnboardingPrefs.markDone();
    if (mounted) setState(() => _saving = false);
    widget.onDone?.call();
  }

  void _next() {
    _pager.nextPage(
      duration: AppMotion.medium,
      curve: AppMotion.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).accessibleNavigation ||
        MediaQuery.of(context).disableAnimations;
    return Scaffold(
      backgroundColor: context.palette.paper,
      body: SafeArea(
        child: Column(
          children: [
            // Top row: brand + Lewati.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: context.palette.logoGradient,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'S',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Saku',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _skip,
                    child: const Text('Lewati'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: widget.salaryOnly
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: _salaryForm(),
                    )
                  : PageView(
                      controller: _pager,
                      onPageChanged: (i) => setState(() => _page = i),
                      children: [
                        for (final p in _introPages) _introPage(p),
                        SingleChildScrollView(
                          padding:
                              const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: _captureForm(),
                        ),
                        SingleChildScrollView(
                          padding:
                              const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: _salaryForm(),
                        ),
                      ],
                    ),
            ),
            // Bottom: dots + primary action.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                children: [
                  if (!widget.salaryOnly)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _introPages.length + 1,
                        (i) => AnimatedContainer(
                          duration: reduceMotion
                              ? Duration.zero
                              : AppMotion.medium,
                          margin:
                              const EdgeInsets.symmetric(horizontal: 4),
                          width: i == _page ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _page
                                ? context.palette.primary
                                : context.palette.border,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                  if (!widget.salaryOnly) const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving
                          ? null
                          : _onSalaryPage
                              ? _finish
                              : _onCapturePage
                                  ? _captureNext
                                  : _next,
                      child: Text(
                        _onSalaryPage
                            ? (_saving
                                ? 'Menyimpan…'
                                : 'Simpan & mulai')
                            : 'Lanjut',
                      ),
                    ),
                  ),
                  if (_onSalaryPage) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Bisa diubah kapan saja dari Gaji.',
                      style: AppType.caption
                          .copyWith(color: context.palette.muted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _introPage(_IntroPage p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.palette.violet.withValues(alpha: 0.12),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
              alignment: Alignment.center,
              child: Icon(p.icon, size: 40, color: context.palette.primary),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            p.title,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            p.subtitle,
            style: AppType.body.copyWith(color: context.palette.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _captureForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Mau dicatat gimana?',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Pilih cara Saku mencatat pengeluaranmu. '
          'Bisa diganti kapan saja di Pengaturan.',
          style: AppType.body.copyWith(color: context.palette.muted),
        ),
        const SizedBox(height: 20),
        CaptureModeCards(
          selected: _captureMode,
          onSelect: (mode) => setState(() => _captureMode = mode),
        ),
      ],
    );
  }

  Widget _salaryForm() {
    final v = validateSplit(_currentSplits());
    final salary = parseRupiah(_salaryCtrl.text).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Atur gajimu',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Isi sekali saja. Dari sini Saku hitung sisa dan kantongmu.',
          style: AppType.body.copyWith(color: context.palette.muted),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _salaryCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: const [ThousandSeparatorInputFormatter()],
          decoration: const InputDecoration(
            labelText: 'Gaji bersih per bulan (Rp)',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _paydayCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Tanggal gajian (1–31)',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 20),
        const Text('Bagi gaji', style: AppType.sectionTitle),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            _PresetPill(
              label: '50 / 30 / 20',
              active: _needsCtrl.text == '50' && _wantsCtrl.text == '30',
              onTap: () => _applyPreset(50, 30, 20),
            ),
            _PresetPill(
              label: '60 / 20 / 20',
              active: _needsCtrl.text == '60' && _wantsCtrl.text == '20',
              onTap: () => _applyPreset(60, 20, 20),
            ),
            _PresetPill(
              label: '50 / 20 / 30',
              active: _needsCtrl.text == '50' && _wantsCtrl.text == '20',
              onTap: () => _applyPreset(50, 20, 30),
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (final b in limitBuckets)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: b == 'Needs'
                      ? _needsCtrl
                      : b == 'Wants'
                          ? _wantsCtrl
                          : _savingsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: '${_bucketLabels[b]} (%)',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_bucketMeanings[b]} · '
                  '${AppState.instance.displayAmt(salary * (v.splits[b] ?? 0) / 100)}',
                  style: AppType.caption
                      .copyWith(color: context.palette.muted),
                ),
              ],
            ),
          ),
        Text(
          'Total: ${v.sum % 1 == 0 ? v.sum.toInt() : v.sum}%'
          '${v.valid ? ' ✓' : ' — harus 100% untuk disimpan'}',
          style: TextStyle(
            color: v.valid ? context.palette.tealDark : context.palette.primaryDark,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Preset split pill — filled ink when active, outlined when not.
class _PresetPill extends StatelessWidget {
  const _PresetPill(
      {required this.label, required this.active, required this.onTap});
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

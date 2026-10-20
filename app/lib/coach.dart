/// Saku per-feature onboarding coaches (v2.2.0) — progressive coach marks.
///
/// Separate from the first-run onboarding (3 intro pages + salary setup,
/// in onboarding_screen.dart): each coach is a short bottom sheet shown
/// the FIRST time the user opens one feature — one feature at a time,
/// never stacked.
///
/// Every coach has the same shape: what it does (1 line) + why it is
/// safe (1 line) + how to use it (1 line) + [Mengerti] + [Lewati].
/// Any dismissal (Mengerti, Lewati, drag, back) counts as shown, so the
/// coach auto-shows once. All copy is Bahasa Indonesia, kind,
/// never shaming.
///
/// Flag storage: SharedPreferences is primary; a Hive `meta`-box mirror
/// is the fallback. The Hive mirror is FIRE-AND-FORGET — never awaited,
/// never blocking: a hung Hive write previously hung onboarding, and a
/// coach flag must never be able to do that again.
///
/// Auto-show: [CoachTrigger] wraps a feature screen. It waits until the
/// screen is actually laid out visible (non-zero constraints — an
/// offstage IndexedStack tab reports zero), waits a short settle delay,
/// re-checks visibility, then enqueues. [CoachPresenter] runs one FIFO
/// queue so two coaches can never stack. Tap-triggered coaches (Strict /
/// PIN / Ekspor / Handoff) await the coach before their own sheet or
/// dialog opens, so those stay sequential too.
///
/// Replay: every screen has a "?" [CoachHelpButton] ("Pelajari fitur
/// ini") and Settings has a "Panduan" list ([CoachGuideSection]) that
/// replays any coach on demand (force-show, bypasses the seen flag).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// The 8 coached features.
enum CoachFeature {
  scan,
  riwayat,
  ringkasan,
  gaji,
  strict,
  handoff,
  pin,
  export,
}

extension CoachFeatureKey on CoachFeature {
  /// Stable storage key suffix (no spaces, no UI text).
  String get key => switch (this) {
        CoachFeature.scan => 'scan',
        CoachFeature.riwayat => 'riwayat',
        CoachFeature.ringkasan => 'ringkasan',
        CoachFeature.gaji => 'gaji',
        CoachFeature.strict => 'strict',
        CoachFeature.handoff => 'handoff',
        CoachFeature.pin => 'pin',
        CoachFeature.export => 'export',
      };
}

/// One coach's copy: what + why-safe + how. Plus an optional tagline
/// (only Scan carries the branding line).
class CoachContent {
  const CoachContent({
    required this.title,
    required this.icon,
    required this.what,
    required this.why,
    required this.how,
    this.tagline,
  });
  final String title;
  final IconData icon;
  final String what;
  final String why;
  final String how;
  final String? tagline;
}

const Map<CoachFeature, CoachContent> coachContents = {
  CoachFeature.scan: CoachContent(
    title: 'Scan QRIS',
    icon: Icons.qr_code_scanner_rounded,
    what: 'Cek dulu pengeluaranmu sebelum bayar, lalu catat.',
    why: 'Saku tidak membayar, kamu yang bayar di dompetmu.',
    how: 'Scan QRIS, cek nominalnya, lalu simpan sebagai Menunggu.',
    tagline: 'Scan untuk tahu. Scan untuk lindungi.',
  ),
  CoachFeature.riwayat: CoachContent(
    title: 'Riwayat',
    icon: Icons.receipt_long_rounded,
    what: 'Semua catatanmu ada di sini. Tinggal cari kalau perlu.',
    why: 'Catatanmu, hapus kapan saja.',
    how: 'Cari, saring, tandai lunas, atau hapus dari menu tiap catatan.',
  ),
  CoachFeature.ringkasan: CoachContent(
    title: 'Ringkasan',
    icon: Icons.pie_chart_rounded,
    what: 'Lihat pengeluaranmu per kategori, 7 hari terakhir, dan per dompet.',
    why: 'Angkanya saja, tanpa penilaian.',
    how: 'Buka Ringkasan kapan saja buat lihat angkanya.',
  ),
  CoachFeature.gaji: CoachContent(
    title: 'Gaji & Kantong',
    icon: Icons.account_balance_wallet_rounded,
    what: 'Bagi gajimu ke kantong Kebutuhan, Keinginan, dan Tabungan.',
    why: 'Aturanmu sendiri, ubah kapan saja.',
    how: 'Isi gaji, atur pembagian sampai total 100%, lalu simpan.',
  ),
  CoachFeature.strict: CoachContent(
    title: 'Mode Tegas',
    icon: Icons.lock_outline_rounded,
    what: 'Saku mengingatkan saat kantong mendekati batasnya.',
    why: 'Mengunci dompet saat kantong habis — kamu yang buka dengan kesadaran.',
    how: 'Aktifkan di Pengaturan. Buat buka, tunggu jedanya lalu ketik kalimat kesadaranmu.',
  ),
  CoachFeature.handoff: CoachContent(
    title: 'Bayar dengan…',
    icon: Icons.open_in_new_rounded,
    what: 'Bayarnya tetap di dompetmu sendiri.',
    why: 'Kamu tap Kirim — Saku tidak pernah kirim sendiri.',
    how: 'Buka dompetmu dari sini, bayar di sana, balik lagi, tandai lunas.',
  ),
  CoachFeature.pin: CoachContent(
    title: 'PIN',
    icon: Icons.pin_rounded,
    what: 'Kunci Saku pakai PIN, biar cuma kamu yang bisa buka.',
    why: 'Kuncinya lokal, hanya di HP-mu.',
    how: 'Buat PIN 4–6 digit di Pengaturan. Saku tidak menyimpan PIN aslimu.',
  ),
  CoachFeature.export: CoachContent(
    title: 'Ekspor',
    icon: Icons.download_rounded,
    what: 'Cadangkan datamu jadi file CSV atau JSON.',
    why: 'Datamu, file-mu, pegang sendiri.',
    how: 'Dari Riwayat atau Pengaturan, tap Ekspor, lalu simpan atau kirim file-nya.',
  ),
};

// ---------------------------------------------------------------------------
// Flag storage: SharedPreferences primary, Hive `meta` mirror fallback.
// The Hive mirror is FIRE-AND-FORGET (never awaited, never blocking).
// ---------------------------------------------------------------------------

typedef CoachHiveRead = bool? Function(String key);
typedef CoachHiveWrite = Future<void> Function(String key, bool value);
typedef CoachHiveDelete = Future<void> Function(String key);

class CoachFlags {
  CoachFlags({
    Future<SharedPreferences> Function()? prefsLoader,
    CoachHiveRead? hiveRead,
    CoachHiveWrite? hiveWrite,
    CoachHiveDelete? hiveDelete,
  })  : _prefsLoader = prefsLoader ?? SharedPreferences.getInstance,
        _hiveRead = hiveRead ?? _defaultHiveRead,
        _hiveWrite = hiveWrite ?? _defaultHiveWrite,
        _hiveDelete = hiveDelete ?? _defaultHiveDelete;

  /// Swappable for tests: production code always reads [instance].
  static CoachFlags instance = CoachFlags();

  static const prefsPrefix = 'coachSeen_';
  static String keyFor(CoachFeature feature) => '$prefsPrefix${feature.key}';

  final Future<SharedPreferences> Function() _prefsLoader;
  final CoachHiveRead _hiveRead;
  final CoachHiveWrite _hiveWrite;
  final CoachHiveDelete _hiveDelete;

  static bool? _defaultHiveRead(String key) {
    try {
      if (Hive.isBoxOpen('meta')) {
        return Hive.box('meta').get(key) as bool?;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _defaultHiveWrite(String key, bool value) {
    if (Hive.isBoxOpen('meta')) return Hive.box('meta').put(key, value);
    return Future.value();
  }

  static Future<void> _defaultHiveDelete(String key) {
    if (Hive.isBoxOpen('meta')) return Hive.box('meta').delete(key);
    return Future.value();
  }

  /// Primary = SharedPreferences; falls back to the Hive mirror.
  /// Never throws; a prefs/Hive failure reads as "not seen".
  Future<bool> isSeen(CoachFeature feature) async {
    final key = keyFor(feature);
    try {
      final prefs =
          await _prefsLoader().timeout(const Duration(seconds: 2));
      if (prefs.containsKey(key)) return prefs.getBool(key) ?? false;
    } catch (_) {
      // Prefs unavailable — fall through to the Hive mirror.
    }
    try {
      return _hiveRead(key) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Marks the coach seen. Prefs is awaited with a timeout; the Hive
  /// mirror is FIRE-AND-FORGET — this future never waits for Hive, so a
  /// hung Hive write can never block navigation.
  Future<void> markSeen(CoachFeature feature) async {
    final key = keyFor(feature);
    try {
      final prefs =
          await _prefsLoader().timeout(const Duration(seconds: 5));
      await prefs.setBool(key, true).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Prefs unavailable — the Hive mirror below still records it.
    }
    // FIRE-AND-FORGET: never awaited, never blocking.
    unawaited(_mirrorWrite(key, true));
  }

  Future<void> _mirrorWrite(String key, bool value) async {
    try {
      await _hiveWrite(key, value).timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  /// Clears one flag (used by tests / "replay from scratch" flows).
  Future<void> reset(CoachFeature feature) async {
    final key = keyFor(feature);
    try {
      final prefs =
          await _prefsLoader().timeout(const Duration(seconds: 5));
      await prefs.remove(key).timeout(const Duration(seconds: 5));
    } catch (_) {}
    // FIRE-AND-FORGET, same as the write mirror.
    unawaited(_mirrorDelete(key));
  }

  Future<void> _mirrorDelete(String key) async {
    try {
      await _hiveDelete(key).timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<void> resetAll() async {
    for (final feature in CoachFeature.values) {
      await reset(feature);
    }
  }
}

// ---------------------------------------------------------------------------
// Presenter: one FIFO queue, so coaches never stack. Each request's
// future completes when its sheet is dismissed (true = shown, false =
// skipped because already seen / context gone / sheet failed).
// ---------------------------------------------------------------------------

class _CoachRequest {
  _CoachRequest(this.context, this.feature, this.force, this.completer);
  final BuildContext context;
  final CoachFeature feature;
  bool force;
  final Completer<bool> completer;
}

class CoachPresenter {
  CoachPresenter._();

  static final List<_CoachRequest> _queue = [];
  static bool _pumping = false;

  /// Enqueues a coach. Auto-shows (force: false) skip when already seen;
  /// force-shows (replay via "?" / Panduan) always show. Duplicate
  /// requests for the same feature share one future; a force request
  /// upgrades a queued auto-show so an explicit replay is never lost.
  static Future<bool> maybeShow(
    BuildContext context,
    CoachFeature feature, {
    bool force = false,
  }) {
    for (final req in _queue) {
      if (req.feature == feature) {
        if (force) req.force = true;
        return req.completer.future;
      }
    }
    final completer = Completer<bool>();
    _queue.add(_CoachRequest(context, feature, force, completer));
    unawaited(_pump());
    return completer.future;
  }

  /// Replay: always shows, even when the coach was already seen.
  static Future<bool> show(BuildContext context, CoachFeature feature) =>
      maybeShow(context, feature, force: true);

  static Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (_queue.isNotEmpty) {
        final req = _queue.removeAt(0);
        if (!req.context.mounted) {
          if (!req.completer.isCompleted) req.completer.complete(false);
          continue;
        }
        if (!req.force) {
          final seen = await CoachFlags.instance.isSeen(req.feature);
          // Re-check after the async gap: the context may be gone now.
          if (!req.context.mounted) {
            if (!req.completer.isCompleted) req.completer.complete(false);
            continue;
          }
          if (seen) {
            if (!req.completer.isCompleted) req.completer.complete(false);
            continue;
          }
        }
        try {
          await showModalBottomSheet<void>(
            context: req.context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => CoachSheet(feature: req.feature),
          );
        } catch (_) {
          if (!req.completer.isCompleted) req.completer.complete(false);
          continue;
        }
        // Any dismissal counts as shown — mark seen so it never
        // auto-shows again. markSeen never blocks on Hive.
        await CoachFlags.instance.markSeen(req.feature);
        if (!req.completer.isCompleted) req.completer.complete(true);
      }
    } finally {
      _pumping = false;
    }
  }

  @visibleForTesting
  static void debugResetQueue() {
    for (final req in _queue) {
      if (!req.completer.isCompleted) req.completer.complete(false);
    }
    _queue.clear();
    _pumping = false;
  }
}

/// Convenience: auto-show [feature] once (no-op when already seen).
Future<bool> maybeShowCoach(
  BuildContext context,
  CoachFeature feature, {
  bool force = false,
}) =>
    CoachPresenter.maybeShow(context, feature, force: force);

// ---------------------------------------------------------------------------
// The coach sheet itself: what + why-safe + how + [Mengerti] + [Lewati].
// ---------------------------------------------------------------------------

class CoachSheet extends StatelessWidget {
  const CoachSheet({super.key, required this.feature});
  final CoachFeature feature;

  @override
  Widget build(BuildContext context) {
    final content = coachContents[feature]!;
    return Container(
      decoration: BoxDecoration(
        color: context.palette.card.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        border: Border.all(color: context.palette.glassBorder),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: SafeArea(
        top: false,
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
                    color: context.palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.palette.primary.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      content.icon,
                      color: context.palette.primaryDark,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      content.title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              if (content.tagline != null) ...[
                const SizedBox(height: 6),
                Text(
                  content.tagline!,
                  style: TextStyle(
                    color: context.palette.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _CoachLine(
                icon: Icons.info_outline_rounded,
                label: 'Apa ini',
                text: content.what,
              ),
              const SizedBox(height: 10),
              _CoachLine(
                icon: Icons.shield_outlined,
                label: 'Kenapa aman',
                text: content.why,
              ),
              const SizedBox(height: 10),
              _CoachLine(
                icon: Icons.touch_app_outlined,
                label: 'Caranya',
                text: content.how,
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('coach-mengerti'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Mengerti'),
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const ValueKey('coach-lewati'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Lewati'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoachLine extends StatelessWidget {
  const _CoachLine({
    required this.icon,
    required this.label,
    required this.text,
  });
  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: context.palette.tealDark),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(fontSize: 14, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// "?" replay button: "Cara pakai fitur ini". Force-shows the coach.
// ---------------------------------------------------------------------------

class CoachHelpButton extends StatelessWidget {
  const CoachHelpButton({
    super.key,
    required this.feature,
    this.onDark = false,
    this.compact = false,
  });
  final CoachFeature feature;
  final bool onDark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final button = IconButton(
      tooltip: 'Cara pakai fitur ini',
      icon: Icon(
        Icons.help_outline_rounded,
        size: compact ? 20 : 22,
        color: onDark ? Colors.white : null,
      ),
      onPressed: () {
        unawaited(CoachPresenter.show(context, feature));
      },
    );
    if (!onDark) return button;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.black54,
        shape: BoxShape.circle,
      ),
      child: button,
    );
  }
}

// ---------------------------------------------------------------------------
// Auto-show trigger: wraps a feature screen. Fires only when the screen
// is actually the visible one, after a short settle delay, with
// visibility re-checked at fire time — so switching tabs before the
// delay cancels the coach instead of showing it on the wrong tab.
//
// Visibility comes from Visibility.of(context): IndexedStack reports
// each tab through a _VisibilityScope, and Visibility.of registers a
// dependency, so a tab switch rebuilds this trigger with the new
// visibility (no polling, no layout hacks). Constraints cannot prove
// visibility — IndexedStack lays out offstage tabs with full
// constraints and only skips painting / hit-testing them.
// ---------------------------------------------------------------------------

class CoachTrigger extends StatefulWidget {
  const CoachTrigger({
    super.key,
    required this.feature,
    required this.child,
  });
  final CoachFeature feature;
  final Widget child;

  @override
  State<CoachTrigger> createState() => _CoachTriggerState();
}

class _CoachTriggerState extends State<CoachTrigger> {
  static const _settleDelay = Duration(milliseconds: 1000);
  bool _attempted = false;
  bool _scheduled = false;
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Visibility.of registers a dependency: when the IndexedStack tab
    // selection changes, this runs again with the new visibility.
    _visible = Visibility.of(context);
    if (_visible) _schedule();
  }

  void _schedule() {
    if (_attempted || _scheduled) return;
    _scheduled = true;
    Future.delayed(_settleDelay, () {
      _scheduled = false;
      // _visible is refreshed by didChangeDependencies / build, so a
      // tab switch during the delay cancels the show.
      if (!mounted || _attempted || !_visible) return;
      _attempted = true;
      unawaited(maybeShowCoach(context, widget.feature));
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keep the Visibility dependency (and _visible) fresh on every
    // build, so a tab switch that only rebuilds also updates us.
    _visible = Visibility.of(context);
    return widget.child;
  }
}

// ---------------------------------------------------------------------------
// Settings "Panduan" list: replays any coach on demand.
// ---------------------------------------------------------------------------

class CoachGuideSection extends StatelessWidget {
  const CoachGuideSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Panduan',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              'Lihat lagi penjelasan tiap fitur, kapan saja.',
              style: TextStyle(color: context.palette.muted),
            ),
            const SizedBox(height: 8),
            for (final feature in CoachFeature.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  coachContents[feature]!.icon,
                  color: context.palette.primaryDark,
                ),
                title: Text(coachContents[feature]!.title),
                subtitle: Text(coachContents[feature]!.what),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: context.palette.muted,
                ),
                onTap: () {
                  unawaited(CoachPresenter.show(context, feature));
                },
              ),
          ],
        ),
      ),
    );
  }
}

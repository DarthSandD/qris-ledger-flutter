/// Saku v2.4.0 - native Flutter, no WebView.
///
/// Local-first: Hive is the source of truth. Supabase (when configured via
/// --dart-define) adds per-user auth + sync + realtime; without it the app
/// runs fully offline in local-only mode.
///
/// Navigation: floating glass capsule + center Scan FAB (Midnight Ledger).
/// First run: onboarding gates Home; returning users go straight in.
library;

import 'dart:ui';

import 'package:flutter/material.dart';

import 'capture.dart';
import 'motion.dart';
import 'native.dart';
import 'screens/auth_gate.dart';
import 'screens/capture_mode_widgets.dart';
import 'screens/gaji_screen.dart';
import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/ledger_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pending_confirm_sheet.dart';
import 'screens/scan_screen.dart';
import 'screens/settings_screen.dart';
import 'services/supabase_service.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cold start: read the saved theme mode BEFORE the first frame, so a
  // saved dark mode never flashes light. Bounded + swallow-all: a hung
  // prefs plugin must never stall startup (falls back to system).
  AppThemeMode initial = AppThemeMode.system;
  try {
    initial = await AppThemeController.loadInitial()
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    // System default below.
  }
  AppThemeController.instance.seed(initial);
  // Show a loading shell FIRST so the engine always draws a first frame,
  // even if init below throws or hangs. Never leave the user on black.
  runApp(const BootstrapApp());
}

/// Loading shell: inits async, then swaps to the real app (or an error
/// screen with the exception + Retry). No init work happens before the
/// first frame.
class BootstrapApp extends StatefulWidget {
  const BootstrapApp({super.key});

  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() {
      _error = null;
    });
    try {
      await SupabaseService.instance
          .init()
          .timeout(const Duration(seconds: 10));
      // 60s (was 20s): CI smoke Run 39125121554 on the API 30 emulator
      // showed init timing out at exactly 20s on a very slow cold first
      // launch (emulator boot 382s, APK install 260s) — the timeout was
      // the failure, not a hang. Real-device init is <2s, so the 60s bound
      // still fails closed on a genuine hang; the loading shell shows
      // meanwhile and the error screen + Retry still appear on failure.
      await AppState.instance.init().timeout(const Duration(seconds: 60));
      // Re-read the saved theme now that Hive/SharedPreferences are
      // ready (covers prefs that were unavailable at cold start).
      await AppThemeController.instance.init();
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds the whole MaterialApp when the theme mode changes, so
    // a toggle in Settings re-themes every screen immediately.
    return ListenableBuilder(
      listenable: AppThemeController.instance,
      builder: (context, _) {
        final themeMode = AppThemeController.instance.flutterThemeMode;
        if (_error != null) {
          return MaterialApp(
            title: 'Saku',
            theme: appTheme,
            darkTheme: appDarkTheme,
            themeMode: themeMode,
            home: _InitErrorScreen(error: _error!, onRetry: _init),
          );
        }
        if (!_ready) {
          return MaterialApp(
            title: 'Saku',
            theme: appTheme,
            darkTheme: appDarkTheme,
            themeMode: themeMode,
            home: const _LoadingScreen(),
          );
        }
        return const QrisLedgerApp();
      },
    );
  }
}

/// First-frame loading screen (light paper, NOT black).
class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.paper,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Saku',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: context.palette.ink)),
            SizedBox(height: 16),
            CircularProgressIndicator(color: context.palette.primary),
            SizedBox(height: 12),
            Text('Memuat…', style: TextStyle(color: context.palette.muted)),
          ],
        ),
      ),
    );
  }
}

/// Init-failure screen: shows the real exception + Retry. Never black.
class _InitErrorScreen extends StatelessWidget {
  const _InitErrorScreen({required this.error, required this.onRetry});
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.paper,
      appBar: AppBar(title: const Text('Saku')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Aplikasi gagal memuat',
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(error, style: TextStyle(color: context.palette.muted)),
            const SizedBox(height: 24),
            FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.palette.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: onRetry,
                child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}

class QrisLedgerApp extends StatefulWidget {
  const QrisLedgerApp({super.key});

  @override
  State<QrisLedgerApp> createState() => _QrisLedgerAppState();
}

class _QrisLedgerAppState extends State<QrisLedgerApp> {
  bool _authed = false;
  bool? _onboardingDone; // null = still loading the first-run flag.

  @override
  void initState() {
    super.initState();
    final svc = SupabaseService.instance;
    // Local-only mode: no auth gate at all.
    _authed = !svc.isConfigured || svc.isAuthed;
    if (svc.isAuthed) {
      AppState.instance.subscribeRealtime();
    }
    _loadOnboarding();
    svc.authStateChanges.listen((data) {
      final session = data.session;
      final nowAuthed = !svc.isConfigured || session != null;
      if (nowAuthed != _authed && mounted) {
        setState(() => _authed = nowAuthed);
      }
      if (session != null) {
        AppState.instance.subscribeRealtime();
        AppState.instance.sync();
      }
    });
  }

  /// First-run flag: onboarding gates Home on first run only.
  /// Runs after BootstrapApp init, so Hive/SharedPreferences are ready.
  Future<void> _loadOnboarding() async {
    final done = await OnboardingPrefs.isDone();
    if (mounted) setState(() => _onboardingDone = done);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds the whole MaterialApp when the theme mode changes, so
    // a toggle in Settings re-themes every screen immediately.
    return ListenableBuilder(
      listenable: AppThemeController.instance,
      builder: (context, _) {
        final themeMode = AppThemeController.instance.flutterThemeMode;
        if (!_authed) {
          return MaterialApp(
            title: 'Saku',
            theme: appTheme,
            darkTheme: appDarkTheme,
            themeMode: themeMode,
            home: AuthGate(onDone: () => setState(() => _authed = true)),
          );
        }
        // First run: show onboarding before Home. Returning users skip it.
        if (_onboardingDone == null) {
          return MaterialApp(
            title: 'Saku',
            theme: appTheme,
            darkTheme: appDarkTheme,
            themeMode: themeMode,
            home: Scaffold(
              backgroundColor: context.palette.paper,
              body: Center(
                child: CircularProgressIndicator(
                    color: context.palette.primary),
              ),
            ),
          );
        }
        if (!_onboardingDone!) {
          return MaterialApp(
            title: 'Saku',
            theme: appTheme,
            darkTheme: appDarkTheme,
            themeMode: themeMode,
            home: OnboardingScreen(
              onDone: () => setState(() => _onboardingDone = true),
            ),
          );
        }
        return MaterialApp(
          title: 'Saku',
          theme: appTheme,
          darkTheme: appDarkTheme,
          themeMode: themeMode,
          home: const HomeShell(),
        );
      },
    );
  }
}

/// Tab mapping: 0 Beranda, 1 Riwayat, 2 Scan (center FAB), 3 Ringkasan,
/// 4 Gaji. Settings opens as a full route from the profile button.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _tab = 0;
  double _fabScale = 1.0;

  // Pending records answered "Nanti" this session: do not re-ask
  // until the next cold start or the 10-minute reminder tap.
  final Set<String> _snoozedPending = {};
  bool _sheetShowing = false;
  bool _capturePromptChecked = false;

  @override
  void initState() {
    super.initState();
    // CI smoke marker: the harness streams logcat from launch and greps
    // for this line when the emulator dies, so a dead guest still leaves
    // proof of whether Home ever rendered (2026-10-22: every CI death
    // happens right after the onboarding-to-Home transition, and the UI
    // dump dies with the guest, so the dump alone can never answer it).
    debugPrint('SAKU_HOME_RENDERED');
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.installIncomingHandler();
    NativeBridge.onLaunchAction = _handleLaunchAction;
    // Cold start from a notification tap, then the normal resume
    // checks (expire, drain Otomatis queue, pending prompt, and the
    // one-time capture choice for existing users).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final action = await NativeBridge.takeLaunchAction();
      if (action != null) await _handleLaunchAction(action);
      await _onResumeChecks();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (NativeBridge.onLaunchAction == _handleLaunchAction) {
      NativeBridge.onLaunchAction = null;
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onResumeChecks();
    }
  }

  /// Every return to Saku: expire stale pending, drain the Otomatis
  /// queue (which may confirm a pending record by dedup), then ask
  /// "Sudah bayar?" about the newest fresh pending record.
  Future<void> _onResumeChecks() async {
    final state = AppState.instance;
    if (!state.ready) return;
    await state.expirePending();
    await state.drainAutoPayments();
    if (!mounted) return;
    if (!_capturePromptChecked) {
      _capturePromptChecked = true;
      if (!state.captureChoiceSeen) {
        await _showCaptureChoicePrompt();
        if (!mounted) return;
      }
    }
    await _maybeAskPending();
  }

  Future<void> _maybeAskPending() async {
    if (_sheetShowing || !mounted) return;
    final state = AppState.instance;
    final tx = nextPendingToAsk(
      state.transactions,
      DateTime.now().millisecondsSinceEpoch,
      snoozedIds: _snoozedPending,
    );
    if (tx == null) return;
    _sheetShowing = true;
    final answer = await showPendingConfirmSheet(context, tx);
    _sheetShowing = false;
    if (answer == PendingAnswer.later) {
      _snoozedPending.add(tx.id);
    } else {
      // Answered one: ask about the next fresh pending, if any.
      await _maybeAskPending();
    }
  }

  /// Notification tap actions: pending reminder opens the confirm
  /// sheet for that record; tercatat opens the entry editor.
  Future<void> _handleLaunchAction(Map<String, dynamic> action) async {
    final state = AppState.instance;
    await state.expirePending();
    await state.drainAutoPayments();
    if (!mounted) return;
    final kind = (action['action'] ?? '').toString();
    final txId = (action['txId'] ?? '').toString();
    if (kind == 'pending' && txId.isNotEmpty) {
      _snoozedPending.remove(txId);
      for (final tx in state.transactions) {
        if (tx.id == txId && tx.status == 'Pending' && !_sheetShowing) {
          _sheetShowing = true;
          final answer = await showPendingConfirmSheet(context, tx);
          _sheetShowing = false;
          if (answer == PendingAnswer.later) _snoozedPending.add(tx.id);
          return;
        }
      }
    } else if (kind == 'edit') {
      // The auto entry may have just been created by the drain above;
      // fall back to the newest auto entry when the id is unknown.
      var target = state.transactions
          .where((t) => t.id == txId)
          .toList();
      if (target.isEmpty && state.autoTransactions.isNotEmpty) {
        target = [state.autoTransactions.first];
      }
      if (target.isNotEmpty && !_sheetShowing) {
        _sheetShowing = true;
        await showEditEntrySheet(context, target.first);
        _sheetShowing = false;
      }
    }
  }

  /// One-time capture choice for existing users after updating.
  /// Skipping keeps Scan Dulu and never shows again.
  Future<void> _showCaptureChoicePrompt() async {
    if (_sheetShowing || !mounted) return;
    _sheetShowing = true;
    var selected = CaptureMode.scanFirst;
    final chosen = await showModalBottomSheet<CaptureMode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Container(
          decoration: BoxDecoration(
            color: ctx.palette.card.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadii.sheet),
            ),
            border: Border.all(color: ctx.palette.glassBorder),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: SakuSheetHandle()),
                const SizedBox(height: 14),
                const Text(
                  'Mau dicatat gimana?',
                  style:
                      TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'Cara baru di Saku. Pilih sekali saja, '
                  'bisa diganti kapan saja di Pengaturan.',
                  style: TextStyle(color: ctx.palette.muted),
                ),
                const SizedBox(height: 16),
                CaptureModeCards(
                  selected: selected,
                  onSelect: (mode) => setSheet(() => selected = mode),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(selected),
                  child: const Text('Lanjut'),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.of(ctx).pop(CaptureMode.scanFirst),
                  child: const Text('Lewati'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    _sheetShowing = false;
    if (!mounted) return;
    final state = AppState.instance;
    if (chosen == CaptureMode.automatic) {
      final ok = await showOtomatisSetup(context);
      if (!ok) {
        await state.setCaptureMode(CaptureMode.scanFirst);
      }
    } else {
      await state.setCaptureMode(CaptureMode.scanFirst);
    }
  }

  String _syncText() {
    switch (AppState.instance.syncStatus) {
      case SyncStatus.synced:
        return 'Tersinkron';
      case SyncStatus.pending:
        return 'Menunggu';
      case SyncStatus.offline:
        return 'Luring';
      case SyncStatus.localOnly:
        return 'Lokal saja';
    }
  }

  void _select(int tab) {
    if (tab == 2) {
      // Springy pop on the Scan FAB.
      setState(() => _fabScale = 0.85);
      Future.delayed(const Duration(milliseconds: 90), () {
        if (mounted) setState(() => _fabScale = 1.0);
      });
    }
    setState(() => _tab = tab);
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          extendBody: true,
          appBar: AppBar(
            title: Row(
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
                // Expanded + ellipsis (2026-10-22): the emulator-size
                // probe (411 dp wide) caught this title Row overflowing
                // by 37 px once the actions pill claims its width, and
                // large accessibility font sizes squeeze it the same way
                // on real devices. The v2.3.1 layout pass bounded the
                // body rows but never pumped the shell, so the AppBar
                // was never covered until the probe.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Saku',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        'kantong gajimu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: context.palette.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: context.palette.teal,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _syncText(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: context.palette.tealDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Profile icon on Home (top-right) → Settings screen.
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  tooltip: 'Pengaturan',
                  onPressed: _openSettings,
                  icon: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: context.palette.ink.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.person_rounded,
                      color: context.palette.ink,
                      size: 21,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Stack(
            children: [
              Column(
                children: [
                  if (!SupabaseService.instance.isConfigured)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: context.palette.mint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Mode lokal. Hubungkan Supabase untuk sinkron antar perangkat.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: context.palette.tealDark,
                        ),
                      ),
                    ),
                  Expanded(
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        HomeScreen(onGoTab: (t) => _select(t)),
                        const LedgerScreen(),
                        const ScanScreen(),
                        const InsightsScreen(),
                        const GajiScreen(),
                      ],
                    ),
                  ),
                  // Spacer so content never hides behind the floating nav.
                  const SizedBox(height: 96),
                ],
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16 + MediaQuery.of(context).padding.bottom,
                child: _GlassCapsuleNav(
                  selected: _tab,
                  fabScale: _fabScale,
                  onSelect: _select,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Floating glass capsule bottom nav with a center Scan FAB.
class _GlassCapsuleNav extends StatelessWidget {
  const _GlassCapsuleNav({
    required this.selected,
    required this.fabScale,
    required this.onSelect,
  });
  final int selected;
  final double fabScale;
  final void Function(int) onSelect;

  Widget _item(BuildContext context, int index, IconData icon, String label) {
    final active = selected == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => onSelect(index),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppMotion.medium,
          curve: AppMotion.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? context.palette.ink.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: active ? context.palette.ink : context.palette.muted,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? context.palette.ink : context.palette.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: context.palette.card.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: context.palette.glassBorder, width: 1),
            boxShadow: AppShadows.nav,
          ),
          child: Row(
            children: [
              _item(context, 0, Icons.home_rounded, 'Beranda'),
              _item(context, 1, Icons.receipt_long_rounded, 'Riwayat'),
              // Center Scan FAB.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: AnimatedScale(
                  scale: fabScale,
                  duration: const Duration(milliseconds: 140),
                  curve: AppMotion.spring,
                  child: GestureDetector(
                    onTap: () => onSelect(2),
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: context.palette.primary,
                        shape: BoxShape.circle,
                        boxShadow: AppShadows.fab,
                      ),
                      child: const Icon(
                        Icons.qr_code_scanner_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              _item(context, 3, Icons.pie_chart_rounded, 'Ringkasan'),
              _item(context, 4, Icons.account_balance_wallet_rounded, 'Gaji'),
            ],
          ),
        ),
      ),
    );
  }
}

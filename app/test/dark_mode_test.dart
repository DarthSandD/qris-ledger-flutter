library;

/// Dark-mode tests (v2.3.0): full dark theme for the WHOLE app.
///
/// Covers:
/// * Dark palette text contrast: every dark text token >= 4.5:1 against
///   the dark background #0B1220 AND against the dark card #1A2438.
/// * White-on-Scan-red stays >= 4.5:1 (Scan CTA / FAB keep QRIS red).
/// * Light palette UNCHANGED (spot-checks the v2.2.0 values).
/// * Dark card is lifted, NOT pure black (warm feel kept).
/// * Theme-mode storage round-trip (light / dark / system) + the
///   controller notifies listeners on setMode.
/// * Preference persists via SharedPreferences (mock) — dark survives
///   a fresh loadInitial() read.
/// * Toggling Terang -> Gelap -> Ikuti Sistem rebuilds the app with the
///   matching palette surface (widget test through the real controller
///   + MaterialApp theme/darkTheme/themeMode wiring used by main.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qris_ledger/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// WCAG relative luminance + contrast ratio (same formula used to pick
/// the dark palette values in theme.dart).
double _luminance(Color c) {
  double f(double s) =>
      s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  final r = f(c.r);
  final g = f(c.g);
  final b = f(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrast(Color fg, Color bg) {
  final l1 = _luminance(fg);
  final l2 = _luminance(bg);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('dark palette contrast (WCAG >= 4.5:1)', () {
    const bg = Color(0xFF0B1220);
    const card = Color(0xFF1A2438);
    final darkTextTokens = <String, Color>{
      'ink': SakuPalette.dark.ink,
      'muted': SakuPalette.dark.muted,
      'primaryDark (red text)': SakuPalette.dark.primaryDark,
      'tealDark (teal text)': SakuPalette.dark.tealDark,
      'tealText': SakuPalette.dark.tealText,
      'amberDark (amber text)': SakuPalette.dark.amberDark,
      'overLimitText (coral text)': SakuPalette.dark.overLimitText,
      'violet': SakuPalette.dark.violet,
      'needsText': SakuPalette.dark.needsText,
      'wantsText': SakuPalette.dark.wantsText,
      'savingsText': SakuPalette.dark.savingsText,
      'blue': SakuPalette.dark.blue,
    };
    for (final e in darkTextTokens.entries) {
      test('${e.key} on dark background >= 4.5:1', () {
        expect(_contrast(e.value, bg), greaterThanOrEqualTo(4.5));
      });
      test('${e.key} on dark card >= 4.5:1', () {
        expect(_contrast(e.value, card), greaterThanOrEqualTo(4.5));
      });
    }
    test('category colors on dark background >= 4.5:1', () {
      for (final e in SakuPalette.dark.categoryMeaning.entries) {
        expect(_contrast(e.value, bg), greaterThanOrEqualTo(4.5),
            reason: 'category ${e.key}');
      }
    });
    test('white on Scan red (CTA / FAB) >= 4.5:1', () {
      expect(_contrast(Colors.white, SakuPalette.dark.primary),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(Colors.white, SakuPalette.light.primary),
          greaterThanOrEqualTo(4.5));
    });
    test('dark card is lifted, not pure black', () {
      expect(SakuPalette.dark.card, isNot(Colors.black));
      expect(_luminance(SakuPalette.dark.card),
          greaterThan(_luminance(SakuPalette.dark.paper)));
    });
  });

  group('light palette unchanged (v2.2.0 values)', () {
    test('core light tokens are the v2.2.0 values', () {
      expect(SakuPalette.light.paper, const Color(0xFFFAF8F5));
      expect(SakuPalette.light.ink, const Color(0xFF0B1220));
      expect(SakuPalette.light.primary, const Color(0xFFE11D2E));
      expect(SakuPalette.light.teal, const Color(0xFF0E7C7B));
      expect(SakuPalette.light.card, const Color(0xFFFFFFFF));
      expect(SakuPalette.light.violet, const Color(0xFF7C3AED));
    });
    test('light ThemeData still uses the light palette', () {
      expect(appTheme.scaffoldBackgroundColor, SakuPalette.light.paper);
      expect(appTheme.brightness, Brightness.light);
      expect(appDarkTheme.brightness, Brightness.dark);
      expect(appDarkTheme.scaffoldBackgroundColor, SakuPalette.dark.paper);
    });
  });

  group('theme mode storage + controller', () {
    setUp(() {
      AppThemeController.instance.seed(AppThemeMode.system);
    });
    tearDown(() {
      AppThemeController.instance.seed(AppThemeMode.system);
    });

    test('storage round-trip for all three modes', () {
      for (final mode in AppThemeMode.values) {
        expect(AppThemeMode.fromStorage(mode.storageValue), mode);
      }
      expect(AppThemeMode.fromStorage(null), AppThemeMode.system);
      expect(AppThemeMode.fromStorage('bogus'), AppThemeMode.system);
    });

    test('flutter ThemeMode mapping', () {
      expect(AppThemeMode.light.flutterThemeMode, ThemeMode.light);
      expect(AppThemeMode.dark.flutterThemeMode, ThemeMode.dark);
      expect(AppThemeMode.system.flutterThemeMode, ThemeMode.system);
    });

    test('labels are Bahasa Indonesia', () {
      expect(AppThemeMode.light.label, 'Terang');
      expect(AppThemeMode.dark.label, 'Gelap');
      expect(AppThemeMode.system.label, 'Ikuti Sistem');
    });

    test('setMode notifies listeners', () {
      final controller = AppThemeController.instance;
      var notified = 0;
      controller.addListener(() => notified++);
      controller.setMode(AppThemeMode.dark);
      expect(controller.mode, AppThemeMode.dark);
      expect(notified, 1);
      // Same mode again: no redundant notify.
      controller.setMode(AppThemeMode.dark);
      expect(notified, 1);
    });

    test('preference persists via SharedPreferences (mock)', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'dark'});
      expect(await AppThemeController.loadInitial(), AppThemeMode.dark);
      // Switching persists: the write is fire-and-forget, so wait a tick.
      await AppThemeController.instance.setMode(AppThemeMode.light);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppThemeController.storageKey), 'light');
      // A fresh read sees the new value (dark survives a restart).
      expect(await AppThemeController.loadInitial(), AppThemeMode.light);
    });
  });

  group('toggling re-themes the app (widget)', () {
    setUp(() {
      AppThemeController.instance.seed(AppThemeMode.system);
    });
    tearDown(() {
      AppThemeController.instance.seed(AppThemeMode.system);
    });

    Widget buildThemedApp() {
      return ListenableBuilder(
        listenable: AppThemeController.instance,
        builder: (context, _) => MaterialApp(
          theme: appTheme,
          darkTheme: appDarkTheme,
          themeMode: AppThemeController.instance.flutterThemeMode,
          home: Scaffold(
            body: Builder(
              builder: (context) => Text(
                'paper=${context.palette.paper.toString()}',
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('Terang -> Gelap -> Ikuti Sistem rebuilds surfaces',
        (tester) async {
      // Start light.
      await AppThemeController.instance.setMode(AppThemeMode.light);
      await tester.pumpWidget(buildThemedApp());
      expect(find.text('paper=${SakuPalette.light.paper}'), findsOneWidget);

      // Toggle to dark: the app rebuilds with the dark surface.
      // pumpAndSettle (not a single pump): the mode change propagates
      // through the Theme inherited widget, which takes an extra frame
      // for dependents to rebuild.
      await AppThemeController.instance.setMode(AppThemeMode.dark);
      await tester.pumpAndSettle();
      expect(find.text('paper=${SakuPalette.dark.paper}'), findsOneWidget);
      expect(Theme.of(tester.element(find.byType(Scaffold))).brightness,
          Brightness.dark);

      // Toggle to system: ThemeMode.system is honoured (in tests the
      // platform brightness defaults to light, so the surface is light).
      await AppThemeController.instance.setMode(AppThemeMode.system);
      await tester.pumpAndSettle();
      expect(AppThemeController.instance.flutterThemeMode, ThemeMode.system);
      expect(find.text('paper=${SakuPalette.light.paper}'), findsOneWidget);
    });

    testWidgets('dark ThemeData drives Card + Dialog surfaces',
        (tester) async {
      await AppThemeController.instance.setMode(AppThemeMode.dark);
      await tester.pumpWidget(buildThemedApp());
      final theme = Theme.of(tester.element(find.byType(Scaffold)));
      expect(theme.cardTheme.color, SakuPalette.dark.card);
      expect(theme.dialogTheme.backgroundColor,
          SakuPalette.dark.cardElevated);
    });
  });
}

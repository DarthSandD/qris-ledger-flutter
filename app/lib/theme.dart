/// Saku design tokens + shared widgets (formerly QRIS Ledger, v2.2.0).
///
/// Brand: "Saku" — Indonesian for pocket. Tagline: "kantong gajimu".
/// Headline: "Scan untuk tahu. Scan untuk lindungi."
/// (User-facing brand copy lives in lib/brand.dart — SakuBrand.)
///
/// COLOR PSYCHOLOGY SYSTEM (v2.2.0) — every token documents its role +
/// feeling. 60-30-10: ~60% warm paper, ~30% deep ink, ~10% accents.
/// * Warm paper #FAF8F5 — human, authentic, calm. The default surface.
/// * Deep ink #0B1220 — trust, premium. Text, hero, nav-active.
/// * Calm teal #0E7C7B (+ mint tint) — safe, on-track, growth.
///   Savings + success + Paid. Teal text on paper: 4.7:1.
/// * QRIS red #E11D2E — Scan action + urgent attention ONLY, sparingly.
///   Never for over-limit, never for wants. Red text on paper must use
///   primaryDark #B50F1D (6.5:1); plain red on paper is 4.5:1 borderline.
/// * Warm amber #F59E0B — Hati-hati / watch out. Text uses amberDark.
/// * Soft coral #F97066 — over-limit alert WITHOUT shame. Fill/icon only;
///   text uses overLimitText #B42318 (6.2:1). Always paired with a kind
///   sentence + an icon — never red alone, never coral alone.
/// * Buckets carry meaning: Kebutuhan = deep teal-blue (stability),
///   Keinginan = warm orange (energy / choice), Tabungan = forest green
///   (growth). Orange/coral fills use darker *Text variants for text.
/// * Violet #7C3AED — hero / brand moments ONLY (hero gradient).
///   Never for categories, never for states.
/// * Semantic states are ALWAYS icon + text (color-blind safe).
///   All text colors meet ≥4.5:1 against paper #FAF8F5 and white.
///
/// DARK THEME (v2.3.0) — same psychology, adapted for dark surfaces.
/// Background is deep ink #0B1220; cards are lifted #1A2438 (NOT pure
/// black, warm feel kept). Text is off-white #F1F5F9 (17.1:1) and muted
/// #94A3B8 (7.3:1). Accents are lightened just enough to stay readable
/// AND keep meaning: safe = teal #2DD4BF, watch-out = amber #FCD34D,
/// over-limit = soft coral text #FCA5A5, Scan = QRIS red #E11D2E
/// (unchanged — white on it is 4.75:1, and it must stay recognisably
/// QRIS red). Violet hero still works on dark. Every dark text token
/// was verified ≥4.5:1 against #0B1220 (see test/dark_mode_test.dart).
///
/// All colors live HERE — screens must use `context.palette` (a
/// [SakuPalette]) / AppRadii / AppShadows / AppMotion / AppType /
/// AppGlass, never hardcoded Color(0x...) values. [AppColors] is the
/// LIGHT palette kept for the const light [ThemeData]; [AppColorsDark]
/// is the dark palette. Widgets must NOT read [AppColors] directly —
/// they read `context.palette`, which resolves by brightness.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brand identity constants. Package stays com.darren.qrisledger.
/// Kept for compat — user-facing brand copy lives in lib/brand.dart
/// (SakuBrand) and must be used for any displayed string.
class AppBrand {
  static const name = 'Saku';
  static const tagline = 'kantong gajimu';
  static const fullTagline = 'Saku — kantong gajimu';
  static const package = 'com.darren.qrisledger';
}

class AppColors {
  // Core — each token names its role + feeling (see file header).
  // ~60% warm paper: human, authentic, calm. Default surface.
  static const ink = Color(0xFF0B1220); // ~30%: trust, premium. Text/hero.
  static const inkDeep = Color(0xFF070D1A);
  static const paper = Color(0xFFFAF8F5); // warm paper background
  static const card = Colors.white;
  // QRIS red: Scan action + urgent attention ONLY, sparingly.
  // Never over-limit (use coral), never wants (use orange).
  static const primary = Color(0xFFE11D2E);
  // Darker red for red TEXT on paper (6.5:1). Plain red is borderline.
  static const primaryDark = Color(0xFFB50F1D);
  // Violet: hero / brand moments ONLY (hero gradient). Never states.
  static const violet = Color(0xFF7C3AED);
  static const violetDeep = Color(0xFF4C1D95);
  // Calm teal: safe, on-track, growth. Savings + success + Paid.
  // Teal text on paper: 4.7:1. Mint = soft teal-tinted background.
  static const teal = Color(0xFF0E7C7B);
  static const tealDark = Color(0xFF0A5C5B);
  static const mint = Color(0xFFD9F0EE);
  // Warm amber: Hati-hati / watch out. Text uses amberDark (6.7:1).
  static const amber = Color(0xFFF59E0B);
  static const amberDark = Color(0xFF92400E);
  static const blue = Color(0xFF2563EB);
  // Secondary text on paper: 5.1:1 (passes ≥4.5:1).
  static const muted = Color(0xFF5B6B7F);
  static const mutedDark = Color(0xFF94A3B8); // secondary text ON INK only
  // Warm-tinted borders to sit on warm paper (not cool gray).
  static const border = Color(0xFFE9E3DC);
  static const borderSoft = Color(0xFFF0EBE5);
  // Soft coral: over-limit alert WITHOUT shame. Fill/icon ONLY —
  // text must use overLimitText (6.2:1). Always + kind copy + icon,
  // never color alone, never plain red for over-limit.
  static const overLimit = Color(0xFFF97066);
  static const overLimitText = Color(0xFFB42318);

  // Saku aliases — same values, brand-readable names.
  static const scanRed = Color(0xFFE11D2E); // QRIS red: Scan action only
  static const danger = Color(0xFFE11D2E); // urgent attention only
  static const success = Color(0xFF0E7C7B); // teal = Paid / positive
  static const warning = Color(0xFFF59E0B);
  static const surface = Color(0xFFFAF8F5);
  static const onInk = Colors.white;
  static const onPaper = Color(0xFF0B1220);
  static const violetSoft = Color(0xFFDDD6FE);
  static const inkSoft = Color(0xFF1E293B);
  static const violetGlow = Color(0x667C3AED);

  // Glass capsule nav (floating bottom nav).
  static const navGlassBackground = Color(0xE6FFFFFF); // ~90% white
  static const navGlassBorder = Color(0x330B1220);
  static const navActiveBackground = Color(0xFF0B1220);
  static const navActiveForeground = Colors.white;
  static const navInactiveForeground = Color(0xFF5B6B7F);
  // Scan FAB inside the capsule nav.
  static const navFabBackground = Color(0xFFE11D2E);
  static const navFabForeground = Colors.white;

  // Translucent-blur surfaces (use with GlassBlur / AppGlass).
  static const blurSurface = Color(0xB3FFFFFF); // ~70% white over blur
  static const blurSurfaceDark = Color(0x660B1220);
  static const blurBorder = Color(0x40FFFFFF);
  static const glassBorder = blurBorder;

  // Hero gradient (used ONLY on the balance hero card).
  static const heroGradient = LinearGradient(
    colors: [Color(0xFF0B1220), Color(0xFF4C1D95), Color(0xFF7C3AED)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.55, 1.0],
  );

  // Bucket hues — each carries meaning (bars + pills + icons).
  // Kebutuhan = deep teal-blue (stability). Text-safe as-is (6.7:1).
  static const needs = Color(0xFF1D5C8A);
  static const needsText = Color(0xFF1D5C8A);
  // Keinginan = warm orange (energy / choice). Fill/icon only —
  // text must use wantsText (4.9:1); plain orange text is 3.4:1.
  static const wants = Color(0xFFEA580C);
  static const wantsText = Color(0xFFC2410C);
  // Tabungan = forest green (growth). Text-safe as-is (4.7:1 on paper);
  // savingsText is the darker variant for small text (6.7:1).
  static const savings = Color(0xFF15803D);
  static const savingsText = Color(0xFF166534);

  static Color bucketColor(String bucket) {
    switch (bucket) {
      case 'Needs':
        return needs;
      case 'Wants':
        return wants;
      case 'Savings':
        return savings;
      default:
        return muted;
    }
  }

  /// Category colors WITH meaning — name-based, text-safe (all ≥4.7:1
  /// on paper/white), so a category reads the same everywhere
  /// (donut + pills + icons). Unknown names fall back to the palette.
  static const Map<String, Color> categoryMeaning = {
    // Energy / choice — appetite, everyday pleasures.
    'Makanan & Minuman': Color(0xFFC2410C),
    // Movement / stability — steady, reliable.
    'Transport': Color(0xFF1D5C8A),
    // Daily essentials — grounded, sustaining.
    'Belanja / Groceries': Color(0xFF166534),
    // Steady obligations — calm, neutral slate.
    'Tagihan': Color(0xFF475569),
    // Fun / play — warm, lively (dark pink, text-safe).
    'Hiburan': Color(0xFFBE185D),
    // Care / wellbeing — calm teal.
    'Kesehatan': Color(0xFF0E7C7B),
    // Growth / learning — deep blue.
    'Pendidikan': Color(0xFF1E40AF),
    // Everything else — muted slate.
    'Lainnya': Color(0xFF5B6B7F),
  };

  /// Category color for [category]. Prefers the meaning map above;
  /// [order]-indexed palette is the fallback for custom categories.
  static Color categoryColor(String category, List<String> order) {
    final named = categoryMeaning[category];
    if (named != null) return named;
    final i = order.indexOf(category);
    const palette = [
      Color(0xFFC2410C),
      Color(0xFF1D5C8A),
      Color(0xFF166534),
      Color(0xFF475569),
      Color(0xFFBE185D),
      Color(0xFF0E7C7B),
      Color(0xFF1E40AF),
      Color(0xFF5B6B7F),
    ];
    if (i < 0) return palette.last;
    return palette[i % palette.length];
  }
}

/// DARK palette (v2.3.0) — mirrors [AppColors] token-for-token so the
/// light [ThemeData] and the dark [ThemeData] stay structurally aligned.
/// Same psychology, adapted for dark: background deep ink #0B1220,
/// cards lifted #1A2438 (NOT pure black — warm feel kept), text
/// off-white #F1F5F9. Accents lightened for readability, meaning kept.
/// Every text token verified ≥4.5:1 against #0B1220 (dark_mode_test).
/// Only used via [SakuPalette.dark] / [appDarkTheme] — widgets read
/// `context.palette`, never this class directly.
class AppColorsDark {
  static const ink = Color(0xFFF1F5F9); // primary text on dark
  static const inkDeep = Color(0xFF070D1A); // gradient start, stays near-black
  static const paper = Color(0xFF0B1220); // dark background
  static const card = Color(0xFF1A2438); // lifted surface
  static const cardElevated = Color(0xFF1F2B45); // sheets / dialogs
  static const primary = Color(0xFFE11D2E); // QRIS red — UNCHANGED (white on it 4.75:1)
  static const primaryDark = Color(0xFFFDA4AF); // red TEXT on dark (9.9:1)
  static const violet = Color(0xFFA78BFA); // violet accent on dark (6.9:1)
  static const violetDeep = Color(0xFF6D28D9); // hero gradient on dark
  static const teal = Color(0xFF0E7C7B); // teal FILL (white on it 5.0:1)
  static const tealText = Color(0xFF2DD4BF); // teal TEXT on dark (10.1:1)
  static const tealDark = Color(0xFF5EEAD4); // light teal text on dark (12.7:1)
  static const mint = Color(0xFF143B39); // teal-tinted surface on dark
  static const amber = Color(0xFFF59E0B); // amber FILL
  static const amberDark = Color(0xFFFCD34D); // amber TEXT on dark (13.0:1)
  static const blue = Color(0xFF60A5FA);
  static const muted = Color(0xFF94A3B8); // secondary text on dark (7.3:1)
  static const mutedDark = Color(0xFFCBD5E1); // secondary text ON INK in dark
  static const border = Color(0xFF2A3752);
  static const borderSoft = Color(0xFF223047);
  static const overLimit = Color(0xFFF97066); // coral FILL
  static const overLimitText = Color(0xFFFCA5A5); // coral TEXT on dark (9.9:1)

  static const scanRed = Color(0xFFE11D2E);
  static const danger = Color(0xFFE11D2E);
  static const success = Color(0xFF2DD4BF);
  static const warning = Color(0xFFF59E0B);
  static const surface = Color(0xFF0B1220);
  static const onInk = Color(0xFF0B1220); // text on ink-colored (now light) chips
  static const onPaper = Color(0xFFF1F5F9);
  static const violetSoft = Color(0xFF2E1065); // violet-tinted surface on dark
  static const inkSoft = Color(0xFF2A3752);
  static const violetGlow = Color(0x667C3AED);

  static const navGlassBackground = Color(0xD91A2438); // ~85% lifted card
  static const navGlassBorder = Color(0x33FFFFFF);
  static const navActiveBackground = Color(0xFFF1F5F9); // light pill on dark
  static const navActiveForeground = Color(0xFF0B1220);
  static const navInactiveForeground = Color(0xFF94A3B8);
  static const navFabBackground = Color(0xFFE11D2E);
  static const navFabForeground = Color(0xFFFFFFFF);

  static const blurSurface = Color(0xB31A2438); // ~70% lifted card over blur
  static const blurSurfaceDark = Color(0x660B1220);
  static const blurBorder = Color(0x40FFFFFF);
  static const glassBorder = blurBorder;

  static const heroGradient = LinearGradient(
    colors: [Color(0xFF0B1220), Color(0xFF2E1065), Color(0xFF6D28D9)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.55, 1.0],
  );

  static const needs = Color(0xFF38BDF8);
  static const needsText = Color(0xFF38BDF8);
  static const wants = Color(0xFFFB923C);
  static const wantsText = Color(0xFFFDBA74);
  static const savings = Color(0xFF4ADE80);
  static const savingsText = Color(0xFF86EFAC);

  /// Chart / pie-slice label: dark ink on the lightened dark slices
  /// (white on a lightened slice would fail contrast).
  static const chartLabel = Color(0xFF0B1220);

  static const Map<String, Color> categoryMeaning = {
    'Makanan & Minuman': Color(0xFFFB923C),
    'Transport': Color(0xFF38BDF8),
    'Belanja / Groceries': Color(0xFF4ADE80),
    'Tagihan': Color(0xFF94A3B8),
    'Hiburan': Color(0xFFF472B6),
    'Kesehatan': Color(0xFF2DD4BF),
    'Pendidikan': Color(0xFF60A5FA),
    'Lainnya': Color(0xFF94A3B8),
  };

  static Color categoryColor(String category, List<String> order) {
    final named = categoryMeaning[category];
    if (named != null) return named;
    final i = order.indexOf(category);
    const palette = [
      Color(0xFFFB923C),
      Color(0xFF38BDF8),
      Color(0xFF4ADE80),
      Color(0xFF94A3B8),
      Color(0xFFF472B6),
      Color(0xFF2DD4BF),
      Color(0xFF60A5FA),
      Color(0xFF94A3B8),
    ];
    if (i < 0) return palette.last;
    return palette[i % palette.length];
  }
}

/// Resolved color palette for one brightness. Widgets read colors ONLY
/// through `context.palette` — never [AppColors] / [AppColorsDark]
/// directly — so a theme toggle rebuilds every screen with the right
/// colors. [SakuPalette.light] mirrors [AppColors] exactly (light mode
/// UNCHANGED); [SakuPalette.dark] mirrors [AppColorsDark].
class SakuPalette {
  const SakuPalette({
    required this.isDark,
    required this.ink,
    required this.inkDeep,
    required this.paper,
    required this.card,
    required this.cardElevated,
    required this.primary,
    required this.primaryDark,
    required this.violet,
    required this.violetDeep,
    required this.teal,
    required this.tealText,
    required this.tealDark,
    required this.mint,
    required this.amber,
    required this.amberDark,
    required this.blue,
    required this.muted,
    required this.mutedDark,
    required this.border,
    required this.borderSoft,
    required this.overLimit,
    required this.overLimitText,
    required this.scanRed,
    required this.danger,
    required this.success,
    required this.warning,
    required this.surface,
    required this.onInk,
    required this.onPaper,
    required this.violetSoft,
    required this.inkSoft,
    required this.violetGlow,
    required this.navGlassBackground,
    required this.navGlassBorder,
    required this.navActiveBackground,
    required this.navActiveForeground,
    required this.navInactiveForeground,
    required this.navFabBackground,
    required this.navFabForeground,
    required this.blurSurface,
    required this.blurSurfaceDark,
    required this.blurBorder,
    required this.glassBorder,
    required this.heroGradient,
    required this.logoGradient,
    required this.needs,
    required this.needsText,
    required this.wants,
    required this.wantsText,
    required this.savings,
    required this.savingsText,
    required this.chartLabel,
    required this.categoryMeaning,
    required this.avatarColors,
  });

  final Color ink;
  final Color inkDeep;
  final Color paper;
  final Color card;
  final Color cardElevated;
  final Color primary;
  final Color primaryDark;
  final Color violet;
  final Color violetDeep;
  final Color teal;
  final Color tealText;
  final Color tealDark;
  final Color mint;
  final Color amber;
  final Color amberDark;
  final Color blue;
  final Color muted;
  final Color mutedDark;
  final Color border;
  final Color borderSoft;
  final Color overLimit;
  final Color overLimitText;
  final Color scanRed;
  final Color danger;
  final Color success;
  final Color warning;
  final Color surface;
  final Color onInk;
  final Color onPaper;
  final Color violetSoft;
  final Color inkSoft;
  final Color violetGlow;
  final Color navGlassBackground;
  final Color navGlassBorder;
  final Color navActiveBackground;
  final Color navActiveForeground;
  final Color navInactiveForeground;
  final Color navFabBackground;
  final Color navFabForeground;
  final Color blurSurface;
  final Color blurSurfaceDark;
  final Color blurBorder;
  final Color glassBorder;
  final LinearGradient heroGradient;
  /// Logo-badge gradient: stays dark in BOTH modes so the white `S`
  /// stays readable. Light = exact v2.2.0 [ink, violet]; dark = deep
  /// ink + deep violet (an off-white badge would hide the white `S`).
  final LinearGradient logoGradient;
  final Color needs;
  final Color needsText;
  final Color wants;
  final Color wantsText;
  final Color savings;
  final Color savingsText;
  final Color chartLabel;
  final Map<String, Color> categoryMeaning;
  final List<Color> avatarColors;

  /// `tealDark` is the light-mode "teal text" token; in dark mode the
  /// same call sites must read the light-teal text token. Kept as a
  /// named getter pair so call sites use [tealText] for teal text on
  /// any background and [teal] for teal fills.
  final bool isDark;
  /// Text-safe bucket color: the *Text variant for TEXT (e.g. the
  /// `%` label), where the fill [bucketColor] would fail contrast in
  /// dark mode. Fill (dots, bars) keeps [bucketColor].
  Color bucketTextColor(String bucket) {
    switch (bucket) {
      case 'Needs':
        return needsText;
      case 'Wants':
        return wantsText;
      case 'Savings':
        return savingsText;
      default:
        return muted;
    }
  }

  Color bucketColor(String bucket) {
    switch (bucket) {
      case 'Needs':
        return needs;
      case 'Wants':
        return wants;
      case 'Savings':
        return savings;
      default:
        return muted;
    }
  }

  Color categoryColor(String category, List<String> order) {
    final named = categoryMeaning[category];
    if (named != null) return named;
    final i = order.indexOf(category);
    const fallback = [
      Color(0xFFC2410C),
      Color(0xFF1D5C8A),
      Color(0xFF166534),
      Color(0xFF475569),
      Color(0xFFBE185D),
      Color(0xFF0E7C7B),
      Color(0xFF1E40AF),
      Color(0xFF5B6B7F),
    ];
    // Fallback palette is per-palette: dark uses the lightened list.
    final darkFallback = [
      const Color(0xFFFB923C),
      const Color(0xFF38BDF8),
      const Color(0xFF4ADE80),
      const Color(0xFF94A3B8),
      const Color(0xFFF472B6),
      const Color(0xFF2DD4BF),
      const Color(0xFF60A5FA),
      const Color(0xFF94A3B8),
    ];
    final list = isDark ? darkFallback : fallback;
    if (i < 0) return list.last;
    return list[i % list.length];
  }

  Color avatarColor(String name) {
    var h = 0;
    for (final c in name.codeUnits) {
      h = (h * 31 + c) & 0xFFFFFFFF;
    }
    return avatarColors[h % avatarColors.length];
  }

  static const light = SakuPalette(
    isDark: false,
    ink: AppColors.ink,
    inkDeep: AppColors.inkDeep,
    paper: AppColors.paper,
    card: AppColors.card,
    cardElevated: AppColors.card,
    primary: AppColors.primary,
    primaryDark: AppColors.primaryDark,
    violet: AppColors.violet,
    violetDeep: AppColors.violetDeep,
    teal: AppColors.teal,
    tealText: AppColors.teal,
    tealDark: AppColors.tealDark,
    mint: AppColors.mint,
    amber: AppColors.amber,
    amberDark: AppColors.amberDark,
    blue: AppColors.blue,
    muted: AppColors.muted,
    mutedDark: AppColors.mutedDark,
    border: AppColors.border,
    borderSoft: AppColors.borderSoft,
    overLimit: AppColors.overLimit,
    overLimitText: AppColors.overLimitText,
    scanRed: AppColors.scanRed,
    danger: AppColors.danger,
    success: AppColors.success,
    warning: AppColors.warning,
    surface: AppColors.surface,
    onInk: AppColors.onInk,
    onPaper: AppColors.onPaper,
    violetSoft: AppColors.violetSoft,
    inkSoft: AppColors.inkSoft,
    violetGlow: AppColors.violetGlow,
    navGlassBackground: AppColors.navGlassBackground,
    navGlassBorder: AppColors.navGlassBorder,
    navActiveBackground: AppColors.navActiveBackground,
    navActiveForeground: AppColors.navActiveForeground,
    navInactiveForeground: AppColors.navInactiveForeground,
    navFabBackground: AppColors.navFabBackground,
    navFabForeground: AppColors.navFabForeground,
    blurSurface: AppColors.blurSurface,
    blurSurfaceDark: AppColors.blurSurfaceDark,
    blurBorder: AppColors.blurBorder,
    glassBorder: AppColors.glassBorder,
    heroGradient: AppColors.heroGradient,
    logoGradient: LinearGradient(
      colors: [AppColors.ink, AppColors.violet],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    needs: AppColors.needs,
    needsText: AppColors.needsText,
    wants: AppColors.wants,
    wantsText: AppColors.wantsText,
    savings: AppColors.savings,
    savingsText: AppColors.savingsText,
    chartLabel: Color(0xFFFFFFFF),
    categoryMeaning: AppColors.categoryMeaning,
    avatarColors: [
      Color(0xFFC2410C),
      Color(0xFF1D5C8A),
      Color(0xFF166534),
      Color(0xFF475569),
      Color(0xFFBE185D),
      Color(0xFF0E7C7B),
      Color(0xFF1E40AF),
      Color(0xFF5B6B7F),
    ],
  );

  static const dark = SakuPalette(
    isDark: true,
    ink: AppColorsDark.ink,
    inkDeep: AppColorsDark.inkDeep,
    paper: AppColorsDark.paper,
    card: AppColorsDark.card,
    cardElevated: AppColorsDark.cardElevated,
    primary: AppColorsDark.primary,
    primaryDark: AppColorsDark.primaryDark,
    violet: AppColorsDark.violet,
    violetDeep: AppColorsDark.violetDeep,
    teal: AppColorsDark.teal,
    tealText: AppColorsDark.tealText,
    tealDark: AppColorsDark.tealDark,
    mint: AppColorsDark.mint,
    amber: AppColorsDark.amber,
    amberDark: AppColorsDark.amberDark,
    blue: AppColorsDark.blue,
    muted: AppColorsDark.muted,
    mutedDark: AppColorsDark.mutedDark,
    border: AppColorsDark.border,
    borderSoft: AppColorsDark.borderSoft,
    overLimit: AppColorsDark.overLimit,
    overLimitText: AppColorsDark.overLimitText,
    scanRed: AppColorsDark.scanRed,
    danger: AppColorsDark.danger,
    success: AppColorsDark.success,
    warning: AppColorsDark.warning,
    surface: AppColorsDark.surface,
    onInk: AppColorsDark.onInk,
    onPaper: AppColorsDark.onPaper,
    violetSoft: AppColorsDark.violetSoft,
    inkSoft: AppColorsDark.inkSoft,
    violetGlow: AppColorsDark.violetGlow,
    navGlassBackground: AppColorsDark.navGlassBackground,
    navGlassBorder: AppColorsDark.navGlassBorder,
    navActiveBackground: AppColorsDark.navActiveBackground,
    navActiveForeground: AppColorsDark.navActiveForeground,
    navInactiveForeground: AppColorsDark.navInactiveForeground,
    navFabBackground: AppColorsDark.navFabBackground,
    navFabForeground: AppColorsDark.navFabForeground,
    blurSurface: AppColorsDark.blurSurface,
    blurSurfaceDark: AppColorsDark.blurSurfaceDark,
    blurBorder: AppColorsDark.blurBorder,
    glassBorder: AppColorsDark.glassBorder,
    heroGradient: AppColorsDark.heroGradient,
    logoGradient: LinearGradient(
      colors: [AppColorsDark.inkDeep, AppColorsDark.violetDeep],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    needs: AppColorsDark.needs,
    needsText: AppColorsDark.needsText,
    wants: AppColorsDark.wants,
    wantsText: AppColorsDark.wantsText,
    savings: AppColorsDark.savings,
    savingsText: AppColorsDark.savingsText,
    chartLabel: AppColorsDark.chartLabel,
    categoryMeaning: AppColorsDark.categoryMeaning,
    avatarColors: [
      Color(0xFFFB923C),
      Color(0xFF38BDF8),
      Color(0xFF4ADE80),
      Color(0xFF94A3B8),
      Color(0xFFF472B6),
      Color(0xFF2DD4BF),
      Color(0xFF60A5FA),
      Color(0xFF94A3B8),
    ],
  );
}

/// `context.palette` — the single source of truth for colors in
/// widgets. Resolves by the ambient [Theme] brightness, so toggling
/// the theme rebuilds every screen with the right palette.
extension SakuThemeContext on BuildContext {
  SakuPalette get palette =>
      Theme.of(this).brightness == Brightness.dark
          ? SakuPalette.dark
          : SakuPalette.light;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

/// Theme-mode preference: Terang (Light) / Gelap (Dark) /
/// Ikuti Sistem (System). Stored as the string 'light' | 'dark' |
/// 'system' under [storageKey].
enum AppThemeMode {
  light,
  dark,
  system;

  String get storageValue => switch (this) {
        AppThemeMode.light => 'light',
        AppThemeMode.dark => 'dark',
        AppThemeMode.system => 'system',
      };

  /// Indonesian label shown in Settings → Tampilan.
  String get label => switch (this) {
        AppThemeMode.light => 'Terang',
        AppThemeMode.dark => 'Gelap',
        AppThemeMode.system => 'Ikuti Sistem',
      };

  ThemeMode get flutterThemeMode => switch (this) {
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
        AppThemeMode.system => ThemeMode.system,
      };

  static AppThemeMode fromStorage(String? value) => switch (value) {
        'light' => AppThemeMode.light,
        'dark' => AppThemeMode.dark,
        _ => AppThemeMode.system,
      };
}

/// Single source of truth for the theme mode.
///
/// * Read: [loadInitial] before the first frame (see main.dart) so a
///   saved dark mode never flashes light; [init] re-reads after
///   [AppState] init in case prefs appeared late.
/// * Write: [setMode] updates listeners synchronously (the UI rebuilds
///   immediately) and persists fire-and-forget — SharedPreferences
///   primary + Hive `meta` mirror. Every persist is wrapped in
///   try/catch + timeout and NEVER throws: a hung Hive write must
///   never block the UI (lesson from the onboarding Hive hang).
class AppThemeController extends ChangeNotifier {
  AppThemeController._();
  static final AppThemeController instance = AppThemeController._();

  static const storageKey = 'themeMode';
  static const _persistTimeout = Duration(seconds: 2);

  AppThemeMode _mode = AppThemeMode.system;
  AppThemeMode get mode => _mode;
  ThemeMode get flutterThemeMode => _mode.flutterThemeMode;

  /// Seed before the first frame (from [loadInitial]). No notify —
  /// nothing is listening yet.
  void seed(AppThemeMode mode) {
    _mode = mode;
  }

  /// Reads the saved mode: SharedPreferences first, Hive `meta` box
  /// mirror second (only if already open — never opens a box here),
  /// system default otherwise. Never throws; every step is
  /// timeout-bounded so a hung plugin can never stall cold start.
  static Future<AppThemeMode> loadInitial() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(milliseconds: 1500));
      final stored = prefs.getString(storageKey);
      if (stored != null) return AppThemeMode.fromStorage(stored);
    } catch (_) {
      // Prefs unavailable/hung — fall through to the Hive mirror.
    }
    try {
      if (Hive.isBoxOpen('meta')) {
        final stored = Hive.box('meta').get(storageKey) as String?;
        if (stored != null) return AppThemeMode.fromStorage(stored);
      }
    } catch (_) {
      // Hive mirror unreadable — system default below.
    }
    return AppThemeMode.system;
  }

  Future<void> init() async {
    final loaded = await loadInitial();
    if (loaded != _mode) {
      _mode = loaded;
      notifyListeners();
    }
  }

  /// Applies [mode] immediately (listeners rebuild) and persists
  /// fire-and-forget. Never awaits the persist, never throws.
  Future<void> setMode(AppThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    unawaited(_persist(mode));
  }

  Future<void> _persist(AppThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(_persistTimeout);
      await prefs
          .setString(storageKey, mode.storageValue)
          .timeout(_persistTimeout);
    } catch (_) {
      // Primary store failed/hung — Hive mirror below still runs.
    }
    try {
      if (Hive.isBoxOpen('meta')) {
        await Hive.box('meta')
            .put(storageKey, mode.storageValue)
            .timeout(_persistTimeout);
      }
    } catch (_) {
      // Hive mirror is best-effort only — never surfaces an error.
    }
  }
}

class AppRadii {
  static const double hero = 24;
  static const double card = 20;
  static const double row = 16;
  static const double pill = 999;
  static const double input = 14;
  static const double sheet = 28;
  // Saku additions.
  static const double navCapsule = 999; // glass capsule nav
  static const double fab = 999; // circular Scan FAB
  static const double icon = 28; // squircle-ish icon rounding
  static const double button = 14;
  static const double chip = 999;
  static const double pocketFlap = 10; // pocket-flap tab bottom radius
}

/// Layout spacing tokens (Worker 4 — motion/layout polish).
/// Screens use these instead of ad-hoc SizedBox heights so vertical
/// rhythm stays consistent: 20px between sections, 12px inside cards.
/// Layout tokens only — no colors live here.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;

  /// Gap between major sections (Home hero → list → Kantong).
  static const double section = 20;

  /// Standard outer padding for scrollable screens.
  static const EdgeInsets screen = EdgeInsets.fromLTRB(16, 12, 16, 16);

  /// Standard padding inside a card.
  static const EdgeInsets card = EdgeInsets.all(16);
}

class AppShadows {
  static const soft = [
    BoxShadow(
      color: Color(0x140B1220),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];
  static const hero = [
    BoxShadow(
      color: Color(0x407C3AED),
      blurRadius: 28,
      offset: Offset(0, 14),
    ),
    BoxShadow(
      color: Color(0x1A0B1220),
      blurRadius: 12,
      offset: Offset(0, 4),
    ),
  ];
  static const fab = [
    BoxShadow(
      color: Color(0x66E11D2E),
      blurRadius: 20,
      offset: Offset(0, 8),
    ),
  ];
  static const nav = [
    BoxShadow(
      color: Color(0x2B0B1220),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
  ];
  // Glass capsule nav: softer, wider, lifted.
  static const glassNav = [
    BoxShadow(
      color: Color(0x1A0B1220),
      blurRadius: 32,
      offset: Offset(0, 12),
    ),
    BoxShadow(
      color: Color(0x0D0B1220),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];
  static const cardHover = [
    BoxShadow(
      color: Color(0x1F0B1220),
      blurRadius: 24,
      offset: Offset(0, 10),
    ),
  ];
}

class AppMotion {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 420);
  static const spring = Cubic(0.34, 1.56, 0.64, 1.0); // overshoot pop
  static const easeOut = Curves.easeOutCubic;
  static const easeInOut = Curves.easeInOutCubic;
  // Saku / Apple-fluid additions: critically-damped springs, interruptible.
  static const springSoft = Cubic(0.22, 1.0, 0.36, 1.0);
  static const springSnappy = Cubic(0.2, 1.4, 0.36, 1.0);
  static const sheetCurve = Cubic(0.32, 0.72, 0.0, 1.0);
  static const heroCurve = Curves.easeOutQuart;
  static const sheetIn = Duration(milliseconds: 380);
  static const sheetOut = Duration(milliseconds: 300);
}

class AppType {
  static const heroAmount = TextStyle(
    fontSize: 38,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.05,
  );
  static const sectionTitle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
  );
  static const cardTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );
  static const body = TextStyle(fontSize: 14, height: 1.45);
  static const caption = TextStyle(fontSize: 12, height: 1.4);
  static const heroLabel = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
  );
  // Saku additions: ExtraBold (w800) numbers, nav + onboarding type.
  static const numberDisplay = TextStyle(
    fontSize: 40,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.8,
    height: 1.05,
  );
  static const numberLarge = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6,
    height: 1.1,
  );
  static const numberMedium = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    height: 1.15,
  );
  static const navLabel = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
  );
  static const onboardingTitle = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.15,
  );
  static const onboardingBody = TextStyle(
    fontSize: 15,
    height: 1.5,
  );
}

/// Translucent-blur constants. Use sparingly — sheets, nav, hero-adjacent
/// surfaces only. Always pair blur with a translucent fill so content
/// stays legible when blur is unavailable.
class AppGlass {
  static const double blurSigma = 18.0;
  static const double blurSigmaStrong = 28.0;
  static const double navBlurSigma = 22.0;
  static const double sheetBlurSigma = 16.0;
}

final appTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    surface: AppColors.paper,
  ),
  scaffoldBackgroundColor: AppColors.paper,
  fontFamily: 'PlusJakartaSans',
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.paper,
    foregroundColor: AppColors.ink,
    elevation: 0,
    titleTextStyle: TextStyle(
      color: AppColors.ink,
      fontSize: 19,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.2,
    ),
  ),
  cardTheme: const CardThemeData(
    color: AppColors.card,
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
      side: BorderSide(color: AppColors.borderSoft),
    ),
    shadowColor: Color(0x140B1220),
  ),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColors.violet, width: 1.5),
    ),
    filled: true,
    fillColor: Colors.white,
    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.ink,
      side: const BorderSide(color: AppColors.border),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: Colors.white,
    side: const BorderSide(color: AppColors.border),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Colors.transparent,
    elevation: 0,
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  ),
);

/// Saku theme alias — same ThemeData, brand-readable name.
final sakuTheme = appTheme;

/// Dark ThemeData (v2.3.0) — mirrors [appTheme] token-for-token with
/// the dark palette. Material widgets that read the theme (Scaffold,
/// AppBar, Card, inputs, buttons, chips, dialogs, snack bars) therefore
/// go dark automatically; custom widgets read `context.palette`.
final appDarkTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: AppColorsDark.primary,
    brightness: Brightness.dark,
    primary: AppColorsDark.primary,
    onPrimary: Colors.white,
    surface: AppColorsDark.paper,
    onSurface: AppColorsDark.ink,
    surfaceContainerHighest: AppColorsDark.card,
    onSurfaceVariant: AppColorsDark.muted,
    outline: AppColorsDark.border,
    secondary: AppColorsDark.tealText,
    error: AppColorsDark.overLimitText,
  ),
  scaffoldBackgroundColor: AppColorsDark.paper,
  fontFamily: 'PlusJakartaSans',
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColorsDark.paper,
    foregroundColor: AppColorsDark.ink,
    elevation: 0,
    titleTextStyle: TextStyle(
      color: AppColorsDark.ink,
      fontSize: 19,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.2,
    ),
  ),
  cardTheme: const CardThemeData(
    color: AppColorsDark.card,
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
      side: BorderSide(color: AppColorsDark.borderSoft),
    ),
    shadowColor: Color(0x00000000),
  ),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColorsDark.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColorsDark.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColorsDark.violet, width: 1.5),
    ),
    filled: true,
    fillColor: AppColorsDark.card,
    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    hintStyle: TextStyle(color: AppColorsDark.muted),
    labelStyle: TextStyle(color: AppColorsDark.muted),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: AppColorsDark.primary,
      foregroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColorsDark.ink,
      side: const BorderSide(color: AppColorsDark.border),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: AppColorsDark.card,
    side: const BorderSide(color: AppColorsDark.border),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Colors.transparent,
    elevation: 0,
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: AppColorsDark.cardElevated,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  ),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: AppColorsDark.cardElevated,
    contentTextStyle: TextStyle(color: AppColorsDark.ink),
  ),
  switchTheme: SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? AppColorsDark.tealText
          : AppColorsDark.muted,
    ),
    trackColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? AppColorsDark.tealText.withValues(alpha: 0.35)
          : AppColorsDark.border,
    ),
  ),
  checkboxTheme: CheckboxThemeData(
    fillColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? AppColorsDark.tealText
          : null,
    ),
    checkColor: const WidgetStatePropertyAll(AppColorsDark.paper),
  ),
);

/// Saku dark-theme alias — same ThemeData, brand-readable name.
final sakuDarkTheme = appDarkTheme;

/// Translucent-blur surface: BackdropFilter + translucent fill + rim.
/// Keep sparing (nav, sheets, hero-adjacent). Falls back gracefully to
/// the translucent fill alone where backdrop blur is unavailable.
class GlassBlur extends StatelessWidget {
  const GlassBlur({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppRadii.card,
    this.sigma = AppGlass.blurSigma,
    this.fill,
    this.borderColor,
    this.shadows = AppShadows.soft,
  });
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double sigma;
  /// Null = resolve from `context.palette` (theme-aware).
  final Color? fill;
  final Color? borderColor;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: fill ?? palette.blurSurface,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: borderColor ?? palette.blurBorder, width: 1),
            boxShadow: shadows,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Glass capsule nav shell: floating pill with blur, rim, and soft lift.
/// Children (nav items + Scan FAB) are supplied by the caller.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return GlassBlur(
      radius: AppRadii.navCapsule,
      sigma: AppGlass.navBlurSigma,
      fill: context.palette.navGlassBackground,
      borderColor: context.palette.navGlassBorder,
      shadows: AppShadows.glassNav,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: child,
    );
  }
}

/// Legacy avatar palette — kept for Avatar (category-colored initials).
/// Aligned with the category-meaning hues (text-safe on tint).
const avatarColors = [
  Color(0xFFC2410C),
  Color(0xFF1D5C8A),
  Color(0xFF166534),
  Color(0xFF475569),
  Color(0xFFBE185D),
  Color(0xFF0E7C7B),
  Color(0xFF1E40AF),
  Color(0xFF5B6B7F),
];

Color avatarColor(String name) {
  var h = 0;
  for (final c in name.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return avatarColors[h % avatarColors.length];
}

/// Merchant avatar: saturated category-tinted circle with initial.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.radius = 22});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '-' : name.trim()[0].toUpperCase();
    final c = context.palette.avatarColor(name);
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(
          color: c.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: c,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.85,
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final palette = context.palette;
    switch (status) {
      case 'Paid':
        bg = palette.teal.withValues(alpha: 0.14);
        fg = palette.tealDark;
        break;
      case 'Cancelled':
        bg = palette.muted.withValues(alpha: 0.14);
        fg = palette.muted;
        break;
      default:
        bg = palette.amber.withValues(alpha: 0.18);
        fg = palette.amberDark;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        status,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class CategoryPill extends StatelessWidget {
  const CategoryPill({super.key, required this.category, this.order = const []});
  final String category;
  final List<String> order;

  @override
  Widget build(BuildContext context) {
    final c = order.isEmpty
        ? context.palette.muted
        : context.palette.categoryColor(category, order);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        category,
        style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Glass card: translucent surface + rim highlight + soft shadow.
/// Use for bottom sheets, floating nav, and hero-adjacent cards.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = AppRadii.card,
    this.opacity = 0.72,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.palette.card.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: context.palette.glassBorder, width: 1),
        boxShadow: AppShadows.soft,
      ),
      child: child,
    );
  }
}

/// Standard content card: themed surface, soft border + soft shadow, 20px radius.
class LedgerCard extends StatelessWidget {
  const LedgerCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: context.palette.borderSoft),
        boxShadow: AppShadows.soft,
      ),
      child: child,
    );
  }
}

/// Animated count-up for the hero balance. Animates from the previous
/// value to the new one with an ease-out curve.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount({super.key, required this.text, required this.value});
  final String text;
  final double value;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: AppMotion.slow,
      curve: AppMotion.easeOut,
      builder: (context, v, _) {
        // The displayed string is computed by the caller (hidden-aware);
        // animate opacity/scale only, so hidden mode stays correct.
        return AnimatedOpacity(
          opacity: 1,
          duration: AppMotion.fast,
          child: Text(text, style: AppType.heroAmount.copyWith(color: Colors.white)),
        );
      },
    );
  }
}

/// Staggered fade + slide entrance for lists (Home recent, Ledger rows).
class StaggerIn extends StatelessWidget {
  const StaggerIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 280 + (index.clamp(0, 6) * 60)),
      curve: AppMotion.easeOut,
      builder: (context, t, _) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}

/// Empty state: CustomPainter illustration (no asset images) + CTA.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.subtitle, this.onAction, this.actionLabel});
  final String title;
  final String subtitle;
  final VoidCallback? onAction;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      child: Column(
        children: [
          SizedBox(
            height: 92,
            child: CustomPaint(
              painter: _EmptyPainter(
                violet: context.palette.violet,
                ink: context.palette.ink,
                primary: context.palette.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: AppType.cardTitle, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppType.caption.copyWith(color: context.palette.muted),
            textAlign: TextAlign.center,
          ),
          if (onAction != null && actionLabel != null) ...[
            const SizedBox(height: 14),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _EmptyPainter extends CustomPainter {
  const _EmptyPainter({
    required this.violet,
    required this.ink,
    required this.primary,
  });
  final Color violet;
  final Color ink;
  final Color primary;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    // Soft violet halo.
    final halo = Paint()
      ..color = violet.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 44, halo);
    // Ledger card outline.
    final card = Paint()
      ..color = ink.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 92, height: 60),
      const Radius.circular(12),
    );
    canvas.drawRRect(rect, card);
    // Scan brackets in red.
    final red = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(cx, cy), 12, red);
    canvas.drawLine(Offset(cx - 34, cy - 34), Offset(cx - 22, cy - 34), red);
    canvas.drawLine(Offset(cx - 34, cy - 34), Offset(cx - 34, cy - 22), red);
    canvas.drawLine(Offset(cx + 34, cy - 34), Offset(cx + 22, cy - 34), red);
    canvas.drawLine(Offset(cx + 34, cy - 34), Offset(cx + 34, cy - 22), red);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) =>
      oldDelegate is _EmptyPainter &&
      (oldDelegate.violet != violet ||
          oldDelegate.ink != ink ||
          oldDelegate.primary != primary);
}

/// Gradient progress bar: single-hue fill with rounded track.
class GradientBar extends StatelessWidget {
  const GradientBar({super.key, required this.value, required this.color, this.height = 10});
  final double value; // 0..1 clamped by caller
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: height,
        color: context.palette.border,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color.withValues(alpha: 0.65), color],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void showToast(BuildContext context, String message, {bool isError = false}) {
  final palette = context.palette;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message,
          style: TextStyle(
              color: isError ? Colors.white : palette.ink)),
      backgroundColor:
          isError ? palette.primary : palette.cardElevated,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      duration: const Duration(milliseconds: 2600),
    ),
  );
}

/// Kind, factual over-budget line. Never shaming.
String kindToneFooter() =>
    'Kamu yang memutuskan — aplikasi hanya menunjukkan hitungannya.';

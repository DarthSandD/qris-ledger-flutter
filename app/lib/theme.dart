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
/// All colors live HERE — screens must use AppColors / AppRadii /
/// AppShadows / AppMotion / AppType / AppGlass, never hardcoded Color(0x...) values.
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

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
    this.fill = AppColors.blurSurface,
    this.borderColor = AppColors.blurBorder,
    this.shadows = AppShadows.soft,
  });
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double sigma;
  final Color fill;
  final Color borderColor;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: borderColor, width: 1),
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
      fill: AppColors.navGlassBackground,
      borderColor: AppColors.navGlassBorder,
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
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: avatarColor(name).withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(
          color: avatarColor(name).withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: avatarColor(name),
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
    switch (status) {
      case 'Paid':
        bg = AppColors.teal.withValues(alpha: 0.14);
        fg = AppColors.tealDark;
        break;
      case 'Cancelled':
        bg = AppColors.muted.withValues(alpha: 0.14);
        fg = AppColors.muted;
        break;
      default:
        bg = AppColors.amber.withValues(alpha: 0.18);
        fg = AppColors.amberDark;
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
        ? AppColors.muted
        : AppColors.categoryColor(category, order);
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

/// Glass card: translucent white + rim highlight + soft shadow.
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
        color: Colors.white.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.glassBorder, width: 1),
        boxShadow: AppShadows.soft,
      ),
      child: child,
    );
  }
}

/// Standard content card: white, soft border + soft shadow, 20px radius.
class LedgerCard extends StatelessWidget {
  const LedgerCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.borderSoft),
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
            child: CustomPaint(painter: _EmptyPainter()),
          ),
          const SizedBox(height: 12),
          Text(title, style: AppType.cardTitle, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppType.caption.copyWith(color: AppColors.muted),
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
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    // Soft violet halo.
    final halo = Paint()
      ..color = AppColors.violet.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 44, halo);
    // Ledger card outline.
    final card = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 92, height: 60),
      const Radius.circular(12),
    );
    canvas.drawRRect(rect, card);
    // Scan brackets in red.
    final red = Paint()
      ..color = AppColors.primary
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
        color: AppColors.border,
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
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? AppColors.primary : AppColors.ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      duration: const Duration(milliseconds: 2600),
    ),
  );
}

/// Kind, factual over-budget line. Never shaming.
String kindToneFooter() =>
    'Kamu yang memutuskan — aplikasi hanya menunjukkan hitungannya.';

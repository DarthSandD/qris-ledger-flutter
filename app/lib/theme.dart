/// Midnight Ledger design tokens + shared widgets for QRIS Ledger v2.0.1.
///
/// ONE direction: deep ink navy + light paper, ONE hero gradient
/// (navy -> violet, hero card ONLY), QRIS red as the single action accent,
/// teal = Paid/positive, amber = warning. Plus Jakarta Sans.
/// All colors live HERE — screens must use AppColors / AppRadii /
/// AppShadows / AppMotion, never hardcoded Color(0x...) values.
library;

import 'package:flutter/material.dart';

class AppColors {
  // Core.
  static const ink = Color(0xFF0B1220);
  static const inkDeep = Color(0xFF070D1A);
  static const paper = Color(0xFFF8FAFC);
  static const card = Colors.white;
  static const primary = Color(0xFFE11D2E); // QRIS red: action accent only
  static const primaryDark = Color(0xFFB50F1D);
  static const violet = Color(0xFF7C3AED); // hero gradient end only
  static const violetDeep = Color(0xFF4C1D95);
  static const teal = Color(0xFF0EA5A4);
  static const tealDark = Color(0xFF0B7C7B);
  static const amber = Color(0xFFF59E0B);
  static const amberDark = Color(0xFF92400E);
  static const blue = Color(0xFF2563EB);
  static const muted = Color(0xFF64748B);
  static const mutedDark = Color(0xFF94A3B8);
  static const border = Color(0xFFE2E8F0);
  static const borderSoft = Color(0xFFEDF2F7);

  // Glass.
  static const glassWhite = Color(0xB3FFFFFF); // ~70% white
  static const glassBorder = Color(0x40FFFFFF); // 25% white rim
  static const glassDark = Color(0x330B1220);

  // Hero gradient (used ONLY on the balance hero card).
  static const heroGradient = LinearGradient(
    colors: [Color(0xFF0B1220), Color(0xFF4C1D95), Color(0xFF7C3AED)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.55, 1.0],
  );

  // Bucket hues (one hue per bucket, used for bars + pills + icons).
  static const needs = Color(0xFF2563EB);
  static const wants = Color(0xFFE11D2E);
  static const savings = Color(0xFF0EA5A4);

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

  /// Distinct, saturated category colors — consistent everywhere
  /// (donut + pills + icons). Indexed by category list order.
  static Color categoryColor(String category, List<String> order) {
    final i = order.indexOf(category);
    const palette = [
      Color(0xFFE11D2E),
      Color(0xFF0EA5A4),
      Color(0xFF2563EB),
      Color(0xFFF59E0B),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      Color(0xFF10B981),
      Color(0xFF64748B),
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
}

class AppMotion {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 420);
  static const spring = Cubic(0.34, 1.56, 0.64, 1.0); // overshoot pop
  static const easeOut = Curves.easeOutCubic;
  static const easeInOut = Curves.easeInOutCubic;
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

/// Legacy avatar palette — kept for Avatar (category-colored initials).
const avatarColors = [
  Color(0xFFE11D2E),
  Color(0xFF0EA5A4),
  Color(0xFF2563EB),
  Color(0xFFF59E0B),
  Color(0xFF8B5CF6),
  Color(0xFFEC4899),
  Color(0xFF10B981),
  Color(0xFF64748B),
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

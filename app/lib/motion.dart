/// Saku motion kit — Apple-fluid motion for the Saku redesign.
///
/// Principles:
/// * Critically-damped springs by default (no overshoot on state changes);
///   a slightly under-damped (~0.8) spring only for momentum gestures.
/// * Durations in the 200-400ms band. Nothing slower on a user action.
/// * Reduce Motion respected everywhere: [SakuMotion.enabled] returns
///   false when the OS / MediaQuery disables animations or turns on
///   accessible navigation, and every widget in this file then renders
///   its final state instantly (no animation, no delay).
/// * 60fps: only opacity + transform animations, no BackdropFilter / blur
///   in this kit, and each widget animates only its own subtree — never
///   a whole-tree rebuild.
///
/// Naming: the `Saku*` prefix is deliberate. `theme.dart` already defines
/// legacy `AnimatedAmount` / `StaggerIn` helpers; the `Saku*` versions
/// here are the ones new (redesigned) screens should use, so importing
/// both files never creates an ambiguous name.
library;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Spring constants for Saku motion.
///
/// Damping ratio ζ = damping / (2 * sqrt(mass * stiffness)).
/// With mass 1.0 and stiffness 400.0:
/// * critically damped: damping 40.0 → ζ = 40 / (2*20) = 1.0 (no overshoot).
/// * bounce: damping 32.0 → ζ = 32 / 40 = 0.8 (gentle overshoot).
class SakuSprings {
  SakuSprings._();

  /// No overshoot. Default for state changes: tab switches, sheet
  /// reveals, count-ups, list entrances.
  static const criticallyDamped = SpringDescription(
    mass: 1.0,
    stiffness: 400.0,
    damping: 40.0,
  );

  /// Gentle overshoot. Only for momentum gestures (flings, draggable
  /// sheet releases, FAB pops) — never for plain state changes.
  static const bounce = SpringDescription(
    mass: 1.0,
    stiffness: 400.0,
    damping: 32.0,
  );

  /// Build a [SpringSimulation] from [from] to [to] with an optional
  /// release [velocity]. Pass to `AnimationController.animateWith`.
  static SpringSimulation simulation({
    required double from,
    required double to,
    double velocity = 0,
    bool bounce = false,
  }) {
    return SpringSimulation(
      bounce ? SakuSprings.bounce : SakuSprings.criticallyDamped,
      from,
      to,
      velocity,
    );
  }
}

/// Saku durations. All user-action animations live in the 200-400ms band.
class SakuDurations {
  SakuDurations._();

  /// Fast feedback: toggles, small fades.
  static const fast = Duration(milliseconds: 200);

  /// Default: count-ups, list entrances, tab transitions.
  static const medium = Duration(milliseconds: 300);

  /// Sheets and larger layout shifts.
  static const sheet = Duration(milliseconds: 350);

  /// Slowest allowed: hero / large-area transitions only.
  static const slow = Duration(milliseconds: 400);
}

/// Reduce Motion gate + duration resolution.
class SakuMotion {
  SakuMotion._();

  /// False when the platform asks for reduced motion:
  /// [MediaQueryData.disableAnimations] or
  /// [MediaQueryData.accessibleNavigation] is set. Every Saku widget
  /// checks this and renders its final state instantly when false.
  static bool enabled(BuildContext context) {
    final mq = MediaQuery.of(context);
    return !mq.disableAnimations && !mq.accessibleNavigation;
  }

  /// Returns [duration] when motion is enabled, [Duration.zero] otherwise.
  static Duration resolve(BuildContext context, Duration duration) =>
      enabled(context) ? duration : Duration.zero;
}

/// Animates an IDR number from its previous value to [value].
///
/// * Formats as `Rp 1.500.000` (`.` thousands separator, no decimals).
/// * Pass a custom [formatter] for other presentations. Home passes
///   `formatIdr` with an empty [prefix] so negative remainders render
///   exactly as `-Rp 1.000`, matching [AppState.displayAmt].
/// * With Reduce Motion, jumps straight to the final value.
/// * Only this widget's subtree rebuilds during the animation.
/// * Hidden amounts are the CALLER's job: render static placeholder
///   text instead of this widget when amounts are hidden.
class SakuAnimatedCountUp extends StatefulWidget {
  const SakuAnimatedCountUp({
    super.key,
    required this.value,
    this.duration = SakuDurations.medium,
    this.style,
    this.prefix = 'Rp ',
    this.formatter,
  });

  /// Target amount in whole IDR.
  final int value;
  final Duration duration;
  final TextStyle? style;
  final String prefix;

  /// Formats the animated integer. Defaults to `.` thousands grouping.
  final String Function(int value)? formatter;

  @override
  State<SakuAnimatedCountUp> createState() => _SakuAnimatedCountUpState();
}

class _SakuAnimatedCountUpState extends State<SakuAnimatedCountUp> {
  late int _from = 0;

  @override
  void didUpdateWidget(covariant SakuAnimatedCountUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Next animation starts where the previous target was, so repeated
    // updates glide instead of restarting from zero.
    if (oldWidget.value != widget.value) _from = oldWidget.value;
  }

  static String _formatIdr(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
      buf.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buf';
  }

  @override
  Widget build(BuildContext context) {
    final format = widget.formatter ?? _formatIdr;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _from.toDouble(), end: widget.value.toDouble()),
      duration: SakuMotion.resolve(context, widget.duration),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        '${widget.prefix}${format(v.round())}',
        style: widget.style,
      ),
    );
  }
}

/// Staggered fade + rise entrance for list rows.
///
/// [index] sets the entrance delay: `index * stagger` (capped at 6
/// items so long lists don't keep late rows waiting). With Reduce
/// Motion the child renders immediately with no delay and no animation.
/// Opacity + translate only — no blur, no whole-list rebuild.
class SakuStaggerIn extends StatefulWidget {
  const SakuStaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.stagger = const Duration(milliseconds: 60),
    this.duration = SakuDurations.fast,
    this.maxStaggerIndex = 6,
  });

  final int index;
  final Widget child;

  /// Delay added per row.
  final Duration stagger;
  final Duration duration;

  /// Stagger caps here so row 50 doesn't wait 3 seconds.
  final int maxStaggerIndex;

  @override
  State<SakuStaggerIn> createState() => _SakuStaggerInState();
}

class _SakuStaggerInState extends State<SakuStaggerIn> {
  bool _in = false;
  bool _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Scheduled once, here (not initState) because Reduce Motion is
    // read from MediaQuery, which is not available in initState.
    // With Reduce Motion the child renders immediately, no timer.
    if (_scheduled) return;
    _scheduled = true;
    if (!SakuMotion.enabled(context)) {
      _in = true;
      return;
    }
    final delay = widget.stagger * widget.index.clamp(0, widget.maxStaggerIndex);
    if (delay == Duration.zero) {
      _in = true;
    } else {
      Future.delayed(delay, () {
        if (mounted) setState(() => _in = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!SakuMotion.enabled(context)) return widget.child;
    return AnimatedOpacity(
      opacity: _in ? 1 : 0,
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: _in ? Offset.zero : const Offset(0, 0.15),
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Drag handle pill shown at the top of every Saku sheet.
class SakuSheetHandle extends StatelessWidget {
  const SakuSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Tarik untuk menutup',
      child: Container(
        width: 40,
        height: 5,
        decoration: BoxDecoration(
          color: context.palette.border,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Sheet container: white, rounded top corners ([AppRadii.sheet]),
/// drag handle, safe-area padding. Used by [SakuSheet.show].
class SakuSheetContainer extends StatelessWidget {
  const SakuSheetContainer({super.key, required this.child, this.showHandle = true});

  final Widget child;
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              if (showHandle) const SakuSheetHandle(),
              Flexible(
                child: SingleChildScrollView(child: child),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Saku bottom sheets.
///
/// Behaviour: the sheet slides UP to reveal and drags DOWN to dismiss —
/// dismiss direction mirrors reveal direction. Sheets are interruptible:
/// a drag mid-animation takes over (the framework hands velocity to the
/// drag), and [showScrollable] hands fling velocity to the inner scroll
/// view via [DraggableScrollableSheet].
class SakuSheet {
  SakuSheet._();

  /// Plain sheet for fixed content (confirm dialogs, forms, menus).
  /// `isScrollControlled` so the sheet can grow to full height when the
  /// keyboard opens; drag handle included; drag-to-dismiss on.
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool isDismissible = true,
    bool showHandle = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (ctx) => SakuSheetContainer(
        showHandle: showHandle,
        child: builder(ctx),
      ),
    );
  }

  /// Scrollable sheet with velocity handoff: a fling on the sheet
  /// continues into the inner scroll view, and scrolling back to the
  /// top + pulling down dismisses. [builder] receives the scroll
  /// controller that must drive the scrollable content.
  static Future<T?> showScrollable<T>(
    BuildContext context, {
    required Widget Function(BuildContext context, ScrollController scrollController) builder,
    double initialChildSize = 0.6,
    double minChildSize = 0.3,
    double maxChildSize = 0.92,
    bool isDismissible = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: initialChildSize,
        minChildSize: minChildSize,
        maxChildSize: maxChildSize,
        expand: false,
        snap: true,
        snapSizes: const [0.5, 0.92],
        builder: (scrollCtx, scrollController) => Container(
          decoration: BoxDecoration(
            color: context.palette.card,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadii.sheet),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(scrollCtx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  const SakuSheetHandle(),
                  // Caller content owns scrolling and MUST drive its
                  // scrollable with scrollController — that is what makes
                  // fling velocity hand off between sheet and content.
                  Expanded(child: builder(scrollCtx, scrollController)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle pocket-flap detail — the recurring Saku motif.
///
/// A small rounded-bottom tab with a row of stitch dots, like the flap
/// on a pocket. Rendered in a translucent tint of the surface it sits
/// on (white on the hero, ink on paper cards) so it reads as texture,
/// not decoration. Static, no animation, no blur — a cheap shape.
class SakuPocketFlap extends StatelessWidget {
  const SakuPocketFlap({
    super.key,
    required this.color,
    required this.stitchColor,
    this.width = 72,
  });

  /// Translucent tint of the surface underneath.
  final Color color;

  /// Stitch dots — a stronger tint of the same surface.
  final Color stitchColor;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppRadii.pocketFlap),
        ),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List<Widget>.generate(
          5,
          (_) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Container(
              width: 2,
              height: 2,
              decoration: BoxDecoration(
                color: stitchColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pocket-shaped card: a standard white card ([LedgerCard] surface,
/// border, shadow) with a [SakuPocketFlap] pinned at its top centre —
/// the pocket opening. Used for the Kantongmu card on Home.
/// Same layout cost as [LedgerCard]; no animation, no blur.
class SakuPocketCard extends StatelessWidget {
  const SakuPocketCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: context.palette.borderSoft),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: SakuPocketFlap(
              color: context.palette.ink.withValues(alpha: 0.08),
              stitchColor: context.palette.ink.withValues(alpha: 0.25),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

/// Scan-bracket corners for the Scan screen: four rounded corner
/// brackets (QRIS red) framing the camera preview. Static — no pulse,
/// no animation — so the camera feed stays at 60fps.
class SakuScanFrame extends StatelessWidget {
  const SakuScanFrame({
    super.key,
    this.size = 260,
    this.color,
    this.child,
  });

  final double size;

  /// Null = resolve from `context.palette` (theme-aware).
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SakuScanCornerPainter(
            color: color ?? context.palette.primary),
        child: child,
      ),
    );
  }
}

class _SakuScanCornerPainter extends CustomPainter {
  const _SakuScanCornerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const len = 36.0;
    final corners = [
      [const Offset(0, len), const Offset(0, 0), const Offset(len, 0)],
      [
        Offset(size.width - len, 0),
        Offset(size.width, 0),
        Offset(size.width, len),
      ],
      [
        Offset(size.width, size.height - len),
        Offset(size.width, size.height),
        Offset(size.width, size.height - len),
      ],
      [
        Offset(len, size.height),
        Offset(0, size.height),
        Offset(0, size.height - len),
      ],
    ];
    for (final c in corners) {
      final path = Path()
        ..moveTo(c[0].dx, c[0].dy)
        ..lineTo(c[1].dx, c[1].dy)
        ..lineTo(c[2].dx, c[2].dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) =>
      oldDelegate is _SakuScanCornerPainter && oldDelegate.color != color;
}
/// * [scanSuccess] — medium: a QRIS scan parsed and recorded.
/// * [limitReached] — heavy: a budget / kantong limit was just crossed.
/// * [unlock] — light: a Strict Mode / Mode Tegas awareness unlock completed.
/// * [tap] — selection click for toggles, chips, and the Scan CTA.
class SakuHaptics {
  SakuHaptics._();

  static void scanSuccess() {
    HapticFeedback.mediumImpact();
  }

  static void limitReached() {
    HapticFeedback.heavyImpact();
  }

  static void unlock() {
    HapticFeedback.lightImpact();
  }

  static void tap() {
    HapticFeedback.selectionClick();
  }
}

/// Home (Saku): ONE question — "Berapa sisa gajiku bulan ini, dan
/// apakah masih sesuai jalur?"
///
/// Hero: sisa gaji bulan ini + pace (Sesuai jalur / Hati-hati) → ONE
/// primary action (Scan QRIS, red) → "Hari ini" (max 3) → "Kantongmu"
/// (Kebutuhan / Keinginan / Tabungan, one-line meaning each + progress).
/// Empty states TEACH. Presentation only — all numbers come from the
/// existing AppState / bucketStatuses / displayAmt sources.
/// All user-facing strings are Bahasa Indonesia. Kind, never-shaming tone.
library;

import 'package:flutter/material.dart';

import '../motion.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';
import 'onboarding_screen.dart';
import 'pending_confirm_sheet.dart';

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

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onGoTab});
  final void Function(int tab) onGoTab;

  bool _reduceMotion(BuildContext context) =>
      MediaQuery.of(context).accessibleNavigation ||
      MediaQuery.of(context).disableAnimations;

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final now = DateTime.now();
        final statuses = state.bucketStatuses(now);
        final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
        final salaryTotal = state.salary.salary;
        final hasSalary = salaryTotal > 0;
        final monthSpent = state.monthPaidTotal;
        final remaining = salaryTotal - monthSpent;
        final overBuckets =
            statuses.where((s) => s.status == 'over').toList();
        // Pace: spent % vs elapsed % of the month.
        final spentPct =
            hasSalary ? monthSpent / salaryTotal * 100 : 0.0;
        final pace = paceInfo(now.day, daysInMonth, spentPct);
        final onTrack =
            hasSalary && overBuckets.isEmpty && !pace.ahead;
        final todayTxs = state.transactions.where((t) {
          if (t.status == 'Cancelled') return false;
          final d = DateTime.fromMillisecondsSinceEpoch(t.ts);
          return d.year == now.year &&
              d.month == now.month &&
              d.day == now.day;
        }).take(3).toList();
        final reduceMotion = _reduceMotion(context);

        return SingleChildScrollView(
          padding: AppSpacing.screen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ---- No salary → setup card → onboarding salary step. ----
              if (!hasSalary) ...[
                LedgerCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Atur gajimu dulu',
                          style: AppType.cardTitle),
                      const SizedBox(height: 4),
                      Text(
                        'Isi gaji dan pembagian kantongmu, biar Saku '
                        'bisa tunjukkan sisa bulan ini.',
                        style: AppType.caption
                            .copyWith(color: context.palette.muted),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => OnboardingScreen(
                                salaryOnly: true,
                                onDone: () =>
                                    Navigator.of(context).pop(),
                              ),
                            ),
                          );
                        },
                        child: const Text('Atur gaji'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              // ---- Hero: sisa gaji + pace. The ONE gradient. ----
              Container(
                decoration: BoxDecoration(
                  gradient: context.palette.heroGradient,
                  borderRadius: BorderRadius.circular(AppRadii.hero),
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08)),
                  boxShadow: AppShadows.hero,
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -30,
                      top: -40,
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Sisa gaji bulan ini'.toUpperCase(),
                                  style: AppType.heroLabel.copyWith(
                                    color:
                                        Colors.white.withValues(alpha: 0.70),
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: state.toggleHideAmounts,
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    state.amountsHidden
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded,
                                    color: Colors.white,
                                    size: 19,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Hero number: animated count-up (Saku kit).
                          // Reduce Motion → static text; hidden amounts →
                          // static placeholder (never animate the real value).
                          if (reduceMotion || state.amountsHidden)
                            Text(
                              state.displayAmt(remaining),
                              style: AppType.heroAmount
                                  .copyWith(color: Colors.white),
                            )
                          else
                            SakuAnimatedCountUp(
                              value: remaining.round(),
                              prefix: '',
                              formatter: (v) => formatIdr(v),
                              style: AppType.heroAmount
                                  .copyWith(color: Colors.white),
                            ),
                          const SizedBox(height: 10),
                          if (hasSalary) ...[
                            // Pace pill: Sesuai jalur / Hati-hati.
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: onTrack
                                    ? context.palette.teal.withValues(alpha: 0.28)
                                    : context.palette.amber.withValues(alpha: 0.30),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    onTrack
                                        ? Icons.check_circle_rounded
                                        : Icons.warning_amber_rounded,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      onTrack
                                          ? 'Sesuai jalur'
                                          : 'Hati-hati',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Terpakai ${state.displayAmt(monthSpent)} '
                              'dari ${state.displayAmt(salaryTotal)} · '
                              'Hari ke ${now.day} dari $daysInMonth',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 16),
                          ] else ...[
                            Text(
                              'Atur gajimu untuk melihat sisa bulan ini.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          // ONE primary action: Scan QRIS (red).
                          Hero(
                            tag: 'scan-cta',
                            child: Material(
                              color: Colors.transparent,
                              child: GestureDetector(
                                onTap: () {
                                  SakuHaptics.tap();
                                  onGoTab(2);
                                },
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 16),
                                  decoration: BoxDecoration(
                                    color: context.palette.primary,
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: AppShadows.fab,
                                  ),
                                  child: const Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.qr_code_scanner_rounded,
                                          color: Colors.white, size: 22),
                                      SizedBox(width: 10),
                                      Flexible(
                                        child: Text(
                                          'Scan QRIS',
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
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
                  ],
                ),
              ),
              // ---- Pending chip: a record waits for "Sudah bayar?".
              if (state.pendingWaiting.isNotEmpty) ...[
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => showPendingConfirmSheet(
                      context, state.pendingWaiting.first),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: context.palette.amber.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color:
                            context.palette.amber.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.hourglass_top_rounded,
                            size: 16, color: context.palette.amberDark),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${state.pendingWaiting.length} catatan '
                            'menunggu konfirmasi - ketuk untuk jawab',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.palette.amberDark,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.section),
              // ---- Hari ini (max 3). Empty states TEACH. ----
              Row(
                children: [
                  const Expanded(
                    child: Text('Hari ini', style: AppType.sectionTitle),
                  ),
                  Flexible(
                    child: GestureDetector(
                      onTap: () => onGoTab(1),
                      child: Text(
                        'Lihat semua →',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.palette.primaryDark,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (state.transactions.isEmpty)
                // Empty state TEACHES only — no second Scan CTA here.
                // The hero's Scan QRIS button is the ONE primary action.
                const EmptyState(
                  title: 'Belum ada pengeluaran',
                  subtitle: 'Scan QRIS pertamamu, nanti langsung '
                      'tercatat di sini.',
                )
              else if (todayTxs.isEmpty)
                Text(
                  'Belum ada pengeluaran hari ini.',
                  style: AppType.caption
                      .copyWith(color: context.palette.muted),
                )
              else
                for (int i = 0; i < todayTxs.length; i++)
                  SakuStaggerIn(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: LedgerCard(
                        child: Row(
                          children: [
                            Avatar(name: todayTxs[i].merchant),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    todayTxs[i].merchant,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      CategoryPill(
                                        category: todayTxs[i].category,
                                        order: cats,
                                      ),
                                      StatusPill(status: todayTxs[i].status),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: Text(
                                state.displayAmt(todayTxs[i].amount),
                                textAlign: TextAlign.end,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: AppSpacing.section),
              // ---- Kantongmu. ----
              const Text('Kantongmu', style: AppType.sectionTitle),
              const SizedBox(height: 4),
              Text(
                kindToneFooter(),
                style: AppType.caption.copyWith(color: context.palette.muted),
              ),
              const SizedBox(height: 10),
              // Pocket card: the Kantongmu rows sit inside a pocket
              // with a flap at the top — the Saku motif, recurring.
              SakuPocketCard(
                child: Column(
                  children: [
                    for (int i = 0; i < statuses.length; i++) ...[
                      if (i > 0)
                        Divider(
                            height: 1, color: context.palette.borderSoft),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SakuStaggerIn(
                          index: i,
                          child: _BucketRow(
                            status: statuses[i],
                            display: state.displayAmt,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Bucket row: label + meaning + % + bar + spent/limit line.
class _BucketRow extends StatelessWidget {
  const _BucketRow({required this.status, required this.display});
  final BucketStatus status;
  final String Function(num) display;

  @override
  Widget build(BuildContext context) {
    final label = _bucketLabels[status.bucket] ?? status.bucket;
    final meaning = _bucketMeanings[status.bucket] ?? '';
    final over = status.status == 'over';
    final warning = status.status == 'warning';
    final color = over
        ? context.palette.primary
        : warning
            ? context.palette.amber
            : context.palette.bucketColor(status.bucket);
    // Text variant: the fill `color` would fail text contrast in dark
    // mode (e.g. plain red on ink), so the `%` label uses this.
    final textColor = over
        ? context.palette.primaryDark
        : warning
            ? context.palette.amberDark
            : context.palette.bucketTextColor(status.bucket);
    final pct = status.pct.isInfinite ? 999.0 : status.pct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration:
                  BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  Text(
                    meaning,
                    style: AppType.caption
                        .copyWith(color: context.palette.muted),
                  ),
                ],
              ),
            ),
            Text(
              '${pct.round()}%',
              style: TextStyle(
                  fontWeight: FontWeight.w800, color: textColor, fontSize: 16),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GradientBar(value: pct / 100, color: color),
        const SizedBox(height: 8),
        Text(
          status.bucket == 'Savings'
              ? 'Target disisihkan: ${display(status.limit)}'
              : over
                  ? 'Terpakai ${display(status.spent)} dari '
                      '${display(status.limit)} · '
                      'lewat ${display(status.over)}'
                  : 'Terpakai ${display(status.spent)} dari '
                      '${display(status.limit)} · '
                      'sisa ${display(status.remaining)}',
          style: TextStyle(color: context.palette.muted, fontSize: 12),
        ),
      ],
    );
  }
}

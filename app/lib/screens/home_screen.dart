/// Home: Midnight Ledger hero + big Scan CTA + ranked over/warning +
/// recent-5. Hero gradient is the ONE gradient in the app.
library;

import 'package:flutter/material.dart';

import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onGoTab});
  final void Function(int tab) onGoTab;

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final now = DateTime.now();
        final statuses = state.bucketStatuses(now);
        final ranked = rankOverBuckets(statuses);
        final recent = state.transactions.take(5).toList();
        final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
        final salary = state.salary;
        final salaryTotal = salary.salary;
        final used = statuses
            .where((s) => s.bucket != 'Savings')
            .fold(0, (a, s) => a + s.spent);
        final salaryPct = salaryTotal > 0 ? (used / salaryTotal).clamp(0.0, 1.0) : 0.0;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ---- Midnight hero: the ONE gradient. ----
              Container(
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(AppRadii.hero),
                  boxShadow: AppShadows.hero,
                ),
                child: Stack(
                  children: [
                    // Decorative glass orbs (pure decoration, no data).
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
                    Positioned(
                      right: 40,
                      bottom: -50,
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.07),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Keluar bulan ini'.toUpperCase(),
                                style: AppType.heroLabel.copyWith(
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                              const Spacer(),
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
                          AnimatedAmount(
                            text: state.displayAmt(state.monthPaidTotal),
                            value: state.monthPaidTotal.toDouble(),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Hari ini: ${state.displayAmt(state.todayPaidTotal)}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Salary progress (glass track).
                          if (salaryTotal > 0) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      height: 8,
                                      color: Colors.white.withValues(alpha: 0.22),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FractionallySizedBox(
                                          widthFactor: salaryPct,
                                          child: Container(color: Colors.white),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${(salaryPct * 100).round()}% gaji',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                          // Big Scan CTA — the single red action.
                          GestureDetector(
                            onTap: () => onGoTab(2),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: AppShadows.fab,
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.qr_code_scanner_rounded,
                                      color: Colors.white, size: 22),
                                  SizedBox(width: 10),
                                  Text(
                                    'Scan QRIS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Quick actions — glass pills.
              Row(
                children: [
                  _QuickAction(
                    icon: Icons.receipt_long_rounded,
                    label: 'Ledger',
                    onTap: () => onGoTab(1),
                  ),
                  const SizedBox(width: 10),
                  _QuickAction(
                    icon: Icons.pie_chart_rounded,
                    label: 'Insights',
                    onTap: () => onGoTab(3),
                  ),
                  const SizedBox(width: 10),
                  _QuickAction(
                    icon: Icons.account_balance_wallet_rounded,
                    label: 'Gaji',
                    onTap: () => onGoTab(4),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Ranked over/warning card.
              if (ranked.isNotEmpty) ...[
                const Text('Batas bulan ini', style: AppType.sectionTitle),
                const SizedBox(height: 4),
                Text(
                  kindToneFooter(),
                  style: AppType.caption.copyWith(color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                LedgerCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (int i = 0; i < ranked.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, color: AppColors.borderSoft),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: _BucketRow(
                            status: ranked[i],
                            pace: paceInfo(now.day, daysInMonth, ranked[i].pct),
                            hide: state.amountsHidden,
                            display: state.displayAmt,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
              ],
              Row(
                children: [
                  const Text('Terbaru', style: AppType.sectionTitle),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => onGoTab(1),
                    child: const Text(
                      'Lihat semua →',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (recent.isEmpty)
                EmptyState(
                  title: 'Belum ada transaksi',
                  subtitle: 'Pindai QRIS pertamamu dan mulai melacak.',
                  onAction: () => onGoTab(2),
                  actionLabel: 'Scan QRIS',
                ),
              for (int i = 0; i < recent.length; i++)
                StaggerIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: LedgerCard(
                      child: Row(
                        children: [
                          Avatar(name: recent[i].merchant),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  recent[i].merchant,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    CategoryPill(
                                      category: recent[i].category,
                                      order: cats,
                                    ),
                                    const SizedBox(width: 6),
                                    StatusPill(status: recent[i].status),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                state.displayAmt(recent[i].amount),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Icon(Icons.chevron_right_rounded,
                                  color: AppColors.muted, size: 18),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderSoft),
            boxShadow: AppShadows.soft,
          ),
          child: Column(
            children: [
              Icon(icon, color: AppColors.ink, size: 22),
              const SizedBox(height: 5),
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BucketRow extends StatelessWidget {
  const _BucketRow({
    required this.status,
    required this.pace,
    required this.hide,
    required this.display,
  });
  final BucketStatus status;
  final PaceInfo pace;
  final bool hide;
  final String Function(num) display;

  @override
  Widget build(BuildContext context) {
    final over = status.status == 'over';
    final color = over ? AppColors.primary : AppColors.amber;
    final pct = status.pct.isInfinite ? 999.0 : status.pct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${status.bucket} — ${over ? 'lewat' : 'mendekati'} batas',
                style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14),
              ),
            ),
            Text(
              '${pct.round()}%',
              style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GradientBar(value: pct / 100, color: color),
        const SizedBox(height: 8),
        Text(
          'Terpakai ${display(status.spent)} dari ${display(status.limit)}'
          '${over ? ' · lewat ${display(status.over)}' : ''}',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        Text(
          'Hari ${pace.dayOfMonth} dari ${pace.daysInMonth} '
          '(${pace.elapsedPctRounded}% bulan berjalan) · '
          '${pace.ahead ? 'di depan jadwal' : 'masih dalam jadwal'}',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        if (status.top3.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Terbesar: ${status.top3.map((t) => '${t['merchant']} (${display(t['amount'])})').join(', ')}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

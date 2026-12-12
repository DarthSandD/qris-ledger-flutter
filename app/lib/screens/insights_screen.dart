/// Ringkasan: pola pengeluaran dalam satu pandangan.
/// Donut per kategori + batang 7 hari + total per dompet/bank.
/// Layar baca-saja: tidak ada aksi utama.
library;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../capture.dart';
import '../coach.dart';
import '../qris_parser.dart';
import '../store.dart';
import '../theme.dart';

Widget _motion(BuildContext context, int index, Widget child) {
  if (MediaQuery.of(context).disableAnimations) return child;
  return StaggerIn(index: index, child: child);
}

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return CoachTrigger(
      feature: CoachFeature.ringkasan,
      child: AnimatedBuilder(
        animation: state,
        builder: (context, _) {
        final paid =
            state.transactions.where((t) => t.status == 'Paid').toList();
        final total = paid.fold(0, (a, t) => a + t.amount);

        final byCat = <String, int>{};
        for (final c in cats) {
          byCat[c] = 0;
        }
        for (final t in paid) {
          byCat[t.category] = (byCat[t.category] ?? 0) + t.amount;
        }
        final catEntries =
            byCat.entries.where((e) => e.value > 0).toList()
              ..sort((a, b) => b.value.compareTo(a.value));

        final now = DateTime.now();
        final last7 = List.generate(7, (i) {
          final d = DateTime(now.year, now.month, now.day)
              .subtract(Duration(days: 6 - i));
          final sum = paid.where((t) {
            final td = DateTime.fromMillisecondsSinceEpoch(t.ts);
            return td.year == d.year &&
                td.month == d.month &&
                td.day == d.day;
          }).fold(0, (a, t) => a + t.amount);
          return {'day': d, 'sum': sum};
        });

        final byWallet = <String, int>{};
        for (final t in paid) {
          byWallet[t.wallet] = (byWallet[t.wallet] ?? 0) + t.amount;
        }
        final walletEntries = byWallet.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        Color catColor(String c) => context.palette.categoryColor(c, cats);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Ringkasan', style: AppType.sectionTitle),
                        SizedBox(height: 2),
                        Text(
                          'Pengeluaranmu diringkas di sini: per kategori, 7 hari terakhir, dan per dompet.',
                          style: TextStyle(color: context.palette.muted),
                        ),
                      ],
                    ),
                  ),
                  const CoachHelpButton(feature: CoachFeature.ringkasan),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Total lunas: ${state.displayAmt(total)} '
                'dari ${paid.length} transaksi.',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                kindToneFooter(),
                style:
                    TextStyle(color: context.palette.muted, fontSize: 12),
              ),
              if (weeklyPatternNote(state.transactions) != null) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.insights_rounded,
                            color: context.palette.tealDark),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Pola minggu ini',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                weeklyPatternNote(state.transactions)!,
                                style: TextStyle(
                                    color: context.palette.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text('Per kategori',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (catEntries.isEmpty)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Belum ada transaksi lunas bulan ini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.palette.muted),
                    ),
                  ),
                )
              else
                _motion(
                  context,
                  0,
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 210,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                PieChart(
                                  PieChartData(
                                    centerSpaceRadius: 62,
                                    sectionsSpace: 3,
                                    sections: [
                                      for (final e in catEntries)
                                        PieChartSectionData(
                                          value: e.value.toDouble(),
                                          title:
                                              '${(e.value / (total == 0 ? 1 : total) * 100).round()}%',
                                          color: catColor(e.key),
                                          radius: 34,
                                          titleStyle: TextStyle(
                                            color: context.palette.chartLabel,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Total',
                                      style: TextStyle(
                                        color: context.palette.muted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      state.displayAmt(total),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 18,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (var i = 0; i < catEntries.length; i++)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: catColor(catEntries[i].key),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child: Text(catEntries[i].key)),
                                  Text(state.displayAmt(catEntries[i].value),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              const Text('7 hari terakhir',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              _motion(
                context,
                1,
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      height: 180,
                      child: BarChart(
                        BarChartData(
                          barGroups: [
                            for (var i = 0; i < last7.length; i++)
                              BarChartGroupData(
                                x: i,
                                barRods: [
                                  BarChartRodData(
                                    toY: (last7[i]['sum'] as int).toDouble(),
                                    color: context.palette.violet,
                                    width: 20,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                          titlesData: FlTitlesData(
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (v, _) {
                                  final d = last7[v.toInt()]['day']
                                      as DateTime;
                                  return Text('${d.day}/${d.month}',
                                      style: const TextStyle(fontSize: 10));
                                },
                              ),
                            ),
                            leftTitles: const AxisTitles(
                                sideTitles:
                                    SideTitles(showTitles: false)),
                            topTitles: const AxisTitles(
                                sideTitles:
                                    SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(
                                sideTitles:
                                    SideTitles(showTitles: false)),
                          ),
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Per dompet / bank',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (walletEntries.isEmpty)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Belum ada transaksi lunas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.palette.muted),
                    ),
                  ),
                )
              else
                _motion(
                  context,
                  2,
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          for (final e in walletEntries)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(child: Text(e.key)),
                                  Text(state.displayAmt(e.value),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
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
    ),
    );
  }
}

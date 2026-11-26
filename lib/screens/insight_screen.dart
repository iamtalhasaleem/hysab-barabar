import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/balance_card.dart';
import '../ui/privacy.dart';
import '../ui/kit.dart';
import '../util/format.dart';
import 'category_transactions_screen.dart';
import 'widgets.dart';

enum Interval { monthly, quarterly, half, yearly, all }

const _intervalLabels = {
  Interval.monthly: 'Month',
  Interval.quarterly: 'Quarter',
  Interval.half: 'Half year',
  Interval.yearly: 'Year',
  Interval.all: 'All time',
};

int _months(Interval i) => switch (i) {
      Interval.monthly => 1,
      Interval.quarterly => 3,
      Interval.half => 6,
      Interval.yearly => 12,
      Interval.all => 0,
    };

/// Insights: pick an interval, then a period from the strip (or jump
/// to a date with the calendar) just like the Money page.
class InsightScreen extends ConsumerStatefulWidget {
  const InsightScreen({super.key, required this.onMenu});
  final VoidCallback onMenu;

  @override
  ConsumerState<InsightScreen> createState() => _InsightScreenState();
}

class _InsightScreenState extends ConsumerState<InsightScreen> {
  Interval _interval = Interval.monthly;
  DateTime? _selected; // start of the selected period; null = current
  int _kind = 1;

  /// Start of the period containing [d], aligned to the financial year.
  DateTime _startOf(DateTime d, AppSettings s) {
    final len = _months(_interval);
    final fy = s.fyStart(d);
    final since = (d.year - fy.year) * 12 + (d.month - fy.month);
    return DateTime(fy.year, fy.month + (since ~/ len) * len);
  }

  DateTime _endOf(DateTime start) => DateTime(start.year, start.month + _months(_interval));

  String _label(DateTime start) {
    final end = DateTime(_endOf(start).year, _endOf(start).month - 1);
    switch (_interval) {
      case Interval.monthly:
        return DateFormat('MMM yyyy').format(start).toUpperCase();
      case Interval.all:
        return 'ALL TIME';
      default:
        final sameYear = start.year == end.year;
        final a = DateFormat(sameYear ? 'MMM' : 'MMM yy').format(start);
        final b = DateFormat(sameYear ? 'MMM yyyy' : 'MMM yy').format(end);
        return '$a - $b'.toUpperCase();
    }
  }

  Future<void> _pickDate(DateTime? first, AppSettings s) async {
    final today = DateTime.now();
    final last = DateTime(today.year, today.month, today.day);
    final firstDate = first ?? last;
    final cur = _selected ?? _startOf(today, s);
    var initial = cur.isAfter(last) ? last : cur;
    if (initial.isBefore(firstDate)) initial = firstDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate, // cannot go before the first transaction
      lastDate: last,
      helpText: 'Jump to a date',
    );
    if (picked != null && _interval != Interval.all) {
      setState(() => _selected = _startOf(picked, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final first = ref.watch(firstTransactionDateProvider);
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final cats = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final now = DateTime.now();

    late final DateTime start;
    late final DateTime end;
    final periods = <DateTime>[];
    if (_interval == Interval.all) {
      start = first ?? DateTime(now.year, now.month);
      end = DateTime(now.year, now.month + 1);
    } else {
      final current = _startOf(now, settings);
      final firstPeriod = first == null ? current : _startOf(first, settings);
      for (var p = firstPeriod; !p.isAfter(current); p = _endOf(p)) {
        periods.add(p);
        if (periods.length > 400) break;
      }
      start = _selected != null && periods.contains(_selected) ? _selected! : current;
      end = _endOf(start);
    }

    final inPeriod = txs.where((t) => !t.date.isBefore(start) && t.date.isBefore(end)).toList();
    final income = inPeriod.where((t) => t.kind == 0).fold<int>(0, (s, t) => s + t.amount);
    final expense = inPeriod.where((t) => t.kind == 1).fold<int>(0, (s, t) => s + t.amount);
    final entries = buildBreakdown(inPeriod, cats, _kind);
    final periodLabel = _label(start);

    // Trend bars: monthly up to a year, then wider buckets so labels never crowd.
    final spanMonths = (end.year - start.year) * 12 + (end.month - start.month);
    final step = spanMonths <= 12 ? 1 : (spanMonths <= 36 ? 3 : (spanMonths <= 72 ? 6 : 12));
    final buckets = <DateTime>[];
    for (var m = DateTime(start.year, start.month); m.isBefore(end); m = DateTime(m.year, m.month + step)) {
      buckets.add(m);
    }
    int sumFor(DateTime m, int kind) {
      final next = DateTime(m.year, m.month + step);
      return inPeriod.where((t) => t.kind == kind && !t.date.isBefore(m) && t.date.isBefore(next)).fold<int>(0, (s, t) => s + t.amount);
    }

    String bucketLabel(DateTime m) {
      if (step == 1) return DateFormat('MMM').format(m);
      if (step == 12) return DateFormat('yyyy').format(m);
      return DateFormat('MMM yy').format(m);
    }

    final labelEvery = (buckets.length / 6).ceil().clamp(1, 12);
    final rodWidth = buckets.length <= 6 ? 14.0 : (buckets.length <= 12 ? 9.0 : 6.0);

    final stripExtent = _interval == Interval.monthly ? 104.0 : 178.0;
    final selIndex = periods.indexOf(start);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        GradientHeader(
          bottomPadding: 14,
          child: Column(
            children: [
              HeaderBar(
                title: 'Insights',
                leading: HeaderIcon(icon: Icons.menu_rounded, onTap: widget.onMenu),
                actions: [HeaderIcon(icon: Icons.calendar_month_rounded, tooltip: 'Jump to date', onTap: () => _pickDate(first, settings))],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    for (final e in _intervalLabels.entries)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                            _interval = e.key;
                            _selected = null;
                          }),
                          child: AnimatedContainer(
                            duration: 220.ms,
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                            decoration: BoxDecoration(
                              color: _interval == e.key ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  e.value,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    color: _interval == e.key ? AppColors.tealDeep : Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_interval != Interval.all) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 44,
                  child: CenteredStrip(
                    selectedIndex: selIndex < 0 ? 0 : selIndex,
                    itemExtent: stripExtent,
                    itemCount: periods.length,
                    itemBuilder: (context, i) {
                      final p = periods[i];
                      final sel = p == start;
                      return GestureDetector(
                        onTap: () => setState(() => _selected = p),
                        child: AnimatedContainer(
                          duration: 220.ms,
                          margin: const EdgeInsets.only(right: 8, top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: sel ? Colors.white : Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withValues(alpha: sel ? 0 : 0.45)),
                          ),
                          child: Center(
                            child: Text(_label(p),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: sel ? AppColors.tealDeep : Colors.white)),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Sheen(light: true, child: IncomeExpenseCard(income: income, expense: expense, periodLabel: periodLabel)).animate().fadeIn(duration: 300.ms).slideY(begin: 0.05),
              if (buckets.length > 1) ...[
                const SectionTitle('Trend'),
                SoftCard(
                  child: SizedBox(
                    height: 190,
                    child: BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          leftTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          topTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 26,
                              getTitlesWidget: (v, _) {
                                final i = v.toInt();
                                if (i < 0 || i >= buckets.length) return const SizedBox();
                                if (i % labelEvery != 0) return const SizedBox();
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(bucketLabel(buckets[i]), maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 10)),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: [
                          for (var i = 0; i < buckets.length; i++)
                            BarChartGroupData(x: i, barsSpace: 3, barRods: [
                              BarChartRodData(toY: sumFor(buckets[i], 0) / 100, color: AppColors.income, width: rodWidth, borderRadius: BorderRadius.circular(4)),
                              BarChartRodData(toY: sumFor(buckets[i], 1) / 100, color: AppColors.expense, width: rodWidth, borderRadius: BorderRadius.circular(4)),
                            ]),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              KindToggle(kind: _kind, onChanged: (v) => setState(() => _kind = v)),
              const SizedBox(height: 14),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(_kind == 1 ? 'Expenses breakdown' : 'Income breakdown', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: (_kind == 1 ? AppColors.expense : AppColors.income).withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                          child: Text(formatMoney(_kind == 1 ? expense : income), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Tap a category to see its transactions', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 10),
                    BreakdownView(
                      entries: entries,
                      kind: _kind,
                      showChart: false,
                      onTap: (e) => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => CategoryTransactionsScreen(
                          categoryId: e.categoryId,
                          name: e.label,
                          kind: _kind,
                          start: start,
                          end: end,
                          periodLabel: periodLabel,
                        ),
                      )),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}


/// Income vs expense for the selected period, in the same gradient card style as
/// the rest of the app: the net as the headline, glass tiles for income and
/// expense, and a bar showing how much of the income went out.
class IncomeExpenseCard extends ConsumerWidget {
  const IncomeExpenseCard({super.key, required this.income, required this.expense, required this.periodLabel});
  final int income;
  final int expense;
  final String periodLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(settingsProvider.select((s) => s.hideBalances));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? const [Color(0xFF1F5E5B), Color(0xFF34457F)] : const [Color(0xFF2E9A93), Color(0xFF5870C8)];
    final net = income - expense;
    final saved = net >= 0;
    final empty = income == 0 && expense == 0;
    final spentShare = income > 0 ? (expense / income).clamp(0.0, 1.0) : (expense > 0 ? 1.0 : 0.0);
    final pctText = income > 0 ? '${(spentShare * 100).round()}%' : (expense > 0 ? '100%' : '0%');
    final keptText = income > 0 ? '${((1 - spentShare) * 100).round()}%' : '0%';

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 14))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            Positioned(top: -60, right: -50, child: _blob(200, 0.10)),
            Positioned(bottom: -80, left: -60, child: _blob(220, 0.07)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 44), // balances the eye so the title stays centred
                      Expanded(
                        child: Column(
                          children: [
                            const Text('Income vs Expense', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 14)),
                            Text(periodLabel, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ],
                        ),
                      ),
                      GlassRoundButton(
                        tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                        icon: hidden ? Icons.lock_rounded : Icons.lock_open_rounded,
                        onTap: () => togglePrivacy(context, ref),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(empty ? 'No activity yet' : (saved ? 'You saved' : 'You overspent by'),
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                  if (!empty)
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(formatMoney(net.abs(), withCode: false),
                                style: TextStyle(color: saved ? const Color(0xFFB8F5D6) : const Color(0xFFFFCDD0), fontSize: 38, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                            if (!Money.hidden) ...[
                              const SizedBox(width: 6),
                              Text(Money.code, style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _GlassFlow(label: 'Income', icon: Icons.south_west_rounded, tint: const Color(0xFFB8F5D6), amount: income)),
                      const SizedBox(width: 10),
                      Expanded(child: _GlassFlow(label: 'Expense', icon: Icons.north_east_rounded, tint: const Color(0xFFFFCDD0), amount: expense)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      height: 14,
                      child: Stack(
                        children: [
                          Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: 0.22))),
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: spentShare),
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOutCubic,
                            builder: (context, v, _) => FractionallySizedBox(
                              widthFactor: v,
                              alignment: Alignment.centerLeft,
                              child: const DecoratedBox(
                                decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFFB3B8), Color(0xFFFF8A93)])),
                                child: SizedBox.expand(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text('Spent $pctText', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      const Spacer(),
                      Text('Kept $keptText', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(double s, double a) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: a)));
}

class _GlassFlow extends StatelessWidget {
  const _GlassFlow({required this.label, required this.icon, required this.tint, required this.amount});
  final String label;
  final IconData icon;
  final Color tint;
  final int amount;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: tint),
                const SizedBox(width: 4),
                Text(label, style: TextStyle(color: tint, fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, child: Text(formatMoney(amount, withCode: false), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18))),
          ],
        ),
      );
}

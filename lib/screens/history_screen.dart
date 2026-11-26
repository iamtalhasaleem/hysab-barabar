import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../data/settings.dart';
import '../ui/balance_card.dart' show GlassRoundButton;
import '../ui/kit.dart';
import '../ui/privacy.dart';
import '../ui/tour.dart';
import '../ui/picker.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'widgets.dart';

/// Every transaction ever, with filters. Results are grouped by month, and each
/// month lists its days as collapsible rows.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  int? _kind; // null = all, 3 = people
  int? _accountId;
  int? _categoryId;
  DateTimeRange? _range;
  String _query = '';
  final Set<DateTime> _expanded = {}; // open days
  final Set<DateTime> _openMonths = {};
  final Set<int> _openYears = {};
  bool _seeded = false;

  Future<void> _pickRange() async {
    final first = ref.read(firstTransactionDateProvider);
    final today = DateTime.now();
    final last = DateTime(today.year, today.month, today.day);
    final r = await showDateRangePicker(
      context: context,
      firstDate: first ?? last, // not before the first transaction
      lastDate: last,
      initialDateRange: _range,
    );
    if (r != null) {
      setState(() {
        _range = r;
      });
    }
  }

  bool _matches(Transaction t, Map<int?, String> catName) {
    if (_kind != null && (_kind == 3 ? t.kind < 3 || t.kind > 4 : t.kind != _kind)) return false;
    if (_accountId != null && t.accountId != _accountId && t.toAccountId != _accountId) return false;
    if (_categoryId != null && t.categoryId != _categoryId) return false;
    if (_range != null) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(_range!.start) || d.isAfter(_range!.end)) return false;
    }
    if (_query.isNotEmpty &&
        !(t.note.toLowerCase().contains(_query) ||
            (catName[t.categoryId] ?? '').contains(_query) ||
            t.tags.toLowerCase().contains(_query) ||
            (t.amount / 100).toString().contains(_query))) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final accounts = ref.watch(allAccountsProvider).value ?? const <Account>[];
    final cats = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final catName = {for (final c in cats) c.id: c.name.toLowerCase()};

    final filtered = txs.where((t) => _matches(t, catName)).toList();
    var income = 0;
    var expense = 0;
    for (final t in filtered) {
      if (t.kind == 0 || t.kind == 4) income += t.amount;
      if (t.kind == 1 || t.kind == 3) expense += t.amount;
    }

    // Group year > month > day (list is already newest first).
    final months = <DateTime, List<Transaction>>{};
    for (final t in filtered) {
      months.putIfAbsent(DateTime(t.date.year, t.date.month), () => []).add(t);
    }
    final monthKeys = months.keys.toList();
    final years = <int, List<DateTime>>{};
    for (final m in monthKeys) {
      years.putIfAbsent(m.year, () => []).add(m);
    }
    if (!_seeded && monthKeys.isNotEmpty) {
      _seeded = true;
      _openYears.add(monthKeys.first.year);
      _openMonths.add(monthKeys.first);
    }
    final searching = _query.isNotEmpty;
    final allDays = <DateTime>[for (final m in monthKeys) ...CollapsibleDayGroups.daysOf(months[m]!)];
    final allOpen = years.keys.every(_openYears.contains) && monthKeys.every(_openMonths.contains) && allDays.every(_expanded.contains);

    final dayGroups = <DateTime, List<List<Transaction>>>{};
    for (final m in monthKeys) {
      final byDay = <DateTime, List<Transaction>>{};
      for (final t in months[m]!) {
        byDay.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
      }
      dayGroups[m] = byDay.values.toList();
    }
    final openDays = searching ? allDays.toSet() : _expanded;
    final rows = <Widget Function()>[];
    if (filtered.isNotEmpty) {
      for (final y in years.keys) {
        final yOpen = searching || _openYears.contains(y);
        final yCount = years[y]!.fold<int>(0, (a, m) => a + months[m]!.length);
        rows.add(() => YearHeader(year: y, count: yCount, open: yOpen, onTap: () => setState(() => _openYears.contains(y) ? _openYears.remove(y) : _openYears.add(y))));
        if (!yOpen) continue;
        for (final m in years[y]!) {
          final mOpen = searching || _openMonths.contains(m);
          rows.add(() => nestedGuide(context, 1, MonthHeader(month: m, txs: months[m]!, open: mOpen, onTap: () => setState(() => _openMonths.contains(m) ? _openMonths.remove(m) : _openMonths.add(m)))));
          if (!mOpen) continue;
          for (final dayTxs in dayGroups[m]!) {
            rows.add(() => nestedGuide(
                  context,
                  2,
                  CollapsibleDayGroups(
                    txs: dayTxs,
                    expanded: openDays,
                    onToggle: (d) => setState(() {
                      if (!_expanded.remove(d)) _expanded.add(d);
                    }),
                  ),
                ));
          }
        }
      }
    }

    return PageScaffold(
      title: 'History',
      actions: [HeaderIcon(icon: Icons.date_range_rounded, tooltip: 'Date range', onTap: _pickRange)],
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          onChanged: (v) => setState(() {
            _query = v.trim().toLowerCase();
          }),
          decoration: InputDecoration(
            hintText: 'Search notes, categories, tags, amounts',
            prefixIcon: const Icon(Icons.search_rounded),
            fillColor: Colors.white.withValues(alpha: 0.94),
            isDense: true,
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
          KeyedSubtree(
            key: TourTargets.historyFilters,
            child: Row(
            children: [
              for (final (i, f) in const [
                (null, 'All', Icons.apps_rounded, AppColors.teal),
                (1, 'Expense', Icons.north_east_rounded, AppColors.expense),
                (0, 'Income', Icons.south_west_rounded, AppColors.income),
                (2, 'Transfer', Icons.swap_horiz_rounded, AppColors.transfer),
                (3, 'Loans', Icons.handshake_rounded, AppColors.people),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: _KindPill(label: f.$2, icon: f.$3, color: f.$4, selected: _kind == f.$1, onTap: () => setState(() => _kind = f.$1))),
              ],
            ],
          )),
          const SizedBox(height: 12),
          PickerField(
                  label: 'Account',
                  value: accounts.where((a) => a.id == _accountId).map((a) => a.name).firstOrNull ?? 'All',
                  icon: Icons.account_balance_wallet_rounded,
                  onTap: () async {
                    final r = await showChoiceSheet<int?>(
                      context,
                      title: 'Filter by account',
                      selected: _accountId,
                      options: [
                        const ChoiceOption(value: null, label: 'All accounts', leading: VisualAvatar(name: 'All', fallbackIcon: Icons.layers_rounded, colorValue: 0xFF8CC7B5, size: 38)),
                        for (final a in accounts) ChoiceOption(value: a.id, label: a.name, subtitle: a.archived ? 'Deactivated' : null, leading: AccountAvatar(account: a, size: 38)),
                      ],
                    );
                    if (r != null) {
                      setState(() {
                        _accountId = r.value;
                      });
                    }
                  },
                ),
          const SizedBox(height: 10),
          PickerField(
                  label: 'Category',
                  value: cats.where((c) => c.id == _categoryId).map((c) => c.name).firstOrNull ?? 'All',
                  icon: Icons.category_rounded,
                  onTap: () async {
                    final r = await showChoiceSheet<int?>(
                      context,
                      title: 'Filter by category',
                      selected: _categoryId,
                      options: [
                        const ChoiceOption(value: null, label: 'All categories', leading: VisualAvatar(name: 'All', fallbackIcon: Icons.layers_rounded, colorValue: 0xFFB9AEE0, size: 38)),
                        for (final c in cats) ChoiceOption(value: c.id, label: c.name, subtitle: c.kind == 0 ? 'Income' : 'Expense', leading: CategoryAvatar(category: c, size: 38)),
                      ],
                    );
                    if (r != null) {
                      setState(() {
                        _categoryId = r.value;
                      });
                    }
                  },
                ),
          const SizedBox(height: 14),
          Sheen(light: true, child: _SummaryCard(count: filtered.length, income: income, expense: expense, range: _range, onClearRange: () => setState(() => _range = null)))
              .animate()
              .fadeIn(duration: 300.ms)
              .slideY(begin: 0.06),
          const SizedBox(height: 4),
          if (filtered.isEmpty)
            const SizedBox(height: 300, child: EmptyState(icon: Icons.search_off_rounded, title: 'Nothing found', message: 'Try changing the filters.'))
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 18, 0, 4),
              child: Row(
                children: [
                  Expanded(child: Text('Results', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                  if (!searching)
                    TextButton.icon(
                      onPressed: () => setState(() {
                        if (allOpen) {
                          _openYears.clear();
                          _openMonths.clear();
                          _expanded.clear();
                        } else {
                          _openYears.addAll(years.keys);
                          _openMonths.addAll(monthKeys);
                          _expanded.addAll(allDays);
                        }
                      }),
                      icon: Icon(allOpen ? Icons.unfold_less_rounded : Icons.unfold_more_rounded, size: 18),
                      label: Text(allOpen ? 'Hide all' : 'View all'),
                    ),
                ],
              ),
            ),
          ],
        ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            sliver: SliverList.builder(itemCount: rows.length, itemBuilder: (context, i) => rows[i]()),
          ),
        ],
      ),
    );
  }
}

/// Gradient summary: how many transactions match, money in/out, and the net.
class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({required this.count, required this.income, required this.expense, required this.range, required this.onClearRange});
  final int count;
  final int income;
  final int expense;
  final DateTimeRange? range;
  final VoidCallback onClearRange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(settingsProvider.select((s) => s.hideBalances));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? const [Color(0xFF1F5E5B), Color(0xFF34457F)] : const [Color(0xFF2E9A93), Color(0xFF5870C8)];
    final net = income - expense;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.32), blurRadius: 24, offset: const Offset(0, 12))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(top: -50, right: -40, child: _blob(160, 0.10)),
            Positioned(bottom: -60, left: -40, child: _blob(170, 0.07)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                        child: const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$count ${count == 1 ? 'transaction' : 'transactions'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                            Text(
                              range == null ? 'All time' : '${DateFormat('d MMM yyyy').format(range!.start)} - ${DateFormat('d MMM yyyy').format(range!.end)}',
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (range != null)
                        IconButton(onPressed: onClearRange, tooltip: 'Clear dates', icon: const Icon(Icons.close_rounded, color: Colors.white)),
                      KeyedSubtree(
                        key: TourTargets.historyLock,
                        child: GlassRoundButton(
                          tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                          icon: hidden ? Icons.lock_rounded : Icons.lock_open_rounded,
                          onTap: () => togglePrivacy(context, ref),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _GlassStat(icon: Icons.south_west_rounded, label: 'In', value: formatMoney(income, withCode: false), tint: const Color(0xFFA8F0CB))),
                      const SizedBox(width: 10),
                      Expanded(child: _GlassStat(icon: Icons.north_east_rounded, label: 'Out', value: formatMoney(expense, withCode: false), tint: const Color(0xFFFFC6C6))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        Text(net >= 0 ? 'Net saved' : 'Net overspent', style: const TextStyle(color: Colors.white70)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text('${formatMoney(net.abs(), withCode: false)} ${Money.shownCode}'.trim(),
                                style: TextStyle(color: Money.hidden ? Colors.white : (net >= 0 ? const Color(0xFFA8F0CB) : const Color(0xFFFFC6C6)), fontWeight: FontWeight.w800, fontSize: 16)),
                          ),
                        ),
                      ],
                    ),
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

class _GlassStat extends StatelessWidget {
  const _GlassStat({required this.icon, required this.label, required this.value, required this.tint});
  final IconData icon;
  final String label;
  final String value;
  final Color tint;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
            const SizedBox(height: 3),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18))),
          ],
        ),
      );
}

class _KindPill extends StatelessWidget {
  const _KindPill({required this.label, required this.icon, required this.color, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: 220.ms,
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? color : color.withValues(alpha: 0.3)),
          boxShadow: selected ? [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))] : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: selected ? Colors.white : color),
            const SizedBox(height: 3),
            FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: selected ? Colors.white : scheme.onSurface))),
          ],
        ),
      ),
    );
  }
}

/// Draws a guide line for each level so months sit visibly inside their year and days inside their month.
Widget nestedGuide(BuildContext context, int depth, Widget child) {
  final line = Theme.of(context).colorScheme.primary.withValues(alpha: 0.35);
  var w = child;
  for (var i = 0; i < depth; i++) {
    w = Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: line, width: 2))),
      child: w,
    );
  }
  return w;
}

class YearHeader extends StatelessWidget {
  const YearHeader({required this.year, required this.count, required this.open, required this.onTap});
  final int year;
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 10),
      child: Material(
        color: scheme.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(Icons.event_rounded, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(child: Text('$year', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                Text('$count', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(width: 6),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MonthHeader extends StatelessWidget {
  const MonthHeader({required this.month, required this.txs, required this.open, required this.onTap});
  final DateTime month;
  final List<Transaction> txs;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    var moneyIn = 0;
    var moneyOut = 0;
    for (final t in txs) {
      if (t.kind == 0 || t.kind == 4) moneyIn += t.amount;
      if (t.kind == 1 || t.kind == 3) moneyOut += t.amount;
    }
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(colors: [AppColors.teal.withValues(alpha: 0.22), AppColors.periwinkle.withValues(alpha: 0.18)]),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.calendar_month_rounded, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(DateFormat('MMMM').format(month).toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4, fontSize: 13.5))),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: '+${formatMoney(moneyIn, withCode: false)}', style: TextStyle(color: Money.hidden ? null : AppColors.income, fontWeight: FontWeight.w700)),
                        const TextSpan(text: '   '),
                        TextSpan(text: '-${formatMoney(moneyOut, withCode: false)}', style: TextStyle(color: Money.hidden ? null : AppColors.expense, fontWeight: FontWeight.w700)),
                      ])),
                    ),
                  ),
                  Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

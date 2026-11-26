import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../ui/balance_card.dart';
import '../ui/kit.dart';
import 'accounts_screen.dart';
import 'history_screen.dart';
import 'widgets.dart';

/// Month-by-month view: accounts, shortcuts and the month's transactions.
class MoneyScreen extends ConsumerStatefulWidget {
  const MoneyScreen({super.key, required this.onMenu});
  final VoidCallback onMenu;

  @override
  ConsumerState<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends ConsumerState<MoneyScreen> {
  final _scroll = ScrollController();
  final _dayKeys = <DateTime, GlobalKey>{};
  DateTime? _highlight;
  final Set<DateTime> _expanded = {};
  DateTime? _expandedMonth;
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final first = ref.read(firstTransactionDateProvider);
    final today = DateTime.now();
    final lastDate = DateTime(today.year, today.month, today.day);
    final month = ref.read(selectedMonthProvider);
    var initial = DateTime(month.year, month.month, month.year == today.year && month.month == today.month ? today.day : 1);
    final firstDate = first ?? lastDate;
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate, // cannot go back before the first transaction
      lastDate: lastDate,
      helpText: 'Jump to a date',
    );
    if (picked == null) return;
    ref.read(selectedMonthProvider.notifier).set(picked);
    setState(() => _highlight = DateTime(picked.year, picked.month, picked.day));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      // Scroll to the picked day, or the nearest day that has transactions.
      final keys = _dayKeys.entries.where((e) => e.key.year == picked.year && e.key.month == picked.month).toList()
        ..sort((a, b) => (a.key.difference(picked).inDays.abs()).compareTo(b.key.difference(picked).inDays.abs()));
      final target = keys.firstOrNull?.key;
      if (target != null) setState(() => _expanded.add(target));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final ctx = keys.firstOrNull?.value.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic, alignment: 0.1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(selectedMonthProvider);
    final first = ref.watch(firstTransactionDateProvider);
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final categories = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];

    final now = DateTime.now();
    final startMonth = first == null ? DateTime(now.year, now.month) : DateTime(first.year, first.month);
    final months = <DateTime>[];
    for (var m = startMonth; !m.isAfter(DateTime(now.year, now.month + 1)); m = DateTime(m.year, m.month + 1)) {
      months.add(m);
    }
    if (_expandedMonth != month) {
      _expandedMonth = month;
      _expanded.clear();
      _highlight = null;
    }
    final catName = {for (final c in categories) c.id: c.name.toLowerCase()};
    final partyName = {for (final p in parties) p.id: p.name.toLowerCase()};

    var monthTx = txs.where((t) => t.date.year == month.year && t.date.month == month.month).toList();
    if (_query.isNotEmpty) {
      monthTx = txs.where((t) {
        return t.note.toLowerCase().contains(_query) ||
            (catName[t.categoryId] ?? '').contains(_query) ||
            (partyName[t.partyId] ?? '').contains(_query) ||
            t.tags.toLowerCase().contains(_query) ||
            (t.place ?? '').toLowerCase().contains(_query) ||
            (t.amount / 100).toString().contains(_query);
      }).toList();
    }
    // Income / expense / balances are for the SELECTED month, not today.
    final inMonth = txs.where((t) => t.date.year == month.year && t.date.month == month.month);
    final income = inMonth.where((t) => t.kind == 0).fold<int>(0, (s, t) => s + t.amount);
    final expense = inMonth.where((t) => t.kind == 1).fold<int>(0, (s, t) => s + t.amount);
    final periodBalances = computeBalances(accounts, txs, before: DateTime(month.year, month.month + 1));
    final periodTotal = accounts.fold<int>(0, (s, a) => s + (periodBalances[a.id] ?? 0));
    final isCurrentMonth = month.year == now.year && month.month == now.month;

    final years = <int>[for (final m in months) m.year].toSet().toList();
    final yearIndex = years.indexOf(month.year);

    return ListView(
      controller: _scroll,
      padding: EdgeInsets.zero,
      children: [
        GradientHeader(
          bottomPadding: 14,
          child: Column(
            children: [
              HeaderBar(
                title: 'Money',
                leading: HeaderIcon(icon: Icons.menu_rounded, onTap: widget.onMenu),
                actions: [
                  HeaderIcon(icon: _searching ? Icons.search_off_rounded : Icons.search_rounded, tooltip: 'Search', onTap: () => setState(() {
                        _searching = !_searching;
                        if (!_searching) _query = '';
                      })),
                  HeaderIcon(icon: Icons.history_rounded, tooltip: 'History', onTap: () => _open(const HistoryScreen())),
                  HeaderIcon(icon: Icons.calendar_month_rounded, tooltip: 'Jump to date', onTap: _pickDate),
                ],
              ),
              if (_searching)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextField(
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: 'Search all transactions…',
                      prefixIcon: const Icon(Icons.search_rounded),
                      fillColor: Colors.white.withValues(alpha: 0.92),
                      isDense: true,
                    ),
                  ),
                )
              else ...[
                SizedBox(
                  height: 40,
                  child: CenteredStrip(
                    selectedIndex: yearIndex < 0 ? 0 : yearIndex,
                    itemExtent: 84,
                    itemCount: years.length,
                    itemBuilder: (context, i) {
                      final y = years[i];
                      final sel = y == month.year;
                      return GestureDetector(
                        onTap: () {
                          // The year applies first; then you pick a month inside it.
                          ref.read(selectedMonthProvider.notifier).set(DateTime(y, month.month));
                          setState(() => _highlight = null);
                        },
                        child: AnimatedContainer(
                          duration: 200.ms,
                          margin: const EdgeInsets.only(right: 8, top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: sel ? Colors.white : Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Center(child: Text('$y', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: sel ? const Color(0xFF3F8A86) : Colors.white))),
                        ),
                      );
                    },
                  ),
                ),
                SizedBox(
                  height: 46,
                  child: CenteredStrip(
                    selectedIndex: month.month - 1,
                    itemExtent: 118,
                    itemCount: 12,
                    itemBuilder: (context, i) {
                      final m = DateTime(month.year, i + 1);
                      final sel = i + 1 == month.month;
                      return GestureDetector(
                        onTap: () {
                          ref.read(selectedMonthProvider.notifier).set(m);
                          setState(() => _highlight = null);
                        },
                        child: AnimatedContainer(
                          duration: 200.ms,
                          margin: const EdgeInsets.only(right: 8, top: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: sel ? Colors.white : Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Center(
                            child: Text(
                              DateFormat('MMMM').format(m),
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: sel ? const Color(0xFF3F8A86) : Colors.white),
                            ),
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
              Sheen(light: true, child: BalanceCard(
                layoutKey: 'money',
                title: isCurrentMonth ? 'What you have' : 'Balance at end of period',
                subtitle: DateFormat('MMMM yyyy').format(month),
                total: periodTotal,
                accounts: accounts,
                balances: periodBalances,
                income: income,
                expense: expense,
                onTapAccount: (a) => editAccount(context, ref, a),
              )),
              Builder(builder: (context) {
                final days = CollapsibleDayGroups.daysOf(monthTx);
                final searching = _query.isNotEmpty;
                final allOpen = searching || (days.isNotEmpty && days.every(_expanded.contains));
                return SectionTitle(
                  searching ? 'Search results' : 'Transactions for ${DateFormat('MMM yyyy').format(month).toUpperCase()}',
                  action: days.isEmpty || searching ? null : (allOpen ? 'Hide all' : 'View all'),
                  onAction: () => setState(() {
                    if (allOpen) {
                      _expanded.clear();
                    } else {
                      _expanded.addAll(days);
                    }
                  }),
                );
              }),
              if (monthTx.isEmpty)
                const SizedBox(height: 280, child: EmptyState(icon: Icons.receipt_long_rounded, title: 'No transactions', message: 'Nothing recorded for this period.'))
              else
                CollapsibleDayGroups(
                  txs: monthTx,
                  expanded: _query.isNotEmpty ? CollapsibleDayGroups.daysOf(monthTx).toSet() : _expanded,
                  onToggle: (d) => setState(() {
                    _highlight = null;
                    if (!_expanded.remove(d)) _expanded.add(d);
                  }),
                  dayKeys: _dayKeys,
                  highlight: _highlight,
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

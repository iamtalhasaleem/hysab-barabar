import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'transaction_detail_screen.dart';
import 'transaction_form.dart';

Color txColor(int kind) => switch (kind) {
      0 => AppColors.income,
      1 => AppColors.expense,
      2 => AppColors.transfer,
      3 => AppColors.expense,
      _ => AppColors.income,
    };

/// Edit / Delete options for a transaction (used by swipe and long-press).
Future<void> showTransactionActions(BuildContext context, WidgetRef ref, Transaction tx, {required String title, required String amount}) {
  final color = txColor(tx.kind);
  return showAppSheet<void>(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 6, height: 40, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(DateFormat('EEE, d MMM yyyy').format(tx.date), style: Theme.of(ctx).textTheme.bodySmall),
                ],
              ),
            ),
            Text(amount, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Money.hidden ? null : color)),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _ActionButton(
                icon: Icons.edit_rounded,
                label: 'Edit',
                color: AppColors.teal,
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionFormScreen(existing: tx)));
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ActionButton(
                icon: Icons.copy_rounded,
                label: 'Repeat',
                color: AppColors.periwinkle,
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionFormScreen(existing: tx, asCopy: true)));
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ActionButton(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                color: AppColors.expense,
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!context.mounted) return;
                  if (await confirm(context, 'Delete transaction?', 'This cannot be undone.', action: 'Delete')) {
                    final db = ref.read(dbProvider);
                    await (db.delete(db.transactions)..where((t) => t.id.equals(tx.id))).go();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                          content: const Text('Transaction deleted'),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 6),
                          action: SnackBarAction(label: 'Undo', onPressed: () => db.into(db.transactions).insert(tx.toCompanion(false))),
                        ));
                    }
                  }
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Column(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(height: 6),
                Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
}

/// One row in a transaction list. Swipe either way for Edit / Delete.
class TransactionTile extends ConsumerWidget {
  const TransactionTile({super.key, required this.tx, this.showDate = false});
  final Transaction tx;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final accounts = ref.watch(allAccountsProvider).value ?? const <Account>[];
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    String accountName(int? id) => accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? 'Account';
    final cat = categories.where((c) => c.id == tx.categoryId).firstOrNull;
    final party = parties.where((p) => p.id == tx.partyId).firstOrNull;

    final isTransfer = tx.kind == 2;
    final isPeople = tx.kind >= 3;
    final title = isTransfer
        ? 'Transfer'
        : isPeople
            ? (party?.name ?? 'Person')
            : (cat?.name ?? 'Uncategorized');
    final subtitle = isTransfer
        ? '${accountName(tx.accountId)} → ${accountName(tx.toAccountId)}'
        : isPeople
            ? '${tx.kind == 3 ? 'Lent' : 'Received'} · ${accountName(tx.accountId)}'
            : accountName(tx.accountId);
    final note = tx.note.replaceAll('\n', ' ').trim();
    final color = txColor(tx.kind);
    final amount = switch (tx.kind) {
      0 || 4 => formatMoney(tx.amount, sign: true),
      1 || 3 => formatMoney(-tx.amount),
      _ => formatMoney(tx.amount),
    };

    Widget avatar;
    if (isTransfer) {
      avatar = const VisualAvatar(name: 'Transfer', fallbackIcon: Icons.swap_horiz_rounded, colorValue: 0xFF9DB4E8, size: 46);
    } else if (isPeople) {
      avatar = VisualAvatar(name: title, fallbackIcon: Icons.people_alt_rounded, colorValue: 0xFFC7B5E6, seed: tx.partyId ?? 0, size: 46);
    } else {
      avatar = CategoryAvatar(category: cat, size: 46);
    }

    Widget swipeBg(Alignment a, IconData icon, String label, Color c) => Container(
          alignment: a,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(26)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [Icon(icon, color: c), Text(label, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600))],
          ),
        );

    return Dismissible(
      key: ValueKey('tx-${tx.id}'),
      direction: DismissDirection.horizontal,
      background: swipeBg(Alignment.centerLeft, Icons.tune_rounded, 'Options', AppColors.teal),
      secondaryBackground: swipeBg(Alignment.centerRight, Icons.tune_rounded, 'Options', AppColors.expense),
      confirmDismiss: (_) async {
        HapticFeedback.selectionClick();
        await showTransactionActions(context, ref, tx, title: title, amount: amount);
        return false; // never removes the row by itself; the actions do
      },
      child: SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionDetailScreen(txId: tx.id))),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () {
            HapticFeedback.mediumImpact();
            showTransactionActions(context, ref, tx, title: title, amount: amount);
          },
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _sub(context)),
                    if (note.isNotEmpty) Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: _sub(context)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(amount, style: TextStyle(fontWeight: FontWeight.w700, color: Money.hidden ? null : color)),
                  if (showDate) Text(DateFormat('d MMM, EEE').format(tx.date), style: _sub(context)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle? _sub(BuildContext c) =>
      Theme.of(c).textTheme.bodySmall?.copyWith(color: Theme.of(c).colorScheme.onSurfaceVariant);
}

/// Transactions grouped under day headers. [dayKeys] lets a parent scroll to a day.
class DayGroups extends StatelessWidget {
  const DayGroups({super.key, required this.txs, this.dayKeys, this.highlight});
  final List<Transaction> txs;
  final Map<DateTime, GlobalKey>? dayKeys;
  final DateTime? highlight;

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<Transaction>>{};
    for (final t in txs) {
      groups.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in groups.entries)
          Padding(
            key: dayKeys?.putIfAbsent(e.key, GlobalKey.new),
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  padding: highlight == e.key ? const EdgeInsets.symmetric(horizontal: 10, vertical: 4) : const EdgeInsets.symmetric(horizontal: 4),
                  decoration: highlight == e.key
                      ? BoxDecoration(color: scheme.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12))
                      : null,
                  child: Row(
                    children: [
                      Expanded(child: Text(dayLabel(e.key), style: Theme.of(context).textTheme.labelLarge)),
                      Text(
                        formatMoney(e.value.fold<int>(0, (s, t) => switch (t.kind) { 0 || 4 => s + t.amount, 1 || 3 => s - t.amount, _ => s }), sign: true),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
                for (final t in e.value) Padding(padding: const EdgeInsets.only(bottom: 8), child: TransactionTile(tx: t)),
              ],
            ),
          ),
      ],
    );
  }
}

class BreakdownEntry {
  BreakdownEntry(this.label, this.amount, this.category, this.color, {this.isOthers = false, this.categoryId, this.count = 0});
  final String label;
  final int amount;
  final Category? category;
  final Color color;
  final bool isOthers;
  final int? categoryId; // null = uncategorized
  final int count; // how many transactions
}

/// Totals per category for [kind] (0 income, 1 expense), biggest first.
List<BreakdownEntry> buildBreakdown(List<Transaction> txs, List<Category> categories, int kind) {
  final sums = <int?, int>{};
  final counts = <int?, int>{};
  for (final t in txs.where((t) => t.kind == kind)) {
    sums.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
    counts.update(t.categoryId, (v) => v + 1, ifAbsent: () => 1);
  }
  final entries = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (var i = 0; i < entries.length; i++)
      BreakdownEntry(
        categories.where((c) => c.id == entries[i].key).map((c) => c.name).firstOrNull ?? 'Uncategorized',
        entries[i].value,
        categories.where((c) => c.id == entries[i].key).firstOrNull,
        AppColors.pastels[i % AppColors.pastels.length],
        categoryId: entries[i].key,
        count: counts[entries[i].key] ?? 0,
      ),
  ];
}

/// The biggest [max] entries; everything else is merged into one "Other" entry.
List<BreakdownEntry> groupTop(List<BreakdownEntry> all, int max) {
  if (all.length <= max) return all;
  final rest = all.skip(max).toList();
  return [
    ...all.take(max),
    BreakdownEntry('Other', rest.fold<int>(0, (s, e) => s + e.amount), null, const Color(0xFFB8BEC6), isOthers: true, count: rest.fold<int>(0, (s, e) => s + e.count)),
  ];
}

/// Donut chart plus the category list. With [maxItems] only the biggest N are
/// listed and the rest are grouped as "Others". Tapping a row calls [onTap].
class BreakdownView extends StatefulWidget {
  const BreakdownView({super.key, required this.entries, required this.kind, this.maxItems, this.onTap, this.showChart = true});
  final List<BreakdownEntry> entries;
  final int kind;
  final int? maxItems;
  final void Function(BreakdownEntry entry)? onTap;

  /// Show the donut above the list (Home has its own donut, so Insights turns this off).
  final bool showChart;

  @override
  State<BreakdownView> createState() => _BreakdownViewState();
}

class _BreakdownViewState extends State<BreakdownView> {
  int _touched = -1;

  List<BreakdownEntry> get _shown {
    final all = widget.entries;
    final max = widget.maxItems;
    if (max == null || all.length <= max) return all;
    final rest = all.skip(max).toList();
    return [
      ...all.take(max),
      BreakdownEntry('Others (${rest.length})', rest.fold<int>(0, (s, e) => s + e.amount), null, const Color(0xFFB8BEC6), isOthers: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final entries = _shown;
    final total = entries.fold<int>(0, (s, e) => s + e.amount);
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(child: Text(widget.kind == 1 ? 'No expenses in this period' : 'No income in this period')),
      );
    }
    final sel = _touched >= 0 && _touched < entries.length ? entries[_touched] : null;
    return Column(
      children: [
        if (widget.showChart) ...[
        SizedBox(
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 72,
                  pieTouchData: PieTouchData(touchCallback: (event, resp) {
                    final i = resp?.touchedSection?.touchedSectionIndex ?? -1;
                    if (event.isInterestedForInteractions && i != _touched) setState(() => _touched = i);
                    if (!event.isInterestedForInteractions && _touched != -1) setState(() => _touched = -1);
                  }),
                  sections: [
                    for (var i = 0; i < entries.length; i++)
                      PieChartSectionData(
                        value: entries[i].amount.toDouble(),
                        color: entries[i].color,
                        radius: i == _touched ? 38 : 30,
                        showTitle: false,
                      ),
                  ],
                ),
                duration: const Duration(milliseconds: 350),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(sel?.label ?? (widget.kind == 1 ? 'Spent' : 'Earned'),
                      style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(formatMoney(sel?.amount ?? total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  if (sel != null) Text('${(sel.amount * 100 / total).toStringAsFixed(1)}%', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ],
        if (!widget.showChart)
          for (var i = 0; i < entries.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CategoryRow(entry: entries[i], total: total, kind: widget.kind, onTap: widget.onTap == null ? null : () => widget.onTap!(entries[i])),
            )
        else
        for (var i = 0; i < entries.length; i++)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onTap == null ? null : () => widget.onTap!(entries[i]),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                children: [
                  entries[i].isOthers
                      ? const VisualAvatar(name: 'Others', fallbackIcon: Icons.more_horiz_rounded, colorValue: 0xFFB8BEC6, size: 36)
                      : CategoryAvatar(category: entries[i].category, size: 36),
                  const SizedBox(width: 10),
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: entries[i].color, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(entries[i].label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text('${(entries[i].amount * 100 / total).toStringAsFixed(entries[i].amount * 100 / total < 1 ? 1 : 0)}%',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 96,
                    child: Text(formatMoney(entries[i].amount), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  if (widget.onTap != null) const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Expense | Income pill switch.
class KindToggle extends StatelessWidget {
  const KindToggle({super.key, required this.kind, required this.onChanged, this.firstLabel = 'Expense', this.firstValue = 1, this.secondLabel = 'Income', this.secondValue = 0});
  final int kind; // 1 expense, 0 income (or the values below)
  final ValueChanged<int> onChanged;
  final String firstLabel;
  final int firstValue;
  final String secondLabel;
  final int secondValue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget pill(String label, int value, Color color) {
      final sel = kind == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: 220.ms,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: sel ? color : Colors.transparent, borderRadius: BorderRadius.circular(18)),
            child: Center(child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: sel ? Colors.white : scheme.onSurfaceVariant))),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(22)),
      child: Row(children: [pill(firstLabel, firstValue, AppColors.expense), pill(secondLabel, secondValue, AppColors.income)]),
    );
  }
}


/// Home-screen donut: percentage labels on the top 10 slices and one "Other"
/// slice for the rest. No list; tap a slice to open that category.
class DonutOverview extends StatefulWidget {
  const DonutOverview({super.key, required this.entries, required this.kind, required this.onTapEntry});
  final List<BreakdownEntry> entries;
  final int kind;
  final void Function(BreakdownEntry entry) onTapEntry;

  @override
  State<DonutOverview> createState() => _DonutOverviewState();
}

class _DonutOverviewState extends State<DonutOverview> {
  int _touched = -1;
  /// The middle of the ring: the total (masked while amounts are hidden), or the
  /// touched slice's category.
  Widget _center(BreakdownEntry? sel, int total) {
    final scheme = Theme.of(context).colorScheme;
    final Widget child;
    if (sel != null) {
      child = SizedBox(
        key: ValueKey('sel-${sel.label}'),
        width: 116,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(sel.label, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, child: Text(formatMoney(sel.amount, withCode: false), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            if (Money.shownCode.isNotEmpty) Text(Money.shownCode, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
            Text('${(sel.amount * 100 / total).toStringAsFixed(1)}%', style: TextStyle(fontWeight: FontWeight.w700, color: sel.color)),
          ],
        ),
      );
    } else {
      child = SizedBox(
        key: const ValueKey('total'),
        width: 116,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.kind == 1 ? 'Spent' : 'Earned', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, child: Text(formatMoney(total, withCode: false), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            if (Money.shownCode.isNotEmpty) Text(Money.shownCode, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(a), child: c)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = groupTop(widget.entries, 10);
    final total = entries.fold<int>(0, (s, e) => s + e.amount);
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(child: Text(widget.kind == 1 ? 'No expenses this month yet' : 'No income this month yet')),
      );
    }
    final sel = _touched >= 0 && _touched < entries.length ? entries[_touched] : null;
    final ink = Colors.black.withValues(alpha: 0.78);

    // Percentages only: a slice shows its label when its arc is wide enough.
    const hole = 64.0;
    const thick = 62.0;
    const midRadius = hole + thick / 2;

    PieChartSectionData section(int i) {
      final e = entries[i];
      final share = e.amount / total;
      final arc = share * 2 * 3.141592653589793 * midRadius;
      return PieChartSectionData(
        value: e.amount.toDouble(),
        color: e.color,
        radius: i == _touched ? thick + 8 : thick,
        showTitle: arc >= 24,
        title: '${(share * 100).round()}%',
        titleStyle: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13),
        titlePositionPercentageOffset: 0.5,
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 300,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: hole,
                  pieTouchData: PieTouchData(touchCallback: (event, resp) {
                    final i = resp?.touchedSection?.touchedSectionIndex ?? -1;
                    if (event is FlTapUpEvent && i >= 0 && i < entries.length) {
                      HapticFeedback.selectionClick();
                      widget.onTapEntry(entries[i]);
                      return;
                    }
                    if (event.isInterestedForInteractions && i != _touched) setState(() => _touched = i);
                    if (!event.isInterestedForInteractions && _touched != -1) setState(() => _touched = -1);
                  }),
                  sections: [for (var i = 0; i < entries.length; i++) section(i)],
                ),
                duration: const Duration(milliseconds: 350),
              ).animate().fadeIn(duration: 400.ms).rotate(begin: -0.12, end: 0, duration: 800.ms, curve: Curves.easeOutCubic),
              _center(sel, total),
            ],
          ),
        ),
        Text('Tap a slice to see its transactions', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Transactions grouped by day as collapsible rows. A collapsed row shows the
/// date, how many transactions it holds, and money in (green) / out (red).
class CollapsibleDayGroups extends StatelessWidget {
  const CollapsibleDayGroups({
    super.key,
    required this.txs,
    required this.expanded,
    required this.onToggle,
    this.dayKeys,
    this.highlight,
  });

  final List<Transaction> txs;
  final Set<DateTime> expanded;
  final void Function(DateTime day) onToggle;
  final Map<DateTime, GlobalKey>? dayKeys;
  final DateTime? highlight;

  /// The distinct days present in [txs], in list order.
  static List<DateTime> daysOf(List<Transaction> txs) {
    final seen = <DateTime>{};
    final out = <DateTime>[];
    for (final t in txs) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (seen.add(d)) out.add(d);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<Transaction>>{};
    for (final t in txs) {
      groups.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final e in groups.entries)
          Padding(
            key: dayKeys?.putIfAbsent(e.key, GlobalKey.new),
            padding: const EdgeInsets.only(bottom: 10),
            child: _DayCard(
              day: e.key,
              txs: e.value,
              open: expanded.contains(e.key),
              highlighted: highlight == e.key,
              accent: scheme.primary,
              onTap: () => onToggle(e.key),
            ),
          ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.txs, required this.open, required this.highlighted, required this.accent, required this.onTap});
  final DateTime day;
  final List<Transaction> txs;
  final bool open;
  final bool highlighted;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    var moneyIn = 0;
    var moneyOut = 0;
    for (final t in txs) {
      if (t.kind == 0 || t.kind == 4) moneyIn += t.amount;
      if (t.kind == 1 || t.kind == 3) moneyOut += t.amount;
    }
    // Soft theme colours: green-teal when more came in, rose when more went out,
    // periwinkle when it is even. Kept gentle so the list stays calm.
    // Only the date badge is green / red; the row itself stays in the calm app theme.
    final tone = moneyIn > moneyOut ? AppColors.income : (moneyOut > moneyIn ? AppColors.expense : AppColors.periwinkle);
    final rowTone = Color.lerp(AppColors.teal, AppColors.periwinkle, 0.5)!;
    final tint = dark ? 0.16 : 0.11;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            rowTone.withValues(alpha: highlighted ? tint + 0.12 : tint),
            Color.alphaBlend(AppColors.periwinkle.withValues(alpha: dark ? 0.07 : 0.06), scheme.surface),
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: highlighted ? rowTone : rowTone.withValues(alpha: dark ? 0.22 : 0.20), width: highlighted ? 1.8 : 1),
        boxShadow: dark ? null : [BoxShadow(color: rowTone.withValues(alpha: 0.14), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 54,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [tone.withValues(alpha: 0.75), Color.lerp(tone, AppColors.periwinkle, 0.55)!.withValues(alpha: 0.85)],
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${day.day}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.05, color: Colors.white)),
                        Text(DateFormat('EEE').format(day).toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white70)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(dayLabel(day), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text('${txs.length} ${txs.length == 1 ? 'transaction' : 'transactions'}', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.south_west_rounded, size: 13, color: AppColors.income),
                          const SizedBox(width: 3),
                          Text(formatMoney(moneyIn, withCode: false), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: (moneyIn == 0 || Money.hidden) ? scheme.onSurfaceVariant : AppColors.income)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.north_east_rounded, size: 13, color: AppColors.expense),
                          const SizedBox(width: 3),
                          Text(formatMoney(moneyOut, withCode: false), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: (moneyOut == 0 || Money.hidden) ? scheme.onSurfaceVariant : AppColors.expense)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    child: Icon(Icons.expand_more_rounded, color: rowTone),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Column(
                      children: [for (final t in txs) Padding(padding: const EdgeInsets.only(bottom: 8), child: TransactionTile(tx: t))],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}


/// One category as a tappable card: icon or image, name, how many transactions,
/// the total, and its share of the period. Tapping opens that category's transactions.
class CategoryRow extends StatelessWidget {
  const CategoryRow({super.key, required this.entry, required this.total, required this.kind, this.onTap});
  final BreakdownEntry entry;
  final int total;
  final int kind; // 1 expense, 0 income
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final tone = scheme.primary;
    final share = total == 0 ? 0.0 : entry.amount / total;
    final Color? amountColor = Money.hidden ? null : (kind == 1 ? AppColors.expense : AppColors.income);
    final pct = share * 100;
    final pctText = pct < 1 ? '${pct.toStringAsFixed(1)}%' : '${pct.round()}%';
    return ToneCard(
      radius: 24,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    entry.isOthers
                        ? const VisualAvatar(name: 'Others', fallbackIcon: Icons.more_horiz_rounded, colorValue: 0xFFB8BEC6, size: 48)
                        : CategoryAvatar(category: entry.category, size: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(formatMoney(entry.amount), maxLines: 1, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: amountColor)),
                          ),
                          const SizedBox(height: 2),
                          Text('${entry.count} ${entry.count == 1 ? 'transaction' : 'transactions'}', style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: tone.withValues(alpha: dark ? 0.30 : 0.40), borderRadius: BorderRadius.circular(12)),
                      child: Text(pctText, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: scheme.onSurface)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

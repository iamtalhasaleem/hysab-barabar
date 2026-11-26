import 'dart:math' as math;

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/category_order.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/budget_widgets.dart';
import '../ui/kit.dart';
import '../ui/tour.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'accounts_screen.dart' show GroupHeader;

class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key, this.onMenu, this.focusCategoryId});

  /// Scroll to this category's budget when opened (from the Home total budget).
  final int? focusCategoryId;

  /// Set when shown as a bottom-bar tab (shows a menu button instead of back).
  final VoidCallback? onMenu;

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  bool _grid = true;
  bool _showSet = true;
  bool _showUnset = false;
  bool _focused = false;
  final _keys = <int, GlobalKey>{};
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  /// Brings last month's limits into the month you are looking at (only for categories without one yet).
  Future<void> _copyLastMonth() async {
    final db = ref.read(dbProvider);
    final prev = DateTime(_month.year, _month.month - 1);
    final all = await db.select(db.budgets).get();
    final from = all.where((b) => b.year == prev.year && b.month == prev.month && b.amount > 0).toList();
    final have = {for (final b in all.where((b) => b.year == _month.year && b.month == _month.month)) b.categoryId};
    final todo = from.where((b) => !have.contains(b.categoryId)).toList();
    if (!mounted) return;
    if (from.isEmpty) return toast(context, 'There were no budgets in ${monthLabel(prev)}.');
    if (todo.isEmpty) return toast(context, 'Every budget from ${monthLabel(prev)} is already here.');
    for (final b in todo) {
      await db.into(db.budgets).insert(BudgetsCompanion.insert(categoryId: b.categoryId, year: _month.year, month: _month.month, amount: b.amount));
    }
    if (mounted) toast(context, 'Copied ${todo.length} budget${todo.length == 1 ? '' : 's'} from ${monthLabel(prev)}');
  }

  /// Long-press a budget and drop it on another to move it there (shared order with Categories).
  Widget _movable(Category c, List<Category> shown, double width, Widget child, {double? height}) {
    return MovableTile(
      id: c.id,
      width: width,
      height: height,
      onMove: (m, t) {
        final saved = ref.read(settingsProvider).categoryOrder;
        ref.read(settingsProvider.notifier).update((s) => s.copyWith(
              categoryOrder: reorderSaved(saved: saved, shown: [for (final x in shown) x.id], movedId: m, targetId: t),
            ));
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final savedOrder = ref.watch(settingsProvider.select((s) => s.categoryOrder));
    final categories = orderCategories((ref.watch(categoriesProvider).value ?? const <Category>[]).where((c) => c.kind == 1).toList(), savedOrder, ref.watch(categoryUsageProvider));
    final budgets = ref.watch(budgetsProvider).value ?? const <Budget>[];
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];

    final spent = <int?, int>{};
    for (final t in txs.where((t) => t.kind == 1 && t.date.year == _month.year && t.date.month == _month.month)) {
      spent.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
    }
    int? budgetFor(int catId) => budgets
        .where((b) => b.categoryId == catId && b.year == _month.year && b.month == _month.month)
        .map((b) => b.amount)
        .firstOrNull;

    // Years to pick from: the first year with data (or a budget) up to next year.
    final firstTx = ref.watch(firstTransactionDateProvider);
    var firstYear = firstTx?.year ?? DateTime.now().year;
    for (final b in budgets) {
      if (b.year < firstYear) firstYear = b.year;
    }
    if (_month.year < firstYear) firstYear = _month.year;
    final lastYear = math.max(DateTime.now().year + 1, _month.year);
    final yearList = [for (var y = firstYear; y <= lastYear; y++) y];
    Widget chip(String text, bool sel, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            margin: const EdgeInsets.only(right: 8, top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: sel ? Colors.white : Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: sel ? 0 : 0.45)),
            ),
            child: Center(child: Text(text, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: sel ? AppColors.tealDeep : Colors.white))),
          ),
        );

    return PageScaffold(
      title: 'Budget',
      showBack: widget.onMenu == null,
      actions: [
        KeyedSubtree(key: TourTargets.budgetCopy, child: HeaderIcon(icon: Icons.copy_all_rounded, tooltip: 'Copy last month\'s budgets', onTap: _copyLastMonth)),
        HeaderIcon(icon: _grid ? Icons.view_agenda_rounded : Icons.grid_view_rounded, tooltip: _grid ? 'List view' : 'Grid view', onTap: () => setState(() => _grid = !_grid)),
      ],
      leading: widget.onMenu == null ? null : HeaderIcon(icon: Icons.menu_rounded, onTap: widget.onMenu!),
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: KeyedSubtree(
          key: TourTargets.budgetChips,
          child: Column(
          children: [
            SizedBox(
              height: 42,
              child: CenteredStrip(
                selectedIndex: math.max(0, yearList.indexOf(_month.year)),
                itemExtent: 84,
                itemCount: yearList.length,
                itemBuilder: (context, i) => chip('${yearList[i]}', yearList[i] == _month.year, () => setState(() => _month = DateTime(yearList[i], _month.month))),
              ),
            ),
            SizedBox(
              height: 42,
              child: CenteredStrip(
                selectedIndex: _month.month - 1,
                itemExtent: 118,
                itemCount: 12,
                itemBuilder: (context, i) => chip(DateFormat('MMMM').format(DateTime(2000, i + 1)), i + 1 == _month.month, () => setState(() => _month = DateTime(_month.year, i + 1))),
              ),
            ),
          ],
        )),
      ),
      body: categories.isEmpty
          ? const EmptyState(icon: Icons.savings_rounded, title: 'No expense categories', message: 'Add categories first from the menu.')
          : Builder(builder: (context) {
              final setCats = categories.where((c) => budgetFor(c.id) != null).toList();
              final unsetCats = categories.where((c) => budgetFor(c.id) == null).toList();
              BudgetLine lineOf(Category c) => BudgetLine(category: c, spent: spent[c.id] ?? 0, limit: budgetFor(c.id)!);
              final width = MediaQuery.of(context).size.width;
              if (!_focused && widget.focusCategoryId != null) {
                _focused = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final ctx = _keys[widget.focusCategoryId]?.currentContext;
                  if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic, alignment: 0.3);
                });
              }
              Widget keyed(Category c, Widget child) => KeyedSubtree(key: _keys.putIfAbsent(c.id, GlobalKey.new), child: child);

              Widget section(String title, IconData icon, Color tone, List<Category> list, bool open, VoidCallback onTap, bool isSet) {
                Widget content;
                if (list.isEmpty) {
                  content = const Padding(padding: EdgeInsets.all(14), child: Center(child: Text('Nothing here.')));
                } else if (_grid) {
                  content = GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 132),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final c = list[i];
                      final tw = (width - 72) / 3;
                      return keyed(
                        c,
                        _movable(
                          c,
                          categories,
                          tw,
                          isSet
                              ? LiquidBudgetTile(line: lineOf(c), onTap: () => _setBudget(c, budgetFor(c.id)))
                              : _BudgetTile(category: c, spent: spent[c.id] ?? 0, limit: null, onTap: () => _setBudget(c, null)),
                          height: 132,
                        ),
                      );
                    },
                  );
                } else {
                  content = Column(
                    children: [
                      for (final c in list)
                        keyed(
                          c,
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _movable(
                              c,
                              categories,
                              width - 56,
                              isSet
                                  ? ToneCard(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                        child: BudgetLineTile(line: lineOf(c), onTap: () => _setBudget(c, budgetFor(c.id))),
                                      ),
                                    )
                                  : _ToneRow(
                                      tone: tone,
                                      onTap: () => _setBudget(c, null),
                                      child: Row(
                                        children: [
                                          CategoryAvatar(category: c, size: 42),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                                Text((spent[c.id] ?? 0) > 0 ? 'Spent ${formatMoney(spent[c.id]!)} · no limit' : 'Tap to set a limit', style: Theme.of(context).textTheme.bodySmall),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.chevron_right_rounded),
                                        ],
                                      ),
                                    ),
                            ),
                          ),
                        ),
                    ],
                  );
                }
                return Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: tone.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(28), border: Border.all(color: tone.withValues(alpha: 0.28))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GroupHeader(title: title, count: list.length, icon: icon, color: tone, open: open, onTap: onTap),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: !open ? const SizedBox(width: double.infinity) : Padding(padding: const EdgeInsets.only(top: 10), child: content),
                      ),
                    ],
                  ),
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  if (setCats.isNotEmpty) ...[
                    TotalBudgetCard(
                      lines: [for (final c in setCats) lineOf(c)],
                      onTapLine: (id) {
                        final c = categories.firstWhere((x) => x.id == id);
                        _setBudget(c, budgetFor(id));
                      },
                    ),
                    const SizedBox(height: 14),
                  ],
                  KeyedSubtree(key: TourTargets.budgetFirst, child: section('With a budget', Icons.check_circle_rounded, AppColors.teal, setCats, _showSet, () => setState(() => _showSet = !_showSet), true)),
                  const SizedBox(height: 14),
                  section('No budget set', Icons.radio_button_unchecked_rounded, AppColors.periwinkle, unsetCats, _showUnset, () => setState(() => _showUnset = !_showUnset), false),
                ],
              );
            }),
    );
  }

  Future<void> _setBudget(Category c, int? current) async {
    final ctrl = TextEditingController(text: current == null ? '' : (current / 100).round().toString());
    final db = ref.read(dbProvider);
    // Limits set before (this category first, newest first), as quick picks.
    final all = ref.read(budgetsProvider).value ?? const <Budget>[];
    final mine = all.where((b) => b.categoryId == c.id && b.amount > 0).toList()
      ..sort((a, b) => (b.year * 12 + b.month).compareTo(a.year * 12 + a.month));
    final others = all.where((b) => b.categoryId != c.id && b.amount > 0).toList()
      ..sort((a, b) => (b.year * 12 + b.month).compareTo(a.year * 12 + a.month));
    final previous = <int>[];
    for (final b in [...mine, ...others]) {
      if (!previous.contains(b.amount)) previous.add(b.amount);
      if (previous.length >= 6) break;
    }
    await showAppSheet<void>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${c.name} budget', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 14),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: 'Limit for ${monthLabel(_month)} (${Money.code})'),
          ),
          if (previous.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Previously used', style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in previous)
                  ActionChip(
                    label: Text(formatMoney(v, withCode: false)),
                    onPressed: () => ctrl.text = (v / 100).round().toString(),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              if (current != null) ...[
                Expanded(
                  child: SizedBox(
                    height: 54,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                      onPressed: () async {
                        await (db.delete(db.budgets)
                              ..where((b) => b.categoryId.equals(c.id) & b.year.equals(_month.year) & b.month.equals(_month.month)))
                            .go();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Remove'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: GradientButton(
                  label: 'Save',
                  onPressed: () async {
                    final whole = int.tryParse(ctrl.text.trim());
                    final v = whole == null ? null : whole * 100;
                    if (v == null || v <= 0) {
                      toast(ctx, 'Enter an amount greater than zero.');
                      return;
                    }
                    await db.into(db.budgets).insert(
                      BudgetsCompanion.insert(categoryId: c.id, year: _month.year, month: _month.month, amount: v),
                      onConflict: DoUpdate(
                        (_) => BudgetsCompanion(amount: Value(v)),
                        target: [db.budgets.categoryId, db.budgets.year, db.budgets.month],
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
    ctrl.dispose();
  }
}

/// A budget as a square card: icon or photo, name, what you spent and the limit.
class _BudgetTile extends StatelessWidget {
  const _BudgetTile({required this.category, required this.spent, required this.limit, required this.onTap});
  final Category category;
  final int spent;
  final int? limit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratio = (limit == null || limit! <= 0) ? 0.0 : spent / limit!;
    final tone = budgetColor(ratio);
    return ToneCard(
      radius: 24,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CategoryAvatar(category: category, size: 36),
                const SizedBox(height: 5),
                Text(category.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, height: 1.1)),
                const Spacer(),
                FittedBox(fit: BoxFit.scaleDown, child: Text(formatMoney(spent), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Money.hidden ? null : (spent > 0 ? AppColors.expense : null)))),
                const SizedBox(height: 2),
                FittedBox(fit: BoxFit.scaleDown, child: Text(limit == null ? 'Set limit' : 'of ${formatMoney(limit!)}', maxLines: 1, style: Theme.of(context).textTheme.bodySmall)),
                if (limit != null) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 6, color: tone, backgroundColor: tone.withValues(alpha: 0.18)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToneRow extends StatelessWidget {
  const _ToneRow({required this.tone, required this.onTap, required this.child});
  final Color tone;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => ToneCard(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.fromLTRB(14, 10, 10, 10), child: child),
          ),
        ),
      );
}

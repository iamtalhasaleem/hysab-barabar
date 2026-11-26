import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/balance_card.dart';
import '../ui/budget_widgets.dart';
import '../ui/home_cards.dart';
import '../services/inbox.dart';
import '../ui/tour.dart';
import '../ui/kit.dart';
import '../util/format.dart';
import 'accounts_screen.dart';
import 'budgets_screen.dart';
import 'category_transactions_screen.dart';
import 'notifications_screen.dart';
import 'widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, required this.onMenu, required this.onOpenMoney, required this.onOpenInsight, this.tourKeys = false});

  /// Attach the app-tour keys (only one copy of Home may).
  final bool tourKeys;
  final VoidCallback onMenu;
  final VoidCallback onOpenMoney;
  final VoidCallback onOpenInsight;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _kind = 1; // 1 expense, 0 income

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final categories = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final balances = ref.watch(balancesProvider);
    final total = ref.watch(totalBalanceProvider);
    final name = ref.watch(settingsProvider.select((s) => s.name));

    final now = DateTime.now();
    final start = DateTime(now.year, now.month);
    final end = DateTime(now.year, now.month + 1);
    final monthTx = txs.where((t) => !t.date.isBefore(start) && t.date.isBefore(end)).toList();
    final entries = buildBreakdown(monthTx, categories, _kind);
    final monthTotal = entries.fold<int>(0, (s, e) => s + e.amount);
    final periodLabel = DateFormat('MMM yyyy').format(now).toUpperCase();

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        GradientHeader(
          bottomPadding: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HeaderBar(
                title: 'Hysab Barabar',
                centerTitle: true,
                leading: KeyedSubtree(key: widget.tourKeys ? TourTargets.menu : null, child: HeaderIcon(icon: Icons.menu_rounded, onTap: widget.onMenu)),
                actions: [KeyedSubtree(key: widget.tourKeys ? TourTargets.bell : null, child: const _BellChip())],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
                child: Center(child: Text(_greeting(name), style: const TextStyle(color: Colors.white70, fontSize: 14))),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 130),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Sheen(light: true, child: BalanceCard(
                lockKey: widget.tourKeys ? TourTargets.lock : null,
                layoutKey: 'home',
                title: 'What you have',
                total: total,
                accounts: accounts,
                balances: balances,
                onTapAccount: (a) => editAccount(context, ref, a),
              )).animate().fadeIn(duration: 350.ms).slideY(begin: 0.06, curve: Curves.easeOut),
              const HomeNudges(),
              SectionTitle(_kind == 1 ? 'Your monthly expense' : 'Your monthly income'),
              SoftCard(
                child: Column(
                  children: [
                    KindToggle(kind: _kind, onChanged: (v) => setState(() => _kind = v)),
                    const SizedBox(height: 10),
                    AnimatedSwitcher(
                      duration: 300.ms,
                      child: KeyedSubtree(
                        key: ValueKey(_kind),
                        child: DonutOverview(
                          entries: entries,
                          kind: _kind,
                          onTapEntry: (e) {
                            if (e.isOthers) {
                              widget.onOpenInsight();
                              return;
                            }
                            Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => CategoryTransactionsScreen(
                                categoryId: e.categoryId,
                                name: e.label,
                                kind: _kind,
                                start: start,
                                end: end,
                                periodLabel: periodLabel,
                              ),
                            ));
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _kind == 1 ? 'This month you spent ${formatMoney(monthTotal)}' : 'This month you earned ${formatMoney(monthTotal)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(onPressed: widget.onOpenInsight, child: Text(_kind == 1 ? 'Expense details' : 'Income details')),
                  ],
                ),
              ).animate().fadeIn(duration: 350.ms, delay: 80.ms).slideY(begin: 0.05),
              HomeBudgetCard(tourKey: widget.tourKeys ? TourTargets.budgetCard : null),
              const HomeEngagement(),
              SectionTitle('Recent transactions', action: 'View all', onAction: widget.onOpenMoney),
              if (txs.isEmpty)
                const SoftCard(
                  child: EmptyState(
                    icon: Icons.auto_awesome_rounded,
                    title: 'Welcome to Hysab Barabar',
                    message: 'Tap + to add your first transaction, or import old data from the menu.',
                  ),
                )
              else
                for (final t in txs.take(5)) Padding(padding: const EdgeInsets.only(bottom: 8), child: TransactionTile(tx: t, showDate: true)),
            ],
          ),
        ),
      ],
    );
  }

  String _greeting(String name) {
    final h = DateTime.now().hour;
    final g = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    return name.isEmpty ? g : '$g, ${name.split(' ').first}';
  }
}

/// One budget progress line.
class BudgetRow extends StatelessWidget {
  const BudgetRow({super.key, required this.label, required this.spent, required this.limit});
  final String label;
  final int spent;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final ratio = limit <= 0 ? 1.0 : spent / limit;
    final color = budgetColor(ratio);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
              Text('${formatMoney(spent)} / ${formatMoney(limit)}', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 9, color: color, backgroundColor: color.withValues(alpha: 0.18)),
          ),
        ],
      ),
    );
  }
}


/// Total budget for this month: used / combined limit and the % used.
/// Opens to each budget; tapping one jumps to it on the Budget page.
class HomeBudgetCard extends ConsumerWidget {
  const HomeBudgetCard({super.key, this.tourKey});
  final Key? tourKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final budgets = (ref.watch(budgetsProvider).value ?? const <Budget>[]).where((b) => b.year == now.year && b.month == now.month && b.amount > 0).toList();
    if (budgets.isEmpty) return const SizedBox.shrink();
    final cats = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final spent = <int?, int>{};
    for (final t in txs.where((t) => t.kind == 1 && t.date.year == now.year && t.date.month == now.month)) {
      spent.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
    }
    final lines = [
      for (final b in budgets) BudgetLine(category: cats.where((c) => c.id == b.categoryId).firstOrNull, spent: spent[b.categoryId] ?? 0, limit: b.amount),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: TotalBudgetCard(
        key: tourKey,
        lines: lines,
        onTapLine: (id) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BudgetsScreen(focusCategoryId: id))),
      ),
    );
  }
}


/// The notification bell with how many you have not read yet.
class _BellChip extends ConsumerWidget {
  const _BellChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ValueListenableBuilder<int>(
        valueListenable: Inbox.changes,
        builder: (context, _, __) {
          final unread = prefs == null ? 0 : Inbox.unread(prefs);
          return GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                  child: const Icon(Icons.notifications_rounded, color: Colors.white, size: 24),
                ),
                if (unread > 0)
                  Positioned(
                    right: -4,
                    top: -5,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: AppColors.expense, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                      child: Center(child: Text(unread > 99 ? '99+' : '$unread', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800))),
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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../util/format.dart';
import 'widgets.dart';

/// Every transaction of one category within a period, grouped by day like the
/// Money page. [start] is inclusive, [end] exclusive.
class CategoryTransactionsScreen extends ConsumerWidget {
  const CategoryTransactionsScreen({
    super.key,
    required this.categoryId,
    required this.name,
    required this.kind,
    required this.start,
    required this.end,
    required this.periodLabel,
  });

  final int? categoryId;
  final String name;
  final int kind;
  final DateTime start;
  final DateTime end;
  final String periodLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final txs = all
        .where((t) => t.kind == kind && t.categoryId == categoryId && !t.date.isBefore(start) && t.date.isBefore(end))
        .toList();
    final total = txs.fold<int>(0, (s, t) => s + t.amount);
    final color = kind == 1 ? AppColors.expense : AppColors.income;

    return PageScaffold(
      title: name,
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(periodLabel, style: const TextStyle(color: Colors.white70)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          SoftCard(
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
                  child: Icon(kind == 1 ? Icons.north_east_rounded : Icons.south_west_rounded, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('${txs.length} ${txs.length == 1 ? 'transaction' : 'transactions'}')),
                Text(formatMoney(total), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Money.hidden ? null : color)),
              ],
            ),
          ),
          const SectionTitle('Transactions'),
          if (txs.isEmpty)
            const SizedBox(height: 240, child: EmptyState(icon: Icons.receipt_long_rounded, title: 'No transactions', message: 'Nothing in this category for this period.'))
          else
            DayGroups(txs: txs),
        ],
      ),
    );
  }
}

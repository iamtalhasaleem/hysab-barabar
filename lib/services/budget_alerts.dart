import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import 'inbox.dart';
import 'notifications.dart';

/// Tells you when a category reaches 80% and 100% of its monthly budget.
/// Each level is shown once per category per month.
class BudgetAlerts {
  static Future<void> check(AppDatabase db, SharedPreferences prefs, {required int? categoryId, required DateTime date}) async {
    if (categoryId == null) return;
    if (!(prefs.getBool('budgetAlerts') ?? true)) return;
    final now = DateTime.now();
    if (date.year != now.year || date.month != now.month) return;
    final budget = await (db.select(db.budgets)..where((b) => b.categoryId.equals(categoryId) & b.year.equals(now.year) & b.month.equals(now.month))).getSingleOrNull();
    if (budget == null || budget.amount <= 0) return;
    final txs = await (db.select(db.transactions)..where((t) => t.kind.equals(1) & t.categoryId.equals(categoryId))).get();
    final spent = txs.where((t) => t.date.year == now.year && t.date.month == now.month).fold<int>(0, (s, t) => s + t.amount);
    final level = spent >= budget.amount ? 2 : (spent * 100 >= budget.amount * 80 ? 1 : 0);
    if (level == 0) return;
    final key = 'budgetAlert-$categoryId-${now.year}-${now.month}';
    final shown = prefs.getInt(key) ?? 0;
    if (level <= shown) return;
    await prefs.setInt(key, level);
    final cat = await (db.select(db.categories)..where((c) => c.id.equals(categoryId))).getSingleOrNull();
    final name = cat?.name ?? 'A category';
    final pct = (spent * 100 / budget.amount).round();
    final title = level == 2 ? '$name budget is used up' : '$name budget is almost used';
    await Inbox.add(prefs, type: 'budget', title: title, body: 'You have used $pct% of this month\'s budget for $name (${InboxItem.amount(spent)} of ${InboxItem.amount(budget.amount)}).');
    if (prefs.getBool('notificationsOn') ?? true) {
      await ReminderService.instance.showNow(800000 + categoryId, title, 'You have used $pct% of this month\'s budget for $name.');
    }
  }
}

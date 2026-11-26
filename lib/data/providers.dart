import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';

/// Overridden in main() with the opened (and seeded) database.
final dbProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('dbProvider must be overridden'));

/// Every account, including deactivated ones (archived == deactivated).
final allAccountsProvider = StreamProvider<List<Account>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.accounts)
        ..orderBy([(a) => OrderingTerm.asc(a.sortOrder), (a) => OrderingTerm.asc(a.id)]))
      .watch();
});

/// Only active accounts: used for pickers, the home screen and totals.
final accountsProvider = Provider<AsyncValue<List<Account>>>((ref) {
  return ref.watch(allAccountsProvider).whenData((l) => l.where((a) => !a.archived).toList());
});

/// Every category, including hidden ones (archived == hidden).
final allCategoriesProvider = StreamProvider<List<Category>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.categories)..orderBy([(c) => OrderingTerm.asc(c.name)])).watch();
});

/// Visible categories only: used for pickers.
final categoriesProvider = Provider<AsyncValue<List<Category>>>((ref) {
  return ref.watch(allCategoriesProvider).whenData((l) => l.where((c) => !c.archived).toList());
});

final transactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.transactions)
        ..orderBy([(t) => OrderingTerm.desc(t.date), (t) => OrderingTerm.desc(t.id)]))
      .watch();
});

final budgetsProvider = StreamProvider<List<Budget>>((ref) {
  final db = ref.watch(dbProvider);
  return db.select(db.budgets).watch();
});

final partiesProvider = StreamProvider<List<Party>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.parties)..orderBy([(p) => OrderingTerm.asc(p.name)])).watch();
});

final eventsProvider = StreamProvider<List<Event>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.events)..orderBy([(e) => OrderingTerm.desc(e.id)])).watch();
});

final goalsProvider = StreamProvider<List<Goal>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.goals)..orderBy([(g) => OrderingTerm.desc(g.id)])).watch();
});

final goalEntriesProvider = StreamProvider<List<GoalEntry>>((ref) {
  final db = ref.watch(dbProvider);
  return (db.select(db.goalEntries)..orderBy([(g) => OrderingTerm.desc(g.date)])).watch();
});

final recurringProvider = StreamProvider<List<RecurringRule>>((ref) {
  final db = ref.watch(dbProvider);
  return db.select(db.recurringRules).watch();
});

/// Date of the oldest transaction, or null when there are none.
final firstTransactionDateProvider = Provider<DateTime?>((ref) {
  final txs = ref.watch(transactionsProvider).value;
  if (txs == null || txs.isEmpty) return null;
  var min = txs.first.date;
  for (final t in txs) {
    if (t.date.isBefore(min)) min = t.date;
  }
  return DateTime(min.year, min.month, min.day);
});

/// Net balance per person: positive = they owe you, negative = you owe them.
final partyBalancesProvider = Provider<Map<int, int>>((ref) {
  final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
  final out = <int, int>{};
  for (final t in txs) {
    final id = t.partyId;
    if (id == null) continue;
    if (t.kind == 3) out.update(id, (v) => v + t.amount, ifAbsent: () => t.amount);
    if (t.kind == 4) out.update(id, (v) => v - t.amount, ifAbsent: () => -t.amount);
  }
  return out;
});

/// Balance per account id from opening balance + transactions dated before
/// [before] (exclusive). With no [before] every transaction counts.
Map<int, int> computeBalances(List<Account> accounts, List<Transaction> txs, {DateTime? before}) {
  final out = <int, int>{for (final a in accounts) a.id: a.openingBalance};
  for (final t in txs) {
    if (before != null && !t.date.isBefore(before)) continue;
    switch (t.kind) {
      case 0:
      case 4:
        out.update(t.accountId, (v) => v + t.amount, ifAbsent: () => t.amount);
      case 1:
      case 3:
        out.update(t.accountId, (v) => v - t.amount, ifAbsent: () => -t.amount);
      case 2:
        out.update(t.accountId, (v) => v - t.amount, ifAbsent: () => -t.amount);
        if (t.toAccountId != null) {
          out.update(t.toAccountId!, (v) => v + t.amount, ifAbsent: () => t.amount);
        }
    }
  }
  return out;
}

/// Current balance per account id (includes deactivated accounts).
final balancesProvider = Provider<Map<int, int>>((ref) {
  final accounts = ref.watch(allAccountsProvider).value ?? const <Account>[];
  final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
  return computeBalances(accounts, txs);
});

/// Sum of balances of active accounts only.
final totalBalanceProvider = Provider<int>((ref) {
  final active = ref.watch(accountsProvider).value ?? const <Account>[];
  final balances = ref.watch(balancesProvider);
  return active.fold<int>(0, (s, a) => s + (balances[a.id] ?? 0));
});

/// Currently viewed month (first day), shared by Activities and Budgets.
class MonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final n = DateTime.now();
    return DateTime(n.year, n.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
  void set(DateTime d) => state = DateTime(d.year, d.month);
}

final selectedMonthProvider = NotifierProvider<MonthNotifier, DateTime>(MonthNotifier.new);

/// First-run defaults so the app is usable immediately.
Future<void> seedIfEmpty(AppDatabase db) async {
  final hasAccounts = (await db.select(db.accounts).get()).isNotEmpty;
  final hasCategories = (await db.select(db.categories).get()).isNotEmpty;
  if (!hasAccounts) {
    // A new user starts with just these two; everything else they add themselves.
    await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Cash', type: const Value('cash'), sortOrder: const Value(0)));
    await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Bank', type: const Value('bank'), sortOrder: const Value(1)));
  }
  if (!hasCategories) {
    const expense = {
      'Food & Drink': 'restaurant', 'Grocery': 'grocery', 'Transport': 'car', 'Fuel': 'fuel',
      'Bills & Utilities': 'bill', 'Shopping': 'shopping', 'Medical': 'medical', 'Education': 'school',
      'Entertainment': 'movie', 'Travel': 'flight', 'Family': 'family', 'Gifts': 'gift', 'Charity': 'charity',
      'Other Expenses': 'other',
    };
    const income = {
      'Salary': 'cash', 'Business Profit': 'store', 'Investment': 'invest', 'Commission': 'invoice',
      'Bonus': 'gift', 'Allowance': 'wallet', 'Pocket Money': 'coin', 'Other Income': 'income',
    };
    await db.batch((b) {
      b.insertAll(db.categories, [
        for (final e in expense.entries) CategoriesCompanion.insert(name: e.key, kind: 1, icon: Value('ic:${e.value}')),
        for (final e in income.entries) CategoriesCompanion.insert(name: e.key, kind: 0, icon: Value('ic:${e.value}')),
      ]);
    });
  }
}

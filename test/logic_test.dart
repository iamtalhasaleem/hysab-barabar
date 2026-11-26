import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hysab_barabar/data/category_order.dart';
import 'package:hysab_barabar/data/database.dart';
import 'package:hysab_barabar/data/providers.dart';
import 'package:hysab_barabar/screens/widgets.dart';
import 'package:hysab_barabar/ui/balance_card.dart';
import 'package:hysab_barabar/ui/calculator.dart';
import 'package:hysab_barabar/services/inbox.dart';
import 'package:hysab_barabar/services/report_service.dart';
import 'package:hysab_barabar/services/scheduled_backup.dart';
import 'package:hysab_barabar/util/format.dart';
import 'package:material_ui/material_ui.dart' show DateTimeRange;
import 'package:shared_preferences/shared_preferences.dart';

AppDatabase memoryDb() => AppDatabase(NativeDatabase.memory());

ProviderContainer containerFor(AppDatabase db) {
  final c = ProviderContainer(overrides: [dbProvider.overrideWithValue(db)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('calculator', () {
    test('evaluates with precedence', () {
      expect(evaluateExpression('2+3×4'), 14);
      expect(evaluateExpression('100-25÷5'), 95);
      expect(evaluateExpression('1,250+0.5'), 1250.5);
    });
    test('rejects bad input', () {
      expect(evaluateExpression(''), isNull);
      expect(evaluateExpression('5÷0'), isNull);
      expect(evaluateExpression('2++'), isNull);
    });
  });

  group('database', () {
    test('backup round trip restores everything', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final acc = await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Bank', openingBalance: const Value(5000)));
      final cat = await db.into(db.categories).insert(CategoriesCompanion.insert(name: 'Food', kind: 1, icon: const Value('ic:pizza')));
      final party = await db.into(db.parties).insert(PartiesCompanion.insert(name: 'Ali'));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
          kind: 1, accountId: acc, categoryId: Value(cat), amount: 1234, date: DateTime(2026, 1, 5), note: const Value('lunch')));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
          kind: 3, accountId: acc, partyId: Value(party), amount: 500, date: DateTime(2026, 1, 6)));
      final data = await db.exportAll();

      final other = memoryDb();
      addTearDown(other.close);
      await other.into(other.accounts).insert(AccountsCompanion.insert(name: 'Junk'));
      await other.restoreAll(data);

      expect((await other.select(other.accounts).get()).map((a) => a.name), ['Bank']);
      final txs = await other.select(other.transactions).get();
      expect(txs.length, 2);
      expect(txs.firstWhere((t) => t.kind == 1).note, 'lunch');
      expect((await other.select(other.categories).getSingle()).icon, 'ic:pizza');
      expect((await other.accountBalances())[acc], 5000 - 1234 - 500);
    });

    test('restore rejects foreign files and leaves data untouched', () async {
      final db = memoryDb();
      addTearDown(db.close);
      await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Keep'));
      await expectLater(db.restoreAll({'app': 'something_else'}), throwsFormatException);
      expect((await db.select(db.accounts).get()).length, 1);
    });

    test('recurring rules create due transactions once', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final acc = await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Cash'));
      await db.into(db.recurringRules).insert(RecurringRulesCompanion.insert(
          kind: 1, accountId: acc, amount: 1000, nextDue: DateTime(2026, 1, 31), frequency: 'monthly'));
      final n = await db.processRecurring(now: DateTime(2026, 4, 1));
      expect(n, 3); // 31 Jan, 28 Feb (clamped), 28 Mar
      final dates = (await db.select(db.transactions).get()).map((t) => t.date.day).toList()..sort();
      expect(dates, [28, 28, 31]);
      expect(await db.processRecurring(now: DateTime(2026, 4, 1)), 0); // idempotent
    });
  });

  group('providers', () {
    test('deactivated accounts are excluded from totals and pickers', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final a = await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Active', openingBalance: const Value(1000)));
      final b = await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Old', openingBalance: const Value(9000)));
      await (db.update(db.accounts)..where((x) => x.id.equals(b))).write(const AccountsCompanion(archived: Value(true)));
      final c = containerFor(db);
      c.listen(allAccountsProvider, (_, _) {});
      c.listen(transactionsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.read(accountsProvider).value!.map((x) => x.id), [a]);
      expect(c.read(allAccountsProvider).value!.length, 2);
      expect(c.read(totalBalanceProvider), 1000);
    });

    test('people balances: positive means they owe you', () async {
      final db = memoryDb();
      addTearDown(db.close);
      final acc = await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Cash'));
      final p = await db.into(db.parties).insert(PartiesCompanion.insert(name: 'Sara'));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 3, accountId: acc, partyId: Value(p), amount: 1000, date: DateTime(2026, 1, 1)));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 4, accountId: acc, partyId: Value(p), amount: 400, date: DateTime(2026, 1, 2)));
      final c = containerFor(db);
      c.listen(transactionsProvider, (_, _) {});
      c.listen(allAccountsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.read(partyBalancesProvider)[p], 600);
      expect(c.read(balancesProvider)[acc], -1000 + 400);
    });
  });

  group('formatting and reports', () {
    tearDown(() => Money.configure('PKR', 0));

    test('amounts are masked when hidden', () {
      Money.configure('PKR', 0);
      expect(formatMoney(125000), 'PKR 1,250');
      Money.configure('PKR', 0, hide: true);
      expect(formatMoney(125000), '****'); // no digits and no currency
      expect(formatMoney(125000, withCode: false), '****');
      expect(Money.shownCode, isEmpty);
    });

    test('balances as of a date ignore later transactions', () {
      final a = Account(id: 1, name: 'Cash', type: 'cash', currency: 'PKR', openingBalance: 1000, archived: false, sortOrder: 0);
      Transaction t(int id, int kind, int amount, DateTime d) => Transaction(
          id: id, kind: kind, accountId: 1, amount: amount, date: d, note: '', tags: '', createdAt: d);
      final txs = [t(1, 0, 500, DateTime(2026, 1, 10)), t(2, 1, 200, DateTime(2026, 2, 5))];
      expect(computeBalances([a], txs, before: DateTime(2026, 2, 1))[1], 1500); // end of January
      expect(computeBalances([a], txs)[1], 1300);
    });

    test('breakdown is sorted and keeps uncategorized separate', () {
      final cats = [Category(id: 1, name: 'Food', kind: 1, archived: false), Category(id: 2, name: 'Fuel', kind: 1, archived: false)];
      Transaction t(int id, int? cat, int amount) => Transaction(
          id: id, kind: 1, accountId: 1, categoryId: cat, amount: amount, date: DateTime(2026, 1, 1), note: '', tags: '', createdAt: DateTime(2026, 1, 1));
      final r = buildBreakdown([t(1, 1, 100), t(2, 2, 900), t(3, null, 50), t(4, 1, 100)], cats, 1);
      expect(r.map((e) => e.label), ['Fuel', 'Food', 'Uncategorized']);
      expect(r.first.categoryId, 2);
      expect(r.last.categoryId, isNull);
    });
  });

  group('card layout', () {
    test('saved order is kept, unknown tiles dropped, new tiles appended', () {
      const valid = ['total', 'acc:1', 'acc:2', 'acc:3'];
      expect(mergeCardOrder(const [], valid), valid);
      expect(mergeCardOrder(const ['acc:3', 'total'], valid), ['acc:3', 'total', 'acc:1', 'acc:2']);
      expect(mergeCardOrder(const ['acc:9', 'acc:2', 'total'], valid), ['acc:2', 'total', 'acc:1', 'acc:3']);
    });
  });

  group('category order', () {
    Category cat(int id, String name) => Category(id: id, name: name, kind: 1, archived: false);
    final all = [cat(1, 'Food'), cat(2, 'Fuel'), cat(3, 'Gifts'), cat(4, 'Health')];

    test('most used first when nothing is saved', () {
      final r = orderCategories(all, const [], {3: 9, 2: 4});
      expect(r.map((c) => c.id), [3, 2, 1, 4]); // then alphabetical for the unused
    });

    test('saved order wins, new categories follow by usage', () {
      final r = orderCategories(all, const ['4', '1'], {2: 1, 3: 5});
      expect(r.map((c) => c.id), [4, 1, 3, 2]);
    });

    test('moving a category puts it before the target and keeps other lists', () {
      final next = reorderSaved(saved: const ['9', '8'], shown: [1, 2, 3, 4], movedId: 4, targetId: 1);
      expect(next, ['4', '1', '2', '3', '9', '8']);
    });
  });

  group('Scheduled backup day logic', () {
    DateTime next(BackupPlan p, DateTime last) => ScheduledBackup.nextRun(p, last.millisecondsSinceEpoch, now: last);

    test('day 31 never skips a short month', () {
      const plan = BackupPlan(freq: 2, day: 31, hour: 21, minute: 0);
      expect(next(plan, DateTime(2026, 3, 31, 21)), DateTime(2026, 4, 30, 21)); // April has 30
      expect(next(plan, DateTime(2026, 4, 30, 21)), DateTime(2026, 5, 31, 21));
      expect(next(plan, DateTime(2027, 1, 31, 21)), DateTime(2027, 2, 28, 21)); // not a leap year
      expect(next(plan, DateTime(2028, 1, 31, 21)), DateTime(2028, 2, 29, 21)); // leap year
    });

    test('day 30 and day 15 behave', () {
      expect(next(const BackupPlan(freq: 2, day: 30, hour: 8), DateTime(2027, 1, 30, 8)), DateTime(2027, 2, 28, 8));
      expect(next(const BackupPlan(freq: 2, day: 15, hour: 8), DateTime(2026, 11, 15, 8)), DateTime(2026, 12, 15, 8));
    });

    test('weekly lands on the chosen weekday and daily on the next day', () {
      final w = next(const BackupPlan(freq: 1, weekday: DateTime.friday, hour: 7, minute: 30), DateTime(2026, 11, 25, 10)); // a Wednesday
      expect(w, DateTime(2026, 11, 27, 7, 30));
      expect(w.weekday, DateTime.friday);
      expect(next(const BackupPlan(freq: 0, hour: 21), DateTime(2026, 11, 25, 22)), DateTime(2026, 11, 26, 21));
    });

    test('catch-up: due once the slot has passed', () {
      const plan = BackupPlan(freq: 2, day: 31, hour: 21);
      final last = DateTime(2026, 3, 31, 21).millisecondsSinceEpoch;
      expect(ScheduledBackup.nextRun(plan, last, now: DateTime(2026, 4, 30, 22)).isAfter(DateTime(2026, 4, 30, 22)), isFalse);
    });
  });

  group('Notification feed', () {
    test('keeps only the latest 100 and counts unread', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      for (var i = 0; i < 130; i++) {
        await Inbox.add(p, type: 'info', title: 'n$i', body: 'x');
      }
      final items = Inbox.items(p);
      expect(items.length, 100);
      expect(items.first.title, 'n129'); // newest first
      expect(Inbox.unread(p), 100);
      await Inbox.markAllRead(p);
      expect(Inbox.unread(p), 0);
    });

    test('amounts in a note are rebuilt when shown', () {
      Money.configure('PKR', 0);
      expect(InboxItem.showAmounts('Spent ${InboxItem.amount(125000)} today'), 'Spent PKR 1,250 today');
      Money.configure('PKR', 0, hide: true);
      expect(InboxItem.showAmounts('Spent ${InboxItem.amount(125000)} today'), 'Spent **** today');
      Money.configure('PKR', 0);
    });
  });

  test('PDF report is created for a period', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final db = memoryDb();
    addTearDown(db.close);
    await seedIfEmpty(db);
    final acc = (await db.select(db.accounts).get()).first.id;
    await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 45000, date: DateTime(2026, 11, 3), note: const Value('Lunch')));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 0, accountId: acc, amount: 900000, date: DateTime(2026, 11, 1)));
    final bytes = await ReportService.build(db, DateTimeRange(start: DateTime(2026, 11, 1), end: DateTime(2026, 11, 30)), periodLabel: 'November 2026');
    expect(bytes.length, greaterThan(2000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}

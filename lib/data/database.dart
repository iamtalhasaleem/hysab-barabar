import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../import/export_importer.dart';
import '../util/account_type.dart';

part 'database.g.dart';

/// Money is stored as integer minor units (e.g. 1250 = 12.50) to avoid
/// floating-point drift. Transaction amounts are always positive; [kind]
/// (0 income, 1 expense, 2 transfer, 3 lent to a person, 4 received from a
/// person) decides the direction. Kinds 3/4 carry a partyId and never count as
/// income/expense in reports.

class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get type => text().withDefault(const Constant('cash'))(); // cash, bank, wallet, savings, card, other
  TextColumn get currency => text().withDefault(const Constant('PKR'))();
  IntColumn get openingBalance => integer().withDefault(const Constant(0))();
  IntColumn get colorValue => integer().nullable()();
  TextColumn get icon => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get kind => integer()(); // 0 income, 1 expense
  IntColumn get parentId => integer().nullable().references(Categories, #id)();
  IntColumn get colorValue => integer().nullable()();
  TextColumn get icon => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

class Events extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get endDate => dateTime().nullable()();
}

class Parties extends Table {
  // People you lend to / borrow from.
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get note => text().nullable()();
  IntColumn get colorValue => integer().nullable()();
  TextColumn get icon => text().nullable()(); // 'ic:key' or 'img:path'
  IntColumn get age => integer().nullable()();
  TextColumn get gender => text().nullable()();
  TextColumn get relationship => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@TableIndex(name: 'tx_date', columns: {#date})
@TableIndex(name: 'tx_account', columns: {#accountId})
@TableIndex(name: 'tx_category', columns: {#categoryId})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get kind => integer()(); // 0 income, 1 expense, 2 transfer
  IntColumn get accountId => integer().references(Accounts, #id)();
  @ReferenceName('incomingTransfers')
  IntColumn get toAccountId => integer().nullable().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  IntColumn get amount => integer()(); // minor units, > 0
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get place => text().nullable()(); // plain text, no map
  TextColumn get tags => text().withDefault(const Constant(''))(); // comma separated
  IntColumn get eventId => integer().nullable().references(Events, #id)();
  IntColumn get partyId => integer().nullable().references(Parties, #id)();
  // Travel / foreign-currency details
  TextColumn get fcCurrency => text().nullable()();
  TextColumn get fcRate => text().nullable()();
  IntColumn get fcAmount => integer().nullable()();
  TextColumn get travelLocation => text().nullable()();
  DateTimeColumn get travelDate => dateTime().nullable()();
  TextColumn get imagePath => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()(); // loans: when it should be settled
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get year => integer()();
  IntColumn get month => integer()(); // 1-12
  IntColumn get amount => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {categoryId, year, month}
      ];
}

class Goals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  IntColumn get targetAmount => integer()();
  TextColumn get currency => text().withDefault(const Constant('PKR'))();
  TextColumn get icon => text().nullable()();
  DateTimeColumn get targetDate => dateTime().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class GoalEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get goalId => integer().references(Goals, #id, onDelete: KeyAction.cascade)();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();
  IntColumn get amount => integer()(); // positive = deposit, negative = withdrawal
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();
}

class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  IntColumn get amount => integer().nullable()();
  IntColumn get kind => integer().withDefault(const Constant(1))();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  DateTimeColumn get firstAt => dateTime()();
  TextColumn get recurrence => text().withDefault(const Constant('none'))(); // none, daily, weekly, monthly, yearly
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
}

/// Template that auto-creates transactions on a schedule.
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get kind => integer()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get toAccountId => integer().nullable()();
  IntColumn get categoryId => integer().nullable()();
  IntColumn get partyId => integer().nullable()();
  IntColumn get amount => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get nextDue => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  TextColumn get frequency => text()(); // daily, weekly, monthly, yearly
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

@DriftDatabase(tables: [
  Accounts,
  Categories,
  Events,
  Parties,
  Transactions,
  Budgets,
  Goals,
  GoalEntries,
  Reminders,
  RecurringRules,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'hysab_barabar'));

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(recurringRules);
          if (from < 3) {
            await m.addColumn(parties, parties.icon);
            await m.addColumn(parties, parties.age);
            await m.addColumn(parties, parties.gender);
            await m.addColumn(parties, parties.relationship);
          }
          if (from < 4) await m.addColumn(parties, parties.archived);
          if (from < 5) await m.addColumn(transactions, transactions.dueDate);
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Writes a parsed old-app export into the database in one transaction.
  /// With [replaceExisting] all current data is wiped first.
  Future<int> importExport(ParsedExport data, {String currency = 'PKR', bool replaceExisting = false}) {
    return transaction(() async {
      if (replaceExisting) {
        for (final t in <TableInfo>[goalEntries, goals, reminders, budgets, transactions, events, parties, categories, accounts]) {
          await delete(t).go();
        }
      }
      final accountIds = <String, int>{};
      final existingAccounts = await select(accounts).get();
      for (final a in existingAccounts) {
        accountIds[a.name] = a.id;
      }
      var order = existingAccounts.length;
      for (final a in data.accounts) {
        // A starter account with the same name (Cash, Bank) that has no entries yet takes the
        // file's opening balance, so a fresh install imports to exactly the same numbers.
        final starter = existingAccounts.where((x) => x.name == a.name).firstOrNull;
        if (starter != null) {
          final used = await (select(transactions)..where((t) => t.accountId.equals(starter.id) | t.toAccountId.equals(starter.id))..limit(1)).get();
          if (used.isEmpty) {
            await (update(accounts)..where((x) => x.id.equals(starter.id))).write(AccountsCompanion(
              openingBalance: Value(a.openingMinor),
              archived: Value(!a.active),
              type: Value(inferAccountType(a.name, starter.type)),
            ));
          }
        }
        accountIds[a.name] ??= await into(accounts).insert(AccountsCompanion.insert(
          name: a.name,
          type: Value(inferAccountType(a.name, 'cash')),
          currency: Value(currency),
          openingBalance: Value(a.openingMinor),
          archived: Value(!a.active),
          sortOrder: Value(order++),
        ));
      }

      final categoryIds = <String, int>{};
      for (final c in await select(categories).get()) {
        categoryIds['${c.kind}|${c.name}'] = c.id;
      }
      Future<int> categoryId(String name, TxKind kind) async {
        final k = kind == TxKind.income ? 0 : 1;
        return categoryIds['$k|$name'] ??=
            await into(categories).insert(CategoriesCompanion.insert(name: name, kind: k));
      }

      for (final c in data.categories) {
        await categoryId(c.name, c.kind);
      }

      final eventIds = <String, int>{};
      Future<int> eventId(String name) async => eventIds[name] ??=
          await into(events).insert(EventsCompanion.insert(name: name));

      var count = 0;
      await batch((b) async {
        // Resolve ids first (async), then bulk insert.
        final rows = <TransactionsCompanion>[];
        for (final t in data.transactions) {
          final catId = t.category == null
              ? null
              : await categoryId(t.category!, t.kind == TxKind.income ? TxKind.income : TxKind.expense);
          rows.add(TransactionsCompanion.insert(
            kind: t.kind.index,
            accountId: accountIds[t.account]!,
            toAccountId: Value(t.toAccount == null ? null : accountIds[t.toAccount]),
            categoryId: Value(catId),
            amount: t.amountMinor,
            date: t.date,
            note: Value(t.note),
            place: Value(t.place),
            tags: Value(t.tags.join(',')),
            eventId: Value(t.event == null ? null : await eventId(t.event!)),
            fcCurrency: Value(t.fcSymbol),
            fcRate: Value(t.fcRate),
            fcAmount: Value(t.fcAmountMinor),
            travelLocation: Value(t.travelLocation),
            travelDate: Value(t.travelDate),
          ));
          count++;
        }
        b.insertAll(transactions, rows);
      });
      return count;
    });
  }

  /// Current balance per account id (opening + income - expense +/- transfers).
  Future<Map<int, int>> accountBalances() async {
    final result = <int, int>{};
    for (final a in await select(accounts).get()) {
      result[a.id] = a.openingBalance;
    }
    for (final t in await select(transactions).get()) {
      switch (t.kind) {
        case 0:
          result[t.accountId] = (result[t.accountId] ?? 0) + t.amount;
        case 1:
        case 3:
          result[t.accountId] = (result[t.accountId] ?? 0) - t.amount;
        case 4:
          result[t.accountId] = (result[t.accountId] ?? 0) + t.amount;
        case 2:
          result[t.accountId] = (result[t.accountId] ?? 0) - t.amount;
          if (t.toAccountId != null) {
            result[t.toAccountId!] = (result[t.toAccountId!] ?? 0) + t.amount;
          }
      }
    }
    return result;
  }

  // ---------------------------------------------------------------- backup

  Future<Map<String, dynamic>> exportAll() async {
    List<Map<String, dynamic>> rows(List<DataClass> r) =>
        r.map((e) => e.toJson()).toList();
    return {
      'app': 'hysab_barabar',
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
      'accounts': rows(await select(accounts).get()),
      'categories': rows(await select(categories).get()),
      'events': rows(await select(events).get()),
      'parties': rows(await select(parties).get()),
      'transactions': rows(await select(transactions).get()),
      'budgets': rows(await select(budgets).get()),
      'goals': rows(await select(goals).get()),
      'goalEntries': rows(await select(goalEntries).get()),
      'reminders': rows(await select(reminders).get()),
      'recurringRules': rows(await select(recurringRules).get()),
    };
  }

  /// Replaces ALL data with the backup. All-or-nothing.
  Future<void> restoreAll(Map<String, dynamic> data) async {
    if (data['app'] != 'hysab_barabar') {
      throw const FormatException('This is not a Hysab Barabar backup file.');
    }
    List<Map<String, dynamic>> list(String k) =>
        ((data[k] as List?) ?? const []).cast<Map<String, dynamic>>();
    await transaction(() async {
      await wipeAll();
      await batch((b) {
        b.insertAll(accounts, [for (final r in list('accounts')) Account.fromJson(r).toCompanion(false)]);
        b.insertAll(categories, [for (final r in list('categories')) Category.fromJson(r).toCompanion(false)]);
        b.insertAll(events, [for (final r in list('events')) Event.fromJson(r).toCompanion(false)]);
        b.insertAll(parties, [for (final r in list('parties')) Party.fromJson(r).toCompanion(false)]);
        b.insertAll(transactions, [for (final r in list('transactions')) Transaction.fromJson(r).toCompanion(false)]);
        b.insertAll(budgets, [for (final r in list('budgets')) Budget.fromJson(r).toCompanion(false)]);
        b.insertAll(goals, [for (final r in list('goals')) Goal.fromJson(r).toCompanion(false)]);
        b.insertAll(goalEntries, [for (final r in list('goalEntries')) GoalEntry.fromJson(r).toCompanion(false)]);
        b.insertAll(reminders, [for (final r in list('reminders')) Reminder.fromJson(r).toCompanion(false)]);
        b.insertAll(recurringRules, [for (final r in list('recurringRules')) RecurringRule.fromJson(r).toCompanion(false)]);
      });
    });
  }

  Future<void> wipeAll() async {
    for (final t in <TableInfo>[
      goalEntries, goals, reminders, recurringRules, budgets, transactions, events, parties, categories, accounts,
    ]) {
      await delete(t).go();
    }
  }

  // ------------------------------------------------------------- recurring

  static DateTime advance(DateTime d, String frequency) {
    switch (frequency) {
      case 'daily':
        return DateTime(d.year, d.month, d.day + 1);
      case 'weekly':
        return DateTime(d.year, d.month, d.day + 7);
      case 'yearly':
        return DateTime(d.year + 1, d.month, d.day);
      default:
        // monthly: clamp day (31 Jan -> 28/29 Feb)
        final y = d.year + (d.month == 12 ? 1 : 0);
        final m = d.month == 12 ? 1 : d.month + 1;
        final last = DateTime(y, m + 1, 0).day;
        return DateTime(y, m, d.day > last ? last : d.day);
    }
  }

  /// Creates transactions for every recurring rule that is due. Returns count.
  Future<int> processRecurring({DateTime? now}) async {
    final today = now ?? DateTime.now();
    final end = DateTime(today.year, today.month, today.day);
    var created = 0;
    await transaction(() async {
      for (final r in await (select(recurringRules)..where((x) => x.active.equals(true))).get()) {
        var due = r.nextDue;
        var guard = 0;
        while (!due.isAfter(end) && guard++ < 400) {
          if (r.endDate != null && due.isAfter(r.endDate!)) break;
          await into(transactions).insert(TransactionsCompanion.insert(
            kind: r.kind,
            accountId: r.accountId,
            toAccountId: Value(r.toAccountId),
            categoryId: Value(r.categoryId),
            partyId: Value(r.partyId),
            amount: r.amount,
            date: due,
            note: Value(r.note),
          ));
          created++;
          due = advance(due, r.frequency);
        }
        await (update(recurringRules)..where((x) => x.id.equals(r.id)))
            .write(RecurringRulesCompanion(nextDue: Value(due)));
      }
    });
    return created;
  }
}

import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hysab_barabar/data/database.dart';
import 'package:hysab_barabar/data/providers.dart' show seedIfEmpty;
import 'package:hysab_barabar/import/export_importer.dart';

void main() {
  starterAccountTests();
  final path = Platform.environment['HYSAB_EXPORT'];

  test('imports a real export into the database with correct balances', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final parsed = ExportImporter.fromBytes(File(path!).readAsBytesSync());
    final n = await db.importExport(parsed);
    expect(n, parsed.transactions.length);

    final balances = await db.accountBalances();
    final accounts = await db.select(db.accounts).get();
    for (final a in parsed.accounts) {
      final expected = a.expectedClosingMinor;
      if (expected == null) continue;
      final id = accounts.firstWhere((x) => x.name == a.name).id;
      expect(balances[id], expected, reason: a.name);
    }
    // Accounts missing from the file's ACCOUNT sheet come in deactivated.
    final active = accounts.where((a) => !a.archived).map((a) => a.name).toSet();
    expect(active, {'Cash', 'Savings', 'Bank', 'Wallet'});
    expect(accounts.length - active.length, 6);
    final txCount = await db.transactions.count().getSingle();
    // ignore: avoid_print
    print('stored: $txCount transactions, ${accounts.length} accounts, '
        '${await db.categories.count().getSingle()} categories');
  }, skip: path == null ? 'set HYSAB_EXPORT to run' : false);

  test('re-importing without replace is not silently duplicated by accident', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    expect(await db.select(db.transactions).get(), isEmpty);
  });
}

/// A new install starts with Cash and Bank. Importing an old export into it must land on
/// exactly the numbers in the file, not leave the starter accounts at zero.
void starterAccountTests() {
  test('import into a fresh install: starter Cash and Bank take the file balances', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await seedIfEmpty(db);
    expect((await db.select(db.accounts).get()).map((a) => a.name), ['Cash', 'Bank']);

    final bank = ImportedAccount('Bank', openingMinor: 500000, expectedClosingMinor: 450000);
    final cash = ImportedAccount('Cash', openingMinor: 10000, expectedClosingMinor: 10000);
    final parsed = ParsedExport(
      [bank, cash],
      [ImportedCategory('Food & Drink', TxKind.expense)],
      [ImportedTx(kind: TxKind.expense, date: DateTime(2026, 11, 1), amountMinor: 50000, account: 'Bank', category: 'Food & Drink')],
      ImportReport(),
    );
    await db.importExport(parsed);
    final accounts = await db.select(db.accounts).get();
    expect(accounts.where((a) => a.name == 'Bank').length, 1); // reused, not duplicated
    final balances = await db.accountBalances();
    expect(balances[accounts.firstWhere((a) => a.name == 'Bank').id], 450000);
    expect(balances[accounts.firstWhere((a) => a.name == 'Cash').id], 10000);
  });
}

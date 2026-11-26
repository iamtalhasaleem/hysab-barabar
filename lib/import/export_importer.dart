import 'dart:typed_data';

import 'xls_reader.dart';

enum TxKind { income, expense, transfer }

/// A transaction in the new app's model. [amountMinor] is always positive
/// (integer minor units, e.g. cents); [kind] decides the direction.
class ImportedTx {
  ImportedTx({
    required this.kind,
    required this.date,
    required this.amountMinor,
    required this.account,
    this.toAccount,
    this.category,
    this.note = '',
    this.tags = const [],
    this.event,
    this.place,
    this.fcRate,
    this.fcSymbol,
    this.fcAmountMinor,
    this.travelLocation,
    this.travelDate,
  });

  final TxKind kind;
  final DateTime date;
  final int amountMinor;
  final String account;
  final String? toAccount;
  final String? category;
  final String note;
  final List<String> tags;
  final String? event;
  final String? place;
  final String? fcRate;
  final String? fcSymbol;
  final int? fcAmountMinor;
  final String? travelLocation;
  final DateTime? travelDate;
}

class ImportedAccount {
  ImportedAccount(this.name, {this.openingMinor = 0, this.expectedClosingMinor});
  final String name;
  int openingMinor;

  /// False for accounts that appear in transactions but are missing from the
  /// file's ACCOUNT sheet: the old app only lists active accounts there.
  bool active = true;

  /// Closing balance stated in the file (used only to verify the import).
  int? expectedClosingMinor;
}

class ImportedCategory {
  ImportedCategory(this.name, this.kind);
  final String name;
  final TxKind kind; // income or expense
}

class ImportReport {
  int rowsRead = 0;
  int incomes = 0;
  int expenses = 0;
  int transfers = 0;
  int orphanTransferRows = 0;
  int skippedRows = 0;
  final List<String> warnings = [];
  final List<String> balanceMismatches = [];

  String summary() => '$rowsRead rows → $incomes income, $expenses expense, '
      '$transfers transfers'
      '${orphanTransferRows > 0 ? ', $orphanTransferRows unmatched transfer rows' : ''}'
      '${skippedRows > 0 ? ', $skippedRows skipped' : ''}';
}

class ParsedExport {
  ParsedExport(this.accounts, this.categories, this.transactions, this.report);
  final List<ImportedAccount> accounts;
  final List<ImportedCategory> categories;
  final List<ImportedTx> transactions;
  final ImportReport report;
}

/// Converts an "Export All" .xls from the old app into [ParsedExport].
class ExportImporter {
  static ParsedExport fromBytes(Uint8List bytes) =>
      fromSheets(XlsReader.read(bytes));

  static ParsedExport fromSheets(List<XlsSheet> sheets) {
    XlsSheet? find(String name) {
      for (final s in sheets) {
        if (s.name.trim().toUpperCase() == name) return s;
      }
      return null;
    }

    final activities = find('ACTIVITIES');
    if (activities == null || activities.rows.isEmpty) {
      throw XlsFormatException(
          'This file has no ACTIVITIES sheet. Please pick an "Export All" file.');
    }
    final report = ImportReport();

    // ---- header lookup so a column reorder or new language doesn't break us
    final header = activities.rows.first.map((h) => h.trim().toLowerCase()).toList();
    int col(String name, int fallback) {
      final i = header.indexOf(name);
      return i >= 0 ? i : fallback;
    }

    final cType = col('voucher type', 0);
    final cDate = col('voucher date', 1);
    final cAmount = col('voucher amount', 2);
    final cDesc = col('description', 3);
    final cCat = col('category name', 4);
    final cAcc = col('account name', 5);
    final cTags = col('tags', 6);
    final cEvent = col('events', 7);
    final cPlace = col('place', 8);
    final cRate = col('travel currency rate', 9);
    final cSym = col('travel currency symbol', 10);
    final cFcAmt = col('travel currency amount', 11);
    final cLoc = col('travel location', 12);
    final cTDate = col('travel date', 13);

    String cell(List<String> r, int i) => i < r.length ? r[i] : '';

    final accounts = <String, ImportedAccount>{};
    final categories = <String, ImportedCategory>{};
    ImportedAccount account(String raw) {
      final name = raw.trim().isEmpty ? 'Cash' : raw.trim();
      return accounts.putIfAbsent(name, () => ImportedAccount(name));
    }

    // ---- ACCOUNT sheet: opening / closing balances
    final accSheet = find('ACCOUNT');
    if (accSheet != null && accSheet.rows.length > 1) {
      for (final r in accSheet.rows.skip(1)) {
        if (cell(r, 0).trim().isEmpty) continue;
        final a = account(cell(r, 0));
        a.openingMinor = _minor(cell(r, 1)) ?? 0;
        a.expectedClosingMinor = _minor(cell(r, 3)) ?? _minor(cell(r, 2));
      }
    }

    // The old app's ACCOUNT sheet lists only ACTIVE accounts. Anything that
    // appears in transactions but not there was deactivated or deleted.
    final listedAccounts = <String>{};
    if (accSheet != null && accSheet.rows.length > 1) {
      for (final r in accSheet.rows.skip(1)) {
        if (cell(r, 0).trim().isNotEmpty) listedAccounts.add(cell(r, 0).trim());
      }
    }

    // ---- CATEGORY sheet only tells us the type of a category
    final catKinds = <String, TxKind>{};
    final catSheet = find('CATEGORY');
    if (catSheet != null) {
      for (final r in catSheet.rows.skip(1)) {
        final name = cell(r, 0).trim();
        if (name.isEmpty) continue;
        catKinds[name] =
            cell(r, 2).trim().toLowerCase() == 'income' ? TxKind.income : TxKind.expense;
      }
    }

    // ---- transactions
    final txs = <ImportedTx>[];
    final pendingTransfers = <String, List<_TransferRow>>{};
    final unmatched = <_TransferRow>[];
    final orderedTransferLegs = <_TransferRow>[];

    for (var i = 1; i < activities.rows.length; i++) {
      final r = activities.rows[i];
      if (r.every((c) => c.trim().isEmpty)) continue;
      report.rowsRead++;

      final type = cell(r, cType).trim().toLowerCase();
      final date = _parseDate(cell(r, cDate));
      final signed = _minor(cell(r, cAmount));
      if (date == null || signed == null || !const ['income', 'expense', 'transfer'].contains(type)) {
        report.skippedRows++;
        report.warnings.add('Row ${i + 1}: could not read type/date/amount, skipped.');
        continue;
      }
      final accName = account(cell(r, cAcc)).name;
      final catName = cell(r, cCat).trim();
      final note = cell(r, cDesc).trim();
      final tags = cell(r, cTags)
          .split(RegExp(r'[,;#]'))
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList();
      String? nz(String s) => s.trim().isEmpty ? null : s.trim();

      ImportedTx build(TxKind kind, int amount, {String? toAccount}) => ImportedTx(
            kind: kind,
            date: date,
            amountMinor: amount,
            account: accName,
            toAccount: toAccount,
            category: kind == TxKind.transfer || catName.isEmpty || catName == 'No Category'
                ? null
                : catName,
            note: note,
            tags: tags,
            event: nz(cell(r, cEvent)),
            place: nz(cell(r, cPlace)),
            fcRate: nz(cell(r, cRate)),
            fcSymbol: nz(cell(r, cSym)),
            fcAmountMinor: (_minor(cell(r, cFcAmt)) ?? 0) == 0 ? null : _minor(cell(r, cFcAmt))!.abs(),
            travelLocation: nz(cell(r, cLoc)),
            travelDate: _parseDate(cell(r, cTDate)),
          );

      if (type == 'transfer') {
        final leg = _TransferRow(txs.length + orderedTransferLegs.length, date, signed, accName, note);
        orderedTransferLegs.add(leg);
        // Match with an earlier opposite-signed leg of the same day and amount.
        final key = '${date.toIso8601String()}|${signed.abs()}';
        final waiting = pendingTransfers[key];
        final partnerIdx = waiting?.indexWhere((w) => (w.signed < 0) != (signed < 0) && w.account != accName) ?? -1;
        if (waiting != null && partnerIdx >= 0) {
          final partner = waiting.removeAt(partnerIdx);
          final from = signed < 0 ? leg : partner;
          final to = signed < 0 ? partner : leg;
          txs.add(ImportedTx(
            kind: TxKind.transfer,
            date: date,
            amountMinor: signed.abs(),
            account: from.account,
            toAccount: to.account,
            note: from.note.isNotEmpty ? from.note : to.note,
          ));
          report.transfers++;
        } else {
          pendingTransfers.putIfAbsent(key, () => []).add(leg);
        }
        continue;
      }

      final kind = type == 'income' ? TxKind.income : TxKind.expense;
      if (catName.isNotEmpty && catName != 'No Category') {
        categories.putIfAbsent(catName.trim(), () => ImportedCategory(catName.trim(), kind));
      }
      txs.add(build(kind, signed.abs()));
      kind == TxKind.income ? report.incomes++ : report.expenses++;
    }

    for (final list in pendingTransfers.values) {
      unmatched.addAll(list);
    }
    for (final u in unmatched) {
      // Keep the money trail: treat a lone leg as income/expense so balances still agree.
      report.orphanTransferRows++;
      txs.add(ImportedTx(
        kind: u.signed < 0 ? TxKind.expense : TxKind.income,
        date: u.date,
        amountMinor: u.signed.abs(),
        account: u.account,
        note: u.note.isEmpty ? 'Unmatched transfer' : '${u.note} (unmatched transfer)',
      ));
      report.warnings.add(
          'Unmatched transfer leg on ${_fmt(u.date)} (${u.account}, ${(u.signed / 100).toStringAsFixed(2)}) imported as ${u.signed < 0 ? "expense" : "income"}.');
    }

    // Order: by date, keep original order within a day.
    final indexed = txs.asMap().entries.toList()
      ..sort((a, b) {
        final c = a.value.date.compareTo(b.value.date);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    final ordered = indexed.map((e) => e.value).toList();

    // Category kinds from the CATEGORY sheet win over what a row implied.
    for (final c in categories.values.toList()) {
      final k = catKinds[c.name];
      if (k != null && k != c.kind) {
        categories[c.name] = ImportedCategory(c.name, k);
      }
    }

    if (listedAccounts.isNotEmpty) {
      for (final a in accounts.values) {
        if (!listedAccounts.contains(a.name)) a.active = false;
      }
    }

    // ---- verify balances against the ACCOUNT sheet
    final computed = <String, int>{for (final a in accounts.values) a.name: a.openingMinor};
    for (final t in ordered) {
      switch (t.kind) {
        case TxKind.income:
          computed[t.account] = (computed[t.account] ?? 0) + t.amountMinor;
        case TxKind.expense:
          computed[t.account] = (computed[t.account] ?? 0) - t.amountMinor;
        case TxKind.transfer:
          computed[t.account] = (computed[t.account] ?? 0) - t.amountMinor;
          computed[t.toAccount!] = (computed[t.toAccount!] ?? 0) + t.amountMinor;
      }
    }
    for (final a in accounts.values) {
      final expected = a.expectedClosingMinor;
      if (expected != null && expected != computed[a.name]) {
        report.balanceMismatches.add(
            '${a.name}: file says ${(expected / 100).toStringAsFixed(2)}, computed ${((computed[a.name] ?? 0) / 100).toStringAsFixed(2)}');
      }
    }

    return ParsedExport(accounts.values.toList(), categories.values.toList(), ordered, report);
  }

  /// "1234.5" -> 123450. Returns null when not a number.
  static int? _minor(String s) {
    final t = s.trim().replaceAll(',', '');
    if (t.isEmpty) return null;
    final v = double.tryParse(t);
    return v == null ? null : (v * 100).round();
  }

  /// dd/MM/yyyy -> DateTime (local midnight). Also accepts yyyy-MM-dd.
  static DateTime? _parseDate(String s) {
    final t = s.trim();
    if (t.isEmpty) return null;
    final a = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})$').firstMatch(t);
    if (a != null) {
      return _valid(int.parse(a[3]!), int.parse(a[2]!), int.parse(a[1]!));
    }
    final b = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t);
    if (b != null) {
      return _valid(int.parse(b[1]!), int.parse(b[2]!), int.parse(b[3]!));
    }
    return null;
  }

  static DateTime? _valid(int y, int m, int d) {
    final dt = DateTime(y, m, d);
    return dt.year == y && dt.month == m && dt.day == d ? dt : null;
  }

  static String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _TransferRow {
  _TransferRow(this.order, this.date, this.signed, this.account, this.note);
  final int order;
  final DateTime date;
  final int signed;
  final String account;
  final String note;
}

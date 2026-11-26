import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show DateTimeRange;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/database.dart';
import '../data/providers.dart' show computeBalances;
import '../util/format.dart';

/// What to put in the report.
class ReportOptions {
  const ReportOptions({this.categories = true, this.budgets = true, this.accounts = true, this.people = true, this.goals = true, this.transactions = true});
  final bool categories;
  final bool budgets;
  final bool accounts;
  final bool people;
  final bool goals;
  final bool transactions;
}

/// Who the report is for (shown at the top).
class ReportProfile {
  const ReportProfile({this.name = '', this.age = 0, this.gender = '', this.occupation = '', this.avatarPath});
  final String name;
  final int age;
  final String gender;
  final String occupation;
  final String? avatarPath;
}

/// Builds a PDF report of your money for a chosen period.
class ReportService {
  static const _teal = PdfColor.fromInt(0xFF2E9A93);
  static const _blue = PdfColor.fromInt(0xFF5870C8);
  static const _income = PdfColor.fromInt(0xFF3FA37B);
  static const _expense = PdfColor.fromInt(0xFFD96B6B);
  static const _ink = PdfColor.fromInt(0xFF1F2D30);
  static const _grey = PdfColor.fromInt(0xFF6B7A80);
  static const _soft = PdfColor.fromInt(0xFFEAF3F3);
  static const _line = PdfColor.fromInt(0xFFD5E2E3);

  static String _money(int minor, {bool sign = false}) {
    final neg = minor < 0;
    final abs = minor.abs();
    final body = Money.decimals <= 0 ? NumberFormat.decimalPattern().format((abs / 100).round()) : NumberFormat.decimalPatternDigits(decimalDigits: 2).format(abs / 100);
    return '${neg ? '-' : (sign && minor > 0 ? '+' : '')}$body';
  }

  static Future<Uint8List> build(
    AppDatabase db,
    DateTimeRange range, {
    required String periodLabel,
    ReportOptions options = const ReportOptions(),
    ReportProfile profile = const ReportProfile(),
  }) async {
    final start = DateTime(range.start.year, range.start.month, range.start.day);
    final endDay = DateTime(range.end.year, range.end.month, range.end.day);
    final endExclusive = endDay.add(const Duration(days: 1));

    final accounts = await db.select(db.accounts).get();
    final categories = await db.select(db.categories).get();
    final parties = await db.select(db.parties).get();
    final allTxs = await db.select(db.transactions).get();
    final budgets = await db.select(db.budgets).get();
    final goals = await db.select(db.goals).get();
    final goalEntries = await db.select(db.goalEntries).get();

    final txs = allTxs.where((t) => !t.date.isBefore(start) && t.date.isBefore(endExclusive)).toList()..sort((a, b) => a.date.compareTo(b.date));
    String catName(int? id) => categories.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? 'Uncategorised';
    String accName(int? id) => accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? '';
    String partyName(int? id) => parties.where((p) => p.id == id).map((p) => p.name).firstOrNull ?? '';

    final income = txs.where((t) => t.kind == 0).fold<int>(0, (s, t) => s + t.amount);
    final expense = txs.where((t) => t.kind == 1).fold<int>(0, (s, t) => s + t.amount);
    final net = income - expense;
    final activeAccounts = accounts.where((a) => !a.archived).toList();
    final balStart = computeBalances(accounts, allTxs, before: start);
    final balEnd = computeBalances(accounts, allTxs, before: endExclusive);
    final openingTotal = activeAccounts.fold<int>(0, (s, a) => s + (balStart[a.id] ?? 0));
    final closingTotal = activeAccounts.fold<int>(0, (s, a) => s + (balEnd[a.id] ?? 0));
    final days = endDay.difference(start).inDays + 1;

    final regular = pw.Font.ttf(await rootBundle.load('assets/google_fonts/Poppins-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/google_fonts/Poppins-SemiBold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold), title: 'Hysab Barabar report', author: profile.name.isEmpty ? 'Hysab Barabar' : profile.name);

    pw.MemoryImage? logo;
    try {
      logo = pw.MemoryImage((await rootBundle.load('assets/icon/icon_full.png')).buffer.asUint8List());
    } catch (_) {}
    pw.MemoryImage? avatar;
    try {
      final path = profile.avatarPath;
      if (path != null && File(path).existsSync()) avatar = pw.MemoryImage(await File(path).readAsBytes());
    } catch (_) {}

    pw.TextStyle t(double size, {PdfColor color = _ink, bool b = false}) => pw.TextStyle(fontSize: size, color: color, fontWeight: b ? pw.FontWeight.bold : pw.FontWeight.normal);

    pw.Widget heading(String text) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 20, bottom: 9),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(children: [
              pw.Container(width: 4, height: 16, decoration: const pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.all(pw.Radius.circular(2)))),
              pw.SizedBox(width: 8),
              pw.Text(text, style: t(13.5, b: true)),
            ]),
            pw.SizedBox(height: 5),
            pw.Container(height: 0.6, color: _line),
          ]),
        );

    pw.Widget stat(String label, String value, PdfColor color) => pw.Expanded(
          child: pw.Container(
            height: 58,
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(10), border: pw.Border.all(color: _line, width: 0.6)),
            child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(label, style: t(8.5, color: _grey), maxLines: 1),
              pw.SizedBox(height: 4),
              pw.Text(value, style: t(14, color: color, b: true), maxLines: 1),
            ]),
          ),
        );

    // Equal-width cards with an even gap between them.
    pw.Widget statRow(List<pw.Widget> cards) => pw.Row(children: [
          for (var i = 0; i < cards.length; i++) ...[if (i > 0) pw.SizedBox(width: 10), cards[i]],
        ]);

    pw.Widget bar(double ratio, PdfColor color) {
      final f = (ratio.clamp(0.0, 1.0) * 100).round();
      return pw.Row(children: [
        if (f > 0) pw.Expanded(flex: f, child: pw.Container(height: 6, decoration: pw.BoxDecoration(color: color, borderRadius: pw.BorderRadius.circular(3)))),
        if (f < 100) pw.Expanded(flex: 100 - f, child: pw.Container(height: 6, decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(3)))),
      ]);
    }

    /// Table with a coloured header; every column but the first is centred.
    pw.Widget table(List<String> headers, List<List<String>> rows, {Map<int, pw.TableColumnWidth>? widths, Set<int> leftColumns = const {0}}) {
      final align = {for (var i = 0; i < headers.length; i++) i: leftColumns.contains(i) ? pw.Alignment.centerLeft : pw.Alignment.center};
      return pw.TableHelper.fromTextArray(
        headers: headers,
        data: rows,
        headerStyle: t(8.5, color: PdfColors.white, b: true),
        cellStyle: t(8.5),
        headerDecoration: const pw.BoxDecoration(color: _teal),
        oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF3F9F9)),
        border: pw.TableBorder(bottom: const pw.BorderSide(color: _line, width: 0.5), horizontalInside: const pw.BorderSide(color: _line, width: 0.3)),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        columnWidths: widths,
        cellAlignments: align,
        headerAlignments: align,
      );
    }

    // Spending / earning by category with a share bar.
    pw.Widget byCategory(String title, int kind, int total, PdfColor color) {
      final sums = <int?, int>{};
      final counts = <int?, int>{};
      for (final x in txs.where((x) => x.kind == kind)) {
        sums.update(x.categoryId, (v) => v + x.amount, ifAbsent: () => x.amount);
        counts.update(x.categoryId, (v) => v + 1, ifAbsent: () => 1);
      }
      final list = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      if (list.isEmpty) return pw.SizedBox();
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        heading(title),
        for (final e in list.take(15))
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 7),
            child: pw.Column(children: [
              pw.Row(children: [
                pw.Expanded(child: pw.Text(catName(e.key), style: t(9.5, b: true))),
                pw.SizedBox(width: 70, child: pw.Text('${counts[e.key]} entries', textAlign: pw.TextAlign.center, style: t(8.5, color: _grey))),
                pw.SizedBox(width: 80, child: pw.Text(_money(e.value), textAlign: pw.TextAlign.right, style: t(9.5, b: true, color: color))),
                pw.SizedBox(width: 40, child: pw.Text('${total == 0 ? 0 : (e.value * 100 / total).round()}%', textAlign: pw.TextAlign.right, style: t(9, color: _grey))),
              ]),
              pw.SizedBox(height: 3),
              bar(total == 0 ? 0 : e.value / total, color),
            ]),
          ),
      ]);
    }

    final details = [
      if (profile.age > 0) '${profile.age} yrs',
      if (profile.gender.isNotEmpty) profile.gender,
      if (profile.occupation.isNotEmpty) profile.occupation,
    ].join('  ·  ');

    final content = <pw.Widget>[
      // Title banner: the report on the left, whose report it is on the right.
      pw.Container(
        padding: const pw.EdgeInsets.all(18),
        decoration: pw.BoxDecoration(
          borderRadius: pw.BorderRadius.circular(16),
          gradient: const pw.LinearGradient(colors: [_teal, _blue], begin: pw.Alignment.topLeft, end: pw.Alignment.bottomRight),
        ),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (logo != null) ...[
            pw.Container(width: 46, height: 46, child: pw.ClipRRect(horizontalRadius: 12, verticalRadius: 12, child: pw.Image(logo, fit: pw.BoxFit.cover))),
            pw.SizedBox(width: 12),
          ],
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('Hysab Barabar', style: t(10, color: PdfColors.white)),
              pw.SizedBox(height: 2),
              pw.Text('Money report', style: t(22, color: PdfColors.white, b: true)),
              pw.SizedBox(height: 4),
              pw.Text(periodLabel, style: t(10.5, color: PdfColors.white)),
            ]),
          ),
          pw.Container(
            width: 170,
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                  pw.Text(profile.name.trim().isEmpty ? 'Your report' : profile.name.trim(), style: t(11.5, color: PdfColors.white, b: true), maxLines: 1, textAlign: pw.TextAlign.right),
                  if (details.isNotEmpty) pw.Text(details, style: t(8.5, color: const PdfColor.fromInt(0xFFE6F2F2)), maxLines: 2, textAlign: pw.TextAlign.right),
                ]),
              ),
              pw.SizedBox(width: 10),
              pw.Container(
                width: 40,
                height: 40,
                decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.white, width: 1.5)),
                child: avatar != null
                    ? pw.ClipOval(child: pw.Image(avatar, fit: pw.BoxFit.cover))
                    : pw.Center(child: pw.Text(profile.name.trim().isEmpty ? '?' : profile.name.trim()[0].toUpperCase(), style: t(16, color: PdfColors.white, b: true))),
              ),
            ]),
          ),
        ]),
      ),
      pw.SizedBox(height: 6),
      pw.Text('Generated ${DateFormat('d MMM yyyy, h:mm a').format(DateTime.now())}   ·   Amounts in ${Money.code}', style: t(8.5, color: _grey)),
      heading('Summary'),
      statRow([stat('Income', _money(income), _income), stat('Expenses', _money(expense), _expense), stat('Net', _money(net, sign: true), net >= 0 ? _income : _expense)]),
      pw.SizedBox(height: 10),
      statRow([
        stat('Opening balance', _money(openingTotal), _blue),
        stat('Closing balance', _money(closingTotal), _blue),
        stat('Change in balance', _money(closingTotal - openingTotal, sign: true), closingTotal >= openingTotal ? _income : _expense),
      ]),
      pw.SizedBox(height: 6),
      pw.Text('Balances are for your active accounts.', style: t(8.5, color: _grey)),
      pw.SizedBox(height: 6),
      pw.Text(
        [
          '${txs.length} entries in ${days == 1 ? '1 day' : '$days days'}.',
          if (income > 0) 'You kept ${((income - expense) * 100 / income).round()}% of what you earned.',
          if (expense > 0) 'On average you spent ${_money((expense / days).round())} a day.',
        ].join('  '),
        style: t(9, color: _grey),
      ),
    ];

    // Month by month when the period covers more than one month.
    final monthly = <DateTime, List<int>>{};
    for (final x in txs.where((x) => x.kind == 0 || x.kind == 1)) {
      final m = DateTime(x.date.year, x.date.month);
      final row = monthly.putIfAbsent(m, () => [0, 0]);
      if (x.kind == 0) row[0] += x.amount;
      if (x.kind == 1) row[1] += x.amount;
    }
    if (monthly.length > 1) {
      final keys = monthly.keys.toList()..sort();
      content.addAll([
        heading('Month by month'),
        table(['Month', 'Income', 'Expenses', 'Net'], [for (final k in keys) [DateFormat('MMM yyyy').format(k), _money(monthly[k]![0]), _money(monthly[k]![1]), _money(monthly[k]![0] - monthly[k]![1], sign: true)]]),
      ]);
    }

    if (options.categories) {
      content.addAll([byCategory('Where the money went', 1, expense, _expense), byCategory('Where the money came from', 0, income, _income)]);
    }

    if (options.budgets) {
      final inRange = budgets.where((b) {
        final m = DateTime(b.year, b.month);
        return b.amount > 0 && !m.isBefore(DateTime(start.year, start.month)) && !m.isAfter(DateTime(endDay.year, endDay.month));
      }).toList()
        ..sort((a, b) => (b.year * 12 + b.month).compareTo(a.year * 12 + a.month));
      if (inRange.isNotEmpty) {
        final rows = <List<String>>[];
        for (final b in inRange.take(120)) {
          final spent = allTxs.where((x) => x.kind == 1 && x.categoryId == b.categoryId && x.date.year == b.year && x.date.month == b.month).fold<int>(0, (s, x) => s + x.amount);
          rows.add([DateFormat('MMM yyyy').format(DateTime(b.year, b.month)), catName(b.categoryId), _money(b.amount), _money(spent), '${(spent / b.amount * 100).round()}%']);
        }
        content.addAll([heading('Budgets'), table(['Month', 'Category', 'Limit', 'Spent', 'Used'], rows, leftColumns: {0, 1})]);
      }
    }

    if (options.accounts && activeAccounts.isNotEmpty) {
      content.addAll([
        heading('Active accounts'),
        table(
          ['Account', 'Type', 'Opening', 'Closing', 'Change'],
          [
            for (final a in activeAccounts) [a.name, a.type, _money(balStart[a.id] ?? 0), _money(balEnd[a.id] ?? 0), _money((balEnd[a.id] ?? 0) - (balStart[a.id] ?? 0), sign: true)],
            ['Total', '', _money(openingTotal), _money(closingTotal), _money(closingTotal - openingTotal, sign: true)],
          ],
        ),
      ]);
    }

    if (options.people) {
      final lent = <int, int>{};
      final received = <int, int>{};
      for (final x in txs.where((x) => (x.kind == 3 || x.kind == 4) && x.partyId != null)) {
        (x.kind == 3 ? lent : received).update(x.partyId!, (v) => v + x.amount, ifAbsent: () => x.amount);
      }
      final overall = <int, int>{};
      for (final x in allTxs.where((x) => x.date.isBefore(endExclusive) && x.partyId != null)) {
        if (x.kind == 3) overall.update(x.partyId!, (v) => v + x.amount, ifAbsent: () => x.amount);
        if (x.kind == 4) overall.update(x.partyId!, (v) => v - x.amount, ifAbsent: () => -x.amount);
      }
      final ids = {...lent.keys, ...received.keys}.toList()..sort((a, b) => partyName(a).compareTo(partyName(b)));
      if (ids.isNotEmpty) {
        content.addAll([
          heading('People and loans'),
          table(
            ['Person', 'Lent', 'Received', 'Balance now'],
            [for (final id in ids) [partyName(id), _money(lent[id] ?? 0), _money(received[id] ?? 0), (overall[id] ?? 0) == 0 ? 'Settled' : '${_money((overall[id] ?? 0).abs())} ${(overall[id] ?? 0) > 0 ? 'owes you' : 'you owe'}']],
          ),
        ]);
      }
    }

    if (options.goals && goals.isNotEmpty) {
      content.addAll([
        heading('Savings goals'),
        table(
          ['Goal', 'Saved', 'Target', 'Progress'],
          [
            for (final g in goals)
              () {
                final saved = goalEntries.where((e) => e.goalId == g.id && e.date.isBefore(endExclusive)).fold<int>(0, (s, e) => s + e.amount);
                return [g.title, _money(saved), _money(g.targetAmount), '${g.targetAmount <= 0 ? 0 : (saved * 100 / g.targetAmount).round()}%'];
              }(),
          ],
        ),
      ]);
    }

    // The full list always starts on a fresh page.
    if (options.transactions && txs.isNotEmpty) {
      const kinds = ['Income', 'Expense', 'Transfer', 'Lent', 'Received'];
      final shown = txs.length > 5000 ? txs.sublist(txs.length - 5000) : txs;
      content.addAll([
        pw.NewPage(),
        heading('All transactions (${txs.length})'),
        table(
          ['Date', 'Type', 'Category / person', 'Account', 'Note', 'Amount'],
          [
            for (final x in shown)
              [
                DateFormat('dd MMM yy').format(x.date),
                kinds[x.kind.clamp(0, 4)],
                x.kind >= 3 ? partyName(x.partyId) : (x.kind == 2 ? 'To ${accName(x.toAccountId)}' : catName(x.categoryId)),
                accName(x.accountId),
                x.note.replaceAll('\n', ' '),
                _money(x.kind == 1 || x.kind == 3 ? -x.amount : x.amount, sign: x.kind == 0 || x.kind == 4),
              ],
          ],
          widths: {
            0: const pw.FixedColumnWidth(58),
            1: const pw.FixedColumnWidth(50),
            2: const pw.FlexColumnWidth(2),
            3: const pw.FlexColumnWidth(1.5),
            4: const pw.FlexColumnWidth(2.2),
            5: const pw.FixedColumnWidth(68),
          },
          leftColumns: {4},
        ),
        if (txs.length > shown.length) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text('Showing the latest ${shown.length} of ${txs.length}. Choose a shorter period to see them all.', style: t(8.5, color: _grey))),
      ]);
    }

    final owner = profile.name.trim();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 34),
      // Every page after the first carries a running header.
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              padding: const pw.EdgeInsets.only(bottom: 6),
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _teal, width: 1.2))),
              child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                pw.Text('Hysab Barabar', style: t(9, color: _teal, b: true)),
                pw.Text('Money report  ·  $periodLabel', style: t(8.5, color: _grey)),
              ]),
            ),
      footer: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6))),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(owner.isEmpty ? 'Hysab Barabar  ·  private, offline money tracker' : '$owner  ·  Hysab Barabar', style: t(8, color: _grey)),
          pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: t(8, color: _grey)),
        ]),
      ),
      build: (ctx) => content,
    ));
    return doc.save();
  }
}

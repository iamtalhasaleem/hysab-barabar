import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../data/database.dart';

class BackupResult {
  BackupResult(this.ok, this.message);
  final bool ok;
  final String message;
}

/// Local backup/restore and Excel export. Nothing leaves the device unless the
/// user picks a destination (a folder, Drive, WhatsApp, …) themselves.
class BackupService {
  static String _stamp() => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  /// Writes a full backup (JSON) to a location the user picks.
  static Future<BackupResult> backup(AppDatabase db) async {
    try {
      final data = await db.exportAll();
      final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent(' ').convert(data)));
      final saved = await FilePicker.saveFile(
        fileName: 'hysab_barabar_backup_${_stamp()}.json',
        bytes: bytes,
        mimeType: 'application/json',
        dialogTitle: 'Save backup',
      );
      if (saved == null) return BackupResult(false, 'Backup cancelled.');
      return BackupResult(true, 'Backup saved.');
    } catch (e) {
      return BackupResult(false, 'Backup failed: $e');
    }
  }

  /// Backup via the system share sheet (Drive, WhatsApp, email…).
  static Future<BackupResult> shareBackup(AppDatabase db) async {
    try {
      final file = await _tempFile('hysab_barabar_backup_${_stamp()}.json', utf8.encode(jsonEncode(await db.exportAll())));
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Hysab Barabar backup'));
      return BackupResult(true, 'Backup shared.');
    } catch (e) {
      return BackupResult(false, 'Could not share backup: $e');
    }
  }

  /// Replaces ALL data with a backup file. Caller must confirm first.
  static Future<BackupResult> restore(AppDatabase db) async {
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || file.path == null) return BackupResult(false, 'Restore cancelled.');
      final text = await File(file.path!).readAsString();
      final data = jsonDecode(text);
      if (data is! Map<String, dynamic>) throw const FormatException('Not a backup file.');
      await db.restoreAll(data);
      return BackupResult(true, 'Backup restored.');
    } on FormatException catch (e) {
      return BackupResult(false, e.message);
    } catch (e) {
      return BackupResult(false, 'Restore failed, nothing was changed: $e');
    }
  }

  /// Excel workbook with the same sheets/columns as the old app's export.
  static Future<BackupResult> exportExcel(AppDatabase db) async {
    try {
      final accounts = await db.select(db.accounts).get();
      final categories = await db.select(db.categories).get();
      final events = await db.select(db.events).get();
      final parties = await db.select(db.parties).get();
      final txs = await (db.select(db.transactions)..orderBy([(t) => OrderingTerm.asc(t.date), (t) => OrderingTerm.asc(t.id)])).get();
      String acc(int? id) => accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? '';
      String cat(int? id) => categories.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? '';
      String ev(int? id) => events.where((e) => e.id == id).map((e) => e.name).firstOrNull ?? '';
      String party(int? id) => parties.where((e) => e.id == id).map((e) => e.name).firstOrNull ?? '';
      String d(DateTime? v) => v == null ? '' : DateFormat('dd/MM/yyyy').format(v);
      String money(int minor) => (minor / 100).toStringAsFixed(1);

      final excel = Excel.createExcel();
      final act = excel['ACTIVITIES'];
      act.appendRow([
        for (final h in const [
          'Voucher Type', 'Voucher Date', 'Voucher Amount', 'Description', 'Category Name', 'Account Name', 'Tags', 'Events',
          'Place', 'Travel Currency Rate', 'Travel Currency Symbol', 'Travel Currency Amount', 'Travel Location', 'Travel Date',
        ])
          TextCellValue(h),
      ]);
      void row(String type, DateTime date, int signed, Transaction t, String account, String category) {
        act.appendRow([
          TextCellValue(type),
          TextCellValue(d(date)),
          TextCellValue(money(signed)),
          TextCellValue(t.note),
          TextCellValue(category),
          TextCellValue(account),
          TextCellValue(t.tags),
          TextCellValue(ev(t.eventId)),
          TextCellValue(t.place ?? ''),
          TextCellValue(t.fcRate ?? ''),
          TextCellValue(t.fcCurrency ?? ''),
          TextCellValue(t.fcAmount == null ? '0.0' : money(t.fcAmount!)),
          TextCellValue(t.travelLocation ?? ''),
          TextCellValue(d(t.travelDate)),
        ]);
      }

      for (final t in txs) {
        switch (t.kind) {
          case 0:
            row('Income', t.date, t.amount, t, acc(t.accountId), cat(t.categoryId));
          case 1:
            row('Expense', t.date, -t.amount, t, acc(t.accountId), cat(t.categoryId));
          case 2:
            row('Transfer', t.date, -t.amount, t, acc(t.accountId), 'No Category');
            row('Transfer', t.date, t.amount, t, acc(t.toAccountId), 'No Category');
          case 3:
            row('Expense', t.date, -t.amount, t, acc(t.accountId), 'Lent to ${party(t.partyId)}');
          case 4:
            row('Income', t.date, t.amount, t, acc(t.accountId), 'Received from ${party(t.partyId)}');
        }
      }

      // Balances
      final bal = <int, int>{for (final a in accounts) a.id: a.openingBalance};
      for (final t in txs) {
        switch (t.kind) {
          case 0 || 4:
            bal.update(t.accountId, (v) => v + t.amount);
          case 1 || 3:
            bal.update(t.accountId, (v) => v - t.amount);
          case 2:
            bal.update(t.accountId, (v) => v - t.amount);
            if (t.toAccountId != null) bal.update(t.toAccountId!, (v) => v + t.amount);
        }
      }
      final accSheet = excel['ACCOUNT'];
      accSheet.appendRow([TextCellValue('Title'), TextCellValue('Opening Balance'), TextCellValue('Balance Amount'), TextCellValue('Closing Balance')]);
      for (final a in accounts) {
        accSheet.appendRow([TextCellValue(a.name), TextCellValue(money(a.openingBalance)), TextCellValue(money(bal[a.id] ?? 0)), TextCellValue(money(bal[a.id] ?? 0))]);
      }
      final catSheet = excel['CATEGORY'];
      catSheet.appendRow([TextCellValue('Title'), TextCellValue('Balance Amount'), TextCellValue('Category Type')]);
      for (final c in categories) {
        final total = txs.where((t) => t.categoryId == c.id).fold<int>(0, (s, t) => s + t.amount);
        catSheet.appendRow([TextCellValue(c.name), TextCellValue(money(total)), TextCellValue(c.kind == 0 ? 'Income' : 'Expense')]);
      }
      excel.delete('Sheet1');

      final out = excel.encode();
      if (out == null) return BackupResult(false, 'Could not create the Excel file.');
      final file = await _tempFile('Hysab_Barabar_Export_${_stamp()}.xlsx', out);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Hysab Barabar export'));
      return BackupResult(true, 'Export ready.');
    } catch (e) {
      return BackupResult(false, 'Export failed: $e');
    }
  }

  /// Saves a copy of all data into the app's own backup folder (keeps the newest 5).
  /// Returns the file, or null if it could not be written.
  static Future<File?> autoBackup(AppDatabase db) async {
    try {
      final base = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(base.path, 'backups'));
      await dir.create(recursive: true);
      final file = File(p.join(dir.path, 'auto_backup_${_stamp()}.json'));
      await file.writeAsString(jsonEncode(await db.exportAll()), flush: true);
      final all = dir.listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('auto_backup_')).toList()..sort((a, b) => b.path.compareTo(a.path));
      for (final old in all.skip(5)) {
        try {
          await old.delete();
        } catch (_) {}
      }
      return file;
    } catch (_) {
      return null;
    }
  }

  /// All transactions as a CSV file, shared through the system share sheet.
  static Future<BackupResult> exportCsv(AppDatabase db) async {
    try {
      final accounts = await db.select(db.accounts).get();
      final categories = await db.select(db.categories).get();
      final parties = await db.select(db.parties).get();
      final txs = await (db.select(db.transactions)..orderBy([(t) => OrderingTerm.asc(t.date), (t) => OrderingTerm.asc(t.id)])).get();
      String acc(int? id) => accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? '';
      String cat(int? id) => categories.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? '';
      String party(int? id) => parties.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? '';
      String q(String v) => '"${v.replaceAll('"', '""')}"';
      const kinds = ['Income', 'Expense', 'Transfer', 'Lent', 'Received'];
      final buf = StringBuffer('Date,Type,Amount,Account,To account,Category,Person,Note,Tags,Place\n');
      for (final t in txs) {
        buf.writeln([
          DateFormat('yyyy-MM-dd').format(t.date),
          kinds[t.kind.clamp(0, 4)],
          (t.amount / 100).toStringAsFixed(2),
          q(acc(t.accountId)),
          q(acc(t.toAccountId)),
          q(cat(t.categoryId)),
          q(party(t.partyId)),
          q(t.note),
          q(t.tags),
          q(t.place ?? ''),
        ].join(','));
      }
      final file = await _tempFile('Hysab_Barabar_${_stamp()}.csv', utf8.encode(buf.toString()));
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Hysab Barabar transactions'));
      return BackupResult(true, 'CSV ready.');
    } catch (e) {
      return BackupResult(false, 'Export failed: $e');
    }
  }

  static Future<File> _tempFile(String name, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final f = File(p.join(dir.path, name));
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }
}

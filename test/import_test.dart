import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hysab_barabar/import/export_importer.dart';
import 'package:hysab_barabar/import/xls_reader.dart';

/// Point HYSAB_EXPORT at a real "Export All" .xls to run the integration test.
/// (The file holds private financial data, so it is never copied into the repo.)
void main() {
  final path = Platform.environment['HYSAB_EXPORT'];

  test('rejects non-xls input with a clear error', () {
    expect(() => XlsReader.read(Uint8List.fromList(List.filled(1024, 1))),
        throwsA(isA<XlsFormatException>()));
  });

  test('imports a real export and balances match', () {
    final bytes = File(path!).readAsBytesSync();
    final sheets = XlsReader.read(bytes);
    // ignore: avoid_print
    print('sheets: ${sheets.map((s) => '${s.name}(${s.rows.length})').join(', ')}');
    final result = ExportImporter.fromBytes(bytes);
    // ignore: avoid_print
    print(result.report.summary());
    // ignore: avoid_print
    print('accounts: ${result.accounts.map((a) => a.name).toList()}');
    // ignore: avoid_print
    print('categories: ${result.categories.length}');
    for (final w in result.report.warnings.take(10)) {
      // ignore: avoid_print
      print('warning: $w');
    }
    // ignore: avoid_print
    print('balance mismatches: ${result.report.balanceMismatches}');
    expect(result.report.skippedRows, 0);
    expect(result.report.balanceMismatches, isEmpty);
  }, skip: path == null ? 'set HYSAB_EXPORT to run' : false);
}

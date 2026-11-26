import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../import/export_importer.dart';
import '../import/xls_reader.dart';
import '../ui/kit.dart';

/// Lets users bring their data over from the old Hysab Kytab "Export All" file.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  ParsedExport? _parsed;
  String? _fileName;
  String? _error;
  bool _busy = false;
  bool _replace = false;
  String? _done;

  Future<void> _pick() async {
    setState(() {
      _error = null;
      _done = null;
    });
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null) return;
      final path = file.path;
      if (path == null) throw XlsFormatException('Could not read the selected file.');
      setState(() => _busy = true);
      final bytes = await File(path).readAsBytes();
      final parsed = ExportImporter.fromBytes(bytes);
      if (!mounted) return;
      setState(() {
        _parsed = parsed;
        _fileName = file.name;
      });
    } on XlsFormatException catch (e) {
      setState(() {
        _parsed = null;
        _error = e.message;
      });
    } catch (e) {
      setState(() {
        _parsed = null;
        _error = 'Something went wrong reading that file: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final parsed = _parsed!;
    if (_replace) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace all data?'),
          content: const Text('Everything currently in the app will be deleted before importing.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Replace')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      final n = await ref.read(dbProvider).importExport(parsed, replaceExisting: _replace);
      if (!mounted) return;
      setState(() {
        _done = 'Imported $n transactions. Your data is ready.';
        _parsed = null;
      });
    } catch (e) {
      setState(() => _error = 'Import failed, nothing was changed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _parsed;
    return PageScaffold(
      title: 'Import old data',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('From Hysab Kytab', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'In the old app, export all your data (Excel / .xls). Then choose that file here. '
                    'Accounts, categories and transactions are converted automatically; transfers are matched up for you.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _pick,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: Text(_fileName == null ? 'Choose export file' : 'Choose a different file'),
                  ),
                ],
              ),
            ),
          ),
          if (_busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
              ),
            ),
          if (_done != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const Icon(Icons.check_circle_rounded, color: Colors.green),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_done!)),
                  ]),
                ),
              ),
            ),
          if (p != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_fileName ?? '', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 10),
                    Text(p.report.summary()),
                    const SizedBox(height: 6),
                    Text('${p.accounts.length} accounts · ${p.categories.length} categories'),
                    if (p.report.balanceMismatches.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text('Balance differences vs the file:', style: Theme.of(context).textTheme.labelLarge),
                      for (final m in p.report.balanceMismatches) Text('• $m'),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text('✓ Balances match the file.'),
                      ),
                    if (p.report.warnings.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text('Notes', style: Theme.of(context).textTheme.labelLarge),
                      for (final w in p.report.warnings.take(5)) Text('• $w', style: Theme.of(context).textTheme.bodySmall),
                      if (p.report.warnings.length > 5) Text('…and ${p.report.warnings.length - 5} more'),
                    ],
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Replace existing data'),
                      subtitle: const Text('Off: add to what is already in the app'),
                      value: _replace,
                      onChanged: (v) => setState(() => _replace = v),
                    ),
                    const SizedBox(height: 6),
                    FilledButton(
                      onPressed: _busy ? null : _import,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      child: Text('Import ${formatCount(p.transactions.length)} transactions'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String formatCount(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

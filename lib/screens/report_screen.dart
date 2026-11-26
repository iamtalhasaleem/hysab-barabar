import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/providers.dart';
import '../data/settings.dart';
import '../services/report_service.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../ui/picker.dart';
import '../ui/tour.dart';
import 'report_viewer_screen.dart';

/// Create a PDF report for a day, a month, a year, or any dates you pick.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  // Same idea as Insights: pick an interval, then the period inside it.
  static const _labels = ['Month', 'Quarter', 'Half year', 'Year', 'All time', 'Custom'];
  int _interval = 0; // index into _labels
  DateTime? _selected; // start of the chosen period
  DateTime? _customStart;
  DateTime? _customEnd;
  bool _categories = true;
  bool _budgets = true;
  bool _accounts = true;
  bool _people = true;
  bool _goals = true;
  bool _transactions = true;
  bool _busy = false;

  int get _span => const [1, 3, 6, 12, 0, 0][_interval];

  DateTime _startOf(DateTime d) => switch (_interval) {
        0 => DateTime(d.year, d.month),
        1 => DateTime(d.year, ((d.month - 1) ~/ 3) * 3 + 1),
        2 => DateTime(d.year, d.month <= 6 ? 1 : 7),
        _ => DateTime(d.year),
      };

  DateTime _endOf(DateTime start) => DateTime(start.year, start.month + _span);

  /// All periods from the first transaction up to now, oldest first.
  List<DateTime> _periods() {
    if (_span == 0) return const [];
    final now = DateTime.now();
    final first = ref.read(firstTransactionDateProvider) ?? now;
    final out = <DateTime>[];
    for (var p = _startOf(first); !p.isAfter(now); p = _endOf(p)) {
      out.add(p);
      if (out.length > 400) break;
    }
    return out;
  }

  String _chip(DateTime p) => switch (_interval) {
        0 => DateFormat('MMM yyyy').format(p),
        1 => 'Q${(p.month - 1) ~/ 3 + 1} ${p.year}',
        2 => 'H${p.month <= 6 ? 1 : 2} ${p.year}',
        _ => '${p.year}',
      };

  DateTimeRange _range() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_interval == 4) {
      final first = ref.read(firstTransactionDateProvider) ?? today;
      return DateTimeRange(start: DateTime(first.year, first.month, first.day), end: today);
    }
    if (_interval == 5) {
      final s = _customStart ?? DateTime(now.year, now.month);
      final e = _customEnd ?? today;
      return e.isBefore(s) ? DateTimeRange(start: e, end: s) : DateTimeRange(start: s, end: e);
    }
    final periods = _periods();
    final start = _selected != null && periods.contains(_selected) ? _selected! : _startOf(now);
    final lastDay = DateTime(_endOf(start).year, _endOf(start).month, 0);
    return DateTimeRange(start: start, end: lastDay.isAfter(today) ? today : lastDay);
  }

  String _label(DateTimeRange r) {
    final f = DateFormat('d MMM yyyy');
    switch (_interval) {
      case 0:
        return DateFormat('MMMM yyyy').format(r.start);
      case 1:
      case 2:
        return '${_chip(r.start)}  (${DateFormat('MMM').format(r.start)} to ${DateFormat('MMM').format(DateTime(r.start.year, r.start.month + _span - 1))})';
      case 3:
        return '${r.start.year}';
      case 4:
        return 'All time  (${f.format(r.start)} to ${f.format(r.end)})';
      default:
        return r.start == r.end ? f.format(r.start) : '${f.format(r.start)} to ${f.format(r.end)}';
    }
  }

  Future<void> _pickDate(bool start) async {
    final first = ref.read(firstTransactionDateProvider) ?? DateTime(2000);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final r = _range();
    final initial = start ? r.start : r.end;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(today) ? today : initial,
      firstDate: first.isBefore(DateTime(2000)) ? DateTime(2000) : DateTime(first.year, first.month, first.day),
      lastDate: today,
      helpText: start ? 'Start date' : 'End date',
    );
    if (picked != null) {
      setState(() {
        _customStart = start ? picked : (_customStart ?? r.start);
        _customEnd = start ? (_customEnd ?? r.end) : picked;
      });
    }
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final range = _range();
      final me = ref.read(settingsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50)); // let the spinner draw
      final bytes = await ReportService.build(
        ref.read(dbProvider),
        range,
        periodLabel: _label(range),
        options: ReportOptions(categories: _categories, budgets: _budgets, accounts: _accounts, people: _people, goals: _goals, transactions: _transactions),
        profile: ReportProfile(name: me.name, age: me.age, gender: me.gender, occupation: me.occupation, avatarPath: me.avatarPath),
      );
      if (!mounted) return;
      final name = 'Hysab_Barabar_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
      setState(() => _busy = false);
      await showAppSheet<void>(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.picture_as_pdf_rounded, size: 44, color: AppColors.expense),
            const SizedBox(height: 8),
            Text('Your report is ready', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('${_label(range)}  ·  ${(bytes.length / 1024).round()} KB', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 16),
            GradientButton(
              label: 'Open here in the app',
              icon: Icons.visibility_rounded,
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportViewerScreen(bytes: bytes, fileName: name)));
              },
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 54,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                icon: const Icon(Icons.download_rounded),
                label: const Text('Save to phone'),
                onPressed: () async {
                  final saved = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/pdf', dialogTitle: 'Save report');
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    toast(context, saved == null ? 'Not saved.' : 'Report saved.');
                  }
                },
              ),
            ),
            const SizedBox(height: 10),
            const SizedBox(height: 10),
            SizedBox(
              height: 54,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Share or open in another app'),
                onPressed: () async {
                  final dir = await getTemporaryDirectory();
                  final f = File(p.join(dir.path, name));
                  await f.writeAsBytes(bytes, flush: true);
                  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Hysab Barabar report'));
                },
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, 'Could not create the report: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final range = _range();
    Widget toggle(String title, IconData icon, bool value, ValueChanged<bool> on) => SwitchListTile(
          secondary: Icon(icon, color: scheme.primary),
          title: Text(title),
          value: value,
          onChanged: on,
          dense: true,
        );

    return PageScaffold(
      title: 'Reports',
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _busy
              ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator()))
              : KeyedSubtree(key: TourTargets.reportCreate, child: GradientButton(label: 'CREATE PDF', icon: Icons.picture_as_pdf_rounded, onPressed: _create)),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const SectionTitle('Period'),
          KeyedSubtree(
            key: TourTargets.reportPeriod,
            child: Column(
              children: [
                for (var row = 0; row < 2; row++)
                  Padding(
                    padding: EdgeInsets.only(bottom: row == 0 ? 8 : 0),
                    child: Row(
                      children: [
                        for (var c = 0; c < 3; c++) ...[
                          if (c > 0) const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _interval = row * 3 + c;
                                _selected = null;
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  gradient: _interval == row * 3 + c ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
                                  color: _interval == row * 3 + c ? null : scheme.primary.withValues(alpha: 0.09),
                                  border: Border.all(color: _interval == row * 3 + c ? Colors.transparent : scheme.outlineVariant),
                                ),
                                child: Center(child: Text(_labels[row * 3 + c], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: _interval == row * 3 + c ? Colors.white : scheme.onSurface))),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (_span > 0)
            Builder(builder: (context) {
              final periods = _periods();
              final sel = periods.indexOf(_selected != null && periods.contains(_selected) ? _selected! : _startOf(DateTime.now()));
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  height: 44,
                  child: CenteredStrip(
                    selectedIndex: sel < 0 ? periods.length - 1 : sel,
                    itemExtent: _interval == 0 ? 104 : 92,
                    itemCount: periods.length,
                    itemBuilder: (context, i) {
                      final on = i == (sel < 0 ? periods.length - 1 : sel);
                      return GestureDetector(
                        onTap: () => setState(() => _selected = periods[i]),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.only(right: 8, top: 2, bottom: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: on ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
                            color: on ? null : scheme.primary.withValues(alpha: 0.09),
                            border: Border.all(color: on ? Colors.transparent : scheme.outlineVariant),
                          ),
                          child: Center(child: Text(_chip(periods[i]), maxLines: 1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: on ? Colors.white : scheme.onSurface))),
                        ),
                      );
                    },
                  ),
                ),
              );
            }),
          if (_interval == 5) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: PickerField(label: 'Start date', value: DateFormat('d MMM yyyy').format(range.start), icon: Icons.event_rounded, onTap: () => _pickDate(true))),
                const SizedBox(width: 10),
                Expanded(child: PickerField(label: 'End date', value: DateFormat('d MMM yyyy').format(range.end), icon: Icons.event_available_rounded, onTap: () => _pickDate(false))),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ToneCard(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.event_note_rounded, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_label(range), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                ],
              ),
            ),
          ),
          const SectionTitle('Include'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Column(
              children: [
                const ListTile(dense: true, leading: Icon(Icons.dashboard_rounded, color: AppColors.teal), title: Text('Summary (always)')),
                toggle('Spending and income by category', Icons.donut_large_rounded, _categories, (v) => setState(() => _categories = v)),
                toggle('Budgets', Icons.savings_rounded, _budgets, (v) => setState(() => _budgets = v)),
                toggle('Account balances', Icons.account_balance_wallet_rounded, _accounts, (v) => setState(() => _accounts = v)),
                toggle('People and loans', Icons.people_alt_rounded, _people, (v) => setState(() => _people = v)),
                toggle('Savings goals', Icons.flag_rounded, _goals, (v) => setState(() => _goals = v)),
                toggle('Every transaction', Icons.receipt_long_rounded, _transactions, (v) => setState(() => _transactions = v)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('The report is made on your phone and is never uploaded. Amounts are shown in full, even while the lock hides them in the app.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

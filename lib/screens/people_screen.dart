import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/balance_card.dart';
import '../ui/kit.dart';
import '../ui/privacy.dart';
import '../ui/tour.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'accounts_screen.dart' show GroupHeader;
import 'history_screen.dart' show YearHeader, MonthHeader, nestedGuide;
import 'person_edit_screen.dart';
import 'widgets.dart';

/// People you lend to or borrow from.
class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key, this.onMenu, this.tourKeys = false});

  /// Attach the app-tour keys (only one copy of the screen may).
  final bool tourKeys;

  /// Set when shown as a bottom-bar tab (shows a menu button instead of back).
  final VoidCallback? onMenu;

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  int? _year; // null = all time
  int? _month;
  bool _showActive = true;
  bool _showInactive = false;

  Widget _chip(String text, bool sel, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.only(right: 8, top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: sel ? 0 : 0.45)),
          ),
          child: Center(child: Text(text, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: sel ? AppColors.tealDeep : Colors.white))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final all = (ref.watch(transactionsProvider).value ?? const <Transaction>[]).where((t) => t.partyId != null && (t.kind == 3 || t.kind == 4)).toList();
    final years = <int>{for (final t in all) t.date.year}.toList()..sort((a, b) => b.compareTo(a));
    final period = all.where((t) => (_year == null || t.date.year == _year) && (_month == null || t.date.month == _month)).toList();

    // Balances for the chosen period: lent adds, received takes away.
    final balances = <int, int>{};
    var lent = 0;
    var received = 0;
    for (final t in period) {
      if (t.kind == 3) {
        balances.update(t.partyId!, (v) => v + t.amount, ifAbsent: () => t.amount);
        lent += t.amount;
      } else {
        balances.update(t.partyId!, (v) => v - t.amount, ifAbsent: () => -t.amount);
        received += t.amount;
      }
    }
    final owedToMe = balances.values.where((v) => v > 0).fold<int>(0, (s, v) => s + v);
    final iOwe = balances.values.where((v) => v < 0).fold<int>(0, (s, v) => s + v.abs());
    final active = parties.where((p) => !p.archived).toList();
    final inactive = parties.where((p) => p.archived).toList();
    final filtered = _year != null;

    Widget tile(Party p) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Opacity(
            opacity: p.archived ? 0.6 : 1,
            child: ToneCard(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonDetailScreen(partyId: p.id))),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        VisualAvatar(name: p.name, stored: p.icon, fallbackIcon: p.icon == null ? Icons.person_rounded : null, colorValue: p.colorValue ?? 0xFFC7B5E6, seed: p.id),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                              if ((p.relationship ?? '').isNotEmpty) Text(p.relationship!, style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                        _balanceText(balances[p.id] ?? 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    Widget section(String title, IconData icon, Color tone, List<Party> list, bool open, VoidCallback onTap) => Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: tone.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(28), border: Border.all(color: tone.withValues(alpha: 0.28))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GroupHeader(title: title, count: list.length, icon: icon, color: tone, open: open, onTap: onTap),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: !open
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: list.isEmpty ? const Padding(padding: EdgeInsets.all(14), child: Center(child: Text('Nobody here.'))) : Column(children: [for (final p in list) tile(p)]),
                      ),
              ),
            ],
          ),
        );

    return PageScaffold(
      title: 'People',
      showBack: widget.onMenu == null,
      leading: widget.onMenu == null ? null : HeaderIcon(icon: Icons.menu_rounded, onTap: widget.onMenu!),
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          children: [
            SizedBox(
              height: 42,
              child: CenteredStrip(
                selectedIndex: _year == null ? 0 : (years.indexOf(_year!) + 1).clamp(0, years.length),
                itemExtent: 84,
                itemCount: years.length + 1,
                itemBuilder: (context, i) => i == 0
                    ? _chip('All', _year == null, () => setState(() {
                          _year = null;
                          _month = null;
                        }))
                    : _chip('${years[i - 1]}', _year == years[i - 1], () => setState(() {
                          _year = years[i - 1];
                          _month = null;
                        })),
              ),
            ),
            if (filtered)
              SizedBox(
                height: 42,
                child: CenteredStrip(
                  selectedIndex: _month ?? 0,
                  itemExtent: 118,
                  itemCount: 13,
                  itemBuilder: (context, i) => i == 0
                      ? _chip('All months', _month == null, () => setState(() => _month = null))
                      : _chip(DateFormat('MMMM').format(DateTime(2000, i)), _month == i, () => setState(() => _month = i)),
                ),
              ),
          ],
        ),
      ),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: KeyedSubtree(key: TourTargets.peopleAdd, child: GradientButton(label: 'ADD PERSON', icon: Icons.add_rounded, onPressed: () => editParty(context, ref, null))),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          PeopleSummaryCard(key: widget.tourKeys ? TourTargets.peopleCard : null, owedToMe: owedToMe, iOwe: iOwe, lent: lent, received: received, periodLabel: filtered ? (_month == null ? '$_year' : '${DateFormat('MMMM').format(DateTime(2000, _month!))} $_year') : 'All time'),
          const SizedBox(height: 16),
          if (parties.isEmpty)
            const SizedBox(height: 280, child: EmptyState(icon: Icons.people_alt_rounded, title: 'No people yet', message: 'Add someone to track money you lend or borrow.'))
          else ...[
            section('Active', Icons.check_circle_rounded, AppColors.teal, active, _showActive, () => setState(() => _showActive = !_showActive)),
            if (inactive.isNotEmpty) ...[
              const SizedBox(height: 14),
              section('Deactivated', Icons.pause_circle_rounded, AppColors.expense, inactive, _showInactive, () => setState(() => _showInactive = !_showInactive)),
            ],
          ],
        ],
      ),
    );
  }

  static Widget _balanceText(int b) {
    if (b == 0) return const Text('Settled');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(formatMoney(b.abs()), style: TextStyle(fontWeight: FontWeight.w700, color: Money.hidden ? null : (b > 0 ? AppColors.income : AppColors.expense))),
        Text(b > 0 ? 'owes you' : 'you owe', style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

/// "You will get" and "You owe" (and what was lent and received) in the same
/// gradient card style as the Home accounts card, with the lock to hide amounts.
class PeopleSummaryCard extends ConsumerWidget {
  const PeopleSummaryCard({super.key, required this.owedToMe, required this.iOwe, required this.lent, required this.received, required this.periodLabel});
  final int owedToMe;
  final int iOwe;
  final int lent;
  final int received;
  final String periodLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(settingsProvider.select((s) => s.hideBalances));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? const [Color(0xFF1F5E5B), Color(0xFF34457F)] : const [Color(0xFF2E9A93), Color(0xFF5870C8)];
    Widget tile(String label, IconData icon, int value, Color tint, {double size = 19}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 15, color: Money.hidden ? Colors.white70 : tint),
                    const SizedBox(width: 4),
                    Text(label, style: TextStyle(color: Money.hidden ? Colors.white70 : tint, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(fit: BoxFit.scaleDown, child: Text(formatMoney(value, withCode: false), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size))),
              ],
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.32), blurRadius: 24, offset: const Offset(0, 12))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(top: -50, right: -40, child: _blob(160, 0.10)),
            Positioned(bottom: -60, left: -40, child: _blob(170, 0.07)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 44),
                      Expanded(
                        child: Column(
                          children: [
                            const Text('Money with people', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 14)),
                            Text(periodLabel, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ],
                        ),
                      ),
                      GlassRoundButton(
                        tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                        icon: hidden ? Icons.lock_rounded : Icons.lock_open_rounded,
                        onTap: () => togglePrivacy(context, ref),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      tile('You will get', Icons.south_west_rounded, owedToMe, const Color(0xFFA8F0CB)),
                      const SizedBox(width: 10),
                      tile('You owe', Icons.north_east_rounded, iOwe, const Color(0xFFFFB9B9)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      tile('Lent', Icons.call_made_rounded, lent, Colors.white, size: 16),
                      const SizedBox(width: 10),
                      tile('Received', Icons.call_received_rounded, received, Colors.white, size: 16),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(double s, double a) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: a)));
}

/// One person: their balance and a history you can filter by year and month,
/// grouped year > month > day like the main History.
class PersonDetailScreen extends ConsumerStatefulWidget {
  const PersonDetailScreen({super.key, required this.partyId});
  final int partyId;

  @override
  ConsumerState<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends ConsumerState<PersonDetailScreen> {
  int? _year; // null = all years
  int? _month; // null = all months
  final Set<int> _openYears = {};
  final Set<DateTime> _openMonths = {};
  final Set<DateTime> _openDays = {};
  bool _seeded = false;

  Widget _chip(String text, bool sel, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.only(right: 8, top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: sel ? 0 : 0.45)),
          ),
          child: Center(child: Text(text, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: sel ? AppColors.tealDeep : Colors.white))),
        ),
      );

  Future<void> _toggleActive(Party party) async {
    final turningOff = !party.archived;
    final ok = await confirm(
      context,
      turningOff ? 'Deactivate ${party.name}?' : 'Activate ${party.name}?',
      turningOff ? 'They will be hidden when you add entries. Their history is kept.' : 'They will show up again.',
      action: turningOff ? 'Deactivate' : 'Activate',
    );
    if (!ok || !mounted) return;
    final db = ref.read(dbProvider);
    await (db.update(db.parties)..where((x) => x.id.equals(party.id))).write(PartiesCompanion(archived: Value(turningOff)));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final party = (ref.watch(partiesProvider).value ?? const <Party>[]).where((p) => p.id == widget.partyId).firstOrNull;
    final all = (ref.watch(transactionsProvider).value ?? const <Transaction>[]).where((t) => t.partyId == widget.partyId).toList();
    final balance = ref.watch(partyBalancesProvider)[widget.partyId] ?? 0;
    if (party == null) return const Scaffold(body: SizedBox());

    final years = <int>{for (final t in all) t.date.year}.toList()..sort((a, b) => b.compareTo(a));
    final txs = all.where((t) => (_year == null || t.date.year == _year) && (_month == null || t.date.month == _month)).toList();

    // year > month > day, newest first
    final months = <DateTime, List<Transaction>>{};
    for (final t in txs) {
      months.putIfAbsent(DateTime(t.date.year, t.date.month), () => []).add(t);
    }
    final monthKeys = months.keys.toList();
    final yearMap = <int, List<DateTime>>{};
    for (final m in monthKeys) {
      yearMap.putIfAbsent(m.year, () => []).add(m);
    }
    if (!_seeded && monthKeys.isNotEmpty) {
      _seeded = true;
      _openYears.add(monthKeys.first.year);
      _openMonths.add(monthKeys.first);
    }
    final dayGroups = <DateTime, List<List<Transaction>>>{};
    for (final m in monthKeys) {
      final byDay = <DateTime, List<Transaction>>{};
      for (final t in months[m]!) {
        byDay.putIfAbsent(DateTime(t.date.year, t.date.month, t.date.day), () => []).add(t);
      }
      dayGroups[m] = byDay.values.toList();
    }
    final allDays = <DateTime>[for (final m in monthKeys) ...CollapsibleDayGroups.daysOf(months[m]!)];
    final allOpen = yearMap.keys.every(_openYears.contains) && monthKeys.every(_openMonths.contains) && allDays.every(_openDays.contains);

    final rows = <Widget Function()>[];
    for (final y in yearMap.keys) {
      final yOpen = _openYears.contains(y);
      final yCount = yearMap[y]!.fold<int>(0, (a, m) => a + months[m]!.length);
      rows.add(() => YearHeader(year: y, count: yCount, open: yOpen, onTap: () => setState(() => _openYears.contains(y) ? _openYears.remove(y) : _openYears.add(y))));
      if (!yOpen) continue;
      for (final m in yearMap[y]!) {
        final mOpen = _openMonths.contains(m);
        rows.add(() => nestedGuide(context, 1, MonthHeader(month: m, txs: months[m]!, open: mOpen, onTap: () => setState(() => _openMonths.contains(m) ? _openMonths.remove(m) : _openMonths.add(m)))));
        if (!mOpen) continue;
        for (final dayTxs in dayGroups[m]!) {
          rows.add(() => nestedGuide(
                context,
                2,
                CollapsibleDayGroups(
                  txs: dayTxs,
                  expanded: _openDays,
                  onToggle: (d) => setState(() {
                    if (!_openDays.remove(d)) _openDays.add(d);
                  }),
                ),
              ));
        }
      }
    }

    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final upcoming = all.where((t) => t.dueDate != null && !t.dueDate!.isBefore(today)).map((t) => t.dueDate!).toList()..sort();
    final subtitle = [
      if (balance != 0 && upcoming.isNotEmpty) 'Next due ${DateFormat('d MMM').format(upcoming.first)}',if ((party.relationship ?? '').isNotEmpty) party.relationship!, if (party.age != null) '${party.age} yrs', if ((party.gender ?? '').isNotEmpty) party.gender!].join(' · ');

    return PageScaffold(
      title: party.name,
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          children: [
            SizedBox(
              height: 42,
              child: CenteredStrip(
                selectedIndex: _year == null ? 0 : (years.indexOf(_year!) + 1).clamp(0, years.length),
                itemExtent: 84,
                itemCount: years.length + 1,
                itemBuilder: (context, i) => i == 0
                    ? _chip('All', _year == null, () => setState(() {
                          _year = null;
                          _month = null;
                        }))
                    : _chip('${years[i - 1]}', _year == years[i - 1], () => setState(() {
                          _year = years[i - 1];
                          _month = null;
                          _seeded = false;
                        })),
              ),
            ),
            if (_year != null)
              SizedBox(
                height: 42,
                child: CenteredStrip(
                  selectedIndex: _month ?? 0,
                  itemExtent: 118,
                  itemCount: 13,
                  itemBuilder: (context, i) => i == 0
                      ? _chip('All months', _month == null, () => setState(() => _month = null))
                      : _chip(DateFormat('MMMM').format(DateTime(2000, i)), _month == i, () => setState(() => _month = i)),
                ),
              ),
          ],
        ),
      ),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 54,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                    onPressed: () => _toggleActive(party),
                    icon: Icon(party.archived ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded),
                    label: Text(party.archived ? 'Activate' : 'Deactivate'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: GradientButton(label: 'Edit', icon: Icons.edit_rounded, onPressed: () => editParty(context, ref, party))),
            ],
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Sheen(
                  light: true,
                  child: _PersonCard(party: party, subtitle: subtitle, balance: balance),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 18, 0, 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('History', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                      if (txs.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => setState(() {
                            if (allOpen) {
                              _openYears.clear();
                              _openMonths.clear();
                              _openDays.clear();
                            } else {
                              _openYears.addAll(yearMap.keys);
                              _openMonths.addAll(monthKeys);
                              _openDays.addAll(allDays);
                            }
                          }),
                          icon: Icon(allOpen ? Icons.unfold_less_rounded : Icons.unfold_more_rounded, size: 18),
                          label: Text(allOpen ? 'Hide all' : 'View all'),
                        ),
                    ],
                  ),
                ),
                if (txs.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No entries'))),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.builder(itemCount: rows.length, itemBuilder: (context, i) => rows[i]()),
          ),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.party, required this.subtitle, required this.balance});
  final Party party;
  final String subtitle;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? const [Color(0xFF1F5E5B), Color(0xFF34457F)] : const [Color(0xFF2E9A93), Color(0xFF5870C8)];
    final tint = balance == 0 ? Colors.white : (balance > 0 ? const Color(0xFFA8F0CB) : const Color(0xFFFFB9B9));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.32), blurRadius: 24, offset: const Offset(0, 12))],
      ),
      child: Row(
        children: [
          VisualAvatar(name: party.name, stored: party.icon, fallbackIcon: party.icon == null ? Icons.person_rounded : null, colorValue: party.colorValue ?? 0xFFC7B5E6, seed: party.id, size: 56),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(balance == 0 ? 'All settled up' : (balance > 0 ? '${party.name} owes you' : 'You owe ${party.name}'), style: const TextStyle(color: Colors.white70, fontSize: 13.5)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatMoney(balance.abs()), style: TextStyle(color: Money.hidden ? Colors.white : tint, fontSize: 24, fontWeight: FontWeight.w800)),
                ),
                if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Create/edit a person on a full page. Returns the id when saved.
Future<int?> editParty(BuildContext context, WidgetRef ref, Party? party) {
  return Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => PersonEditScreen(party: party)));
}

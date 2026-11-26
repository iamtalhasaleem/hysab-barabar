import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/category_order.dart';
import '../data/database.dart';
import '../services/budget_alerts.dart';
import '../services/notifications.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../services/images.dart';
import '../theme/app_theme.dart';
import '../ui/calculator.dart';
import '../ui/kit.dart';
import '../ui/tour.dart';
import '../util/account_type.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'widgets.dart' show KindToggle;
import 'people_screen.dart';

/// Add or edit a transaction. Kinds: 1 expense, 0 income, 2 transfer, 3/4 people.
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.existing,
    this.initialKind = 1,
    this.initialAccountId,
    this.initialToAccountId,
    this.initialPartyId,
    this.initialEventId,
    this.asCopy = false,
    this.autofocus = true,
  });

  /// Focus the amount box on open (the app tour turns this off so the keyboard stays away).
  final bool autofocus;

  /// Start from [existing] but save as a new transaction dated today.
  final bool asCopy;
  final Transaction? existing;
  final int initialKind;
  final int? initialAccountId;
  final int? initialToAccountId;
  final int? initialPartyId;
  final int? initialEventId;

  @override
  ConsumerState<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  late int _tab; // 1 expense, 0 income, 2 transfer, 5 people
  int _peopleKind = 3; // 3 lent, 4 received
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _place = TextEditingController();
  // Selection lives in notifiers so tapping an account only rebuilds the account tiles,
  // not the whole form (that was what made it feel jerky).
  final _accountSel = ValueNotifier<int?>(null);
  final _toAccountSel = ValueNotifier<int?>(null);
  int? get _accountId => _accountSel.value;
  set _accountId(int? v) => _accountSel.value = v;
  int? get _toAccountId => _toAccountSel.value;
  set _toAccountId(int? v) => _toAccountSel.value = v;
  int? _categoryId;
  int? _partyId;
  String? _receipt;
  late DateTime _date;
  bool _showDetails = false;
  bool _saving = false;

  bool get _editing => widget.existing != null && !widget.asCopy;
  DateTime? _due;
  bool _presetDone = false;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    final k = t?.kind ?? widget.initialKind;
    _tab = k >= 3 ? 5 : k;
    if (k >= 3) _peopleKind = k;
    _date = (t == null || widget.asCopy) ? DateTime.now() : t.date;
    _due = widget.asCopy ? null : t?.dueDate;
    _accountId = t?.accountId ?? widget.initialAccountId;
    _toAccountId = t?.toAccountId ?? widget.initialToAccountId;
    _partyId = t?.partyId ?? widget.initialPartyId;
    if (t != null) {
      _amount.text = _plain(t.amount);
      _note.text = t.note;
      _place.text = t.place ?? '';
      _categoryId = t.categoryId;
      _receipt = t.imagePath;
      _showDetails = t.note.isNotEmpty || (t.place ?? '').isNotEmpty || t.imagePath != null || t.dueDate != null;
    }
    if (k >= 3) _showDetails = true; // loans: the due date lives in the details
  }

  static String _plain(int minor) {
    final v = minor / 100;
    return v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _place.dispose();
    _accountSel.dispose();
    _toAccountSel.dispose();
    super.dispose();
  }

  int get _kind => _tab == 5 ? _peopleKind : _tab;

  Color get _accent => switch (_tab) {
        0 => AppColors.income,
        1 => AppColors.expense,
        2 => AppColors.transfer,
        _ => AppColors.people,
      };

  Future<void> _save() async {
    final amount = parseMinor(_amount.text);
    String? error;
    if (amount == null || amount <= 0) {
      error = 'Enter an amount greater than zero.';
    } else if (_accountId == null) {
      error = 'Choose an account.';
    } else if (_tab == 2 && _toAccountId == null) {
      error = 'Choose the account to transfer to.';
    } else if (_tab == 2 && _toAccountId == _accountId) {
      error = 'Pick two different accounts for a transfer.';
    } else if (_tab == 5 && _partyId == null) {
      error = 'Choose a person.';
    }
    if (error != null) {
      toast(context, error);
      return;
    }
    setState(() => _saving = true);
    final db = ref.read(dbProvider);
    final place = _place.text.trim();
    final isPeople = _tab == 5;
    final companion = TransactionsCompanion(
      kind: Value(_kind),
      accountId: Value(_accountId!),
      toAccountId: Value(_tab == 2 ? _toAccountId : null),
      categoryId: Value(_tab == 2 || isPeople ? null : _categoryId),
      partyId: Value(isPeople ? _partyId : null),
      amount: Value(amount!),
      date: Value(_date),
      note: Value(_note.text.trim()),
      place: Value(place.isEmpty ? null : place),
      imagePath: Value(_receipt),
      dueDate: Value(isPeople ? _due : null),
      // Event links only come from the event screen; editing keeps whatever was there.
      eventId: widget.existing == null && widget.initialEventId != null ? Value(widget.initialEventId) : const Value.absent(),
    );
    final existing = widget.asCopy ? null : widget.existing;
    int savedId;
    if (existing == null) {
      savedId = await db.into(db.transactions).insert(companion);
    } else {
      await (db.update(db.transactions)..where((t) => t.id.equals(existing.id))).write(companion);
      savedId = existing.id;
    }
    // Remember what you used last, warn about budgets, and set the loan reminder.
    final prefs = ref.read(prefsProvider);
    ref.read(settingsProvider.notifier).update((x) => x.copyWith(
          lastAccountId: _accountId,
          lastExpenseCat: _tab == 1 ? (_categoryId ?? x.lastExpenseCat) : x.lastExpenseCat,
          lastIncomeCat: _tab == 0 ? (_categoryId ?? x.lastIncomeCat) : x.lastIncomeCat,
        ));
    if (_tab == 1) if (prefs != null) await BudgetAlerts.check(db, prefs, categoryId: _categoryId, date: _date);
    if (isPeople) {
      if (_due != null) {
        final name = (await (db.select(db.parties)..where((p) => p.id.equals(_partyId!))).getSingleOrNull())?.name ?? 'someone';
        await ReminderService.instance.scheduleLoanDue(
          savedId,
          _peopleKind == 3 ? 'Loan due: $name' : 'Repayment due: $name',
          _peopleKind == 3 ? '$name was due to pay you back today.' : 'You were due to pay $name back today.',
          _due!,
        );
      } else {
        await ReminderService.instance.cancelLoan(savedId);
      }
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete transaction?', 'This cannot be undone.', action: 'Delete')) return;
    final db = ref.read(dbProvider);
    await (db.delete(db.transactions)..where((t) => t.id.equals(widget.existing!.id))).go();
    await ReminderService.instance.cancelLoan(widget.existing!.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (picked != null) setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  /// Drop [moved] just before [target] and remember the arrangement.
  void _moveCategory(List<Category> shown, int moved, int target) {
    if (moved == target) return;
    HapticFeedback.selectionClick();
    final saved = ref.read(settingsProvider).categoryOrder;
    final next = reorderSaved(saved: saved, shown: [for (final c in shown) c.id], movedId: moved, targetId: target);
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(categoryOrder: next));
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final visible = ref.watch(categoriesProvider).value ?? const <Category>[];
    final hidden = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final parties = (ref.watch(partiesProvider).value ?? const <Party>[]).where((p) => !p.archived || p.id == _partyId).toList();
    final saved = ref.watch(settingsProvider.select((s) => s.categoryOrder));
    final usage = ref.watch(categoryUsageProvider);
    final catKind = _tab == 0 ? 0 : 1;
    var pool = visible.where((c) => c.kind == catKind).toList();
    // When editing, keep the original category selectable even if it is now hidden.
    final selected = hidden.where((c) => c.id == _categoryId).firstOrNull;
    if (selected != null && !pool.any((c) => c.id == selected.id)) pool = [...pool, selected];
    final categories = orderCategories(pool, saved, usage);
    if (_accountId == null && accounts.isNotEmpty) {
      final last = ref.read(settingsProvider).lastAccountId;
      _accountId = accounts.any((a) => a.id == last) ? last : accounts.first.id;
    }
    if (!_presetDone && widget.existing == null && (_tab == 0 || _tab == 1)) {
      _presetDone = true;
      final lastCat = _tab == 1 ? ref.read(settingsProvider).lastExpenseCat : ref.read(settingsProvider).lastIncomeCat;
      if (_categoryId == null && categories.any((c) => c.id == lastCat)) _categoryId = lastCat;
    }
    if (_categoryId != null && _tab != 2 && _tab != 5 && !categories.any((c) => c.id == _categoryId)) _categoryId = null;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          GradientHeader(
            bottomPadding: 18,
            child: Column(
              children: [
                HeaderBar(
                  title: _editing ? 'Edit Transaction' : 'Add Transaction',
                  leading: HeaderIcon(icon: Icons.close_rounded, onTap: () => Navigator.of(context).maybePop()),
                  actions: [if (_editing) HeaderIcon(icon: Icons.delete_outline_rounded, onTap: _delete)],
                ),
                const SizedBox(height: 10),
                KeyedSubtree(key: TourTargets.formType, child: _typeSwitch()),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                _amountCard(),
                if (_tab == 5) ...[
                  const SectionTitle('Loan'),
                  _peopleSection(parties),
                ] else if (_tab != 2) ...[
                  _categoryHeader(categories.length),
                  KeyedSubtree(key: TourTargets.formCategories, child: _categoryGrid(categories)),
                ],
                SectionTitle(_tab == 2 ? 'From account' : 'Select account'),
                KeyedSubtree(key: TourTargets.formAccounts, child: _accountPicker(accounts, _accountSel)),
                if (_tab == 2) ...[
                  const SectionTitle('To account'),
                  _accountPicker(accounts, _toAccountSel),
                ],
                const SizedBox(height: 18),
                KeyedSubtree(
                  key: TourTargets.formDetails,
                  child: OutlinedButton.icon(
                  onPressed: () => setState(() => _showDetails = !_showDetails),
                  icon: Icon(_showDetails ? Icons.expand_less_rounded : Icons.tune_rounded),
                  label: Text(_showDetails ? 'HIDE DETAILS' : 'ADD DETAILS'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                )),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: _showDetails ? _details() : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: KeyedSubtree(
            key: TourTargets.formSave,
            child: GradientButton(
              label: _editing ? 'SAVE CHANGES' : 'FINISH',
              colors: [_accent.withValues(alpha: 0.85), Color.lerp(_accent, AppColors.periwinkle, 0.4)!],
              onPressed: _saving ? null : _save,
            ),
          ),
        ),
      ),
    );
  }

  /// Four equal segments on a glass bar, readable on the light header too.
  Widget _typeSwitch() {
    const tabs = [('Expense', 1), ('Income', 0), ('Transfer', 2), ('Loan', 5)];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          for (final (label, v) in tabs)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _editing && (_tab == 5) != (v == 5) ? null : () => setState(() => _tab = v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  decoration: BoxDecoration(color: _tab == v ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(18)),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: _tab == v ? AppColors.tealDeep : Colors.white)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Centred amount with the currency on the left and the calculator on the right.
  Widget _amountCard() {
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Stack(
        alignment: Alignment.center,
        children: [
          TextField(
            controller: _amount,
            autofocus: !_editing && widget.autofocus,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(
              hintText: '0',
              border: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.symmetric(horizontal: 64, vertical: 8),
            ),
          ),
          Positioned(
            left: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: _accent.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
              child: Text(Money.code, style: TextStyle(color: _accent, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ),
          Positioned(
            right: 0,
            child: IconButton(
              tooltip: 'Calculator',
              onPressed: () async {
                final r = await showCalculator(context, initial: _amount.text);
                if (r != null) setState(() => _amount.text = r);
              },
              icon: Icon(Icons.calculate_rounded, color: _accent, size: 30),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryHeader(int count) {
    final rows = _rowsFor(count);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Row(
        children: [
          Text('Select category', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const Spacer(),
          if (count > 4 * rows) ...[
            Text('Swipe for more', style: Theme.of(context).textTheme.bodySmall),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ] else if (count > 1)
            Text('Hold to rearrange', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  int _rowsFor(int count) => (count / 4).ceil().clamp(1, 2);

  /// All categories in one swipeable grid: 5 across, up to 3 rows. Press and
  /// hold a category, then drop it before another to change the order.
  Widget _categoryGrid(List<Category> cats) {
    final scheme = Theme.of(context).colorScheme;
    if (cats.isEmpty) {
      return const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('No categories yet. Add some from the menu.')));
    }
    final rows = _rowsFor(cats.length);
    const itemH = 104.0;
    return LayoutBuilder(builder: (context, c) {
      final itemW = c.maxWidth / 4;
      return SizedBox(
        height: rows * itemH,
        child: GridView.builder(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          // A horizontal grid fills top to bottom, so map each cell to the category that
          // belongs there: row 1 gets four before row 2 starts, page after page.
          itemCount: ((cats.length / (4 * rows)).ceil()) * 4 * rows,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: rows, mainAxisExtent: itemW),
          itemBuilder: (context, i) {
            final col = i ~/ rows;
            final row = i % rows;
            final at = (col ~/ 4) * 4 * rows + row * 4 + (col % 4);
            if (at >= cats.length) return const SizedBox.shrink();
            final cat = cats[at];
            final on = _categoryId == cat.id;
            Widget tile({bool hover = false}) => AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: hover ? _accent.withValues(alpha: 0.18) : (on ? _accent.withValues(alpha: 0.12) : Colors.transparent),
                    border: Border.all(color: hover ? _accent : Colors.transparent, width: 1.5),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(color: on ? _accent : Colors.transparent, width: 2.5),
                        ),
                        child: CategoryAvatar(category: cat, size: 50),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _CategoryLabel(name: cat.name, bold: on, color: scheme.onSurface),
                      ),
                    ],
                  ),
                );

            return DragTarget<int>(
              onWillAcceptWithDetails: (d) => d.data != cat.id,
              onAcceptWithDetails: (d) => _moveCategory(cats, d.data, cat.id),
              builder: (context, candidates, _) => LongPressDraggable<int>(
                data: cat.id,
                delay: const Duration(milliseconds: 220),
                hapticFeedbackOnStart: true,
                feedback: Material(
                  type: MaterialType.transparency,
                  child: SizedBox(width: itemW, height: itemH, child: Transform.scale(scale: 1.12, child: tile())),
                ),
                childWhenDragging: Opacity(opacity: 0.3, child: tile()),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _categoryId = cat.id),
                  child: tile(hover: candidates.isNotEmpty),
                ),
              ),
            );
          },
        ),
      );
    });
  }

  /// Accounts as equal-width tiles that always fill the whole row. Colour, border
  /// and size animate together, and only these tiles rebuild when you pick one.
  Widget _accountPicker(List<Account> accounts, ValueNotifier<int?> selection) {
    if (accounts.isEmpty) {
      return const Padding(padding: EdgeInsets.all(8), child: Text('No active accounts. Activate or add one from the menu.'));
    }
    final perRow = accounts.length <= 3 ? accounts.length : 3;
    final rowCount = (accounts.length / perRow).ceil();
    final balancedPerRow = (accounts.length / rowCount).ceil();
    final rows = <List<Account>>[];
    for (var i = 0; i < accounts.length; i += balancedPerRow) {
      rows.add(accounts.sublist(i, (i + balancedPerRow).clamp(0, accounts.length)));
    }
    return RepaintBoundary(
      child: ValueListenableBuilder<int?>(
        valueListenable: selection,
        builder: (context, selected, _) {
          final scheme = Theme.of(context).colorScheme;
          return Column(
            children: [
              for (var r = 0; r < rows.length; r++)
                Padding(
                  padding: EdgeInsets.only(bottom: r == rows.length - 1 ? 0 : 8),
                  child: Row(
                    children: [
                      for (var i = 0; i < rows[r].length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: _accountTile(rows[r][i], selected == rows[r][i].id, scheme, selection)),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _accountTile(Account a, bool on, ColorScheme scheme, ValueNotifier<int?> selection) {
    final fg = on ? Colors.white : scheme.onSurface;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (selection.value == a.id) return;
        HapticFeedback.selectionClick();
        selection.value = a.id;
      },
      child: AnimatedScale(
        scale: on ? 1.03 : 1.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: on ? _accent : scheme.primary.withValues(alpha: 0.09),
            border: Border.all(color: on ? _accent : scheme.outlineVariant),
            boxShadow: [BoxShadow(color: _accent.withValues(alpha: on ? 0.32 : 0), blurRadius: on ? 12 : 0, offset: const Offset(0, 4))],
          ),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: fg),
            duration: const Duration(milliseconds: 220),
            builder: (context, color, _) => Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(accountTypeIcons[inferAccountType(a.name, a.type)] ?? Icons.payments_rounded, size: 18, color: on ? Colors.white : scheme.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: color)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _peopleSection(List<Party> parties) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KindToggle(
          kind: _peopleKind,
          firstLabel: 'Loan given',
          firstValue: 3,
          secondLabel: 'Loan received',
          secondValue: 4,
          onChanged: (v) => setState(() => _peopleKind = v),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
          onPressed: () async {
            final id = await editParty(context, ref, null);
            if (id != null) setState(() => _partyId = id);
          },
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Add person'),
        ),
        const SectionTitle('People'),
        if (parties.isEmpty)
          Padding(padding: const EdgeInsets.all(8), child: Text('No one yet. Add a person above.', style: Theme.of(context).textTheme.bodySmall))
        else
          LayoutBuilder(builder: (context, c) {
            final rows = (parties.length / 4).ceil().clamp(1, 2);
            const itemH = 104.0;
            final itemW = c.maxWidth / 4;
            return SizedBox(
              height: rows * itemH,
              child: GridView.builder(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: ((parties.length / (4 * rows)).ceil()) * 4 * rows,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: rows, mainAxisExtent: itemW),
                itemBuilder: (context, i) {
                  final col = i ~/ rows;
                  final row = i % rows;
                  final at = (col ~/ 4) * 4 * rows + row * 4 + (col % 4);
                  if (at >= parties.length) return const SizedBox.shrink();
                  final p = parties[at];
                  final on = _partyId == p.id;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _partyId = p.id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: on ? _accent.withValues(alpha: 0.12) : Colors.transparent),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(19), border: Border.all(color: on ? _accent : Colors.transparent, width: 2.5)),
                            child: VisualAvatar(name: p.name, stored: p.icon, fallbackIcon: p.icon == null ? Icons.person_rounded : null, colorValue: p.colorValue ?? 0xFFC7B5E6, seed: p.id, size: 50),
                          ),
                          const SizedBox(height: 4),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: _CategoryLabel(name: p.name, bold: on, color: scheme.onSurface)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          }),
      ],
    );
  }

  /// Date, a description of any length, an optional place, and a receipt.
  Widget _details() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SoftCard(
        child: Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded),
              title: Text(DateFormat('EEE, d MMM yyyy').format(_date)),
              trailing: const Icon(Icons.edit_calendar_rounded, size: 20),
              onTap: _pickDate,
            ),
            if (_tab == 5)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.alarm_on_rounded),
                title: Text(_due == null ? 'Due date (optional)' : 'Due ${DateFormat('EEE, d MMM yyyy').format(_due!)}'),
                subtitle: _due == null ? const Text('You will get a reminder that morning') : null,
                trailing: _due == null
                    ? const Icon(Icons.edit_calendar_rounded, size: 20)
                    : IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Clear', onPressed: () => setState(() => _due = null)),
                onTap: () async {
                  final p = await showDatePicker(context: context, initialDate: _due ?? _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (p != null) setState(() => _due = DateTime(p.year, p.month, p.day));
                },
              ),
            TextField(
              controller: _note,
              minLines: 3,
              maxLines: 12,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Description',
                alignLabelWithHint: true,
                prefixIcon: Padding(padding: EdgeInsets.only(bottom: 52), child: Icon(Icons.edit_note_rounded)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _place,
              decoration: const InputDecoration(hintText: 'Place (optional)', prefixIcon: Icon(Icons.place_outlined)),
            ),
            const SizedBox(height: 12),
            _receiptRow(),
          ],
        ),
      ),
    );
  }

  Widget _receiptRow() {
    if (_receipt != null && File(_receipt!).existsSync()) {
      return Row(
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_receipt!), width: 70, height: 70, fit: BoxFit.cover)),
          const SizedBox(width: 12),
          const Expanded(child: Text('Receipt added')),
          IconButton(onPressed: () => setState(() => _receipt = null), icon: const Icon(Icons.delete_outline_rounded)),
        ],
      );
    }
    Widget btn(IconData icon, String label, ImageSource source) => Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final p = await pickAndStoreImage(folder: 'receipts', source: source, maxSize: 1280);
              if (p != null) setState(() => _receipt = p);
            },
            icon: Icon(icon, size: 20),
            label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, softWrap: false)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        );
    return Row(
      children: [
        btn(Icons.photo_camera_outlined, 'Camera', ImageSource.camera),
        const SizedBox(width: 10),
        btn(Icons.receipt_long_outlined, 'Add receipt', ImageSource.gallery),
      ],
    );
  }
}


/// A category name on at most two lines, broken only between words; each line
/// shrinks to fit, so nothing is ever cut in the middle of a word.
class _CategoryLabel extends StatelessWidget {
  const _CategoryLabel({required this.name, required this.bold, required this.color});
  final String name;
  final bool bold;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 11, height: 1.15, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: color);
    var lines = [name];
    final spaces = [for (var i = 0; i < name.length; i++) if (name[i] == ' ') i];
    if (spaces.isNotEmpty) {
      final mid = name.length / 2;
      final at = spaces.reduce((a, b) => (a - mid).abs() <= (b - mid).abs() ? a : b);
      lines = [name.substring(0, at), name.substring(at + 1)];
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final l in lines) FittedBox(fit: BoxFit.scaleDown, child: Text(l, maxLines: 1, softWrap: false, style: style)),
      ],
    );
  }
}

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../services/images.dart';
import '../ui/icon_color_picker.dart';
import '../ui/kit.dart';
import '../util/account_type.dart';
import '../util/format.dart';

/// New / edit account on one full page, designed like the category page:
/// a photo on top, a name, an amount, then colour and icon.
/// New accounts ask for an opening balance; existing ones show the current balance.
class AccountEditScreen extends ConsumerStatefulWidget {
  const AccountEditScreen({super.key, this.account});
  final Account? account;

  @override
  ConsumerState<AccountEditScreen> createState() => _AccountEditScreenState();
}

class _AccountEditScreenState extends ConsumerState<AccountEditScreen> {
  late final _name = TextEditingController(text: widget.account?.name ?? '');
  late final TextEditingController _amount;
  late String? _icon = widget.account?.icon;
  late int? _color = widget.account?.colorValue;
  int _currentBefore = 0;

  bool get _isNew => widget.account == null;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    _currentBefore = a == null ? 0 : (ref.read(balancesProvider)[a.id] ?? a.openingBalance);
    final shown = a == null ? 0 : _currentBefore;
    _amount = TextEditingController(text: shown == 0 ? '' : _plain(shown));
  }

  String _plain(int minor) {
    final v = minor / 100;
    return v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final path = await pickAndStoreImage(folder: 'icons', source: ImageSource.gallery, maxSize: 256);
    if (path != null) setState(() => _icon = 'img:$path');
  }

  Future<void> _save() async {
    final db = ref.read(dbProvider);
    final n = _name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Please enter a name.');
      return;
    }
    final entered = parseMinor(_amount.text) ?? 0;
    final a = widget.account;
    int id;
    if (a == null) {
      id = await db.into(db.accounts).insert(AccountsCompanion.insert(
            name: n,
            type: Value(inferAccountType(n, 'cash')),
            openingBalance: Value(entered),
            icon: Value(_icon),
            colorValue: Value(_color),
          ));
    } else {
      // The box shows the current balance; keep history intact by moving the opening balance by the difference.
      final opening = a.openingBalance + (entered - _currentBefore);
      await (db.update(db.accounts)..where((x) => x.id.equals(a.id))).write(AccountsCompanion(
        name: Value(n),
        type: Value(inferAccountType(n, a.type)),
        openingBalance: Value(opening),
        icon: Value(_icon),
        colorValue: Value(_color),
      ));
      id = a.id;
    }
    if (mounted) Navigator.pop(context, id);
  }

  Future<void> _toggleActive() async {
    final a = widget.account!;
    final turningOff = !a.archived;
    final ok = await confirm(
      context,
      turningOff ? 'Deactivate ${a.name}?' : 'Activate ${a.name}?',
      turningOff ? 'It will be hidden from Home and the add form. Its transactions are kept.' : 'It will show up again.',
      action: turningOff ? 'Deactivate' : 'Activate',
    );
    if (!ok || !mounted) return;
    await ref.read(dbProvider).update(ref.read(dbProvider).accounts).replace(a.copyWith(archived: turningOff));
    if (mounted) Navigator.pop(context, a.id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final a = widget.account;
    return PageScaffold(
      title: _isNew ? 'New account' : 'Edit account',
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: PhotoFrame(name: _name.text, stored: _icon, colorValue: _color, onPick: _pickImage, onRemove: () => setState(() => _icon = null)),
      ),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (!_isNew) ...[
                Expanded(
                  child: SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                      onPressed: _toggleActive,
                      icon: Icon(a!.archived ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded),
                      label: Text(a.archived ? 'Activate' : 'Deactivate'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(child: GradientButton(label: 'Save', icon: Icons.check_rounded, onPressed: _save)),
            ],
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth - 32;
          InputDecoration deco(String label, IconData icon) => InputDecoration(
                isDense: true,
                labelText: label,
                filled: true,
                fillColor: scheme.primary.withValues(alpha: 0.10),
                prefixIcon: Icon(icon, color: scheme.primary),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.primary.withValues(alpha: 0.6), width: 1.6)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.primary, width: 2.4)),
              );
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  decoration: deco('Account name', Icons.account_balance_wallet_outlined),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  decoration: deco(_isNew ? 'Opening balance' : 'Current balance', Icons.savings_outlined),
                ),
                const SizedBox(height: 12),
                Expanded(child: IconColorPicker(width: width, color: _color, icon: _icon, onColor: (c) => setState(() => _color = c), onIcon: (i) => setState(() => _icon = i))),
              ],
            ),
          );
        },
      ),
    );
  }
}

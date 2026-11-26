import 'package:drift/drift.dart' hide Column;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/profile_options.dart';
import '../data/providers.dart';
import '../services/images.dart';
import '../theme/app_theme.dart';
import '../ui/gender_row.dart';
import '../ui/icon_color_picker.dart';
import '../ui/kit.dart';

/// Add or edit a person, like the profile page: a photo, a name, age, gender and
/// how they are related to you (pick one or type your own).
class PersonEditScreen extends ConsumerStatefulWidget {
  const PersonEditScreen({super.key, this.party});
  final Party? party;

  @override
  ConsumerState<PersonEditScreen> createState() => _PersonEditScreenState();
}

class _PersonEditScreenState extends ConsumerState<PersonEditScreen> {
  late final _name = TextEditingController(text: widget.party?.name ?? '');
  late final _age = TextEditingController(text: widget.party?.age == null ? '' : '${widget.party!.age}');
  late final _note = TextEditingController(text: widget.party?.note ?? '');
  late final _custom = TextEditingController();
  late String? _icon = widget.party?.icon;
  late int? _color = widget.party?.colorValue;
  late String _gender = widget.party?.gender ?? '';
  late String _relation = '';

  bool get _isNew => widget.party == null;

  @override
  void initState() {
    super.initState();
    final r = widget.party?.relationship ?? '';
    if (r.isNotEmpty) {
      if (relationships.any((e) => e.$1 == r)) {
        _relation = r;
      } else {
        _relation = 'Other';
        _custom.text = r;
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _note.dispose();
    _custom.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final path = await pickAndStoreImage(folder: 'icons', source: ImageSource.gallery, maxSize: 512);
    if (path != null) setState(() => _icon = 'img:$path');
  }

  Future<void> _save() async {
    final db = ref.read(dbProvider);
    final n = _name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Please enter a name.');
      return;
    }
    final age = int.tryParse(_age.text.trim());
    final relation = _relation == 'Other' ? _custom.text.trim() : _relation;
    final note = _note.text.trim();
    final c = PartiesCompanion(
      name: Value(n),
      icon: Value(_icon),
      colorValue: Value(_color),
      age: Value(age != null && age > 0 && age < 120 ? age : null),
      gender: Value(_gender.isEmpty ? null : _gender),
      relationship: Value(relation.isEmpty ? null : relation),
      note: Value(note.isEmpty ? null : note),
    );
    int id;
    if (widget.party == null) {
      id = await db.into(db.parties).insert(c);
    } else {
      await (db.update(db.parties)..where((p) => p.id.equals(widget.party!.id))).write(c);
      id = widget.party!.id;
    }
    if (mounted) Navigator.pop(context, id);
  }

  Future<void> _toggleActive() async {
    final db = ref.read(dbProvider);
    final p = widget.party!;
    final turningOff = !p.archived;
    final ok = await confirm(
      context,
      turningOff ? 'Deactivate ${p.name}?' : 'Activate ${p.name}?',
      turningOff ? 'They will be hidden when you add entries. Their history is kept.' : 'They will show up again.',
      action: turningOff ? 'Deactivate' : 'Activate',
    );
    if (!ok || !mounted) return;
    await (db.update(db.parties)..where((x) => x.id.equals(p.id))).write(PartiesCompanion(archived: Value(turningOff)));
    if (mounted) Navigator.pop(context, p.id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    InputDecoration deco(String label, IconData icon) => InputDecoration(labelText: label, prefixIcon: Icon(icon));
    Widget head(IconData icon, String text) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), gradient: const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle])),
                child: Icon(icon, color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
        );

    return PageScaffold(
      title: _isNew ? 'New person' : 'Edit person',
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: PhotoFrame(name: _name.text, stored: _icon, colorValue: _color, onPick: _pickImage, onRemove: () => setState(() => _icon = null), placeholder: Icons.person_add_alt_1_rounded),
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
                      icon: Icon(widget.party!.archived ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded),
                      label: Text(widget.party!.archived ? 'Activate' : 'Deactivate'),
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          head(Icons.badge_rounded, 'About them'),
          SoftCard(
            child: Column(
              children: [
                TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: deco('Name', Icons.person_outline_rounded), onChanged: (_) => setState(() {})),
                const SizedBox(height: 12),
                TextField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: deco('Age', Icons.cake_outlined).copyWith(counterText: ''),
                ),
                const SizedBox(height: 12),
                TextField(controller: _note, decoration: deco('Note (optional)', Icons.notes_rounded)),
              ],
            ),
          ),
          head(Icons.wc_rounded, 'Gender'),
          SoftCard(child: GenderRow(value: _gender, onChanged: (v) => setState(() => _gender = v))),
          head(Icons.diversity_1_rounded, 'Relationship'),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var row = 0; row < (relationships.length / 4).ceil(); row++)
                  Padding(
                    padding: EdgeInsets.only(bottom: row == (relationships.length / 4).ceil() - 1 ? 0 : 8),
                    child: Row(
                      children: [
                        for (var c = 0; c < 4; c++) ...[
                          if (c > 0) const SizedBox(width: 8),
                          if (row * 4 + c < relationships.length)
                            Expanded(
                              child: Builder(builder: (context) {
                                final r = relationships[row * 4 + c];
                                final on = _relation == r.$1;
                                return GestureDetector(
                                  onTap: () => setState(() => _relation = on ? '' : r.$1),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(18),
                                      gradient: on ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
                                      color: on ? null : scheme.primary.withValues(alpha: 0.09),
                                      border: Border.all(color: on ? Colors.transparent : scheme.outlineVariant),
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(r.$2, size: 22, color: on ? Colors.white : scheme.primary),
                                        const SizedBox(height: 4),
                                        FittedBox(fit: BoxFit.scaleDown, child: Text(r.$1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: on ? Colors.white : scheme.onSurface))),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            )
                          else
                            const Expanded(child: SizedBox()),
                        ],
                      ],
                    ),
                  ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  alignment: Alignment.topCenter,
                  child: _relation == 'Other'
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: TextField(controller: _custom, textCapitalization: TextCapitalization.words, decoration: deco('Type the relationship', Icons.edit_rounded)),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 390,
            child: IconColorPicker(
              width: MediaQuery.of(context).size.width - 32,
              color: _color,
              icon: _icon,
              onColor: (c) => setState(() => _color = c),
              onIcon: (i) => setState(() => _icon = i),
            ),
          ),
        ],
      ),
    );
  }
}

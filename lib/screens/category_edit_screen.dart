import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../services/images.dart';
import '../theme/app_theme.dart';
import '../ui/icon_color_picker.dart';
import '../ui/kit.dart';

/// Add or edit a category on one full page: a photo on top (optional), then the
/// type, the name, a colour and an icon. Categories are never deleted, only
/// deactivated, so old transactions keep their category. Pops with the id when saved.
class CategoryEditScreen extends ConsumerStatefulWidget {
  const CategoryEditScreen({super.key, this.category, this.kind = 1});
  final Category? category;
  final int kind;

  @override
  ConsumerState<CategoryEditScreen> createState() => _CategoryEditScreenState();
}

class _CategoryEditScreenState extends ConsumerState<CategoryEditScreen> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late String? _icon = widget.category?.icon;
  late int? _color = widget.category?.colorValue;
  late int _kind = widget.category?.kind ?? widget.kind;

  bool get _isNew => widget.category == null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final path = await pickAndStoreImage(folder: 'icons', source: ImageSource.gallery, maxSize: 256);
    if (path != null) setState(() => _icon = 'img:$path');
  }

  Future<int?> _save({bool? archive}) async {
    final db = ref.read(dbProvider);
    final n = _name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Please enter a name.');
      return null;
    }
    final cat = widget.category;
    int id;
    if (cat == null) {
      id = await db.into(db.categories).insert(CategoriesCompanion.insert(name: n, kind: _kind, icon: Value(_icon), colorValue: Value(_color)));
    } else {
      await (db.update(db.categories)..where((c) => c.id.equals(cat.id))).write(CategoriesCompanion(
        name: Value(n),
        icon: Value(_icon),
        colorValue: Value(_color),
        archived: archive == null ? const Value.absent() : Value(archive),
      ));
      id = cat.id;
    }
    return id;
  }

  Future<void> _saveAndClose() async {
    final id = await _save();
    if (id != null && mounted) Navigator.pop(context, id);
  }

  Future<void> _toggleActive() async {
    final cat = widget.category!;
    final turningOff = !cat.archived;
    final ok = await confirm(
      context,
      turningOff ? 'Deactivate ${cat.name}?' : 'Activate ${cat.name}?',
      turningOff ? 'It will be hidden when you add transactions. Old transactions are kept.' : 'It will show up again when you add transactions.',
      action: turningOff ? 'Deactivate' : 'Activate',
    );
    if (!ok || !mounted) return;
    final id = await _save(archive: turningOff);
    if (id != null && mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget typePill(String label, IconData ic, int value) {
      final on = _kind == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _kind = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: on ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(ic, size: 18, color: on ? Colors.white : scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : scheme.onSurface)),
              ],
            ),
          ),
        ),
      );
    }

    return PageScaffold(
      title: _isNew ? 'New category' : 'Edit category',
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
                      icon: Icon(widget.category!.archived ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded),
                      label: Text(widget.category!.archived ? 'Activate' : 'Deactivate'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(child: GradientButton(label: 'Save', icon: Icons.check_rounded, onPressed: _saveAndClose)),
            ],
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth - 32;

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isNew) ...[
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
                    child: Row(children: [typePill('Expense', Icons.north_east_rounded, 1), typePill('Income', Icons.south_west_rounded, 0)]),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Category name',
                    hintText: 'Type a name here',
                    filled: true,
                    fillColor: scheme.primary.withValues(alpha: 0.10),
                    prefixIcon: Icon(Icons.edit_rounded, color: scheme.primary),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.primary.withValues(alpha: 0.6), width: 1.6)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.primary, width: 2.4)),
                  ),
                  onChanged: (_) => setState(() {}),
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

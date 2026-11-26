import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/images.dart';
import '../util/visuals.dart';

/// Lets the user choose an icon (from a catalog) or upload their own image,
/// plus a color. [icon] is `null` (auto), `ic:key` or `img:/path`.
class VisualPicker extends StatefulWidget {
  const VisualPicker({
    super.key,
    required this.name,
    required this.icon,
    required this.colorValue,
    required this.onChanged,
    this.income = false,
    this.fallbackIcon,
  });

  final String name;
  final String? icon;
  final int? colorValue;
  final bool income;
  final IconData? fallbackIcon;
  final void Function(String? icon, int? colorValue) onChanged;

  @override
  State<VisualPicker> createState() => _VisualPickerState();
}

class _VisualPickerState extends State<VisualPicker> {
  late String? _icon = widget.icon;
  late int? _color = widget.colorValue;

  void _emit() => widget.onChanged(_icon, _color);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: VisualAvatar(
            name: widget.name,
            stored: _icon,
            colorValue: _color,
            size: 76,
            income: widget.income,
            fallbackIcon: _icon == null ? widget.fallbackIcon : null,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final path = await pickAndStoreImage(folder: 'icons', source: ImageSource.gallery, maxSize: 256);
                  if (path != null) {
                    setState(() => _icon = 'img:$path');
                    _emit();
                  }
                },
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Use my image'),
              ),
            ),
            if (_icon != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  setState(() => _icon = null);
                  _emit();
                },
                child: const Text('Auto'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Text('Color', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in pickerColors)
              GestureDetector(
                onTap: () {
                  setState(() => _color = c.toARGB32());
                  _emit();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(color: _color == c.toARGB32() ? scheme.onSurface : Colors.transparent, width: 2.5),
                  ),
                  child: _color == c.toARGB32() ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text('Icon', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        SizedBox(
          height: 190,
          child: GridView.count(
            crossAxisCount: 6,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final e in iconCatalog.entries)
                GestureDetector(
                  onTap: () {
                    setState(() => _icon = 'ic:${e.key}');
                    _emit();
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: _icon == 'ic:${e.key}' ? scheme.primary.withValues(alpha: 0.2) : scheme.onSurface.withValues(alpha: 0.05),
                      border: Border.all(color: _icon == 'ic:${e.key}' ? scheme.primary : Colors.transparent, width: 2),
                    ),
                    child: Icon(e.value, size: 24),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}


/// A short, non-scrolling-page version of [VisualPicker]: a live preview, then
/// one swipeable strip of colours and one of icons (plus "my image").
class CompactVisualPicker extends StatefulWidget {
  const CompactVisualPicker({
    super.key,
    required this.name,
    required this.icon,
    required this.colorValue,
    required this.onChanged,
    this.fallbackIcon,
  });

  final String name;
  final String? icon;
  final int? colorValue;
  final IconData? fallbackIcon;
  final void Function(String? icon, int? colorValue) onChanged;

  @override
  State<CompactVisualPicker> createState() => _CompactVisualPickerState();
}

class _CompactVisualPickerState extends State<CompactVisualPicker> {
  late String? _icon = widget.icon;
  late int? _color = widget.colorValue;

  void _emit() => widget.onChanged(_icon, _color);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            VisualAvatar(name: widget.name, stored: _icon, colorValue: _color, size: 60, fallbackIcon: _icon == null ? widget.fallbackIcon : null),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Colour', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: pickerColors.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final c = pickerColors[i];
                        final on = _color == c.toARGB32();
                        return GestureDetector(
                          onTap: () {
                            setState(() => _color = c.toARGB32());
                            _emit();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: on ? scheme.onSurface : Colors.transparent, width: 2.5)),
                            child: on ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Icon or image', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              GestureDetector(
                onTap: () async {
                  final path = await pickAndStoreImage(folder: 'icons', source: ImageSource.gallery, maxSize: 256);
                  if (path != null) {
                    setState(() => _icon = 'img:$path');
                    _emit();
                  }
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.primary.withValues(alpha: 0.6)),
                    color: scheme.primary.withValues(alpha: 0.08),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, color: scheme.primary, size: 20),
                      const SizedBox(width: 6),
                      Text('My image', style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700, fontSize: 13)),
                    ],
                  ),
                ),
              ),
              for (final e in iconCatalog.entries)
                GestureDetector(
                  onTap: () {
                    setState(() => _icon = 'ic:${e.key}');
                    _emit();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 46,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: _icon == 'ic:${e.key}' ? scheme.primary.withValues(alpha: 0.2) : scheme.onSurface.withValues(alpha: 0.06),
                      border: Border.all(color: _icon == 'ic:${e.key}' ? scheme.primary : Colors.transparent, width: 2),
                    ),
                    child: Icon(e.value, size: 22),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

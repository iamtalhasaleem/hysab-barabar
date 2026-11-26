import 'package:material_ui/material_ui.dart';

import '../util/visuals.dart';

/// Colour and icon choosers used by the category, account and person pages.
/// Colours sit in two rows that fill the width. Icons fill all the height that
/// is left (so it must sit in a bounded Column); extra icons page sideways with dots.
class IconColorPicker extends StatefulWidget {
  const IconColorPicker({super.key, required this.width, required this.color, required this.icon, required this.onColor, required this.onIcon});

  /// Usable width inside the page padding.
  final double width;
  final int? color;
  final String? icon;
  final ValueChanged<int> onColor;
  final ValueChanged<String> onIcon;

  @override
  State<IconColorPicker> createState() => _IconColorPickerState();
}

class _IconColorPickerState extends State<IconColorPicker> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = widget.color != null ? Color(widget.color!) : scheme.primary;
    final hsl = HSLColor.fromColor(tone);
    final iconTone = hsl.withLightness((hsl.lightness - 0.28).clamp(0.12, 0.7)).withSaturation((hsl.saturation + 0.1).clamp(0.0, 1.0)).toColor();
    const gap = 6.0;
    final width = widget.width;
    final perRow = (pickerColors.length / 2).ceil();
    final dot = ((width - gap * (perRow - 1)) / perRow).clamp(24.0, 40.0);
    final title = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Colour', style: title),
        const SizedBox(height: 6),
        SizedBox(
          height: 2 * dot + gap,
          child: GridView.builder(
            scrollDirection: Axis.horizontal,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: gap, crossAxisSpacing: gap),
            itemCount: pickerColors.length,
            itemBuilder: (context, i) {
              final c = pickerColors[i];
              final on = widget.color == c.toARGB32();
              return GestureDetector(
                onTap: () => widget.onColor(c.toARGB32()),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: on ? scheme.onSurface : Colors.transparent, width: 2.2)),
                  child: on ? Icon(Icons.check_rounded, size: dot * 0.55, color: Colors.white) : null,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Text('Icon', style: title),
        const SizedBox(height: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, area) {
              const dotsH = 22.0;
              final h = area.maxHeight - dotsH;
              if (h < 60) return const SizedBox.shrink();
              final cols = ((width + gap) / (46 + gap)).floor().clamp(3, 9);
              final rows = ((h + gap) / (46 + gap)).floor().clamp(1, 8);
              final cellW = (width - gap * (cols - 1)) / cols;
              final cellH = (h - gap * (rows - 1)) / rows;
              final entries = iconCatalog.entries.toList();
              final perPage = cols * rows;
              final pages = (entries.length / perPage).ceil();
              if (_page >= pages) _page = pages - 1;
              return Column(
                children: [
                  SizedBox(
                    height: h,
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: pages,
                      onPageChanged: (p) => setState(() => _page = p),
                      itemBuilder: (context, p) {
                        final slice = entries.skip(p * perPage).take(perPage).toList();
                        return GridView.count(
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          crossAxisCount: cols,
                          mainAxisSpacing: gap,
                          crossAxisSpacing: gap,
                          childAspectRatio: cellW / cellH,
                          children: [
                            for (final e in slice)
                              GestureDetector(
                                onTap: () => widget.onIcon('ic:${e.key}'),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    color: widget.icon == 'ic:${e.key}' ? tone : tone.withValues(alpha: 0.20),
                                    border: Border.all(color: widget.icon == 'ic:${e.key}' ? iconTone : Colors.transparent, width: 2),
                                  ),
                                  child: Icon(e.value, size: 22, color: widget.icon == 'ic:${e.key}' ? Colors.white : iconTone),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    height: dotsH,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < pages; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _page ? 20 : 7,
                            height: 7,
                            decoration: BoxDecoration(color: i == _page ? scheme.primary : scheme.onSurface.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The picture frame at the top of an edit page: a rounded square (like the icons below).
/// It previews whatever you pick (a photo, or an icon in the chosen colour) and has a camera
/// button and, when anything is set, a remove button.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({super.key, required this.name, required this.stored, required this.colorValue, required this.onPick, required this.onRemove, this.placeholder = Icons.add_photo_alternate_rounded, this.fallbackIcon});
  final String name;
  final String? stored;
  final int? colorValue;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  final IconData placeholder;

  /// Shown (in the chosen colour) while nothing has been picked yet.
  final IconData? fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final has = stored != null;
    const size = 82.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onPick,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.36),
              border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 3),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 8))],
            ),
            child: has
                ? VisualAvatar(name: name, stored: stored, colorValue: colorValue, size: size)
                : Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(size * 0.32),
                      color: colorValue != null ? Color(colorValue!).withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.22),
                    ),
                    child: Icon(fallbackIcon ?? placeholder, color: Colors.white, size: 34),
                  ),
          ),
        ),
        Positioned(
          right: -6,
          bottom: -2,
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPick,
              child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.camera_alt_rounded, color: Color(0xFF3F8A86), size: 20)),
            ),
          ),
        ),
        if (has)
          Positioned(
            left: -6,
            top: -2,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 3,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.close_rounded, color: Color(0xFFD96B6B), size: 18)),
              ),
            ),
          ),
      ],
    );
  }
}

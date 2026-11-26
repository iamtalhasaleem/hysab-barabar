import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import 'tour.dart';

class NavDestination {
  const NavDestination(this.icon, this.activeIcon, this.label);
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// A bottom bar attached to the screen's lower edge. The selected tab rises out of the bar
/// as a round button with a smooth curved dip cut around it; it glides to the next tab.
/// The round add button sits in the middle slot.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.destinations,
    required this.index,
    required this.onChanged,
    required this.onAdd,
  });

  /// Four destinations: two left of the add button, two right.
  final List<NavDestination> destinations;
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onAdd;

  static const _lift = 28.0; // room above the bar for the raised circles
  static const _body = 68.0; // the bar itself

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final half = destinations.length ~/ 2;
    final slots = destinations.length + 1; // + the add button
    final selectedColor = dark ? const Color(0xFFA9B9F5) : const Color(0xFF5870C8);

    return SizedBox(
      height: _lift + _body + bottomInset,
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final slotW = w / slots;
        // slot index of destination i (the add button takes the middle slot)
        int slotOf(int i) => i >= half ? i + 1 : i;
        double centerOf(int i) => slotW * (slotOf(i) + 0.5);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // the bar with its curved dip, gliding under the selected tab
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: centerOf(index)),
                duration: 380.ms,
                curve: Curves.easeOutCubic,
                builder: (context, cx, _) => CustomPaint(
                  painter: _BarPainter(
                    cx: cx,
                    top: _lift,
                    fill: scheme.surface,
                    line: scheme.outlineVariant.withValues(alpha: dark ? 0.5 : 0.9),
                    shadow: (dark ? Colors.black : const Color(0xFF3F6F73)).withValues(alpha: dark ? 0.5 : 0.16),
                  ),
                ),
              ),
            ),
            // the selected tab: a round button holding its icon and name
            AnimatedPositioned(
              duration: 380.ms,
              curve: Curves.easeOutBack,
              left: centerOf(index) - 29,
              top: _lift - 6,
              width: 58,
              height: 58,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF45B7A9), Color(0xFF6C86D8)]),
                  boxShadow: [BoxShadow(color: const Color(0xFF6C86D8).withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 5))],
                ),
                child: AnimatedSwitcher(
                  duration: 220.ms,
                  transitionBuilder: (child, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: child)),
                  child: Column(
                    key: ValueKey(index),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(destinations[index].activeIcon, color: Colors.white, size: 23),
                      const SizedBox(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(destinations[index].label, maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.1)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // the tabs (icon + label; the selected one shows only its label under the circle)
            for (var i = 0; i < destinations.length; i++)
              Positioned(
                left: slotW * slotOf(i),
                width: slotW,
                top: _lift,
                height: _body,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (i != index) {
                      HapticFeedback.selectionClick();
                      onChanged(i);
                    }
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      const SizedBox(height: 14),
                      if (i != index) ...[
                      SizedBox(height: 26, child: Icon(destinations[i].icon, size: 25, color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 7),
                      AnimatedDefaultTextStyle(
                        duration: 250.ms,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.1,
                          fontWeight: i == index ? FontWeight.w800 : FontWeight.w500,
                          color: i == index ? selectedColor : scheme.onSurfaceVariant,
                          fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                        ),
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text(destinations[i].label, maxLines: 1)),
                      ),
                      ],
                    ],
                  ),
                ),
              ),
            // add button, in the middle slot
            Positioned(
              left: slotW * half + (slotW - 66) / 2,
              top: _lift - 30,
              child: KeyedSubtree(key: TourTargets.add, child: _AddButton(onTap: onAdd, ringColor: scheme.surface)),
            ),
          ],
        );
      }),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({required this.cx, required this.top, required this.fill, required this.line, required this.shadow});
  final double cx;
  final double top;
  final Color fill;
  final Color line;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // The dip hugs the circle: it starts well before it, curves down and back up.
    final path = Path()
      ..moveTo(0, top)
      ..lineTo(cx - 62, top)
      ..cubicTo(cx - 36, top, cx - 40, top + 55, cx, top + 55)
      ..cubicTo(cx + 40, top + 55, cx + 36, top, cx + 62, top)
      ..lineTo(w, top)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawShadow(path, shadow, 10, false);
    canvas.drawPath(path, Paint()..color = fill);
    // thin top edge, like a hairline
    final edge = Path()
      ..moveTo(0, top)
      ..lineTo(cx - 62, top)
      ..cubicTo(cx - 36, top, cx - 40, top + 55, cx, top + 55)
      ..cubicTo(cx + 40, top + 55, cx + 36, top, cx + 62, top)
      ..lineTo(w, top);
    canvas.drawPath(edge, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = line);
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.cx != cx || old.fill != fill || old.line != line;
}

class _AddButton extends StatefulWidget {
  const _AddButton({required this.onTap, required this.ringColor});
  final VoidCallback onTap;
  final Color ringColor;

  @override
  State<_AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<_AddButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: () {
        HapticFeedback.mediumImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        duration: 120.ms,
        scale: _down ? 0.9 : 1,
        child: Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: widget.ringColor, width: 5),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF45B7A9), Color(0xFF6C86D8)]),
            boxShadow: [BoxShadow(color: const Color(0xFF6C86D8).withValues(alpha: 0.5), blurRadius: 20, offset: const Offset(0, 8))],
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 36),
        ),
      ),
    );
  }
}

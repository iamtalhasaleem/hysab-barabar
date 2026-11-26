import 'package:flutter_animate/flutter_animate.dart';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Gradient banner placed at the top of a page. Handles the status-bar inset.
class GradientHeader extends StatelessWidget {
  const GradientHeader({super.key, required this.child, this.bottomPadding = 22});
  final Widget child;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, bottomPadding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? AppColors.headerDark : AppColors.headerLight,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: child,
    );
  }
}

/// Title row used inside headers.
class HeaderBar extends StatelessWidget {
  const HeaderBar({super.key, required this.title, this.leading, this.actions = const [], this.centerTitle = true});
  final String title;
  final Widget? leading;
  final List<Widget> actions;

  /// Centre the title across the whole bar (used on Home).
  final bool centerTitle;

  @override
  Widget build(BuildContext context) {
    if (centerTitle) {
      return SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.2),
              ),
            ),
            if (leading != null) Align(alignment: Alignment.centerLeft, child: leading!),
            if (actions.isNotEmpty) Align(alignment: Alignment.centerRight, child: Row(mainAxisSize: MainAxisSize.min, children: actions)),
          ],
        ),
      );
    }
    return Row(
      children: [
        if (leading != null) leading!,
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: leading == null ? 8 : 4),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        ...actions,
      ],
    );
  }
}

class HeaderIcon extends StatelessWidget {
  const HeaderIcon({super.key, required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white),
      );
}

/// Full page with a gradient header and a body, for pushed screens.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.headerBottom,
    this.floatingActionButton,
    this.bottomBar,
    this.showBack = true,
    this.leading,
  });
  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? headerBottom;
  final Widget? floatingActionButton;
  final Widget? bottomBar;
  final bool showBack;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomBar,
      body: Column(
        children: [
          GradientHeader(
            bottomPadding: headerBottom == null ? 14 : 18,
            child: Column(
              children: [
                HeaderBar(
                  title: title,
                  leading: leading ??
                      (showBack ? HeaderIcon(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop()) : null),
                  actions: actions,
                ),
                if (headerBottom != null) headerBottom!,
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Elevated rounded surface used for most content blocks.
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = color ?? Theme.of(context).colorScheme.surface;
    return Sheen(
        child: Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(26),
        boxShadow: dark
            ? null
            : [BoxShadow(color: const Color(0xFF3F6F73).withValues(alpha: 0.10), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    ));
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, textAlign: action == null ? TextAlign.center : TextAlign.start, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Gradient call-to-action button.
class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, required this.onPressed, this.colors, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final List<Color>? colors;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final c = colors ?? const [Color(0xFF6DBBB0), Color(0xFF5E92C9)];
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: c),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: c.last.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onPressed,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                  Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet that stays clear of the keyboard AND the system navigation bar.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final media = MediaQuery.of(ctx);
      final bottom = math.max(media.viewInsets.bottom, media.padding.bottom);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 20),
        child: builder(ctx),
      );
    },
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.12)),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
        ),
      ),
    );
  }
}

/// Confirmation dialog helper.
Future<bool> confirm(BuildContext context, String title, String message, {String action = 'Confirm'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}


/// A row of equal segments on a glass bar, for use on the gradient headers.
/// The selected one is white; the others stay clearly readable in light mode.
class GlassSegments<T> extends StatelessWidget {
  const GlassSegments({super.key, required this.items, required this.value, required this.onChanged});
  final List<(String, T)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          for (final (label, v) in items)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  decoration: BoxDecoration(color: v == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(18)),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: v == value ? AppColors.tealDeep : Colors.white)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


/// A horizontally scrolling strip of fixed-width items that always OPENS centred
/// on [selectedIndex], even after it has been scrolled off-screen and rebuilt,
/// and glides to the new item when the selection changes.
class CenteredStrip extends StatefulWidget {
  const CenteredStrip({
    super.key,
    required this.itemCount,
    required this.selectedIndex,
    required this.itemExtent,
    required this.itemBuilder,
  });

  final int itemCount;
  final int selectedIndex;
  final double itemExtent;
  final Widget Function(BuildContext context, int index) itemBuilder;

  @override
  State<CenteredStrip> createState() => _CenteredStripState();
}

class _CenteredStripState extends State<CenteredStrip> {
  ScrollController? _controller;

  double _offsetFor(double viewport) {
    final maxOffset = math.max(0.0, widget.itemCount * widget.itemExtent - viewport);
    final target = widget.selectedIndex * widget.itemExtent - (viewport - widget.itemExtent) / 2;
    return target.clamp(0.0, maxOffset);
  }

  @override
  void didUpdateWidget(CenteredStrip old) {
    super.didUpdateWidget(old);
    final c = _controller;
    if (c != null && c.hasClients && (old.selectedIndex != widget.selectedIndex || old.itemCount != widget.itemCount)) {
      c.animateTo(_offsetFor(c.position.viewportDimension), duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Created on first build (or after being rebuilt) already positioned: no flash of the oldest item.
      _controller ??= ScrollController(initialScrollOffset: _offsetFor(c.maxWidth));
      return ListView.builder(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        itemExtent: widget.itemExtent,
        itemCount: widget.itemCount,
        itemBuilder: widget.itemBuilder,
      );
    });
  }
}


/// The soft gradient card used for category-style rows and tiles, tinted with [tone].
BoxDecoration toneCardDecoration(BuildContext context, Color _, {double radius = 24}) {
  final scheme = Theme.of(context).colorScheme;
  final dark = scheme.brightness == Brightness.dark;
  final tone = scheme.primary; // always the app colour, never per-category colours
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color.alphaBlend(tone.withValues(alpha: dark ? 0.16 : 0.10), scheme.surface), scheme.surface],
    ),
    border: Border.all(color: tone.withValues(alpha: dark ? 0.26 : 0.30)),
    boxShadow: dark ? null : [BoxShadow(color: tone.withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 4))],
  );
}


final ValueNotifier<bool> _tileDragging = ValueNotifier(false);

/// Long-press to pick a tile up; every other tile wiggles while you carry it,
/// and the tile under your finger grows to show it will take the spot.
class MovableTile extends StatelessWidget {
  const MovableTile({super.key, required this.id, required this.width, this.height, required this.onMove, required this.child});
  final int id;
  final double width;
  final double? height;
  final void Function(int movedId, int targetId) onMove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != id,
      onAcceptWithDetails: (d) => onMove(d.data, id),
      builder: (context, candidates, _) => ValueListenableBuilder<bool>(
        valueListenable: _tileDragging,
        builder: (context, dragging, _) {
          final target = candidates.isNotEmpty;
          Widget tile = child;
          if (dragging && !target) {
            tile = tile.animate(key: const ValueKey('wiggle'), onPlay: (c) => c.repeat(reverse: true)).rotate(begin: -0.012, end: 0.012, duration: 150.ms);
          }
          tile = AnimatedScale(duration: const Duration(milliseconds: 160), curve: Curves.easeOutBack, scale: target ? 1.09 : 1.0, child: tile);
          return LongPressDraggable<int>(
            data: id,
            hapticFeedbackOnStart: true,
            onDragStarted: () => _tileDragging.value = true,
            onDragEnd: (_) => _tileDragging.value = false,
            feedback: Material(
              color: Colors.transparent,
              child: Transform.scale(
                scale: 1.12,
                child: Container(
                  width: width,
                  height: height,
                  decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 22, offset: const Offset(0, 10))], borderRadius: BorderRadius.circular(22)),
                  child: child,
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.25, child: child),
            child: tile,
          );
        },
      ),
    );
  }
}


/// Kept as a plain pass-through (shimmer was removed from the app).
class Sheen extends StatelessWidget {
  const Sheen({super.key, required this.child, this.light = false});
  final Widget child;
  final bool light;

  @override
  Widget build(BuildContext context) => child;
}

/// The calm app-theme card used for category and budget tiles and rows.
class ToneCard extends StatelessWidget {
  const ToneCard({super.key, this.radius = 24, required this.child});
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => Sheen(child: Container(decoration: toneCardDecoration(context, Colors.transparent, radius: radius), child: child));
}

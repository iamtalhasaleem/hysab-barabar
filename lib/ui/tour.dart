import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Keys on the real widgets the walkthrough lights up, so the highlight always
/// lands exactly on them. Only one copy of each screen carries them.
class TourTargets {
  static final add = GlobalKey(debugLabel: 'tour-add');
  static final nav = GlobalKey(debugLabel: 'tour-nav');
  static final menu = GlobalKey(debugLabel: 'tour-menu');
  static final lock = GlobalKey(debugLabel: 'tour-lock');
  static final budgetCard = GlobalKey(debugLabel: 'tour-budget-card');
  static final peopleCard = GlobalKey(debugLabel: 'tour-people-card');
  static final bell = GlobalKey(debugLabel: 'tour-bell');
  // Add form
  static final formType = GlobalKey(debugLabel: 'tour-form-type');
  static final formCategories = GlobalKey(debugLabel: 'tour-form-categories');
  static final formAccounts = GlobalKey(debugLabel: 'tour-form-accounts');
  static final formDetails = GlobalKey(debugLabel: 'tour-form-details');
  static final formSave = GlobalKey(debugLabel: 'tour-form-save');
  // Other screens
  static final accountsFirst = GlobalKey(debugLabel: 'tour-accounts-first');
  static final accountsAdd = GlobalKey(debugLabel: 'tour-accounts-add');
  static final catsToggle = GlobalKey(debugLabel: 'tour-cats-toggle');
  static final catsFirst = GlobalKey(debugLabel: 'tour-cats-first');
  static final catsAdd = GlobalKey(debugLabel: 'tour-cats-add');
  static final budgetChips = GlobalKey(debugLabel: 'tour-budget-chips');
  static final budgetCopy = GlobalKey(debugLabel: 'tour-budget-copy');
  static final budgetFirst = GlobalKey(debugLabel: 'tour-budget-first');
  static final peopleAdd = GlobalKey(debugLabel: 'tour-people-add');
  static final goalsAdd = GlobalKey(debugLabel: 'tour-goals-add');
  static final historyFilters = GlobalKey(debugLabel: 'tour-history-filters');
  static final historyLock = GlobalKey(debugLabel: 'tour-history-lock');
  static final reportPeriod = GlobalKey(debugLabel: 'tour-report-period');
  static final reportCreate = GlobalKey(debugLabel: 'tour-report-create');
  static final settingsSecurity = GlobalKey(debugLabel: 'tour-settings-security');
  static final settingsBackup = GlobalKey(debugLabel: 'tour-settings-backup');
  static final settingsReminders = GlobalKey(debugLabel: 'tour-settings-reminders');

  /// True while the walkthrough is on screen (the phone's back button is ignored then).
  static bool running = false;

  /// Scrolls [key]'s widget into view, waits for the screen to settle, then returns where it is.
  static Future<Rect?> measure(GlobalKey key) async {
    final ctx = key.currentContext;
    if (ctx == null) return null;
    try {
      await Scrollable.ensureVisible(ctx, alignment: 0.35, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 350));
    Rect? last;
    for (var i = 0; i < 6; i++) {
      final r = rectOf(key);
      if (r != null && last != null && (r.top - last.top).abs() < 1 && (r.left - last.left).abs() < 1) return r;
      last = r;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    return last;
  }
  static final _drawer = <String, GlobalKey>{};

  /// Key for a menu entry by its title.
  static GlobalKey drawer(String title) => _drawer.putIfAbsent(title, () => GlobalKey(debugLabel: 'tour-drawer-$title'));

  /// Where [key]'s widget is on screen right now, or null if it is not there.
  static Rect? rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

class TourStep {
  const TourStep({required this.icon, required this.title, required this.body, this.prepare, this.round = false, this.swipe = false});
  final IconData icon;
  final String title;
  final String body;

  /// Runs before the step shows (open the menu, switch tab...) and returns what to light up.
  final Future<Rect?> Function()? prepare;
  final bool round;
  final bool swipe;
}

/// The walkthrough: dims the app and lights up one real thing at a time. It lives in the top
/// overlay, so it stays above every screen the steps open. Completes when it is closed.
Future<void> showAppTour(BuildContext context, {required List<TourStep> steps}) {
  final done = Completer<void>();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TourOverlay(
      steps: steps,
      onClose: () {
        TourTargets.running = false;
        entry.remove();
        if (!done.isCompleted) done.complete();
      },
    ),
  );
  TourTargets.running = true;
  Overlay.of(context, rootOverlay: true).insert(entry);
  return done.future;
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.steps, required this.onClose});
  final List<TourStep> steps;
  final VoidCallback onClose;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  int _i = 0;
  Rect? _target;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _enter(0);
  }

  Future<void> _enter(int i) async {
    setState(() => _busy = true);
    final rect = await widget.steps[i].prepare?.call();
    if (!mounted) return;
    setState(() {
      _i = i;
      _target = rect;
      _busy = false;
    });
  }

  void _next() {
    if (_busy) return;
    HapticFeedback.selectionClick();
    if (_i == widget.steps.length - 1) {
      widget.onClose();
    } else {
      _enter(_i + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_i];
    final size = MediaQuery.sizeOf(context);
    final scheme = Theme.of(context).colorScheme;
    final target = _busy ? null : _target?.inflate(step.round ? 8 : 6);
    final last = _i == widget.steps.length - 1;
    // Put the card on the opposite half of the screen from the lit-up part.
    final cardAtTop = target != null && target.center.dy > size.height / 2;
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    final card = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [AppColors.teal, AppColors.periwinkle])),
              child: Icon(step.icon, color: Colors.white, size: 28),
            ).animate(key: ValueKey('icon$_i')).scale(duration: 350.ms, curve: Curves.easeOutBack),
            const SizedBox(height: 10),
            Text(step.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(step.body, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            if (step.swipe) ...[
              const SizedBox(height: 8),
              Icon(Icons.swipe_rounded, size: 30, color: scheme.primary).animate(onPlay: (c) => c.repeat(reverse: true)).slideX(begin: -0.6, end: 0.6, duration: 900.ms, curve: Curves.easeInOut),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: (_i + 1) / widget.steps.length),
                      duration: const Duration(milliseconds: 300),
                      builder: (context, v, _) => LinearProgressIndicator(value: v, minHeight: 6, color: scheme.primary, backgroundColor: scheme.onSurface.withValues(alpha: 0.12)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text('${_i + 1} / ${widget.steps.length}', style: Theme.of(context).textTheme.labelMedium),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (!last) TextButton(onPressed: widget.onClose, child: const Text('Skip')),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14)),
                  onPressed: _next,
                  child: Text(last ? 'Got it' : 'Next'),
                ),
              ],
            ),
          ],
        ),
      ).animate(key: ValueKey('card$_i${_busy ? 'b' : ''}')).fadeIn(duration: 250.ms).slideY(begin: 0.05, duration: 300.ms, curve: Curves.easeOutCubic),
    );

    return Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _next,
                child: target == null
                    ? CustomPaint(painter: _SpotlightPainter(hole: null, round: step.round, glow: scheme.primary))
                    : TweenAnimationBuilder<Rect?>(
                        tween: RectTween(begin: target, end: target),
                        duration: const Duration(milliseconds: 350),
                        builder: (context, rect, _) => CustomPaint(painter: _SpotlightPainter(hole: rect, round: step.round, glow: scheme.primary)),
                      ),
              ),
            ),
            if (!_busy)
              Positioned(
                left: 20,
                right: 20,
                top: target == null ? 0 : (cardAtTop ? topPad + 24 : null),
                bottom: target == null ? 0 : (cardAtTop ? null : bottomPad + 24),
                child: target == null ? Center(child: card) : Align(alignment: cardAtTop ? Alignment.topCenter : Alignment.bottomCenter, child: card),
              ),
          ],
        ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({required this.hole, required this.round, required this.glow});
  final Rect? hole;
  final bool round;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Path()..addRect(Offset.zero & size);
    final scrim = Paint()..color = Colors.black.withValues(alpha: 0.74);
    final h = hole;
    if (h == null || !h.isFinite || h.width <= 0 || h.height <= 0) {
      canvas.drawPath(dim, scrim);
      return;
    }
    final shape = RRect.fromRectAndRadius(h, Radius.circular(round ? h.shortestSide / 2 : (h.shortestSide / 2 < 22 ? h.shortestSide / 2 : 22)));
    canvas.drawPath(Path.combine(PathOperation.difference, dim, Path()..addRRect(shape)), scrim);
    canvas.drawRRect(shape, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = glow.withValues(alpha: 0.95));
    canvas.drawRRect(shape.inflate(5), Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = glow.withValues(alpha: 0.28));
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.hole != hole || old.round != round;
}

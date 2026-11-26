import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'kit.dart';

/// One category's budget for the month.
class BudgetLine {
  const BudgetLine({required this.category, required this.spent, required this.limit});
  final Category? category;
  final int spent;
  final int limit;

  double get ratio => limit <= 0 ? 0 : spent / limit;
  int get percent => (ratio * 100).round();
}

/// "42%" pill coloured by how much of the budget is used.
class PercentPill extends StatelessWidget {
  const PercentPill({super.key, required this.ratio, this.big = false});
  final double ratio;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final c = budgetColor(ratio);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: big ? 10 : 8, vertical: big ? 5 : 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
      child: Text('${(ratio * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: big ? 13 : 12, color: c)),
    );
  }
}

/// A budget row: icon, name, "spent / limit" on its own line, a bar and the % used.
class BudgetLineTile extends StatelessWidget {
  const BudgetLineTile({super.key, required this.line, this.onTap});
  final BudgetLine line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = budgetColor(line.ratio);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          children: [
            CategoryAvatar(category: line.category, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.category?.name ?? 'Category', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${formatMoney(line.spent, withCode: false)} / ${formatMoney(line.limit, withCode: false)}', style: Theme.of(context).textTheme.bodySmall),
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: line.ratio.clamp(0.0, 1.0), minHeight: 6, color: c, backgroundColor: c.withValues(alpha: 0.18)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            PercentPill(ratio: line.ratio),
          ],
        ),
      ),
    );
  }
}

/// Total budget for the month: used / combined limit with the % used.
/// Opens to show each budget; tapping one calls [onTapLine] with its category id.
class TotalBudgetCard extends StatefulWidget {
  const TotalBudgetCard({super.key, required this.lines, this.onTapLine, this.initiallyOpen = false});
  final List<BudgetLine> lines;
  final void Function(int categoryId)? onTapLine;
  final bool initiallyOpen;

  @override
  State<TotalBudgetCard> createState() => _TotalBudgetCardState();
}

class _TotalBudgetCardState extends State<TotalBudgetCard> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final lines = [...widget.lines]..sort((a, b) => b.limit.compareTo(a.limit));
    final total = lines.fold<int>(0, (s, l) => s + l.limit);
    final used = lines.fold<int>(0, (s, l) => s + l.spent);
    final ratio = total == 0 ? 0.0 : used / total;
    final tone = budgetColor(ratio);
    final scheme = Theme.of(context).colorScheme;

    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                        child: Icon(Icons.savings_rounded, color: scheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text('Total budget', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                      PercentPill(ratio: ratio, big: true),
                      const SizedBox(width: 4),
                      Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${formatMoney(used, withCode: false)} / ${formatMoney(total, withCode: false)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 9, color: tone, backgroundColor: tone.withValues(alpha: 0.18)),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Column(
                      children: [
                        const Divider(height: 8),
                        for (final l in lines)
                          BudgetLineTile(line: l, onTap: l.category == null || widget.onTapLine == null ? null : () => widget.onTapLine!(l.category!.id)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A square budget tile that fills up like liquid as the budget is used.
class LiquidBudgetTile extends StatefulWidget {
  const LiquidBudgetTile({super.key, required this.line, required this.onTap});
  final BudgetLine line;
  final VoidCallback onTap;

  @override
  State<LiquidBudgetTile> createState() => _LiquidBudgetTileState();
}

class _LiquidBudgetTileState extends State<LiquidBudgetTile> with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    final c = budgetColor(l.ratio);
    final fill = l.ratio.clamp(0.0, 1.0);
    return ToneCard(
      radius: 24,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: fill),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (context, f, _) => AnimatedBuilder(
                    animation: _wave,
                    builder: (context, _) => CustomPaint(painter: _LiquidPainter(fill: f, phase: _wave.value * 2 * math.pi, color: c)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CategoryAvatar(category: l.category, size: 34),
                      const SizedBox(height: 4),
                      Text(l.category?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5)),
                      const SizedBox(height: 2),
                      Text('${l.percent}%', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${formatMoney(l.spent, withCode: false)} / ${formatMoney(l.limit, withCode: false)}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 10.5)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidPainter extends CustomPainter {
  _LiquidPainter({required this.fill, required this.phase, required this.color});
  final double fill;
  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (fill <= 0) return;
    final top = size.height * (1 - fill);
    final amp = fill >= 1 ? 0.0 : 3.5;
    Path wave(double shift) {
      final p = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 2) {
        final y = top + amp * math.sin((x / size.width) * 2 * math.pi + phase + shift);
        p.lineTo(x, y);
      }
      return p
        ..lineTo(size.width, size.height)
        ..close();
    }

    canvas.drawPath(wave(1.6), Paint()..color = color.withValues(alpha: 0.22));
    canvas.drawPath(wave(0), Paint()..color = color.withValues(alpha: 0.38));
  }

  @override
  bool shouldRepaint(_LiquidPainter old) => old.fill != fill || old.phase != phase || old.color != color;
}

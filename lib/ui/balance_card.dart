import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/settings.dart';
import '../util/format.dart';
import 'privacy.dart';

/// Modern gradient balance card used on Home and Money. The grand total, the
/// optional income/expense tiles and every active account are tiles that can
/// be rearranged by drag and drop (Edit layout). Only positions change, never
/// the amounts. The eye button hides every amount in the app.
/// The saved tile order, repaired against the tiles that exist right now:
/// unknown keys are dropped and new tiles are appended in their default order.
List<String> mergeCardOrder(List<String> saved, List<String> valid) {
  final out = [for (final k in saved) if (valid.contains(k)) k];
  for (final k in valid) {
    if (!out.contains(k)) out.add(k);
  }
  return out;
}

class BalanceCard extends ConsumerStatefulWidget {
  const BalanceCard({
    super.key,
    required this.layoutKey,
    required this.title,
    required this.total,
    required this.accounts,
    required this.balances,
    this.subtitle,
    this.income,
    this.expense,
    this.onTapAccount,
    this.lockKey,
  });

  /// Lets the app tour find the lock button.
  final Key? lockKey;

  /// 'home' or 'money': each card remembers its own order.
  final String layoutKey;
  final String title;
  final String? subtitle;
  final int total;
  final List<Account> accounts;
  final Map<int, int> balances;
  final int? income;
  final int? expense;
  final void Function(Account)? onTapAccount;

  @override
  ConsumerState<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends ConsumerState<BalanceCard> {
  bool _editing = false;
  String? _dragging; // key of the tile currently being dragged

  List<String> get _defaultOrder => [
        'total',
        if (widget.income != null) 'income',
        if (widget.expense != null) 'expense',
        for (final a in widget.accounts) 'acc:${a.id}',
      ];

  List<String> _order(List<String> saved) => mergeCardOrder(saved, _defaultOrder);

  void _save(List<String> order) {
    ref.read(settingsProvider.notifier).update(
          (s) => widget.layoutKey == 'home' ? s.copyWith(homeCardOrder: order) : s.copyWith(moneyCardOrder: order),
        );
  }

  void _move(List<String> order, String dragged, String target) {
    if (dragged == target) return;
    final next = [...order]..remove(dragged);
    next.insert(next.indexOf(target), dragged);
    HapticFeedback.selectionClick();
    _save(next);
  }

  @override
  Widget build(BuildContext context) {
    final hidden = ref.watch(settingsProvider.select((s) => s.hideBalances));
    final saved = ref.watch(settingsProvider.select((s) => widget.layoutKey == 'home' ? s.homeCardOrder : s.moneyCardOrder));
    final order = _order(saved);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? const [Color(0xFF1F5E5B), Color(0xFF34457F)] : const [Color(0xFF2E9A93), Color(0xFF5870C8)];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 14))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            Positioned(top: -60, right: -50, child: _blob(210, 0.10)),
            Positioned(bottom: -80, left: -60, child: _blob(230, 0.07)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      GlassRoundButton(
                        tooltip: _editing ? 'Done' : 'Edit layout',
                        icon: _editing ? Icons.check_rounded : Icons.dashboard_customize_rounded,
                        highlighted: _editing,
                        onTap: () => setState(() => _editing = !_editing),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14)),
                            if (widget.subtitle != null)
                              Text(widget.subtitle!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ],
                        ),
                      ),
                      KeyedSubtree(
                        key: widget.lockKey,
                        child: GlassRoundButton(
                          tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                          icon: hidden ? Icons.lock_rounded : Icons.lock_open_rounded,
                          onTap: () => togglePrivacy(context, ref),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: 250.ms,
                    curve: Curves.easeOutCubic,
                    child: _editing
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
                              child: Row(
                                children: [
                                  const Icon(Icons.open_with_rounded, color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  const Expanded(child: Text('Hold a tile, then drag it to a highlighted spot', style: TextStyle(color: Colors.white, fontSize: 12.5))),
                                  GestureDetector(
                                    onTap: () => _save(const []),
                                    child: const Text('Reset', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (context, c) {
                    const gap = 10.0;
                    final full = c.maxWidth;
                    final half = (c.maxWidth - gap) / 2;
                    final third = (c.maxWidth - gap * 2) / 3;
                    double widthFor(String k) => k == 'total' ? full : (k == 'income' || k == 'expense' ? half : third);
                    return Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (var i = 0; i < order.length; i++) _slot(order, order[i], widthFor(order[i]), i),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(String key) {
    if (key == 'total') return _TotalBlock(total: widget.total);
    if (key == 'income') return _Stat(icon: Icons.south_west_rounded, label: 'Income', value: widget.income ?? 0, tint: const Color(0xFFA8F0CB));
    if (key == 'expense') return _Stat(icon: Icons.north_east_rounded, label: 'Expense', value: widget.expense ?? 0, tint: const Color(0xFFFFB9B9));
    final id = int.tryParse(key.substring(4));
    final account = widget.accounts.where((a) => a.id == id).firstOrNull;
    if (account == null) return const SizedBox();
    return _AccountTile(
      account: account,
      balance: widget.balances[account.id] ?? 0,
      onTap: _editing || widget.onTapAccount == null ? null : () => widget.onTapAccount!(account),
    );
  }

  Widget _slot(List<String> order, String key, double width, int index) {
    final content = _content(key);
    if (!_editing) {
      return SizedBox(
        width: width,
        child: content.animate().fadeIn(delay: (35 * index).ms, duration: 280.ms).slideY(begin: 0.15, curve: Curves.easeOut),
      );
    }

    // Edit mode. StackFit.passthrough keeps every tile at its exact width.
    final wiggling = Stack(
      fit: StackFit.passthrough,
      children: [
        content,
        Positioned(
          top: 4,
          right: 4,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.25), shape: BoxShape.circle),
            child: const Icon(Icons.drag_indicator_rounded, color: Colors.white, size: 14),
          ),
        ),
      ],
    ).animate(onPlay: (c) => c.repeat(reverse: true), key: ValueKey('wiggle-$key')).rotate(begin: -0.005, end: 0.005, duration: 170.ms);

    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != key,
      onAcceptWithDetails: (d) => _move(order, d.data, key),
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        final isSpot = _dragging != null && _dragging != key; // somewhere the dragged tile can go
        return SizedBox(
          width: width,
          child: LongPressDraggable<String>(
            data: key,
            delay: const Duration(milliseconds: 160),
            hapticFeedbackOnStart: true,
            onDragStarted: () => setState(() => _dragging = key),
            onDragEnd: (_) => setState(() => _dragging = null),
            feedback: Material(
              type: MaterialType.transparency,
              child: SizedBox(width: width, child: Opacity(opacity: 0.94, child: Transform.scale(scale: 1.07, child: _content(key)))),
            ),
            childWhenDragging: Opacity(opacity: 0.25, child: content),
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.passthrough,
              children: [
                wiggling,
                // Every place the dragged tile can be dropped is outlined; the one under
                // your finger glows and shows an insertion bar ("goes before this tile").
                if (isSpot)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedContainer(
                        duration: 150.ms,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: hovering ? Colors.white.withValues(alpha: 0.24) : Colors.transparent,
                          border: Border.all(color: Colors.white.withValues(alpha: hovering ? 1 : 0.6), width: hovering ? 2.5 : 1.5),
                        ),
                      ).animate(onPlay: (c) => hovering ? c.stop() : c.repeat(reverse: true), key: ValueKey('spot-$key-$hovering')).fade(begin: hovering ? 1 : 0.45, end: 1, duration: 650.ms),
                    ),
                  ),
                if (hovering)
                  Positioned(
                    left: -8,
                    top: 6,
                    bottom: 6,
                    width: 4,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3), boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.7), blurRadius: 8)]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _blob(double size, double alpha) =>
      Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)));
}

class GlassRoundButton extends StatelessWidget {
  const GlassRoundButton({required this.icon, required this.onTap, required this.tooltip, this.highlighted = false});
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: highlighted ? Colors.white : Colors.white.withValues(alpha: 0.18),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: AnimatedSwitcher(
                duration: 250.ms,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                child: Icon(icon, key: ValueKey(icon), color: highlighted ? const Color(0xFF2E7F99) : Colors.white, size: 22),
              ),
            ),
          ),
        ),
      );
}

class _TotalBlock extends StatelessWidget {
  const _TotalBlock({required this.total});
  final int total;

  @override
  Widget build(BuildContext context) => Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: total.toDouble()),
          duration: 700.ms,
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(formatMoney(v.round(), withCode: false),
                    style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
                if (!Money.hidden) ...[
                  const SizedBox(width: 6),
                  Text(Money.code, style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value, this.tint});
  final Color? tint;
  final IconData icon;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: (Money.hidden ? null : tint) ?? Colors.white70, size: 15),
                const SizedBox(width: 4),
                Text(label, style: TextStyle(color: (Money.hidden ? null : tint) ?? Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatMoney(value, withCode: false), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ],
        ),
      );
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.account, required this.balance, this.onTap});
  final Account account;
  final int balance;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final negative = balance < 0;
    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          child: Column(
            children: [
              Text(account.name, maxLines: 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatMoney(balance, withCode: false),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: (negative && !Money.hidden) ? const Color(0xFFFFC4C4) : Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

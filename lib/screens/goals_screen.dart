import 'package:drift/drift.dart' hide Column;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../ui/tour.dart';
import '../util/format.dart';
import '../util/visuals.dart';

/// Savings goals: set a target, then add money as you save.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider).value ?? const <Goal>[];
    final entries = ref.watch(goalEntriesProvider).value ?? const <GoalEntry>[];
    int saved(int id) => entries.where((e) => e.goalId == id).fold<int>(0, (s, e) => s + e.amount);

    return PageScaffold(
      title: 'Savings goals',
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: KeyedSubtree(key: TourTargets.goalsAdd, child: GradientButton(label: 'ADD GOAL', icon: Icons.add_rounded, onPressed: () => _editGoal(context, ref, null))),
        ),
      ),
      body: goals.isEmpty
          ? const EmptyState(icon: Icons.flag_rounded, title: 'No goals yet', message: 'Save for something that matters: a trip, a phone, an emergency fund.')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                for (final g in goals)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _GoalCard(goal: g, saved: saved(g.id), onTap: () => _goalSheet(context, ref, g, saved(g.id))),
                  ),
              ],
            ),
    );
  }

  String _cheer(double ratio) {
    if (ratio >= 1) return 'Goal reached. Well done!';
    if (ratio >= 0.75) return 'Almost there!';
    if (ratio >= 0.5) return 'Halfway there, keep going.';
    if (ratio >= 0.25) return 'A good start.';
    return 'Every bit counts.';
  }

  Future<void> _goalSheet(BuildContext context, WidgetRef ref, Goal g, int saved) {
    final db = ref.read(dbProvider);
    final amount = TextEditingController();
    final ratio = g.targetAmount <= 0 ? 0.0 : saved / g.targetAmount;
    return showAppSheet<void>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(g.title, textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(_cheer(ratio), textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodyMedium),
          const SizedBox(height: 14),
          TextField(
            controller: amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: 'Amount${Money.hidden ? '' : ' (${Money.code})'}', prefixIcon: const Icon(Icons.savings_outlined)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 54,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                    icon: const Icon(Icons.remove_rounded),
                    label: const Text('Take out'),
                    onPressed: () async {
                      final v = int.tryParse(amount.text.trim());
                      if (v == null || v <= 0) return toast(ctx, 'Enter an amount.');
                      await db.into(db.goalEntries).insert(GoalEntriesCompanion.insert(goalId: g.id, amount: -v * 100, date: DateTime.now()));
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GradientButton(
                  label: 'Add money',
                  icon: Icons.add_rounded,
                  onPressed: () async {
                    final v = int.tryParse(amount.text.trim());
                    if (v == null || v <= 0) return toast(ctx, 'Enter an amount.');
                    await db.into(db.goalEntries).insert(GoalEntriesCompanion.insert(goalId: g.id, amount: v * 100, date: DateTime.now()));
                    if (saved + v * 100 >= g.targetAmount && g.completedAt == null) {
                      await (db.update(db.goals)..where((x) => x.id.equals(g.id))).write(GoalsCompanion(completedAt: Value(DateTime.now())));
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            icon: const Icon(Icons.edit_rounded),
            label: const Text('Edit goal'),
            onPressed: () {
              Navigator.pop(ctx);
              _editGoal(context, ref, g);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _editGoal(BuildContext context, WidgetRef ref, Goal? g) {
    final db = ref.read(dbProvider);
    final title = TextEditingController(text: g?.title ?? '');
    final target = TextEditingController(text: g == null ? '' : (g.targetAmount / 100).round().toString());
    DateTime? date = g?.targetDate;
    return showAppSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(g == null ? 'New goal' : 'Edit goal', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 14),
            TextField(controller: title, autofocus: g == null, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'What are you saving for?', prefixIcon: Icon(Icons.flag_rounded))),
            const SizedBox(height: 10),
            TextField(
              controller: target,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: 'Target amount${Money.hidden ? '' : ' (${Money.code})'}', prefixIcon: const Icon(Icons.savings_outlined)),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded),
              title: Text(date == null ? 'Target date (optional)' : DateFormat('d MMM yyyy').format(date!)),
              trailing: date == null ? null : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setSheet(() => date = null)),
              onTap: () async {
                final p = await showDatePicker(context: ctx, initialDate: date ?? DateTime.now().add(const Duration(days: 90)), firstDate: DateTime.now(), lastDate: DateTime(2100));
                if (p != null) setSheet(() => date = p);
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (g != null) ...[
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Remove'),
                        onPressed: () async {
                          if (!await confirm(ctx, 'Remove ${g.title}?', 'The money you added to it is forgotten. Your accounts are not touched.', action: 'Remove')) return;
                          await (db.delete(db.goals)..where((x) => x.id.equals(g.id))).go();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: GradientButton(
                    label: 'Save',
                    onPressed: () async {
                      final t = int.tryParse(target.text.trim());
                      if (title.text.trim().isEmpty || t == null || t <= 0) return toast(ctx, 'Add a name and a target amount.');
                      if (g == null) {
                        await db.into(db.goals).insert(GoalsCompanion.insert(title: title.text.trim(), targetAmount: t * 100, targetDate: Value(date)));
                      } else {
                        await (db.update(db.goals)..where((x) => x.id.equals(g.id))).write(GoalsCompanion(title: Value(title.text.trim()), targetAmount: Value(t * 100), targetDate: Value(date)));
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal, required this.saved, required this.onTap});
  final Goal goal;
  final int saved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratio = goal.targetAmount <= 0 ? 0.0 : saved / goal.targetAmount;
    final done = ratio >= 1;
    final tone = done ? AppColors.income : AppColors.teal;
    final daysLeft = goal.targetDate?.difference(DateTime.now()).inDays;
    return ToneCard(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    VisualAvatar(name: goal.title, stored: goal.icon, fallbackIcon: done ? Icons.emoji_events_rounded : Icons.flag_rounded, colorValue: done ? 0xFFA6D8A0 : 0xFF8CC7B5, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(goal.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          if (goal.targetDate != null)
                            Text(done ? 'Reached' : (daysLeft! < 0 ? 'Target date passed' : '$daysLeft days left'), style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: tone.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                      child: Text('${(ratio * 100).clamp(0, 999).round()}%', style: TextStyle(fontWeight: FontWeight.w800, color: tone)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 9, color: tone, backgroundColor: tone.withValues(alpha: 0.18)),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('${formatMoney(saved, withCode: false)} / ${formatMoney(goal.targetAmount, withCode: false)}', style: const TextStyle(fontWeight: FontWeight.w700)),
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

import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'transaction_form.dart';
import 'widgets.dart';

/// Group spending around trips, weddings, projects…
class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(eventsProvider).value ?? const <Event>[];
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    int spentOn(int id) => txs.where((t) => t.eventId == id && t.kind == 1).fold<int>(0, (s, t) => s + t.amount);

    return PageScaffold(
      title: 'Events',
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add',
        onPressed: () => editEvent(context, ref, null),
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      body: events.isEmpty
          ? const EmptyState(icon: Icons.event_rounded, title: 'No events yet', message: 'Create an event like "Umrah trip" and link transactions to it.')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              itemCount: events.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final e = events[i];
                return SoftCard(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventDetailScreen(eventId: e.id))),
                  child: Row(
                    children: [
                      VisualAvatar(name: e.name, fallbackIcon: Icons.event_rounded, seed: e.id),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            if (e.startDate != null)
                              Text(
                                '${DateFormat('d MMM yyyy').format(e.startDate!)}${e.endDate != null ? ' – ${DateFormat('d MMM yyyy').format(e.endDate!)}' : ''}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      Text(formatMoney(spentOn(e.id)), style: TextStyle(fontWeight: FontWeight.w700, color: Money.hidden ? null : AppColors.expense)),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.eventId});
  final int eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = (ref.watch(eventsProvider).value ?? const <Event>[]).where((e) => e.id == eventId).firstOrNull;
    final txs = (ref.watch(transactionsProvider).value ?? const <Transaction>[]).where((t) => t.eventId == eventId).toList();
    if (event == null) return const Scaffold(body: SizedBox());
    final spent = txs.where((t) => t.kind == 1).fold<int>(0, (s, t) => s + t.amount);
    final earned = txs.where((t) => t.kind == 0).fold<int>(0, (s, t) => s + t.amount);

    return PageScaffold(
      title: event.name,
      actions: [HeaderIcon(icon: Icons.edit_rounded, onTap: () => editEvent(context, ref, event))],
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradientButton(
            label: 'ADD TRANSACTION',
            icon: Icons.add_rounded,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionFormScreen(initialEventId: eventId))),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Row(
            children: [
              Expanded(child: _stat(context, 'Spent', spent, AppColors.expense)),
              const SizedBox(width: 12),
              Expanded(child: _stat(context, 'Received', earned, AppColors.income)),
            ],
          ),
          if ((event.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            SoftCard(child: Text(event.description!)),
          ],
          const SectionTitle('Transactions'),
          if (txs.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing linked yet'))) else DayGroups(txs: txs),
        ],
      ),
    );
  }

  Widget _stat(BuildContext context, String label, int v, Color c) => SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, child: Text(formatMoney(v), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c))),
          ],
        ),
      );
}

Future<int?> editEvent(BuildContext context, WidgetRef ref, Event? event) {
  final db = ref.read(dbProvider);
  final name = TextEditingController(text: event?.name ?? '');
  final desc = TextEditingController(text: event?.description ?? '');
  DateTime? start = event?.startDate;
  DateTime? end = event?.endDate;

  return showAppSheet<int>(
    context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      Future<void> pick(bool isStart) async {
        final d = await showDatePicker(
          context: ctx,
          initialDate: (isStart ? start : end) ?? DateTime.now(),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (d != null) setSheet(() => isStart ? start = d : end = d);
      }

      String fmt(DateTime? d) => d == null ? 'Not set' : DateFormat('d MMM yyyy').format(d);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(event == null ? 'New event' : 'Edit event', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: name, autofocus: event == null, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Event name')),
          const SizedBox(height: 12),
          TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description (optional)')),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: () => pick(true), child: Text('Start: ${fmt(start)}'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: () => pick(false), child: Text('End: ${fmt(end)}'))),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (event != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (!await confirm(ctx, 'Delete ${event.name}?', 'Linked transactions stay, but lose the event link.', action: 'Delete')) return;
                      await (db.update(db.transactions)..where((t) => t.eventId.equals(event.id))).write(const TransactionsCompanion(eventId: Value(null)));
                      await (db.delete(db.events)..where((e) => e.id.equals(event.id))).go();
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Delete'),
                  ),
                ),
              Expanded(
                child: GradientButton(
                  label: 'Save',
                  onPressed: () async {
                    final n = name.text.trim();
                    if (n.isEmpty) {
                      toast(ctx, 'Please enter a name.');
                      return;
                    }
                    final d = desc.text.trim().isEmpty ? null : desc.text.trim();
                    int id;
                    if (event == null) {
                      id = await db.into(db.events).insert(EventsCompanion.insert(name: n, description: Value(d), startDate: Value(start), endDate: Value(end)));
                    } else {
                      await (db.update(db.events)..where((e) => e.id.equals(event.id))).write(EventsCompanion(name: Value(n), description: Value(d), startDate: Value(start), endDate: Value(end)));
                      id = event.id;
                    }
                    if (ctx.mounted) Navigator.pop(ctx, id);
                  },
                ),
              ),
            ],
          ),
        ],
      );
    }),
  );
}

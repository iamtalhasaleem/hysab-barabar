import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/inbox.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';

/// Budget alerts, weekly summaries, loan due dates and other useful notes (latest 100).
/// The daily reminder settings live in Settings.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  Set<String> _unreadAtOpen = {};

  @override
  void initState() {
    super.initState();
    final p = ref.read(prefsProvider);
    if (p != null) {
      _unreadAtOpen = {for (final i in Inbox.items(p).where((i) => !i.read)) i.id};
      WidgetsBinding.instance.addPostFrameCallback((_) => Inbox.markAllRead(p)); // the bell clears once you look
    }
  }

  (IconData, Color) _look(String type) => switch (type) {
        'budget' => (Icons.donut_small_rounded, const Color(0xFFF08A3C)),
        'summary' => (Icons.calendar_view_week_rounded, AppColors.periwinkle),
        'loan' => (Icons.handshake_rounded, AppColors.people),
        'backup' => (Icons.cloud_done_rounded, AppColors.teal),
        'goal' => (Icons.emoji_events_rounded, AppColors.income),
        _ => (Icons.info_rounded, AppColors.teal),
      };

  String _ago(int ts) {
    final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts));
    if (d.inMinutes < 1) return 'Just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    if (d.inDays < 7) return '${d.inDays} d ago';
    return DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(ts));
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(prefsProvider);
    final notificationsOn = ref.watch(settingsProvider.select((s) => s.notificationsOn));
    return PageScaffold(
      title: 'Notifications',
      actions: [
        if (p != null)
          HeaderIcon(
            icon: Icons.delete_sweep_outlined,
            tooltip: 'Clear all',
            onTap: () async {
              if (Inbox.items(p).isEmpty) return;
              if (await confirm(context, 'Clear all notifications?', 'This empties the list.', action: 'Clear')) await Inbox.clear(p);
            },
          ),
      ],
      body: p == null
          ? const SizedBox()
          : ValueListenableBuilder<int>(
              valueListenable: Inbox.changes,
              builder: (context, _, __) {
                final items = Inbox.items(p);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                  children: [
                    if (!notificationsOn)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: AppColors.expense.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.expense.withValues(alpha: 0.3))),
                        child: const Row(
                          children: [
                            Icon(Icons.notifications_off_rounded, color: AppColors.expense),
                            SizedBox(width: 10),
                            Expanded(child: Text('Phone notifications are off in Settings. You will still see updates here.')),
                          ],
                        ),
                      ),
                    if (items.isEmpty)
                      const SizedBox(height: 360, child: EmptyState(icon: Icons.notifications_none_rounded, title: 'All quiet', message: 'Budget alerts, weekly summaries and loan reminders will show up here.'))
                    else
                      for (final i in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Builder(builder: (context) {
                            final (icon, color) = _look(i.type);
                            final fresh = _unreadAtOpen.contains(i.id);
                            return ToneCard(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                                      child: Icon(icon, color: color),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(child: Text(i.title, style: TextStyle(fontWeight: fresh ? FontWeight.w800 : FontWeight.w600, fontSize: 15))),
                                              if (fresh) Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.expense, shape: BoxShape.circle)),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(InboxItem.showAmounts(i.body), style: Theme.of(context).textTheme.bodyMedium),
                                          const SizedBox(height: 6),
                                          Text(_ago(i.ts), style: Theme.of(context).textTheme.bodySmall),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ),
                  ],
                );
              },
            ),
    );
  }
}

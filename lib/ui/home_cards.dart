import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../screens/settings_screen.dart';
import '../services/backup_service.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import 'kit.dart';

/// Gentle reminders at the top of Home: back up your data, protect it with a passcode.
class HomeNudges extends ConsumerWidget {
  const HomeNudges({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final txCount = ref.watch(transactionsProvider).value?.length ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    const month = 30 * 24 * 3600 * 1000;
    final needsBackup = txCount >= 5 && now - s.lastSharedBackupMs > month && now > s.backupNudgeSnoozeMs;
    final needsPasscode = txCount >= 3 && s.passcodeHash == null && !s.passcodeNudgeDismissed;

    return Column(
      children: [
        if (needsBackup)
          _Nudge(
            icon: Icons.cloud_upload_rounded,
            title: 'Back up your data',
            body: s.lastSharedBackupMs == 0 ? 'Everything lives only on this phone. Send a copy to Drive or WhatsApp.' : 'It has been over a month since your last shared backup.',
            action: 'Back up now',
            onAction: () async {
              final r = await BackupService.shareBackup(ref.read(dbProvider));
              if (r.ok) n.update((x) => x.copyWith(lastSharedBackupMs: DateTime.now().millisecondsSinceEpoch));
            },
            onDismiss: () => n.update((x) => x.copyWith(backupNudgeSnoozeMs: DateTime.now().millisecondsSinceEpoch + 7 * 24 * 3600 * 1000)),
          ),
        if (needsPasscode)
          _Nudge(
            icon: Icons.lock_outline_rounded,
            title: 'Protect your data',
            body: 'Set a passcode or fingerprint so only you can open the app.',
            action: 'Set up',
            onAction: () async => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            onDismiss: () => n.update((x) => x.copyWith(passcodeNudgeDismissed: true)),
          ),
      ],
    );
  }
}

class _Nudge extends StatelessWidget {
  const _Nudge({required this.icon, required this.title, required this.body, required this.action, required this.onAction, required this.onDismiss});
  final IconData icon;
  final String title;
  final String body;
  final String action;
  final Future<void> Function() onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ToneCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(body, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap, alignment: Alignment.centerLeft),
                      onPressed: onAction,
                      child: Text(action, style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.close_rounded, size: 18), tooltip: 'Not now', onPressed: onDismiss),
            ],
          ),
        ),
      ),
    );
  }
}

/// "How this month compares" recap.
class HomeEngagement extends ConsumerWidget {
  const HomeEngagement({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    if (txs.isEmpty) return const SizedBox.shrink();
    final cats = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final now = DateTime.now();

    // Recap: expenses so far this month vs the same days last month.
    final lastStart = DateTime(now.year, now.month - 1);
    final lastEnd = DateTime(lastStart.year, lastStart.month, now.day.clamp(1, DateUtils.getDaysInMonth(lastStart.year, lastStart.month)), 23, 59, 59);
    final thisByCat = <int?, int>{};
    final lastByCat = <int?, int>{};
    for (final t in txs.where((t) => t.kind == 1)) {
      if (t.date.year == now.year && t.date.month == now.month) {
        thisByCat.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
      } else if (!t.date.isBefore(lastStart) && !t.date.isAfter(lastEnd)) {
        lastByCat.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
      }
    }
    final thisTotal = thisByCat.values.fold<int>(0, (a, b) => a + b);
    final lastTotal = lastByCat.values.fold<int>(0, (a, b) => a + b);

    String? recap;
    String? shareText;
    var up = false;
    if (lastTotal > 0) {
      final pct = ((thisTotal - lastTotal) * 100 / lastTotal).round();
      up = pct > 0;
      final headline = pct == 0 ? 'Spending is level with last month so far.' : 'You have spent ${pct.abs()}% ${up ? 'more' : 'less'} than at this point last month.';
      // The category that moved the most
      int? bestCat;
      var bestDelta = 0;
      for (final id in {...thisByCat.keys, ...lastByCat.keys}) {
        final d = (thisByCat[id] ?? 0) - (lastByCat[id] ?? 0);
        if (d.abs() > bestDelta.abs()) {
          bestDelta = d;
          bestCat = id;
        }
      }
      final name = cats.where((c) => c.id == bestCat).map((c) => c.name).firstOrNull;
      final detail = name == null || bestDelta == 0 ? '' : ' $name moved the most (${bestDelta > 0 ? '+' : '-'}${formatMoney(bestDelta.abs(), withCode: false)}).';
      recap = '$headline$detail';
      shareText = 'Hysab Barabar, this month so far: spent ${formatMoney(thisTotal)}. $recap';
    }

    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        children: [
          if (recap != null) ...[
            ToneCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: (up ? AppColors.expense : AppColors.income).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(15)),
                      child: Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: up ? AppColors.expense : AppColors.income),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('This month so far', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(recap, style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.ios_share_rounded, color: scheme.primary, size: 20),
                      tooltip: 'Share summary',
                      onPressed: () => SharePlus.instance.share(ShareParams(text: shareText!)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

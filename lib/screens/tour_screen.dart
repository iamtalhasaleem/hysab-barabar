import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../ui/kit.dart';

/// One tour you can pick: the whole app, or a single feature.
class TourInfo {
  const TourInfo(this.id, this.title, this.blurb, this.icon, this.color);
  final String id;
  final String title;
  final String blurb;
  final IconData icon;
  final Color color;
}

const tourInfos = <TourInfo>[
  TourInfo('add', 'Adding transactions', 'Expenses, income, transfers and loans, with notes, photos and repeats', Icons.add_circle_rounded, AppColors.teal),
  TourInfo('tabs', 'The four tabs', 'Home, Money, People and Insights, and the endless swipe', Icons.swipe_rounded, AppColors.periwinkle),
  TourInfo('privacy', 'Privacy and lock', 'Hide your amounts and protect the app with a passcode', Icons.lock_rounded, Color(0xFF7FB8E6)),
  TourInfo('accounts', 'Accounts', 'Cash, bank and wallets, balances, deactivating', Icons.account_balance_wallet_rounded, AppColors.teal),
  TourInfo('categories', 'Categories', 'Colours, icons, photos, grid or list, drag to reorder', Icons.category_rounded, AppColors.peach),
  TourInfo('budgets', 'Budgets', 'Limits, the colour rules, liquid tiles and alerts', Icons.donut_small_rounded, Color(0xFFF08A3C)),
  TourInfo('people', 'People and loans', 'Loan given and received, due dates, settle up, history', Icons.people_alt_rounded, AppColors.people),
  TourInfo('goals', 'Savings goals', 'Set a target and watch the progress fill up', Icons.flag_rounded, AppColors.income),
  TourInfo('reports', 'History and reports', 'Find anything, and create a PDF report for any period', Icons.picture_as_pdf_rounded, AppColors.expense),
  TourInfo('backup', 'Backups', 'Scheduled backups, sharing a copy, restoring', Icons.cloud_done_rounded, AppColors.teal),
  TourInfo('notifications', 'Notifications and streaks', 'The bell, alerts, reminders and the logging flame', Icons.notifications_active_rounded, Color(0xFFF08A3C)),
];

/// Pick the complete tour or a single feature. Pops with the chosen tour's id.
class TourScreen extends StatelessWidget {
  const TourScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PageScaffold(
      title: 'App tour',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context, 'full'),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2E9A93), Color(0xFF5870C8)]),
                boxShadow: [BoxShadow(color: const Color(0xFF5870C8).withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8))],
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Complete app tour', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                        SizedBox(height: 2),
                        Text('A walk through every feature, start to finish', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
          const SectionTitle('Or learn one feature'),
          for (final t in tourInfos)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ToneCard(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => Navigator.pop(context, t.id),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: t.color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(15)),
                            child: Icon(t.icon, color: t.color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                                const SizedBox(height: 2),
                                Text(t.blurb, style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                          Icon(Icons.play_circle_outline_rounded, color: scheme.primary),
                        ],
                      ),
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

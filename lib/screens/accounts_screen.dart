import 'package:drift/drift.dart' hide Column;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../ui/tour.dart';
import '../util/account_type.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'account_edit_screen.dart';

const accountTypeLabels = {
  'cash': 'Cash',
  'bank': 'Bank',
  'wallet': 'Wallet',
  'savings': 'Savings',
  'card': 'Card',
  'other': 'Other',
};

/// Manage all accounts: activate, deactivate and edit (accounts are never deleted). Deactivated
/// accounts live in a collapsed section.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _showInactive = false;
  bool _showActive = true;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(allAccountsProvider).value ?? const <Account>[];
    final balances = ref.watch(balancesProvider);
    final total = ref.watch(totalBalanceProvider);
    final active = all.where((a) => !a.archived).toList();
    final inactive = all.where((a) => a.archived).toList();

    return PageScaffold(
      title: 'All Accounts',
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: KeyedSubtree(key: TourTargets.accountsAdd, child: GradientButton(label: 'ADD ACCOUNT', icon: Icons.add_rounded, onPressed: () => editAccount(context, ref, null))),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _TotalCard(total: total, active: active.length, inactive: inactive.length).animate().fadeIn(duration: 300.ms).slideY(begin: 0.05),
          const SizedBox(height: 16),
          if (all.isEmpty)
            const SizedBox(height: 300, child: EmptyState(icon: Icons.account_balance_wallet_rounded, title: 'No accounts yet', message: 'Tap Add account to create your first one.'))
          else ...[
            _group(
              AppColors.teal,
              [
            GroupHeader(
              title: 'Active',
              count: active.length,
              icon: Icons.check_circle_rounded,
              color: AppColors.teal,
              open: _showActive,
              onTap: () => setState(() => _showActive = !_showActive),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _showActive
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: active.isEmpty
                          ? const SoftCard(child: Text('No active accounts. Activate one below or add a new account.'))
                          : Column(children: [
                              for (var i = 0; i < active.length; i++)
                                KeyedSubtree(key: i == 0 ? TourTargets.accountsFirst : null, child: _tile(context, active[i], balances[active[i].id] ?? 0).animate().fadeIn(delay: (40 * i).ms, duration: 260.ms).slideX(begin: 0.06)),
                            ]),
                    )
                  : const SizedBox(width: double.infinity),
            ),
              ],
            ),
            if (inactive.isNotEmpty) ...[
              const SizedBox(height: 14),
              _group(
                AppColors.expense,
                [
              GroupHeader(
                title: 'Deactivated',
                icon: Icons.pause_circle_rounded,
                color: AppColors.expense,
                count: inactive.length,
                open: _showInactive,
                onTap: () => setState(() => _showInactive = !_showInactive),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _showInactive
                    ? Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(children: [for (final a in inactive) _tile(context, a, balances[a.id] ?? 0)]),
                      )
                    : const SizedBox(width: double.infinity),
              ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// A section: header and its accounts inside one tinted container.
  Widget _group(Color tone, List<Widget> children) => Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: tone.withValues(alpha: 0.28)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  /// Tap an account: Edit, or Activate / Deactivate.
  Future<void> _options(Account a) async {
    final db = ref.read(dbProvider);
    await showAppSheet<void>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AccountAvatar(account: a, size: 46),
              const SizedBox(width: 12),
              Expanded(child: Text(a.name, style: Theme.of(ctx).textTheme.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: 'Edit',
            icon: Icons.edit_rounded,
            onPressed: () {
              Navigator.pop(ctx);
              editAccount(context, ref, a);
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 54,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              icon: Icon(a.archived ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded),
              label: Text(a.archived ? 'Activate' : 'Deactivate'),
              onPressed: () async {
                final turningOff = !a.archived;
                final ok = await confirm(
                  ctx,
                  turningOff ? 'Deactivate ${a.name}?' : 'Activate ${a.name}?',
                  turningOff ? 'It will be hidden from Home and the add form. Its transactions are kept.' : 'It will show up again.',
                  action: turningOff ? 'Deactivate' : 'Activate',
                );
                if (!ok) return;
                await (db.update(db.accounts)..where((x) => x.id.equals(a.id))).write(AccountsCompanion(archived: Value(turningOff)));
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, Account a, int balance) {
    final scheme = Theme.of(context).colorScheme;
    final tone = colorFor(a.colorValue, a.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: a.archived ? 0.8 : 1,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [tone.withValues(alpha: a.archived ? 0.08 : 0.16), scheme.surface],
            ),
            border: Border.all(color: tone.withValues(alpha: a.archived ? 0.18 : 0.28)),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(26),
              onTap: () => _options(a),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    AccountAvatar(account: a),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (a.archived)
                            Container(
                              margin: const EdgeInsets.only(top: 3),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: AppColors.expense.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.pause_circle_rounded, size: 16, color: AppColors.expense),
                            )
                          else
                            Text(accountTypeLabels[inferAccountType(a.name, a.type)] ?? 'Other', style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Text(formatMoney(balance), style: TextStyle(fontWeight: FontWeight.w800, color: (balance < 0 && !Money.hidden) ? AppColors.expense : null)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient summary at the top, in the same style as the other app cards.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.total, required this.active, required this.inactive});
  final int total;
  final int active;
  final int inactive;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? const [Color(0xFF1F5E5B), Color(0xFF34457F)] : const [Color(0xFF2E9A93), Color(0xFF5870C8)];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.32), blurRadius: 24, offset: const Offset(0, 12))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(top: -50, right: -40, child: _blob(170, 0.10)),
            Positioned(bottom: -60, left: -40, child: _blob(180, 0.07)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Column(
                children: [
                  const Text('What you have', style: TextStyle(color: Colors.white70, fontSize: 14)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(formatMoney(total, withCode: false), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
                        if (!Money.hidden) ...[
                          const SizedBox(width: 6),
                          Text(Money.code, style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Pill(icon: Icons.check_circle_rounded, text: '$active active'),
                      const SizedBox(width: 10),
                      _Pill(icon: Icons.pause_circle_rounded, text: '$inactive deactivated'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(double s, double a) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: a)));
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ]),
      );
}

/// Tappable header that opens / closes the deactivated list.
class GroupHeader extends StatelessWidget {
  const GroupHeader({required this.title, required this.icon, required this.color, required this.count, required this.open, required this.onTap});
  final String title;
  final IconData icon;
  final Color color;
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: color.withValues(alpha: 0.25))),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(13)),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$title ($count)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(open ? 'Tap to hide' : 'Tap to show', style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 250),
                child: Icon(Icons.expand_more_rounded, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the full-page account editor. Returns the account id when saved.
Future<int?> editAccount(BuildContext context, WidgetRef ref, Account? account) {
  return Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => AccountEditScreen(account: account)));
}

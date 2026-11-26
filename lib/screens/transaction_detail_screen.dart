import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../services/notifications.dart';
import '../ui/kit.dart';
import '../util/format.dart';
import '../util/visuals.dart';
import 'transaction_form.dart';
import 'widgets.dart' show txColor;

/// A transaction, read-only. Nothing here can change by an accidental touch:
/// Edit and Delete are buttons in the top right.
class TransactionDetailScreen extends ConsumerWidget {
  const TransactionDetailScreen({super.key, required this.txId});
  final int txId;

  static const _kinds = ['Income', 'Expense', 'Transfer', 'Loan given', 'Loan received'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
    final tx = txs.where((t) => t.id == txId).firstOrNull;
    if (tx == null) return const Scaffold(body: SizedBox());
    final cats = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final accounts = ref.watch(allAccountsProvider).value ?? const <Account>[];
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final scheme = Theme.of(context).colorScheme;

    final cat = cats.where((c) => c.id == tx.categoryId).firstOrNull;
    final party = parties.where((p) => p.id == tx.partyId).firstOrNull;
    String account(int? id) => accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? '';
    final isTransfer = tx.kind == 2;
    final isPeople = tx.kind >= 3;
    final color = txColor(tx.kind);
    final title = isTransfer ? 'Transfer' : (isPeople ? (party?.name ?? 'Person') : (cat?.name ?? 'Uncategorised'));
    final amount = switch (tx.kind) {
      0 || 4 => formatMoney(tx.amount, sign: true),
      1 || 3 => formatMoney(-tx.amount),
      _ => formatMoney(tx.amount),
    };

    Widget avatar;
    if (isTransfer) {
      avatar = const VisualAvatar(name: 'Transfer', fallbackIcon: Icons.swap_horiz_rounded, colorValue: 0xFF9DB4E8, size: 64);
    } else if (isPeople) {
      avatar = VisualAvatar(name: title, stored: party?.icon, fallbackIcon: party?.icon == null ? Icons.people_alt_rounded : null, colorValue: party?.colorValue ?? 0xFFC7B5E6, seed: tx.partyId ?? 0, size: 64);
    } else {
      avatar = CategoryAvatar(category: cat, size: 64);
    }

    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))),
              const SizedBox(width: 12),
              Flexible(flex: 2, child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
            ],
          ),
        );

    final rows = <Widget>[
      row(Icons.swap_vert_rounded, 'Type', _kinds[tx.kind.clamp(0, 4)]),
      if (!isTransfer && !isPeople) row(Icons.category_rounded, 'Category', cat?.name ?? 'Uncategorised'),
      if (isPeople) row(Icons.person_rounded, 'Person', party?.name ?? ''),
      row(Icons.account_balance_wallet_rounded, isTransfer ? 'From account' : 'Account', account(tx.accountId)),
      if (isTransfer) row(Icons.login_rounded, 'To account', account(tx.toAccountId)),
      row(Icons.event_rounded, 'Date', DateFormat('EEE, d MMM yyyy').format(tx.date)),
      if (tx.dueDate != null) row(Icons.alarm_on_rounded, 'Due date', DateFormat('EEE, d MMM yyyy').format(tx.dueDate!)),
      if (tx.note.trim().isNotEmpty) row(Icons.notes_rounded, 'Note', tx.note.trim()),
      if ((tx.place ?? '').isNotEmpty) row(Icons.place_outlined, 'Place', tx.place!),
      if (tx.tags.trim().isNotEmpty) row(Icons.sell_outlined, 'Tags', tx.tags),
    ];
    final hasReceipt = tx.imagePath != null && File(tx.imagePath!).existsSync();

    return PageScaffold(
      title: 'Transaction',
      actions: [
        HeaderIcon(
          icon: Icons.edit_rounded,
          tooltip: 'Edit',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionFormScreen(existing: tx))),
        ),
        HeaderIcon(
          icon: Icons.delete_outline_rounded,
          tooltip: 'Delete',
          onTap: () async {
            if (!await confirm(context, 'Delete transaction?', 'This cannot be undone.', action: 'Delete')) return;
            if (!context.mounted) return;
            final db = ref.read(dbProvider);
            final messenger = ScaffoldMessenger.of(context);
            await (db.delete(db.transactions)..where((t) => t.id.equals(tx.id))).go();
            await ReminderService.instance.cancelLoan(tx.id);
            if (context.mounted) Navigator.of(context).pop();
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                content: const Text('Transaction deleted'),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 6),
                action: SnackBarAction(label: 'Undo', onPressed: () => db.into(db.transactions).insert(tx.toCompanion(false))),
              ));
          },
        ),
      ],
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradientButton(
            label: 'REPEAT THIS',
            icon: Icons.copy_rounded,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionFormScreen(existing: tx, asCopy: true))),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          ToneCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
              child: Column(
                children: [
                  avatar,
                  const SizedBox(height: 12),
                  Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(amount, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Money.hidden ? null : color)),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                    child: Text(_kinds[tx.kind.clamp(0, 4)], style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  rows[i],
                  if (i < rows.length - 1) Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
                ],
              ],
            ),
          ),
          if (hasReceipt) ...[
            const SectionTitle('Receipt'),
            GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  backgroundColor: Colors.transparent,
                  insetPadding: const EdgeInsets.all(16),
                  child: InteractiveViewer(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(File(tx.imagePath!)))),
                ),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.file(File(tx.imagePath!), height: 220, width: double.infinity, fit: BoxFit.cover, cacheWidth: 900)),
            ),
          ],
          const SizedBox(height: 10),
          Center(child: Text('Added ${DateFormat('d MMM yyyy, h:mm a').format(tx.createdAt)}', style: Theme.of(context).textTheme.bodySmall)),
        ],
      ),
    );
  }
}

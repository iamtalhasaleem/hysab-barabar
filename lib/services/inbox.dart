import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import '../util/format.dart';

class InboxItem {
  InboxItem({required this.id, required this.type, required this.title, required this.body, required this.ts, this.read = false});
  final String id;
  final String type; // budget, summary, loan, backup, goal, info
  final String title;
  final String body;
  final int ts;
  bool read;

  Map<String, dynamic> toJson() => {'id': id, 'type': type, 'title': title, 'body': body, 'ts': ts, 'read': read};
  factory InboxItem.fromJson(Map<String, dynamic> j) =>
      InboxItem(id: '${j['id']}', type: '${j['type']}', title: '${j['title']}', body: '${j['body']}', ts: (j['ts'] as num).toInt(), read: j['read'] == true);

  /// Amounts are stored as ⟦minor units⟧ and printed when shown, so the lock can mask them.
  static final _amount = RegExp('⟦(-?\\d+)⟧');
  static String showAmounts(String text) => text.replaceAllMapped(_amount, (m) => formatMoney(int.parse(m.group(1)!)));
  static String amount(int minor) => '⟦$minor⟧';
}

/// The in-app notification feed: budget alerts, weekly summaries, loan due dates and other
/// useful notes. Keeps the latest 100. Stored on the phone only.
class Inbox {
  static const _key = 'inbox';
  static const limit = 100;

  /// Bumps whenever the feed changes so screens can refresh.
  static final changes = ValueNotifier<int>(0);

  static List<InboxItem> items(SharedPreferences p) {
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      return [for (final j in jsonDecode(raw) as List) InboxItem.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(SharedPreferences p, List<InboxItem> list) async {
    await p.setString(_key, jsonEncode([for (final i in list.take(limit)) i.toJson()]));
    changes.value++;
  }

  static int unread(SharedPreferences p) => items(p).where((i) => !i.read).length;

  static Future<void> add(SharedPreferences p, {required String type, required String title, required String body}) async {
    final list = items(p);
    final now = DateTime.now().millisecondsSinceEpoch;
    list.insert(0, InboxItem(id: '$now-${list.length}', type: type, title: title, body: body, ts: now));
    await _save(p, list);
  }

  static Future<void> markAllRead(SharedPreferences p) async {
    final list = items(p);
    if (list.every((i) => i.read)) return;
    for (final i in list) {
      i.read = true;
    }
    await _save(p, list);
  }

  static Future<void> clear(SharedPreferences p) async {
    await p.remove(_key);
    changes.value++;
  }
}

/// Looks at your data when the app opens and adds anything worth telling you.
class InboxJobs {
  static Future<void> run(AppDatabase db, SharedPreferences p) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final txs = await db.select(db.transactions).get();
    if (txs.isEmpty) return;

    // Last week's summary, once, after the week is over.
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final lastMonday = thisMonday.subtract(const Duration(days: 7));
    final weekKey = 'inboxWeek-${lastMonday.year}-${lastMonday.month}-${lastMonday.day}';
    if (!(p.getBool(weekKey) ?? false)) {
      final week = txs.where((t) => !t.date.isBefore(lastMonday) && t.date.isBefore(thisMonday)).toList();
      await p.setBool(weekKey, true);
      if (week.isNotEmpty) {
        final spent = week.where((t) => t.kind == 1).fold<int>(0, (s, t) => s + t.amount);
        final earned = week.where((t) => t.kind == 0).fold<int>(0, (s, t) => s + t.amount);
        final byCat = <int?, int>{};
        for (final t in week.where((t) => t.kind == 1)) {
          byCat.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
        }
        String top = '';
        if (byCat.isNotEmpty) {
          final best = byCat.entries.reduce((a, b) => a.value >= b.value ? a : b);
          final cat = (await db.select(db.categories).get()).where((c) => c.id == best.key).map((c) => c.name).firstOrNull;
          if (cat != null) top = ' Biggest: $cat (${InboxItem.amount(best.value)}).';
        }
        await Inbox.add(p,
            type: 'summary',
            title: 'Your week in review',
            body: 'Last week you spent ${InboxItem.amount(spent)} and earned ${InboxItem.amount(earned)} across ${week.length} entries.$top');
      }
    }

    // Loans that fell due.
    final parties = await db.select(db.parties).get();
    final balances = <int, int>{};
    for (final t in txs) {
      final id = t.partyId;
      if (id == null) continue;
      if (t.kind == 3) balances.update(id, (v) => v + t.amount, ifAbsent: () => t.amount);
      if (t.kind == 4) balances.update(id, (v) => v - t.amount, ifAbsent: () => -t.amount);
    }
    for (final t in txs.where((t) => t.dueDate != null && !t.dueDate!.isAfter(today) && t.partyId != null)) {
      final key = 'inboxDue-${t.id}';
      if (p.getBool(key) ?? false) continue;
      await p.setBool(key, true);
      final bal = balances[t.partyId] ?? 0;
      if (bal == 0) continue; // already settled
      final name = parties.where((x) => x.id == t.partyId).map((x) => x.name).firstOrNull ?? 'Someone';
      await Inbox.add(p,
          type: 'loan',
          title: t.kind == 3 ? 'Loan due: $name' : 'Repayment due: $name',
          body: t.kind == 3 ? '$name was due to pay you back. Balance: ${InboxItem.amount(bal.abs())}.' : 'You were due to pay $name back. Balance: ${InboxItem.amount(bal.abs())}.');
    }
  }
}

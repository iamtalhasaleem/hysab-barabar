import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';
import 'providers.dart';

/// How many transactions use each category (for "most used first").
final categoryUsageProvider = Provider<Map<int, int>>((ref) {
  final txs = ref.watch(transactionsProvider).value ?? const <Transaction>[];
  final out = <int, int>{};
  for (final t in txs) {
    final id = t.categoryId;
    if (id != null) out.update(id, (v) => v + 1, ifAbsent: () => 1);
  }
  return out;
});

/// Orders [cats]: the user's saved order first, then everything else with the
/// most-used categories ahead of the rarely used ones.
List<Category> orderCategories(List<Category> cats, List<String> saved, Map<int, int> usage) {
  final byId = {for (final c in cats) '${c.id}': c};
  final out = <Category>[];
  for (final id in saved) {
    final c = byId.remove(id);
    if (c != null) out.add(c);
  }
  final rest = byId.values.toList()
    ..sort((a, b) {
      final u = (usage[b.id] ?? 0).compareTo(usage[a.id] ?? 0);
      return u != 0 ? u : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return [...out, ...rest];
}

/// New saved order after moving [movedId] to just before [targetId], given the
/// ids currently [shown] (in display order). Ids saved for other lists are kept.
List<String> reorderSaved({
  required List<String> saved,
  required List<int> shown,
  required int movedId,
  required int targetId,
}) {
  final next = [...shown]..remove(movedId);
  final at = next.indexOf(targetId);
  next.insert(at < 0 ? next.length : at, movedId);
  final ids = [for (final id in next) '$id'];
  return [...ids, ...saved.where((s) => !ids.contains(s))];
}

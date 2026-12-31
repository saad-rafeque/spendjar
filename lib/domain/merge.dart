import 'dart:convert';

import '../data/models.dart';

/// Everything the user recorded, as held by one phone or one file.
class Snapshot {
  const Snapshot(
    this.categories,
    this.expenses, {
    this.budgets = const [],
    this.totalBudget,
    this.debts = const [],
    this.repeats = const [],
    this.deleted = const {},
    this.currency,
    this.skipped = 0,
  });

  final List<Category> categories;
  final List<Expense> expenses;
  final List<Budget> budgets;

  /// The limit for the whole month. Null in a backup file: the one on the phone stays.
  final Budget? totalBudget;
  final List<Debt> debts;
  final List<Repeat> repeats;

  /// When things were deleted (see [deletedKey]), in epoch milliseconds.
  /// Needed so another phone's copy doesn't bring them back.
  final Map<String, int> deleted;

  /// Null when the file names no currency this app knows.
  final Currency? currency;

  /// Entries that were damaged and left out.
  final int skipped;

  bool get hasRecords => expenses.isNotEmpty || budgets.isNotEmpty || totalBudget != null || debts.isNotEmpty || repeats.isNotEmpty;
}

String deletedKey(String table, String id) => '$table:$id';

/// The same data always gives the same text, on any phone.
String canonicalJson(Snapshot s, String currency) => jsonEncode({
  'app': 'SpendJar', // must be one of `_knownApps` in data_transfer.dart
  'version': snapshotVersion,
  'currency': currency,
  'categories': _sorted(s.categories, (c) => c.id, (c) => c.toMap()),
  'expenses': _sorted(s.expenses, (e) => e.id, _expenseMap),
  'budgets': _sorted(s.budgets, (b) => b.categoryId, (b) => b.toMap()),
  if (s.totalBudget case final b?) 'total_budget': b.toMap()..remove('category_id'),
  'debts': _sorted(s.debts, (d) => d.id, (d) => d.toMap()),
  'repeats': _sorted(s.repeats, (r) => r.id, (r) => r.toMap()),
  'deleted': {for (final k in s.deleted.keys.toList()..sort()) k: s.deleted[k]},
});

/// Raise when older apps could no longer read the file without losing data.
const snapshotVersion = 1;

List<Map<String, Object?>> _sorted<T>(List<T> list, String Function(T) id, Map<String, Object?> Function(T) map) =>
    [for (final x in [...list]..sort((a, b) => id(a).compareTo(id(b)))) map(x)];

/// `occurred_at` is the local time read in this phone's zone, so it differs
/// between phones for the same expense. `occurred_local` says it all.
Map<String, Object?> _expenseMap(Expense e) => e.toMap()..remove('occurred_at');

/// Combines two phones' data. The result doesn't depend on which side is
/// which, and merging it again changes nothing, so phones always converge.
///
///  * The same record on both sides: the later edit wins.
///  * Deleted on one side: gone, unless it was edited after that.
///  * Two categories with the same name become one.
///  * A repeating expense is never set back to a day it is already past.
///  * An expense whose category is gone moves to "Other".
Snapshot merge(Snapshot a, Snapshot b) {
  final deleted = {...a.deleted};
  b.deleted.forEach((k, t) => deleted[k] = (deleted[k] ?? t) > t ? deleted[k]! : t);

  Map<String, T> pick<T>(
    String table,
    List<T> x,
    List<T> y,
    String Function(T) id,
    int Function(T) edited,
    Map<String, Object?> Function(T) map,
  ) {
    final out = <String, T>{};
    for (final v in x.followedBy(y)) {
      final other = out[id(v)];
      if (other != null) {
        final c = edited(v).compareTo(edited(other));
        // Same time, different content: any rule will do if all phones use it.
        if (c < 0 || c == 0 && jsonEncode(map(v)).compareTo(jsonEncode(map(other))) <= 0) continue;
      }
      out[id(v)] = v;
    }
    out.removeWhere((k, v) => (table != 'categories' || k != Category.otherId) && (deleted[deletedKey(table, k)] ?? -1) >= edited(v));
    return out;
  }

  final cats = pick('categories', a.categories, b.categories, (c) => c.id, (c) => c.editedMs, (c) => c.toMap());
  final byName = <String, List<String>>{};
  for (final c in cats.values) {
    byName.putIfAbsent(c.name.trim().toLowerCase(), () => []).add(c.id);
  }
  final target = {for (final id in cats.keys) id: id};
  final builtIn = {for (final (i, c) in defaultCategories.indexed) c.id: i};
  for (final ids in byName.values.where((l) => l.length > 1)) {
    ids.sort((x, y) {
      if (x == Category.otherId || y == Category.otherId) return x == Category.otherId ? -1 : 1;
      final c = (builtIn[x] ?? 99).compareTo(builtIn[y] ?? 99);
      return c != 0 ? c : x.compareTo(y);
    });
    for (final id in ids.skip(1)) {
      target[id] = ids.first;
      cats.remove(id);
    }
  }

  // Point everything at the surviving categories before comparing: on a tie
  // the content decides, and it must read the same on every phone.
  List<Expense> moved(List<Expense> list) => [
    for (final e in list)
      target[e.categoryId] == e.categoryId ? e : e.copyWith(categoryId: target[e.categoryId] ?? Category.otherId),
  ];
  List<Budget> limits(List<Budget> list) => [
    for (final l in list)
      if (target[l.categoryId] case final id? when (deleted[deletedKey('budgets', l.categoryId)] ?? -1) < l.updatedAt.millisecondsSinceEpoch)
        Budget(categoryId: id, amount: l.amount, updatedAt: l.updatedAt),
  ];
  List<Repeat> movedRepeats(List<Repeat> list) => [
    for (final r in list) r.copyWith(categoryId: target[r.categoryId] ?? Category.otherId),
  ];
  int time(DateTime t) => t.millisecondsSinceEpoch;
  // `last` moves on without an edit, so it is no part of the comparison. The
  // furthest one counts, but only between copies on the same schedule.
  final repeats = pick('repeats', movedRepeats(a.repeats), movedRepeats(b.repeats), (r) => r.id, (r) => time(r.updatedAt), (r) => r.toMap()..remove('last'));
  for (final r in a.repeats.followedBy(b.repeats)) {
    final kept = repeats[r.id];
    if (kept != null && kept.every == r.every && kept.start == r.start && r.last.isAfter(kept.last)) repeats[r.id] = kept.copyWith(last: r.last);
  }
  return Snapshot(
    cats.values.toList(),
    pick('expenses', moved(a.expenses), moved(b.expenses), (e) => e.id, (e) => time(e.updatedAt), _expenseMap).values.toList(),
    budgets: pick('budgets', limits(a.budgets), limits(b.budgets), (x) => x.categoryId, (x) => time(x.updatedAt), (x) => x.toMap()).values.toList(),
    totalBudget: pick('total_budget', [?a.totalBudget], [?b.totalBudget], (_) => '1', (x) => time(x.updatedAt), (x) => x.toMap()).values.firstOrNull,
    debts: pick('debts', a.debts, b.debts, (d) => d.id, (d) => time(d.updatedAt), (d) => d.toMap()).values.toList(),
    repeats: repeats.values.toList(),
    deleted: deleted,
  );
}

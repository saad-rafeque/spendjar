/// Every number the UI shows is derived here from the raw expense list.
/// Nothing is cached or stored, so edits and deletions are reflected
/// everywhere automatically.
library;

import 'dart:math' as math;

import '../data/models.dart';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime monthOf(DateTime d) => DateTime(d.year, d.month);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
DateTime addMonths(DateTime m, int n) => DateTime(m.year, m.month + n);

/// Calendar-day distance, immune to DST hour shifts.
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Half-open range of whole days: [start, end).
class Period {
  Period(DateTime start, DateTime end)
      : start = dayOf(start),
        end = dayOf(end);

  factory Period.month(DateTime m) => Period(monthOf(m), addMonths(monthOf(m), 1));

  /// The last [n] days, ending with today.
  factory Period.lastDays(int n, DateTime now) => Period(addDays(now, -(n - 1)), addDays(now, 1));

  /// Last [n] whole months, including the current one.
  factory Period.lastMonths(int n, DateTime now) =>
      Period(addMonths(monthOf(now), -(n - 1)), addMonths(monthOf(now), 1));

  final DateTime start;
  final DateTime end;

  int get days => daysBetween(start, end);
  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
  List<DateTime> get dayList => [for (var i = 0; i < days; i++) addDays(start, i)];

  /// The part of this period that has already happened.
  Period elapsed(DateTime now) {
    final cap = addDays(now, 1);
    return Period(start, end.isAfter(cap) ? (cap.isBefore(start) ? start : cap) : end);
  }

  @override
  bool operator ==(Object other) => other is Period && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

class DayTotal {
  const DayTotal(this.day, this.total, this.count);
  final DateTime day;
  final int total;
  final int count;
}

class MonthTotal {
  const MonthTotal(this.month, this.total, this.count);
  final DateTime month;
  final int total;
  final int count;
}

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.total, this.count, this.share);
  final String categoryId;
  final int total;
  final int count;

  /// 0..1 of the period's total.
  final double share;
}

class Summary {
  const Summary({
    required this.total,
    required this.count,
    required this.avgPerDay,
    required this.largest,
    required this.highestDay,
    required this.lowestDay,
  });

  final int total;
  final int count;
  final double avgPerDay;
  final Expense? largest;
  final DayTotal? highestDay;

  /// Lowest day among days that had any spending.
  final DayTotal? lowestDay;
}

List<Expense> inPeriod(List<Expense> all, Period p) =>
    all.where((e) => p.contains(e.occurredAt)).toList();

/// List order used everywhere: latest day first, then latest entry.
int newestFirst(Expense a, Expense b) {
  final c = b.occurredAt.compareTo(a.occurredAt);
  return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
}

int totalOf(Iterable<Expense> list) => list.fold(0, (s, e) => s + e.amount);

/// Every day of [p] with its total, including zero days.
List<DayTotal> dailyTotals(List<Expense> all, Period p) {
  final totals = <DateTime, int>{};
  final counts = <DateTime, int>{};
  for (final e in all) {
    if (!p.contains(e.occurredAt)) continue;
    final d = dayOf(e.occurredAt);
    totals[d] = (totals[d] ?? 0) + e.amount;
    counts[d] = (counts[d] ?? 0) + 1;
  }
  return [for (final d in p.dayList) DayTotal(d, totals[d] ?? 0, counts[d] ?? 0)];
}

/// Averages use only the elapsed part of the period, so the current
/// month's average isn't diluted by days that haven't happened yet.
Summary summarize(List<Expense> all, Period p, DateTime now) {
  final items = inPeriod(all, p);
  final elapsed = p.elapsed(now);
  final days = dailyTotals(items, elapsed);
  final spent = days.where((d) => d.count > 0).toList();
  final total = totalOf(items);
  return Summary(
    total: total,
    count: items.length,
    avgPerDay: elapsed.days == 0 ? 0 : total / elapsed.days,
    largest: items.isEmpty ? null : items.reduce((a, b) => b.amount > a.amount ? b : a),
    highestDay: spent.isEmpty ? null : spent.reduce((a, b) => b.total > a.total ? b : a),
    lowestDay: spent.isEmpty ? null : spent.reduce((a, b) => b.total < a.total ? b : a),
  );
}

List<CategoryTotal> categoryTotals(List<Expense> items) {
  final totals = <String, int>{};
  final counts = <String, int>{};
  for (final e in items) {
    totals[e.categoryId] = (totals[e.categoryId] ?? 0) + e.amount;
    counts[e.categoryId] = (counts[e.categoryId] ?? 0) + 1;
  }
  final sum = totalOf(items);
  return [
    for (final id in totals.keys)
      CategoryTotal(id, totals[id]!, counts[id]!, sum == 0 ? 0 : totals[id]! / sum),
  ]..sort((a, b) => b.total.compareTo(a.total));
}

/// [shares] as whole percentages that add up like the shares do. Rounded one
/// by one, 56 + 27 + 11 + 7 would read as 101%.
List<int> wholePercents(List<double> shares) {
  final exact = [for (final s in shares) s * 100];
  final out = [for (final e in exact) e.floor()];
  final missing = exact.fold(0.0, (a, b) => a + b).round() - out.fold<int>(0, (a, b) => a + b);
  final order = [for (var i = 0; i < out.length; i++) i]..sort((a, b) => (exact[b] - out[b]).compareTo(exact[a] - out[a]));
  for (final i in order.take(missing)) {
    out[i]++;
  }
  return out;
}

/// Totals per ISO weekday, index 0 = Monday.
List<int> weekdayTotals(List<Expense> items) {
  final out = List.filled(7, 0);
  for (final e in items) {
    out[e.occurredAt.weekday - 1] += e.amount;
  }
  return out;
}

/// One entry per month from [from] to [to] inclusive, zero months included.
List<MonthTotal> monthTotals(List<Expense> all, DateTime from, DateTime to) {
  final start = monthOf(from), last = monthOf(to);
  final out = <MonthTotal>[];
  for (var m = start; !m.isAfter(last); m = addMonths(m, 1)) {
    final items = inPeriod(all, Period.month(m));
    out.add(MonthTotal(m, totalOf(items), items.length));
  }
  return out;
}

/// Months that have expenses, plus the current month, newest first.
List<DateTime> historyMonths(List<Expense> all, DateTime now) {
  final set = {monthOf(now), for (final e in all) monthOf(e.occurredAt)};
  return set.toList()..sort((a, b) => b.compareTo(a));
}

/// Percentage change from [before] to [after]; null when there is no base.
double? pctChange(num before, num after) => before == 0 ? null : (after - before) / before * 100;

class CategoryDelta {
  const CategoryDelta(this.categoryId, this.before, this.after);
  final String categoryId;
  final int before;
  final int after;
  double? get pct => pctChange(before, after);
}

class Comparison {
  const Comparison(this.before, this.after, this.categories);
  final int before;
  final int after;
  final List<CategoryDelta> categories;
  double? get pct => pctChange(before, after);
}

Comparison compare(List<Expense> all, Period before, Period after) {
  final a = inPeriod(all, before), b = inPeriod(all, after);
  final ta = {for (final c in categoryTotals(a)) c.categoryId: c.total};
  final tb = {for (final c in categoryTotals(b)) c.categoryId: c.total};
  final ids = {...ta.keys, ...tb.keys};
  return Comparison(
    totalOf(a),
    totalOf(b),
    [for (final id in ids) CategoryDelta(id, ta[id] ?? 0, tb[id] ?? 0)]
      ..sort((x, y) => math.max(y.before, y.after).compareTo(math.max(x.before, x.after))),
  );
}

/// Two months ready to compare. If either is still in progress, both are cut
/// to the same number of days; two finished months are compared in full.
(Period, Period) comparableMonths(DateTime a, DateTime b, DateTime now) {
  final pa = Period.month(a), pb = Period.month(b);
  final current = Period.month(now);
  if (pa != current && pb != current) return (pa, pb);
  final days = current.elapsed(now).days;
  Period cut(Period p) => p.days <= days ? p : Period(p.start, addDays(p.start, days));
  return (cut(pa), cut(pb));
}

/// [month] versus the one before it, see [comparableMonths].
(Period, Period) samePointLastMonth(DateTime month, DateTime now) =>
    comparableMonths(addMonths(monthOf(month), -1), month, now);

/// Per-category monthly totals for the last [months] months ending at [to].
Map<String, List<int>> categoryTrend(List<Expense> all, List<String> ids, DateTime to, int months) {
  final first = addMonths(monthOf(to), -(months - 1));
  return {
    for (final id in ids)
      id: [
        for (var i = 0; i < months; i++)
          totalOf(inPeriod(all, Period.month(addMonths(first, i))).where((e) => e.categoryId == id)),
      ],
  };
}

/// Plain-language facts about the current month. Every sentence is a direct
/// calculation over stored expenses; nothing is inferred or predicted.
List<String> monthInsights(
  List<Expense> all,
  DateTime now, {
  required String Function(int minor) money,
  required String Function(String categoryId) categoryName,
  required String Function(DateTime month) monthName,
  required String Function(DateTime day) dayName,
}) {
  final month = Period.month(now);
  final items = inPeriod(all, month);
  if (items.isEmpty) return const [];
  final out = <String>[];
  final prevMonth = addMonths(monthOf(now), -1);
  final prevName = monthName(prevMonth);

  final cats = categoryTotals(items);
  final top = cats.first;
  out.add('You spent ${money(top.total)} on ${categoryName(top.categoryId)} this month, '
      '${wholePercents([for (final c in cats) c.share]).first}% of your spending.');

  final s = summarize(all, month, now);
  final prev = summarize(all, Period.month(prevMonth), now);
  if (prev.count > 0 && month.elapsed(now).days >= 7) {
    final pct = pctChange(prev.avgPerDay, s.avgPerDay)!;
    if (pct.abs() >= 1) {
      out.add('Your average daily spending is ${pct > 0 ? 'up' : 'down'} ${pct.abs().round()}% '
          'on $prevName (${money(s.avgPerDay.round())} vs ${money(prev.avgPerDay.round())}).');
    }
  }

  if (s.highestDay != null && s.count > 1) {
    out.add('${dayName(s.highestDay!.day)} was your highest-spending day this month '
        '(${money(s.highestDay!.total)}).');
  }

  final (before, after) = samePointLastMonth(now, now);
  final cmp = compare(all, before, after);
  final movers = cmp.categories.where((c) => c.pct != null && c.before >= 100 && c.pct!.abs() >= 15).toList()
    ..sort((a, b) => (b.after - b.before).abs().compareTo((a.after - a.before).abs()));
  if (movers.isNotEmpty) {
    final m = movers.first;
    out.add('${categoryName(m.categoryId)} spending is ${m.pct! > 0 ? 'up' : 'down'} '
        '${m.pct!.abs().round()}% compared with the same point in $prevName.');
  }
  return out;
}

// ---------------------------------------------------------------------------
// Budgets
// ---------------------------------------------------------------------------

/// From this share of the limit on, a budget counts as nearly used up.
const budgetWarnAt = 0.8;

enum BudgetLevel { ok, near, over }

class BudgetStatus {
  const BudgetStatus(this.categoryId, this.limit, this.spent);
  final String categoryId;
  final int limit;
  final int spent;

  double get share => spent / limit;

  /// Negative when overspent.
  int get left => limit - spent;
  BudgetLevel get level => spent > limit
      ? BudgetLevel.over
      : share >= budgetWarnAt
      ? BudgetLevel.near
      : BudgetLevel.ok;
}

/// This month's state of every budget, the most used up first.
/// [all] of the money counts towards the budget for the whole month.
List<BudgetStatus> budgetStatuses(List<Expense> all, Iterable<Budget> budgets, DateTime now) {
  final month = inPeriod(all, Period.month(now));
  final spent = {for (final c in categoryTotals(month)) c.categoryId: c.total, Budget.totalId: totalOf(month)};
  return [for (final b in budgets) BudgetStatus(b.categoryId, b.amount, spent[b.categoryId] ?? 0)]
    ..sort((a, b) => b.share.compareTo(a.share));
}

/// The budgets that [after] pushed over the warning mark or the limit since
/// [before]. Each mark is reported once, when it is crossed.
List<BudgetStatus> crossedBudgets(List<BudgetStatus> before, List<BudgetStatus> after) {
  final old = {for (final b in before) b.categoryId: b.level};
  return after.where((b) => b.level.index > (old[b.categoryId] ?? BudgetLevel.ok).index).toList();
}

// ---------------------------------------------------------------------------
// Repeating expenses
// ---------------------------------------------------------------------------

/// The [n]th day after the first on which [r] falls due. Counted from the first
/// day each time, so the 31st becomes 28 February and then 31 March again.
DateTime _occurrence(Repeat r, int n) {
  if (r.every == RepeatEvery.week) return addDays(r.start, 7 * n);
  final month = addMonths(monthOf(r.start), r.every == RepeatEvery.year ? 12 * n : n);
  final lastDay = addDays(addMonths(month, 1), -1).day;
  return DateTime(month.year, month.month, r.start.day > lastDay ? lastDay : r.start.day);
}

/// Days after [Repeat.last] on which [r] is due, without end.
Iterable<DateTime> _upcoming(Repeat r) sync* {
  for (var n = 1; ; n++) {
    final d = _occurrence(r, n);
    if (d.isAfter(r.last)) yield d;
  }
}

DateTime nextDue(Repeat r) => _upcoming(r).first;

/// Every expense [r] owes up to and including the day of [now].
List<Expense> dueExpenses(Repeat r, DateTime now) => [
  for (final d in _upcoming(r).takeWhile((d) => !d.isAfter(dayOf(now))))
    Expense(
      id: '${r.id}@${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}',
      amount: r.amount,
      title: r.title,
      categoryId: r.categoryId,
      occurredAt: d,
      hasTime: false,
      notes: r.notes,
      paymentMethod: r.paymentMethod,
      recurring: true,
      createdAt: now,
      // Not now: another phone may have added it earlier and the user changed
      // or deleted it there, which must win. A copy from a newer version of the
      // repeat wins over one from an older version. In UTC and a day early, so
      // time zones can't put it after the user's change.
      updatedAt: r.updatedAt.isAfter(DateTime.utc(d.year, d.month, d.day - 1)) ? r.updatedAt : DateTime.utc(d.year, d.month, d.day - 1).toLocal(),
    ),
];

// ---------------------------------------------------------------------------
// Udhaar (money lent and borrowed)
// ---------------------------------------------------------------------------

int newestDebtFirst(Debt a, Debt b) {
  final c = b.date.compareTo(a.date);
  return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
}

/// Names are the same person regardless of capitals and extra spaces.
String personKey(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

class PersonBalance {
  const PersonBalance(this.name, this.balance, this.entries);

  /// As written in the latest entry.
  final String name;

  /// Positive: they owe the user. Negative: the user owes them.
  final int balance;

  /// Newest first.
  final List<Debt> entries;
}

/// What is still open with one person, oldest first. Money that went the other
/// way pays off the oldest entries, so what is left adds up to the balance.
/// [entries] must be sorted by [newestDebtFirst].
List<({Debt debt, int left})> openDebts(List<Debt> entries) {
  final open = <({Debt debt, int left})>[];
  for (final d in entries.reversed) {
    var left = d.amount;
    while (left > 0 && open.isNotEmpty && open.first.debt.gave != d.gave) {
      final first = open.removeAt(0);
      if (first.left > left) open.insert(0, (debt: first.debt, left: first.left - left));
      left -= first.left;
    }
    if (left > 0) open.add((debt: d, left: left));
  }
  return open;
}

/// One balance per person: open ones first, the largest on top; then settled.
/// [debts] must be sorted by [newestDebtFirst].
List<PersonBalance> personBalances(List<Debt> debts) {
  final groups = <String, List<Debt>>{};
  for (final d in debts) {
    groups.putIfAbsent(personKey(d.person), () => []).add(d);
  }
  return [
    for (final g in groups.values) PersonBalance(g.first.person, g.fold(0, (s, d) => s + d.signed), g),
  ]..sort((a, b) {
      final c = b.balance.abs().compareTo(a.balance.abs());
      return c != 0 ? c : personKey(a.name).compareTo(personKey(b.name));
    });
}

/// What others owe the user, and what the user owes others. Kept apart: one
/// person's debt doesn't pay another's.
({int owedToMe, int iOwe}) debtTotals(List<Debt> debts) {
  var owedToMe = 0, iOwe = 0;
  for (final p in personBalances(debts)) {
    p.balance > 0 ? owedToMe += p.balance : iOwe -= p.balance;
  }
  return (owedToMe: owedToMe, iOwe: iOwe);
}

// ---------------------------------------------------------------------------
// Expense list filtering
// ---------------------------------------------------------------------------

enum SortOrder {
  newest('Newest'),
  oldest('Oldest'),
  highest('Highest amount'),
  lowest('Lowest amount');

  const SortOrder(this.label);
  final String label;
}

class ExpenseFilter {
  const ExpenseFilter({
    this.query = '',
    this.period,
    this.categories = const {},
    this.methods = const {},
    this.min,
    this.max,
    this.sort = SortOrder.newest,
  });

  final String query;
  final Period? period;
  final Set<String> categories;
  final Set<PaymentMethod> methods;
  final int? min;
  final int? max;
  final SortOrder sort;

  /// Number of active refinements, excluding the search text and sort.
  int get activeCount =>
      (period != null ? 1 : 0) +
      (categories.isNotEmpty ? 1 : 0) +
      (methods.isNotEmpty ? 1 : 0) +
      (min != null || max != null ? 1 : 0);

  ExpenseFilter copyWith({
    String? query,
    Period? Function()? period,
    Set<String>? categories,
    Set<PaymentMethod>? methods,
    int? Function()? min,
    int? Function()? max,
    SortOrder? sort,
  }) =>
      ExpenseFilter(
        query: query ?? this.query,
        period: period != null ? period() : this.period,
        categories: categories ?? this.categories,
        methods: methods ?? this.methods,
        min: min != null ? min() : this.min,
        max: max != null ? max() : this.max,
        sort: sort ?? this.sort,
      );
}

List<Expense> applyFilter(
  List<Expense> all,
  ExpenseFilter f,
  String Function(String categoryId) categoryName,
) {
  final q = f.query.trim().toLowerCase();
  var (min, max) = (f.min, f.max);
  if (min != null && max != null && min > max) (min, max) = (max, min);
  final out = all.where((e) {
    if (f.period != null && !f.period!.contains(e.occurredAt)) return false;
    if (f.categories.isNotEmpty && !f.categories.contains(e.categoryId)) return false;
    if (f.methods.isNotEmpty && !f.methods.contains(e.paymentMethod)) return false;
    if (min != null && e.amount < min) return false;
    if (max != null && e.amount > max) return false;
    if (q.isEmpty) return true;
    return e.title.toLowerCase().contains(q) ||
        categoryName(e.categoryId).toLowerCase().contains(q) ||
        (e.notes?.toLowerCase().contains(q) ?? false);
  }).toList();
  out.sort(switch (f.sort) {
    SortOrder.newest => newestFirst,
    SortOrder.oldest => (a, b) => newestFirst(b, a),
    SortOrder.highest => (a, b) => b.amount.compareTo(a.amount),
    SortOrder.lowest => (a, b) => a.amount.compareTo(b.amount),
  });
  return out;
}

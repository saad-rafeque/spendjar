import 'package:flutter/material.dart';

import '../core/brand.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../domain/analytics.dart';
import '../state/app_state.dart';
import 'budgets.dart';
import 'charts.dart';
import 'coins.dart';
import 'expense_form.dart';
import 'history.dart';
import 'motion.dart';
import 'udhaar.dart';
import 'widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll});
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.palette;
    final now = DateTime.now();
    final month = Period.month(now);
    final s = summarize(app.expenses, month, now);
    final days = dailyTotals(app.expenses, month);
    final (before, after) = samePointLastMonth(now, now);
    final cmp = compare(app.expenses, before, after);
    final insights = monthInsights(
      app.expenses,
      now,
      money: fmt.money,
      categoryName: app.categoryName,
      monthName: fmt.monthName,
      dayName: fmt.dayLong,
    );
    final recent = app.expenses.take(6).toList();
    final todayIndex = now.day - 1;
    final label = context.text.labelLarge!.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: p.onHero.withValues(alpha: 0.85));

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: HeroHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(appName, style: context.text.titleLarge!.copyWith(color: p.trim[0])),
                  const SizedBox(width: 12),
                  Expanded(child: FitText(fmt.month(now), style: label, alignment: Alignment.centerRight)),
                ]),
                const SizedBox(height: 18),
                Text('Spent in ${fmt.monthName(now)}', style: label),
                Semantics(
                  label: 'Spent this month: ${fmt.money(s.total)}',
                  excludeSemantics: true,
                  child: FitText(fmt.money(s.total), rolling: true, style: context.text.displaySmall!.copyWith(fontSize: 58, color: p.onHero)),
                ),
                if (s.count > 0)
                  Delta(cmp.pct, suffix: 'vs same point in ${fmt.monthName(addMonths(now, -1))}', style: label, color: p.onHero),
              ]),
            ),
            if (s.count > 0) CoinPile(expenses: inPeriod(app.expenses, month), height: 150) else const SizedBox(height: 28),
          ]),
        ),
      ),
      if (s.count > 0)
        SliverToBoxAdapter(
          child: Rise(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(gutter - 4, 16, gutter - 4, 0),
              child: Panel(
                radius: 28,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Bars(
                    values: [for (final d in days) d.total],
                    axisLabels: [for (final d in days) d.day.day == 1 || d.day.day % 7 == 1 ? '${d.day.day}' : ''],
                    tipTitles: [for (final d in days) fmt.dayShort(d.day)],
                    highlight: todayIndex,
                    futureFrom: todayIndex + 1,
                    height: 110,
                    axis: false,
                  ),
                  const SizedBox(height: 18),
                  StatRow([
                    Stat('Average / day', fmt.money(s.avgPerDay.round())),
                    Stat('Expenses', '${s.count}'),
                    Stat(
                      'Highest day',
                      s.highestDay == null ? '–' : fmt.money(s.highestDay!.total),
                      detail: s.highestDay == null ? null : fmt.dayShort(s.highestDay!.day),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: HomeBudgets()),
      const SliverToBoxAdapter(child: HomeUdhaar()),
      if (insights.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionLabel('This month')),
        SliverList.list(children: [
          for (final line in insights.take(3))
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  margin: const EdgeInsets.only(top: 9, right: 12),
                  width: 10,
                  height: 2,
                  color: p.accentText,
                ),
                Expanded(child: Text(line, style: context.text.bodyMedium!.copyWith(color: p.textMuted))),
              ]),
            ),
        ]),
      ],
      SliverToBoxAdapter(
        child: SectionLabel(
          'Recent',
          trailing: recent.isEmpty ? null : TextButton(onPressed: onSeeAll, child: const Text('See all')),
          padding: const EdgeInsets.fromLTRB(gutter, 24, gutter - 8, 2),
        ),
      ),
      if (recent.isEmpty)
        SliverToBoxAdapter(
          child: EmptyState(
            title: 'No expenses recorded yet.',
            body: 'Start with your first expense and your spending history will appear here.',
            action: 'Add expense',
            onAction: () => openExpenseForm(context),
          ),
        )
      else
        SliverList.list(children: [
          for (final (i, e) in recent.indexed) Rise(key: ValueKey(e.id), order: i, child: ExpenseRow(e, showDay: true)),
        ]),
      if (recent.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(gutter - 8, 8, gutter, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => openMonth(context, monthOf(now)),
                child: Text('${fmt.monthName(now)} report'),
              ),
            ),
          ),
        ),
      const SliverNavClearance(),
    ]);
  }
}

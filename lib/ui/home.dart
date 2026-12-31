import 'package:flutter/material.dart';

import '../core/brand.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart' show HomeCard;
import '../domain/analytics.dart';
import '../state/app_state.dart';
import 'budgets.dart';
import 'charts.dart';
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
    final total = totalBudgetStatus(app, now);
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

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(appName, style: context.text.titleMedium),
              const SizedBox(width: 12),
              Expanded(child: FitText(fmt.month(now), style: context.text.labelMedium, alignment: Alignment.centerRight)),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: Text('Spent in ${fmt.monthName(now)}', style: context.text.labelMedium)),
              TextButton(
                onPressed: () => total == null ? editTotalBudget(context) : openBudgets(context),
                style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 12)),
                child: Text(total == null ? 'Set budget' : 'Budget'),
              ),
            ]),
            Semantics(
              label: 'Spent this month: ${fmt.money(s.total)}',
              excludeSemantics: true,
              child: FitText(fmt.money(s.total), rolling: true, style: context.text.displaySmall!.copyWith(fontSize: 46, letterSpacing: -2)),
            ),
            const SizedBox(height: 8),
            if (total != null) ...[
              BudgetLeft(total),
              const SizedBox(height: 6),
            ],
            if (s.count > 0) ...[
              Delta(cmp.pct, suffix: 'vs same point in ${fmt.monthName(addMonths(now, -1))}'),
              const SizedBox(height: 26),
              CategorySplit(
                totals: categoryTotals(inPeriod(app.expenses, month)),
                categoryOf: app.category,
                filled: total?.share ?? 1,
              ),
            ],
          ]),
        ),
      ),
      for (final card in app.settings.homeCards)
        if (!app.settings.hiddenCards.contains(card))
          ...switch (card) {
            HomeCard.daily => [
            if (s.count > 0)
              SliverToBoxAdapter(
                child: Rise(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 28, gutter, 0),
                    child: Panel(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Daily spending', style: context.text.labelMedium),
                        const SizedBox(height: 14),
                        Bars(
                          values: [for (final d in days) d.total],
                          axisLabels: [for (final d in days) d.day.day == 1 || d.day.day % 7 == 1 ? '${d.day.day}' : ''],
                          tipTitles: [for (final d in days) fmt.dayShort(d.day)],
                          highlight: todayIndex,
                          futureFrom: todayIndex + 1,
                          height: 104,
                          axis: false,
                        ),
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 14),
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
            ],
            HomeCard.budgets => const [SliverToBoxAdapter(child: HomeBudgets())],
            HomeCard.udhaar => const [SliverToBoxAdapter(child: HomeUdhaar())],
            HomeCard.insights => [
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
            ],
            HomeCard.recent => [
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
            ],
          },
      const SliverNavClearance(),
    ]);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/brand.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/analytics.dart';
import '../state/app_state.dart';
import 'motion.dart';
import 'widgets.dart';

Future<void> openBudgets(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const BudgetsScreen()));

/// Tells the user a budget is nearly used up or exceeded: as a notification,
/// or in the app when notifications aren't allowed.
Future<void> announceBudget(AppState app, ScaffoldMessengerState messenger, BudgetStatus s) async {
  final name = app.categoryName(s.categoryId);
  final (title, body) = s.level == BudgetLevel.over
      ? ('$name budget exceeded', '${fmt.money(-s.left)} over your ${fmt.money(s.limit)} limit this month.')
      : ('$name budget almost used', '${(s.share * 100).floor()}% spent. ${fmt.money(s.left)} left this month.');
  if (await app.reminders.showBudgetAlert(s.categoryId, title, body)) return;
  messenger.showSnackBar(SnackBar(content: Text('$title. $body')));
}

Color _levelColor(Palette p, BudgetLevel l) => switch (l) {
  BudgetLevel.ok => p.chart,
  BudgetLevel.near => p.up,
  BudgetLevel.over => p.danger,
};

String _leftText(BudgetStatus s) => s.left < 0 ? '${fmt.money(-s.left)} over' : '${fmt.money(s.left)} left';

/// Progress of one budget. The words say "left" or "over", so the state never
/// relies on colour alone.
class BudgetBar extends StatelessWidget {
  const BudgetBar(this.status, {super.key});
  final BudgetStatus status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = _levelColor(p, status.level);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Meter(status.share, color: color),
        const SizedBox(height: 6),
        // Long amounts and large text move to a second line.
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text('${fmt.money(status.spent)} of ${fmt.money(status.limit)}', style: context.text.labelSmall),
              Text(
                _leftText(status),
                style: context.text.labelSmall!.copyWith(
                  color: status.level == BudgetLevel.ok ? p.textMuted : color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The three most used-up budgets, on Home. Empty until a budget is set.
class HomeBudgets extends StatelessWidget {
  const HomeBudgets({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final list = budgetStatuses(app.expenses, app.budgets, DateTime.now());
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionLabel(
          'Budgets',
          trailing: TextButton(onPressed: () => openBudgets(context), child: Text(list.length > 3 ? 'All ${list.length}' : 'Manage')),
          padding: const EdgeInsets.fromLTRB(gutter, 24, gutter - 8, 2),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: gutter - 4),
          child: Column(
            children: [
              for (final (i, s) in list.take(3).indexed)
                Rise(
                  order: i,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Squish(
                      scale: 0.97,
                      child: Panel(
                        child: InkWell(
                          onTap: () => openBudgets(context),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
                            child: Row(
                              children: [
                                CategoryBadge(app.category(s.categoryId), size: 46),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(app.categoryName(s.categoryId), style: context.text.titleSmall),
                                      const SizedBox(height: 6),
                                      BudgetBar(s),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Every category with its limit for a month, tap to change it.
class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    final statuses = {for (final s in budgetStatuses(app.expenses, app.budgets, now)) s.categoryId: s};
    final spent = {for (final c in categoryTotals(inPeriod(app.expenses, Period.month(now)))) c.categoryId: c.total};
    // Categories with a budget first, the most used up on top.
    final cats = [
      for (final id in statuses.keys) app.category(id),
      for (final c in app.categories)
        if (!statuses.containsKey(c.id)) c,
    ];
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Monthly budgets')),
        body: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 40),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
              child: Text(
                'Set a limit for ${fmt.month(now)} and every month after. $appName alerts you at ${(budgetWarnAt * 100).round()}% and when you go over.',
                style: context.text.bodySmall,
              ),
            ),
            for (final c in cats)
              InkWell(
                onTap: () => showAppSheet(context, (_) => _BudgetEditor(c, app.budgets.where((b) => b.categoryId == c.id).firstOrNull)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 12),
                  child: Row(
                    children: [
                      CategoryBadge(c),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name, style: context.text.bodyLarge),
                            const SizedBox(height: 4),
                            if (statuses[c.id] case final s?)
                              BudgetBar(s)
                            else
                              Text('No limit · ${fmt.money(spent[c.id] ?? 0)} spent', style: context.text.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(LucideIcons.chevronRight, size: 18, color: context.palette.textFaint),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor(this.category, this.budget);
  final Category category;
  final Budget? budget;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  late final _amount = TextEditingController(text: widget.budget == null ? '' : Formatter.inputAmount(widget.budget!.amount));
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = Formatter.parseAmount(_amount.text);
    if (v == null) return setState(() => _error = 'Enter an amount greater than zero');
    if (v > Formatter.maxAmount) return setState(() => _error = 'That amount is too large');
    await AppScope.read(context).setBudget(widget.category.id, v);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    await AppScope.read(context).setBudget(widget.category.id, null);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CategoryBadge(widget.category, size: 44),
            const SizedBox(width: 14),
            Expanded(child: Text('${widget.category.name} budget', style: context.text.titleLarge)),
          ],
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(labelText: 'Limit per month', prefixText: '${fmt.currency.symbol} ', errorText: _error),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _save, child: const Text('Save')),
        if (widget.budget != null)
          Center(
            child: TextButton(
              onPressed: _remove,
              style: TextButton.styleFrom(foregroundColor: context.palette.danger),
              child: const Text('Remove limit'),
            ),
          ),
      ],
    ),
  );
}

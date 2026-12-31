import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/analytics.dart';
import '../state/app_state.dart';
import 'expense_form.dart';
import 'widgets.dart';

Future<void> openRepeats(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const RepeatsScreen()));

/// Expenses that add themselves, the next one due on top.
class RepeatsScreen extends StatelessWidget {
  const RepeatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final list = [for (final r in app.repeats) (r, nextDue(r))]..sort((a, b) => a.$2.compareTo(b.$2));
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Repeating expenses')),
        body: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 40),
          children: [
            if (list.isEmpty)
              EmptyState(
                title: 'Nothing repeats yet.',
                body: 'Add rent, a bill or a subscription, turn on "Recurring expense" and choose how often. After that it adds itself.',
                action: 'Add expense',
                onAction: () => openExpenseForm(context),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                child: Text('Added on their day when you open the app, and counted in your budgets.', style: context.text.bodySmall),
              ),
            for (final (r, due) in list)
              InkWell(
                onTap: () => showAppSheet(context, (_) => _RepeatEditor(r)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 12),
                  child: Row(
                    children: [
                      CategoryBadge(app.category(r.categoryId)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.title, style: context.text.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text('${r.every.label} · next ${fmt.date(due)}', style: context.text.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.36),
                        child: FitText(fmt.money(r.amount), style: context.text.titleSmall, alignment: Alignment.centerRight),
                      ),
                      const SizedBox(width: 6),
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

class _RepeatEditor extends StatefulWidget {
  const _RepeatEditor(this.repeat);
  final Repeat repeat;

  @override
  State<_RepeatEditor> createState() => _RepeatEditorState();
}

class _RepeatEditorState extends State<_RepeatEditor> {
  late final _amount = TextEditingController(text: Formatter.inputAmount(widget.repeat.amount));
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
    final app = AppScope.read(context);
    // The latest state: it may have added an expense while this sheet was open.
    final now = app.repeats.where((r) => r.id == widget.repeat.id).firstOrNull;
    if (now != null) await app.saveRepeat(now.copyWith(amount: v, updatedAt: DateTime.now()));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _stop() async {
    final app = AppScope.read(context), messenger = ScaffoldMessenger.of(context);
    final now = app.repeats.where((r) => r.id == widget.repeat.id).firstOrNull ?? widget.repeat;
    Navigator.pop(context);
    await app.stopRepeat(now.id);
    messenger.showSnackBar(SnackBar(
      content: Text('${now.title} no longer repeats'),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => app.saveRepeat(now)),
    ));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.repeat.title, style: context.text.titleLarge),
        const SizedBox(height: 4),
        Text('Adds itself ${widget.repeat.every.words}. Changes apply from the next one on.', style: context.text.bodySmall),
        const SizedBox(height: 20),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(labelText: 'Amount', prefixText: '${fmt.currency.symbol} ', errorText: _error),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _save, child: const Text('Save')),
        Center(
          child: TextButton(
            onPressed: _stop,
            style: TextButton.styleFrom(foregroundColor: context.palette.danger),
            child: const Text('Stop repeating'),
          ),
        ),
      ],
    ),
  );
}

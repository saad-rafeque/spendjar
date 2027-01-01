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
import 'udhaar_message.dart';
import 'widgets.dart';

Future<void> openUdhaar(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const UdhaarScreen()));

String _balanceWords(PersonBalance p) => p.balance == 0
    ? 'Settled'
    : p.balance > 0
    ? 'Owes you'
    : 'You owe';

Color _balanceColor(BuildContext context, int balance) => balance == 0
    ? context.palette.textMuted
    : balance > 0
    ? context.palette.down
    : context.palette.up;

Future<void> _deleteEntries(AppState app, ScaffoldMessengerState messenger, List<Debt> entries, String done) async {
  await app.deleteDebts(entries);
  // Or Undo would belong to an earlier delete while its message is still up.
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(done),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => app.saveDebts(entries)),
    ),
  );
}

/// Udhaar at a glance on Home. Always there, so the feature can be found.
class HomeUdhaar extends StatelessWidget {
  const HomeUdhaar({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.palette;
    final t = debtTotals(app.debts);
    final parts = [
      if (t.owedToMe > 0) 'Owed to you ${fmt.money(t.owedToMe)}',
      if (t.iOwe > 0) 'You owe ${fmt.money(t.iOwe)}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
      child: Squish(child: Panel(child: InkWell(
        onTap: () => openUdhaar(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Icon(LucideIcons.handCoins, size: 20, color: p.accentText),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Udhaar', style: context.text.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      parts.isNotEmpty
                          ? parts.join(' · ')
                          : app.debts.isEmpty
                          ? 'Track who owes you and whom you owe'
                          : 'All settled',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(LucideIcons.chevronRight, size: 18, color: p.textFaint),
            ],
          ),
        ),
      ))),
    );
  }
}

class UdhaarScreen extends StatelessWidget {
  const UdhaarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final people = personBalances(app.debts);
    final t = debtTotals(app.debts);
    // With very large text the name needs the room; the person's page has the button too.
    final message = MediaQuery.textScalerOf(context).scale(10) < 16;
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Udhaar'),
          actions: [
            IconButton(tooltip: 'New entry', icon: const Icon(LucideIcons.plus), onPressed: () => showDebtEditor(context)),
          ],
        ),
        body: people.isEmpty
            ? ListView(
                children: [
                  EmptyState(
                    title: 'No udhaar yet',
                    body: 'Record money you lend or borrow. $appName keeps the balance for each person. It is not counted as spending.',
                    action: 'Add entry',
                    onAction: () => showDebtEditor(context),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: gutter),
                    child: StatRow([
                      Stat('Owed to you', fmt.money(t.owedToMe)),
                      Stat('You owe', fmt.money(t.iOwe)),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  for (final person in people)
                    InkWell(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonScreen(personKey(person.name)))),
                      child: Padding(
                        // The message button brings its own space.
                        padding: EdgeInsets.fromLTRB(gutter, 13, person.balance != 0 && message ? gutter - 12 : gutter, 13),
                        child: Row(
                          children: [
                            _Initial(person.name),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(person.name, style: context.text.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(_balanceWords(person), style: context.text.bodySmall),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.42),
                              child: FitText(
                                fmt.money(person.balance),
                                alignment: Alignment.centerRight,
                                style: context.text.titleMedium!.copyWith(color: _balanceColor(context, person.balance)),
                              ),
                            ),
                            if (person.balance != 0 && message)
                              IconButton(
                                tooltip: 'Message ${person.name}',
                                icon: Icon(LucideIcons.messageCircle, size: 20, color: context.palette.accentText),
                                onPressed: () => showUdhaarMessage(context, person),
                              ),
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

class _Initial extends StatelessWidget {
  const _Initial(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CircleAvatar(
      radius: 19,
      backgroundColor: p.field,
      child: Text(name.characters.first.toUpperCase(), style: context.text.titleSmall!.copyWith(color: p.textMuted), textScaler: TextScaler.noScaling),
    );
  }
}

/// All entries with one person, and the way to settle up.
class PersonScreen extends StatelessWidget {
  const PersonScreen(this.person, {super.key});

  /// See [personKey].
  final String person;

  Future<void> _settle(BuildContext context, PersonBalance p) async {
    final app = AppScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Settle with ${p.name}?'),
        content: Text(
          p.balance > 0
              ? 'Records that ${p.name} paid you ${fmt.money(p.balance)} today.'
              : 'Records that you paid ${p.name} ${fmt.money(p.balance)} today.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: ctx.palette.text),
            child: const Text('Cancel'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Settle')),
        ],
      ),
    );
    if (ok != true) return;
    final now = DateTime.now();
    await app.saveDebt(
      Debt(
        id: AppState.newId(),
        person: p.name,
        amount: p.balance.abs(),
        gave: p.balance < 0,
        date: dayOf(now),
        notes: 'Settled up',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> _delete(BuildContext context, PersonBalance p) async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final n = p.entries.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${p.name}?'),
        content: Text(
          '${n == 1 ? 'The only entry' : 'All $n entries'} with ${p.name} will be deleted.'
          '${p.balance == 0 ? '' : ' ${p.balance > 0 ? '${p.name} still owes you' : 'You still owe ${p.name}'} ${fmt.money(p.balance)}.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: ctx.palette.text),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: ctx.palette.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.pop(context);
    await _deleteEntries(app, messenger, p.entries, 'Deleted ${p.name}');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = personBalances(app.debts).where((x) => personKey(x.name) == person).firstOrNull;
    if (p == null) {
      // The last entry was deleted, or renamed to someone else.
      return Backdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(),
          body: const EmptyState(title: 'No entries', body: 'There is nothing recorded with this person any more.'),
        ),
      );
    }
    // With very large text the amount goes under the words, or neither fits.
    final largeText = MediaQuery.textScalerOf(context).scale(10) >= 16;
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(p.name),
          actions: [
            IconButton(
              tooltip: 'Delete ${p.name}',
              icon: Icon(LucideIcons.trash2, size: 20, color: context.palette.danger),
              onPressed: () => _delete(context, p),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_balanceWords(p), style: context.text.labelMedium),
                  const SizedBox(height: 6),
                  FitText(fmt.money(p.balance), style: context.text.displaySmall!.copyWith(color: _balanceColor(context, p.balance))),
                  if (p.balance != 0) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Pill(
                          label: p.balance > 0 ? 'Ask for payment' : 'Ask for account number',
                          selected: true,
                          leading: Icon(LucideIcons.messageCircle, size: 16, color: context.palette.onAccent),
                          onTap: () => showUdhaarMessage(context, p),
                        ),
                        Pill(label: 'Settle up', selected: false, onTap: () => _settle(context, p)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            for (final d in p.entries)
              InkWell(
                onTap: () => showDebtEditor(context, entry: d),
                child: Padding(
                  // The delete button brings its own space.
                  padding: const EdgeInsets.fromLTRB(gutter, 6, gutter - 12, 6),
                  child: Row(
                    children: [
                      Icon(d.gave ? LucideIcons.arrowUpRight : LucideIcons.arrowDownLeft, size: 20, color: context.palette.textMuted),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.gave ? 'You gave' : 'You got', style: context.text.bodyLarge),
                            Text([fmt.relativeDay(d.date), ?d.notes].join(' · '), style: context.text.bodySmall),
                            if (largeText) FitText(fmt.money(d.amount), style: context.text.bodyLarge),
                          ],
                        ),
                      ),
                      if (!largeText) ...[
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.42),
                          child: FitText(fmt.money(d.amount), alignment: Alignment.centerRight, style: context.text.bodyLarge),
                        ),
                      ],
                      IconButton(
                        tooltip: 'Delete entry',
                        icon: Icon(LucideIcons.trash2, size: 18, color: context.palette.textMuted),
                        onPressed: () => _deleteEntries(app, ScaffoldMessenger.of(context), [d], 'Entry deleted'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => showDebtEditor(context, person: p.name, gave: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: context.palette.field,
                      foregroundColor: context.palette.text,
                      side: BorderSide(color: context.palette.hairline),
                    ),
                    child: const Text('You gave'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => showDebtEditor(context, person: p.name, gave: false),
                    child: const Text('You got'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showDebtEditor(BuildContext context, {Debt? entry, String? person, bool gave = true}) =>
    showAppSheet(context, (_) => _DebtEditor(entry: entry, person: person, gave: gave));

class _DebtEditor extends StatefulWidget {
  const _DebtEditor({this.entry, this.person, required this.gave});
  final Debt? entry;
  final String? person;
  final bool gave;

  @override
  State<_DebtEditor> createState() => _DebtEditorState();
}

class _DebtEditorState extends State<_DebtEditor> {
  late final _person = TextEditingController(text: widget.entry?.person ?? widget.person ?? '');
  late final _amount = TextEditingController(text: widget.entry == null ? '' : Formatter.inputAmount(widget.entry!.amount));
  late final _notes = TextEditingController(text: widget.entry?.notes ?? '');
  late bool _gave = widget.entry?.gave ?? widget.gave;
  late DateTime _date = widget.entry?.date ?? dayOf(DateTime.now());
  String? _personError;
  String? _amountError;
  bool _saving = false;

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _person.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final amount = Formatter.parseAmount(_amount.text);
    setState(() {
      _personError = name.isEmpty ? 'Enter a name' : null;
      _amountError = amount == null
          ? 'Enter an amount greater than zero'
          : amount > Formatter.maxAmount
          ? 'That amount is too large'
          : null;
    });
    if (_personError != null || _amountError != null) return;
    _saving = true;
    final now = DateTime.now();
    final notes = _notes.text.trim();
    await AppScope.read(context).saveDebt(
      Debt(
        id: widget.entry?.id ?? AppState.newId(),
        person: name,
        amount: amount!,
        gave: _gave,
        date: _date,
        notes: notes.isEmpty ? null : notes,
        createdAt: widget.entry?.createdAt ?? now,
        updatedAt: now,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final entry = widget.entry!;
    Navigator.pop(context);
    await _deleteEntries(app, messenger, [entry], 'Entry deleted');
  }

  Future<void> _pickDate() async {
    // Or the keyboard comes back over the form when the picker closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now(), first = DateTime(2000);
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _date.isBefore(first) ? _date : first,
      lastDate: _date.isAfter(now) ? _date : now,
    );
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final typed = personKey(_person.text);
    final known = [
      for (final x in personBalances(AppScope.of(context).debts))
        if (personKey(x.name) != typed && personKey(x.name).startsWith(typed)) x.name,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.entry == null ? 'New udhaar entry' : 'Edit entry', style: context.text.titleLarge),
          const SizedBox(height: 16),
          Segmented(
            values: const [true, false],
            selected: _gave,
            label: (g) => g ? 'You gave' : 'You got',
            onSelected: (g) => setState(() => _gave = g),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _person,
            textCapitalization: TextCapitalization.words,
            autofocus: widget.entry == null && widget.person == null,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _personError = null),
            decoration: InputDecoration(labelText: 'Person', errorText: _personError),
          ),
          if (known.isNotEmpty && widget.entry == null && widget.person == null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in known.take(5)) Pill(label: name, selected: false, onTap: () => setState(() => _person.text = name)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _amount,
            autofocus: widget.person != null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            onChanged: (_) => setState(() => _amountError = null),
            decoration: InputDecoration(labelText: 'Amount', prefixText: '${fmt.currency.symbol} ', errorText: _amountError),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _notes,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
          ),
          const SizedBox(height: 14),
          Pill(
            label: _date == dayOf(DateTime.now()) ? 'Today' : fmt.date(_date),
            selected: false,
            leading: Icon(LucideIcons.calendarDays, size: 16, color: p.textMuted),
            onTap: _pickDate,
          ),
          const SizedBox(height: 22),
          FilledButton(onPressed: _save, child: const Text('Save')),
          if (widget.entry != null)
            Center(
              child: TextButton(
                onPressed: _delete,
                style: TextButton.styleFrom(foregroundColor: p.danger),
                child: const Text('Delete entry'),
              ),
            ),
        ],
      ),
    );
  }
}

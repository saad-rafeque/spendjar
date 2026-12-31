import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/analytics.dart';
import '../state/app_state.dart';
import 'budgets.dart' show announceBudget;
import 'motion.dart';
import 'repeats.dart';
import 'widgets.dart';

bool _formOpen = false;

/// Opens the form. Does nothing if one is already open, so tapping the widget
/// or a reminder never hides a half-typed expense behind a second form.
Future<void> openExpenseForm(BuildContext context, {Expense? expense, String? categoryId}) async {
  if (_formOpen) return;
  final from = context.findRenderObject(); // the + button, when that opened it
  _formOpen = true; // cleared when the form is disposed
  await Navigator.of(context, rootNavigator: true).push(
    RevealRoute(
      from: from is RenderBox && from.size.longestSide < 100 ? from.localToGlobal(Offset.zero) & from.size : null,
      radius: context.palette.glass ? 28 : 16,
      color: context.palette.accent,
      builder: (_) => ExpenseForm(expense: expense, categoryId: categoryId),
    ),
  );
}

/// Add or edit an expense. Built for speed: amount is focused, today and the
/// current time are preselected, and recent titles fill in one tap.
class ExpenseForm extends StatefulWidget {
  const ExpenseForm({super.key, this.expense, this.categoryId});
  final Expense? expense;

  /// Preselected category for a new expense (from the home-screen widget).
  final String? categoryId;

  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  late final _amount = TextEditingController(text: widget.expense == null ? '' : Formatter.inputAmount(widget.expense!.amount));
  late final _title = TextEditingController(text: widget.expense?.title ?? '');
  late final _notes = TextEditingController(text: widget.expense?.notes ?? '');
  late String _categoryId = _initialCategory();
  late DateTime _date = dayOf(widget.expense?.occurredAt ?? DateTime.now());
  late TimeOfDay? _time = widget.expense == null
      ? TimeOfDay.now()
      : widget.expense!.hasTime
      ? TimeOfDay.fromDateTime(widget.expense!.occurredAt)
      : null;
  late PaymentMethod? _method = widget.expense?.paymentMethod;
  late bool _recurring = widget.expense?.recurring ?? false;

  /// How often this adds itself. Null: only marked as recurring.
  RepeatEvery? _every;
  String? _amountError;
  bool _saving = false;

  bool get _editing => widget.expense != null;

  /// The expense's or preset category, else Food; the first one left if that was deleted.
  String _initialCategory() {
    final cats = AppScope.read(context).categories;
    final want = widget.expense?.categoryId ?? widget.categoryId ?? 'food';
    return cats.any((c) => c.id == want) || cats.isEmpty ? want : cats.first.id;
  }

  @override
  void dispose() {
    _formOpen = false;
    _amount.dispose();
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Most-used titles from the last 90 days, each with its latest category.
  List<(String, String)> _suggestions(AppState app) {
    final since = addDays(DateTime.now(), -90);
    final counts = <String, int>{};
    final cat = <String, String>{};
    for (final e in app.expenses) {
      if (e.occurredAt.isBefore(since)) break;
      counts[e.title] = (counts[e.title] ?? 0) + 1;
      cat.putIfAbsent(e.title, () => e.categoryId);
    }
    final top = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [for (final t in top.take(6)) (t, cat[t]!)];
  }

  Future<void> _save() async {
    final amount = Formatter.parseAmount(_amount.text);
    if (amount == null) {
      setState(() => _amountError = 'Enter an amount greater than zero');
      return;
    }
    if (amount > Formatter.maxAmount) {
      setState(() => _amountError = 'That amount is too large');
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final app = AppScope.read(context);
    final now = DateTime.now();
    final t = _time;
    final occurred = t == null ? _date : DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);
    final title = _title.text.trim().isEmpty ? app.categoryName(_categoryId) : _title.text.trim();
    final notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
    final e =
        widget.expense?.copyWith(
          amount: amount,
          title: title,
          categoryId: _categoryId,
          occurredAt: occurred,
          hasTime: t != null,
          notes: () => notes,
          paymentMethod: () => _method,
          recurring: _recurring,
          updatedAt: now,
        ) ??
        Expense(
          id: AppState.newId(),
          amount: amount,
          title: title,
          categoryId: _categoryId,
          occurredAt: occurred,
          hasTime: t != null,
          notes: notes,
          paymentMethod: _method,
          recurring: _recurring,
          createdAt: now,
          updatedAt: now,
        );
    final List<BudgetStatus> alerts;
    try {
      alerts = await app.saveExpense(e);
      if (_recurring && _every != null) await app.startRepeat(e, _every!);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(const SnackBar(content: Text('The expense could not be saved. Please try again.')));
      return;
    }
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
    for (final a in alerts) {
      await announceBudget(app, messenger, a);
    }
  }

  Future<void> _pickDate() async {
    // Or the keyboard comes back over the form when the picker closes.
    FocusManager.instance.primaryFocus?.unfocus();
    // Restored expenses can lie outside the usual range; the picker must still open.
    final now = DateTime.now(), first = DateTime(2000);
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _date.isBefore(first) ? _date : first,
      lastDate: _date.isAfter(now) ? _date : now,
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final t = await showTimePicker(context: context, initialTime: _time ?? TimeOfDay.now());
    if (t != null) setState(() => _time = t);
  }

  /// Long amounts shrink so every digit stays visible.
  double _fitAmount(TextStyle style) {
    double width(String t, TextStyle s) {
      final painter = TextPainter(text: TextSpan(text: t, style: s), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final symbol = width(AppScope.read(context).settings.currency.symbol, context.text.headlineSmall!);
    // The page, less its gutters, the gap and the cursor.
    final room = MediaQuery.sizeOf(context).width - 2 * gutter - symbol - 8 - 8;
    return style.fontSize! * math.min(1, room / math.max(1, width(_amount.text, style)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.palette;
    final today = dayOf(DateTime.now());
    final amountStyle = context.text.displaySmall!.copyWith(fontSize: 46);
    final yesterday = addDays(today, -1);
    final suggestions = _editing ? const <(String, String)>[] : _suggestions(app);

    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: IconButton(tooltip: 'Close', icon: const Icon(LucideIcons.x), onPressed: () => Navigator.pop(context)),
          title: Text(_editing ? 'Edit expense' : 'New expense'),
          // Reachable while the keyboard covers the bottom button.
          actions: [
            TextButton(onPressed: _saving ? null : _save, child: const Text('Save')),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            const SizedBox(height: 12),
            // Amount
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Column(
                children: [
                  Text('Amount', style: context.text.labelMedium),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(app.settings.currency.symbol, style: context.text.headlineSmall!.copyWith(color: p.textMuted)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: IntrinsicWidth(
                        child: TextField(
                          controller: _amount,
                          autofocus: !_editing,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                          style: amountStyle.copyWith(fontSize: _fitAmount(amountStyle)),
                          cursorColor: p.accentText,
                          onChanged: (_) => setState(() => _amountError = null),
                          decoration: InputDecoration(
                            hintText: '0',
                            hintStyle: context.text.displaySmall!.copyWith(fontSize: 46, color: p.textFaint.withValues(alpha: 0.6)),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 6),
                            constraints: const BoxConstraints(minWidth: 60),
                          ),
                        ),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: Duration(milliseconds: stillMotion(context) ? 0 : 180),
                    child: _amountError == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(_amountError!, style: context.text.bodySmall!.copyWith(color: p.danger)),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            // Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: 'Dinner, fuel, groceries…',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  helperText: _title.text.isEmpty ? 'Optional. The category name is used if left empty.' : null,
                  helperStyle: context.text.labelSmall,
                  helperMaxLines: 3,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(20) + 22,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: gutter),
                  itemCount: suggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final (title, cat) = suggestions[i];
                    return Pill(
                      label: title,
                      selected: _title.text == title,
                      onTap: () => setState(() {
                        _title.text = title;
                        _categoryId = app.categories.any((c) => c.id == cat) ? cat : _categoryId;
                      }),
                    );
                  },
                ),
              ),
            ],
            _FieldLabel('Category'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in app.categories)
                    Pill(
                      label: c.name,
                      selected: c.id == _categoryId,
                      leading: Icon(categoryIcons[c.icon] ?? LucideIcons.circleEllipsis, size: 16, color: c.id == _categoryId ? p.onAccent : Color(c.color)),
                      onTap: () => setState(() => _categoryId = c.id),
                    ),
                ],
              ),
            ),
            _FieldLabel('Date'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Row(
                children: [
                  Pill(label: 'Today', selected: _date == today, onTap: () => setState(() => _date = today)),
                  const SizedBox(width: 8),
                  Pill(label: 'Yesterday', selected: _date == yesterday, onTap: () => setState(() => _date = yesterday)),
                  const SizedBox(width: 8),
                  Pill(
                    label: _date != today && _date != yesterday ? fmt.date(_date) : 'Pick a date',
                    selected: _date != today && _date != yesterday,
                    leading: Icon(
                      LucideIcons.calendarDays,
                      size: 16,
                      color: _date != today && _date != yesterday ? p.onAccent : p.textMuted,
                    ),
                    onTap: _pickDate,
                  ),
                ],
              ),
            ),
            _FieldLabel('Time'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Row(
                children: [
                  Pill(
                    label: _time == null ? 'Add time' : _time!.format(context),
                    selected: false,
                    leading: Icon(LucideIcons.clock, size: 16, color: p.textMuted),
                    onTap: _pickTime,
                  ),
                  if (_time != null)
                    IconButton(
                      tooltip: 'Remove time',
                      icon: Icon(LucideIcons.x, size: 18, color: p.textMuted),
                      onPressed: () => setState(() => _time = null),
                    ),
                ],
              ),
            ),
            _FieldLabel('Payment method', optional: true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in PaymentMethod.values)
                    Pill(label: m.label, selected: m == _method, onTap: () => setState(() => _method = m == _method ? null : m)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (widget.expense == null ? null : app.repeatOf(widget.expense!) case final repeat?)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: gutter),
                onTap: () => openRepeats(context),
                title: Text('Adds itself ${repeat.every.words}', style: context.text.bodyLarge),
                subtitle: Text('Changes here are for this one only. Tap to change or stop the next ones.', style: context.text.bodySmall),
                trailing: Icon(LucideIcons.chevronRight, size: 18, color: p.textFaint),
              )
            else ...[
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: gutter),
                value: _recurring,
                onChanged: (v) => setState(() {
                  _recurring = v;
                  _every = v ? RepeatEvery.month : null;
                }),
                title: Text('Recurring expense', style: context.text.bodyLarge),
                subtitle: Text(
                  _every == null ? 'Rent, internet, subscriptions, insurance' : 'Adds itself ${_every!.words} from now on',
                  style: context.text.bodySmall,
                ),
              ),
              if (_recurring)
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final r in RepeatEvery.values)
                        Pill(label: r.label, selected: r == _every, onTap: () => setState(() => _every = r == _every ? null : r)),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  hintText: 'Optional',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
            child: FilledButton(onPressed: _saving ? null : _save, child: Text(_editing ? 'Save changes' : 'Save expense')),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {this.optional = false});
  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(gutter, 24, gutter, 10),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text, style: context.text.titleSmall),
          if (optional) TextSpan(text: '  Optional', style: context.text.labelSmall),
        ],
      ),
    ),
  );
}

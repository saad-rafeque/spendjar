import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart' show Palette;
import '../data/models.dart';
import '../data/repository.dart';
import '../data/settings_store.dart';
import '../domain/analytics.dart';
import '../domain/merge.dart';
import '../services/data_transfer.dart';
import '../services/drive_sync.dart';
import '../services/native.dart';
import '../services/reminders.dart';
import '../services/updater.dart';

/// Single source of truth for the UI. Holds the raw expense list in memory;
/// all totals and charts are derived from it on demand (see domain/analytics).
// ponytail: whole history lives in memory; fine for years of personal
// expenses. Move to per-period SQL queries if lists reach ~100k rows.
class AppState extends ChangeNotifier {
  AppState(this._repo, this._store, this.reminders, this.settings, this.categories, this.expenses, this.budgets, this.totalBudget, this.debts, this.repeats) {
    fmt.currency = settings.currency;
    addListener(() {
      _dirty = true;
      _syncTimer?.cancel();
      _syncTimer = Timer(const Duration(seconds: 1), sync);
    });
  }

  Timer? _syncTimer;
  bool _dirty = false;
  DateTime _day = dayOf(DateTime.now());

  Updater updater = Updater();

  static Future<AppState> load() async {
    final repo = await Repository.open();
    final store = await SettingsStore.open();
    final reminders = Reminders();
    await reminders.init();
    final settings = store.load();
    // Alarms don't survive a force stop, and must follow the phone's time zone.
    if (settings.onboarded) unawaited(reminders.schedule(settings));
    final app = AppState(repo, store, reminders, settings, await repo.categories(), await repo.expenses(), await repo.budgets(), await repo.totalBudget(), await repo.debts(), await repo.repeats());
    await app.addDue();
    return app;
  }

  final Repository _repo;
  final SettingsStore _store;
  final Reminders reminders;

  Settings settings;
  List<Category> categories;

  /// Newest first.
  List<Expense> expenses;

  /// At most one per category.
  List<Budget> budgets;

  /// The limit for everything spent in a month, or null.
  Budget? totalBudget;

  Iterable<Budget> get _allBudgets => [?totalBudget, ...budgets];

  /// Newest first.
  List<Debt> debts;

  /// Expenses that add themselves.
  List<Repeat> repeats;

  Repeat? repeatOf(Expense e) => repeats.where((r) => r.made(e)).firstOrNull;

  /// What [addDue] just did. The shell tells the user and clears it.
  final autoAdded = ValueNotifier<({List<Expense> expenses, List<BudgetStatus> alerts})?>(null);

  Future<void>? _adding;

  /// Adds every repeating expense that fell due, also the ones missed while the
  /// app was closed, each on its own day. Never throws, so the app always opens.
  Future<void> addDue() => _adding ??= _addDue().catchError((Object e) {
    debugPrint('adding repeating expenses failed: $e');
  }).whenComplete(() => _adding = null);

  Future<void> _addDue() async {
    final now = DateTime.now();
    final due = [for (final r in repeats) ...dueExpenses(r, now)];
    if (due.isEmpty) return;
    final had = {for (final e in expenses) e.id};
    final before = budgetStatuses(expenses, _allBudgets, now);
    await _repo.addDue(due, [for (final r in repeats) if (!nextDue(r).isAfter(now)) r.copyWith(last: dayOf(now))]);
    repeats = await _repo.repeats();
    expenses = await _repo.expenses();
    notifyListeners();
    final added = [for (final e in due) if (!had.contains(e.id)) e];
    if (added.isEmpty) return;
    autoAdded.value = (expenses: added, alerts: crossedBudgets(before, budgetStatuses(expenses, _allBudgets, now)));
  }

  /// Makes [e] add itself again from now on. Dates already past are not filled
  /// in, so repeating an old expense never adds a pile of others.
  Future<void> startRepeat(Expense e, RepeatEvery every) async {
    final now = DateTime.now(), start = dayOf(e.occurredAt), today = dayOf(now);
    await saveRepeat(Repeat(
      id: e.id,
      amount: e.amount,
      title: e.title,
      categoryId: categories.any((c) => c.id == e.categoryId) ? e.categoryId : Category.otherId,
      every: every,
      start: start,
      last: start.isAfter(today) ? start : today,
      paymentMethod: e.paymentMethod,
      notes: e.notes,
      updatedAt: now,
    ));
  }

  Future<void> saveRepeat(Repeat r) async {
    await _repo.saveRepeat(r);
    repeats = await _repo.repeats();
    notifyListeners();
  }

  /// Expenses it already added stay.
  Future<void> stopRepeat(String id) async {
    await _repo.deleteRepeat(id);
    repeats = await _repo.repeats();
    notifyListeners();
  }

  bool get hasRecords => expenses.isNotEmpty || budgets.isNotEmpty || totalBudget != null || debts.isNotEmpty || repeats.isNotEmpty;

  static const _uuid = Uuid();
  static String newId() => _uuid.v4();

  Category category(String id) =>
      categories.where((c) => c.id == id).firstOrNull ??
      categories.firstWhere((c) => c.id == Category.otherId, orElse: () => defaultCategories.last);

  /// Also names the budget for the whole month.
  String categoryName(String id) => id == Budget.totalId ? 'Total' : category(id).name;

  /// Moves the expense to "Other" if its category has been deleted meanwhile
  /// (for example when undoing a delete).
  ///
  /// Returns the budgets this expense pushed close to or over their limit.
  Future<List<BudgetStatus>> saveExpense(Expense e) async {
    if (!categories.any((c) => c.id == e.categoryId)) e = e.copyWith(categoryId: Category.otherId);
    e = await _repo.saveExpense(e);
    final now = DateTime.now();
    final before = budgetStatuses(expenses, _allBudgets, now);
    expenses = [...expenses.where((x) => x.id != e.id), e]..sort(newestFirst);
    notifyListeners();
    return crossedBudgets(before, budgetStatuses(expenses, _allBudgets, now));
  }

  Future<void> saveDebt(Debt d) async {
    await _repo.saveDebt(d);
    debts = await _repo.debts();
    notifyListeners();
  }

  /// Puts back what [deleteDebts] removed.
  Future<void> saveDebts(List<Debt> list) async {
    await _repo.saveDebts(list);
    debts = await _repo.debts();
    notifyListeners();
  }

  Future<void> deleteDebts(List<Debt> list) async {
    await _repo.deleteDebts([for (final d in list) d.id]);
    debts = await _repo.debts();
    notifyListeners();
  }

  /// Sets the monthly limit for a category, or for everything with
  /// [Budget.totalId]; null removes it.
  Future<void> setBudget(String categoryId, int? amount) async {
    if (categoryId == Budget.totalId) {
      await _repo.saveTotalBudget(amount == null ? null : Budget(categoryId: categoryId, amount: amount, updatedAt: DateTime.now()));
      totalBudget = await _repo.totalBudget();
    } else if (amount == null) {
      await _repo.deleteBudget(categoryId);
    } else {
      await _repo.saveBudget(Budget(categoryId: categoryId, amount: amount, updatedAt: DateTime.now()));
    }
    budgets = await _repo.budgets();
    notifyListeners();
    await reminders.clearBudgetAlert(categoryId);
  }

  Future<void> deleteExpense(String id) async {
    await _repo.deleteExpense(id);
    expenses = expenses.where((x) => x.id != id).toList();
    notifyListeners();
  }

  Future<void> saveCategory(Category c) async {
    await _repo.saveCategory(c.copyWith(editedMs: DateTime.now().millisecondsSinceEpoch));
    categories = await _repo.categories();
    notifyListeners();
  }

  Future<void> deleteCategory(String id) async {
    if (id == Category.otherId) return;
    await _repo.deleteCategory(id);
    await _reload();
    notifyListeners();
    await reminders.clearBudgetAlert(id);
  }

  Future<void> _reload() async {
    categories = await _repo.categories();
    budgets = await _repo.budgets();
    totalBudget = await _repo.totalBudget();
    debts = await _repo.debts();
    repeats = await _repo.repeats();
    expenses = await _repo.expenses();
  }

  /// Google Drive sync, off until the user signs in.
  late DriveSync drive = driveWith();

  DriveSync driveWith({DriveAuth? auth, DriveApi? api}) => DriveSync(_store, merge: _mergeDrive, auth: auth, api: api);

  @visibleForTesting
  Future<Snapshot> snapshot() => _repo.snapshot();

  /// Brings [remote] (null when Drive is empty) into this phone and returns
  /// what both should now hold.
  ///
  /// Amounts carry no currency of their own, so data in different currencies
  /// is never mixed: a changed currency spreads to the other phones, an empty
  /// phone takes over Drive's, and anything else is left to the user.
  Future<(Snapshot, String)> _mergeDrive(Snapshot? remote) async {
    final mine = settings.currencyCode, theirs = remote?.currency?.code ?? mine;
    var currency = mine;
    if (theirs != mine && remote!.hasRecords) {
      final last = _store.driveCurrency;
      if (last == null ? !hasRecords : last == mine) {
        currency = theirs;
      } else if (last != theirs) {
        throw DriveProblem('Your Drive data is in $theirs, but this phone uses $mine. Set the same currency here to sync.');
      }
    }
    if (remote == null) return (await _repo.snapshot(), currency);
    final before = canonicalJson(await _repo.snapshot(), mine);
    final merged = await _repo.mergeWith(remote);
    if (canonicalJson(merged, currency) != before) {
      await _reload();
      currency == mine ? notifyListeners() : await updateSettings(settings.copyWith(currencyCode: currency));
      unawaited(addDue()); // what fell due while no phone was in use
    }
    return (merged, currency);
  }

  /// Merges a backup into the current data and returns what changed: expenses
  /// and udhaar entries added or updated, expenses kept because the one here is
  /// newer, and whether any category or budget changed.
  /// Nothing newer on this phone is overwritten:
  ///  * an expense that exists here with a later edit is kept;
  ///  * a built-in category takes the backup's name, icon and colour only if it
  ///    was never customised here;
  ///  * a category with the same name as one here is merged into it;
  ///  * a budget or udhaar entry is taken over unless the one here is newer;
  ///  * [currency] applies only when there are no expenses here yet.
  Future<({int expenses, int debts, int newer, bool other})> import(
    List<Category> cats,
    List<Expense> items, {
    List<Budget> budgets = const [],
    Budget? totalBudget,
    List<Debt> debts = const [],
    List<Repeat> repeats = const [],
    Currency? currency,
  }) async {
    final local = {for (final c in categories) c.id: c};
    final byName = {for (final c in categories) c.name.toLowerCase(): c.id};
    final target = {for (final id in local.keys) id: id};
    final save = <Category>[];
    for (final c in cats) {
      final mine = local[c.id];
      final sameName = byName[c.name.toLowerCase()];
      if (mine != null) {
        final untouched = defaultCategories.any((d) => d.id == c.id && d.sameLook(mine));
        if (untouched && !c.sameLook(mine) && (sameName == null || sameName == c.id)) {
          save.add(c);
          byName[c.name.toLowerCase()] = c.id;
        }
      } else if (sameName != null) {
        target[c.id] = sameName;
      } else {
        save.add(c);
        target[c.id] = c.id;
        byName[c.name.toLowerCase()] = c.id;
      }
    }
    final existing = {for (final e in expenses) e.id: e};
    final merged = [
      for (final e in items)
        if (existing[e.id] == null || e.updatedAt.isAfter(existing[e.id]!.updatedAt))
          e.copyWith(categoryId: target[e.categoryId] ?? Category.otherId),
    ];
    final newer = items.where((e) => existing[e.id]?.updatedAt.isAfter(e.updatedAt) ?? false).length;
    final firstData = expenses.isEmpty && this.debts.isEmpty;
    final limits = {for (final b in this.budgets) b.categoryId: b};
    final mergedBudgets = <Budget>[];
    for (final b in budgets) {
      final id = target[b.categoryId];
      if (id == null || (limits[id] != null && !b.updatedAt.isAfter(limits[id]!.updatedAt))) continue;
      mergedBudgets.add(Budget(categoryId: id, amount: b.amount, updatedAt: b.updatedAt));
    }
    final limit = this.totalBudget;
    final newTotal = totalBudget != null && (limit == null || totalBudget.updatedAt.isAfter(limit.updatedAt)) ? totalBudget : null;
    final known = {for (final d in this.debts) d.id: d};
    final mergedDebts = [
      for (final d in debts)
        if (known[d.id] == null || d.updatedAt.isAfter(known[d.id]!.updatedAt)) d,
    ];
    final running = {for (final r in this.repeats) r.id: r};
    final mergedRepeats = [
      for (final r in repeats)
        if (running[r.id] == null || r.updatedAt.isAfter(running[r.id]!.updatedAt))
          r.copyWith(
            categoryId: target[r.categoryId] ?? Category.otherId,
            last: running[r.id]?.last.isAfter(r.last) ?? false ? running[r.id]!.last : r.last,
          ),
    ];
    final now = DateTime.now().millisecondsSinceEpoch;
    await _repo.import([for (final c in save) c.copyWith(editedMs: now)], merged, budgets: mergedBudgets, totalBudget: newTotal, debts: mergedDebts, repeats: mergedRepeats);
    await _reload();
    if (firstData && currency != null && currency.code != settings.currencyCode) {
      await updateSettings(settings.copyWith(currencyCode: currency.code));
    } else {
      notifyListeners();
    }
    await addDue(); // what fell due since the backup was made
    return (expenses: merged.length, debts: mergedDebts.length, newer: newer, other: save.isNotEmpty || mergedBudgets.isNotEmpty || newTotal != null || mergedRepeats.isNotEmpty);
  }

  Future<void> updateSettings(Settings s) async {
    final old = settings;
    settings = s;
    fmt.currency = s.currency;
    notifyListeners();
    await _store.save(s);
    if (old.reminderEnabled != s.reminderEnabled ||
        old.reminderHour != s.reminderHour ||
        old.reminderMinute != s.reminderMinute ||
        old.reminderMessage != s.reminderMessage ||
        !_sameSet(old.reminderDays, s.reminderDays) ||
        !old.onboarded && s.onboarded) {
      await reminders.schedule(s);
    }
  }

  String? get backupFolder => _store.backupFolder;

  /// True while the last automatic backup could not be written.
  bool backupFailed = false;

  /// Remembers [folder] for automatic backups and writes one a second later.
  /// Null turns automatic backup off; existing files stay in the folder.
  Future<void> setBackupFolder(String? folder) async {
    await _store.setBackupFolder(folder);
    await _store.setLastBackupFile(null);
    backupFailed = false;
    notifyListeners();
  }

  PayAccount get payAccount => _store.payAccount;

  Future<void> setPayAccount(PayAccount a) async {
    await _store.setPayAccount(a);
    notifyListeners();
  }

  String? get seenUpdate => _store.seenUpdate;
  Future<void> setSeenUpdate(String version) => _store.setSeenUpdate(version);

  /// Rebuilds the UI when the calendar day has changed since the last call,
  /// so "Today" and the current month never show yesterday's.
  void refreshDay() {
    final today = dayOf(DateTime.now());
    if (today == _day) return;
    _day = today;
    notifyListeners();
    addDue();
  }

  /// The app is back in front: catch up with the date, time zone and wallpaper.
  Future<void> onResumed() async {
    refreshDay();
    unawaited(drive.sync());
    try {
      await Native.refreshWallpaper();
      if (await reminders.updateZone() && settings.onboarded) await reminders.schedule(settings);
    } catch (e) {
      debugPrint('resume refresh failed: $e');
    }
  }

  /// The app is leaving the screen and may be killed: write pending changes now.
  Future<void> flush() async {
    if (_dirty) await sync();
    await drive.flush();
  }

  Future<void>? _syncing;

  /// Pushes the latest data to the home-screen widget and the backup folder.
  /// Runs a second after any change; runs never overlap.
  Future<void> sync() async {
    while (_syncing != null) {
      await _syncing;
    }
    await (_syncing = _sync().whenComplete(() => _syncing = null));
  }

  Future<void> _sync() async {
    _syncTimer?.cancel();
    _dirty = false;
    try {
      await Native.updateWidget(jsonEncode(widgetData(DateTime.now())));
    } catch (e) {
      debugPrint('widget update failed: $e');
    }
    drive.schedule();
    final folder = backupFolder;
    if (folder == null || expenses.isEmpty && debts.isEmpty) return;
    try {
      final last = _store.lastBackupFile;
      final name = await writeAutoBackup(
        folder,
        backupJson(expenses.reversed.toList(), categories, settings.currency, budgets: budgets, totalBudget: totalBudget, debts: debts, repeats: repeats),
        lastFile: last,
      );
      if (name != last) await _store.setLastBackupFile(name);
      _setBackupFailed(false);
    } catch (e) {
      // Folder deleted or permission revoked: keep the setting so the user
      // sees the problem in Settings and can pick a new one.
      debugPrint('auto backup failed: $e');
      _setBackupFailed(true);
    }
  }

  void _setBackupFailed(bool failed) {
    if (backupFailed == failed) return;
    backupFailed = failed;
    super.notifyListeners();
    // Only a status change: nothing new to sync.
    _syncTimer?.cancel();
    _dirty = false;
  }

  /// What the home-screen widgets show: totals, a 7-day chart (oldest first, minor
  /// units) and the latest three expenses. `days` holds the totals as they
  /// will read on each of the next [_widgetDays] days, so the widget rolls
  /// over at midnight without the app being opened. With app lock on the
  /// widgets get no amounts at all.
  Map<String, Object> widgetData(DateTime now) => settings.appLock ? {'locked': true, 'look': _widgetLook()} : {
    'look': _widgetLook(),
    'days': [
      for (var ahead = 0; ahead < _widgetDays; ahead++)
        if (addDays(now, ahead) case final day) {'date': _isoDay(day), ..._widgetTotals(day)},
    ],
    'recent': [for (final e in expenses.take(3)) '${e.title} · ${fmt.money(e.amount)}'],
  };

  /// Colours of the widgets. They sit on a wallpaper, so they always use the
  /// dark version of a theme.
  Map<String, Object> _widgetLook() {
    final own = settings.widgetTheme;
    final p = Palette.of(own ?? settings.colorTheme, Brightness.dark, wallpaper: Native.wallpaperSeed.value).tuned(own: own == null ? settings.accent : null);
    return {
      'scene': ?p.scene,
      'glow': [for (final c in p.glow.isEmpty ? [p.card, p.bg] : p.glow) c.toARGB32()],
      'bg': p.bg.toARGB32(),
      'accent': p.accent.toARGB32(),
      'onAccent': p.onAccent.toARGB32(),
      'chart': p.chart.toARGB32(),
      'chart2': p.chart2.toARGB32(),
      'fill': settings.widgetFill,
    };
  }

  /// After this many days without opening the app, week and month are both zero.
  static const _widgetDays = 32;

  static String _isoDay(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  Map<String, Object> _widgetTotals(DateTime day) {
    final month = inPeriod(expenses, Period.month(day));
    final total = totalOf(month);
    final cats = categoryTotals(month);
    // What doesn't fit in [rows] shares the last one.
    List<Map<String, Object>> split(int rows) {
      final shown = cats.length > rows ? rows - 1 : cats.length;
      return [
        for (final c in cats.take(shown))
          {'name': categoryName(c.categoryId), 'color': category(c.categoryId).color, 'amount': fmt.money(c.total), 'share': c.share},
        if (shown < cats.length)
          {
            'name': 'Rest',
            'color': 0xFF8A93A8,
            'amount': fmt.money(cats.skip(shown).fold<int>(0, (s, c) => s + c.total)),
            'share': cats.skip(shown).fold<double>(0, (s, c) => s + c.share),
          },
      ];
    }

    final limit = totalBudget?.amount;
    final left = limit == null ? 0 : limit - total, daysLeft = daysBetween(day, Period.month(day).end);
    final week = [for (final d in dailyTotals(expenses, Period.lastDays(7, day))) d.total];
    return {
      'today': fmt.money(week.last),
      'month': fmt.money(total),
      'monthName': fmt.monthName(day),
      'categories': split(4),
      if (cats.length > 4) 'more': split(7), // for a taller widget
      if (limit != null)
        'budget': {
          'left': fmt.money((limit - total).abs()),
          'over': total > limit,
          'near': total >= limit * budgetWarnAt,
          'limit': fmt.money(limit),
          'share': total / limit,
        },
      if (left > 0) 'perDay': fmt.money(left ~/ daysLeft),
      'line': [for (final d in dailyTotals(expenses, Period.lastDays(14, day))) d.total],
      'week': week,
      'weekTotal': fmt.money(week.fold(0, (a, b) => a + b)),
    };
  }

  static bool _sameSet(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);
}

/// Exposes [AppState] to the tree and rebuilds dependents when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// For callbacks that must not subscribe to rebuilds.
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

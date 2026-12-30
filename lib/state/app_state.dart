import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/settings_store.dart';
import '../domain/analytics.dart';
import '../services/data_transfer.dart';
import '../services/native.dart';
import '../services/reminders.dart';
import '../services/updater.dart';

/// Single source of truth for the UI. Holds the raw expense list in memory;
/// all totals and charts are derived from it on demand (see domain/analytics).
// ponytail: whole history lives in memory; fine for years of personal
// expenses. Move to per-period SQL queries if lists reach ~100k rows.
class AppState extends ChangeNotifier {
  AppState(this._repo, this._store, this.reminders, this.settings, this.categories, this.expenses, this.budgets, this.debts) {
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
    return AppState(repo, store, reminders, settings, await repo.categories(), await repo.expenses(), await repo.budgets(), await repo.debts());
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

  /// Newest first.
  List<Debt> debts;

  static const _uuid = Uuid();
  static String newId() => _uuid.v4();

  Category category(String id) =>
      categories.where((c) => c.id == id).firstOrNull ??
      categories.firstWhere((c) => c.id == Category.otherId, orElse: () => defaultCategories.last);

  String categoryName(String id) => category(id).name;

  /// Moves the expense to "Other" if its category has been deleted meanwhile
  /// (for example when undoing a delete).
  ///
  /// Returns the budget this expense pushed close to or over its limit, if any.
  Future<BudgetStatus?> saveExpense(Expense e) async {
    if (!categories.any((c) => c.id == e.categoryId)) e = e.copyWith(categoryId: Category.otherId);
    await _repo.saveExpense(e);
    final now = DateTime.now();
    final before = budgetStatuses(expenses, budgets, now);
    expenses = [...expenses.where((x) => x.id != e.id), e]..sort(newestFirst);
    notifyListeners();
    return crossedBudget(before, budgetStatuses(expenses, budgets, now));
  }

  Future<void> saveDebt(Debt d) async {
    await _repo.saveDebt(d);
    debts = await _repo.debts();
    notifyListeners();
  }

  Future<void> deleteDebt(String id) async {
    await _repo.deleteDebt(id);
    debts = await _repo.debts();
    notifyListeners();
  }

  /// Sets the monthly limit for a category; null removes it.
  Future<void> setBudget(String categoryId, int? amount) async {
    if (amount == null) {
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
    await _repo.saveCategory(c);
    categories = await _repo.categories();
    notifyListeners();
  }

  Future<void> deleteCategory(String id) async {
    if (id == Category.otherId) return;
    await _repo.deleteCategory(id);
    categories = await _repo.categories();
    budgets = await _repo.budgets();
    expenses = await _repo.expenses();
    notifyListeners();
    await reminders.clearBudgetAlert(id);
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
    List<Debt> debts = const [],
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
    final known = {for (final d in this.debts) d.id: d};
    final mergedDebts = [
      for (final d in debts)
        if (known[d.id] == null || d.updatedAt.isAfter(known[d.id]!.updatedAt)) d,
    ];
    await _repo.import(save, merged, budgets: mergedBudgets, debts: mergedDebts);
    categories = await _repo.categories();
    this.budgets = await _repo.budgets();
    this.debts = await _repo.debts();
    expenses = await _repo.expenses();
    if (firstData && currency != null && currency.code != settings.currencyCode) {
      await updateSettings(settings.copyWith(currencyCode: currency.code));
    } else {
      notifyListeners();
    }
    return (expenses: merged.length, debts: mergedDebts.length, newer: newer, other: save.isNotEmpty || mergedBudgets.isNotEmpty);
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

  String? get seenUpdate => _store.seenUpdate;
  Future<void> setSeenUpdate(String version) => _store.setSeenUpdate(version);

  /// Rebuilds the UI when the calendar day has changed since the last call,
  /// so "Today" and the current month never show yesterday's.
  void refreshDay() {
    final today = dayOf(DateTime.now());
    if (today == _day) return;
    _day = today;
    notifyListeners();
  }

  /// The app is back in front: catch up with the date, time zone and wallpaper.
  Future<void> onResumed() async {
    refreshDay();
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
    final folder = backupFolder;
    if (folder == null || expenses.isEmpty && debts.isEmpty) return;
    try {
      final last = _store.lastBackupFile;
      final name = await writeAutoBackup(
        folder,
        backupJson(expenses.reversed.toList(), categories, settings.currency, budgets: budgets, debts: debts),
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

  /// What the widget shows: totals, a 7-day chart (oldest first, minor
  /// units) and the latest three expenses. `days` holds the totals as they
  /// will read on each of the next [_widgetDays] days, so the widget rolls
  /// over at midnight without the app being opened.
  Map<String, Object> widgetData(DateTime now) => {
    'days': [
      for (var ahead = 0; ahead < _widgetDays; ahead++)
        if (addDays(now, ahead) case final day) {'date': _isoDay(day), ..._widgetTotals(day)},
    ],
    'recent': [for (final e in expenses.take(3)) '${e.title} · ${fmt.money(e.amount)}'],
  };

  /// After this many days without opening the app, week and month are both zero.
  static const _widgetDays = 32;

  static String _isoDay(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  Map<String, Object> _widgetTotals(DateTime day) {
    final week = [for (final d in dailyTotals(expenses, Period.lastDays(7, day))) d.total];
    return {
      'today': fmt.money(week.last),
      'month': fmt.money(totalOf(inPeriod(expenses, Period.month(day)))),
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

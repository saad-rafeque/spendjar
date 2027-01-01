import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/data/models.dart';
import 'package:lifesync/domain/analytics.dart';
import 'package:lifesync/domain/merge.dart';
import 'package:lifesync/services/data_transfer.dart';
import 'package:lifesync/state/app_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final day = DateTime(2026, 12, 1, 9);
Expense expense(String id, {int amount = 100, String cat = 'food', DateTime? at, DateTime? edited}) => Expense(
  id: id, amount: amount, title: id, categoryId: cat, occurredAt: at ?? day, hasTime: true, createdAt: day, updatedAt: edited ?? day); //

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    dir = await Directory.systemTemp.createTemp('lifesync');
    await databaseFactory.setDatabasesPath(dir.path);
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  test('a database from version 1.1.0 upgrades with every row intact', () async {
    final old = await openDatabase(p.join(dir.path, 'lifesync.db'), version: 1, onCreate: (db, _) async {
      await db.execute('CREATE TABLE categories(id TEXT PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL, color INTEGER NOT NULL, position INTEGER NOT NULL DEFAULT 0)');
      await db.execute('''CREATE TABLE expenses(id TEXT PRIMARY KEY, amount INTEGER NOT NULL CHECK (amount > 0), title TEXT NOT NULL,
        category_id TEXT NOT NULL REFERENCES categories(id), occurred_at INTEGER NOT NULL, has_time INTEGER NOT NULL DEFAULT 0, notes TEXT,
        payment_method TEXT, recurring INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
      for (final c in defaultCategories) {
        await db.insert('categories', c.toMap()..remove('updated_at'));
      }
      await db.update('categories', {'name': 'Petrol'}, where: "id = 'transport'");
      await db.delete('categories', where: "id = 'travel'");
      for (var i = 0; i < 50; i++) {
        await db.insert('expenses', expense('e$i', amount: i + 1, at: day.subtract(Duration(days: i))).toMap()..remove('occurred_local'));
      }
    });
    await old.close();

    final app = await AppState.load();
    expect(app.expenses.length, 50);
    expect(app.expenses.first.occurredAt, day);
    expect(totalOf(app.expenses), 50 * 51 ~/ 2);
    // Synced with a fresh phone, the old changes to built-in categories win.
    for (final m in [merge(await app.snapshot(), const Snapshot(defaultCategories, [])), merge(const Snapshot(defaultCategories, []), await app.snapshot())]) {
      expect(m.categories.firstWhere((c) => c.id == 'transport').name, 'Petrol');
      expect(m.categories.any((c) => c.id == 'travel'), isFalse);
    }
    final raw = await databaseFactory.openDatabase(p.join(dir.path, 'lifesync.db'));
    expect((await raw.query('expenses', where: 'occurred_local IS NULL')), isEmpty);
  });

  test('my account details are kept, and stay out of the synced copy and backups', () async {
    final app = await AppState.load();
    await app.setPayAccount(const PayAccount(name: 'Saad', bank: 'Meezan', number: 'PK00987654'));
    expect((await AppState.load()).payAccount.number, 'PK00987654');
    expect(canonicalJson(await app.snapshot(), 'PKR'), isNot(contains('PK00987654')));
    expect(backupJson(app.expenses, app.categories, app.settings.currency, debts: app.debts), isNot(contains('PK00987654')));
    await app.setPayAccount(const PayAccount());
    expect((await AppState.load()).payAccount.usable, isFalse);
  });

  test('saving into a deleted category files the expense under Other', () async {
    final app = await AppState.load();
    await app.deleteCategory('food');
    await app.saveExpense(expense('x'));
    expect(app.expenses.single.categoryId, Category.otherId);
  });

  test('editing a category keeps its expenses', () async {
    final app = await AppState.load();
    await app.saveExpense(expense('x'));
    await app.saveCategory(app.category('food').copyWith(name: 'Eating out'));
    expect(app.expenses.single.categoryId, 'food');
    expect(app.categoryName('food'), 'Eating out');
  });

  test('import merges without losing newer edits or duplicating categories', () async {
    final app = await AppState.load();
    await app.saveCategory(const Category(id: 'mine', name: 'Gym', icon: 'fitness', color: 1, position: 9));
    await app.saveCategory(app.category('bills').copyWith(name: 'My bills'));
    await app.saveExpense(expense('kept', amount: 500, edited: day.add(const Duration(days: 5))));
    final done = await app.import(
      [
        const Category(id: 'theirs', name: 'gym', icon: 'wallet', color: 2),
        app.category('food').copyWith(name: 'Groceries'),
        const Category(id: 'bills', name: 'Utilities', icon: 'bills', color: 3),
      ],
      [expense('kept', amount: 1), expense('new', cat: 'theirs'), expense('lost', cat: 'unknown')],
      currency: currencyFor('USD'),
    );
    expect((done.expenses, done.newer, done.other), (2, 1, true));
    final byId = {for (final e in app.expenses) e.id: e};
    expect(byId['kept']!.amount, 500);
    expect(byId['new']!.categoryId, 'mine');
    expect(byId['lost']!.categoryId, Category.otherId);
    expect(app.categoryName('food'), 'Groceries');
    expect(app.categoryName('bills'), 'My bills');
    expect(app.settings.currencyCode, 'PKR'); // there was data already
  });

  test('restoring the same backup twice changes nothing the second time', () async {
    final app = await AppState.load();
    final items = [expense('a'), expense('b')];
    expect((await app.import([], items)).expenses, 2);
    expect(await app.import([], items), (expenses: 0, debts: 0, newer: 0, other: false));
    await app.deleteExpense('a');
    expect((await app.import([], items)).expenses, 1);
    expect(app.expenses.length, 2);
  });

  test('budgets alert once at 80% and once when exceeded, for this month only', () async {
    final app = await AppState.load();
    final now = DateTime.now();
    await app.setBudget('food', 1000);
    expect(await app.saveExpense(expense('a', amount: 700, at: now)), isEmpty);
    expect((await app.saveExpense(expense('b', amount: 100, at: now))).single.level, BudgetLevel.near);
    expect(await app.saveExpense(expense('c', amount: 100, at: now)), isEmpty);
    expect(await app.saveExpense(expense('d', amount: 100, at: now)), isEmpty); // exactly at the limit
    expect((await app.saveExpense(expense('e', amount: 1, at: now))).single.level, BudgetLevel.over);
    expect(await app.saveExpense(expense('f', amount: 5000, at: addMonths(now, -1))), isEmpty);
    expect(await app.saveExpense(expense('g', amount: 5000, at: now, cat: 'bills')), isEmpty);
  });

  test('the total budget counts every category and alerts next to a category budget', () async {
    final app = await AppState.load();
    final now = DateTime.now();
    await app.setBudget(Budget.totalId, 1000);
    await app.setBudget('food', 500);
    expect(await app.saveExpense(expense('a', amount: 390, at: now)), isEmpty);
    expect(await app.saveExpense(expense('b', amount: 300, at: now, cat: 'bills')), isEmpty);
    expect([for (final b in await app.saveExpense(expense('c', amount: 120, at: now))) (b.categoryId, b.level)],
        unorderedEquals([(Budget.totalId, BudgetLevel.near), ('food', BudgetLevel.over)]));
    expect([for (final b in await app.saveExpense(expense('d', amount: 200, at: now, cat: 'travel'))) (b.categoryId, b.spent, b.level)],
        [(Budget.totalId, 1010, BudgetLevel.over)]);
    expect(app.budgets.single.categoryId, 'food'); // the total is never listed as a category

    final again = await AppState.load();
    expect(again.totalBudget!.amount, 1000);
    await again.setBudget(Budget.totalId, null);
    expect((await AppState.load()).totalBudget, isNull);
    expect(again.budgets.single.amount, 500);
  });

  test('the total budget is restored from a backup unless the one here is newer', () async {
    final app = await AppState.load();
    Budget total(int amount, int year) => Budget(categoryId: Budget.totalId, amount: amount, updatedAt: DateTime(year));
    expect((await app.import([], [], totalBudget: total(5, 2020))).other, isTrue);
    expect(app.totalBudget!.amount, 5);
    await app.import([], [], totalBudget: total(6, 2019));
    expect(app.totalBudget!.amount, 5);
    await app.import([], []); // a backup without one keeps it
    expect(app.totalBudget!.amount, 5);
  });

  for (final from in [4, 5]) {
    test('a database from SpendJar 1.${from - 4}.0 upgrades with expenses, budgets and udhaar intact', () async {
    final app = await AppState.load();
    await app.saveExpense(expense('x', amount: 700));
    await app.setBudget('food', 1000);
    await app.saveDebt(Debt(id: 'd', person: 'Ali', amount: 5, gave: true, date: day, createdAt: day, updatedAt: day));
    if (from == 5) await app.setBudget(Budget.totalId, 8000);
    // Back to what that version left on the phone: without the newer tables.
    final path = p.join(dir.path, 'lifesync.db');
    final db = await databaseFactory.openDatabase(path);
    await db.execute('ALTER TABLE categories DROP COLUMN updated_at');
    await db.execute('DROP TABLE deletions');
    if (from == 4) {
      await db.execute('DROP TABLE total_budget');
      await db.execute('DROP TABLE repeats');
    }
    await db.setVersion(from);
    await db.close();

    final after = await AppState.load();
    expect((after.expenses.single.amount, after.budgets.single.amount, after.debts.single.person, after.totalBudget?.amount), (700, 1000, 'Ali', from == 5 ? 8000 : null));
    await after.setBudget(Budget.totalId, 9000);
    expect((await AppState.load()).totalBudget!.amount, 9000);
  });
  }

  test('a budget survives editing its category, and goes with a deleted one', () async {
    final app = await AppState.load();
    await app.setBudget('food', 1000);
    await app.saveCategory(app.category('food').copyWith(name: 'Eating out'));
    expect((await AppState.load()).budgets.single.amount, 1000);
    await app.deleteCategory('food');
    expect(app.budgets, isEmpty);
  });

  test('budgets are restored from a backup unless the one here is newer', () async {
    final app = await AppState.load();
    await app.setBudget('food', 1000);
    final old = DateTime(2020);
    await app.import([], [], budgets: [
      Budget(categoryId: 'food', amount: 5, updatedAt: old),
      Budget(categoryId: 'bills', amount: 7, updatedAt: old),
      Budget(categoryId: 'gone', amount: 9, updatedAt: old),
    ]);
    expect({for (final b in app.budgets) b.categoryId: b.amount}, {'food': 1000, 'bills': 7});
  });

  group('repeating expenses', () {
    final now = DateTime.now(), today = dayOf(now);
    Repeat repeat(RepeatEvery every, DateTime start, DateTime last, {String id = 'rent', int amount = 500, DateTime? edited}) =>
        Repeat(id: id, amount: amount, title: 'Rent', categoryId: 'bills', every: every, start: start, last: last, updatedAt: edited ?? start);
    List<String> days(Repeat r, DateTime until) => [for (final e in dueExpenses(r, until)) e.id.split('@').last];

    test('fall on the same day, or the last day of a shorter month', () {
      final start = DateTime(2027, 12, 31);
      expect(days(repeat(RepeatEvery.month, start, start), DateTime(2028, 4, 30, 9)), ['2028-01-31', '2028-02-29', '2028-03-31', '2028-04-30']);
      expect(days(repeat(RepeatEvery.week, start, start), DateTime(2028, 1, 14)), ['2028-01-07', '2028-01-14']);
      final leap = DateTime(2028, 2, 29);
      expect(days(repeat(RepeatEvery.year, leap, leap), DateTime(2032, 3)), ['2029-02-28', '2030-02-28', '2031-02-28', '2032-02-29']);
      expect(nextDue(repeat(RepeatEvery.month, start, DateTime(2028, 2, 10))), DateTime(2028, 2, 29));
    });

    test('missed ones are added once when the app opens, and count in the budgets', () async {
      final app = await AppState.load();
      await app.setBudget('bills', 400);
      await app.saveRepeat(repeat(RepeatEvery.week, addDays(today, -21), addDays(today, -14)));
      final opened = await AppState.load();
      expect([for (final e in opened.expenses) e.occurredAt], [today, addDays(today, -7)]);
      expect(opened.expenses.every((e) => e.recurring && e.amount == 500 && opened.repeatOf(e) != null), isTrue);
      expect(opened.autoAdded.value!.expenses.length, 2);
      expect(opened.autoAdded.value!.alerts.single.level, BudgetLevel.over);

      // Deleting or editing one is final, and nothing is added twice.
      await opened.deleteExpense(opened.expenses.first.id);
      await opened.saveExpense(opened.expenses.single.copyWith(amount: 9));
      await opened.addDue();
      final again = await AppState.load();
      expect((again.expenses.single.amount, again.autoAdded.value), (9, null));
      await again.stopRepeat('rent');
      expect(again.repeats, isEmpty);
      expect(again.expenses.length, 1);
    });

    test('repeating an old expense does not fill in the past', () async {
      final app = await AppState.load();
      final old = expense('old', at: addDays(today, -70));
      await app.saveExpense(old);
      await app.startRepeat(old, RepeatEvery.week);
      await app.addDue();
      expect(app.expenses.length, 1);
      expect(nextDue(app.repeats.single), addDays(today, 7));
    });

    test('a deleted category moves them to Other', () async {
      final app = await AppState.load();
      await app.saveRepeat(repeat(RepeatEvery.month, today, today));
      await app.deleteCategory('bills');
      expect((await AppState.load()).repeats.single.categoryId, Category.otherId);
    });

    test('a restore brings them back, catches up, and keeps newer changes', () async {
      final app = await AppState.load();
      final r = repeat(RepeatEvery.week, addDays(today, -14), addDays(today, -7));
      final mine = expense('rent@${today.toIso8601String().substring(0, 10)}', amount: 77, cat: 'bills', at: today);
      await app.import([], [mine], repeats: [r]);
      expect(app.expenses.single.amount, 77); // the one in the backup is not overwritten
      expect(app.repeats.single.last, today);
      await app.import([], [], repeats: [repeat(RepeatEvery.week, r.start, r.last, amount: 1, edited: DateTime(2020))]);
      expect(app.repeats.single.amount, 500);
      await app.import([], [], repeats: [repeat(RepeatEvery.week, r.start, r.last, amount: 600, edited: DateTime(2100))]);
      expect((app.repeats.single.amount, app.repeats.single.last, app.expenses.length), (600, today, 1));
    });
  });

  test('udhaar: balances per person, settled people, and totals kept apart', () async {
    final app = await AppState.load();
    Future<void> add(String id, String who, int amount, bool gave, [int d = 1]) => app.saveDebt(
      Debt(id: id, person: who, amount: amount, gave: gave, date: DateTime(2026, 1, d), createdAt: day, updatedAt: day),
    );
    await add('1', 'Ali', 500, true);
    await add('2', ' ali ', 200, false, 2);
    await add('3', 'Sara', 900, false);
    await add('4', 'Bilal', 100, true);
    await add('5', 'Bilal', 100, false);
    final app2 = await AppState.load(); // survives a restart
    expect([for (final p in personBalances(app2.debts)) (personKey(p.name), p.balance, p.entries.length)], [
      ('sara', -900, 1),
      ('ali', 300, 2),
      ('bilal', 0, 2),
    ]);
    expect(debtTotals(app2.debts), (owedToMe: 300, iOwe: 900));
    expect(app2.expenses, isEmpty); // never counted as spending
    await app2.deleteDebts([app2.debts.firstWhere((d) => d.id == '2')]);
    expect(debtTotals(app2.debts).owedToMe, 500);
  });

  test('udhaar: a person is deleted whole, and undo brings everything back', () async {
    final app = await AppState.load(), day = DateTime(2026);
    Debt debt(String id, String who) => Debt(id: id, person: who, amount: 5, gave: true, date: day, createdAt: day, updatedAt: day);
    await app.saveDebts([debt('1', 'Ali'), debt('2', 'ali '), debt('3', 'Sara')]);
    final ali = personBalances(app.debts).firstWhere((p) => personKey(p.name) == 'ali').entries;
    await app.deleteDebts(ali);
    expect([for (final d in app.debts) d.id], ['3']);
    // Remembered, so Drive sync can't bring them back from another phone.
    expect((await app.snapshot()).deleted.keys, containsAll(['debts:1', 'debts:2']));
    await app.saveDebts(ali);
    expect({for (final d in app.debts) d.id}, {'1', '2', '3'});
    final s = await app.snapshot();
    expect(merge(s, s).debts.length, 3);
  });

  test('udhaar entries are restored from a backup unless the one here is newer', () async {
    final app = await AppState.load();
    Debt debt(String id, int amount, DateTime edited) =>
        Debt(id: id, person: 'Ali', amount: amount, gave: true, date: day, createdAt: day, updatedAt: edited);
    await app.saveDebt(debt('a', 1, DateTime(2026, 5)));
    await app.saveDebt(debt('b', 2, DateTime(2026, 5)));
    await app.import([], [], debts: [debt('a', 10, DateTime(2026, 4)), debt('b', 20, DateTime(2026, 6)), debt('c', 30, DateTime(2026, 4))]);
    expect({for (final d in app.debts) d.id: d.amount}, {'a': 1, 'b': 20, 'c': 30});
  });

  test('widgets show the month by category and the budget left, and nothing with app lock on', () async {
    final app = await AppState.load();
    final at = DateTime(2026, 12, 30, 9);
    for (final (i, c) in ['food', 'bills', 'travel', 'health', 'other'].indexed) {
      await app.saveExpense(expense(c, amount: 10000 * (5 - i), at: at, cat: c));
    }
    await app.setBudget(Budget.totalId, 200000);
    Map on(int i) => (app.widgetData(DateTime(2026, 12, 30, 20))['days'] as List)[i] as Map;
    expect([for (final c in on(0)['categories']) (c['name'], c['amount'])], [('Food', 'Rs. 500'), ('Bills', 'Rs. 400'), ('Travel', 'Rs. 300'), ('Rest', 'Rs. 300')]);
    expect(on(0)['budget'], {'left': 'Rs. 500', 'over': false, 'near': false, 'limit': 'Rs. 2,000', 'share': 0.75});
    expect((on(2)['monthName'], on(2)['budget']['left']), ('January', 'Rs. 2,000'));
    expect(on(2)['categories'], isEmpty);
    await app.updateSettings(app.settings.copyWith(appLock: true));
    expect(app.widgetData(at).keys, unorderedEquals(['locked', 'look']));
  });

  test('widget data rolls over to the next day, week and month by itself', () async {
    final app = await AppState.load();
    await app.saveExpense(expense('x', amount: 100000, at: DateTime(2026, 12, 30, 9)));
    final days = app.widgetData(DateTime(2026, 12, 30, 20))['days'] as List;
    Map on(String d) => days.firstWhere((x) => x['date'] == d);
    expect(on('2026-12-30')['today'], 'Rs. 1,000');
    expect(on('2026-12-31')['today'], 'Rs. 0');
    expect(on('2026-12-31')['month'], 'Rs. 1,000');
    expect(on('2027-01-01')['month'], 'Rs. 0');
    expect(on('2027-01-05')['weekTotal'], 'Rs. 1,000');
    expect(on('2027-01-06')['weekTotal'], 'Rs. 0');
  });
}

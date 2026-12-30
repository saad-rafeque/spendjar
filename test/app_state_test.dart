import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/data/models.dart';
import 'package:lifesync/domain/analytics.dart';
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
        await db.insert('categories', c.toMap());
      }
      for (var i = 0; i < 50; i++) {
        await db.insert('expenses', expense('e$i', amount: i + 1, at: day.subtract(Duration(days: i))).toMap()..remove('occurred_local'));
      }
    });
    await old.close();

    final app = await AppState.load();
    expect(app.expenses.length, 50);
    expect(app.expenses.first.occurredAt, day);
    expect(totalOf(app.expenses), 50 * 51 ~/ 2);
    final raw = await databaseFactory.openDatabase(p.join(dir.path, 'lifesync.db'));
    expect((await raw.query('expenses', where: 'occurred_local IS NULL')), isEmpty);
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
    expect(await app.saveExpense(expense('a', amount: 700, at: now)), isNull);
    expect((await app.saveExpense(expense('b', amount: 100, at: now)))!.level, BudgetLevel.near);
    expect(await app.saveExpense(expense('c', amount: 100, at: now)), isNull);
    expect(await app.saveExpense(expense('d', amount: 100, at: now)), isNull); // exactly at the limit
    expect((await app.saveExpense(expense('e', amount: 1, at: now)))!.level, BudgetLevel.over);
    expect(await app.saveExpense(expense('f', amount: 5000, at: addMonths(now, -1))), isNull);
    expect(await app.saveExpense(expense('g', amount: 5000, at: now, cat: 'bills')), isNull);
  });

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
    await app2.deleteDebt('2');
    expect(debtTotals(app2.debts).owedToMe, 500);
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

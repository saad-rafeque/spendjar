import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../domain/analytics.dart' show newestDebtFirst, newestFirst;
import 'models.dart';

/// SQLite persistence for expenses and categories. Nothing here knows about
/// months or totals; those are derived in `domain/analytics.dart`.
class Repository {
  Repository(this._db);
  final Database _db;

  static Future<Repository> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'lifesync.db'),
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE categories(
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            icon TEXT NOT NULL,
            color INTEGER NOT NULL,
            position INTEGER NOT NULL DEFAULT 0
          )''');
        await db.execute('''
          CREATE TABLE expenses(
            id TEXT PRIMARY KEY,
            amount INTEGER NOT NULL CHECK (amount > 0),
            title TEXT NOT NULL,
            category_id TEXT NOT NULL REFERENCES categories(id),
            occurred_at INTEGER NOT NULL,
            has_time INTEGER NOT NULL DEFAULT 0,
            notes TEXT,
            payment_method TEXT,
            recurring INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )''');
        await db.execute('CREATE INDEX idx_expenses_occurred ON expenses(occurred_at)');
        final batch = db.batch();
        for (final c in defaultCategories) {
          batch.insert('categories', c.toMap());
        }
        await batch.commit(noResult: true);
        await _upgrade(db, 1);
      },
      onUpgrade: (db, from, _) => _upgrade(db, from),
    );
    return Repository(db);
  }

  static const _version = 5;

  /// Schema changes since version 1. New databases run them too, so there is
  /// one path to the current schema. Existing rows are never dropped.
  static Future<void> _upgrade(Database db, int from) async {
    if (from < 2) {
      await db.execute('ALTER TABLE expenses ADD COLUMN occurred_local TEXT');
      final batch = db.batch();
      for (final row in await db.query('expenses', columns: ['id', 'occurred_at'])) {
        final at = DateTime.fromMillisecondsSinceEpoch(row['occurred_at'] as int);
        batch.update('expenses', {'occurred_local': at.toIso8601String()}, where: 'id = ?', whereArgs: [row['id']]);
      }
      await batch.commit(noResult: true);
    }
    if (from < 3) {
      await db.execute('''
        CREATE TABLE budgets(
          category_id TEXT PRIMARY KEY REFERENCES categories(id) ON DELETE CASCADE,
          amount INTEGER NOT NULL CHECK (amount > 0),
          updated_at INTEGER NOT NULL
        )''');
    }
    if (from < 4) {
      await db.execute('''
        CREATE TABLE debts(
          id TEXT PRIMARY KEY,
          person TEXT NOT NULL,
          amount INTEGER NOT NULL CHECK (amount > 0),
          gave INTEGER NOT NULL,
          date TEXT NOT NULL,
          notes TEXT,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        )''');
    }
    if (from < 5) {
      // Not a row in `budgets`: that table only takes real categories.
      await db.execute('''
        CREATE TABLE total_budget(
          id INTEGER PRIMARY KEY CHECK (id = 1),
          amount INTEGER NOT NULL CHECK (amount > 0),
          updated_at INTEGER NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE repeats(
          id TEXT PRIMARY KEY,
          amount INTEGER NOT NULL CHECK (amount > 0),
          title TEXT NOT NULL,
          category_id TEXT NOT NULL REFERENCES categories(id),
          every TEXT NOT NULL,
          start TEXT NOT NULL,
          last TEXT NOT NULL,
          payment_method TEXT,
          notes TEXT,
          updated_at INTEGER NOT NULL
        )''');
    }
  }

  /// Newest first.
  Future<List<Expense>> expenses() async =>
      (await _db.query('expenses')).map(Expense.fromMap).toList()..sort(newestFirst);

  Future<List<Category>> categories() async =>
      (await _db.query('categories', orderBy: 'position, name')).map(Category.fromMap).toList();

  Future<void> saveExpense(Expense e) =>
      _db.insert('expenses', e.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteExpense(String id) =>
      _db.delete('expenses', where: 'id = ?', whereArgs: [id]);

  Future<void> saveCategory(Category c) => _db.transaction((tx) => _putCategory(tx, c));

  /// Update or insert. Not "INSERT OR REPLACE": that deletes the old row first,
  /// which would take the category's budget with it.
  static Future<void> _putCategory(DatabaseExecutor tx, Category c) async {
    final n = await tx.update('categories', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    if (n == 0) await tx.insert('categories', c.toMap());
  }

  Future<List<Budget>> budgets() async => (await _db.query('budgets')).map(Budget.fromMap).toList();

  Future<void> saveBudget(Budget b) =>
      _db.insert('budgets', b.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteBudget(String categoryId) =>
      _db.delete('budgets', where: 'category_id = ?', whereArgs: [categoryId]);

  /// The limit for the whole month, or null.
  Future<Budget?> totalBudget() async {
    final row = (await _db.query('total_budget')).firstOrNull;
    return row == null ? null : Budget.fromMap({...row, 'category_id': Budget.totalId});
  }

  static Future<void> _putTotalBudget(DatabaseExecutor tx, Budget b) =>
      tx.insert('total_budget', {...b.toMap()..remove('category_id'), 'id': 1}, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Null removes the limit.
  Future<void> saveTotalBudget(Budget? b) => b == null ? _db.delete('total_budget') : _putTotalBudget(_db, b);

  /// Moves the category's expenses to "Other" before deleting, so no record is lost.
  Future<void> deleteCategory(String id) => _db.transaction((tx) async {
        await tx.update('expenses', {'category_id': Category.otherId},
            where: 'category_id = ?', whereArgs: [id]);
        await tx.update('repeats', {'category_id': Category.otherId}, where: 'category_id = ?', whereArgs: [id]);
        await tx.delete('categories', where: 'id = ?', whereArgs: [id]);
      });

  Future<List<Repeat>> repeats() async => (await _db.query('repeats')).map(Repeat.fromMap).toList();

  Future<void> saveRepeat(Repeat r) =>
      _db.insert('repeats', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteRepeat(String id) => _db.delete('repeats', where: 'id = ?', whereArgs: [id]);

  /// Adds the expenses that fell due and notes how far each repeat has come,
  /// both or neither. An expense that is already there is left as it is.
  Future<void> addDue(List<Expense> items, List<Repeat> done) => _db.transaction((tx) async {
        final b = tx.batch();
        for (final e in items) {
          b.insert('expenses', e.toMap(), conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        for (final r in done) {
          b.update('repeats', {'last': r.last.toIso8601String()}, where: 'id = ?', whereArgs: [r.id]);
        }
        await b.commit(noResult: true);
      });

  Future<List<Debt>> debts() async =>
      (await _db.query('debts')).map(Debt.fromMap).toList()..sort(newestDebtFirst);

  Future<void> saveDebt(Debt d) =>
      _db.insert('debts', d.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteDebt(String id) => _db.delete('debts', where: 'id = ?', whereArgs: [id]);

  /// Inserts or replaces by id, so re-importing the same backup is harmless.
  /// The caller decides which rows win.
  Future<void> import(List<Category> cats, List<Expense> items, {
    List<Budget> budgets = const [],
    Budget? totalBudget,
    List<Debt> debts = const [],
    List<Repeat> repeats = const [],
  }) => _db.transaction((tx) async {
        for (final c in cats) {
          await _putCategory(tx, c);
        }
        if (totalBudget != null) await _putTotalBudget(tx, totalBudget);
        final b = tx.batch();
        for (final x in budgets) {
          b.insert('budgets', x.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final d in debts) {
          b.insert('debts', d.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in repeats) {
          b.insert('repeats', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final e in items) {
          b.insert('expenses', e.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await b.commit(noResult: true);
      });
}

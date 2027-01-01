import 'dart:convert';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../domain/analytics.dart' show newestDebtFirst, newestFirst;
import '../domain/merge.dart';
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
          batch.insert('categories', c.toMap()..remove('updated_at')); // added by _upgrade
        }
        await batch.commit(noResult: true);
        await _upgrade(db, 1);
      },
      onUpgrade: (db, from, _) => _upgrade(db, from),
    );
    return Repository(db);
  }

  static const _version = 6;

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
    if (from < 6) {
      await db.execute('ALTER TABLE categories ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0');
      await db.execute('CREATE TABLE deletions(id TEXT PRIMARY KEY, deleted_at INTEGER NOT NULL)');
      // Changes to the built-in categories made before edits were tracked must
      // win over a fresh phone's untouched ones.
      final have = {for (final r in await db.query('categories')) r['id'] as String: Category.fromMap(r)};
      for (final d in defaultCategories) {
        final mine = have.remove(d.id);
        if (mine == null) {
          await db.insert('deletions', {'id': deletedKey('categories', d.id), 'deleted_at': 0});
        } else if (!mine.sameLook(d)) {
          await db.update('categories', {'updated_at': 1}, where: 'id = ?', whereArgs: [d.id]);
        }
      }
      for (final id in have.keys) {
        await db.update('categories', {'updated_at': 1}, where: 'id = ?', whereArgs: [id]);
      }
    }
  }

  static String _idColumn(String table) => table == 'budgets' ? 'category_id' : 'id';

  /// Saves an edit made on this phone and returns the time it carries. That is
  /// always later than the row's last edit or deletion, even with a wrong
  /// clock or for an undo, so the edit wins when phones sync.
  static Future<int> _save(DatabaseExecutor tx, String table, Map<String, Object?> row) async {
    final column = _idColumn(table), id = row[column]!;
    final old = await tx.query(table, columns: ['updated_at'], where: '$column = ?', whereArgs: [id]);
    final gone = await tx.query('deletions', where: 'id = ?', whereArgs: [deletedKey(table, '$id')]);
    var at = row['updated_at'] as int;
    if (old.isNotEmpty) at = max(at, (old.first['updated_at'] as int) + 1);
    if (gone.isNotEmpty) at = max(at, (gone.first['deleted_at'] as int) + 1);
    await _put(tx, table, {...row, 'updated_at': at});
    return at;
  }

  /// Update or insert. Not "INSERT OR REPLACE": that deletes the old row first,
  /// which would take a category's budget with it.
  static Future<void> _put(DatabaseExecutor tx, String table, Map<String, Object?> row) async {
    final column = _idColumn(table);
    final n = await tx.update(table, row, where: '$column = ?', whereArgs: [row[column]]);
    if (n == 0) await tx.insert(table, row);
  }

  Future<void> _delete(String table, Object id) => _db.transaction((tx) => _deleteIn(tx, table, id));

  static Future<void> _deleteIn(DatabaseExecutor tx, String table, Object id) async {
    final column = _idColumn(table);
    final old = await tx.query(table, columns: ['updated_at'], where: '$column = ?', whereArgs: [id]);
    if (old.isEmpty) return;
    await tx.delete(table, where: '$column = ?', whereArgs: [id]);
    await tx.insert('deletions', {
      'id': deletedKey(table, '$id'),
      'deleted_at': max(DateTime.now().millisecondsSinceEpoch, old.first['updated_at'] as int),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Newest first.
  Future<List<Expense>> expenses() async =>
      (await _db.query('expenses')).map(Expense.fromMap).toList()..sort(newestFirst);

  Future<List<Category>> categories() async =>
      (await _db.query('categories', orderBy: 'position, name')).map(Category.fromMap).toList();

  /// Returns the expense as stored; its edit time may be moved, see [_save].
  Future<Expense> saveExpense(Expense e) async {
    final at = await _db.transaction((tx) => _save(tx, 'expenses', e.toMap()));
    return e.copyWith(updatedAt: DateTime.fromMillisecondsSinceEpoch(at));
  }

  Future<void> deleteExpense(String id) => _delete('expenses', id);

  Future<void> saveCategory(Category c) => _db.transaction((tx) => _save(tx, 'categories', c.toMap()));

  Future<List<Budget>> budgets() async => (await _db.query('budgets')).map(Budget.fromMap).toList();

  Future<void> saveBudget(Budget b) => _db.transaction((tx) => _save(tx, 'budgets', b.toMap()));

  Future<void> deleteBudget(String categoryId) => _delete('budgets', categoryId);

  /// The limit for the whole month, or null.
  Future<Budget?> totalBudget() => _totalBudget(_db);

  static Future<Budget?> _totalBudget(DatabaseExecutor tx) async {
    final row = (await tx.query('total_budget')).firstOrNull;
    return row == null ? null : Budget.fromMap({...row, 'category_id': Budget.totalId});
  }

  static Map<String, Object?> _totalRow(Budget b) => {'id': 1, 'amount': b.amount, 'updated_at': b.updatedAt.millisecondsSinceEpoch};

  /// Null removes the limit.
  Future<void> saveTotalBudget(Budget? b) => b == null ? _delete('total_budget', 1) : _db.transaction((tx) => _save(tx, 'total_budget', _totalRow(b)));

  /// Moves the category's expenses to "Other" before deleting, so no record is lost.
  Future<void> deleteCategory(String id) => _db.transaction((tx) async {
        await tx.update('expenses', {'category_id': Category.otherId},
            where: 'category_id = ?', whereArgs: [id]);
        await tx.update('repeats', {'category_id': Category.otherId}, where: 'category_id = ?', whereArgs: [id]);
        await _deleteIn(tx, 'categories', id);
      });

  Future<List<Repeat>> repeats() async => (await _db.query('repeats')).map(Repeat.fromMap).toList();

  Future<void> saveRepeat(Repeat r) => _db.transaction((tx) => _save(tx, 'repeats', r.toMap()));

  Future<void> deleteRepeat(String id) => _delete('repeats', id);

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

  Future<void> saveDebt(Debt d) => _db.transaction((tx) => _save(tx, 'debts', d.toMap()));

  /// All or nothing, so a person is never left half deleted or half restored.
  Future<void> saveDebts(List<Debt> debts) => _db.transaction((tx) async {
        for (final d in debts) {
          await _save(tx, 'debts', d.toMap());
        }
      });

  Future<void> deleteDebts(List<String> ids) => _db.transaction((tx) async {
        for (final id in ids) {
          await _deleteIn(tx, 'debts', id);
        }
      });

  Future<Snapshot> snapshot() => _db.transaction(_read);

  static Future<Snapshot> _read(DatabaseExecutor tx) async => Snapshot(
        (await tx.query('categories')).map(Category.fromMap).toList(),
        (await tx.query('expenses')).map(Expense.fromMap).toList(),
        budgets: (await tx.query('budgets')).map(Budget.fromMap).toList(),
        totalBudget: await _totalBudget(tx),
        debts: (await tx.query('debts')).map(Debt.fromMap).toList(),
        repeats: (await tx.query('repeats')).map(Repeat.fromMap).toList(),
        deleted: {for (final r in await tx.query('deletions')) r['id'] as String: r['deleted_at'] as int},
      );

  /// Merges another phone's data into this one, all or nothing, and returns
  /// the result. Reading and writing share a transaction, so an edit made
  /// meanwhile is never lost.
  Future<Snapshot> mergeWith(Snapshot other) => _db.transaction((tx) async {
        final mine = await _read(tx);
        final merged = merge(mine, other);
        final b = tx.batch();
        void apply(String table, Iterable<Map<String, Object?>> before, Iterable<Map<String, Object?>> after) {
          final column = _idColumn(table);
          final old = {for (final r in before) r[column]: jsonEncode(r)};
          for (final r in after) {
            final was = old.remove(r[column]);
            if (was == null) {
              b.insert(table, r);
            } else if (was != jsonEncode(r)) {
              b.update(table, r, where: '$column = ?', whereArgs: [r[column]]);
            }
          }
          for (final id in old.keys) {
            b.delete(table, where: '$column = ?', whereArgs: [id]);
          }
        }

        // Categories no longer wanted go last, when nothing points at them.
        final keep = {for (final c in merged.categories) c.id};
        final leaving = mine.categories.where((c) => !keep.contains(c.id));
        apply('categories', mine.categories.where((c) => keep.contains(c.id)).map((c) => c.toMap()), merged.categories.map((c) => c.toMap()));
        apply('expenses', mine.expenses.map((e) => e.toMap()), merged.expenses.map((e) => e.toMap()));
        apply('budgets', mine.budgets.map((x) => x.toMap()), merged.budgets.map((x) => x.toMap()));
        apply('debts', mine.debts.map((d) => d.toMap()), merged.debts.map((d) => d.toMap()));
        apply('total_budget', [?mine.totalBudget].map(_totalRow), [?merged.totalBudget].map(_totalRow));
        apply('repeats', mine.repeats.map((r) => r.toMap()), merged.repeats.map((r) => r.toMap()));
        for (final c in leaving) {
          b.delete('categories', where: 'id = ?', whereArgs: [c.id]);
        }
        merged.deleted.forEach((id, at) {
          if (mine.deleted[id] != at) {
            b.insert('deletions', {'id': id, 'deleted_at': at}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        });
        await b.commit(noResult: true);
        return merged;
      });

  /// Inserts or replaces by id, so re-importing the same backup is harmless.
  /// The caller decides which rows win. Restoring something that was deleted
  /// here counts as a new edit, or the next sync would delete it again.
  Future<void> import(List<Category> cats, List<Expense> items, {
    List<Budget> budgets = const [],
    Budget? totalBudget,
    List<Debt> debts = const [],
    List<Repeat> repeats = const [],
  }) => _db.transaction((tx) async {
        final deleted = {for (final r in await tx.query('deletions')) r['id'] as String: r['deleted_at'] as int};
        Future<void> all(String table, Iterable<Map<String, Object?>> rows) async {
          final column = _idColumn(table);
          final existing = {for (final r in await tx.query(table, columns: [column])) r[column]};
          final b = tx.batch();
          for (final r in rows) {
            final gone = deleted[deletedKey(table, '${r[column]}')] ?? -1;
            final row = {...r, 'updated_at': max(r['updated_at'] as int, gone + 1)};
            if (existing.contains(r[column])) {
              b.update(table, row, where: '$column = ?', whereArgs: [r[column]]);
            } else {
              existing.add(r[column]);
              b.insert(table, row);
            }
          }
          await b.commit(noResult: true);
        }

        await all('categories', cats.map((c) => c.toMap()));
        await all('budgets', budgets.map((x) => x.toMap()));
        await all('total_budget', [?totalBudget].map(_totalRow));
        await all('debts', debts.map((d) => d.toMap()));
        await all('repeats', repeats.map((r) => r.toMap()));
        await all('expenses', items.map((e) => e.toMap()));
      });
}

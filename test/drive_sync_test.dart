import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/data/models.dart';
import 'package:lifesync/domain/merge.dart';
import 'package:lifesync/services/drive_sync.dart';
import 'package:lifesync/state/app_state.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime at(int n) => DateTime.fromMillisecondsSinceEpoch(1700000000000 + n * 1000);
Expense ex(String id, {int amount = 100, String cat = 'food', int edited = 0}) =>
    Expense(id: id, amount: amount, title: id, categoryId: cat, occurredAt: at(0), hasTime: true, createdAt: at(0), updatedAt: at(edited));
Debt debt(String id, {int amount = 100, int edited = 0}) =>
    Debt(id: id, person: 'Ali', amount: amount, gave: true, date: DateTime(2026), createdAt: at(0), updatedAt: at(edited));

DateTime day(int n) => DateTime(2026, 1, 1 + n);
Repeat rep(String id, {int amount = 100, String cat = 'bills', int last = 0, int start = 0, int edited = 0}) => Repeat(
  id: id, amount: amount, title: id, categoryId: cat, every: RepeatEvery.month, start: day(start), last: day(last), updatedAt: at(edited));
Budget total(int amount, {int edited = 0}) => Budget(categoryId: Budget.totalId, amount: amount, updatedAt: at(edited));

/// Enough of Drive's REST API, over real HTTP.
class FakeDrive {
  late HttpServer server;
  final files = <String, ({String name, List<int> data})>{};
  final requests = <String>[];
  var validToken = 'good';
  var next = 1;

  /// Runs once, just before the next request whose log line contains the key.
  final before = <String, Future<void> Function()>{};
  (int, String)? fail;

  Future<void> start() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen(_serve);
  }

  Uri get base => Uri.parse('http://127.0.0.1:${server.port}');

  Map<String, Object?> _meta(String id) => {'id': id, 'md5Checksum': '${md5.convert(files[id]!.data)}'};

  Future<void> _serve(HttpRequest r) async {
    final body = await r.fold(<int>[], (a, b) => a..addAll(b));
    final line = '${r.method} ${r.uri.path}';
    requests.add(line);
    final key = before.keys.where(line.contains).firstOrNull;
    if (key != null) await before.remove(key)!();
    final path = r.uri.pathSegments;
    Object reply = '';
    if (r.headers.value('authorization') != 'Bearer $validToken') {
      r.response.statusCode = 401;
    } else if (fail case (final code, final text)) {
      r.response.statusCode = code;
      reply = text;
    } else if (path.last == 'about') {
      reply = {'user': {'emailAddress': 'me@example.com'}};
    } else if (r.method == 'GET' && path.last == 'files') {
      expect(r.uri.queryParameters['spaces'], 'appDataFolder');
      reply = {'files': [for (final e in files.entries) if (e.value.name == DriveApi.fileName) _meta(e.key)]};
    } else if (r.method == 'POST') {
      // multipart/related: a JSON part, then the raw bytes.
      final text = latin1.decode(body);
      final parts = text.split('--${r.headers.contentType!.parameters['boundary']}');
      final meta = jsonDecode(parts[1].split('\r\n\r\n')[1]) as Map;
      expect(meta['parents'], ['appDataFolder']);
      final raw = parts[2].substring(parts[2].indexOf('\r\n\r\n') + 4);
      final id = 'f${next++}';
      files[id] = (name: meta['name'] as String, data: latin1.encode(raw.substring(0, raw.length - 2)));
      reply = _meta(id);
    } else if (r.method == 'PATCH' && path.first == 'upload') {
      files[path.last] = (name: files[path.last]!.name, data: body);
      reply = _meta(path.last);
    } else if (r.method == 'PATCH') {
      files[path.last] = (name: jsonDecode(utf8.decode(body))['name'] as String, data: files[path.last]!.data);
      reply = _meta(path.last);
    } else if (r.method == 'DELETE') {
      files.remove(path.last);
    } else {
      r.response.add(files[path.last]!.data);
    }
    if (reply != '') r.response.write(reply is String ? reply : jsonEncode(reply));
    await r.response.close();
  }

  Map<String, Object?> get content => jsonDecode(utf8.decode(gzip.decode(files.values.single.data))) as Map<String, Object?>;
  List<String> get expenseIds => [for (final e in content['expenses'] as List) (e as Map)['id'] as String];
}

class FakeAuth implements DriveAuth {
  FakeAuth(this.tokens);

  /// Handed out in turn; the last one stays. Null: signing in is needed.
  final List<String?> tokens;
  final forgotten = <String>[];

  @override
  Future<String?> token({String? account, bool prompt = false}) async => tokens.length > 1 ? tokens.removeAt(0) : tokens.single;
  @override
  Future<void> forget(String token) async => forgotten.add(token);
  @override
  Future<void> signOut() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('merge', () {
    final rnd = Random(7);
    final names = ['Food', 'food ', 'Gym', 'Pets', 'Rent', 'Other'];
    Snapshot random() {
      final cats = [
        for (final c in defaultCategories)
          if (c.id == Category.otherId || rnd.nextInt(4) > 0) rnd.nextInt(4) == 0 ? c.copyWith(name: names[rnd.nextInt(6)], editedMs: at(rnd.nextInt(4)).millisecondsSinceEpoch) : c,
        for (final id in ['c1', 'c2', 'c3'])
          if (rnd.nextBool()) Category(id: id, name: names[rnd.nextInt(6)], icon: 'food', color: rnd.nextInt(3), editedMs: at(rnd.nextInt(4)).millisecondsSinceEpoch),
      ];
      String cat() => cats[rnd.nextInt(cats.length)].id;
      return Snapshot(
        cats,
        [for (var i = 0; i < 6; i++) if (rnd.nextInt(3) > 0) ex('e$i', amount: 1 + rnd.nextInt(3), cat: cat(), edited: rnd.nextInt(4))],
        budgets: {for (var i = 0; i < 3; i++) cat(): 0}.keys.map((c) => Budget(categoryId: c, amount: 1 + rnd.nextInt(3), updatedAt: at(rnd.nextInt(4)))).toList(),
        debts: [for (var i = 0; i < 4; i++) if (rnd.nextBool()) debt('d$i', amount: 1 + rnd.nextInt(3), edited: rnd.nextInt(4))],
        totalBudget: rnd.nextBool() ? total(1 + rnd.nextInt(3), edited: rnd.nextInt(4)) : null,
        repeats: [for (var i = 0; i < 3; i++) if (rnd.nextBool()) rep('r$i', amount: 1 + rnd.nextInt(2), cat: cat(), last: rnd.nextInt(3), start: rnd.nextInt(2), edited: rnd.nextInt(3))],
        deleted: {
          for (final k in ['total_budget:1', 'repeats:r0', 'expenses:e0', 'expenses:e1', 'debts:d0', 'categories:food', 'categories:c1', 'categories:other', 'budgets:food'])
            if (rnd.nextInt(3) == 0) k: at(rnd.nextInt(4)).millisecondsSinceEpoch,
        },
      );
    }

    String text(Snapshot s) => canonicalJson(s, 'PKR');

    test('5,000 random pairs: same result either way round, stable, and consistent', () {
      for (var i = 0; i < 5000; i++) {
        final a = random(), b = random();
        final m = merge(a, b);
        expect(text(merge(b, a)), text(m), reason: 'case $i');
        expect(text(merge(m, m)), text(m));
        // Both phones settle on one state after syncing through Drive.
        final phoneA = merge(a, m), phoneB = merge(b, m);
        final settled = merge(phoneA, phoneB);
        expect(text(merge(phoneA, settled)), text(settled));
        expect(text(merge(phoneB, settled)), text(settled));

        final cats = {for (final c in m.categories) c.id};
        expect(cats, contains(Category.otherId));
        expect({for (final c in m.categories) c.name.trim().toLowerCase()}.length, m.categories.length);
        expect(m.expenses.every((e) => cats.contains(e.categoryId)), isTrue);
        expect(m.budgets.every((x) => cats.contains(x.categoryId)), isTrue);
        // Nothing disappears unless it was deleted.
        for (final e in [...a.expenses, ...b.expenses]) {
          if (m.expenses.every((x) => x.id != e.id)) expect(m.deleted[deletedKey('expenses', e.id)], isNotNull);
        }
        expect(m.repeats.every((r) => cats.contains(r.categoryId)), isTrue);
        for (final r in [...a.repeats, ...b.repeats]) {
          final kept = m.repeats.where((x) => x.id == r.id).firstOrNull;
          if (kept == null) {
            expect(m.deleted[deletedKey('repeats', r.id)], isNotNull);
          } else if (kept.start == r.start) {
            expect(kept.last.isBefore(r.last), isFalse, reason: 'would add the same days again');
          }
        }
        if (m.totalBudget == null && (a.totalBudget ?? b.totalBudget) != null) expect(m.deleted[deletedKey('total_budget', '1')], isNotNull);
        for (final d in [...a.debts, ...b.debts]) {
          if (m.debts.every((x) => x.id != d.id)) expect(m.deleted[deletedKey('debts', d.id)], isNotNull);
        }
      }
    });

    test('the later edit wins; an edit after a deletion survives it', () {
      final a = Snapshot(defaultCategories, [ex('x', amount: 1, edited: 1), ex('y', edited: 5), ex('z')]);
      final b = Snapshot(defaultCategories, [ex('x', amount: 2, edited: 2)], deleted: {
        'expenses:y': at(3).millisecondsSinceEpoch,
        'expenses:z': at(3).millisecondsSinceEpoch,
      });
      expect({for (final e in merge(a, b).expenses) e.id: e.amount}, {'x': 2, 'y': 100});
    });
  });

  test('a repeat keeps the later edit and the furthest day, unless its schedule changed', () {
    Repeat both(Repeat x, Repeat y) => merge(Snapshot(defaultCategories, const [], repeats: [x]), Snapshot(defaultCategories, const [], repeats: [y])).repeats.single;
    var r = both(rep('r', amount: 5, last: 1, edited: 9), rep('r', amount: 4, last: 8));
    expect((r.amount, r.last), (5, day(8)));
    r = both(rep('r', start: 3, last: 1, edited: 9), rep('r', last: 8));
    expect(r.last, day(1));
  });

  group('two phones', () {
    late FakeDrive drive;
    setUp(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      HttpOverrides.global = null; // the test binding blocks real HTTP
      drive = FakeDrive();
      await drive.start();
      addTearDown(() => drive.server.close(force: true));
    });

    /// A phone with its own database and settings.
    Future<AppState> phone({FakeAuth? auth, bool signIn = true}) async {
      final dir = await Directory.systemTemp.createTemp('lifesync');
      await databaseFactory.setDatabasesPath(dir.path);
      final prefs = SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final app = await AppState.load();
      expect(prefs, isNotNull);
      app.drive = app.driveWith(auth: auth ?? FakeAuth(['good']), api: DriveApi(base: drive.base));
      if (signIn) await app.drive.signIn();
      return app;
    }

    test('a new phone gets everything back, currency included', () async {
      final a = await phone();
      await a.updateSettings(a.settings.copyWith(currencyCode: 'USD'));
      await a.saveCategory(a.category('food').copyWith(name: 'Eating out'));
      await a.saveCategory(const Category(id: 'gym', name: 'Gym', icon: 'health', color: 1));
      await a.saveExpense(ex('one', cat: 'gym'));
      await a.setBudget('gym', 5000);
      await a.saveDebt(debt('d'));
      await a.deleteCategory('travel');
      await a.drive.sync();
      expect(a.drive.problem, isNull);

      final b = await phone(); // the first phone is lost
      expect(b.drive.problem, isNull);
      expect(b.drive.account, 'me@example.com');
      expect(b.settings.currencyCode, 'USD');
      expect(b.expenses.single.categoryId, 'gym');
      expect(b.categoryName('food'), 'Eating out');
      expect(b.categories.any((c) => c.id == 'travel'), isFalse);
      expect(b.budgets.single.amount, 5000);
      expect(b.debts.single.person, 'Ali');
      expect(b.drive.syncedAt, isNotNull);
    });

    test('changes and deletions go both ways; undo brings an item back', () async {
      final a = await phone(), b = await phone();
      await a.saveExpense(ex('a1'));
      await b.saveExpense(ex('b1'));
      for (final p in [a, b, a]) {
        await p.drive.sync();
      }
      Set<String> ids(AppState p) => {for (final e in p.expenses) e.id};
      expect(ids(a), {'a1', 'b1'});
      expect(ids(b), {'a1', 'b1'});

      final gone = b.expenses.firstWhere((e) => e.id == 'a1');
      await b.deleteExpense('a1');
      await b.drive.sync();
      await a.drive.sync();
      expect(ids(a), {'b1'});

      await b.saveExpense(gone); // undo
      await b.drive.sync();
      await a.drive.sync();
      expect(ids(a), {'a1', 'b1'});

      await a.saveExpense(ex('a1', amount: 7)); // older clock than the stored edit
      await a.drive.sync();
      await b.drive.sync();
      expect(b.expenses.firstWhere((e) => e.id == 'a1').amount, 7);
    });

    test('total budget, repeating expenses and app-added expenses travel too', () async {
      final a = await phone(), b = await phone();
      final now = DateTime.now(), lastWeek = DateTime(now.year, now.month, now.day - 7);
      await a.setBudget(Budget.totalId, 9000);
      final rent = Repeat(id: 'rent', amount: 500, title: 'Rent', categoryId: 'bills', every: RepeatEvery.week, start: lastWeek, last: lastWeek, updatedAt: at(0));
      await a.saveRepeat(rent);
      await a.drive.sync();
      await b.drive.sync();
      await pumpEventQueue(); // b adds what fell due
      expect(b.totalBudget!.amount, 9000);
      expect(b.expenses.single.id, startsWith('rent@'));

      // Changed on B. A was offline and adds its own copy later: B's change stays.
      await b.saveExpense(b.expenses.single.copyWith(amount: 700, updatedAt: DateTime.now()));
      await b.drive.sync();
      await a.addDue();
      expect(a.expenses.single.amount, 500);
      await a.drive.sync();
      await b.drive.sync();
      expect((a.expenses.single.amount, b.expenses.single.amount), (700, 700));

      // Deleted on A: neither phone adds it again.
      await a.deleteExpense(a.expenses.single.id);
      await a.setBudget(Budget.totalId, null);
      await a.stopRepeat('rent');
      await a.drive.sync();
      await b.drive.sync();
      await b.addDue();
      for (final p in [a, b]) {
        expect((p.expenses.length, p.repeats.length, p.totalBudget), (0, 0, null));
      }
    });

    test('an app-added expense deleted on one phone is not brought back by the other', () async {
      final a = await phone(), b = await phone();
      final now = DateTime.now(), lastWeek = DateTime(now.year, now.month, now.day - 7);
      for (final p in [a, b]) {
        await p.saveRepeat(Repeat(id: 'rent', amount: 500, title: 'Rent', categoryId: 'bills', every: RepeatEvery.week, start: lastWeek, last: lastWeek, updatedAt: at(0)));
      }
      await a.addDue();
      await a.deleteExpense(a.expenses.single.id);
      await b.addDue(); // later, offline
      for (final p in [a, b, a]) {
        await p.drive.sync();
      }
      await pumpEventQueue();
      expect((a.expenses.length, b.expenses.length), (0, 0));
    });

    test('restoring a backup file brings back what was deleted, for good', () async {
      final a = await phone();
      await a.saveExpense(ex('x'));
      await a.deleteExpense('x');
      await a.drive.sync();
      await a.import([], [ex('x')]);
      await a.drive.sync();
      expect(a.expenses.single.id, 'x');
      expect(drive.expenseIds, ['x']);
    });

    test('nothing is transferred when nothing changed', () async {
      final a = await phone();
      await a.saveExpense(ex('x'));
      await a.drive.sync();
      drive.requests.clear();
      await a.drive.sync();
      expect(drive.requests, ['GET /drive/v3/files']);
    });

    test('a phone that writes in between is merged, not overwritten', () async {
      final a = await phone(), b = await phone();
      await a.saveExpense(ex('a1'));
      await b.saveExpense(ex('b1'));
      // B gets in after A has read the file and before A writes.
      drive.before['GET /drive/v3/files/f1'] = () async {
        drive.before['GET /drive/v3/files'] = b.drive.sync;
      };
      await a.drive.sync();
      expect(a.drive.problem, isNull);
      expect(drive.expenseIds, ['a1', 'b1']);
      expect(a.expenses.length, 2);
    });

    test('two files made at the same moment become one', () async {
      final a = await phone(signIn: false), b = await phone();
      await b.saveExpense(ex('b1'));
      await b.drive.sync();
      final copy = drive.files['f1']!;
      drive.files['f0'] = (name: copy.name, data: gzip.encode(utf8.encode(canonicalJson(Snapshot(defaultCategories, [ex('z')]), 'PKR'))));
      await a.drive.signIn();
      expect(drive.files.length, 1);
      expect(drive.expenseIds, ['b1', 'z']);
    });

    test('a damaged file is set aside, never overwritten', () async {
      final a = await phone();
      await a.saveExpense(ex('x'));
      drive.files['f1'] = (name: DriveApi.fileName, data: [1, 2, 3]);
      await a.drive.sync();
      expect(a.drive.problem, isNull);
      expect(drive.files['f1']!.name, startsWith('damaged-'));
      expect(drive.files['f1']!.data, [1, 2, 3]);
      expect(drive.files.length, 2);
      expect(a.expenses.length, 1);
    });

    test('a file from a newer app is left alone', () async {
      final a = await phone();
      final newer = gzip.encode(utf8.encode('{"app":"SpendJar","version":2,"expenses":[]}'));
      drive.files['f1'] = (name: DriveApi.fileName, data: newer);
      await a.drive.sync();
      expect(a.drive.problem!.message, contains('Update the app'));
      expect(drive.files['f1']!.data, newer);
    });

    test('currencies are never mixed; changing yours reaches the other phone', () async {
      final a = await phone();
      await a.saveExpense(ex('a1'));
      await a.drive.sync();
      final b = await phone(signIn: false);
      await b.updateSettings(b.settings.copyWith(currencyCode: 'USD'));
      await b.saveExpense(ex('b1'));
      await b.drive.signIn();
      expect(b.drive.problem!.message, contains('PKR'));
      expect(b.expenses.length, 1);
      expect(drive.expenseIds, ['a1']);

      await b.updateSettings(b.settings.copyWith(currencyCode: 'PKR'));
      await b.drive.sync();
      expect(b.drive.problem, isNull);
      await b.updateSettings(b.settings.copyWith(currencyCode: 'EUR'));
      await b.drive.sync();
      await a.drive.sync();
      expect((a.settings.currencyCode, a.expenses.length), ('EUR', 2));
    });

    test('an expired token is renewed once; a refused one asks to sign in', () async {
      final auth = FakeAuth(['good', 'old', 'good']);
      final a = await phone(auth: auth); // sign-in, then a stale token on the first sync
      expect(a.drive.problem, isNull);
      expect(auth.forgotten, ['old']);
      auth.tokens
        ..clear()
        ..add(null);
      await a.drive.sync();
      expect(a.drive.problem!.signIn, isTrue);
      expect(a.drive.account, isNotNull); // still on; a new sign-in resumes it
    });

    test('offline and full storage are reported and lose nothing', () async {
      final a = await phone();
      await a.saveExpense(ex('x'));
      drive.fail = (403, '{"error":{"errors":[{"reason":"storageQuotaExceeded"}]}}');
      await a.drive.sync();
      expect(a.drive.problem!.message, contains('full'));
      drive.fail = (503, '');
      await a.drive.sync();
      expect(a.drive.problem!.message, contains('try again'));
      drive.fail = null;
      await a.drive.sync();
      expect(a.drive.problem, isNull);
      expect(drive.expenseIds, ['x']);
    });

    test('signing out stops syncing and keeps the data on both sides', () async {
      final a = await phone();
      await a.saveExpense(ex('x'));
      await a.drive.sync();
      await a.drive.signOut();
      drive.requests.clear();
      await a.drive.sync();
      expect(drive.requests, isEmpty);
      expect(a.expenses.length, 1);
      expect(drive.expenseIds, ['x']);
    });
  });
}

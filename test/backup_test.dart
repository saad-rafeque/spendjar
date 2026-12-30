import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/data/models.dart';
import 'package:lifesync/services/data_transfer.dart';

Expense expense(String title, {String? notes, int amount = 1000}) {
  final at = DateTime(2026, 1, 31, 23, 30);
  return Expense(id: title, amount: amount, title: title, categoryId: 'food', occurredAt: at, hasTime: true, notes: notes, createdAt: at, updatedAt: at);
}

void main() {
  final usd = currencyFor('USD');

  test('backup round-trips, including currency', () {
    final b = parseBackup(backupJson([expense('Tea', notes: 'چائے')], defaultCategories, usd));
    expect(b.currency!.code, 'USD');
    expect(b.categories.length, defaultCategories.length);
    expect(b.expenses.single.toMap(), expense('Tea', notes: 'چائے').toMap());
    expect(b.skipped, 0);
  });

  test('the calendar day survives a change of time zone', () {
    final m = expense('Late dinner').toMap();
    m['occurred_at'] = (m['occurred_at'] as int) - const Duration(hours: 10).inMilliseconds; // another zone's reading
    expect(Expense.fromMap(m).occurredAt, DateTime(2026, 1, 31, 23, 30));
    m.remove('occurred_local'); // backup from version 1.1.0
    expect(Expense.fromMap(m).occurredAt, DateTime(2026, 1, 31, 13, 30));
  });

  test('damaged files give one readable message', () {
    for (final bad in ['', '{', '[]', '{"app":"Other","expenses":[]}', '{"app":"LifeSync"}']) {
      expect(() => parseBackup(bad), throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('not a LifeSync backup'))), reason: bad);
    }
  });

  test('damaged entries are skipped and counted', () {
    final j = jsonDecode(backupJson([expense('a'), expense('b'), expense('c')], defaultCategories, usd));
    j['expenses'][0]['amount'] = -5;
    j['expenses'][1].remove('title');
    final b = parseBackup('\uFEFF${jsonEncode(j)}');
    expect(b.expenses.single.title, 'c');
    expect(b.skipped, 2);
  });

  test('CSV is Excel-safe', () {
    final csv = expensesCsv([expense('=1+1', notes: 'a\r\nb "q"')], defaultCategories, usd);
    expect(csv.startsWith('\uFEFFDate,'), isTrue);
    expect(csv, contains(",'=1+1,"));
    expect(csv, contains('"a\r\nb ""q"""'));
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/core/brand.dart';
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

  test('backups made by LifeSync restore too', () {
    final j = jsonDecode(backupJson([expense('Tea')], defaultCategories, usd));
    expect(j['app'], appName);
    expect(parseBackup(jsonEncode({...j as Map, 'app': 'LifeSync'})).expenses.single.title, 'Tea');
  });

  test('budgets and udhaar round-trip; damaged ones are skipped; old backups have none', () {
    final at = DateTime(2026, 1, 2);
    final debt = Debt(id: 'd', person: 'Ali', amount: 5, gave: false, date: at, notes: 'x', createdAt: at, updatedAt: at);
    final budget = Budget(categoryId: 'food', amount: 9, updatedAt: at);
    final j = jsonDecode(backupJson([], defaultCategories, usd, budgets: [budget], debts: [debt]));
    (j['debts'] as List).addAll([{...debt.toMap(), 'person': ' '}, {...debt.toMap(), 'amount': 0}, 'junk']);
    var b = parseBackup(jsonEncode(j));
    expect(b.budgets.single.toMap(), budget.toMap());
    expect(b.debts.single.toMap(), debt.toMap());
    j..remove('debts')..remove('budgets');
    b = parseBackup(jsonEncode(j));
    expect([b.budgets, b.debts, b.skipped], [[], [], 0]);
  });

  test('the total budget round-trips on its own; a damaged one is skipped', () {
    final total = Budget(categoryId: Budget.totalId, amount: 9, updatedAt: DateTime(2026, 1, 2));
    final j = jsonDecode(backupJson([], defaultCategories, usd, totalBudget: total));
    expect(j['budgets'], isEmpty); // version 1.0.0 reads this list
    expect(parseBackup(jsonEncode(j)).totalBudget!.toMap(), total.toMap());
    j['total_budget']['amount'] = -1;
    final b = parseBackup(jsonEncode(j));
    expect((b.totalBudget, b.skipped), (null, 1));
  });

  test('repeating expenses round-trip; damaged ones are skipped', () {
    final at = DateTime(2026, 1, 31);
    final r = Repeat(id: 'r', amount: 5, title: 'Rent', categoryId: 'bills', every: RepeatEvery.month, start: at, last: at, updatedAt: at, paymentMethod: PaymentMethod.cash, notes: 'x');
    final j = jsonDecode(backupJson([], defaultCategories, usd, repeats: [r]));
    (j['repeats'] as List).addAll([{...r.toMap(), 'every': 'blue moon'}, {...r.toMap(), 'amount': 0}]);
    final b = parseBackup(jsonEncode(j));
    expect(b.repeats.single.toMap(), r.toMap());
    expect(b.skipped, 2);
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
      expect(() => parseBackup(bad), throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('LifeSync backup'))), reason: bad);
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

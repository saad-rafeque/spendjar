import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/data/models.dart';
import 'package:lifesync/domain/analytics.dart';
import 'package:lifesync/domain/udhaar_message.dart';

Debt debt(int day, int amount, bool gave, [String? notes]) {
  final d = DateTime(2026, 12, day);
  return Debt(id: '$day', person: 'Ali Khan', amount: amount * 100, gave: gave, date: d, notes: notes, createdAt: d, updatedAt: d);
}

/// [entries] oldest first, as they happened.
PersonBalance person(List<Debt> entries) => personBalances(entries.reversed.toList()).single;

void main() {
  const account = PayAccount(name: 'Saad', bank: 'Meezan Bank', number: 'PK00 1234');

  test('what is open always adds up to the balance', () {
    for (final entries in [
      [debt(1, 500, true), debt(2, 200, false)],
      [debt(1, 500, true), debt(2, 500, false), debt(3, 100, true)],
      [debt(1, 500, true), debt(2, 800, false)], // paid back too much
      [debt(1, 100, true), debt(2, 200, true), debt(3, 250, false), debt(4, 50, false)],
      [debt(1, 100, false), debt(2, 200, false), debt(3, 150, true), debt(4, 900, true), debt(5, 10, false)],
    ]) {
      final p = person(entries);
      final open = openDebts(p.entries);
      expect(open.fold(0, (s, o) => s + (o.debt.gave ? o.left : -o.left)), p.balance);
      expect(open.map((o) => o.debt.gave).toSet().length, lessThan(2));
    }
  });

  test('when I owe, it asks for the account number and never shares mine', () {
    final p = person([debt(12, 5000, false, 'Hotel  booking ')]);
    for (final style in MessageStyle.values) {
      final m = udhaarMessage(p, style, account: account, myName: account.name);
      expect(m, contains('Rs. 5,000'));
      expect(m, contains('from 12 Dec 2026 (Hotel booking)'));
      expect(m, contains('account'));
      expect(m, isNot(contains(account.number)));
    }
    expect(udhaarMessage(p, MessageStyle.short), 'Hi Ali Khan, I have to send you Rs. 5,000 from 12 Dec 2026 (Hotel booking). Please tell me your account number.');
  });

  test('when they owe me, my account goes in only if wanted', () {
    final p = person([debt(12, 5000, true, 'Hotel'), debt(20, 1500, false)]);
    for (final style in MessageStyle.values) {
      expect(udhaarMessage(p, style, account: account), contains('Account title: Saad\nBank: Meezan Bank\nAccount number: PK00 1234'));
      expect(udhaarMessage(p, style), isNot(contains('Account')));
      expect(udhaarMessage(p, style), contains('the remaining Rs. 3,500 from 12 Dec 2026 (Hotel)'));
    }
    expect(udhaarMessage(p, MessageStyle.short, account: const PayAccount(number: '0300')), endsWith('\n\nAccount number: 0300'));
  });

  test('several entries become a list', () {
    final p = person([debt(1, 100, true, 'Lunch'), debt(2, 200, true), debt(3, 40, false)]);
    final m = udhaarMessage(p, MessageStyle.formal, myName: 'Saad');
    expect(m, contains('Rs. 260 is outstanding.\n\n• Rs. 60 left, 1 Dec 2026 (Lunch)\n• Rs. 200, 2 Dec 2026\n\nKindly'));
    expect(m, endsWith('Regards,\nSaad'));
    final many = person([for (var d = 1; d <= 9; d++) debt(d, 10, true)]);
    expect(udhaarMessage(many, MessageStyle.short), endsWith('• and 3 more'));
  });
}

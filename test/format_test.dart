import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/core/format.dart';
import 'package:lifesync/domain/analytics.dart';
import 'package:lifesync/ui/charts.dart';

void main() {
  test('parseAmount reads both decimal styles and grouping', () {
    const cases = {
      '1250': 125000, '12.5': 1250, '1,250': 125000, '1,250.50': 125050, '1,25,000': 12500000, '1,234,567.89': 123456789, //
      '12,50': 1250, '12,5': 1250, '0,99': 99, ',50': 50, '1.250,50': 125050, '1250,': 125000, '1250.': 125000, ' 7 ': 700,
    };
    cases.forEach((text, want) => expect(Formatter.parseAmount(text), want, reason: text));
    for (final bad in ['', '.', ',', '0', '0.00', '0.001', '1.2.3', 'abc']) {
      expect(Formatter.parseAmount(bad), isNull, reason: bad);
    }
    expect(Formatter.parseAmount('9' * 400), greaterThan(Formatter.maxAmount));
    expect(Formatter.parseAmount('999999999999.99'), Formatter.maxAmount);
  });

  test('inputAmount round-trips through parseAmount', () {
    for (final minor in [1, 99, 100, 101, 125050, Formatter.maxAmount]) {
      expect(Formatter.parseAmount(Formatter.inputAmount(minor)), minor);
    }
  });

  test('long dates show the year only when it is not the current one', () {
    final now = DateTime(2026, 12, 30);
    expect(fmt.dayLong(DateTime(2026, 3, 5), now: now), 'Thursday, 5 March');
    expect(fmt.dayLong(DateTime(2024, 3, 5), now: now), 'Tuesday, 5 March 2024');
    expect(fmt.period(Period(DateTime(2026, 3, 5), DateTime(2026, 3, 6))), '5 Mar 2026');
  });

  test('niceMax covers every value', () {
    for (final v in [0.01, 1.0, 999.99, 1000.0, 30000000000000.01, 1e12 / 3]) {
      expect(niceMax(v), greaterThanOrEqualTo(v));
    }
  });
}

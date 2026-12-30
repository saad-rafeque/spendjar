import 'package:intl/intl.dart';

import '../data/models.dart';
import '../domain/analytics.dart';

/// App-wide formatter. The currency is set by [AppState] whenever settings change.
final fmt = Formatter();

class Formatter {
  Currency currency = currencies.first;

  static final _whole = NumberFormat('#,##0', 'en_US');
  static final _fraction = NumberFormat('#,##0.00', 'en_US');
  static final _compact = NumberFormat.compact(locale: 'en_US');

  String get _prefix => currency.symbol.length > 1 ? '${currency.symbol} ' : currency.symbol;

  /// "Rs. 42,850", decimals only when the amount has a fractional part.
  String money(num minor, {bool negative = false}) {
    final v = minor / 100;
    final body = (minor % 100 == 0 ? _whole : _fraction).format(v.abs());
    return '${negative ? '−' : ''}$_prefix$body';
  }

  /// "Rs. 1.2K" for tight spaces such as chart axes and calendar cells.
  String compact(num minor) => '$_prefix${_compact.format(minor / 100)}';

  /// Bare compact number without currency, e.g. "1.2K".
  String compactBare(num minor) => _compact.format(minor / 100);

  /// Largest amount accepted for one expense, in minor units (999,999,999,999.99).
  /// Keeps lifetime totals far inside a 64-bit integer.
  static const maxAmount = 99999999999999;

  /// Parses user input into minor units: "1,250.50", "1.250,50", "1,25,000",
  /// and "12,50" (many keyboards only offer a comma as the decimal key).
  /// Null when it isn't a number, or rounds to zero.
  static int? parseAmount(String text) {
    var s = text.trim();
    final comma = s.lastIndexOf(','), dot = s.lastIndexOf('.');
    // A comma is the decimal mark when it comes after the last dot, or when
    // it is the only separator and isn't followed by a full group of three.
    final decimalComma = comma >= 0 && (dot >= 0 ? comma > dot : s.indexOf(',') == comma && s.length - comma - 1 != 3);
    if (s.endsWith(',') || s.endsWith('.')) s = s.substring(0, s.length - 1);
    s = decimalComma ? s.replaceAll('.', '').replaceAll(',', '.') : s.replaceAll(',', '');
    final v = double.tryParse(s);
    if (v == null) return null;
    // Doubles beyond this (even infinity) can't be rounded to an int; the caller reports the limit.
    if (v * 100 > maxAmount) return maxAmount + 1;
    final minor = (v * 100).round();
    return minor <= 0 ? null : minor;
  }

  static String inputAmount(int minor) =>
      minor % 100 == 0 ? '${minor ~/ 100}' : (minor / 100).toStringAsFixed(2);

  String pct(double? p) => p == null ? '–' : '${p > 0 ? '+' : p < 0 ? '−' : ''}${p.abs().toStringAsFixed(p.abs() < 10 ? 1 : 0)}%';

  String month(DateTime m) => DateFormat('MMMM y').format(m);
  String monthShort(DateTime m) => DateFormat('MMM').format(m);
  String monthName(DateTime m) => DateFormat('MMMM').format(m);
  String time(DateTime t) => DateFormat('h:mm a').format(t);
  String dayShort(DateTime d) => DateFormat('EEE d').format(d);
  String weekday(DateTime d) => DateFormat('EEEE').format(d);

  /// "Monday, 5 March", with the year when it isn't the current one.
  String dayLong(DateTime d, {DateTime? now}) =>
      DateFormat(d.year == (now ?? DateTime.now()).year ? 'EEEE, d MMMM' : 'EEEE, d MMMM y').format(d);
  String date(DateTime d) => DateFormat('d MMM y').format(d);

  /// "Today", "Yesterday", or "Mon, 29 September".
  String relativeDay(DateTime d, {DateTime? now}) {
    final diff = daysBetween(d, now ?? DateTime.now());
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat(d.year == (now ?? DateTime.now()).year ? 'EEE, d MMMM' : 'EEE, d MMM y').format(d);
  }

  String period(Period p) {
    final last = addDays(p.end, -1);
    if (p == Period.month(p.start)) return month(p.start);
    if (p.days == 1) return date(p.start);
    if (p.start.year == last.year) {
      return '${DateFormat('d MMM').format(p.start)} – ${DateFormat('d MMM y').format(last)}';
    }
    return '${date(p.start)} – ${date(last)}';
  }
}

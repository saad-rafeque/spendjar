import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/brand.dart';
import '../core/format.dart' show Formatter;
import '../data/models.dart';
import 'native.dart';

enum ExportFormat { csv, json }

/// Names a backup file may carry. The app grew out of LifeSync and restores
/// its backups. After a rename, keep the old name here.
const _knownApps = [appName, 'SpendJar', 'LifeSync'];

final _filePrefix = appName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');

/// Writes expenses to a file that the user saves on the phone, or shares when
/// [share] is set. Returns false if the user cancelled saving.
/// JSON is the full-fidelity backup format and can be imported back.
Future<bool> exportExpenses({
  required List<Expense> expenses,
  required List<Category> categories,
  required Currency currency,
  required ExportFormat format,
  required String label,
  required bool share,
  Iterable<Budget> budgets = const [],
  Budget? totalBudget,
  Iterable<Debt> debts = const [],
  Iterable<Repeat> repeats = const [],
}) async {
  final name = '$_filePrefix-${label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}';
  final text = switch (format) {
    ExportFormat.csv => expensesCsv(expenses, categories, currency),
    ExportFormat.json => backupJson(expenses, categories, currency, budgets: budgets, totalBudget: totalBudget, debts: debts, repeats: repeats),
  };
  if (!share) {
    final saved = await FilePicker.saveFile(
      fileName: '$name.${format.name}',
      bytes: utf8.encode(text),
      mimeType: format == ExportFormat.csv ? 'text/csv' : 'application/json',
    );
    return saved != null;
  }
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, '$name.${format.name}'));
  await file.writeAsString(text);
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: '$appName – $label'));
  return true;
}

String expensesCsv(List<Expense> list, List<Category> cats, Currency c) {
  final names = {for (final x in cats) x.id: x.name};
  String cell(Object? v) {
    var s = '${v ?? ''}';
    // Spreadsheets run cells that start like a formula; an apostrophe keeps them text.
    if (s.startsWith(RegExp(r'[=+\-@\t\r]'))) s = "'$s";
    return s.contains(RegExp(r'[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  final rows = [
    ['Date', 'Time', 'Title', 'Category', 'Amount', 'Currency', 'Payment method', 'Recurring', 'Notes'],
    for (final e in list)
      [
        DateFormat('yyyy-MM-dd').format(e.occurredAt),
        e.hasTime ? DateFormat('HH:mm').format(e.occurredAt) : '',
        e.title,
        names[e.categoryId] ?? e.categoryId,
        (e.amount / 100).toStringAsFixed(2),
        c.code,
        e.paymentMethod?.label ?? '',
        e.recurring ? 'Yes' : 'No',
        e.notes ?? '',
      ],
  ];
  // The byte-order mark makes Excel read the file as UTF-8.
  return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}';
}

String backupJson(
  List<Expense> expenses,
  List<Category> categories,
  Currency currency, {
  Iterable<Budget> budgets = const [],
  Budget? totalBudget,
  Iterable<Debt> debts = const [],
  Iterable<Repeat> repeats = const [],
}) => const JsonEncoder.withIndent('  ').convert({
  'app': appName,
  'version': 1,
  'exportedAt': DateTime.now().toIso8601String(),
  'currency': currency.code,
  'categories': [for (final c in categories) c.toMap()],
  'expenses': [for (final e in expenses) e.toMap()],
  'budgets': [for (final b in budgets) b.toMap()],
  if (totalBudget != null) 'total_budget': totalBudget.toMap()..remove('category_id'),
  'debts': [for (final d in debts) d.toMap()],
  'repeats': [for (final r in repeats) r.toMap()],
});

/// A parsed backup file.
class Backup {
  const Backup(this.categories, this.expenses, {this.budgets = const [], this.totalBudget, this.debts = const [], this.repeats = const [], this.currency, this.skipped = 0});
  final List<Category> categories;
  final List<Expense> expenses;
  final List<Budget> budgets;

  /// Null when the file has none; the one on the phone then stays.
  final Budget? totalBudget;
  final List<Debt> debts;
  final List<Repeat> repeats;

  /// Null when the file names no currency this app knows.
  final Currency? currency;

  /// Entries that were damaged and left out.
  final int skipped;
}

/// Throws [FormatException] with a readable message for files that aren't
/// backups of this app or LifeSync. Single damaged entries are skipped and counted.
Backup parseBackup(String text) {
  const notBackup = FormatException('This file is damaged or not a $appName or LifeSync backup.');
  final Object? data;
  try {
    data = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
  } on FormatException {
    throw notBackup;
  }
  if (data is! Map || !_knownApps.contains(data['app']) || data['expenses'] is! List) throw notBackup;

  final currency = data['currency'];
  var skipped = 0;
  List<T> parse<T>(Object? list, T? Function(Map<String, Object?>) from) {
    final out = <T>[];
    for (final m in list is List ? list : const []) {
      T? v;
      try {
        v = from(Map<String, Object?>.from(m as Map));
      } catch (_) {
        // Wrong or missing field; counted below.
      }
      v == null ? skipped++ : out.add(v);
    }
    return out;
  }

  final cats = parse(data['categories'], Category.fromMap);
  final items = parse(data['expenses'], (m) {
    final e = Expense.fromMap(m);
    return e.amount > 0 && e.amount <= Formatter.maxAmount ? e : null;
  });
  Budget? budget(Map<String, Object?> m) {
    final b = Budget.fromMap(m);
    return b.amount > 0 && b.amount <= Formatter.maxAmount ? b : null;
  }

  final budgets = parse(data['budgets'], budget);
  final total = data['total_budget'];
  final totalBudget = parse([?total], (m) => budget({...m, 'category_id': Budget.totalId})).firstOrNull;
  final debts = parse(data['debts'], (m) {
    final d = Debt.fromMap(m);
    return d.amount > 0 && d.amount <= Formatter.maxAmount && d.person.trim().isNotEmpty ? d : null;
  });
  final repeats = parse(data['repeats'], (m) {
    final r = Repeat.fromMap(m);
    return r.amount > 0 && r.amount <= Formatter.maxAmount ? r : null;
  });
  return Backup(cats, items, budgets: budgets, totalBudget: totalBudget, debts: debts, repeats: repeats, currency: currencies.where((c) => c.code == currency).firstOrNull, skipped: skipped);
}

/// Lets the user pick a JSON backup anywhere the system picker
/// reaches (Downloads, Google Drive, ...). Returns null if cancelled.
Future<Backup?> pickBackup() async {
  final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
  if (files.isEmpty) return null;
  return parseBackup(await files.first.xFile.readAsString());
}

final _autoPrefix = '$_filePrefix-backup-';
const _keepAuto = 14;

/// Writes today's backup into the backup folder (one file per day, the
/// newest 14 kept) and returns its name.
///
/// [lastFile] is the file this install wrote last. If today's file exists and
/// isn't ours (the app was reinstalled, or another phone uses the folder) the
/// backup goes to a new name, so the only good copy is never overwritten.
Future<String> writeAutoBackup(String folder, String json, {String? lastFile}) async {
  final now = DateTime.now();
  final today = '$_autoPrefix${DateFormat('yyyy-MM-dd').format(now)}';
  final existing = {for (final b in await listBackups(folder)) b.name};
  final ours = lastFile != null && lastFile.startsWith(today);
  final name = ours
      ? lastFile
      : existing.contains('$today.json')
      ? '$today-${DateFormat('HHmmss').format(now)}.json'
      : '$today.json';
  await Native.write(folder, name, json);
  try {
    // By name, which starts with the date: some storage providers report no modified time.
    final auto = (await listBackups(folder)).where((b) => b.name.startsWith(_autoPrefix) && b.name != name).toList()
      ..sort((a, b) => b.name.compareTo(a.name));
    for (final old in auto.skip(_keepAuto - 1)) {
      await Native.delete(old.uri);
    }
  } catch (_) {
    // Today's backup is safe; tidying up can wait for the next one.
  }
  return name;
}

/// Every .json in the folder, newest first.
Future<List<({String name, String uri, DateTime modified})>> listBackups(String folder) async =>
    (await Native.list(folder))..sort((a, b) {
      final c = b.modified.compareTo(a.modified);
      return c != 0 ? c : b.name.compareTo(a.name);
    });

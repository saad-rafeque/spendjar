import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class SettingsStore {
  SettingsStore(this._prefs);
  final SharedPreferencesWithCache _prefs;

  static Future<SettingsStore> open() async => SettingsStore(
        await SharedPreferencesWithCache.create(
          cacheOptions: const SharedPreferencesWithCacheOptions(),
        ),
      );

  /// Folder (SAF tree URI) that receives automatic daily backups, or null.
  String? get backupFolder => _prefs.getString('backupFolder');
  Future<void> setBackupFolder(String? uri) =>
      uri == null ? _prefs.remove('backupFolder') : _prefs.setString('backupFolder', uri);

  /// The backup file this install wrote last. Any other file in the folder
  /// belongs to an earlier install or another phone and is never overwritten.
  String? get lastBackupFile => _prefs.getString('lastBackupFile');
  Future<void> setLastBackupFile(String? name) =>
      name == null ? _prefs.remove('lastBackupFile') : _prefs.setString('lastBackupFile', name);

  /// Where others send the user money. Kept here and not in the database, so it
  /// never reaches an export, a backup file or Google Drive.
  PayAccount get payAccount => PayAccount(
        name: _prefs.getString('payName') ?? '',
        bank: _prefs.getString('payBank') ?? '',
        number: _prefs.getString('payNumber') ?? '',
      );

  Future<void> setPayAccount(PayAccount a) async {
    for (final (key, value) in [('payName', a.name), ('payBank', a.bank), ('payNumber', a.number)]) {
      value.isEmpty ? await _prefs.remove(key) : await _prefs.setString(key, value);
    }
  }

  /// Newest release the user has already been shown on launch.
  String? get seenUpdate => _prefs.getString('seenUpdate');
  Future<void> setSeenUpdate(String version) => _prefs.setString('seenUpdate', version);

  /// Google account whose Drive holds the synced copy, or null when off.
  String? get driveAccount => _prefs.getString('driveAccount');

  /// What this phone and Drive last agreed on, to skip needless transfers.
  String? get driveFileHash => _prefs.getString('driveFileHash');
  String? get driveDataHash => _prefs.getString('driveDataHash');
  String? get driveCurrency => _prefs.getString('driveCurrency');
  DateTime? get driveSyncedAt => switch (_prefs.getInt('driveSyncedAt')) {
        final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        null => null,
      };

  Future<void> setDriveAccount(String? email) async {
    if (email != null) return _prefs.setString('driveAccount', email);
    for (final k in ['driveAccount', 'driveFileHash', 'driveDataHash', 'driveCurrency', 'driveSyncedAt']) {
      await _prefs.remove(k);
    }
  }

  Future<void> setDriveSynced({required String fileHash, required String dataHash, required String currency, required DateTime at}) async {
    await _prefs.setString('driveFileHash', fileHash);
    await _prefs.setString('driveDataHash', dataHash);
    await _prefs.setString('driveCurrency', currency);
    await _prefs.setInt('driveSyncedAt', at.millisecondsSinceEpoch);
  }

  Settings load() {
    const d = Settings();
    final days = _prefs.getStringList('reminderDays');
    return Settings(
      onboarded: _prefs.getBool('onboarded') ?? d.onboarded,
      currencyCode: _prefs.getString('currency') ?? d.currencyCode,
      themeMode: AppThemeMode.values
              .where((m) => m.name == _prefs.getString('theme'))
              .firstOrNull ??
          d.themeMode,
      colorTheme: ColorTheme.values.where((c) => c.name == _prefs.getString('colorTheme')).firstOrNull ?? d.colorTheme,
      reminderEnabled: _prefs.getBool('reminderEnabled') ?? d.reminderEnabled,
      reminderHour: _prefs.getInt('reminderHour') ?? d.reminderHour,
      reminderMinute: _prefs.getInt('reminderMinute') ?? d.reminderMinute,
      reminderDays: days == null ? d.reminderDays : days.map(int.parse).toSet(),
      reminderMessage: _prefs.getString('reminderMessage') ?? d.reminderMessage,
      appLock: _prefs.getBool('appLock') ?? d.appLock,
      accent: _prefs.getInt('accent'),
      cardFill: _prefs.getDouble('cardFill'),
      movingScene: _prefs.getBool('movingScene') ?? d.movingScene,
      homeCards: _cards('homeCards', complete: true),
      hiddenCards: _cards('hiddenCards').toSet(),
      widgetTheme: ColorTheme.values.where((c) => c.name == _prefs.getString('widgetTheme')).firstOrNull,
      widgetFill: _prefs.getDouble('widgetFill') ?? d.widgetFill,
    );
  }

  /// Saved cards. With [complete], cards a newer version added come last.
  List<HomeCard> _cards(String key, {bool complete = false}) {
    final saved = [
      for (final n in _prefs.getStringList(key) ?? const <String>[]) ...HomeCard.values.where((c) => c.name == n),
    ];
    return [...saved, if (complete) ...HomeCard.values.where((c) => !saved.contains(c))];
  }

  Future<void> save(Settings s) async {
    await _prefs.setBool('onboarded', s.onboarded);
    await _prefs.setString('currency', s.currencyCode);
    await _prefs.setString('theme', s.themeMode.name);
    await _prefs.setString('colorTheme', s.colorTheme.name);
    await _prefs.setBool('reminderEnabled', s.reminderEnabled);
    await _prefs.setInt('reminderHour', s.reminderHour);
    await _prefs.setInt('reminderMinute', s.reminderMinute);
    await _prefs.setStringList('reminderDays', s.reminderDays.map((d) => '$d').toList());
    await _prefs.setString('reminderMessage', s.reminderMessage);
    await _prefs.setBool('appLock', s.appLock);
    await _setOrRemove('accent', s.accent, _prefs.setInt);
    await _setOrRemove('cardFill', s.cardFill, _prefs.setDouble);
    await _prefs.setBool('movingScene', s.movingScene);
    await _prefs.setStringList('homeCards', [for (final c in s.homeCards) c.name]);
    await _prefs.setStringList('hiddenCards', [for (final c in s.hiddenCards) c.name]);
    await _setOrRemove('widgetTheme', s.widgetTheme?.name, _prefs.setString);
    await _prefs.setDouble('widgetFill', s.widgetFill);
  }

  Future<void> _setOrRemove<T>(String key, T? value, Future<void> Function(String, T) set) =>
      value == null ? _prefs.remove(key) : set(key, value);
}

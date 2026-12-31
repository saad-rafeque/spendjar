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

  /// Newest release the user has already been shown on launch.
  String? get seenUpdate => _prefs.getString('seenUpdate');
  Future<void> setSeenUpdate(String version) => _prefs.setString('seenUpdate', version);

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
    );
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
  }
}

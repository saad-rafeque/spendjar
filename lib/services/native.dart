import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show ValueNotifier;

/// Bridge to MainActivity.kt (Android only; every call is a no-op elsewhere).
class Native {
  static const _ch = MethodChannel('lifesync/native');
  static bool get _on => Platform.isAndroid;

  /// Installed version name, e.g. "1.0.1".
  static String version = '';

  /// Set when the home-screen widget asks to add an expense: the category id,
  /// or '' for no preset. The shell consumes and clears it.
  static final addExpense = ValueNotifier<String?>(null);

  /// Set when the user taps the "update available" notification.
  static final openUpdate = ValueNotifier(false);

  /// The phone's Material You colour (Android 12+), or null.
  static final wallpaperSeed = ValueNotifier<int?>(null);

  /// Never throws, so a platform problem can't stop the app from opening.
  static Future<void> init() async {
    if (!_on) return;
    try {
      version = await _ch.invokeMethod<String>('version') ?? '';
      _ch.setMethodCallHandler((call) async {
        if (call.method == 'link') _onLink(call.arguments as String?);
      });
      _onLink(await _ch.invokeMethod<String>('takeLink'));
      await refreshWallpaper();
    } catch (e) {
      debugPrint('native bridge unavailable: $e');
    }
  }

  static Future<void> refreshWallpaper() async {
    if (_on) wallpaperSeed.value = await _ch.invokeMethod<int>('wallpaperSeed');
  }

  static void _onLink(String? link) {
    final uri = link == null ? null : Uri.tryParse(link);
    if (uri?.host == 'add') addExpense.value = uri!.queryParameters['category'] ?? '';
    if (uri?.host == 'update') openUpdate.value = true;
  }

  static Future<void> openUrl(String url) async {
    if (_on) await _ch.invokeMethod('openUrl', url);
  }

  /// Opens WhatsApp's list of chats with [text] ready to send. False when
  /// WhatsApp isn't there.
  static Future<bool> openWhatsApp(String text) async => _on && (await _ch.invokeMethod<bool>('openWhatsApp', text) ?? false);

  /// Opens the email app with a new message. False when there is none.
  static Future<bool> openEmail({required String subject, required String text}) async {
    if (!_on) return false;
    try {
      // Not Uri(queryParameters:), which writes spaces as plus signs.
      await _ch.invokeMethod('openEmail', 'mailto:?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(text)}');
      return true;
    } on PlatformException {
      return false;
    }
  }

  /// Whether the phone has a PIN, pattern, password or fingerprint to ask for.
  static Future<bool> canLock() async => _on && (await _ch.invokeMethod<bool>('canLock') ?? false);

  /// Asks for the fingerprint, face or the phone's PIN. True when given, and
  /// when the phone no longer has a lock, so nobody is shut out of their data.
  static Future<bool> unlock(String title) async => !_on || (await _ch.invokeMethod<bool>('unlock', title) ?? false);

  /// Hides the app's contents in the list of recent apps.
  static Future<void> hideInRecents(bool hide) async {
    if (_on) await _ch.invokeMethod('hideInRecents', hide);
  }

  /// Asks for a slower screen while this app is open; other apps keep theirs.
  static Future<void> setFrameRate(double hz) async {
    if (_on) await _ch.invokeMethod('setFrameRate', hz);
  }

  /// Checks once a day in the background, and notifies when [repo] has a newer release.
  static Future<void> scheduleUpdateCheck(String repo) async {
    if (_on) await _ch.invokeMethod('scheduleUpdateCheck', repo);
  }

  /// The user has seen [version] in the app, so it needs no notification.
  static Future<void> markUpdateSeen(String version) async {
    if (_on) await _ch.invokeMethod('markUpdateSeen', version);
  }

  /// Opens the system installer for a downloaded APK. Throws a
  /// [PlatformException] with code `invalid_apk`, `wrong_app`, `not_newer` or
  /// `wrong_signature` when Android would refuse it.
  static Future<void> installApk(String path) => _ch.invokeMethod('installApk', path);

  static Future<void> updateWidget(String json) async {
    if (_on) await _ch.invokeMethod('updateWidget', json);
  }

  // Backup folder (Storage Access Framework tree URI).

  static Future<String?> pickFolder() => _on ? _ch.invokeMethod<String>('pickFolder') : Future.value();
  static Future<String?> folderName(String folder) => _ch.invokeMethod<String>('folderName', folder);
  static Future<String> read(String uri) async => (await _ch.invokeMethod<String>('read', uri))!;
  static Future<void> delete(String uri) => _ch.invokeMethod('delete', uri);
  static Future<void> write(String folder, String name, String content) =>
      _ch.invokeMethod('write', {'folder': folder, 'name': name, 'content': content});

  static Future<List<({String name, String uri, DateTime modified})>> list(String folder) async => [
    for (final m in await _ch.invokeListMethod<Map>('list', folder) ?? const [])
      (name: m['name'] as String, uri: m['uri'] as String, modified: DateTime.fromMillisecondsSinceEpoch(m['modified'] as int)),
  ];
}

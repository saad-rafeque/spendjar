import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/brand.dart';
import 'native.dart';

/// GitHub repo whose releases are the app's update channel. Change it here
/// only; the background check gets it from the app.
const releasesRepo = 'Abdulwahab30/LifeSync-2.0';

class Update {
  const Update({required this.version, required this.page, this.notes = '', this.apk, this.size, this.sha256});
  final String version;
  final String notes;

  /// The release's web page, used when it has no APK attached.
  final String page;
  final String? apk;
  final int? size;

  /// Hex digest published by GitHub, when available.
  final String? sha256;

  /// Reads a GitHub "latest release" response.
  factory Update.fromRelease(Map<String, Object?> j) {
    final apk = (j['assets'] as List? ?? const []).cast<Map>().where((a) => '${a['name']}'.toLowerCase().endsWith('.apk')).firstOrNull;
    final digest = '${apk?['digest'] ?? ''}';
    return Update(
      version: '${j['tag_name']}'.replaceFirst(RegExp('^[vV]'), ''),
      page: '${j['html_url']}',
      notes: '${j['body'] ?? ''}'.trim(),
      apk: apk?['browser_download_url'] as String?,
      size: apk?['size'] as int?,
      sha256: digest.startsWith('sha256:') ? digest.substring(7).toLowerCase() : null,
    );
  }
}

enum UpdateCheck { upToDate, available, failed }

enum UpdateStage { idle, downloading, ready }

/// Finds, downloads, verifies and installs new releases.
class Updater extends ChangeNotifier {
  Updater({Uri? api, this.cacheDir = getTemporaryDirectory})
    : _api = api ?? Uri.https('api.github.com', '/repos/$releasesRepo/releases/latest');

  final Uri _api;
  final Future<Directory> Function() cacheDir;

  /// A newer release than the installed app, once found.
  Update? available;
  UpdateStage stage = UpdateStage.idle;

  /// 0..1 while downloading, null when the size is unknown.
  double? progress;

  /// Readable reason the last download or install failed.
  String? error;

  DateTime? _checkedAt;
  File? _file;
  bool _cancelled = false;

  /// The latest release if it is newer than the installed app, else null.
  /// Throws when it can't be read.
  Future<Update?> _latest() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(_api);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode == 404) return null; // no releases yet
      if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
      final found = Update.fromRelease(Map<String, Object?>.from(jsonDecode(body) as Map));
      _checkedAt = DateTime.now();
      return isNewer(found.version, Native.version) ? found : null;
    } finally {
      client.close(force: true);
    }
  }

  /// Asks GitHub for the latest release and updates [available].
  Future<UpdateCheck> check() async {
    if (Native.version.isEmpty) return UpdateCheck.failed; // not Android
    try {
      final found = await _latest();
      if (found == null) return UpdateCheck.upToDate;
      if (stage == UpdateStage.idle || found.version != available?.version) {
        if (stage != UpdateStage.downloading) {
          stage = UpdateStage.idle;
          available = found;
        }
        notifyListeners();
      }
      return UpdateCheck.available;
    } catch (_) {
      return UpdateCheck.failed;
    }
  }

  /// Whether enough time has passed to look again when the app is reopened.
  bool get due => _checkedAt == null || DateTime.now().difference(_checkedAt!) > const Duration(hours: 6);

  /// Downloads the APK, checks it, and opens the system installer.
  Future<void> downloadAndInstall() async {
    if (available?.apk == null || stage == UpdateStage.downloading) return;
    if (stage == UpdateStage.ready && await _file!.exists()) return install();
    final retry = error != null;
    stage = UpdateStage.downloading;
    progress = 0;
    error = null;
    _cancelled = false;
    notifyListeners();
    try {
      if (retry) {
        // The release may have been replaced since, and its checksum with it.
        available = await _latest() ?? (throw const _Withdrawn());
        if (available!.apk == null) return _fail(null); // the sheet now links to its page
      }
      _file = await _download(available!);
      stage = UpdateStage.ready;
      progress = null;
      notifyListeners();
      await install();
    } on _Cancelled {
      _fail(null);
    } on _Withdrawn {
      _fail('This update is no longer available.');
    } on _Damaged {
      _fail('The download was damaged. Please try again.');
    } catch (_) {
      _fail('The download failed. Check your connection and try again.');
    }
  }

  void cancel() => _cancelled = true;

  Future<void> install() async {
    error = null;
    try {
      await Native.installApk(_file!.path);
      notifyListeners();
    } on PlatformException catch (e) {
      _fail(switch (e.code) {
        'wrong_signature' =>
          'This update was signed with a different key than your installed app, so Android will not install it. '
              'Please report this to the developer.',
        'wrong_app' || 'invalid_apk' => 'The downloaded file is not a valid $appName update.',
        'not_newer' => 'The downloaded file is not newer than your installed app.',
        _ => 'The installer could not be opened.',
      });
    }
  }

  void _fail(String? message) {
    stage = UpdateStage.idle;
    progress = null;
    error = message;
    notifyListeners();
  }

  Future<File> _download(Update u) async {
    final dir = Directory(p.join((await cacheDir()).path, 'updates'));
    if (await dir.exists()) await dir.delete(recursive: true); // older downloads
    await dir.create(recursive: true);
    final part = File(p.join(dir.path, 'lifesync.apk.part'));
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final out = part.openWrite();
    try {
      final res = await (await client.getUrl(Uri.parse(u.apk!))).close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
      final total = u.size ?? (res.contentLength > 0 ? res.contentLength : null);
      var got = 0;
      var shown = 0.0;
      Digest? digest;
      final hash = sha256.startChunkedConversion(ChunkedConversionSink.withCallback((d) => digest = d.single));
      await out.addStream(
        // A stalled connection fails instead of hanging forever.
        res.timeout(const Duration(seconds: 30)).map((chunk) {
          if (_cancelled) throw const _Cancelled();
          hash.add(chunk);
          got += chunk.length;
          progress = total == null ? null : (got / total).clamp(0, 1);
          if (progress != null && progress! - shown >= 0.01) {
            shown = progress!;
            notifyListeners();
          }
          return chunk;
        }),
      );
      await out.close();
      hash.close();
      if (total != null && got != total) throw const _Damaged();
      if (u.sha256 != null && '$digest' != u.sha256) throw const _Damaged();
      return await part.rename(p.join(dir.path, '$appName-${u.version.replaceAll(RegExp(r'[^\w.\-]'), '_')}.apk'));
    } finally {
      client.close(force: true);
      await out.close().catchError((_) {});
    }
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _Withdrawn implements Exception {
  const _Withdrawn();
}

class _Damaged implements Exception {
  const _Damaged();
}

/// True if dotted version [a] is greater than [b] ("1.0.10" > "1.0.9").
/// Anything after "+" or "-" is ignored.
bool isNewer(String a, String b) {
  List<int> parts(String v) => [for (final x in v.split(RegExp(r'[+-]')).first.split('.')) int.tryParse(x) ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  return false;
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../core/brand.dart';
import '../data/settings_store.dart';
import '../domain/merge.dart';
import 'data_transfer.dart' show parseBackup;

/// Something the user should know, in words they can act on.
class DriveProblem implements Exception {
  const DriveProblem(this.message, {this.signIn = false});
  final String message;

  /// Signing in again fixes it.
  final bool signIn;
}

/// The user backed out of the Google screen. Not an error.
class DriveCancelled implements Exception {
  const DriveCancelled();
}

/// Access tokens for the app's own hidden Drive folder.
abstract class DriveAuth {
  /// With [prompt] the Google account and consent screens may show. Without,
  /// returns null when they would be needed.
  Future<String?> token({String? account, bool prompt = false});

  /// Drops a token Drive has rejected.
  Future<void> forget(String token);
  Future<void> signOut();
}

/// Google Play services. Google recognises the app by its package name and
/// signing certificate, which must be registered as an Android OAuth client
/// in a Google Cloud project with the Drive API on (see README).
class GoogleDriveAuth implements DriveAuth {
  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  final _google = GoogleSignInPlatform.instance;

  @override
  Future<String?> token({String? account, bool prompt = false}) async {
    try {
      final t = await _google.clientAuthorizationTokensForScopes(
        ClientAuthorizationTokensForScopesParameters(
          request: AuthorizationRequestDetails(scopes: const [_scope], userId: null, email: account, promptIfUnauthorized: prompt),
        ),
      );
      return t?.accessToken;
    } on GoogleSignInException catch (e) {
      debugPrint('google sign-in: $e');
      final why = e.description ?? '';
      if (e.code == GoogleSignInExceptionCode.canceled || why.contains('12501') || why.toLowerCase().contains('cancel')) {
        throw const DriveCancelled();
      }
      // Status 10, DEVELOPER_ERROR: package name and certificate aren't registered.
      if (RegExp(r'(^|\D)10:').hasMatch(why) || why.contains('DEVELOPER_ERROR')) {
        throw const DriveProblem("Google sign-in isn't set up for this version of the app.");
      }
      throw const DriveProblem("Couldn't reach your Google account. Check your connection and try again.");
    }
  }

  @override
  Future<void> forget(String token) => _google.clearAuthorizationToken(ClearAuthorizationTokenParams(accessToken: token));

  // Not disconnect(): revoking access could take the synced file with it.
  @override
  Future<void> signOut() => _google.signOut(const SignOutParams());
}

class _Unauthorized implements Exception {
  const _Unauthorized();
}

typedef DriveFile = ({String id, String hash});

/// The few Drive calls sync needs. Everything lives in the app-data folder,
/// which the user's other apps can't see.
class DriveApi {
  DriveApi({Uri? base}) : _base = base ?? Uri.https('www.googleapis.com');
  final Uri _base;
  String token = '';

  static const fileName = 'spendjar.json.gz';

  Future<List<int>> _send(String method, String path, {Map<String, String> query = const {}, String? type, List<int>? body}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.openUrl(method, _base.replace(path: path, queryParameters: query));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        req.headers.set(HttpHeaders.contentTypeHeader, type!);
        req.contentLength = body.length;
        req.add(body);
      }
      final res = await req.close().timeout(const Duration(seconds: 60));
      final data = await res.fold(BytesBuilder(copy: false), (b, x) => b..add(x)).timeout(const Duration(seconds: 60));
      final bytes = data.takeBytes();
      if (res.statusCode ~/ 100 == 2) return bytes;
      if (res.statusCode == 401) throw const _Unauthorized();
      final text = utf8.decode(bytes, allowMalformed: true);
      debugPrint('drive $method $path: ${res.statusCode} $text');
      if (text.contains('storageQuotaExceeded')) throw const DriveProblem('Your Google storage is full, so $appName cannot save to it.');
      if (text.contains('insufficientPermissions') || text.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT')) {
        throw const DriveProblem('$appName was not allowed to use its folder in your Drive. Sign in again and allow it.', signIn: true);
      }
      if (text.contains('accessNotConfigured') || text.contains('SERVICE_DISABLED')) {
        throw const DriveProblem("Google Drive isn't set up for this version of the app.");
      }
      throw HttpException('status ${res.statusCode}');
    } finally {
      client.close(force: true);
    }
  }

  Map<String, Object?> _json(List<int> b) => Map<String, Object?>.from(jsonDecode(utf8.decode(b)) as Map);

  Future<String> account() async {
    final j = _json(await _send('GET', '/drive/v3/about', query: {'fields': 'user(emailAddress)'}));
    return (j['user'] as Map)['emailAddress'] as String;
  }

  /// Normally one file. Two phones that start at the same moment can create
  /// one each; the oldest is the real one.
  Future<List<DriveFile>> files() async {
    final j = _json(
      await _send('GET', '/drive/v3/files', query: {
        'spaces': 'appDataFolder',
        'q': "name = '$fileName' and trashed = false",
        'orderBy': 'createdTime',
        'pageSize': '100',
        'fields': 'files(id,md5Checksum)',
      }),
    );
    return [for (final f in (j['files'] as List).cast<Map>()) (id: f['id'] as String, hash: '${f['md5Checksum']}')];
  }

  Future<List<int>> read(String id) => _send('GET', '/drive/v3/files/$id', query: {'alt': 'media'});

  Future<DriveFile> create(List<int> data) async {
    const cut = 'spendjar-part';
    final head = utf8.encode(
      '--$cut\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
      '${jsonEncode({'name': fileName, 'parents': ['appDataFolder']})}\r\n'
      '--$cut\r\nContent-Type: application/gzip\r\n\r\n',
    );
    final j = _json(
      await _send(
        'POST',
        '/upload/drive/v3/files',
        query: {'uploadType': 'multipart', 'fields': 'id,md5Checksum'},
        type: 'multipart/related; boundary=$cut',
        body: [...head, ...data, ...utf8.encode('\r\n--$cut--')],
      ),
    );
    return (id: j['id'] as String, hash: '${j['md5Checksum']}');
  }

  Future<DriveFile> write(String id, List<int> data) async {
    final j = _json(
      await _send('PATCH', '/upload/drive/v3/files/$id', query: {'uploadType': 'media', 'fields': 'id,md5Checksum'}, type: 'application/gzip', body: data),
    );
    return (id: id, hash: '${j['md5Checksum']}');
  }

  Future<void> rename(String id, String name) =>
      _send('PATCH', '/drive/v3/files/$id', type: 'application/json', body: utf8.encode(jsonEncode({'name': name})));

  Future<void> delete(String id) => _send('DELETE', '/drive/v3/files/$id');
}

/// Keeps one small file in the user's Drive in step with this phone.
///
/// Every sync reads the Drive copy, merges it with the phone's data, and
/// writes the result back only if it changed. So a phone never overwrites what
/// another has added, and a new phone gets everything after signing in.
class DriveSync extends ChangeNotifier {
  DriveSync(this._store, {required this.merge, DriveAuth? auth, DriveApi? api, this.delay = const Duration(seconds: 10)})
    : _givenAuth = auth,
      api = api ?? DriveApi();

  final SettingsStore _store;
  final Future<(Snapshot, String)> Function(Snapshot? remote) merge;
  final DriveAuth? _givenAuth;
  late final DriveAuth _auth = _givenAuth ?? GoogleDriveAuth();
  final DriveApi api;

  /// Changes made in quick succession go up together.
  final Duration delay;

  String? get account => _store.driveAccount;
  DateTime? get syncedAt => _store.driveSyncedAt;
  bool busy = false;

  /// Why the last sync did not work; null when it did.
  DriveProblem? problem;

  Timer? _timer;
  Future<void>? _running;
  bool _again = false;

  /// Lets the user pick a Google account, then syncs. Throws [DriveProblem]
  /// or [DriveCancelled]; a problem while syncing lands in [problem].
  Future<void> signIn({bool again = false}) async {
    if (busy) return;
    _setBusy(true);
    try {
      final token = await _auth.token(account: again ? account : null, prompt: true);
      if (token == null) throw const DriveCancelled();
      api.token = token;
      final email = await _authorized(null, api.account);
      await _store.setDriveAccount(email);
      problem = null;
    } on DriveProblem {
      rethrow;
    } on DriveCancelled {
      rethrow;
    } catch (e) {
      debugPrint('drive sign-in: $e');
      throw const DriveProblem("Couldn't reach Google Drive. Check your connection and try again.");
    } finally {
      _setBusy(false);
    }
    await sync();
  }

  /// Stops syncing. Data stays on this phone and in Drive.
  Future<void> signOut() async {
    _timer?.cancel();
    await _running;
    await _store.setDriveAccount(null);
    problem = null;
    notifyListeners();
    try {
      await _auth.signOut();
    } catch (e) {
      debugPrint('google sign-out: $e');
    }
  }

  void schedule() {
    if (account == null) return;
    _timer?.cancel();
    _timer = Timer(delay, sync);
  }

  /// The app may be about to be killed: don't wait for the timer.
  Future<void> flush() async {
    if (_timer?.isActive ?? false) await sync();
  }

  /// Runs never overlap; asking during one runs another right after it.
  Future<void> sync() {
    _timer?.cancel();
    if (account == null) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    _setBusy(true);
    do {
      _again = false;
      try {
        api.token = '';
        await _syncOnce();
        problem = null;
      } on DriveProblem catch (e) {
        problem = e;
      } catch (e) {
        debugPrint('drive sync: $e');
        problem = const DriveProblem("Couldn't reach Google Drive. $appName will try again.");
      }
    } while (_again && account != null);
    _setBusy(false);
  }

  void _setBusy(bool v) {
    busy = v;
    notifyListeners();
  }

  /// Runs [call] with a valid token, fetching a new one once if Drive rejects it.
  Future<T> _authorized<T>(String? account, Future<T> Function() call) async {
    for (var fresh = false; ; fresh = true) {
      if (api.token.isEmpty) {
        final t = await _auth.token(account: account);
        if (t == null) throw const DriveProblem('Google asks you to sign in again.', signIn: true);
        api.token = t;
      }
      try {
        return await call();
      } on _Unauthorized {
        await _auth.forget(api.token);
        api.token = '';
        if (fresh) throw const DriveProblem('Google asks you to sign in again.', signIn: true);
      }
    }
  }

  Future<void> _syncOnce() async {
    Future<T> drive<T>(Future<T> Function() call) => _authorized(account, call);

    for (var attempt = 0; attempt < 4; attempt++) {
      final files = await drive(api.files);
      if (files.length == 1 && files.single.hash == _store.driveFileHash) {
        final (mine, currency) = await merge(null);
        if (_hash(canonicalJson(mine, currency)) == _store.driveDataHash) return _done(files.single.hash, canonicalJson(mine, currency), currency);
      }

      var (result, currency) = (const Snapshot([], []), '');
      var unchanged = false;
      final readable = <DriveFile>[];
      for (final f in files) {
        final bytes = await drive(() => api.read(f.id));
        final Snapshot remote;
        try {
          remote = _decode(bytes);
        } on FormatException {
          // Never overwrite what we can't read: set it aside and start a new file.
          await drive(() => api.rename(f.id, 'damaged-${DateTime.now().millisecondsSinceEpoch}-${DriveApi.fileName}'));
          continue;
        }
        (result, currency) = await merge(remote);
        readable.add(f);
        unchanged = files.length == 1 && canonicalJson(remote, remote.currency?.code ?? '') == canonicalJson(result, currency);
      }
      if (readable.isEmpty) (result, currency) = await merge(null);
      final json = canonicalJson(result, currency);
      if (unchanged) return _done(readable.single.hash, json, currency);

      // Another phone may have written while this one was merging. Then start
      // over with its version instead of replacing it.
      if (readable.isNotEmpty) {
        final now = await drive(api.files);
        if (!listEquals(now, readable)) continue;
      }
      final data = gzip.encode(utf8.encode(json));
      final saved = readable.isEmpty ? await drive(() => api.create(data)) : await drive(() => api.write(readable.first.id, data));
      for (final extra in readable.skip(1)) {
        await drive(() => api.delete(extra.id)); // merged into the first
      }
      return _done(saved.hash, json, currency);
    }
    throw const HttpException('Drive file keeps changing');
  }

  Snapshot _decode(List<int> bytes) {
    final String text;
    try {
      text = utf8.decode(gzip.decode(bytes));
    } catch (_) {
      throw const FormatException('damaged');
    }
    final j = jsonDecode(text);
    if (j is Map && j['version'] is int && (j['version'] as int) > snapshotVersion) {
      throw const DriveProblem('Your Drive data comes from a newer $appName. Update the app on this phone to sync.');
    }
    return parseBackup(text);
  }

  static String _hash(String s) => '${sha256.convert(utf8.encode(s))}';

  Future<void> _done(String fileHash, String json, String currency) =>
      _store.setDriveSynced(fileHash: fileHash, dataHash: _hash(json), currency: currency, at: DateTime.now());

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

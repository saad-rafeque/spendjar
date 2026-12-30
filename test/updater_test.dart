import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/services/native.dart';
import 'package:lifesync/services/updater.dart';

void main() {
  test('reads a GitHub release', () {
    final u = Update.fromRelease({
      'tag_name': 'v1.3.0', 'html_url': 'https://github.com/o/r/releases/tag/v1.3.0', 'body': ' Notes ', //
      'assets': [
        {'name': 'notes.txt', 'browser_download_url': 'https://x/notes.txt'},
        {'name': 'LifeSync-v1.3.0.apk', 'size': 42, 'digest': 'sha256:ABC', 'browser_download_url': 'https://x/a.apk'},
      ],
    });
    expect((u.version, u.notes, u.apk, u.size, u.sha256), ('1.3.0', 'Notes', 'https://x/a.apk', 42, 'abc'));
    expect(Update.fromRelease({'tag_name': '2.0', 'html_url': 'p'}).apk, isNull);
  });

  test('isNewer compares dotted versions numerically', () {
    expect(isNewer('1.0.1', '1.0.0'), isTrue);
    expect(isNewer('1.0.10', '1.0.9'), isTrue);
    expect(isNewer('2.0', '1.9.9'), isTrue);
    expect(isNewer('1.0.0', '1.0.0'), isFalse);
    expect(isNewer('1.0', '1.0.0'), isFalse);
    expect(isNewer('1.0.0', '1.0.1'), isFalse);
    expect(isNewer('1.1.0+5', '1.0.9'), isTrue);
    expect(isNewer('1.0.0', ''), isTrue);
  });

  group('after a damaged download', () {
    final good = List.generate(5000, (i) => i % 251);
    final installed = <String>[];
    late HttpServer server;
    late Updater updater;
    late String digest, tag;
    late int status;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('lifesync/native'),
        (c) async {
          if (c.method == 'installApk') installed.add(c.arguments as String);
          return null;
        },
      );
      HttpOverrides.global = null; // the test binding blocks real requests
      installed.clear();
      Native.version = '1.2.0';
      digest = '0' * 64;
      tag = 'v1.3.0';
      status = 200;
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((r) {
        if (r.uri.path == '/latest') {
          r.response.statusCode = status;
          r.response.write(jsonEncode({
            'tag_name': tag, 'html_url': 'http://x', //
            'assets': [
              {'name': 'a.apk', 'size': good.length, 'digest': 'sha256:$digest', 'browser_download_url': 'http://127.0.0.1:${server.port}/apk'},
            ],
          }));
        } else {
          r.response.add(good);
        }
        r.response.close();
      });
      final dir = await Directory.systemTemp.createTemp('updates');
      updater = Updater(api: Uri.parse('http://127.0.0.1:${server.port}/latest'), cacheDir: () async => dir);
      expect(await updater.check(), UpdateCheck.available);
      await updater.downloadAndInstall();
      expect(updater.error, contains('damaged'));
      expect(installed, isEmpty);
    });

    tearDown(() {
      Native.version = '';
      return server.close(force: true);
    });

    test('trying again uses the corrected release', () async {
      digest = '${sha256.convert(good)}';
      await updater.downloadAndInstall();
      expect(updater.error, isNull);
      expect(installed, hasLength(1));
    });

    test('trying again picks up a newer release', () async {
      digest = '${sha256.convert(good)}';
      tag = 'v1.3.1';
      await updater.downloadAndInstall();
      expect(updater.available!.version, '1.3.1');
      expect(installed.single, endsWith('SpendJar-1.3.1.apk'));
    });

    test('a release that was withdrawn, or no connection, is explained', () async {
      status = 404;
      await updater.downloadAndInstall();
      expect(updater.error, contains('no longer available'));
      status = 500;
      await updater.downloadAndInstall();
      expect(updater.error, contains('Check your connection'));
      expect(installed, isEmpty);
    });
  });
}

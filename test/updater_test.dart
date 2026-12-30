import 'package:flutter_test/flutter_test.dart';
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
}

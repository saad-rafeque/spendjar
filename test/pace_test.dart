import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/services/pace.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<double> asked;
  Pace pace(double hz) => Pace(hz: hz, slowTo: asked.add);
  void run(Pace p, int frames, double ms) {
    for (var i = 0; i < frames; i++) {
      p.add(Duration(microseconds: (ms * 1000).round()));
    }
  }

  setUp(() => asked = []);

  test('a phone that keeps up is left alone', () {
    final p = pace(120);
    run(p, 3000, 6);
    expect(asked, isEmpty);
    expect(p.simple.value, isFalse);
  });

  test('one busy moment changes nothing', () {
    final p = pace(120);
    run(p, 300, 6);
    run(p, 120, 30);
    run(p, 1000, 6);
    expect(asked, isEmpty);
  });

  test('a phone too slow for 120 goes to 60 and keeps its looks there', () {
    final p = pace(120);
    run(p, 3000, 12);
    expect(asked, [60]);
    expect(p.simple.value, isFalse);
  });

  test('a phone too slow for 60 also gets the simple look', () {
    final p = pace(120);
    run(p, 3000, 25);
    expect(asked, [60]);
    expect(p.simple.value, isTrue);
  });
}

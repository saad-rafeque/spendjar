import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/ui/motion.dart';

void main() {
  test('springs start at 0, land exactly on 1, and only drift passes the end', () {
    double peak(Curve c) => [for (var i = 0; i <= 200; i++) c.transform(i / 200)].reduce((a, b) => a > b ? a : b);
    for (final c in [flow, drift]) {
      expect((c.transform(0), c.transform(1)), (0, 1));
      expect(c.transformInternal(0.9999), closeTo(1, 0.01));
    }
    expect(peak(flow), lessThanOrEqualTo(1.0001));
    expect(peak(drift), inInclusiveRange(1.002, 1.08));
  });

  testWidgets('the droplet stretches on the way, can be redirected without a jump, and rests on its place', (t) async {
    var still = false, index = 0;
    late StateSetter set;
    await t.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: StatefulBuilder(builder: (context, s) {
        set = s;
        return MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Center(child: SizedBox(width: 500, height: 50, child: Droplet(index: index, count: 5, child: const ColoredBox(key: Key('drop'), color: Color(0xFF000000))))),
        );
      }),
    ));
    Rect drop() => t.getRect(find.byKey(const Key('drop'))).shift(-t.getTopLeft(find.byType(Droplet)));
    expect(drop(), const Rect.fromLTWH(0, 0, 100, 50));
    set(() => index = 4);
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(drop().width, greaterThan(130));
    final before = drop();
    set(() => index = 1); // changed their mind halfway
    await t.pump();
    expect(drop().left, closeTo(before.left, 1));
    expect(drop().right, closeTo(before.right, 1));
    await t.pumpAndSettle();
    expect(drop(), const Rect.fromLTWH(100, 0, 100, 50));
    set(() => still = true);
    await t.pump();
    set(() => index = 3);
    await t.pump();
    expect(drop(), const Rect.fromLTWH(300, 0, 100, 50)); // reduced motion: there at once
  });
}

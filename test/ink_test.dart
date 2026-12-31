import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/ui/ink.dart';

void main() {
  testWidgets('a touch lights up, fades and leaves nothing behind', (t) async {
    var taps = 0;
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: WaterInk.factory),
      home: Scaffold(body: Column(children: [
        InkWell(onTap: () => taps++, child: const SizedBox(width: 300, height: 60)),
        IconButton(onPressed: () => taps++, icon: const Icon(Icons.add)),
      ])),
    ));
    for (final f in [find.byType(InkWell).first, find.byType(IconButton)]) {
      await t.tap(f);
      await t.pumpAndSettle();
      final g = await t.startGesture(t.getCenter(f));
      await t.pump(const Duration(milliseconds: 300));
      await g.cancel();
      await t.pumpAndSettle();
    }
    expect(taps, 2);
    // Taken off screen while still lit.
    await t.tap(find.byType(InkWell).first);
    await t.pump(const Duration(milliseconds: 20));
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });
}

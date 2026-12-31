import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/core/theme.dart';
import 'package:lifesync/data/models.dart';
import 'package:lifesync/ui/scene.dart';

void main() {
  final magma = Palette.of(ColorTheme.magma, Brightness.dark);

  Widget page(Palette p, {bool still = false}) => MediaQuery(
    data: MediaQueryData(size: const Size(800, 600), disableAnimations: still),
    child: Directionality(textDirection: TextDirection.ltr, child: SceneView(palette: p)),
  );
  bool moves(WidgetTester t) => t.binding.hasScheduledFrame;

  testWidgets('the scene stands still when switched off or when the phone asks for less motion', (t) async {
    for (final w in [page(magma.tuned(moving: false)), page(magma, still: true)]) {
      await t.pumpWidget(w);
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(milliseconds: 100));
      expect(moves(t), isFalse);
    }
  });

  testWidgets('the scene moves, and stops when another page covers it', (t) async {
    await t.pumpWidget(TickerMode(enabled: true, child: page(magma)));
    await t.pump(const Duration(seconds: 2));
    await t.binding.delayed(const Duration(milliseconds: 100));
    expect(moves(t), isTrue);
    await t.pumpWidget(TickerMode(enabled: false, child: page(magma)));
    await t.pump(const Duration(seconds: 2));
    await t.binding.delayed(const Duration(milliseconds: 100));
    expect(moves(t), isFalse);
  });

  testWidgets('the scene rests after the last touch and wakes with the next', (t) async {
    await t.pumpWidget(page(magma));
    await t.pump(SceneView.restAfter + const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.binding.delayed(const Duration(milliseconds: 100));
    expect(moves(t), isFalse);
    await t.tapAt(const Offset(100, 100));
    await t.binding.delayed(const Duration(milliseconds: 100));
    expect(moves(t), isTrue);
  });
}

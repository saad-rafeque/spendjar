import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'motion.dart';

/// Where the scene stands: the open tab and how far its page is scrolled.
/// The scene slides along with both, slower than the page, so it looks far away.
class SceneMotion extends InheritedWidget {
  const SceneMotion({super.key, required this.tab, required this.scroll, required super.child});
  final int tab;
  final ValueNotifier<double> scroll;

  static SceneMotion? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SceneMotion>();

  @override
  bool updateShouldNotify(SceneMotion old) => old.tab != tab || old.scroll != scroll;
}

/// The artwork of a scene theme: it drifts, its light breathes, stars twinkle
/// and now and then one falls. Stands still when the phone asks for less motion.
class SceneView extends StatefulWidget {
  const SceneView({super.key, required this.palette});
  final Palette palette;

  @override
  State<SceneView> createState() => _SceneViewState();
}

class _SceneViewState extends State<SceneView> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 48));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(SceneView old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    if (stillMotion(context) || !widget.palette.moving) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// The eclipse is the brightest and stands behind the total.
  double get _veil => switch (widget.palette.scene) { 'eclipse' => 0.62, 'aurora' => 0.46, _ => 0.38 };

  static final _breath = Animatable.fromCallback((t) => 0.35 + 0.25 * math.sin(t * 2 * math.pi * 10));
  static final _still = ValueNotifier(0.0);

  @override
  Widget build(BuildContext context) {
    final p = widget.palette, motion = SceneMotion.of(context), scroll = motion?.scroll ?? _still;
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight * 1.08, w = math.max(h * 1200 / 2100, box.maxWidth * 1.24);
          final spare = w - box.maxWidth;
          return TweenAnimationBuilder<double>(
            tween: Tween(end: (motion?.tab ?? 0) / 4),
            duration: Duration(milliseconds: stillMotion(context) ? 0 : 1100),
            curve: flow,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset('assets/scenes/${p.scene}.webp', fit: BoxFit.fill, gaplessPlayback: true),
                Image.asset(
                  'assets/scenes/${p.scene}_glow.webp',
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  opacity: _c.drive(_breath),
                ),
                RepaintBoundary(child: CustomPaint(painter: _Sky(_c, p.chart2))),
              ],
            ),
            builder: (context, tab, child) => AnimatedBuilder(
              animation: Listenable.merge([_c, scroll]),
              child: child,
              builder: (_, child) {
                final a = _c.value * 2 * math.pi, down = scroll.value.clamp(0.0, 900.0);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: w, maxWidth: w, minHeight: h, maxHeight: h, //
                      child: Transform.translate(
                        offset: Offset(-spare * (0.08 + 0.84 * tab) + 5 * math.sin(a), -(h - box.maxHeight) * (0.35 + 0.6 * down / 900) + 5 * math.cos(a * 2)),
                        child: child,
                      ),
                    ),
                    // Darker once the page is scrolled, so text stays easy to read.
                    ColoredBox(color: p.bg.withValues(alpha: _veil + 0.26 * (down / 260).clamp(0, 1))),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Twinkling stars and, every sixteen seconds, a falling one.
class _Sky extends CustomPainter {
  _Sky(this.time, this.color) : super(repaint: time);
  final Animation<double> time;
  final Color color;

  static final _stars = () {
    final r = math.Random(4);
    return [for (var i = 0; i < 26; i++) (Offset(r.nextDouble(), r.nextDouble() * 0.9), r.nextDouble(), 5 + r.nextInt(9))];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    for (final (at, phase, speed) in _stars) {
      final b = math.pow(0.5 + 0.5 * math.sin((time.value * speed + phase) * 2 * math.pi), 3).toDouble();
      final c = at.scale(size.width, size.height);
      canvas.drawCircle(c, 2.6, Paint()..color = color.withValues(alpha: b * 0.16));
      canvas.drawCircle(c, 0.9, Paint()..color = Colors.white.withValues(alpha: b * 0.9));
    }
    final beat = time.value * 3, t = (beat - beat.floor()) * 18;
    if (t > 1) return;
    final from = Offset(size.width * [0.62, 0.95, 0.5][beat.floor() % 3], size.height * [0.05, 0.22, 0.12][beat.floor() % 3]);
    final head = from + const Offset(-190, 120) * Curves.easeOut.transform(t), tail = head + const Offset(62, -39) * (1 - t * 0.5);
    canvas.drawLine(
      head,
      tail,
      Paint()
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: [Colors.white.withValues(alpha: math.sin(t * math.pi)), color.withValues(alpha: 0)]).createShader(Rect.fromPoints(head, tail)),
    );
  }

  @override
  bool shouldRepaint(_Sky old) => old.color != color;
}

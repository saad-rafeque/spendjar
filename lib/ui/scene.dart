import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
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

  /// How long the scene keeps moving after the last touch.
  static const restAfter = Duration(seconds: 6);

  @override
  State<SceneView> createState() => _SceneViewState();
}

class _SceneViewState extends State<SceneView> with SingleTickerProviderStateMixin {
  // Moved on by [_timer], not by the screen: at 120 frames a second these slow
  // movements look no better and kept half a processor core busy.
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 48));
  late final _life = AppLifecycleListener(onStateChange: (_) {
    _idle = Duration.zero;
    _run();
  });
  Timer? _timer;

  /// Time shown since the last touch.
  Duration _idle = Duration.zero;

  static const _step = Duration(milliseconds: 66);

  /// The two pictures, at no more pixels than a soft picture needs: together
  /// about 6 MB of memory instead of 13.
  late ImageProvider _art, _light;

  void _load() {
    final name = 'assets/scenes/${widget.palette.scene}';
    _art = ResizeImage(AssetImage('$name.webp'), width: 880);
    _light = ResizeImage(AssetImage('${name}_glow.webp'), width: 300);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _life;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onTouch);
  }

  void _onTouch(PointerEvent event) {
    _idle = Duration.zero;
    if (_timer == null) _run();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(SceneView old) {
    super.didUpdateWidget(old);
    if (old.palette.scene != widget.palette.scene) {
      // Only the scene in use stays in memory.
      _art.evict();
      _light.evict();
      _load();
    }
    _run();
  }

  /// Starts or stops the scene. It rests when nobody has touched the screen for
  /// a while, when another page covers it and when the app is not in front.
  void _run() {
    if (!mounted) return;
    final front = WidgetsBinding.instance.lifecycleState;
    final go = widget.palette.moving && !stillMotion(context) && TickerMode.valuesOf(context).enabled && (front == null || front == AppLifecycleState.resumed);
    if (!go) return _stop();
    if (_timer == null && _idle <= SceneView.restAfter) _next();
  }

  void _next() {
    // A falling star is quick, so it gets every frame, and is never left hanging.
    final falling = _starFall(_c.value) != null, step = falling ? const Duration(milliseconds: 8) : _step;
    _timer = Timer(step, () {
      _idle += step;
      if (_idle > SceneView.restAfter && !falling) return _stop();
      _c.value = (_c.value + step.inMilliseconds / _c.duration!.inMilliseconds) % 1;
      _next();
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    _life.dispose();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onTouch);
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
          return TweenAnimationBuilder<double>(
            tween: Tween(end: (motion?.tab ?? 0) / 4),
            duration: Duration(milliseconds: stillMotion(context) ? 0 : 1100),
            curve: flow,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(image: _art, fit: BoxFit.fill, gaplessPlayback: true),
                Image(
                  image: _light,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  opacity: _c.drive(_breath),
                ),
                RepaintBoundary(child: CustomPaint(painter: _Sky(_c, p.chart2))),
              ],
            ),
            // Moved and veiled while painting: scrolling builds and lays out nothing here.
            builder: (context, tab, child) => CustomPaint(
              foregroundPainter: _Veil(scroll, p.bg, _veil),
              child: Flow(
                delegate: _Drift(time: _c, scroll: scroll, tab: tab, picture: Size(w, h)),
                children: [child!],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Slides the picture with the open tab, the scrolling and time.
class _Drift extends FlowDelegate {
  _Drift({required this.time, required this.scroll, required this.tab, required this.picture}) : super(repaint: Listenable.merge([time, scroll]));
  final Animation<double> time;
  final ValueNotifier<double> scroll;
  final double tab;
  final Size picture;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.tight(picture);

  @override
  void paintChildren(FlowPaintingContext context) {
    final a = time.value * 2 * math.pi, down = scroll.value.clamp(0.0, 900.0);
    final spare = picture.width - context.size.width, below = picture.height - context.size.height;
    context.paintChild(0, transform: Matrix4.translationValues(-spare * (0.08 + 0.84 * tab) + 5 * math.sin(a), -below * (0.35 + 0.6 * down / 900) + 5 * math.cos(a * 2), 0));
  }

  @override
  bool shouldRelayout(_Drift old) => old.picture != picture;

  @override
  bool shouldRepaint(_Drift old) => old.tab != tab || old.picture != picture || old.scroll != scroll || old.time != time;
}

/// Darkens the picture, more once the page is scrolled, so text stays easy to read.
class _Veil extends CustomPainter {
  _Veil(this.scroll, this.color, this.least) : super(repaint: scroll);
  final ValueNotifier<double> scroll;
  final Color color;
  final double least;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & size, Paint()..color = color.withValues(alpha: least + 0.26 * (scroll.value / 260).clamp(0.0, 1.0)));

  @override
  bool shouldRepaint(_Veil old) => old.color != color || old.least != least || old.scroll != scroll;
}

/// How far a falling star is, 0..1, and which one; null between two of them.
(double, int)? _starFall(double time) {
  final beat = time * 3, t = (beat - beat.floor()) * 18;
  return t > 1 ? null : (t, beat.floor() % 3);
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
    final fall = _starFall(time.value);
    if (fall == null) return;
    final (t, which) = fall;
    final from = Offset(size.width * [0.62, 0.95, 0.5][which], size.height * [0.05, 0.22, 0.12][which]);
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

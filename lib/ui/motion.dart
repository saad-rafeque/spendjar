import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// True when the phone asks for reduced motion. Everything in this file then
/// shows its end state at once.
bool stillMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Fast start, soft landing.
const swift = Cubic(0.16, 1, 0.3, 1);

/// Lands slightly past the target and settles back.
const springy = Cubic(0.34, 1.45, 0.64, 1);

/// Runs [builder] from 0 to 1 once, when first visible.
class Entrance extends StatelessWidget {
  const Entrance({super.key, required this.builder, this.duration = const Duration(milliseconds: 700), this.curve = Curves.linear, this.child});
  final Duration duration;
  final Curve curve;
  final Widget? child;
  final ValueWidgetBuilder<double> builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: stillMotion(context) ? 1 : 0, end: 1),
    duration: duration,
    curve: curve,
    builder: builder,
    child: child,
  );
}

/// Slides a widget up into place when it first appears. [order] staggers a
/// group; it is capped so long lists never feel slow.
class Rise extends StatelessWidget {
  const Rise({super.key, this.order = 0, required this.child});
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wait = math.min(order, 8) * 45;
    final total = 420 + wait;
    return Entrance(
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: swift),
      child: child,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, 26 * (1 - t)), child: child),
      ),
    );
  }
}

/// Makes a tappable widget give way under the finger and spring back.
/// The child keeps handling its own taps.
class Squish extends StatefulWidget {
  const Squish({super.key, required this.child, this.scale = 0.95});
  final Widget child;
  final double scale;

  @override
  State<Squish> createState() => _SquishState();
}

class _SquishState extends State<Squish> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !stillMotion(context) ? widget.scale : 1,
      duration: Duration(milliseconds: _down ? 90 : 380),
      curve: _down ? Curves.easeOut : springy,
      child: widget.child,
    ),
  );
}

/// An amount whose digits roll to their new value like a counter.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (stillMotion(context)) return Text(text, style: style, maxLines: 1, softWrap: false);
    final chars = text.characters.toList();
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, c) in chars.indexed)
            // Keyed from the right, so the units stay the units when the number grows.
            if (int.tryParse(c) case final digit?)
              _Digit(key: ValueKey(chars.length - i), digit: digit, order: i, style: style)
            else
              Text(c, key: ValueKey('$c${chars.length - i}'), style: style),
        ],
      ),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit({super.key, required this.digit, required this.order, required this.style});
  final int digit;
  final int order;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: digit.toDouble()),
      duration: Duration(milliseconds: 650 + math.min(order, 10) * 70),
      curve: swift,
      builder: (_, v, _) {
        final low = v.floor(), part = v - low;
        return Stack(
          children: [
            FractionalTranslation(translation: Offset(0, -part), child: Text('${low % 10}', style: style)),
            if (part > 0) FractionalTranslation(translation: Offset(0, 1 - part), child: Text('${(low + 1) % 10}', style: style)),
          ],
        );
      },
    ),
  );
}

/// Scale factor of bar [i] of [n] while a chart grows in from left to right.
double waveAt(double t, int i, int n) {
  if (t >= 1) return 1;
  final start = n <= 1 ? 0.0 : 0.5 * i / (n - 1);
  return springy.transform(((t - start) / 0.5).clamp(0, 1));
}

/// Opens a page as a circle growing out of [origin] (the button that was
/// tapped), and shrinks it back into the button on close.
class RevealRoute<T> extends PageRoute<T> {
  RevealRoute({required this.origin, required this.color, required this.builder}) : super(fullscreenDialog: true);
  final Offset? origin;

  /// Fills the circle while it is still small.
  final Color color;
  final WidgetBuilder builder;

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  bool get opaque => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 380);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      Semantics(scopesRoute: true, explicitChildNodes: true, child: builder(context));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (stillMotion(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        // The same tree at every step, or the page would lose its state.
        final t = animation.status == AnimationStatus.reverse
            ? Curves.easeInOutCubic.transform(animation.value)
            : Curves.easeInOutCubicEmphasized.transform(animation.value);
        return ClipPath(
          clipper: _CircleClip(t, origin),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              child!,
              IgnorePointer(child: ColoredBox(color: color.withValues(alpha: (1 - t * 1.9).clamp(0, 1)), child: const SizedBox.expand())),
            ],
          ),
        );
      },
    );
  }
}

class _CircleClip extends CustomClipper<Path> {
  const _CircleClip(this.t, this.origin);
  final double t;
  final Offset? origin;

  @override
  Path getClip(Size size) {
    final c = origin ?? size.bottomCenter(const Offset(0, -80));
    if (t >= 1) return Path()..addRect(Offset.zero & size);
    final far = [Offset.zero, size.topRight(Offset.zero), size.bottomLeft(Offset.zero), size.bottomRight(Offset.zero)]
        .map((o) => (o - c).distance)
        .reduce(math.max);
    return Path()..addOval(Rect.fromCircle(center: c, radius: ui.lerpDouble(0, far, t)!));
  }

  @override
  bool shouldReclip(_CircleClip old) => old.t != t || old.origin != origin;
}

/// Pages slide in over the previous one, which steps back and rounds its corners.
class StackTransitions extends PageTransitionsBuilder {
  const StackTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 460);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 340);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (stillMotion(context)) return child;
    final enter = CurvedAnimation(parent: animation, curve: swift, reverseCurve: Curves.easeInCubic);
    final leave = CurvedAnimation(parent: secondaryAnimation, curve: swift, reverseCurve: Curves.easeInCubic);
    return AnimatedBuilder(
      animation: Listenable.merge([enter, leave]),
      child: child,
      builder: (context, child) => FractionalTranslation(
        translation: Offset(1 - enter.value, 0),
        child: Transform.scale(
          scale: 1 - 0.07 * leave.value,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32 * math.max(1 - enter.value, leave.value)),
            clipBehavior: enter.value == 1 && leave.value == 0 ? Clip.none : Clip.antiAlias,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Switches between tabs that stay alive. The new tab slides in from the side
/// it sits on; tabs that aren't showing are neither painted nor animated.
class TabSlider extends StatefulWidget {
  const TabSlider({super.key, required this.index, required this.color, required this.children});
  final int index;

  /// Page background, so the new tab covers the old one while it fades in.
  final Color color;
  final List<Widget> children;

  @override
  State<TabSlider> createState() => _TabSliderState();
}

class _TabSliderState extends State<TabSlider> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  late int _from = widget.index;

  @override
  void didUpdateWidget(TabSlider old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index;
    stillMotion(context) ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final t = swift.transform(_c.value), dir = widget.index >= _from ? 1 : -1;
      return Stack(
        fit: StackFit.expand,
        children: [
          // The new tab is painted last, over the old one. Keys keep each tab's state as the order changes.
          for (final (i, tab) in [...widget.children.indexed.where((e) => e.$1 != widget.index), (widget.index, widget.children[widget.index])])
            if ((i == widget.index, i == _from && _c.isAnimating) case (final current, final leaving))
              Offstage(
                key: ValueKey(i),
                offstage: !current && !leaving,
                child: TickerMode(
                  enabled: current || leaving,
                  child: IgnorePointer(
                    ignoring: !current,
                    child: ExcludeFocus(
                      excluding: !current,
                      child: Transform.translate(
                        offset: current ? Offset(dir * 90 * (1 - t), 0) : Offset.zero,
                        child: Opacity(opacity: current ? t.clamp(0, 1) : 1, child: Material(color: widget.color, child: tab)),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      );
    },
  );
}

/// Changes the theme as a circle spreading from the tapped swatch: a picture
/// of the old look stays on top while the hole in it grows.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});
  final Widget child;

  /// Runs [change] behind the effect, starting at [from]'s centre.
  static void run(BuildContext from, VoidCallback change) {
    final state = from.findAncestorStateOfType<_ThemeRevealState>();
    final box = from.findRenderObject();
    if (state == null || box is! RenderBox || stillMotion(from)) return change();
    state._start(box.localToGlobal(box.size.center(Offset.zero)), change);
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal> with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _clear();
    });
  ui.Image? _old;
  Offset _origin = Offset.zero;

  void _start(Offset origin, VoidCallback change) {
    final boundary = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    try {
      _old?.dispose();
      _old = boundary?.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (_) {
      _old = null; // no picture, no effect; the theme still changes
    }
    setState(() => _origin = origin);
    change();
    if (_old != null) _c.forward(from: 0);
  }

  void _clear() => setState(() {
    _old?.dispose();
    _old = null;
  });

  @override
  void dispose() {
    _c.dispose();
    _old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      RepaintBoundary(key: _key, child: widget.child),
      if (_old != null)
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: _HolePainter(_old!, _origin, _c))),
        ),
    ],
  );
}

class _HolePainter extends CustomPainter {
  _HolePainter(this.image, this.origin, this.t) : super(repaint: t);
  final ui.Image image;
  final Offset origin;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Curves.easeInOutCubic.transform(t.value) * size.bottomRight(Offset.zero).distance;
    canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addOval(Rect.fromCircle(center: origin, radius: r))));
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), Offset.zero & size, Paint());
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.image != image || old.origin != origin;
}

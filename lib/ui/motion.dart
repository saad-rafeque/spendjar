import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// True when the phone asks for reduced motion. Everything in this file then
/// shows its end state at once.
bool stillMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Fast start, soft landing.
const swift = Cubic(0.16, 1, 0.3, 1);

/// Moves like something with weight in water: sets off at once, slows down
/// softly and, with [bounce], glides a little past the end before it settles.
class SpringCurve extends Curve {
  const SpringCurve({this.bounce = 0});

  /// 0: stops without passing the end. 0.2: passes it by about 2%.
  final double bounce;

  static const _speed = 9.0;

  double _at(double t) {
    final damping = 1 - bounce;
    if (damping >= 1) return 1 - (1 + _speed * t) * math.exp(-_speed * t);
    final w = _speed * math.sqrt(1 - damping * damping), decay = _speed * damping;
    return 1 - math.exp(-decay * t) * (math.cos(w * t) + decay / w * math.sin(w * t));
  }

  // What is left at the end is spread over the way, so it lands exactly on 1.
  @override
  double transformInternal(double t) => _at(t) + (1 - _at(1)) * t;
}

/// For things that must not pass their end, such as pages and bars.
const flow = SpringCurve();

/// For small things that may: the selected tab, buttons, pills.
const drift = SpringCurve(bounce: 0.28);

/// Slides the box of the selected choice like a drop of water: the front edge
/// runs ahead, the back edge follows, so it stretches on the way and draws
/// together again on arrival. Can be sent elsewhere at any moment.
class Droplet extends StatefulWidget {
  const Droplet({super.key, required this.index, required this.count, this.thin = 0, required this.child});
  final int index;
  final int count;

  /// How much of its height it gives up while stretched.
  final double thin;
  final Widget child;

  @override
  State<Droplet> createState() => _DropletState();
}

class _DropletState extends State<Droplet> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  late double _fromLeft = widget.index.toDouble(), _fromRight = widget.index + 1;

  (double, double) get _edges {
    final left = widget.index.toDouble(), right = left + 1;
    final front = drift.transform(_c.value), back = drift.transform(const Interval(0.14, 1).transform(_c.value));
    final forward = left > _fromLeft;
    return (
      ui.lerpDouble(_fromLeft, left, forward ? back : front)!,
      ui.lerpDouble(_fromRight, right, forward ? front : back)!,
    );
  }

  @override
  void didUpdateWidget(Droplet old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index && old.count == widget.count) return;
    if (stillMotion(context) || old.count != widget.count) {
      _c.value = 1;
      return;
    }
    // From where it is now, also when it was still on its way.
    final t = _c.value;
    final forward = old.index > _fromLeft;
    final front = drift.transform(t), back = drift.transform(const Interval(0.14, 1).transform(t));
    _fromLeft = ui.lerpDouble(_fromLeft, old.index, forward ? back : front)!;
    _fromRight = ui.lerpDouble(_fromRight, old.index + 1, forward ? front : back)!;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final step = box.maxWidth / widget.count;
        final (left, right) = _edges;
        // Never outside the bar at the first and last place.
        final l = left.clamp(0.0, widget.count - 0.2), r = right.clamp(l + 0.2, widget.count.toDouble());
        final squeeze = widget.thin * (r - l - 1).clamp(0.0, 1.0);
        return Stack(children: [Positioned(left: l * step, width: (r - l) * step, top: squeeze, bottom: squeeze, child: child!)]);
      },
    ),
  );
}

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

/// Runs [builder] from 0 to 1 when it scrolls into view, and again each time
/// its tab is opened, so charts draw themselves in front of the user.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.builder, this.duration = const Duration(milliseconds: 900), this.curve = Curves.linear});
  final Duration duration;
  final Curve curve;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);
  ScrollPosition? _scroll;
  bool? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_look);
      _scroll = scroll?..addListener(_look);
    }
    final shown = TickerMode.valuesOf(context).enabled;
    if (stillMotion(context)) {
      _c.value = 1;
    } else if (shown != _shown && shown) {
      _c.value = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());
    }
    _shown = shown;
  }

  /// Starts once a third of it is on screen.
  void _look() {
    if (!mounted || _c.value > 0 || _c.isAnimating || !(_shown ?? false)) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top + box.size.height / 3 < MediaQuery.sizeOf(context).height && top + box.size.height > 0) _c.forward();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_look);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (context, _) => widget.builder(context, widget.curve.transform(_c.value)));
}

/// Slides a widget up into place when it first appears. [order] staggers a
/// group; it is capped so long lists never feel slow.
class Rise extends StatelessWidget {
  const Rise({super.key, this.order = 0, required this.child});
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wait = math.min(order, 8) * 35;
    final total = 560 + wait;
    return Entrance(
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: flow),
      child: child,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, 22 * (1 - t)), child: child),
      ),
    );
  }
}

/// Makes a tappable widget give way slightly under the finger.
/// The child keeps handling its own taps.
class Squish extends StatefulWidget {
  const Squish({super.key, required this.child, this.scale = 0.965});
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
      duration: Duration(milliseconds: _down ? 120 : 460),
      curve: _down ? Curves.easeOut : drift,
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
      duration: Duration(milliseconds: 420 + math.min(order, 10) * 35),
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
  return swift.transform(((t - start) / 0.5).clamp(0, 1));
}

/// Opens a page by growing the button that was tapped into it, and shrinks it
/// back into the button on close.
class RevealRoute<T> extends PageRoute<T> {
  RevealRoute({required this.from, required this.radius, required this.color, required this.builder}) : super(fullscreenDialog: true);

  /// The button on screen. Null when something else opened the page; it then
  /// rises from the bottom edge.
  final Rect? from;

  /// The button's corners.
  final double radius;

  /// The button's colour.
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
  Duration get transitionDuration => const Duration(milliseconds: 480);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 360);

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
        final t = Curves.easeInOutCubicEmphasized.transform(animation.value);
        // The same tree at every step, or the page would lose its state.
        final shape = _Grow(t, from, radius);
        return CustomPaint(
          painter: _GrowShade(shape),
          child: ClipPath(
            clipper: _GrowClip(shape),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                child!,
                IgnorePointer(child: ColoredBox(color: color.withValues(alpha: (1 - t * 2.5).clamp(0, 1)), child: const SizedBox.expand())),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The button on its way to being the whole page.
class _Grow {
  const _Grow(this.t, this.from, this.radius);
  final double t;
  final Rect? from;
  final double radius;

  RRect at(Size size) {
    final page = Offset.zero & size;
    if (t >= 1) return RRect.fromRectAndRadius(page, Radius.zero);
    final start = from ?? Rect.fromLTWH(0, size.height, size.width, 0);
    return RRect.fromRectAndRadius(Rect.lerp(start, page, t)!, Radius.circular(ui.lerpDouble(radius, 28, t)!));
  }

  bool differs(_Grow old) => old.t != t || old.from != from || old.radius != radius;
}

class _GrowClip extends CustomClipper<Path> {
  const _GrowClip(this.shape);
  final _Grow shape;

  @override
  Path getClip(Size size) => Path()..addRRect(shape.at(size));

  @override
  bool shouldReclip(_GrowClip old) => shape.differs(old.shape);
}

/// Dims the page underneath and lifts the growing one off it. Without this,
/// two pages with the same background would meet in a hard cut.
class _GrowShade extends CustomPainter {
  const _GrowShade(this.shape);
  final _Grow shape;

  @override
  void paint(Canvas canvas, Size size) {
    final t = shape.t;
    if (t <= 0 || t >= 1) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black.withValues(alpha: 0.6 * (t * 3).clamp(0, 1)));
    canvas.drawRRect(
      shape.at(size),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  @override
  bool shouldRepaint(_GrowShade old) => shape.differs(old.shape);
}

/// A page flows in from the right over the one below, which drifts aside and
/// dims a little, so the two read as layers.
class StackTransitions extends PageTransitionsBuilder {
  const StackTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 380);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (stillMotion(context)) return child;
    return _Layer(enter: animation, leave: secondaryAnimation, child: child);
  }
}

class _Layer extends StatefulWidget {
  const _Layer({required this.enter, required this.leave, required this.child});
  final Animation<double> enter;
  final Animation<double> leave;
  final Widget child;

  @override
  State<_Layer> createState() => _LayerState();
}

class _LayerState extends State<_Layer> {
  late CurvedAnimation _enter, _leave;

  // Flipped on the way back, so closing also sets off at once and ends softly.
  void _bind() {
    _enter = CurvedAnimation(parent: widget.enter, curve: flow, reverseCurve: flow.flipped);
    _leave = CurvedAnimation(parent: widget.leave, curve: flow, reverseCurve: flow.flipped);
  }

  void _unbind() {
    _enter.dispose();
    _leave.dispose();
  }

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(_Layer old) {
    super.didUpdateWidget(old);
    if (old.enter == widget.enter && old.leave == widget.leave) return;
    _unbind();
    _bind();
  }

  @override
  void dispose() {
    _unbind();
    super.dispose();
  }

  // Only transforms and one plain colour: nothing here needs a layer of its
  // own, so it keeps up on slow phones too.
  @override
  Widget build(BuildContext context) => SlideTransition(
    position: Tween(begin: Offset.zero, end: const Offset(-0.25, 0)).animate(_leave),
    child: SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(_enter),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          RepaintBoundary(child: widget.child),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _leave,
                builder: (_, _) => _leave.value == 0
                    ? const SizedBox.shrink()
                    : ColoredBox(color: Colors.black.withValues(alpha: 0.22 * _leave.value.clamp(0, 1))),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Switches between tabs that stay alive. The new tab slides in from the side
/// it sits on while the old one drifts off and fades; tabs that aren't showing are neither painted nor animated.
class TabSlider extends StatefulWidget {
  const TabSlider({super.key, required this.index, required this.color, required this.children});
  final int index;

  /// Behind each tab. See-through where the page has lights of its own.
  final Color color;
  final List<Widget> children;

  @override
  State<TabSlider> createState() => _TabSliderState();
}

class _TabSliderState extends State<TabSlider> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 480), value: 1);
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
      final t = flow.transform(_c.value), dir = widget.index >= _from ? 1 : -1;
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
                        offset: Offset(current ? dir * 64 * (1 - t) : -dir * 40 * t, 0),
                        child: Opacity(
                          // One after the other, so two pages of text never show through each other.
                          opacity: (current ? (t - 0.3) / 0.7 : 1 - t / 0.3).clamp(0, 1),
                          // Its own layer: scrolling a tab doesn't redraw the bar and the + button.
                          child: RepaintBoundary(child: Material(color: widget.color, child: tab))),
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

/// Changes the theme like a drop falling into water: the new look spreads in a
/// circle with a soft rim from where the user tapped, under a picture of the
/// old one.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});
  final Widget child;

  static void run(BuildContext context, VoidCallback change) {
    final state = context.findAncestorStateOfType<_ThemeRevealState>();
    state == null || stillMotion(context) ? change() : state._start(context, change);
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal> with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _clear();
    });
  ui.Image? _old;
  Offset _drop = Offset.zero;

  void _start(BuildContext from, VoidCallback change) {
    final box = from.findRenderObject(), mine = context.findRenderObject();
    if (box is RenderBox && mine is RenderBox) _drop = mine.globalToLocal(box.localToGlobal(box.size.center(Offset.zero)));
    final boundary = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    ui.Image? picture;
    try {
      picture = boundary?.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (_) {
      // No picture, no effect; the theme still changes.
    }
    setState(() {
      _old?.dispose();
      _old = picture;
    });
    change();
    if (picture != null) _c.forward(from: 0);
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
          child: IgnorePointer(
            child: CustomPaint(painter: _RipplePainter(_old!, _drop, _c)),
          ),
        ),
    ],
  );
}

/// The old look with a growing hole around [drop].
class _RipplePainter extends CustomPainter {
  _RipplePainter(this.old, this.drop, this.progress) : super(repaint: progress);
  final ui.Image old;
  final Offset drop;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.fastOutSlowIn.transform(progress.value);
    final reach = [Offset.zero, size.topRight(Offset.zero), size.bottomLeft(Offset.zero), size.bottomRight(Offset.zero)]
        .map((c) => (c - drop).distance)
        .reduce(math.max);
    const rim = 90.0;
    final radius = (reach + rim) * t;
    final page = Offset.zero & size;
    canvas.saveLayer(page, Paint());
    canvas.drawImageRect(old, Offset.zero & Size(old.width.toDouble(), old.height.toDouble()), page, Paint());
    if (radius > 0) {
      final hole = Rect.fromCircle(center: drop, radius: radius);
      canvas.drawCircle(
        drop,
        radius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = RadialGradient(
            colors: const [Colors.black, Colors.black, Colors.transparent],
            stops: [0, math.max(0, 1 - rim / radius), 1],
          ).createShader(hole),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RipplePainter o) => o.old != old || o.drop != drop;
}

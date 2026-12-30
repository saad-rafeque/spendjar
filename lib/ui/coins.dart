import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'motion.dart';
import 'widgets.dart' show categoryIcons;

/// Draws one coin: a thick rim, a face in [color] and [glyph] stamped on it.
void paintCoin(Canvas canvas, Offset c, double r, Color color, TextPainter glyph, {double angle = 0}) {
  final hsl = HSLColor.fromColor(color);
  final rim = hsl.withLightness((hsl.lightness * 0.72).clamp(0, 1)).toColor();
  final shine = hsl.withLightness((hsl.lightness + 0.16).clamp(0, 0.95)).toColor();
  canvas.drawCircle(c.translate(0, r * 0.09), r, Paint()..color = rim);
  canvas.drawCircle(c, r * 0.96, Paint()..color = color);
  canvas.drawArc(
    Rect.fromCircle(center: c, radius: r * 0.8),
    -2.6, // the light stays put while the coin rolls
    1.5,
    false,
    Paint()
      ..color = shine
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.1,
  );
  canvas
    ..save()
    ..translate(c.dx, c.dy)
    ..rotate(angle);
  glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
  canvas.restore();
}

/// The category's icon, stamped in a dark shade of its colour.
TextPainter coinGlyph(IconData icon, Color color, double r) {
  final hsl = HSLColor.fromColor(color);
  return TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: r * 0.95,
        height: 1,
        color: hsl.withLightness((hsl.lightness * 0.32).clamp(0, 1)).toColor(),
      ),
    ),
  )..layout();
}

/// One big coin. When its category changes it flips over to the new face.
class FlipCoin extends StatelessWidget {
  const FlipCoin(this.category, {super.key, this.size = 72});
  final Category category;
  final double size;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Duration(milliseconds: stillMotion(context) ? 0 : 460),
    layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [...previous, ?current]),
    transitionBuilder: (child, a) => AnimatedBuilder(
      animation: a,
      child: child,
      builder: (_, child) {
        // The old face turns away in the first half, the new one appears in the second.
        final t = ((a.value - 0.5) * 2).clamp(0.0, 1.0);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(Curves.easeOutBack.transform(t).clamp(0.0, 1.2), 1, 1),
          child: Transform.translate(offset: Offset(0, -8 * math.sin(a.value * math.pi)), child: child),
        );
      },
    ),
    child: CustomPaint(key: ValueKey((category.id, category.color, category.icon)), size: Size.square(size), painter: _OneCoinPainter(category, size / 2)),
  );
}

class _OneCoinPainter extends CustomPainter {
  _OneCoinPainter(this.category, this.r);
  final Category category;
  final double r;
  late final _color = coinColor(Color(category.color));
  late final _glyph = coinGlyph(categoryIcons[category.icon] ?? categoryIcons['other']!, _color, r * 0.92);

  @override
  void paint(Canvas canvas, Size size) => paintCoin(canvas, size.center(Offset.zero), r * 0.92, _color, _glyph);

  @override
  bool shouldRepaint(_OneCoinPainter old) => old.category != category || old.r != r;
}

/// A coin that hops in once, for empty pages.
class HoppingCoin extends StatelessWidget {
  const HoppingCoin({super.key});

  static const _coin = Category(id: 'coin', name: '', icon: 'savings', color: 0xFFFFB627);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Entrance(
      duration: const Duration(milliseconds: 1100),
      builder: (_, t, child) => Transform.translate(offset: Offset(0, -110 * (1 - Curves.bounceOut.transform(t))), child: child),
      child: const FlipCoin(_coin, size: 76),
    ),
  );
}

class _Coin {
  _Coin(this.expense, this.r, this.color, this.glyph, this.pos, this.angle);
  Expense expense;
  final double r;
  final Color color;
  final TextPainter glyph;
  Offset pos;
  Offset vel = Offset.zero;
  double angle;
  double spin = 0;

  /// 1 while in the pile, falls to 0 when its expense is deleted.
  double size = 1;
  bool leaving = false;

  /// Taps the phone when it lands: only for coins added while you watch.
  bool clink = false;
}

/// This month's latest expenses as a pile of coins: bigger amounts are bigger
/// coins, in their category's colour. New ones drop in. Tap one to see what
/// it was; it hops.
class CoinPile extends StatefulWidget {
  const CoinPile({super.key, required this.expenses, required this.height, this.decoration = false});

  /// Newest first.
  final List<Expense> expenses;
  final double height;

  /// Shows example coins instead of [expenses], for the first screen.
  final bool decoration;

  static const most = 24;

  @override
  State<CoinPile> createState() => _CoinPileState();
}

class _CoinPileState extends State<CoinPile> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  final _coins = <_Coin>[];
  double _width = 0;
  Duration _last = Duration.zero;
  double _debt = 0;
  int _calm = 0;
  _Coin? _picked;
  int _pick = 0;
  Timer? _wait;

  @override
  void didUpdateWidget(CoinPile old) {
    super.didUpdateWidget(old);
    if (stillMotion(context)) return _sync();
    // The form that added an expense is still closing over the pile.
    _wait ??= Timer(const Duration(milliseconds: 420), () {
      _wait = null;
      _sync();
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  static final _examples = [
    for (var i = 0; i < 22; i++)
      Expense(
        id: 'example$i',
        amount: 100 + (i * 37) % 90 * 100,
        title: '',
        categoryId: const ['food', 'transport', 'shopping', 'bills', 'entertainment', 'health', 'education', 'travel'][i % 8],
        occurredAt: DateTime(2000),
        hasTime: false,
        createdAt: DateTime(2000),
        updatedAt: DateTime(2000),
      ),
  ];

  void _sync() {
    if (_width <= 0) return;
    final want = widget.decoration ? _examples : widget.expenses.take(CoinPile.most).toList();
    final ids = {for (final e in want) e.id: e};
    final app = AppScope.read(context);
    final most = want.fold(1, (m, e) => math.max(m, e.amount));
    double radius(Expense e) => 13 + 15 * math.sqrt(e.amount / most);
    var changed = false;
    for (final c in _coins) {
      final e = ids[c.expense.id];
      if (e == null || e.amount != c.expense.amount || e.categoryId != c.expense.categoryId) {
        c.leaving = changed = true;
      } else {
        c.expense = e;
      }
    }
    final have = {for (final c in _coins) if (!c.leaving) c.expense.id};
    final fresh = [for (final e in want) if (!have.contains(e.id)) e];
    for (final (i, e) in fresh.indexed) {
      // The same coin always starts from the same place, so the pile looks the same each time.
      final rnd = math.Random(e.id.hashCode);
      final r = radius(e);
      final cat = app.category(e.categoryId);
      final color = coinColor(Color(cat.color));
      _coins.add(_Coin(e, r, color, coinGlyph(categoryIcons[cat.icon] ?? categoryIcons['other']!, color, r),
          Offset(r + rnd.nextDouble() * (_width - 2 * r), -r - i * 34), (rnd.nextDouble() - 0.5) * 2)
        ..spin = (rnd.nextDouble() - 0.5) * 5
        ..clink = have.isNotEmpty && fresh.length == 1);
      changed = true;
    }
    if (!changed) return;
    if (stillMotion(context)) {
      _coins.removeWhere((c) => c.leaving);
      for (var i = 0; i < 1400; i++) {
        _step(1 / 120);
      }
      _frame.value++;
    } else {
      _wake();
    }
  }

  void _wake() {
    _calm = 0;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    // Fixed steps, so the pile behaves the same at 60 and 120 Hz.
    _debt += _last == Duration.zero ? 1 / 120 : math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    while (_debt >= 1 / 120) {
      _debt -= 1 / 120;
      _step(1 / 120);
    }
    _frame.value++;
    final moving = _coins.any((c) => c.leaving || c.pos.dy < 0 || c.vel.distanceSquared > 90);
    _calm = moving ? 0 : _calm + 1;
    if (_calm > 20) _ticker.stop(); // nothing left to draw; costs no battery
  }

  void _step(double dt) {
    final h = widget.height;
    for (final c in _coins) {
      if (c.leaving) c.size -= dt * 5;
      c.vel = Offset(c.vel.dx * 0.998, c.vel.dy + 1700 * dt);
      c.pos += c.vel * dt;
      c.angle += c.spin * dt;
    }
    _coins.removeWhere((c) => c.size <= 0);
    for (var pass = 0; pass < 3; pass++) {
      for (var i = 0; i < _coins.length; i++) {
        final a = _coins[i];
        for (var j = i + 1; j < _coins.length; j++) {
          final b = _coins[j];
          final d = b.pos - a.pos, dist = d.distance, gap = a.r * a.size + b.r * b.size - dist;
          if (gap <= 0 || dist == 0) continue;
          final n = d / dist, ma = a.r * a.r, mb = b.r * b.r, share = mb / (ma + mb);
          a.pos -= n * gap * share * 0.8;
          b.pos += n * gap * (1 - share) * 0.8;
          final speed = (b.vel - a.vel).dx * n.dx + (b.vel - a.vel).dy * n.dy;
          if (speed < 0) {
            final push = -speed * (speed < -70 ? 1.25 : 1);
            a.vel -= n * push * share;
            b.vel += n * push * (1 - share);
          }
        }
      }
      for (final c in _coins) {
        if (c.pos.dx < c.r) {
          c.pos = Offset(c.r, c.pos.dy);
          if (c.vel.dx < 0) c.vel = Offset(-c.vel.dx * 0.4, c.vel.dy);
        } else if (c.pos.dx > _width - c.r) {
          c.pos = Offset(_width - c.r, c.pos.dy);
          if (c.vel.dx > 0) c.vel = Offset(-c.vel.dx * 0.4, c.vel.dy);
        }
        if (c.pos.dy > h - c.r) {
          c.pos = Offset(c.pos.dx, h - c.r);
          if (c.vel.dy > 0) c.vel = Offset(c.vel.dx * 0.97, c.vel.dy > 90 ? -c.vel.dy * 0.32 : 0);
          c.spin += (c.vel.dx / c.r - c.spin) * 0.3; // rolls along the floor
        }
      }
    }
    for (final c in _coins) {
      c.spin *= 0.985;
      if (c.clink && c.pos.dy > h * 0.2 && c.vel.dy <= 0) {
        c.clink = false;
        HapticFeedback.mediumImpact();
      }
    }
  }

  void _tap(TapUpDetails d) {
    final at = d.localPosition;
    final hit = _coins.where((c) => (c.pos - at).distance < math.max(22, c.r)).fold<_Coin?>(
        null, (best, c) => best == null || (c.pos - at).distance < (best.pos - at).distance ? c : best);
    if (hit == null) return;
    HapticFeedback.lightImpact();
    if (!stillMotion(context)) {
      hit
        ..vel = Offset((hit.pos.dx - at.dx) * 6, -430)
        ..spin = 7;
      _wake();
    }
    if (widget.decoration) return;
    final turn = ++_pick;
    setState(() => _picked = hit);
    Future.delayed(const Duration(milliseconds: 2400), () {
      if (mounted && _pick == turn) setState(() => _picked = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth != _width) {
        final before = _width;
        _width = box.maxWidth;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _sync();
          if (before > 0) _wake(); // rotated or resized: settle against the new walls
        });
      }
      final picked = _picked;
      return SizedBox(
        height: widget.height,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            // The same expenses are listed below as text.
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _tap,
                child: RepaintBoundary(child: CustomPaint(painter: _PilePainter(_coins, _frame))),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: -6,
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: stillMotion(context) ? 0 : 260),
                switchInCurve: springy,
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: picked == null
                    ? const SizedBox.shrink()
                    : Center(
                        key: ValueKey(picked.expense.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: ShapeDecoration(color: p.onHero, shape: const StadiumBorder()),
                          child: Text('${picked.expense.title}  ${fmt.money(picked.expense.amount)}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelLarge!.copyWith(fontSize: 14, color: p.hero)),
                        ),
                      ),
              ),
            ),
          ),
        ]),
      );
    });
  }
}

/// Category colours, brightened where needed so a coin stands out on the header.
Color coinColor(Color c) {
  final h = HSLColor.fromColor(c);
  return h.withSaturation(math.min(1, h.saturation * 1.35)).withLightness(h.lightness.clamp(0.6, 0.76)).toColor();
}

class _PilePainter extends CustomPainter {
  _PilePainter(this.coins, Listenable frame) : super(repaint: frame);
  final List<_Coin> coins;

  @override
  void paint(Canvas canvas, Size size) {
    for (final c in coins) {
      if (c.size >= 1) {
        paintCoin(canvas, c.pos, c.r, c.color, c.glyph, angle: c.angle);
      } else {
        canvas
          ..save()
          ..translate(c.pos.dx, c.pos.dy)
          ..scale(c.size);
        paintCoin(canvas, Offset.zero, c.r, c.color, c.glyph, angle: c.angle);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_PilePainter old) => true;
}

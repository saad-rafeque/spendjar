import 'package:flutter/material.dart';

/// What a touch looks like: a soft light that wells up under the finger and
/// spreads. Material's own fills a row's whole rectangle, which reads as a box.
class WaterInk extends InteractiveInkFeature {
  WaterInk({
    required MaterialInkController controller,
    required super.referenceBox,
    required super.color,
    required this.position,
    required this.shape,
    required this.contained,
    required this.bounds,
    this.radius,
    super.onRemoved,
  }) : super(controller: controller) {
    final still = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    _spread = AnimationController(vsync: controller.vsync, duration: Duration(milliseconds: still ? 0 : 520))
      ..addListener(controller.markNeedsPaint)
      ..forward();
    _light = AnimationController(vsync: controller.vsync, duration: const Duration(milliseconds: 110), reverseDuration: const Duration(milliseconds: 420))
      ..addListener(controller.markNeedsPaint)
      ..addStatusListener((s) {
        if (s == AnimationStatus.dismissed) dispose();
        if (s == AnimationStatus.completed && _released) _light.reverse();
      })
      ..forward();
    controller.addInkFeature(this);
  }

  static const InteractiveInkFeatureFactory factory = _WaterInkFactory();

  final Offset position;

  /// Null for a bare row, which gets a rounded pane of its own.
  final ShapeBorder? shape;
  final bool contained;
  final RectCallback? bounds;
  final double? radius;
  late final AnimationController _spread, _light;
  bool _released = false;

  @override
  void confirm() => _release();

  @override
  void cancel() => _release();

  /// Even the quickest tap lights up fully before it fades.
  void _release() {
    _released = true;
    if (_light.isCompleted) _light.reverse();
  }

  @override
  void dispose() {
    _spread.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  void paintFeature(Canvas canvas, Matrix4 transform) {
    final box = bounds?.call() ?? Offset.zero & referenceBox.size;
    final t = Curves.easeOutCubic.transform(_spread.value);
    canvas.save();
    canvas.transform(transform.storage);
    final double reach;
    final Offset centre;
    if (contained) {
      canvas.clipPath(shape?.getOuterPath(box) ?? (Path()..addRRect(_pane(box))));
      canvas.drawPaint(Paint()..color = color.withValues(alpha: color.a * 0.5 * _light.value));
      reach = box.longestSide * (0.25 + 0.95 * t);
      centre = position;
    } else {
      reach = (radius ?? 24) * (0.5 + 0.5 * t);
      centre = box.center;
    }
    final light = color.withValues(alpha: color.a * _light.value);
    canvas.drawCircle(
      centre,
      reach,
      Paint()
        ..shader = RadialGradient(
          colors: [light, light.withValues(alpha: light.a * 0.7), light.withValues(alpha: 0)],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: centre, radius: reach)),
    );
    canvas.restore();
  }

  static RRect _pane(Rect box) {
    // A row across the page. Anything narrower lies in a card, whose own
    // corners shape the light.
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    if (box.width < view.physicalSize.width / view.devicePixelRatio - 1) return RRect.fromRectXY(box, 0, 0);
    const inset = 8.0;
    return RRect.fromRectAndRadius(Rect.fromLTRB(box.left + inset, box.top + 2, box.right - inset, box.bottom - 2), const Radius.circular(16));
  }
}

class _WaterInkFactory extends InteractiveInkFeatureFactory {
  const _WaterInkFactory();

  @override
  InteractiveInkFeature create({
    required MaterialInkController controller,
    required RenderBox referenceBox,
    required Offset position,
    required Color color,
    required TextDirection textDirection,
    bool containedInkWell = false,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    ShapeBorder? customBorder,
    double? radius,
    VoidCallback? onRemoved,
  }) => WaterInk(
    controller: controller,
    referenceBox: referenceBox,
    color: color,
    position: position,
    contained: containedInkWell,
    bounds: rectCallback,
    radius: radius,
    shape: customBorder ?? (borderRadius == null || borderRadius == BorderRadius.zero ? null : RoundedRectangleBorder(borderRadius: borderRadius)),
    onRemoved: onRemoved,
  );
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/analytics.dart';
import 'motion.dart';
import 'widgets.dart';

/// Rounds a chart ceiling up to a readable step (1, 2, 2.5, 5 × 10ⁿ) per gridline.
double niceMax(double v, {int lines = 3}) {
  if (v <= 0) return 1;
  final raw = v / lines;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final step = [1, 2, 2.5, 5, 10].map((s) => s * mag).firstWhere((s) => s >= raw, orElse: () => 20 * mag);
  return step * lines;
}

Duration _anim(BuildContext c) => MediaQuery.disableAnimationsOf(c) ? Duration.zero : const Duration(milliseconds: 380);

int? _ticked;

/// A light tap in the hand for each new point the finger passes.
void _tick(int? index) {
  if (index != null && index != _ticked) HapticFeedback.selectionClick();
  _ticked = index;
}

Color _tipBg(Palette p) => p.toast;
const _tipTitle = TextStyle(fontFamily: 'Inter', fontSize: 12, color: Color(0xFFB9BDB1), fontWeight: FontWeight.w500);
const _tipValue = TextStyle(
    fontFamily: 'Inter', fontSize: 14, color: Color(0xFFF4F5EF), fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]);

FlTitlesData _titles(BuildContext context, {required List<String> bottom, required double interval, bool right = true}) {
  final style = context.text.labelSmall!;
  // Large system text may grow the axis labels by half; the axis makes room for them.
  final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
  final grow = scaler.scale(style.fontSize!) / style.fontSize!;
  Widget label(String t) => Text(t, style: style, textScaler: scaler, maxLines: 1, softWrap: false);
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: right,
        reservedSize: 8 + 36 * grow,
        interval: interval,
        getTitlesWidget: (v, meta) => v == 0 || v > meta.max
            ? const SizedBox.shrink()
            : SideTitleWidget(meta: meta, space: 8, child: label(fmt.compactBare(v * 100))),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 8 + 18 * grow,
        interval: 1,
        getTitlesWidget: (v, meta) {
          final i = v.round();
          if (i != v || i < 0 || i >= bottom.length || bottom[i].isEmpty) return const SizedBox.shrink();
          return SideTitleWidget(meta: meta, space: 8, child: label(bottom[i]));
        },
      ),
    ),
  );
}

FlGridData _grid(Palette p, double interval) => FlGridData(
      drawVerticalLine: false,
      horizontalInterval: interval,
      getDrawingHorizontalLine: (_) => FlLine(color: p.hairline, strokeWidth: 1, dashArray: const [3, 4]),
    );

/// Single-series bar chart. Values are minor units; tap a bar for its exact amount.
class Bars extends StatelessWidget {
  const Bars({
    super.key,
    required this.values,
    required this.axisLabels,
    required this.tipTitles,
    this.highlight,
    this.futureFrom,
    this.height = 180,
    this.axis = true,
  });

  /// Show the value axis; off for compact sparklines.
  final bool axis;

  final List<int> values;
  final List<String> axisLabels;
  final List<String> tipTitles;

  /// Bar drawn in full accent; others are softened when set.
  final int? highlight;

  /// Bars from this index on are days that haven't happened yet.
  final int? futureFrom;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = values.fold(0, math.max) / 100;
    final maxY = axis ? niceMax(top) : math.max(1.0, top * 1.04);
    final interval = maxY / 3;
    final width = (MediaQuery.sizeOf(context).width - 2 * gutter - (axis ? 52 : 40)) / values.length;
    final barW = (width * 0.62).clamp(3.0, 22.0);
    return Semantics(
      label: 'Bar chart. ${[for (var i = 0; i < values.length; i++) if (values[i] > 0) '${tipTitles[i]}: ${fmt.money(values[i])}'].join('; ')}',
      child: SizedBox(
        height: height,
        child: Reveal(duration: const Duration(milliseconds: 700), builder: (context, t) => BarChart(
          duration: t < 1 ? Duration.zero : _anim(context),
          BarChartData(
            maxY: maxY,
            alignment: BarChartAlignment.spaceBetween,
            gridData: axis ? _grid(p, interval) : const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: _titles(context, bottom: axisLabels, interval: interval, right: axis),
            barTouchData: BarTouchData(
              touchCallback: (_, r) => _tick(r?.spot?.touchedBarGroupIndex),
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => _tipBg(p),
                tooltipBorderRadius: BorderRadius.circular(10),
                tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItem: (g, _, _, _) => BarTooltipItem(
                  '${tipTitles[g.x]}\n',
                  _tipTitle,
                  children: [TextSpan(text: fmt.money(values[g.x]), style: _tipValue)],
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < values.length; i++)
                BarChartGroupData(x: i, barRods: [
                  BarChartRodData(
                    toY: values[i] / 100 * waveAt(t, i, values.length),
                    width: barW,
                    // Lit from the top; the bar that matters burns at full strength.
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: futureFrom != null && i >= futureFrom!
                          ? [p.chartMuted, p.chartMuted]
                          : highlight != null && i != highlight
                              ? [p.chart.withValues(alpha: 0.3), p.chart.withValues(alpha: 0.75)]
                              : [p.chart, p.chart2],
                    ),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(math.min(4, barW / 2))),
                  ),
                ]),
            ],
          ),
        )),
      ),
    );
  }
}

/// The first [t] of a line: it is drawn from left to right, not raised as a whole.
List<FlSpot> _drawn(List<int> values, double t) {
  final end = (values.length - 1) * t.clamp(0.0, 1.0), whole = end.floor();
  return [
    for (var i = 0; i <= whole; i++) FlSpot(i.toDouble(), values[i] / 100),
    if (end > whole) FlSpot(end, ui.lerpDouble(values[whole], values[whole + 1], end - whole)! / 100),
  ];
}

class LineSeries {
  const LineSeries(this.name, this.values, this.color);
  final String name;
  final List<int> values;
  final Color color;
}

/// One or more lines over the same x axis. A single series gets a soft fill.
class Lines extends StatelessWidget {
  const Lines({super.key, required this.series, required this.axisLabels, required this.tipTitles, this.height = 190});
  final List<LineSeries> series;
  final List<String> axisLabels;
  final List<String> tipTitles;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxY = niceMax(series.expand((s) => s.values).fold(0, math.max) / 100);
    final interval = maxY / 3;
    final single = series.length == 1;
    final n = series.first.values.length;
    return Semantics(
      label: 'Line chart of ${series.map((s) => s.name).join(', ')} over ${tipTitles.first} to ${tipTitles.last}.',
      child: SizedBox(
        height: height,
        child: Reveal(duration: const Duration(milliseconds: 1500), curve: Curves.easeInOutCubic, builder: (context, t) => LineChart(
          duration: t < 1 ? Duration.zero : _anim(context),
          LineChartData(
            minY: 0,
            maxY: maxY,
            minX: 0,
            maxX: math.max(1, n - 1).toDouble(),
            gridData: _grid(p, interval),
            borderData: FlBorderData(show: false),
            titlesData: _titles(context, bottom: axisLabels, interval: interval),
            lineTouchData: LineTouchData(
              touchCallback: (_, r) => _tick(r?.lineBarSpots?.firstOrNull?.spotIndex),
              getTouchedSpotIndicator: (bar, idx) => [
                for (final _ in idx)
                  TouchedSpotIndicatorData(
                    FlLine(color: p.textFaint.withValues(alpha: 0.5), strokeWidth: 1),
                    FlDotData(
                      getDotPainter: (_, _, b, _) => FlDotCirclePainter(radius: 4, color: b.color ?? p.chart, strokeWidth: 2, strokeColor: p.bg),
                    ),
                  ),
              ],
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => _tipBg(p),
                tooltipBorderRadius: BorderRadius.circular(10),
                tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItems: (spots) => [
                  for (final (i, s) in spots.indexed)
                    LineTooltipItem(
                      i == 0 ? '${tipTitles[s.x.round()]}\n' : '',
                      _tipTitle,
                      textAlign: TextAlign.left,
                      children: [
                        TextSpan(
                          text: single
                              ? fmt.money(series[s.barIndex].values[s.x.round()])
                              : '${series[s.barIndex].name}  ${fmt.money(series[s.barIndex].values[s.x.round()])}',
                          style: _tipValue.copyWith(fontSize: single ? 14 : 13),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            lineBarsData: [
              for (final s in series)
                LineChartBarData(
                  spots: _drawn(s.values, t),
                  isCurved: true,
                  curveSmoothness: 0.22,
                  preventCurveOverShooting: true,
                  color: single ? null : s.color,
                  gradient: single ? LinearGradient(colors: [s.color, p.chart2]) : null,
                  shadow: single && p.scene != null ? Shadow(color: s.color.withValues(alpha: 0.7), blurRadius: 10) : const Shadow(color: Colors.transparent),
                  barWidth: single ? 2.6 : 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    checkToShowDot: (spot, bar) => n <= 12 || (single && spot == bar.spots.last),
                    // The newest point leads the line while it is drawn, and stays lit.
                    getDotPainter: (spot, _, bar, _) => single && spot == bar.spots.last
                        ? FlDotCirclePainter(radius: 4, color: p.chart2, strokeWidth: 5, strokeColor: p.chart2.withValues(alpha: 0.25))
                        : FlDotCirclePainter(radius: 2.5, color: s.color, strokeWidth: 0),
                  ),
                  belowBarData: BarAreaData(
                    show: single,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [s.color.withValues(alpha: p.dark ? 0.22 : 0.18), s.color.withValues(alpha: 0)],
                    ),
                  ),
                ),
            ],
          ),
        )),
      ),
    );
  }
}

/// The month's spending as one bar divided by category, with the biggest
/// three named below. Everything else is one grey part.
class CategorySplit extends StatelessWidget {
  const CategorySplit({super.key, required this.totals, required this.categoryOf, this.filled = 1});
  final List<CategoryTotal> totals;
  final Category Function(String id) categoryOf;

  /// 0..1 of the bar taken by [totals]; the rest is what is left of a budget.
  final double filled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Rounded over all categories, so a category reads the same everywhere.
    final all = wholePercents([for (final c in totals) c.share]);
    // Shares that round to 0% say nothing here.
    final top = [for (final (i, c) in totals.take(3).indexed) if (all[i] > 0) c];
    final rest = 1 - top.fold<double>(0, (s, c) => s + c.share);
    final restPercent = 100 - all.take(top.length).fold<int>(0, (a, b) => a + b);
    final parts = [
      for (final c in top) (categoryOf(c.categoryId).name, c.share, Color(categoryOf(c.categoryId).color)),
      if (restPercent > 0) ('Rest', rest, p.textFaint.withValues(alpha: 0.45)),
    ];
    final percents = [...all.take(top.length), restPercent];
    final empty = 1 - filled.clamp(0.0, 1.0);
    return Semantics(
      label: [for (final (i, x) in parts.indexed) '${x.$1} ${percents[i]}%'].join(', '),
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _FlowBar([
          for (final (_, share, color) in parts) (share * (1 - empty), color),
          if (empty > 0) (empty, p.hairline),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 14, runSpacing: 6, children: [
          for (final (i, (name, _, color)) in parts.indexed)
            Row(mainAxisSize: MainAxisSize.min, children: [
              CategoryDot(color, size: 7),
              const SizedBox(width: 6),
              Flexible(child: Text('$name ${percents[i]}%', style: context.text.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
        ]),
      ]),
    );
  }
}

/// A bar of coloured parts that fills from the left and, when the amounts
/// change, flows to the new widths instead of jumping.
class _FlowBar extends StatefulWidget {
  const _FlowBar(this.parts);

  /// Share of the width, 0..1, and colour.
  final List<(double, Color)> parts;

  @override
  State<_FlowBar> createState() => _FlowBarState();
}

class _FlowBarState extends State<_FlowBar> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  List<(double, Color)> _from = const [];

  List<(double, Color)> get _now {
    final t = flow.transform(_c.value), to = widget.parts;
    return [
      for (var i = 0; i < math.max(_from.length, to.length); i++)
        (
          ui.lerpDouble(i < _from.length ? _from[i].$1 : 0, i < to.length ? to[i].$1 : 0, t)!,
          Color.lerp(i < _from.length ? _from[i].$2 : to[i].$2, i < to.length ? to[i].$2 : _from[i].$2, t)!,
        ),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (stillMotion(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(_FlowBar old) {
    super.didUpdateWidget(old);
    if (listEquals(old.parts, widget.parts)) return;
    final t = flow.transform(_c.value), to = old.parts;
    _from = [
      for (var i = 0; i < math.max(_from.length, to.length); i++)
        (
          ui.lerpDouble(i < _from.length ? _from[i].$1 : 0, i < to.length ? to[i].$1 : 0, t)!,
          i < to.length ? to[i].$2 : _from[i].$2,
        ),
    ];
    stillMotion(context) ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(size: const Size(double.infinity, 8), painter: _FlowBarPainter(_now)),
    ),
  );
}

class _FlowBarPainter extends CustomPainter {
  const _FlowBarPainter(this.parts);
  final List<(double, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    var x = 0.0;
    for (final (i, (share, color)) in parts.indexed) {
      final w = share * size.width, gap = i == parts.length - 1 ? 0 : 2;
      // A sliver stays visible.
      if (w > 0.5) canvas.drawRect(Rect.fromLTWH(x, 0, math.max(w - gap, 1), size.height), Paint()..color = color);
      x += w;
    }
  }

  @override
  bool shouldRepaint(_FlowBarPainter old) => !listEquals(old.parts, parts);
}

/// Donut of category shares with a tappable legend. The centre shows the
/// total, or the touched category's amount.
class CategoryBreakdown extends StatefulWidget {
  const CategoryBreakdown({super.key, required this.totals, required this.categoryOf, this.maxRows = 6});
  final List<CategoryTotal> totals;
  final Category Function(String id) categoryOf;
  final int maxRows;

  @override
  State<CategoryBreakdown> createState() => _CategoryBreakdownState();
}

class _CategoryBreakdownState extends State<CategoryBreakdown> {
  /// Highlighted category, by id so it stays put when the data changes.
  String? _touched;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final totals = widget.totals;
    final sum = totals.fold<int>(0, (s, c) => s + c.total);
    final touched = totals.where((c) => c.categoryId == _touched).firstOrNull;
    final rows = _expanded ? totals : totals.take(widget.maxRows).toList();
    final percents = wholePercents([for (final c in totals) c.share]);
    return Column(children: [
      SizedBox(
        height: 200,
        child: Stack(alignment: Alignment.center, children: [
          Reveal(duration: const Duration(milliseconds: 1200), curve: flow, builder: (context, t) => PieChart(
            duration: t < 1 ? Duration.zero : _anim(context),
            PieChartData(
              startDegreeOffset: -90 - 120 * (1 - t),
              sectionsSpace: 2,
              centerSpaceRadius: 76,
              pieTouchData: PieTouchData(
                touchCallback: (event, r) {
                  if (!event.isInterestedForInteractions) return;
                  final i = r?.touchedSection?.touchedSectionIndex;
                  setState(() => _touched = i == null || i < 0 || i >= totals.length ? null : totals[i].categoryId);
                },
              ),
              sections: [
                for (final c in totals)
                  PieChartSectionData(
                    value: c.total.toDouble(),
                    color: Color(widget.categoryOf(c.categoryId).color)
                        .withValues(alpha: touched == null || touched == c ? 1 : 0.35),
                    radius: touched == c ? 22 : 15,
                    cornerRadius: 5,
                    showTitle: false,
                  ),
                if (t < 1) PieChartSectionData(value: sum * (1 / math.max(t, 0.02) - 1), color: Colors.transparent, radius: 15, showTitle: false),
              ],
            ),
          )),
          IgnorePointer(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 124,
                child: Text(touched == null ? 'Total' : widget.categoryOf(touched.categoryId).name,
                    style: context.text.labelMedium, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 2),
              SizedBox(width: 124, child: FitText(fmt.money(touched?.total ?? sum), style: context.text.titleLarge, alignment: Alignment.center)),
              if (touched != null) Text('${(touched.share * 100).toStringAsFixed(1)}%', style: context.text.labelSmall),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      for (final (i, c) in rows.indexed)
        InkWell(
          onTap: () => setState(() => _touched = touched == c ? null : c.categoryId),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Column(children: [
              Row(children: [
                CategoryDot(Color(widget.categoryOf(c.categoryId).color)),
                const SizedBox(width: 10),
                Expanded(child: Text(widget.categoryOf(c.categoryId).name, style: context.text.bodyMedium)),
                Text('${percents[i]}%', style: context.text.labelMedium),
                const SizedBox(width: 10),
                SizedBox(
                  width: 98,
                  child: FitText(fmt.money(c.total), style: context.text.bodyMedium!.copyWith(fontWeight: FontWeight.w500), alignment: Alignment.centerRight),
                ),
              ]),
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Meter(c.share, height: 3, color: Color(widget.categoryOf(c.categoryId).color).withValues(alpha: touched == null || touched == c ? 1 : 0.35)),
              ),
            ]),
          ),
        ),
      if (totals.length > widget.maxRows)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(_expanded ? 'Show fewer' : 'Show all ${totals.length} categories'),
          ),
        ),
    ]);
  }
}

/// Axis labels for a run of days: weekday initials for a week, sparse dates otherwise.
List<String> dayAxisLabels(List<DateTime> days) {
  if (days.length <= 7) return [for (final d in days) fmt.dayShort(d).substring(0, 3)];
  final step = days.length <= 31 ? 7 : (days.length / 5).ceil();
  return [
    for (final (i, d) in days.indexed)
      i % step == 0 ? (days.length <= 31 ? '${d.day}' : '${d.day} ${fmt.monthShort(d)}') : '',
  ];
}

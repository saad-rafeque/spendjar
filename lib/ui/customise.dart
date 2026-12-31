import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../services/native.dart';
import '../state/app_state.dart';
import 'motion.dart';
import 'settings.dart';
import 'widgets.dart';

Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => page));

/// The theme's own accent, or one of the user's.
class AccentPicker extends StatelessWidget {
  const AccentPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), p = context.palette, s = app.settings;
    return SizedBox(
      height: 60,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: gutter - 6),
        children: [
          for (final c in [null, ...accentColors])
            Builder(
              builder: (dot) => Semantics(
                button: true,
                selected: s.accent == c,
                label: c == null ? "The theme's own accent" : 'Accent colour ${accentColors.indexOf(c) + 1}',
                excludeSemantics: true,
                child: Squish(
                  scale: 0.86,
                  child: InkResponse(
                    radius: 26,
                    onTap: () => ThemeReveal.run(dot, () => app.updateSettings(s.copyWith(accent: () => c))),
                    child: SizedBox(
                      width: 48,
                      child: Center(
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: stillMotion(context) ? 0 : 360),
                          curve: drift,
                          width: s.accent == c ? 36 : 28,
                          height: s.accent == c ? 36 : 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c == null ? p.field : Color(c),
                            border: Border.all(color: s.accent == c ? p.text : p.hairline, width: s.accent == c ? 2 : 1),
                          ),
                          child: c == null ? Icon(LucideIcons.palette, size: 15, color: p.textMuted) : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A slider that follows the finger by itself and reports once, on release.
class _Fill extends StatefulWidget {
  const _Fill({required this.title, required this.value, required this.min, required this.onDone, this.onMove});
  final String title;

  /// How solid, 0..1. Shown the other way round, as how see-through.
  final double value;
  final double min;
  final ValueChanged<double> onDone;
  final ValueChanged<double>? onMove;

  @override
  State<_Fill> createState() => _FillState();
}

class _FillState extends State<_Fill> {
  double? _moving;

  @override
  Widget build(BuildContext context) {
    final p = context.palette, v = (_moving ?? widget.value).clamp(widget.min, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(widget.title, style: context.text.bodyLarge)),
          Text('${((1 - v) * 100).round()}%', style: context.text.labelMedium),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
            activeTrackColor: p.accent,
            thumbColor: p.accent,
            inactiveTrackColor: p.hairline,
            overlayColor: p.accent.withValues(alpha: 0.16),
          ),
          child: Slider(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            max: 1 - widget.min,
            value: 1 - v,
            semanticFormatterCallback: (x) => '${(x * 100).round()}% see-through',
            onChanged: (x) {
              setState(() => _moving = 1 - x);
              widget.onMove?.call(1 - x);
            },
            onChangeEnd: (x) {
              _moving = null;
              widget.onDone(1 - x);
            },
          ),
        ),
      ]),
    );
  }
}

class CardFillSlider extends StatelessWidget {
  const CardFillSlider({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return _Fill(title: 'See-through cards', value: context.palette.card.a, min: context.palette.scene == null ? 0.1 : 0.35, onDone: (v) => app.updateSettings(app.settings.copyWith(cardFill: v)));
  }
}

/// Order and choice of the cards on Home.
class HomeCardsScreen extends StatelessWidget {
  const HomeCardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), p = context.palette, s = app.settings;
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Home cards')),
        body: ReorderableListView(
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 40),
          buildDefaultDragHandles: false,
          header: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text('Hold the handle to move a card. Your total always stays on top.', style: context.text.bodySmall),
          ),
          proxyDecorator: (child, _, lift) => ScaleTransition(scale: lift.drive(Tween(begin: 1, end: 1.03)), child: child),
          onReorderItem: (from, to) {
            final cards = [...s.homeCards];
            cards.insert(to, cards.removeAt(from));
            app.updateSettings(s.copyWith(homeCards: cards));
          },
          children: [
            for (final (i, c) in s.homeCards.indexed)
              Padding(
                key: ValueKey(c),
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Row(children: [
                    ReorderableDragStartListener(
                      index: i,
                      child: Semantics(
                        container: true,
                        label: 'Move ${c.label}',
                        child: Padding(padding: const EdgeInsets.all(18), child: Icon(LucideIcons.gripVertical, size: 20, color: p.textFaint)),
                      ),
                    ),
                    Expanded(child: Text(c.label, style: context.text.bodyLarge)),
                    Semantics(
                      container: true,
                      label: 'Show ${c.label}',
                      child: Switch(
                        value: !s.hiddenCards.contains(c),
                        onChanged: (on) => app.updateSettings(s.copyWith(hiddenCards: on ? ({...s.hiddenCards}..remove(c)) : {...s.hiddenCards, c})),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Look of the home-screen widgets, with a small sample of the result.
class WidgetLookScreen extends StatefulWidget {
  const WidgetLookScreen({super.key});

  @override
  State<WidgetLookScreen> createState() => _WidgetLookScreenState();
}

class _WidgetLookScreenState extends State<WidgetLookScreen> {
  double? _fill;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), s = app.settings, own = s.widgetTheme, wallpaper = Native.wallpaperSeed.value;
    final look = Palette.of(own ?? s.colorTheme, Brightness.dark, wallpaper: wallpaper).tuned(own: own == null ? s.accent : null);
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Home-screen widgets')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 8), child: _Sample(look: look, fill: _fill ?? s.widgetFill)),
            _Fill(
              title: 'See-through',
              value: s.widgetFill,
              min: 0,
              onMove: (v) => setState(() => _fill = v),
              onDone: (v) {
                _fill = null;
                app.updateSettings(s.copyWith(widgetFill: v));
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Text('On a light wallpaper, choose less than 50% so the numbers stay easy to read.', style: context.text.bodySmall),
            ),
            const SectionLabel('Theme'),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: gutter),
              title: Text('Same as the app', style: context.text.bodyLarge),
              value: own == null,
              onChanged: (same) => app.updateSettings(s.copyWith(widgetTheme: () => same ? null : s.colorTheme)),
            ),
            ThemePicker(
              selected: own ?? s.colorTheme,
              wallpaper: wallpaper,
              onSelected: (_, t) => app.updateSettings(s.copyWith(widgetTheme: () => t)),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Text('Hold an empty spot on your home screen to add a SpendJar widget. Make it bigger and it shows more.', style: context.text.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}

/// A made-up widget over a made-up wallpaper.
class _Sample extends StatelessWidget {
  const _Sample({required this.look, required this.fill});
  final Palette look;
  final double fill;

  static const _bars = [0.35, 0.6, 0.45, 0.95, 0.5, 0.3, 0.7];

  @override
  Widget build(BuildContext context) {
    final glow = look.glow.isEmpty ? [look.card, look.bg] : look.glow;
    return ExcludeSemantics(
      child: Container(
        height: 170,
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B6EA8), Color(0xFF7A5BA6), Color(0xFFC9776B)]),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(fit: StackFit.expand, children: [
            Opacity(
              opacity: fill,
              child: look.scene == null
                  ? DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: glow)))
                  : Image.asset('assets/scenes/${look.scene}.webp', fit: BoxFit.cover, alignment: const Alignment(0, -0.75)),
            ),
            const ColoredBox(color: Color(0x47000000)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('This month', maxLines: 1, style: context.text.labelMedium!.copyWith(color: const Color(0xFFE2DEE3))),
                    const SizedBox(height: 4),
                    FitText('85,486', style: context.text.headlineMedium!.copyWith(color: Colors.white)),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (final (i, h) in _bars.indexed)
                      Expanded(
                        child: FractionallySizedBox(
                          heightFactor: h,
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: i == 3 ? [look.chart, look.chart2] : [look.chart.withValues(alpha: 0.4), look.chart.withValues(alpha: 0.85)],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

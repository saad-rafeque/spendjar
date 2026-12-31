import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifesync/core/theme.dart';
import 'package:lifesync/data/models.dart';

double _contrast(Color fg, Color bg) {
  final a = Color.alphaBlend(fg, bg).computeLuminance() + 0.05, b = bg.computeLuminance() + 0.05;
  return a > b ? a / b : b / a;
}

void main() {
  test('text in every theme meets WCAG AA (4.5:1)', () {
    for (final theme in ColorTheme.values) {
      for (final mode in Brightness.values) {
        final p = Palette.of(theme, mode, wallpaper: 0xFF9C6B30);
        final pairs = {
          'text': (p.text, p.bg), 'muted': (p.textMuted, p.bg), 'faint': (p.textFaint, p.bg), 'accentText': (p.accentText, p.bg), //
          'onAccent': (p.onAccent, p.accent), 'snackbar action': (buildTheme(p).snackBarTheme.actionTextColor!, p.toast), 'danger': (p.danger, p.bg), 'up': (p.up, p.bg), 'down': (p.down, p.bg),
          for (final (n, c) in [('card', Color.alphaBlend(p.card, p.bg)), ('sheet', Color.alphaBlend(p.sheet, p.bg))]) ...{
            '$n text': (p.text, c), '$n muted': (p.textMuted, c), '$n faint': (p.textFaint, c), '$n accentText': (p.accentText, c), //
            '$n danger': (p.danger, c), '$n up': (p.up, c), '$n down': (p.down, c),
          },
        };
        pairs.forEach((k, v) => expect(_contrast(v.$1, v.$2), greaterThanOrEqualTo(4.5), reason: '${theme.name} ${mode.name} $k'));
      }
    }
  });

  test('text on glass stays readable over every light behind it', () {
    for (final p in [Palette.darkGlass, Palette.lightGlass]) {
      for (final light in [p.bg, ...p.glow]) {
        for (final (name, pane) in [('page', light), ('card', Color.alphaBlend(p.card, light)), ('sheet', Color.alphaBlend(p.sheet, light))]) {
          for (final (i, c) in [p.text, p.textMuted, p.textFaint, p.accentText, p.danger, p.up, p.down].indexed) {
            expect(_contrast(c, pane), greaterThanOrEqualTo(4.5), reason: '${p.dark ? 'dark' : 'light'} $name colour $i on $light');
          }
        }
      }
    }
  });

  test('wallpaper theme falls back to the default without a phone colour', () {
    expect(Palette.of(ColorTheme.wallpaper, Brightness.dark), same(Palette.darkPalette));
  });

  test('any accent stays readable in every theme', () {
    for (final theme in ColorTheme.values) {
      for (final mode in Brightness.values) {
        for (final accent in accentColors) {
          final p = Palette.of(theme, mode).tuned(own: accent);
          for (final (name, fg, bg) in [('page', p.accentText, p.bg), ('card', p.accentText, Color.alphaBlend(p.card, p.bg)), ('button', p.onAccent, p.accent)]) {
            expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '${theme.name} ${mode.name} $name ${accent.toRadixString(16)}');
          }
        }
      }
    }
  });
}

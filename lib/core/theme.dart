import 'dart:ui';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../data/models.dart' show ColorTheme;

/// Semantic colour tokens. Components read these, never raw hex.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.glass,
    required this.glassStrong,
    required this.glassBorder,
    required this.glassHighlight,
    required this.hairline,
    required this.field,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.chart,
    required this.chartMuted,
    required this.danger,
    required this.up,
    required this.down,
    required this.glow,
    required this.glow2,
    required this.toast,
    required this.scheme,
    required this.dark,
  });

  final Color bg;

  /// Translucent fill for glass surfaces over the atmosphere.
  final Color glass;

  /// Denser glass for sheets and the nav bar, which sit over busy content.
  final Color glassStrong;
  final Color glassBorder;
  final Color glassHighlight;
  final Color hairline;
  final Color field;
  final Color text;
  final Color textMuted;
  final Color textFaint;

  /// Brand lime, used as a fill.
  final Color accent;
  final Color onAccent;

  /// Accent that meets 4.5:1 as text on [bg].
  final Color accentText;
  final Color chart;
  final Color chartMuted;
  final Color danger;

  /// Spending went up / down. Paired with arrows and signs, never colour alone.
  final Color up;
  final Color down;

  /// Atmosphere light source.
  final Color glow;

  /// Fainter second light, bottom left.
  final Color glow2;

  /// Background of snackbars and chart tooltips; always dark.
  final Color toast;

  /// Material colours for stock widgets (dialogs, pickers, menus).
  final ColorScheme scheme;
  final bool dark;

  static const darkPalette = Palette(
    bg: Color(0xFF0B0D0A),
    glass: Color(0x0FFFFFFF),
    glassStrong: Color(0xC2151812),
    glassBorder: Color(0x17FFFFFF),
    glassHighlight: Color(0x1AFFFFFF),
    hairline: Color(0x12FFFFFF),
    field: Color(0x0DFFFFFF),
    text: Color(0xFFF1F2EC),
    textMuted: Color(0xFFA0A598),
    textFaint: Color(0xFF7F8479),
    accent: Color(0xFFC5E063),
    onAccent: Color(0xFF141710),
    accentText: Color(0xFFC5E063),
    chart: Color(0xFFC5E063),
    chartMuted: Color(0x2EC5E063),
    danger: Color(0xFFE58A7A),
    up: Color(0xFFE2A882),
    down: Color(0xFFA3CFA5),
    glow: Color(0xFFC5E063),
    glow2: Color(0xFF5F8A7A),
    toast: Color(0xFF262A22),
    scheme: ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFC5E063),
      onPrimary: Color(0xFF141710),
      secondary: Color(0xFFC5E063),
      onSecondary: Color(0xFF141710),
      error: Color(0xFFE58A7A),
      onError: Color(0xFF141710),
      surface: Color(0xFF161914),
      onSurface: Color(0xFFF1F2EC),
      onSurfaceVariant: Color(0xFFA0A598),
      outline: Color(0x12FFFFFF),
      outlineVariant: Color(0x12FFFFFF),
      surfaceContainerHighest: Color(0xFF22261F),
      surfaceContainerHigh: Color(0xFF1D201A),
      surfaceContainer: Color(0xFF191C16),
    ),
    dark: true,
  );

  static const lightPalette = Palette(
    bg: Color(0xFFF2F3ED),
    glass: Color(0x9EFFFFFF),
    glassStrong: Color(0xE6F9FAF5),
    glassBorder: Color(0x12000000),
    glassHighlight: Color(0xCCFFFFFF),
    hairline: Color(0x14000000),
    field: Color(0x0A000000),
    text: Color(0xFF14160F),
    textMuted: Color(0xFF575C51),
    textFaint: Color(0xFF6B7065),
    accent: Color(0xFFC5E063),
    onAccent: Color(0xFF141710),
    accentText: Color(0xFF4D640C),
    chart: Color(0xFF7D9A26),
    chartMuted: Color(0x337D9A26),
    danger: Color(0xFFB0412C),
    up: Color(0xFFA0522A),
    down: Color(0xFF3B7543),
    glow: Color(0xFFC5E063),
    glow2: Color(0xFF9FC2B4),
    toast: Color(0xFF1E211B),
    scheme: ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF4D640C),
      onPrimary: Colors.white,
      secondary: Color(0xFFC5E063),
      onSecondary: Color(0xFF141710),
      error: Color(0xFFB0412C),
      onError: Colors.white,
      surface: Color(0xFFFAFBF6),
      onSurface: Color(0xFF14160F),
      onSurfaceVariant: Color(0xFF575C51),
      outline: Color(0x14000000),
      outlineVariant: Color(0x14000000),
      surfaceContainerHighest: Color(0xFFE8EAE2),
      surfaceContainerHigh: Color(0xFFEEF0E8),
      surfaceContainer: Color(0xFFF3F4EE),
    ),
    dark: false,
  );

  /// A Material 3 palette generated from one colour. Same roles as the lime
  /// palettes: a bright fill with dark text on it in both modes.
  factory Palette.fromSeed(Color seed, Brightness brightness) {
    final s = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final dark = brightness == Brightness.dark;
    final base = dark ? darkPalette : lightPalette;
    final bg = dark ? s.surfaceContainerLowest : s.surfaceContainerLow;
    return Palette(
      bg: bg,
      glass: base.glass,
      glassStrong: s.surfaceContainer.withValues(alpha: dark ? 0.8 : 0.9),
      glassBorder: base.glassBorder,
      glassHighlight: base.glassHighlight,
      hairline: base.hairline,
      field: base.field,
      text: s.onSurface,
      textMuted: s.onSurfaceVariant,
      textFaint: Color.lerp(s.onSurfaceVariant, s.outline, dark ? 0.6 : 0.4)!,
      accent: s.primaryFixedDim,
      onAccent: s.onPrimaryFixed,
      accentText: s.primary,
      chart: dark ? s.primary : Color.lerp(s.primary, s.primaryFixedDim, 0.25)!,
      chartMuted: s.primary.withValues(alpha: 0.2),
      danger: s.error,
      up: base.up,
      down: base.down,
      glow: s.primaryFixedDim,
      glow2: s.tertiary,
      toast: dark ? s.surfaceContainerHighest : s.inverseSurface,
      scheme: s,
      dark: dark,
    );
  }

  /// [wallpaper] is the phone's own colour, when it has one. Without it the
  /// wallpaper theme looks like the default.
  factory Palette.of(ColorTheme theme, Brightness brightness, {int? wallpaper}) {
    final seed = theme == ColorTheme.wallpaper ? wallpaper : theme.seed;
    if (theme == ColorTheme.lime || seed == null) return brightness == Brightness.dark ? darkPalette : lightPalette;
    return Palette.fromSeed(Color(seed), brightness);
  }

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PaletteX on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

const _tabular = [FontFeature.tabularFigures()];

/// Status and navigation bar icons that stay visible on [Palette.bg].
SystemUiOverlayStyle overlayStyle(Palette p) => (p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    );

ThemeData buildTheme(Palette p) {
  TextStyle s(double size, FontWeight w, {double ls = 0, double h = 1.35, Color? c, bool tabular = true}) => TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: w,
        letterSpacing: ls,
        height: h,
        color: c ?? p.text,
        fontFeatures: tabular ? _tabular : null,
      );

  final text = TextTheme(
    displaySmall: s(36, FontWeight.w600, ls: -1.2, h: 1.1),
    headlineMedium: s(28, FontWeight.w600, ls: -0.7, h: 1.15),
    headlineSmall: s(22, FontWeight.w600, ls: -0.4, h: 1.2),
    titleLarge: s(18, FontWeight.w600, ls: -0.2),
    titleMedium: s(16, FontWeight.w600, ls: -0.1),
    titleSmall: s(14, FontWeight.w600),
    bodyLarge: s(16, FontWeight.w400, h: 1.5),
    bodyMedium: s(14, FontWeight.w400, h: 1.45, tabular: false),
    bodySmall: s(13, FontWeight.w400, c: p.textMuted, tabular: false),
    labelLarge: s(15, FontWeight.w600),
    labelMedium: s(13, FontWeight.w500, c: p.textMuted),
    labelSmall: s(12, FontWeight.w500, ls: 0.2, c: p.textFaint, tabular: false),
  );

  final scheme = p.scheme;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Inter',
    textTheme: text,
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: p.text,
      systemOverlayStyle: overlayStyle(p),
      titleTextStyle: text.titleMedium,
      centerTitle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.field,
      hintStyle: text.bodyLarge!.copyWith(color: p.textFaint),
      labelStyle: text.labelMedium,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.hairline)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.hairline)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.accentText, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        minimumSize: const Size.fromHeight(54),
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accentText,
        textStyle: text.labelLarge!.copyWith(fontSize: 14),
        minimumSize: const Size(48, 44),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : null),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.hairline),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.toast,
      contentTextStyle: text.bodyMedium!.copyWith(color: const Color(0xFFF1F2EC)),
      actionTextColor: p.accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium!.copyWith(color: p.textMuted),
    ),
    timePickerTheme: TimePickerThemeData(backgroundColor: scheme.surface),
    datePickerTheme: DatePickerThemeData(backgroundColor: scheme.surface),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

/// Frosted surface. Reserved for a few layers: the month summary, the nav
/// bar, sheets and floating controls. Lists and text stay unboxed.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
    this.strong = false,
    this.borderRadius,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool strong;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = borderRadius ?? BorderRadius.circular(radius);
    final fill = strong ? p.glassStrong : p.glass;
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: p.glassBorder),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.alphaBlend(p.glassHighlight.withValues(alpha: p.glassHighlight.a * 0.6), fill), fill],
              stops: const [0, 0.45],
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// The background "light" that glass refracts: two very wide, very faint
/// washes, so the page has depth without visible shapes.
class Atmosphere extends StatelessWidget {
  const Atmosphere({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.bg),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.9, -1.05),
            radius: 1.25,
            colors: [p.glow.withValues(alpha: p.dark ? 0.11 : 0.22), p.glow.withValues(alpha: 0)],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-1.1, 0.75),
              radius: 1.1,
              colors: [
                p.glow2.withValues(alpha: p.dark ? 0.07 : 0.16),
                const Color(0x00000000),
              ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Room left at the bottom of scrolling tabs so the last row clears the nav
/// bar (part of the bottom padding there) and the + button above it.
double navClearance(BuildContext context) => MediaQuery.paddingOf(context).bottom + 58 + 16 + 12;

/// Standard horizontal page gutter.
const gutter = 20.0;

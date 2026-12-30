import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../data/models.dart' show ColorTheme;
import '../ui/motion.dart' show StackTransitions;

/// Semantic colour tokens. Components read these, never raw hex.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.card,
    required this.sheet,
    required this.cardBorder,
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
    required this.hero,
    required this.onHero,
    required this.trim,
    required this.scheme,
    required this.dark,
  });

  final Color bg;

  /// Fill of cards.
  final Color card;

  /// Fill of sheets and the nav bar, which sit over other content.
  final Color sheet;
  final Color cardBorder;
  final Color hairline;
  final Color field;
  final Color text;
  final Color textMuted;
  final Color textFaint;

  /// Brand colour, used as a fill.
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

  /// Decorative colours.
  final Color glow;

  final Color glow2;

  /// Background of snackbars and chart tooltips; always dark.
  final Color toast;

  /// Bold block of colour behind page titles and the month's total. Always
  /// dark enough for white status bar icons.
  final Color hero;
  final Color onHero;

  /// The painted border along the bottom of [hero], repeating.
  final List<Color> trim;

  /// Material colours for stock widgets (dialogs, pickers, menus).
  final ColorScheme scheme;
  final bool dark;

  static const darkPalette = Palette(
    bg: Color(0xFF0A1B1E),
    card: Color(0xFF12292D),
    sheet: Color(0xFF16343A),
    cardBorder: Color(0x00000000),
    hairline: Color(0x1AFFF3DC),
    field: Color(0x14FFF3DC),
    text: Color(0xFFFFF6E6),
    textMuted: Color(0xFFA9BFBE),
    textFaint: Color(0xFF86A09F),
    accent: Color(0xFFFFB627),
    onAccent: Color(0xFF2B1A00),
    accentText: Color(0xFFFFC451),
    chart: Color(0xFFFFB627),
    chartMuted: Color(0x33FFB627),
    danger: Color(0xFFFF8C7E),
    up: Color(0xFFFFA58A),
    down: Color(0xFF7FDDB0),
    glow: Color(0xFFFFB627),
    glow2: Color(0xFF2FA6A0),
    toast: Color(0xFF24474D),
    hero: Color(0xFF0F5E63),
    onHero: Color(0xFFFFF6E6),
    trim: [Color(0xFFFFB627), Color(0xFFFF6B5E), Color(0xFFFFF0D2), Color(0xFF58C7E0)],
    scheme: ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFFFB627),
      onPrimary: Color(0xFF2B1A00),
      secondary: Color(0xFFFFB627),
      onSecondary: Color(0xFF2B1A00),
      error: Color(0xFFFF8C7E),
      onError: Color(0xFF2B0A05),
      surface: Color(0xFF16343A),
      onSurface: Color(0xFFFFF6E6),
      onSurfaceVariant: Color(0xFFA9BFBE),
      outline: Color(0x1AFFF3DC),
      outlineVariant: Color(0x1AFFF3DC),
      surfaceContainerHighest: Color(0xFF24474D),
      surfaceContainerHigh: Color(0xFF1C3D43),
      surfaceContainer: Color(0xFF16343A),
    ),
    dark: true,
  );

  static const lightPalette = Palette(
    bg: Color(0xFFE6F2F0),
    card: Color(0xFFFFFFFF),
    sheet: Color(0xFFFAFEFD),
    cardBorder: Color(0x00000000),
    hairline: Color(0x1A0B3B3F),
    field: Color(0x120B3B3F),
    text: Color(0xFF0C2A2D),
    textMuted: Color(0xFF45605F),
    textFaint: Color(0xFF587170),
    accent: Color(0xFFFFB627),
    onAccent: Color(0xFF2B1A00),
    accentText: Color(0xFF0B5F64),
    chart: Color(0xFFD97B00),
    chartMuted: Color(0x33D97B00),
    danger: Color(0xFFB3321F),
    up: Color(0xFFA94410),
    down: Color(0xFF0B6E45),
    glow: Color(0xFFFFB627),
    glow2: Color(0xFF2FA6A0),
    toast: Color(0xFF12393D),
    hero: Color(0xFF0F6469),
    onHero: Color(0xFFFFF9EE),
    trim: [Color(0xFFFFB627), Color(0xFFFF6B5E), Color(0xFFFFE3A8), Color(0xFF58C7E0)],
    scheme: ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF0B5F64),
      onPrimary: Colors.white,
      secondary: Color(0xFFFFB627),
      onSecondary: Color(0xFF2B1A00),
      error: Color(0xFFB3321F),
      onError: Colors.white,
      surface: Color(0xFFFAFEFD),
      onSurface: Color(0xFF0C2A2D),
      onSurfaceVariant: Color(0xFF45605F),
      outline: Color(0x1A0B3B3F),
      outlineVariant: Color(0x1A0B3B3F),
      surfaceContainerHighest: Color(0xFFD3E6E3),
      surfaceContainerHigh: Color(0xFFDDEDEA),
      surfaceContainer: Color(0xFFE6F2F0),
    ),
    dark: false,
  );

  /// A Material 3 palette generated from one colour. Same roles as the
  /// default palettes: a bright fill with dark text on it in both modes.
  factory Palette.fromSeed(Color seed, Brightness brightness) {
    final s = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final dark = brightness == Brightness.dark;
    final base = dark ? darkPalette : lightPalette;
    final bg = dark ? s.surfaceContainerLowest : s.surfaceContainerLow;
    return Palette(
      bg: bg,
      card: dark ? s.surfaceContainer : s.surfaceContainerLowest,
      sheet: dark ? s.surfaceContainerHigh : s.surfaceContainerLowest,
      cardBorder: base.cardBorder,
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
      hero: dark ? s.primaryContainer : s.primary,
      onHero: dark ? s.onPrimaryContainer : s.onPrimary,
      trim: [s.primaryFixedDim, s.tertiaryFixedDim, s.primaryFixed, s.tertiary],
      scheme: s,
      dark: dark,
    );
  }

  /// [wallpaper] is the phone's own colour, when it has one. Without it the
  /// wallpaper theme looks like the default.
  factory Palette.of(ColorTheme theme, Brightness brightness, {int? wallpaper}) {
    final seed = theme == ColorTheme.wallpaper ? wallpaper : theme.seed;
    if (theme == ColorTheme.marigold || seed == null) return brightness == Brightness.dark ? darkPalette : lightPalette;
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

/// Status bar icons for [Palette.hero], which every page has at its top, and
/// navigation bar icons for [Palette.bg].
SystemUiOverlayStyle overlayStyle(Palette p) => SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: p.dark ? Brightness.light : Brightness.dark,
    );

ThemeData buildTheme(Palette p) {
  TextStyle s(double size, FontWeight w, {double ls = 0, double h = 1.35, Color? c, bool tabular = true, String font = 'Inter'}) => TextStyle(
        fontFamily: font,
        leadingDistribution: TextLeadingDistribution.even,
        fontSize: size,
        fontWeight: w,
        letterSpacing: ls,
        height: h,
        color: c ?? p.text,
        fontFeatures: tabular ? _tabular : null,
      );

  final text = TextTheme(
    displaySmall: s(42, FontWeight.w800, ls: -0.8, h: 1.05, font: 'Baloo'),
    headlineMedium: s(32, FontWeight.w800, ls: -0.4, h: 1.1, font: 'Baloo'),
    headlineSmall: s(24, FontWeight.w700, ls: -0.2, h: 1.15, font: 'Baloo'),
    titleLarge: s(21, FontWeight.w700, h: 1.2, font: 'Baloo'),
    titleMedium: s(18, FontWeight.w700, h: 1.25, font: 'Baloo'),
    titleSmall: s(16, FontWeight.w700, h: 1.25, font: 'Baloo'),
    bodyLarge: s(16, FontWeight.w400, h: 1.5),
    bodyMedium: s(14, FontWeight.w400, h: 1.45, tabular: false),
    bodySmall: s(13, FontWeight.w400, c: p.textMuted, tabular: false),
    labelLarge: s(16, FontWeight.w700, h: 1.25, font: 'Baloo'),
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
      backgroundColor: p.hero,
      surfaceTintColor: Colors.transparent,
      shape: ScallopBorder(trim: p.trim),
      toolbarHeight: 84, // 24 of it is the border
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: p.onHero,
      systemOverlayStyle: overlayStyle(p),
      titleTextStyle: text.titleLarge!.copyWith(color: p.onHero),
      centerTitle: false,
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
        minimumSize: const Size.fromHeight(56),
        textStyle: text.labelLarge,
        shape: const StadiumBorder(),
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
      TargetPlatform.android: StackTransitions(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

/// A solid rounded card. [strong] is for layers that sit over other content.
class Panel extends StatelessWidget {
  const Panel({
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
    // Material, so ink from rows inside stays inside the rounded corners.
    return Material(
      color: strong ? p.sheet : p.card,
      borderRadius: borderRadius ?? BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Page background.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: context.palette.bg, child: child);
}

/// Bottom edge of the header: scallops with a painted border, like the trim
/// on a decorated truck.
class ScallopBorder extends ShapeBorder {
  const ScallopBorder({this.trim = const [], this.width = 26, this.depth = 11});

  /// Colours of the border: a line in the first one, and one bead per scallop.
  final List<Color> trim;
  final double width;
  final double depth;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.only(bottom: depth);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final n = (rect.width / width).round().clamp(1, 200), w = rect.width / n, y = rect.bottom - depth;
    final path = Path()
      ..moveTo(rect.left, rect.top)
      ..lineTo(rect.right, rect.top)
      ..lineTo(rect.right, y);
    for (var i = n; i > 0; i--) {
      path.arcToPoint(Offset(rect.left + (i - 1) * w, y), radius: Radius.elliptical(w / 2, depth), clockwise: true);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (trim.isEmpty) return;
    final n = (rect.width / width).round().clamp(1, 200), w = rect.width / n, y = rect.bottom - depth;
    canvas.drawRect(Rect.fromLTWH(rect.left, y - 11, rect.width, 2), Paint()..color = trim.first);
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(Offset(rect.left + (i + 0.5) * w, y + 1), 4.2, Paint()..color = trim[i % trim.length]);
    }
  }

  @override
  ShapeBorder scale(double t) => ScallopBorder(trim: trim, width: width * t, depth: depth * t);
}

/// The coloured block at the top of a page, with its scalloped, trimmed edge.
class HeroHeader extends StatelessWidget {
  const HeroHeader({super.key, required this.child});
  final Widget child;

  /// Height of the painted border.
  static const edge = 24.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: ShapeDecoration(color: p.hero, shape: ScallopBorder(trim: p.trim)),
      child: Padding(padding: const EdgeInsets.only(bottom: edge), child: child),
    );
  }
}

/// Header of a tab: its title, and anything that belongs right under it.
class TabHeader extends StatelessWidget {
  const TabHeader(this.title, {super.key, this.child});
  final String title;
  final Widget? child;

  @override
  Widget build(BuildContext context) => HeroHeader(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          header: true,
          child: Text(title, style: context.text.headlineMedium!.copyWith(color: context.palette.onHero)),
        ),
        if (child != null) ...[const SizedBox(height: 12), child!],
      ]),
    ),
  );
}

/// Room left at the bottom of scrolling tabs so the last row clears the nav
/// bar (part of the bottom padding there) and the + button above it.
double navClearance(BuildContext context) => MediaQuery.paddingOf(context).bottom + 66 + 16 + 12;

/// Standard horizontal page gutter.
const gutter = 20.0;

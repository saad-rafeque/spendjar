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
    required this.toast,
    required this.scheme,
    required this.dark,
  });

  final Color bg;

  /// Fill of cards.
  final Color card;

  /// Fill of sheets and the nav bar.
  final Color sheet;
  final Color cardBorder;
  final Color hairline;
  final Color field;
  final Color text;
  final Color textMuted;
  final Color textFaint;

  /// Main buttons and the selected choice, used as a fill.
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

  /// Background of snackbars and chart tooltips; always dark.
  final Color toast;

  /// Material colours for stock widgets (dialogs, pickers, menus).
  final ColorScheme scheme;
  final bool dark;

  static const darkPalette = Palette(
    bg: Color(0xFF0D0F10),
    card: Color(0xFF15181A),
    sheet: Color(0xFF181B1D),
    cardBorder: Color(0x17FFFFFF),
    hairline: Color(0x17FFFFFF),
    field: Color(0x0FFFFFFF),
    text: Color(0xFFF1F3F3),
    textMuted: Color(0xFFA2A9AB),
    textFaint: Color(0xFF838B8D),
    accent: Color(0xFFF1F3F3),
    onAccent: Color(0xFF14181A),
    accentText: Color(0xFF74C7A9),
    chart: Color(0xFF5DB596),
    chartMuted: Color(0x265DB596),
    danger: Color(0xFFF0897B),
    up: Color(0xFFE3A98A),
    down: Color(0xFF74C7A9),
    toast: Color(0xFF2A2F31),
    scheme: ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFF1F3F3),
      onPrimary: Color(0xFF14181A),
      secondary: Color(0xFF5DB596),
      onSecondary: Color(0xFF0D0F10),
      error: Color(0xFFF0897B),
      onError: Color(0xFF0D0F10),
      surface: Color(0xFF181B1D),
      onSurface: Color(0xFFF1F3F3),
      onSurfaceVariant: Color(0xFFA2A9AB),
      outline: Color(0x17FFFFFF),
      outlineVariant: Color(0x17FFFFFF),
      surfaceContainerHighest: Color(0xFF262B2D),
      surfaceContainerHigh: Color(0xFF15181A),
      surfaceContainer: Color(0xFF15181A),
    ),
    dark: true,
  );

  static const lightPalette = Palette(
    bg: Color(0xFFFBFBFA),
    card: Color(0xFFFFFFFF),
    sheet: Color(0xFFFFFFFF),
    cardBorder: Color(0x1414181A),
    hairline: Color(0x1414181A),
    field: Color(0x0A14181A),
    text: Color(0xFF14181A),
    textMuted: Color(0xFF555D60),
    textFaint: Color(0xFF697174),
    accent: Color(0xFF14181A),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFF0E6B50),
    chart: Color(0xFF1C7D61),
    chartMuted: Color(0x261C7D61),
    danger: Color(0xFFB3372A),
    up: Color(0xFF9A4B20),
    down: Color(0xFF0E6B50),
    toast: Color(0xFF1D2224),
    scheme: ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF14181A),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF1C7D61),
      onSecondary: Color(0xFFFBFBFA),
      error: Color(0xFFB3372A),
      onError: Color(0xFFFBFBFA),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF14181A),
      onSurfaceVariant: Color(0xFF555D60),
      outline: Color(0x1414181A),
      outlineVariant: Color(0x1414181A),
      surfaceContainerHighest: Color(0xFFE9EBEB),
      surfaceContainerHigh: Color(0xFFFFFFFF),
      surfaceContainer: Color(0xFFFFFFFF),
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
      card: dark ? s.surfaceContainerLow : s.surfaceContainerLowest,
      sheet: dark ? s.surfaceContainer : s.surfaceContainerLowest,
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
      toast: dark ? s.surfaceContainerHighest : s.inverseSurface,
      scheme: s,
      dark: dark,
    );
  }

  /// [wallpaper] is the phone's own colour, when it has one. Without it the
  /// wallpaper theme looks like the default.
  factory Palette.of(ColorTheme theme, Brightness brightness, {int? wallpaper}) {
    final seed = theme == ColorTheme.wallpaper ? wallpaper : theme.seed;
    if (theme == ColorTheme.graphite || seed == null) return brightness == Brightness.dark ? darkPalette : lightPalette;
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
    displaySmall: s(40, FontWeight.w600, ls: -1.6, h: 1.1),
    headlineMedium: s(26, FontWeight.w600, ls: -0.7, h: 1.15),
    headlineSmall: s(22, FontWeight.w600, ls: -0.4, h: 1.2),
    titleLarge: s(18, FontWeight.w600, ls: -0.2),
    titleMedium: s(16, FontWeight.w600, ls: -0.1),
    titleSmall: s(14, FontWeight.w600),
    bodyLarge: s(15, FontWeight.w400, h: 1.5),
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
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.hairline)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.hairline)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.accentText, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        minimumSize: const Size.fromHeight(52),
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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

/// A flat surface with a hairline edge. [strong] is for sheets, which sit over
/// other content and need no edge.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.radius = 16,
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
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius ?? BorderRadius.circular(radius),
        side: strong ? BorderSide.none : BorderSide(color: p.cardBorder),
      ),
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

/// Title at the top of a tab.
class TabHeader extends StatelessWidget {
  const TabHeader(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
    child: Semantics(header: true, child: Text(title, style: context.text.headlineMedium)),
  );
}

/// Room left at the bottom of scrolling tabs so the last row clears the nav
/// bar (part of the bottom padding there) and the + button above it.
double navClearance(BuildContext context) => MediaQuery.paddingOf(context).bottom + 56 + 16 + 12;

/// Standard horizontal page gutter.
const gutter = 20.0;

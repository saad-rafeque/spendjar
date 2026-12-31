import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry, SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'core/brand.dart';
import 'core/theme.dart';
import 'data/models.dart';
import 'services/native.dart';
import 'services/pace.dart';
import 'state/app_state.dart';
import 'ui/lock.dart';
import 'ui/motion.dart';
import 'ui/onboarding.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Room for the pictures of one theme; Flutter would keep up to 100 MB.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 16 << 20;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([appName], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks(['Inter'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await Native.init();
  final state = await AppState.load();
  state.sync(); // widget may still hold data from before an update
  state.drive.sync();
  Pace.app.watch();
  runApp(AppScope(state: state, child: const ExpenseApp()));
}

class ExpenseApp extends StatelessWidget {
  const ExpenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return ListenableBuilder(
      listenable: Listenable.merge([Native.wallpaperSeed, Pace.app.simple]),
      builder: (context, _) => _app(settings, Native.wallpaperSeed.value, Pace.app.simple.value),
    );
  }

  Widget _app(Settings settings, int? wallpaper, bool simple) {
    Palette palette(Brightness b) => Palette.of(settings.colorTheme, b, wallpaper: wallpaper).tuned(own: settings.accent, fill: settings.cardFill, moving: settings.movingScene, simple: simple);
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [_MondayFirst()],
      theme: buildTheme(palette(Brightness.light)),
      darkTheme: buildTheme(palette(Brightness.dark)),
      themeAnimationDuration: Duration.zero, // ThemeReveal does the transition
      themeMode: switch (settings.themeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      },
      // Screens without an app bar (first run) need readable status bar icons too.
      builder: (context, child) => AnnotatedRegion(value: overlayStyle(context.palette), child: LockGate(child: ThemeReveal(child: child!))),
      home: settings.onboarded ? const Shell() : const Onboarding(),
    );
  }
}

/// Date pickers start the week on Monday, like History, Analytics and the reminder days.
class _MondayFirst extends LocalizationsDelegate<MaterialLocalizations> {
  const _MondayFirst();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) => SynchronousFuture(const _MondayLocalizations());

  @override
  bool shouldReload(_MondayFirst old) => false;
}

class _MondayLocalizations extends DefaultMaterialLocalizations {
  const _MondayLocalizations();

  @override
  int get firstDayOfWeekIndex => 1;
}

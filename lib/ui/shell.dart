import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../domain/analytics.dart' show addDays, totalOf;
import '../services/native.dart';
import '../services/updater.dart';
import '../state/app_state.dart';
import 'analytics.dart';
import 'budgets.dart' show announceBudget;
import 'expense_form.dart';
import 'expenses.dart';
import 'history.dart';
import 'home.dart';
import 'motion.dart';
import 'scene.dart';
import 'settings.dart';
import 'update_sheet.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  Timer? _midnight;
  final _scroll = ValueNotifier(0.0);
  late final AppState _app = AppScope.read(context);
  late final ValueNotifier<bool> _reminderTap;

  static const _tabs = [
    (LucideIcons.house, 'Home'),
    (LucideIcons.list, 'Expenses'),
    (LucideIcons.chartColumnBig, 'Analytics'),
    (LucideIcons.calendarDays, 'History'),
    (LucideIcons.settings, 'Settings'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watchMidnight();
    _reminderTap = _app.reminders.openAddExpense;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reminderTap.addListener(_onReminderTap);
      _onReminderTap();
      _app.autoAdded.addListener(_onAutoAdded);
      _onAutoAdded();
      Native.addExpense.addListener(_onWidgetTap);
      _onWidgetTap();
      Native.openUpdate.addListener(_onUpdateTap);
      if (Native.openUpdate.value) {
        _onUpdateTap();
      } else {
        _checkUpdate();
      }
      Native.scheduleUpdateCheck(releasesRepo).catchError((Object e) => debugPrint('update job not scheduled: $e'));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _app.flush();
    if (state == AppLifecycleState.resumed) {
      _app.onResumed();
      _watchMidnight();
      if (_app.updater.due) _checkUpdate();
    }
  }

  /// Rolls the UI over to the new day if the app is open at midnight.
  void _watchMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(addDays(now, 1).difference(now) + const Duration(seconds: 1), () {
      _app.refreshDay();
      _watchMidnight();
    });
  }

  void _select(int tab) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = tab);
    _scroll.value = 0;
  }

  /// Says which repeating expenses were added, so none appears unexplained.
  Future<void> _onAutoAdded() async {
    final news = _app.autoAdded.value;
    if (news == null || !mounted) return;
    _app.autoAdded.value = null;
    final messenger = ScaffoldMessenger.of(context);
    final list = news.expenses;
    messenger.showSnackBar(SnackBar(
      content: Text(list.length == 1
          ? 'Added ${list.single.title}, ${fmt.money(list.single.amount)}, as it repeats.'
          : 'Added ${list.length} repeating expenses, ${fmt.money(totalOf(list))} in all.'),
    ));
    for (final a in news.alerts) {
      await announceBudget(_app, messenger, a);
    }
  }

  void _onWidgetTap() {
    final id = Native.addExpense.value;
    if (id == null || !mounted) return;
    Native.addExpense.value = null;
    final known = AppScope.read(context).categories.any((c) => c.id == id);
    openExpenseForm(context, categoryId: known ? id : null);
  }

  /// Shows each new release once by itself. After "Later" it stays available
  /// in Settings. Never interrupts someone who is typing an expense.
  Future<void> _checkUpdate() async {
    if (await _app.updater.check() != UpdateCheck.available || !mounted) return;
    final version = _app.updater.available!.version;
    if (_app.seenUpdate == version || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await _app.setSeenUpdate(version);
    Native.markUpdateSeen(version).catchError((_) {});
    if (mounted) await showUpdateSheet(context);
  }

  /// The user tapped the "update available" notification.
  Future<void> _onUpdateTap() async {
    if (!Native.openUpdate.value || !mounted) return;
    Native.openUpdate.value = false;
    final result = await _app.updater.check();
    if (!mounted) return;
    if (_app.updater.available != null) return showUpdateSheet(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(result == UpdateCheck.failed ? "Couldn't check for updates. Are you online?" : "You're on the latest version."),
    ));
  }

  @override
  void dispose() {
    _reminderTap.removeListener(_onReminderTap);
    _app.autoAdded.removeListener(_onAutoAdded);
    Native.addExpense.removeListener(_onWidgetTap);
    Native.openUpdate.removeListener(_onUpdateTap);
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onReminderTap() {
    if (!_reminderTap.value || !mounted) return;
    _reminderTap.value = false;
    openExpenseForm(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final add = _tab != 4 && MediaQuery.viewInsetsOf(context).bottom == 0;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle(p),
        child: SceneMotion(
          tab: _tab,
          scroll: _scroll,
          child: Backdrop(
            // Messages sit just above the bar, beside the + button and level with it.
            child: Theme(
              data: Theme.of(context).copyWith(
                snackBarTheme: Theme.of(context).snackBarTheme.copyWith(insetPadding: EdgeInsets.fromLTRB(16, 0, add ? 84 : 16, 18)),
              ),
              child: Scaffold(
                backgroundColor: Colors.transparent,
                extendBody: true,
                body: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.axis == Axis.vertical) _scroll.value = n.metrics.pixels;
                    return false;
                  },
                  // Keeps scrolled content out from behind the clock and status icons.
                  child: SafeArea(
                    bottom: false,
                    child: Stack(children: [
                      TabSlider(index: _tab, color: p.glass ? Colors.transparent : p.bg, children: [
                        HomeScreen(onSeeAll: () => _select(1)),
                        const ExpensesScreen(),
                        const AnalyticsScreen(),
                        const HistoryScreen(),
                        const SettingsScreen(),
                      ]),
                      // Not the Scaffold's own button: messages would then float above it, in mid-page.
                      Builder(
                        builder: (context) => Positioned(
                          right: 16,
                          bottom: MediaQuery.paddingOf(context).bottom + 16,
                          child: AnimatedSwitcher(
                            duration: Duration(milliseconds: stillMotion(context) ? 0 : 420),
                            switchInCurve: drift,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, t) => ScaleTransition(scale: t, child: child),
                            child: add ? const RepaintBoundary(child: _AddButton()) : const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
            // A real bottom bar: the keyboard covers it and messages sit above it.
            bottomNavigationBar: RepaintBoundary(child: _NavBar(
              child: Stack(children: [
                Positioned.fill(child: _NavMarker(index: _tab, count: _tabs.length)),
                Row(children: [
                  for (final (i, (icon, label)) in _tabs.indexed)
                    Expanded(child: _NavItem(icon: icon, label: label, selected: i == _tab, onTap: () => _select(i))),
                ]),
              ]),
            )),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A floating pane of glass; the page shows through it, softly blurred.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(14, 0, 14, 12),
    child: DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: [BoxShadow(color: Colors.black.withValues(alpha: context.palette.dark ? 0.35 : 0.1), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Panel(strong: true, seeThrough: true, borderRadius: BorderRadius.circular(32), child: child),
    ),
  );
}

/// The drop of glass behind the selected tab. It flows to the next one, getting
/// longer and thinner on the way, like water.
class _NavMarker extends StatelessWidget {
  const _NavMarker({required this.index, required this.count});
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tint = p.scene == null ? p.text : p.accent;
    Color light(double a) => tint.withValues(alpha: a);
    // Behind the icon only. The names below differ in length and grow with the
    // phone's text size, so no fixed shape could hold them all.
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 7),
        child: SizedBox(
          height: 32,
          child: Droplet(
            index: index,
            count: count,
            thin: 6,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [light(p.dark ? 0.26 : 0.14), light(p.dark ? 0.12 : 0.08)]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: light(p.dark ? 0.2 : 0.1)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = stillMotion(context);
    final color = selected ? p.text : p.textMuted;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      // No ink: the drop flowing here is the answer to the tap.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Squish(
          scale: 0.86,
          child: SizedBox(
            height: 64,
            child: Column(children: [
              const SizedBox(height: 7),
              SizedBox(
                height: 32,
                child: AnimatedScale(
                  scale: selected ? 1.08 : 1,
                  duration: Duration(milliseconds: still ? 0 : 460),
                  curve: drift,
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: selected ? p.accentText : p.textMuted),
                    duration: Duration(milliseconds: still ? 0 : 260),
                    builder: (_, c, _) => Icon(icon, size: 21, color: c),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              // Shrinks before it would lose a letter.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  // Like Material's own navigation bar: the label can't grow with the bar's fixed height.
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                  style: context.text.labelSmall!.copyWith(fontSize: 11, color: color, fontWeight: selected ? FontWeight.w600 : FontWeight.w500),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The + button; the form grows out of it.
class _AddButton extends StatelessWidget {
  const _AddButton();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(28));
    return Semantics(
      button: true,
      label: 'Add expense',
      excludeSemantics: true,
      child: Squish(
        scale: 0.9,
        child: Material(
          color: p.accent,
          elevation: 3,
          shadowColor: Colors.black.withValues(alpha: 0.4),
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: () => openExpenseForm(context),
            child: SizedBox(width: 56, height: 56, child: Icon(LucideIcons.plus, color: p.onAccent, size: 24)),
          ),
        ),
      ),
    );
  }
}

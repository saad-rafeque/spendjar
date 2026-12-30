import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../domain/analytics.dart' show addDays;
import '../services/native.dart';
import '../services/updater.dart';
import '../state/app_state.dart';
import 'analytics.dart';
import 'expense_form.dart';
import 'expenses.dart';
import 'history.dart';
import 'home.dart';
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
    Native.addExpense.removeListener(_onWidgetTap);
    Native.openUpdate.removeListener(_onUpdateTap);
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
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
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle(p),
        child: Atmosphere(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            extendBody: true,
            // Keeps scrolled content out from behind the clock and status icons.
            body: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: [
              HomeScreen(onSeeAll: () => _select(1)),
              const ExpensesScreen(),
              const AnalyticsScreen(),
              const HistoryScreen(),
              const SettingsScreen(),
            ])),
            floatingActionButton: _tab == 4 || typing ? null : _AddButton(onTap: () => openExpenseForm(context)),
            // A real bottom bar: the keyboard covers it and messages sit above it.
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Glass(
                  strong: true,
                  radius: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(children: [
                    for (final (i, (icon, label)) in _tabs.indexed)
                      Expanded(child: _NavItem(icon: icon, label: label, selected: i == _tab, onTap: () => _select(i))),
                  ]),
                ),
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
    final color = selected ? p.text : p.textFaint;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          height: 58,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              width: 44,
              height: 28,
              decoration: BoxDecoration(
                color: selected ? p.accent.withValues(alpha: p.dark ? 0.16 : 0.45) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, size: 20, color: selected && p.dark ? p.accent : color),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              // Like Material's own navigation bar: the label can't grow with the bar's fixed height.
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
              style: context.text.labelSmall!.copyWith(
                fontSize: 11,
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Add expense',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.dark ? 0.45 : 0.15), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: Material(
          color: p.accent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 58, height: 58, child: Icon(LucideIcons.plus, color: p.onAccent, size: 26)),
          ),
        ),
      ),
    );
  }
}

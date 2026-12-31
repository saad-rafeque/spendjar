import 'dart:io';

import 'package:flutter/material.dart';

import '../core/brand.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'drive_sheet.dart';
import 'settings.dart' show showRestoreSheet;
import 'widgets.dart';

/// One screen: currency and the daily reminder. Everything else has a sensible default.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key});

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  /// Null until the user picks one; a restored backup may set the default.
  String? _currency;
  bool _remind = true;
  TimeOfDay _time = const TimeOfDay(hour: 22, minute: 0);
  bool _busy = false;

  /// With the records back there is nothing left to set up: go to them.
  Future<void> _restore(Future<void> Function(BuildContext) open) async {
    await open(context);
    if (!mounted || !AppScope.read(context).hasRecords) return;
    _currency = null; // restored amounts keep the currency they were recorded in
    await _start();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    final app = AppScope.read(context);
    // Permission is requested here, at the moment the user opts in.
    final remind = _remind && await app.reminders.requestPermission();
    await app.updateSettings(
      app.settings.copyWith(
        onboarded: true,
        currencyCode: _currency ?? app.settings.currencyCode,
        reminderEnabled: remind,
        reminderHour: _time.hour,
        reminderMinute: _time.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final currency = _currency ?? AppScope.of(context).settings.currencyCode;
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(gutter + 4, 40, gutter + 4, 24),
            children: [
              Text(appName, style: context.text.titleMedium!.copyWith(color: p.accentText)),
              const SizedBox(height: 36),
              Text('A clear record of\nwhere your money goes.', style: context.text.headlineMedium!.copyWith(fontSize: 30, letterSpacing: -0.9)),
              const SizedBox(height: 12),
              Text('Two quick choices and you can record your first expense.', style: context.text.bodyLarge!.copyWith(color: p.textMuted)),
              const SizedBox(height: 36),
              Text('Currency', style: context.text.titleSmall),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in currencies)
                    Pill(label: '${c.code}  ${c.symbol}', selected: c.code == currency, onTap: () => setState(() => _currency = c.code)),
                ],
              ),
              const SizedBox(height: 32),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    SwitchListTile(
                      value: _remind,
                      onChanged: (v) => setState(() => _remind = v),
                      title: Text('Daily reminder', style: context.text.bodyLarge),
                      subtitle: Text("A nudge to record the day's expenses", style: context.text.bodySmall),
                    ),
                    if (_remind) ...[
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider()),
                      ListTile(
                        title: Text('Remind me at', style: context.text.bodyLarge),
                        trailing: Text(_time.format(context), style: context.text.titleMedium!.copyWith(color: p.accentText)),
                        onTap: () async {
                          final t = await showTimePicker(context: context, initialTime: _time);
                          if (t != null) setState(() => _time = t);
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('You can change these any time in Settings.', style: context.text.labelSmall),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: _busy ? null : _start, child: const Text('Start')),
                const SizedBox(height: 12),
                // Always in sight: someone with a new phone looks for this first.
                Text('Used $appName before?', textAlign: TextAlign.center, style: context.text.labelMedium),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    if (Platform.isAndroid)
                      TextButton(onPressed: _busy ? null : () => _restore(showDriveSheet), child: const Text('Sign in with Google')),
                    TextButton(onPressed: _busy ? null : () => _restore(showRestoreSheet), child: const Text('Restore a backup')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

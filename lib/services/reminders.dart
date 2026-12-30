import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show Color, ValueNotifier;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
// "latest_all" keeps the older names (Asia/Calcutta, Asia/Muscat, Asia/Kuwait...)
// that many phones still report; the smaller "latest" file doesn't have them.
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/brand.dart';
import '../data/models.dart';

/// Daily expense reminder, scheduled with the OS so it fires while the app is closed.
class Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();

  /// Set when the user taps a reminder; the shell opens Add Expense.
  final openAddExpense = ValueNotifier(false);

  static const _payload = 'add-expense';

  /// Never throws: a phone without working notifications can still use the app.
  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      await updateZone();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_lifesync'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) {
          if (r.payload == _payload) openAddExpense.value = true;
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true && launch?.notificationResponse?.payload == _payload) {
        openAddExpense.value = true;
      }
    } catch (e) {
      debugPrint('notifications unavailable: $e');
    }
  }

  /// Reads the phone's time zone. True if it changed since the last call.
  Future<bool> updateZone() async {
    final before = tz.local.name;
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      // Unknown name: use the fixed zone with the phone's current offset.
      // Etc/GMT zones have an inverted sign and whole hours only.
      final hours = DateTime.now().timeZoneOffset.inHours;
      tz.setLocalLocation(tz.getLocation(hours == 0 ? 'Etc/GMT' : 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}'));
    }
    return tz.local.name != before;
  }

  /// Asked only when the user turns reminders on, never at startup.
  Future<bool> requestPermission() async {
    try {
      if (Platform.isAndroid) {
        return await _plugin
                .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
                ?.requestNotificationsPermission() ??
            false;
      }
      return await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(
            alert: true,
            sound: true,
          ) ??
          false;
    } catch (e) {
      debugPrint('notification permission failed: $e');
      return false;
    }
  }

  /// Shows a budget alert now. False when notifications are not allowed, so the
  /// caller can tell the user another way.
  Future<bool> showBudgetAlert(String categoryId, String title, String body) async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android == null || !(await android.areNotificationsEnabled() ?? false)) return false;
      await _plugin.show(
        id: 100,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'budget_alerts',
            'Budget alerts',
            tag: categoryId,
            channelDescription: 'When a category gets close to, or over, its monthly budget',
            importance: Importance.high,
            priority: Priority.high,
            color: const Color(0xFFC5E063),
          ),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('budget alert failed: $e');
      return false;
    }
  }

  /// Removes an alert that no longer applies, because its budget changed.
  Future<void> clearBudgetAlert(String categoryId) async {
    try {
      await _plugin.cancel(id: 100, tag: categoryId);
    } catch (e) {
      debugPrint('clearing budget alert failed: $e');
    }
  }

  Settings? _wanted;
  Future<void>? _running;

  /// One weekly notification per selected weekday (ids 1–7). Calls made while
  /// one is running are merged, so the last settings always win.
  Future<void> schedule(Settings s) {
    _wanted = s;
    return _running ??= () async {
      while (_wanted != null) {
        final next = _wanted!;
        _wanted = null;
        try {
          await _schedule(next);
        } catch (e) {
          debugPrint('scheduling reminders failed: $e');
        }
      }
      _running = null;
    }();
  }

  Future<void> _schedule(Settings s) async {
    for (var day = 1; day <= 7; day++) {
      await _plugin.cancel(id: day);
    }
    if (!s.reminderEnabled) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'daily_reminder',
        'Daily expense reminder',
        channelDescription: 'A daily nudge to record your expenses',
        color: Color(0xFFC5E063),
      ),
      iOS: DarwinNotificationDetails(),
    );
    // On time to the minute. Android 12 lets the user switch exact alarms off;
    // the reminder is then allowed to come later rather than not at all.
    final exact =
        await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.canScheduleExactNotifications() ??
        true;
    for (final day in s.reminderDays) {
      await _plugin.zonedSchedule(
        id: day,
        scheduledDate: _next(day, s.reminderHour, s.reminderMinute),
        notificationDetails: details,
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        title: appName,
        body: s.reminderMessage,
        payload: _payload,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  tz.TZDateTime _next(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (t.weekday != weekday || !t.isAfter(now)) {
      t = tz.TZDateTime(tz.local, t.year, t.month, t.day + 1, hour, minute);
    }
    return t;
  }
}

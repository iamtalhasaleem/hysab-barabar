import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:shared_preferences/shared_preferences.dart';


/// Local (offline) reminder notifications. Every call is failure-safe: a
/// notification problem must never break the rest of the app.
class ReminderService {
  ReminderService._();
  static final instance = ReminderService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Master switch (Settings). While false nothing is scheduled.
  bool enabled = true;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: handleResponse,
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notification init failed: $e');
    }
  }

  /// Asks for the notification permission (Android 13+/iOS). Returns granted.
  Future<bool> requestPermission() async {
    await init();
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      final iosGranted = await ios?.requestPermissions(alert: true, badge: true, sound: true);
      return granted ?? iosGranted ?? true;
    } catch (e) {
      debugPrint('Notification permission failed: $e');
      return false;
    }
  }

  static const dailyId = 900001;
  static const snoozeId = 900002;

  /// Whether the daily nudge carries a "Remind me later" button (Notifications page).
  static bool snoozeOn = true;

  /// The daily nudge: "Done" always, "Remind me later" when turned on.
  static NotificationDetails _dailyDetails(bool snooze) => NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Reminders',
          channelDescription: 'Daily expense reminder',
          importance: Importance.high,
          priority: Priority.high,
          actions: [
            if (snooze) const AndroidNotificationAction('snooze', 'Remind me later', cancelNotification: true),
            const AndroidNotificationAction('done', 'Done', cancelNotification: true),
          ],
        ),
        iOS: const DarwinNotificationDetails(),
      );

  /// Runs when a notification button is pressed (also from a background isolate).
  static Future<void> handleResponse(NotificationResponse r) async {
    if (r.actionId != 'snooze' && r.actionId != 'done') return;
    try {
      tzdata.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings()),
        onDidReceiveNotificationResponse: handleResponse,
      );
      // Take the notification off the phone's shade.
      final id = r.id;
      if (id != null) await plugin.cancel(id: id);
      await plugin.cancel(id: snoozeId);
      // Cancelling also stops the repeating daily schedule, so put it back.
      if (id == dailyId && (prefs.getBool('dailyReminder') ?? false) && (prefs.getBool('notificationsOn') ?? true)) {
        await _scheduleDailyOn(plugin, prefs.getInt('dailyHour') ?? 21, prefs.getInt('dailyMinute') ?? 0, prefs.getInt('dailySecond') ?? 0, prefs.getBool('snoozeEnabled') ?? true);
      }
      if (r.actionId == 'snooze' && (prefs.getBool('notificationsOn') ?? true)) {
        final seconds = (prefs.getInt('snoozeSeconds') ?? 1800).clamp(10, 86400 * 2);
        await plugin.zonedSchedule(
          id: snoozeId,
          title: "Log today's expenses",
          body: 'Reminder: add what you spent today.',
          scheduledDate: tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds)),
          notificationDetails: _dailyDetails(true),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Notification action failed: $e');
    }
  }

  static Future<void> _scheduleDailyOn(FlutterLocalNotificationsPlugin plugin, int hour, int minute, int second, bool snooze) async {
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute, second);
    if (!when.isAfter(now)) when = when.add(const Duration(days: 1));
    await plugin.zonedSchedule(
      id: dailyId,
      title: "Log today's expenses",
      body: 'Take a minute to add what you spent today.',
      scheduledDate: when,
      notificationDetails: _dailyDetails(snooze),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// Repeating nudge every day at [hour]:[minute] to log the day's expenses.
  Future<void> scheduleDaily(int hour, int minute, [int second = 0]) async {
    if (!enabled) return;
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id: dailyId);
      final now = tz.TZDateTime.now(tz.local);
      var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (!when.isAfter(now)) when = when.add(const Duration(days: 1));
      await _plugin.zonedSchedule(
        id: dailyId,
        title: "Log today's expenses",
        body: 'Take a minute to add what you spent today.',
        scheduledDate: when,
        notificationDetails: _dailyDetails(snoozeOn),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint('Scheduling daily reminder failed: $e');
    }
  }

  Future<void> cancelDaily() => cancel(dailyId);

  /// Removes every scheduled notification (used when the master switch goes off).
  Future<void> cancelAll() async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Cancel all failed: $e');
    }
  }

  static const _alertDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'alerts',
      'Alerts',
      channelDescription: 'Budget alerts, loan due dates and your weekly summary',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Shows a notification right now (budget alerts).
  Future<void> showNow(int id, String title, String body) async {
    if (!enabled) return;
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(id: id, title: title, body: body, notificationDetails: _alertDetails);
    } catch (e) {
      debugPrint('Showing alert failed: $e');
    }
  }

  static int loanId(int transactionId) => 700000 + transactionId;

  /// One reminder at 9:00 on the day a loan is due.
  Future<void> scheduleLoanDue(int transactionId, String title, String body, DateTime due) async {
    if (!enabled) return;
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id: loanId(transactionId));
      final when = tz.TZDateTime(tz.local, due.year, due.month, due.day, 9);
      if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
      await _plugin.zonedSchedule(
        id: loanId(transactionId),
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: _alertDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Scheduling loan reminder failed: $e');
    }
  }

  Future<void> cancelLoan(int transactionId) => cancel(loanId(transactionId));

  static const weeklyId = 900003;

  /// Every Sunday at 8 pm: a nudge to look at the week.
  Future<void> scheduleWeekly(bool on) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id: weeklyId);
      if (!on || !enabled) return;
      final now = tz.TZDateTime.now(tz.local);
      var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, 20);
      while (when.weekday != DateTime.sunday || !when.isAfter(now)) {
        when = when.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        id: weeklyId,
        title: 'Your week in review',
        body: 'See where your money went this week, and how your budgets are doing.',
        scheduledDate: when,
        notificationDetails: _alertDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (e) {
      debugPrint('Scheduling weekly summary failed: $e');
    }
  }

  Future<void> cancel(int id) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Cancel reminder failed: $e');
    }
  }
}

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) => ReminderService.handleResponse(response);

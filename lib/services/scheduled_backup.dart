import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../data/database.dart';
import 'backup_service.dart';
import 'inbox.dart';

const _taskName = 'hysabScheduledBackup';

/// When to back up: every day, every week (on a weekday) or every month (on a day of the month).
class BackupPlan {
  const BackupPlan({this.freq = 1, this.hour = 21, this.minute = 0, this.weekday = DateTime.sunday, this.day = 1});
  final int freq; // 0 daily, 1 weekly, 2 monthly
  final int hour;
  final int minute;
  final int weekday; // 1 Monday .. 7 Sunday (weekly)
  final int day; // 1..31 (monthly)

  factory BackupPlan.fromPrefs(SharedPreferences p) => BackupPlan(
        freq: p.getInt('backupFreq') ?? 1,
        hour: p.getInt('backupHour') ?? 21,
        minute: p.getInt('backupMinute') ?? 0,
        weekday: p.getInt('backupWeekday') ?? DateTime.sunday,
        day: p.getInt('backupDay') ?? 1,
      );
}

/// Runs in the background (even when the app is closed) at the time you chose.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (!(prefs.getBool('autoBackup') ?? true)) return true;
      final db = AppDatabase();
      final file = await BackupService.autoBackup(db);
      await db.close();
      if (file != null) {
        await prefs.setInt('lastAutoBackupMs', DateTime.now().millisecondsSinceEpoch);
        await Inbox.add(prefs, type: 'backup', title: 'Backup saved', body: 'A copy of your data was saved on this phone.');
      }
      await ScheduledBackup.schedule(enabled: true, plan: BackupPlan.fromPrefs(prefs), lastMs: prefs.getInt('lastAutoBackupMs') ?? 0);
    } catch (_) {}
    return true;
  });
}

/// Backup on a timetable you pick. A month that is too short for the chosen day
/// (say the 31st in April) backs up on its last day, so no month is ever skipped.
class ScheduledBackup {
  static const freqNames = ['Every day', 'Every week', 'Every month'];
  static const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  /// The next backup time after the last one ([lastMs], 0 if none yet).
  static DateTime nextRun(BackupPlan p, int lastMs, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final from = lastMs == 0 ? n : DateTime.fromMillisecondsSinceEpoch(lastMs);
    DateTime at(DateTime d) => DateTime(d.year, d.month, d.day, p.hour, p.minute);
    switch (p.freq) {
      case 0:
        var c = at(from);
        if (!c.isAfter(from)) c = at(DateTime(from.year, from.month, from.day + 1));
        return c;
      case 1:
        var c = at(from);
        for (var i = 0; i < 9; i++) {
          if (c.weekday == p.weekday && c.isAfter(from)) return c;
          c = at(DateTime(c.year, c.month, c.day + 1));
        }
        return c;
      default:
        for (var k = 0; k < 26; k++) {
          final m = DateTime(from.year, from.month + k);
          final dim = DateTime(m.year, m.month + 1, 0).day;
          final c = DateTime(m.year, m.month, p.day < dim ? p.day : dim, p.hour, p.minute);
          if (c.isAfter(from)) return c;
        }
        return from.add(const Duration(days: 31));
    }
  }

  static bool isDue(BackupPlan p, int lastMs) => !nextRun(p, lastMs).isAfter(DateTime.now());

  static String _time(int hour, int minute) {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h:${minute.toString().padLeft(2, '0')} ${hour >= 12 ? 'PM' : 'AM'}';
  }

  static String _ordinal(int d) {
    if (d >= 11 && d <= 13) return '${d}th';
    return switch (d % 10) { 1 => '${d}st', 2 => '${d}nd', 3 => '${d}rd', _ => '${d}th' };
  }

  static String describe(BackupPlan p) => switch (p.freq) {
        0 => 'Every day at ${_time(p.hour, p.minute)}',
        1 => 'Every ${weekdayNames[(p.weekday - 1).clamp(0, 6)]} at ${_time(p.hour, p.minute)}',
        _ => 'Every month on the ${_ordinal(p.day)}${p.day > 28 ? ' (last day in shorter months)' : ''} at ${_time(p.hour, p.minute)}',
      };

  static Future<void> init() async {
    try {
      await Workmanager().initialize(backupCallbackDispatcher);
    } catch (_) {}
  }

  /// (Re)sets the background job for the next due time, or cancels it.
  static Future<void> schedule({required bool enabled, required BackupPlan plan, required int lastMs}) async {
    try {
      if (!enabled) {
        await Workmanager().cancelByUniqueName(_taskName);
        return;
      }
      var delay = nextRun(plan, lastMs).difference(DateTime.now());
      if (delay < const Duration(minutes: 1)) delay = const Duration(minutes: 1);
      await Workmanager().registerOneOffTask(_taskName, _taskName, initialDelay: delay, existingWorkPolicy: ExistingWorkPolicy.replace);
    } catch (_) {}
  }
}

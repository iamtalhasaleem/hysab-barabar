import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/database.dart';
import 'data/providers.dart';
import 'data/settings.dart';
import 'screens/lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/shell.dart';
import 'services/scheduled_backup.dart';
import 'services/notifications.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false; // fonts are bundled, the app is fully offline
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Color(0xFF000000),
  ));
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase();
  await seedIfEmpty(db);
  await db.processRecurring(); // creates any repeating transactions that are due
  runApp(ProviderScope(
    overrides: [
      dbProvider.overrideWithValue(db),
      prefsProvider.overrideWithValue(prefs),
    ],
    child: const HysabBarabarApp(),
  ));
  ReminderService.instance.enabled = prefs.getBool('notificationsOn') ?? true;
  ReminderService.snoozeOn = prefs.getBool('snoozeEnabled') ?? true;
  await ReminderService.instance.scheduleWeekly(prefs.getBool('weeklySummary') ?? true);
  await ScheduledBackup.init();
  await ScheduledBackup.schedule(enabled: prefs.getBool('autoBackup') ?? true, plan: BackupPlan.fromPrefs(prefs), lastMs: prefs.getInt('lastAutoBackupMs') ?? 0);
  // Re-arm the daily nudge after app updates / phone restarts (best effort).
  if (prefs.getBool('dailyReminder') ?? false) {
    await ReminderService.instance.scheduleDaily(prefs.getInt('dailyHour') ?? 21, prefs.getInt('dailyMinute') ?? 0, prefs.getInt('dailySecond') ?? 0);
  }
}

class HysabBarabarApp extends ConsumerWidget {
  const HysabBarabarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.theme));
    final onboarded = ref.watch(settingsProvider.select((s) => s.onboarded));
    // Keep money formatting in sync, then rebuild everything when it changes.
    ref.watch(settingsProvider.select((s) => '${s.currency}${s.decimals}'));
    return MaterialApp(
      title: 'Hysab Barabar',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light, // white clock, wifi, battery on our gradient headers
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Color(0xFF000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Color(0xFF000000),
        ),
        child: Builder(builder: (context) {
          // If the phone draws behind its buttons, stop our screens where the buttons begin.
          final mq = MediaQuery.of(context);
          final inset = (mq.viewPadding.bottom - mq.viewInsets.bottom).clamp(0.0, 200.0);
          return ColoredBox(
            color: const Color(0xFF000000),
            child: Padding(
              padding: EdgeInsets.only(bottom: inset),
              child: MediaQuery(
                data: mq.copyWith(padding: mq.padding.copyWith(bottom: 0), viewPadding: mq.viewPadding.copyWith(bottom: 0)),
                child: LockGate(child: child ?? const SizedBox()),
              ),
            ),
          );
        }),
      ),
      home: onboarded ? const HomeShell() : const OnboardingScreen(),
    );
  }
}

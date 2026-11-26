import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../data/profile_options.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../services/backup_service.dart';
import '../services/images.dart';
import '../services/notifications.dart';
import '../theme/app_theme.dart';
import '../ui/gender_row.dart';
import '../ui/kit.dart';
import '../ui/tour.dart';
import '../services/scheduled_backup.dart';
import 'import_screen.dart';
import 'reminder_settings.dart' show ClockWheels, MonthDayGrid, ReminderSettings;
import 'lock_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final db = ref.read(dbProvider);

    Future<void> run(Future<BackupResult> Function() f) async {
      final r = await f();
      if (context.mounted) toast(context, r.message);
    }

    return PageScaffold(
      title: 'Settings',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          SoftCard(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
            child: Row(
              children: [
                ProfileAvatar(path: s.avatarPath, name: s.name, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name.isEmpty ? 'Your name' : s.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      Text('Tap to edit your profile', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SectionTitle('Security'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Passcode lock'),
                  subtitle: const Text('Protect the app with a 4-digit passcode'),
                  value: s.hasPasscode,
                  onChanged: (v) async {
                    if (v) {
                      final code = await askNewPasscode(context);
                      if (code != null) n.update((x) => x.copyWith(passcodeHash: hashPasscode(code)));
                    } else {
                      n.update((x) => x.copyWith(passcodeHash: null, biometric: false));
                    }
                  },
                ),
                if (s.hasPasscode) ...[
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: const Text('Unlock with fingerprint / face'),
                    value: s.biometric,
                    onChanged: (v) async {
                      if (v) {
                        try {
                          final auth = LocalAuthentication();
                          if (!await auth.isDeviceSupported()) {
                            if (context.mounted) toast(context, 'Biometrics are not set up on this phone.');
                            return;
                          }
                          final ok = await auth.authenticate(localizedReason: 'Confirm to enable biometric unlock', biometricOnly: true);
                          if (!ok) return;
                        } catch (_) {
                          if (context.mounted) toast(context, 'Could not use biometrics on this phone.');
                          return;
                        }
                      }
                      n.update((x) => x.copyWith(biometric: v));
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.password_rounded),
                    title: const Text('Change passcode'),
                    onTap: () async {
                      final code = await askNewPasscode(context);
                      if (code != null) n.update((x) => x.copyWith(passcodeHash: hashPasscode(code)));
                    },
                  ),
                ],
              ],
            ),
          ),
          const SectionTitle('Preferences'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Currency'),
                  subtitle: Text('${s.currency} · ${currencies[s.currency] ?? ''}'),
                  onTap: () async {
                    final c = await showAppSheet<String>(
                      context,
                      builder: (ctx) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Choose currency', style: Theme.of(ctx).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          for (final e in currencies.entries)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${e.key} · ${e.value}'),
                              trailing: e.key == s.currency ? const Icon(Icons.check_rounded) : null,
                              onTap: () => Navigator.pop(ctx, e.key),
                            ),
                        ],
                      ),
                    );
                    if (c != null) n.update((x) => x.copyWith(currency: c));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: const Text('Financial year starts'),
                  subtitle: Text(monthNames[s.fyStartMonth - 1]),
                  onTap: () async {
                    final m = await showAppSheet<int>(
                      context,
                      builder: (ctx) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Financial year starts in', style: Theme.of(ctx).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          for (var i = 0; i < 12; i++)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(monthNames[i]),
                              trailing: i + 1 == s.fyStartMonth ? const Icon(Icons.check_rounded) : null,
                              onTap: () => Navigator.pop(ctx, i + 1),
                            ),
                        ],
                      ),
                    );
                    if (m != null) n.update((x) => x.copyWith(fyStartMonth: m));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.pin_outlined),
                  title: const Text('Number format'),
                  subtitle: Text(s.decimals == 0 ? 'No decimals (1,250)' : 'Two decimals (1,250.50)'),
                  onTap: () => n.update((x) => x.copyWith(decimals: x.decimals == 0 ? 2 : 0)),
                ),
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: const Text('Theme'),
                  subtitle: Text(['Follow system', 'Light', 'Dark'][s.themeMode]),
                  onTap: () => n.update((x) => x.copyWith(themeMode: (x.themeMode + 1) % 3)),
                ),
                SwitchListTile(
                  secondary: Icon(s.notificationsOn ? Icons.notifications_active_rounded : Icons.notifications_off_outlined),
                  title: const Text('Notifications'),
                  subtitle: Text(s.notificationsOn ? 'Reminders and the daily nudge are on' : 'All notifications are off'),
                  value: s.notificationsOn,
                  onChanged: (v) async {
                    n.update((x) => x.copyWith(notificationsOn: v));
                    final svc = ReminderService.instance;
                    svc.enabled = v;
                    if (v) {
                      final ok = await svc.requestPermission();
                      if (!ok && context.mounted) toast(context, 'Notifications are blocked in your phone settings. Allow them there to get reminders.');
                      if (s.dailyReminder) await svc.scheduleDaily(s.dailyHour, s.dailyMinute, s.dailySecond);
                    } else {
                      await svc.cancelAll();
                    }
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.donut_small_rounded),
                  title: const Text('Budget alerts'),
                  subtitle: const Text('Tell me at 80% and 100% of a budget'),
                  value: s.budgetAlerts,
                  onChanged: (v) => n.update((x) => x.copyWith(budgetAlerts: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.calendar_view_week_rounded),
                  title: const Text('Weekly summary'),
                  subtitle: const Text('A Sunday evening nudge to review the week'),
                  value: s.weeklySummary,
                  onChanged: (v) async {
                    n.update((x) => x.copyWith(weeklySummary: v));
                    await ReminderService.instance.scheduleWeekly(v);
                  },
                ),
                KeyedSubtree(
                  key: TourTargets.settingsBackup,
                  child: SwitchListTile(
                  secondary: const Icon(Icons.history_toggle_off_rounded),
                  title: const Text('Automatic backup'),
                  subtitle: Text(s.lastAutoBackupMs == 0 ? 'Saves a copy on this phone on a timetable you choose' : 'Last copy: ${DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(s.lastAutoBackupMs))}'),
                  value: s.autoBackup,
                  onChanged: (v) {
                    n.update((x) => x.copyWith(autoBackup: v));
                    ScheduledBackup.schedule(enabled: v, plan: BackupPlan(freq: s.backupFreq, hour: s.backupHour, minute: s.backupMinute, weekday: s.backupWeekday, day: s.backupDay), lastMs: s.lastAutoBackupMs);
                  },
                )),
                if (s.autoBackup)
                  ListTile(
                    leading: const Icon(Icons.schedule_rounded),
                    title: const Text('Backup schedule'),
                    subtitle: Text(ScheduledBackup.describe(BackupPlan(freq: s.backupFreq, hour: s.backupHour, minute: s.backupMinute, weekday: s.backupWeekday, day: s.backupDay))),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      var freq = s.backupFreq;
                      var hour = s.backupHour;
                      var minute = s.backupMinute;
                      var weekday = s.backupWeekday;
                      var day = s.backupDay;
                      final ok = await showAppSheet<bool>(
                        context,
                        builder: (ctx) => StatefulBuilder(
                          builder: (ctx, setSheet) => Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Backup schedule', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.titleLarge),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  for (var i = 0; i < 3; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () => setSheet(() => freq = i),
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(16),
                                            gradient: freq == i ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
                                            color: freq == i ? null : Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.09),
                                          ),
                                          child: Center(child: Text(ScheduledBackup.freqNames[i], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: freq == i ? Colors.white : null))),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (freq == 1) ...[
                                const SizedBox(height: 12),
                                Text('On which day', style: Theme.of(ctx).textTheme.labelMedium),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    for (var d = 1; d <= 7; d++)
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: () => setSheet(() => weekday = d),
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 200),
                                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                                            padding: const EdgeInsets.symmetric(vertical: 11),
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(13),
                                              gradient: weekday == d ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
                                              color: weekday == d ? null : Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.09),
                                            ),
                                            child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(ScheduledBackup.weekdayNames[d - 1].substring(0, 3), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: weekday == d ? Colors.white : null)))),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                              if (freq == 2) ...[
                                const SizedBox(height: 12),
                                Text('Day of the month', style: Theme.of(ctx).textTheme.labelMedium),
                                const SizedBox(height: 4),
                                MonthDayGrid(day: day, onChanged: (v) => setSheet(() => day = v)),
                                Text('Shorter months back up on their last day, so none is skipped.', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodySmall),
                              ],
                              const SizedBox(height: 8),
                              ClockWheels(hour24: hour, minute: minute, showSeconds: false, onChanged: (h, m, _) {
                                hour = h;
                                minute = m;
                              }),
                              const SizedBox(height: 12),
                              GradientButton(label: 'Save', onPressed: () => Navigator.pop(ctx, true)),
                            ],
                          ),
                        ),
                      );
                      if (ok == true) {
                        n.update((x) => x.copyWith(backupFreq: freq, backupHour: hour, backupMinute: minute, backupWeekday: weekday, backupDay: day));
                        final plan = BackupPlan(freq: freq, hour: hour, minute: minute, weekday: weekday, day: day);
                        await ScheduledBackup.schedule(enabled: true, plan: plan, lastMs: s.lastAutoBackupMs);
                        if (context.mounted) toast(context, 'Backup: ${ScheduledBackup.describe(plan)}');
                      }
                    },
                  ),
              ],
            ),
          ),
          const SectionTitle('Reminders'),
          KeyedSubtree(key: TourTargets.settingsReminders, child: const ReminderSettings()),
          const SectionTitle('Your data'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file_rounded),
                  title: const Text('Import from Hysab Kytab'),
                  subtitle: const Text('Bring your old Excel export into this app'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ImportScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined),
                  title: const Text('Backup'),
                  subtitle: const Text('Save all your data to a file you choose'),
                  onTap: () => run(() async {
                    final r = await BackupService.backup(db);
                    if (r.ok) n.update((x) => x.copyWith(lastSharedBackupMs: DateTime.now().millisecondsSinceEpoch));
                    return r;
                  }),
                ),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Backup and share'),
                  subtitle: const Text('Send a backup to Drive, WhatsApp, email…'),
                  onTap: () => run(() async {
                    final r = await BackupService.shareBackup(db);
                    if (r.ok) n.update((x) => x.copyWith(lastSharedBackupMs: DateTime.now().millisecondsSinceEpoch));
                    return r;
                  }),
                ),
                ListTile(
                  leading: const Icon(Icons.settings_backup_restore_rounded),
                  title: const Text('Restore'),
                  subtitle: const Text('Replace everything with a backup file'),
                  onTap: () async {
                    if (!await confirm(context, 'Restore from backup?', 'All current data will be replaced by the backup. This cannot be undone.', action: 'Choose file')) return;
                    await run(() => BackupService.restore(db));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.table_rows_rounded),
                  title: const Text('Export as CSV'),
                  subtitle: const Text('All transactions in a simple spreadsheet file'),
                  onTap: () => run(() => BackupService.exportCsv(db)),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Export & share'),
                  subtitle: const Text('Export all your data to Excel'),
                  onTap: () => run(() => BackupService.exportExcel(db)),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_sweep_outlined, color: AppColors.expense),
                  title: const Text('Wipe all data', style: TextStyle(color: AppColors.expense)),
                  subtitle: const Text('Clears everything in the app'),
                  onTap: () async {
                    if (!await confirm(context, 'Wipe ALL data?', 'Every account, transaction, budget and goal will be deleted. Make a backup first if you might need it.', action: 'Wipe everything')) return;
                    await db.wipeAll();
                    await seedIfEmpty(db);
                    if (context.mounted) toast(context, 'All data wiped.');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.path, required this.name, this.size = 64});
  final String? path;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final has = path != null && File(path!).existsSync();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: AppColors.teal.withValues(alpha: 0.25),
      backgroundImage: has ? FileImage(File(path!)) : null,
      child: has
          ? null
          : (name.trim().isEmpty
              ? Icon(Icons.person_rounded, size: size * 0.55, color: AppColors.tealDeep)
              : Text(name.trim()[0].toUpperCase(), style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w700, color: AppColors.tealDeep))),
    );
  }
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final _name = TextEditingController(text: ref.read(settingsProvider).name);
  late final _age = TextEditingController(text: ref.read(settingsProvider).age == 0 ? '' : '${ref.read(settingsProvider).age}');
  // Edits stay here until Save is pressed, so nothing changes by accident.
  late String _gender = ref.read(settingsProvider).gender;
  late String _occupation = _isKnownOccupation(ref.read(settingsProvider).occupation) ? ref.read(settingsProvider).occupation : (ref.read(settingsProvider).occupation.isEmpty ? '' : 'Other');
  late final _occCustom = TextEditingController(text: _isKnownOccupation(ref.read(settingsProvider).occupation) ? '' : ref.read(settingsProvider).occupation);

  static bool _isKnownOccupation(String v) => v.isEmpty || occupations.any((o) => o.$1 == v && o.$1 != 'Other');

  /// What gets saved: the chosen option, or whatever you typed under "Other".
  String get _occ => _occupation == 'Other' ? _occCustom.text.trim() : _occupation;
  late String? _avatar = ref.read(settingsProvider).avatarPath;

  bool get _dirty {
    final s = ref.read(settingsProvider);
    final age = int.tryParse(_age.text) ?? 0;
    return _name.text.trim() != s.name || age != s.age || _gender != s.gender || _occ != s.occupation || _avatar != s.avatarPath;
  }

  Future<void> _save() async {
    final a = int.tryParse(_age.text) ?? 0;
    ref.read(settingsProvider.notifier).update((x) => x.copyWith(
          name: _name.text.trim(),
          age: (a > 0 && a < 120) ? a : 0,
          gender: _gender,
          occupation: _occ,
          avatarPath: _avatar,
        ));
    toast(context, 'Profile saved');
    setState(() {});
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final txCount = ref.watch(transactionsProvider).value?.length ?? 0;
    final activeAccounts = ref.watch(accountsProvider).value?.length ?? 0;

    final dirty = _dirty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await confirm(context, 'Discard changes?', 'You have unsaved changes to your profile.', action: 'Discard');
        if (discard == true && context.mounted) Navigator.of(context).pop();
      },
      child: PageScaffold(
      title: 'Profile',
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Opacity(
            opacity: dirty ? 1 : 0.45,
            child: GradientButton(label: dirty ? 'SAVE CHANGES' : 'SAVED', icon: dirty ? Icons.check_rounded : Icons.done_all_rounded, onPressed: dirty ? _save : () {}),
          ),
        ),
      ),
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Column(
          children: [
            Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 3),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: ProfileAvatar(path: _avatar, name: _name.text.trim(), size: 96),
                ),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () async {
                        final path = await pickAndStoreImage(folder: 'profile', maxSize: 512);
                        if (path != null) setState(() => _avatar = path);
                      },
                      child: const Padding(padding: EdgeInsets.all(9), child: Icon(Icons.camera_alt_rounded, color: AppColors.tealDeep, size: 20)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(_name.text.trim().isEmpty ? 'Your name' : _name.text.trim(), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
            if (_occ.isNotEmpty) Text(_occ, style: const TextStyle(color: Colors.white70, fontSize: 13.5)),
            if (_avatar != null)
              TextButton(
                onPressed: () => setState(() => _avatar = null),
                child: const Text('Remove photo', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
              ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Row(
            children: [
              Expanded(child: _ProfileStat(icon: Icons.account_balance_wallet_rounded, label: 'Active accounts', value: '$activeAccounts', color: AppColors.teal)),
              const SizedBox(width: 12),
              Expanded(child: _ProfileStat(icon: Icons.receipt_long_rounded, label: 'Transactions', value: '$txCount', color: AppColors.periwinkle)),
            ],
          ),
          const _Head(Icons.badge_rounded, 'About you'),
          SoftCard(
            child: Column(
              children: [
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_outline_rounded)),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Age', counterText: '', prefixIcon: Icon(Icons.cake_outlined)),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          const _Head(Icons.wc_rounded, 'Gender'),
          SoftCard(child: GenderRow(value: _gender, onChanged: (v) => setState(() => _gender = v))),
          const _Head(Icons.work_outline_rounded, 'I am a\u2026'),
          SoftCard(
            child: Column(
              children: [
                for (final row in [occupations.sublist(0, 4), occupations.sublist(4)])
                  Padding(
                    padding: EdgeInsets.only(bottom: identical(row, occupations) ? 0 : 8),
                    child: Row(
                      children: [
                        for (var i = 0; i < row.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _occupation = _occupation == row[i].$1 ? '' : row[i].$1),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  gradient: _occupation == row[i].$1 ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
                                  color: _occupation == row[i].$1 ? null : scheme.primary.withValues(alpha: 0.09),
                                  border: Border.all(color: _occupation == row[i].$1 ? Colors.transparent : scheme.outlineVariant),
                                ),
                                child: Column(
                                  children: [
                                    Icon(row[i].$2, size: 22, color: _occupation == row[i].$1 ? Colors.white : scheme.primary),
                                    const SizedBox(height: 4),
                                    FittedBox(fit: BoxFit.scaleDown, child: Text(row[i].$1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: _occupation == row[i].$1 ? Colors.white : scheme.onSurface))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  alignment: Alignment.topCenter,
                  child: _occupation == 'Other'
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: TextField(
                            controller: _occCustom,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'Type what you do', prefixIcon: Icon(Icons.edit_rounded)),
                            onChanged: (_) => setState(() {}),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.teal.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
            child: Row(
              children: [
                const Icon(Icons.lock_outline_rounded, color: AppColors.teal),
                const SizedBox(width: 10),
                Expanded(child: Text('Your profile stays on this phone. There is no account, no login, and nothing is sent to any server.', style: Theme.of(context).textTheme.bodySmall)),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle])),
              child: Icon(icon, color: Colors.white, size: 17),
            ),
            const SizedBox(width: 10),
            Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.icon, required this.label, required this.value, required this.color});
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.08)]),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(13)),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
                  Text(label, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'About',
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(colors: AppColors.headerLight, begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
              child: const Icon(Icons.account_balance_wallet_rounded, size: 46, color: Colors.white),
            ),
          ),
          const SizedBox(height: 16),
          Center(child: Text('Hysab Barabar', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700))),
          const Center(child: Text('Version 1.0.0')),
          const SizedBox(height: 24),
          const SoftCard(
            child: Text(
              'Hysab Barabar is a free, private, offline expense tracker. Everything you enter stays on your device. '
              'There are no accounts, no ads and no servers, so it keeps working long after any online service closes.\n\n'
              'Use Backup regularly and keep the file somewhere safe: it is the only copy of your data besides this phone.',
            ),
          ),
        ],
      ),
    );
  }
}

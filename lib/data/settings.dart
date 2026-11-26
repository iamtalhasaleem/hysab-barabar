import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../util/format.dart';

const currencies = <String, String>{
  'PKR': 'Pakistani Rupee',
  'USD': 'US Dollar',
  'EUR': 'Euro',
  'GBP': 'British Pound',
  'AED': 'UAE Dirham',
  'SAR': 'Saudi Riyal',
  'QAR': 'Qatari Riyal',
  'KWD': 'Kuwaiti Dinar',
  'OMR': 'Omani Rial',
  'BHD': 'Bahraini Dinar',
  'INR': 'Indian Rupee',
  'BDT': 'Bangladeshi Taka',
  'LKR': 'Sri Lankan Rupee',
  'NPR': 'Nepalese Rupee',
  'AFN': 'Afghan Afghani',
  'CAD': 'Canadian Dollar',
  'AUD': 'Australian Dollar',
  'NZD': 'New Zealand Dollar',
  'CNY': 'Chinese Yuan',
  'JPY': 'Japanese Yen',
  'KRW': 'South Korean Won',
  'MYR': 'Malaysian Ringgit',
  'SGD': 'Singapore Dollar',
  'IDR': 'Indonesian Rupiah',
  'THB': 'Thai Baht',
  'TRY': 'Turkish Lira',
  'EGP': 'Egyptian Pound',
  'ZAR': 'South African Rand',
  'NGN': 'Nigerian Naira',
  'CHF': 'Swiss Franc',
  'SEK': 'Swedish Krona',
  'RUB': 'Russian Ruble',
  'BRL': 'Brazilian Real',
  'MXN': 'Mexican Peso',
};

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

class AppSettings {
  const AppSettings({
    this.name = '',
    this.avatarPath,
    this.currency = 'PKR',
    this.decimals = 0,
    this.fyStartMonth = 1,
    this.themeMode = 0,
    this.passcodeHash,
    this.biometric = false,
    this.travelOn = false,
    this.travelCurrency = 'USD',
    this.travelRate = '',
    this.dailyReminder = false,
    this.dailyHour = 21,
    this.dailyMinute = 0,
    this.dailySecond = 0,
    this.snoozeSeconds = 1800,
    this.snoozeEnabled = true,
    this.backupDay = 1,
    this.backupWeekday = 7,
    this.backupMinute = 0,
    this.backupHour = 21,
    this.backupFreq = 1,
    this.budgetAlerts = true,
    this.weeklySummary = true,
    this.passcodeNudgeDismissed = false,
    this.lastIncomeCat = 0,
    this.lastExpenseCat = 0,
    this.lastAccountId = 0,
    this.tourDone = false,
    this.backupNudgeSnoozeMs = 0,
    this.lastSharedBackupMs = 0,
    this.lastAutoBackupMs = 0,
    this.autoBackup = true,
    this.hideBalances = false,
    this.onboarded = false,
    this.occupation = '',
    this.gender = '',
    this.age = 0,
    this.homeCardOrder = const [],
    this.moneyCardOrder = const [],
    this.categoryOrder = const [],
    this.notificationsOn = true,
  });

  final String name;
  final String? avatarPath;
  final String currency;
  final int decimals;
  final int fyStartMonth; // 1-12
  final int themeMode; // 0 system, 1 light, 2 dark
  final String? passcodeHash;
  final bool biometric;
  final bool travelOn;
  final String travelCurrency;
  final String travelRate;
  final bool dailyReminder;
  final int dailyHour;
  final int dailyMinute;
  final int dailySecond;
  final int snoozeSeconds;
  final bool snoozeEnabled;
  final int backupDay;
  final int backupWeekday;
  final int backupMinute;
  final int backupHour;
  final int backupFreq;
  final bool budgetAlerts;
  final bool weeklySummary;
  final bool passcodeNudgeDismissed;
  final int lastIncomeCat;
  final int lastExpenseCat;
  final int lastAccountId;
  final bool tourDone;
  final int backupNudgeSnoozeMs;
  final int lastSharedBackupMs;
  final int lastAutoBackupMs;
  final bool autoBackup;
  final bool hideBalances;
  final bool onboarded;
  final String occupation;
  final String gender;
  final int age; // 0 = not set

  /// Order of the tiles on the balance card (keys like total, income, expense, acc:3).
  final List<String> homeCardOrder;
  final List<String> moneyCardOrder;

  /// Category ids in the order the user arranged them (empty = most used first).
  final List<String> categoryOrder;

  /// Master switch for every notification (reminders and the daily nudge).
  final bool notificationsOn;

  bool get hasPasscode => passcodeHash != null;
  ThemeMode get theme => ThemeMode.values[themeMode];

  AppSettings copyWith({
    String? name,
    Object? avatarPath = _keep,
    String? currency,
    int? decimals,
    int? fyStartMonth,
    int? themeMode,
    Object? passcodeHash = _keep,
    bool? biometric,
    bool? travelOn,
    String? travelCurrency,
    String? travelRate,
    bool? dailyReminder,
    int? dailyHour,
    int? dailyMinute,
    int? dailySecond,
    int? snoozeSeconds,
    bool? snoozeEnabled,
    int? backupDay,
    int? backupWeekday,
    int? backupMinute,
    int? backupHour,
    int? backupFreq,
    bool? budgetAlerts,
    bool? weeklySummary,
    bool? passcodeNudgeDismissed,
    int? lastIncomeCat,
    int? lastExpenseCat,
    int? lastAccountId,
    bool? tourDone,
    int? backupNudgeSnoozeMs,
    int? lastSharedBackupMs,
    int? lastAutoBackupMs,
    bool? autoBackup,
    bool? hideBalances,
    bool? onboarded,
    String? occupation,
    String? gender,
    int? age,
    List<String>? homeCardOrder,
    List<String>? moneyCardOrder,
    List<String>? categoryOrder,
    bool? notificationsOn,
  }) =>
      AppSettings(
        name: name ?? this.name,
        avatarPath: identical(avatarPath, _keep) ? this.avatarPath : avatarPath as String?,
        currency: currency ?? this.currency,
        decimals: decimals ?? this.decimals,
        fyStartMonth: fyStartMonth ?? this.fyStartMonth,
        themeMode: themeMode ?? this.themeMode,
        passcodeHash: identical(passcodeHash, _keep) ? this.passcodeHash : passcodeHash as String?,
        biometric: biometric ?? this.biometric,
        travelOn: travelOn ?? this.travelOn,
        travelCurrency: travelCurrency ?? this.travelCurrency,
        travelRate: travelRate ?? this.travelRate,
        dailyReminder: dailyReminder ?? this.dailyReminder,
        dailyHour: dailyHour ?? this.dailyHour,
        dailyMinute: dailyMinute ?? this.dailyMinute,
        dailySecond: dailySecond ?? this.dailySecond,
        snoozeSeconds: snoozeSeconds ?? this.snoozeSeconds,
        snoozeEnabled: snoozeEnabled ?? this.snoozeEnabled,
        backupDay: backupDay ?? this.backupDay,
        backupWeekday: backupWeekday ?? this.backupWeekday,
        backupMinute: backupMinute ?? this.backupMinute,
        backupHour: backupHour ?? this.backupHour,
        backupFreq: backupFreq ?? this.backupFreq,
        budgetAlerts: budgetAlerts ?? this.budgetAlerts,
        weeklySummary: weeklySummary ?? this.weeklySummary,
        passcodeNudgeDismissed: passcodeNudgeDismissed ?? this.passcodeNudgeDismissed,
        lastIncomeCat: lastIncomeCat ?? this.lastIncomeCat,
        lastExpenseCat: lastExpenseCat ?? this.lastExpenseCat,
        lastAccountId: lastAccountId ?? this.lastAccountId,
        tourDone: tourDone ?? this.tourDone,
        backupNudgeSnoozeMs: backupNudgeSnoozeMs ?? this.backupNudgeSnoozeMs,
        lastSharedBackupMs: lastSharedBackupMs ?? this.lastSharedBackupMs,
        lastAutoBackupMs: lastAutoBackupMs ?? this.lastAutoBackupMs,
        autoBackup: autoBackup ?? this.autoBackup,
        hideBalances: hideBalances ?? this.hideBalances,
        onboarded: onboarded ?? this.onboarded,
        occupation: occupation ?? this.occupation,
        gender: gender ?? this.gender,
        age: age ?? this.age,
        homeCardOrder: homeCardOrder ?? this.homeCardOrder,
        moneyCardOrder: moneyCardOrder ?? this.moneyCardOrder,
        categoryOrder: categoryOrder ?? this.categoryOrder,
        notificationsOn: notificationsOn ?? this.notificationsOn,
      );

  static const Object _keep = Object();

  /// Start of the financial year containing [d].
  DateTime fyStart(DateTime d) {
    final y = d.month >= fyStartMonth ? d.year : d.year - 1;
    return DateTime(y, fyStartMonth);
  }
}

String hashPasscode(String code) =>
    sha256.convert(utf8.encode('hysab_barabar:$code')).toString();

class SettingsNotifier extends Notifier<AppSettings> {
  SharedPreferences? get _prefs => ref.read(prefsProvider);

  @override
  AppSettings build() {
    final p = ref.read(prefsProvider);
    final s = p == null
        ? const AppSettings()
        : AppSettings(
            name: p.getString('name') ?? '',
            avatarPath: p.getString('avatarPath'),
            currency: p.getString('currency') ?? 'PKR',
            decimals: p.getInt('decimals') ?? 0,
            fyStartMonth: p.getInt('fyStartMonth') ?? 1,
            themeMode: p.getInt('themeMode') ?? 0,
            passcodeHash: p.getString('passcodeHash'),
            biometric: p.getBool('biometric') ?? false,
            travelOn: p.getBool('travelOn') ?? false,
            travelCurrency: p.getString('travelCurrency') ?? 'USD',
            travelRate: p.getString('travelRate') ?? '',
            dailyReminder: p.getBool('dailyReminder') ?? false,
            dailyHour: p.getInt('dailyHour') ?? 21,
            dailyMinute: p.getInt('dailyMinute') ?? 0,
            dailySecond: p.getInt('dailySecond') ?? 0,
            snoozeSeconds: p.getInt('snoozeSeconds') ?? 1800,
            snoozeEnabled: p.getBool('snoozeEnabled') ?? true,
            backupDay: p.getInt('backupDay') ?? 1,
            backupWeekday: p.getInt('backupWeekday') ?? 7,
            backupMinute: p.getInt('backupMinute') ?? 0,
            backupHour: p.getInt('backupHour') ?? 21,
            backupFreq: p.getInt('backupFreq') ?? 1,
            budgetAlerts: p.getBool('budgetAlerts') ?? true,
            weeklySummary: p.getBool('weeklySummary') ?? true,
            passcodeNudgeDismissed: p.getBool('passcodeNudgeDismissed') ?? false,
            lastIncomeCat: p.getInt('lastIncomeCat') ?? 0,
            lastExpenseCat: p.getInt('lastExpenseCat') ?? 0,
            lastAccountId: p.getInt('lastAccountId') ?? 0,
            tourDone: p.getBool('tourDone') ?? false,
            backupNudgeSnoozeMs: p.getInt('backupNudgeSnoozeMs') ?? 0,
            lastSharedBackupMs: p.getInt('lastSharedBackupMs') ?? 0,
            lastAutoBackupMs: p.getInt('lastAutoBackupMs') ?? 0,
            autoBackup: p.getBool('autoBackup') ?? true,
            hideBalances: p.getBool('hideBalances') ?? false,
            onboarded: p.getBool('onboarded') ?? false,
            occupation: p.getString('occupation') ?? '',
            gender: p.getString('gender') ?? '',
            age: p.getInt('age') ?? 0,
            homeCardOrder: p.getStringList('homeCardOrder') ?? const [],
            moneyCardOrder: p.getStringList('moneyCardOrder') ?? const [],
            categoryOrder: p.getStringList('categoryOrder') ?? const [],
            notificationsOn: p.getBool('notificationsOn') ?? true,
          );
    Money.configure(s.currency, s.decimals, hide: s.hideBalances);
    return s;
  }

  void _set(AppSettings s) {
    Money.configure(s.currency, s.decimals, hide: s.hideBalances);
    state = s;
    final p = _prefs;
    if (p == null) return;
    p.setString('name', s.name);
    s.avatarPath == null ? p.remove('avatarPath') : p.setString('avatarPath', s.avatarPath!);
    p.setString('currency', s.currency);
    p.setInt('decimals', s.decimals);
    p.setInt('fyStartMonth', s.fyStartMonth);
    p.setInt('themeMode', s.themeMode);
    s.passcodeHash == null ? p.remove('passcodeHash') : p.setString('passcodeHash', s.passcodeHash!);
    p.setBool('biometric', s.biometric);
    p.setBool('travelOn', s.travelOn);
    p.setString('travelCurrency', s.travelCurrency);
    p.setString('travelRate', s.travelRate);
    p.setBool('dailyReminder', s.dailyReminder);
    p.setInt('dailyHour', s.dailyHour);
    p.setInt('dailyMinute', s.dailyMinute);
    p.setInt('dailySecond', s.dailySecond);
    p.setInt('snoozeSeconds', s.snoozeSeconds);
    p.setBool('snoozeEnabled', s.snoozeEnabled);
    p.setInt('backupDay', s.backupDay);
    p.setInt('backupWeekday', s.backupWeekday);
    p.setInt('backupMinute', s.backupMinute);
    p.setInt('backupHour', s.backupHour);
    p.setInt('backupFreq', s.backupFreq);
    p.setBool('budgetAlerts', s.budgetAlerts);
    p.setBool('weeklySummary', s.weeklySummary);
    p.setBool('passcodeNudgeDismissed', s.passcodeNudgeDismissed);
    p.setInt('lastIncomeCat', s.lastIncomeCat);
    p.setInt('lastExpenseCat', s.lastExpenseCat);
    p.setInt('lastAccountId', s.lastAccountId);
    p.setBool('tourDone', s.tourDone);
    p.setInt('backupNudgeSnoozeMs', s.backupNudgeSnoozeMs);
    p.setInt('lastSharedBackupMs', s.lastSharedBackupMs);
    p.setInt('lastAutoBackupMs', s.lastAutoBackupMs);
    p.setBool('autoBackup', s.autoBackup);
    p.setBool('hideBalances', s.hideBalances);
    p.setBool('onboarded', s.onboarded);
    p.setString('occupation', s.occupation);
    p.setString('gender', s.gender);
    p.setInt('age', s.age);
    p.setStringList('homeCardOrder', s.homeCardOrder);
    p.setStringList('moneyCardOrder', s.moneyCardOrder);
    p.setStringList('categoryOrder', s.categoryOrder);
    p.setBool('notificationsOn', s.notificationsOn);
  }

  void update(AppSettings Function(AppSettings) f) => _set(f(state));
}

/// Overridden in main() with the loaded SharedPreferences.
final prefsProvider = Provider<SharedPreferences?>((ref) => null);

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/notifications.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';

/// The daily expense reminder and the "Remind me later" delay. Lives in Settings.
class ReminderSettings extends ConsumerWidget {
  const ReminderSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final timeText = DateFormat('h:mm:ss a').format(DateTime(2000, 1, 1, s.dailyHour, s.dailyMinute, s.dailySecond));

    Future<void> setDaily(bool on, {(int, int, int)? at}) async {
      final t = at ?? (s.dailyHour, s.dailyMinute, s.dailySecond);
      if (on) {
        final ok = await ReminderService.instance.requestPermission();
        if (!ok && context.mounted) {
          toast(context, 'Notifications are blocked. Allow them in your phone settings to get the reminder.');
        }
        n.update((x) => x.copyWith(dailyReminder: true, dailyHour: t.$1, dailyMinute: t.$2, dailySecond: t.$3));
        await ReminderService.instance.scheduleDaily(t.$1, t.$2, t.$3);
      } else {
        n.update((x) => x.copyWith(dailyReminder: false));
        await ReminderService.instance.cancelDaily();
      }
    }

    return Column(
      children: [
          SoftCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: AppColors.teal.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.edit_calendar_rounded, color: AppColors.teal),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('Daily expense reminder', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
                    Switch(value: s.dailyReminder, onChanged: setDaily),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  alignment: Alignment.topCenter,
                  child: s.dailyReminder
                      ? Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: _ClockTile(
                            icon: Icons.schedule_rounded,
                            color: AppColors.teal,
                            text: 'Every day at $timeText',
                            onTap: () async {
                              final t = await _pickClock(context, 'Remind me every day at', s.dailyHour, s.dailyMinute, s.dailySecond);
                              if (t != null) await setDaily(true, at: t);
                            },
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SoftCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: AppColors.periwinkle.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.snooze_rounded, color: AppColors.periwinkle),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('Remind me later', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
                    Switch(
                      value: s.snoozeEnabled,
                      onChanged: (v) async {
                        n.update((x) => x.copyWith(snoozeEnabled: v));
                        ReminderService.snoozeOn = v;
                        if (s.dailyReminder && s.notificationsOn) await ReminderService.instance.scheduleDaily(s.dailyHour, s.dailyMinute, s.dailySecond);
                      },
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  alignment: Alignment.topCenter,
                  child: s.snoozeEnabled
                      ? Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: _ClockTile(
                            icon: Icons.timer_outlined,
                            color: AppColors.periwinkle,
                            text: 'After ${_durationText(s.snoozeSeconds)}',
                            onTap: () async {
                              final d = await _pickDuration(context, 'Remind me later after', Duration(seconds: s.snoozeSeconds), seconds: true);
                              if (d != null) n.update((x) => x.copyWith(snoozeSeconds: d.inSeconds < 10 ? 60 : d.inSeconds));
                            },
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String _durationText(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final sec = seconds % 60;
  final parts = [if (h > 0) '$h hr', if (m > 0) '$m min', if (sec > 0) '$sec sec'];
  return parts.isEmpty ? '1 min' : parts.join(' ');
}

/// Three scrolling wheels: hours, minutes, seconds.
class _DurationWheels extends StatefulWidget {
  const _DurationWheels({required this.initial, required this.onChanged, this.seconds = true});
  final bool seconds;
  final Duration initial;
  final ValueChanged<Duration> onChanged;

  @override
  State<_DurationWheels> createState() => _DurationWheelsState();
}

class _DurationWheelsState extends State<_DurationWheels> {
  late int _h = widget.initial.inHours.clamp(0, 23);
  late int _m = widget.initial.inMinutes % 60;
  late int _s = widget.initial.inSeconds % 60;

  void _emit() => widget.onChanged(Duration(hours: _h, minutes: _m, seconds: _s));

  Widget _wheel(String unit, int count, int initial, ValueChanged<int> onPick) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(unit, style: Theme.of(context).textTheme.labelMedium),
          SizedBox(
            height: 150,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(height: 40, decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14))),
                ListWheelScrollView.useDelegate(
                  controller: FixedExtentScrollController(initialItem: initial),
                  itemExtent: 40,
                  diameterRatio: 1.6,
                  perspective: 0.004,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (i) {
                    onPick(i % count);
                    _emit();
                  },
                  // Endless: after 59 comes 00 again.
                  childDelegate: ListWheelChildLoopingListDelegate(
                    children: [for (var i = 0; i < count; i++) Center(child: Text(i.toString().padLeft(2, '0'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)))],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          _wheel('Hours', 24, _h, (v) => _h = v),
          _wheel('Minutes', 60, _m, (v) => _m = v),
          if (widget.seconds) _wheel('Seconds', 60, _s, (v) => _s = v),
        ],
      );
}

/// Shared clock sheet: the same scrolling wheels for the daily time and the snooze delay.
Future<Duration?> _pickDuration(BuildContext context, String title, Duration initial, {required bool seconds}) async {
  var picked = initial;
  final ok = await showAppSheet<bool>(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: Theme.of(ctx).textTheme.titleLarge),
        const SizedBox(height: 8),
        _DurationWheels(initial: initial, seconds: seconds, onChanged: (d) => picked = d),
        const SizedBox(height: 12),
        GradientButton(label: 'Save', onPressed: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  return ok == true ? picked : null;
}

class _ClockTile extends StatelessWidget {
  const _ClockTile({required this.icon, required this.color, required this.text, required this.onTap});
  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
              Text('Change', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
}

/// A 12-hour clock with hour, minute, second and AM / PM wheels.
Future<(int, int, int)?> _pickClock(BuildContext context, String title, int hour24, int minute, int second) async {
  var h = hour24;
  var m = minute;
  var sec = second;
  final ok = await showAppSheet<bool>(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: Theme.of(ctx).textTheme.titleLarge),
        const SizedBox(height: 8),
        ClockWheels(hour24: hour24, minute: minute, second: second, onChanged: (a, b, c) {
          h = a;
          m = b;
          sec = c;
        }),
        const SizedBox(height: 12),
        GradientButton(label: 'Save', onPressed: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  return ok == true ? (h, m, sec) : null;
}

class ClockWheels extends StatefulWidget {
  const ClockWheels({super.key, required this.hour24, required this.minute, this.second = 0, this.showSeconds = true, required this.onChanged});
  final bool showSeconds;
  final int hour24;
  final int minute;
  final int second;
  final void Function(int hour24, int minute, int second) onChanged;

  @override
  State<ClockWheels> createState() => _ClockWheelsState();
}

class _ClockWheelsState extends State<ClockWheels> {
  late int _h12 = widget.hour24 % 12 == 0 ? 12 : widget.hour24 % 12; // 1..12
  late int _m = widget.minute;
  late int _s = widget.second;
  late bool _pm = widget.hour24 >= 12;

  void _emit() => widget.onChanged((_h12 % 12) + (_pm ? 12 : 0), _m, _s);

  Widget _wheel(String unit, int count, int initial, String Function(int) label, ValueChanged<int> onPick, {bool loop = true}) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(unit, style: Theme.of(context).textTheme.labelMedium),
          SizedBox(
            height: 150,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(height: 40, decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14))),
                ListWheelScrollView.useDelegate(
                  controller: FixedExtentScrollController(initialItem: initial),
                  itemExtent: 40,
                  diameterRatio: 1.6,
                  perspective: 0.004,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (i) {
                    onPick(i % count);
                    _emit();
                  },
                  childDelegate: loop
                      ? ListWheelChildLoopingListDelegate(children: [for (var i = 0; i < count; i++) Center(child: Text(label(i), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)))])
                      : ListWheelChildListDelegate(children: [for (var i = 0; i < count; i++) Center(child: Text(label(i), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)))]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          _wheel('Hour', 12, _h12 - 1, (i) => '${i + 1}', (v) => _h12 = v + 1),
          _wheel('Minute', 60, _m, (i) => i.toString().padLeft(2, '0'), (v) => _m = v),
          if (widget.showSeconds) _wheel('Second', 60, _s, (i) => i.toString().padLeft(2, '0'), (v) => _s = v),
          _wheel('', 2, _pm ? 1 : 0, (i) => i == 0 ? 'AM' : 'PM', (v) => _pm = v == 1, loop: false),
        ],
      );
}

/// A little calendar of the days 1-31 to pick the day of the month.
class MonthDayGrid extends StatelessWidget {
  const MonthDayGrid({super.key, required this.day, required this.onChanged});
  final int day;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget cell(int d) {
      final on = d == day;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(d),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.all(2.5),
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: on ? const LinearGradient(colors: [AppColors.teal, AppColors.periwinkle]) : null,
              color: on ? null : scheme.primary.withValues(alpha: 0.08),
            ),
            child: Center(child: Text('$d', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: on ? Colors.white : scheme.onSurface))),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var row = 0; row < 5; row++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                if (row * 7 + c + 1 <= 31) cell(row * 7 + c + 1) else const Expanded(child: SizedBox(height: 38)),
            ],
          ),
      ],
    );
  }
}

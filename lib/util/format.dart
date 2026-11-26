import 'package:intl/intl.dart';

/// Display configuration, kept in sync with Settings.
class Money {
  static String code = 'PKR';
  static int decimals = 0;

  /// When true every amount in the app is masked (privacy mode).
  static bool hidden = false;

  /// The currency to print next to an amount: empty while amounts are hidden.
  static String get shownCode => hidden ? '' : code;

  static void configure(String c, int d, {bool hide = false}) {
    code = c;
    decimals = d;
    hidden = hide;
  }
}

/// Formats integer minor units as e.g. "PKR 1,250" (decimals per Settings).
String formatMoney(int minor, {bool sign = false, bool withCode = true}) {
  if (Money.hidden) return '****'; // the currency is hidden too
  final neg = minor < 0;
  final abs = minor.abs();
  String body;
  if (Money.decimals <= 0) {
    body = NumberFormat.decimalPattern().format((abs / 100).round());
  } else {
    body = NumberFormat.decimalPatternDigits(decimalDigits: 2).format(abs / 100);
  }
  final prefix = neg ? '-' : (sign && minor > 0 ? '+' : '');
  final c = withCode ? '${Money.code} ' : '';
  return '$c$prefix$body';
}

/// Parses user text like "1,250.5" into minor units. Returns null if invalid.
int? parseMinor(String text) {
  final t = text.trim().replaceAll(',', '');
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return (v * 100).round();
}

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == -1) return 'Yesterday';
  return DateFormat('EEE, d MMM yyyy').format(d);
}

String monthLabel(DateTime d) => DateFormat('MMMM yyyy').format(d);


/// Imported accounts all arrive as "cash". This guesses a better type from the
/// account's name (Bank, Wallet, Savings, Card) so icons and labels make sense.
String inferAccountType(String name, String stored) {
  if (stored != 'cash') return stored;
  final n = name.toLowerCase();
  if (RegExp(r'bank|hbl|ubl|mcb|meezan|alfalah|askari|faysal|allied|habib|nbp|standard chartered').hasMatch(n)) return 'bank';
  if (RegExp(r'wallet|easypaisa|jazz|sadapay|nayapay|upaisa').hasMatch(n)) return 'wallet';
  if (n.contains('saving')) return 'savings';
  if (RegExp(r'card|credit|debit').hasMatch(n)) return 'card';
  return 'cash';
}

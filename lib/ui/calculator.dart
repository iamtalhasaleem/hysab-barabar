import 'package:material_ui/material_ui.dart';

import 'kit.dart';

/// Evaluates a simple expression with + - × ÷ and decimals. Null if invalid.
double? evaluateExpression(String input) {
  final s = input.replaceAll('×', '*').replaceAll('÷', '/').replaceAll(',', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  var pos = 0;

  double? parseFactor() {
    var neg = false;
    if (pos < s.length && s[pos] == '-') {
      neg = true;
      pos++;
    }
    final start = pos;
    while (pos < s.length && (RegExp(r'[0-9.]').hasMatch(s[pos]))) {
      pos++;
    }
    if (start == pos) return null;
    final v = double.tryParse(s.substring(start, pos));
    if (v == null) return null;
    return neg ? -v : v;
  }

  double? parseTerm() {
    var v = parseFactor();
    if (v == null) return null;
    while (pos < s.length && (s[pos] == '*' || s[pos] == '/')) {
      final op = s[pos++];
      final r = parseFactor();
      if (r == null) return null;
      if (op == '/' && r == 0) return null;
      v = op == '*' ? v! * r : v! / r;
    }
    return v;
  }

  double? parseExpr() {
    var v = parseTerm();
    if (v == null) return null;
    while (pos < s.length && (s[pos] == '+' || s[pos] == '-')) {
      final op = s[pos++];
      final r = parseTerm();
      if (r == null) return null;
      v = op == '+' ? v! + r : v! - r;
    }
    return v;
  }

  final r = parseExpr();
  if (r == null || pos != s.length || r.isNaN || r.isInfinite) return null;
  return r;
}

/// Shows a calculator and returns the result text, or null if cancelled.
Future<String?> showCalculator(BuildContext context, {String initial = ''}) {
  return showAppSheet<String>(context, builder: (_) => _Calculator(initial: initial));
}

class _Calculator extends StatefulWidget {
  const _Calculator({required this.initial});
  final String initial;

  @override
  State<_Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_Calculator> {
  late String _expr = widget.initial;

  void _tap(String k) {
    setState(() {
      if (k == 'C') {
        _expr = '';
      } else if (k == '⌫') {
        _expr = _expr.isEmpty ? '' : _expr.substring(0, _expr.length - 1);
      } else if (k == '=') {
        final v = evaluateExpression(_expr);
        if (v != null) _expr = _fmt(v);
      } else {
        _expr += k;
      }
    });
  }

  String _fmt(double v) {
    final r = (v * 100).round() / 100;
    return r == r.truncateToDouble() ? r.toInt().toString() : r.toString();
  }

  @override
  Widget build(BuildContext context) {
    final result = evaluateExpression(_expr);
    const keys = [
      ['C', '÷', '×', '⌫'],
      ['7', '8', '9', '-'],
      ['4', '5', '6', '+'],
      ['1', '2', '3', '='],
      ['0', '.', '', ''],
    ];
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_expr.isEmpty ? '0' : _expr, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
              Text(result == null || _expr.isEmpty ? ' ' : '= ${_fmt(result)}', style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final row in keys)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                for (final k in row)
                  Expanded(
                    child: k.isEmpty
                        ? const SizedBox()
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FilledButton.tonal(
                              onPressed: () => _tap(k),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              child: Text(k, style: const TextStyle(fontSize: 20)),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        GradientButton(
          label: 'Use this amount',
          onPressed: result == null || result <= 0 ? null : () => Navigator.pop(context, _fmt(result)),
        ),
      ],
    );
  }
}

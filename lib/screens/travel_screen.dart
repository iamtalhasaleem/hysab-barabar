import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../ui/picker.dart';
import '../util/format.dart';
import 'widgets.dart';

/// Travel mode: when on, new transactions default to a foreign currency + rate.
class TravelScreen extends ConsumerStatefulWidget {
  const TravelScreen({super.key});

  @override
  ConsumerState<TravelScreen> createState() => _TravelScreenState();
}

class _TravelScreenState extends ConsumerState<TravelScreen> {
  late final _rate = TextEditingController(text: ref.read(settingsProvider).travelRate);

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final txs = (ref.watch(transactionsProvider).value ?? const <Transaction>[]).where((t) => t.fcCurrency != null).toList();
    final byCurrency = <String, int>{};
    for (final t in txs.where((t) => t.fcAmount != null)) {
      byCurrency.update(t.fcCurrency!, (v) => v + t.fcAmount!, ifAbsent: () => t.fcAmount!);
    }

    return PageScaffold(
      title: 'Travel Mode',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.flight_takeoff_rounded, color: AppColors.teal),
                  title: const Text('Travel mode', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('New transactions start in the foreign currency below and convert to your home currency automatically.'),
                  value: s.travelOn,
                  onChanged: (v) => n.update((x) => x.copyWith(travelOn: v)),
                ),
                const SizedBox(height: 8),
                PickerField(
                  label: 'Foreign currency',
                  value: '${s.travelCurrency} \u00b7 ${currencies[s.travelCurrency] ?? ''}',
                  icon: Icons.currency_exchange_rounded,
                  onTap: () async {
                    final r = await showChoiceSheet<String>(
                      context,
                      title: 'Foreign currency',
                      selected: s.travelCurrency,
                      options: [for (final e in currencies.entries) ChoiceOption(value: e.key, label: e.key, subtitle: e.value)],
                    );
                    if (r != null) n.update((x) => x.copyWith(travelCurrency: r.value));
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: '1 ${s.travelCurrency} = ? ${Money.code}'),
                  onChanged: (v) => n.update((x) => x.copyWith(travelRate: v.trim())),
                ),
              ],
            ),
          ),
          if (byCurrency.isNotEmpty) ...[
            const SectionTitle('Spent abroad'),
            SoftCard(
              child: Column(
                children: [
                  for (final e in byCurrency.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)), const Spacer(), Text((e.value / 100).toStringAsFixed(2))]),
                    ),
                ],
              ),
            ),
          ],
          const SectionTitle('Travel transactions'),
          if (txs.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No foreign-currency transactions yet.')))
          else
            DayGroups(txs: txs),
        ],
      ),
    );
  }
}

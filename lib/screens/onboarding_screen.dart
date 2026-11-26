import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/profile_options.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/gender_row.dart';
import '../ui/kit.dart';
import 'import_screen.dart';

/// First-run sign-up: welcome, about you, age and gender, currency, ready.
/// Everything stays on the phone; there is no account or server.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _steps = 5;
  final _page = PageController();
  int _step = 0;

  late final _name = TextEditingController(text: ref.read(settingsProvider).name);
  late final _age = TextEditingController(text: ref.read(settingsProvider).age == 0 ? '' : '${ref.read(settingsProvider).age}');
  final _search = TextEditingController();
  late String _occupation = ref.read(settingsProvider).occupation;
  late String _gender = ref.read(settingsProvider).gender;
  late String _currency = ref.read(settingsProvider).currency;

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    _age.dispose();
    _search.dispose();
    super.dispose();
  }

  void _go(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    _page.animateToPage(step, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  bool get _canContinue => switch (_step) {
        1 => _name.text.trim().isNotEmpty,
        _ => true,
      };

  void _finish({bool importAfter = false}) {
    final nav = Navigator.of(context);
    final age = int.tryParse(_age.text.trim()) ?? 0;
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(
          name: _name.text.trim(),
          occupation: _occupation,
          gender: _gender,
          age: (age > 0 && age < 120) ? age : 0,
          currency: _currency,
          onboarded: true,
        ));
    if (importAfter) {
      WidgetsBinding.instance.addPostFrameCallback((_) => nav.push(MaterialPageRoute(builder: (_) => const ImportScreen())));
    }
  }

  void _skip() => ref.read(settingsProvider.notifier).update((s) => s.copyWith(onboarded: true));

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Container(
            height: MediaQuery.sizeOf(context).height * 0.42,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: dark ? AppColors.headerDark : AppColors.headerLight),
            ),
            child: Stack(children: [
              Positioned(top: -70, right: -50, child: _blob(230)),
              Positioned(bottom: -30, left: -60, child: _blob(180)),
            ]),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
                  child: Row(
                    children: [
                      if (_step > 0)
                        IconButton(onPressed: () => _go(_step - 1), icon: const Icon(Icons.arrow_back_rounded, color: Colors.white))
                      else
                        const SizedBox(width: 48),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              for (var i = 0; i < _steps; i++)
                                Expanded(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 300),
                                    height: 5,
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    decoration: BoxDecoration(
                                      color: i <= _step ? Colors.white : Colors.white.withValues(alpha: 0.3),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (_step < _steps - 1)
                        TextButton(onPressed: _skip, child: const Text('Skip', style: TextStyle(color: Colors.white)))
                      else
                        const SizedBox(width: 64),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _page,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [_welcome(), _aboutYou(), _ageGender(), _currencyStep(), _ready()],
                  ),
                ),
                if (_step < _steps - 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: GradientButton(
                      label: _step == 0 ? 'Get started' : 'Continue',
                      onPressed: _canContinue ? () => _go(_step + 1) : null,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      backgroundColor: scheme.surface,
    );
  }

  Widget _blob(double s) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.1)));

  /// White rounded sheet that holds a step's content.
  Widget _sheet({required IconData icon, required String title, required String subtitle, required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.2), border: Border.all(color: Colors.white54, width: 1.5)),
          child: Icon(icon, color: Colors.white, size: 38),
        ).animate(key: ValueKey('icon-$title')).scale(duration: 450.ms, curve: Curves.easeOutBack),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        ),
        const SizedBox(height: 18),
        Expanded(
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 26, offset: const Offset(0, 10))],
            ),
            child: child,
          ),
        ).animate(key: ValueKey('card-$title')).fadeIn(duration: 350.ms).slideY(begin: 0.06),
      ],
    );
  }

  Widget _welcome() {
    final points = <(IconData, String, String)>[
      (Icons.lock_rounded, 'Private', 'Your data never leaves this phone'),
      (Icons.wifi_off_rounded, 'Works offline', 'No account, no login, no servers'),
      (Icons.volunteer_activism_rounded, 'Free', 'No ads and no subscriptions, ever'),
    ];
    return _sheet(
      icon: Icons.account_balance_wallet_rounded,
      title: 'Welcome to\nHysab Barabar',
      subtitle: 'Track every rupee and keep your money balanced.',
      child: ListView(
        children: [
          for (var i = 0; i < points.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(color: AppColors.pastels[i * 2].withValues(alpha: 0.3), borderRadius: BorderRadius.circular(16)),
                    child: Icon(points[i].$1, color: AppColors.tealDeep),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(points[i].$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        Text(points[i].$3, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ).animate().fadeIn(delay: (150 * i).ms).slideX(begin: 0.1),
            ),
        ],
      ),
    );
  }

  Widget _aboutYou() {
    final scheme = Theme.of(context).colorScheme;
    return _sheet(
      icon: Icons.waving_hand_rounded,
      title: 'Tell us about you',
      subtitle: 'This only personalises the app. It stays on your phone.',
      child: ListView(
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_outline_rounded)),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          Text('I am a…', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final o in occupations)
                ChoiceChip(
                  avatar: Icon(o.$2, size: 18, color: _occupation == o.$1 ? Colors.white : scheme.primary),
                  label: Text(o.$1),
                  selected: _occupation == o.$1,
                  showCheckmark: false,
                  selectedColor: AppColors.teal,
                  labelStyle: TextStyle(color: _occupation == o.$1 ? Colors.white : scheme.onSurface, fontWeight: FontWeight.w600),
                  side: BorderSide(color: scheme.outlineVariant),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  onSelected: (_) => setState(() => _occupation = o.$1),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ageGender() {
    return _sheet(
      icon: Icons.cake_rounded,
      title: 'A little more',
      subtitle: 'Optional. You can change this any time in your profile.',
      child: ListView(
        children: [
          TextField(
            controller: _age,
            keyboardType: TextInputType.number,
            maxLength: 3,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Age', counterText: '', prefixIcon: Icon(Icons.cake_outlined)),
          ),
          const SizedBox(height: 20),
          Text('Gender', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          GenderRow(value: _gender, onChanged: (v) => setState(() => _gender = v)),
        ],
      ),
    );
  }

  Widget _currencyStep() {
    final q = _search.text.trim().toLowerCase();
    final list = currencies.entries.where((e) => q.isEmpty || e.key.toLowerCase().contains(q) || e.value.toLowerCase().contains(q)).toList();
    final scheme = Theme.of(context).colorScheme;
    return _sheet(
      icon: Icons.payments_rounded,
      title: 'Your currency',
      subtitle: 'Choose the currency you track your money in.',
      child: Column(
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'Search currency', prefixIcon: Icon(Icons.search_rounded), isDense: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final e = list[i];
                final sel = e.key == _currency;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: sel ? scheme.primary.withValues(alpha: 0.14) : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => _currency = e.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(e.value, style: Theme.of(context).textTheme.bodyMedium)),
                            if (sel) Icon(Icons.check_circle_rounded, color: scheme.primary),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _ready() {
    return _sheet(
      icon: Icons.check_circle_rounded,
      title: "You're all set${_name.text.trim().isEmpty ? '' : ', ${_name.text.trim().split(' ').first}'}!",
      subtitle: 'Your money, your phone, your privacy.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.teal.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.history_rounded, color: AppColors.teal),
                  const SizedBox(width: 10),
                  Text('Used Hysab Kytab before?', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                const Text('Bring all your accounts, categories and transactions over from your old Excel export. It takes a few seconds.'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _finish(importAfter: true),
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Import my old data'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                ),
              ],
            ),
          ),
          const Spacer(),
          GradientButton(label: 'Start fresh', icon: Icons.rocket_launch_rounded, onPressed: _finish),
        ],
      ),
    );
  }
}

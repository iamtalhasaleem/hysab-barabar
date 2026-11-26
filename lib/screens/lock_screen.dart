import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../theme/app_theme.dart';

/// Wraps the app; shows the passcode screen at launch and after the app has
/// been in the background for a while.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> with WidgetsBindingObserver {
  static const _relockAfter = Duration(seconds: 30);
  late bool _locked = ref.read(settingsProvider).hasPasscode;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final p = _pausedAt;
      if (p != null && DateTime.now().difference(p) > _relockAfter && ref.read(settingsProvider).hasPasscode) {
        setState(() => _locked = true);
      }
      _pausedAt = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPasscode = ref.watch(settingsProvider.select((s) => s.hasPasscode));
    final locked = _locked && hasPasscode;
    return Stack(
      children: [
        widget.child,
        if (locked)
          Positioned.fill(
            child: LockScreen(onUnlocked: () => setState(() => _locked = false)).animate().fadeIn(duration: 200.ms),
          ),
      ],
    );
  }
}

/// Curved gradient header with the app logo and name, used by the lock and
/// passcode screens. [subtitle] sits under the name.
class _LockHeader extends StatelessWidget {
  const _LockHeader({required this.subtitle, this.onClose});
  final String subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(44)),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: dark ? AppColors.headerDark : AppColors.headerLight),
      ),
      // The decorative circles live OUTSIDE the padding so they bleed to the
      // header's own edges instead of being cut by an inner rectangle.
      child: Stack(
        children: [
          Positioned(top: -70, right: -60, child: _blob(280, 0.11)),
          Positioned(bottom: -90, left: -70, child: _blob(250, 0.08)),
          Padding(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 8, 20, 34),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: onClose == null
                      ? const SizedBox(height: 48)
                      : IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded, color: Colors.white)),
                ),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 3),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 10))],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(25),
                    child: Image.asset('assets/icon/icon_full.png', width: 84, height: 84),
                  ),
                ).animate().scale(duration: 550.ms, curve: Curves.easeOutBack),
                const SizedBox(height: 16),
                const Text('Hysab Barabar', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.3))
                    .animate()
                    .fadeIn(delay: 150.ms)
                    .slideY(begin: 0.3),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 14)).animate().fadeIn(delay: 260.ms),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _blob(double size, double alpha) =>
      Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)));
}

/// 4-dot indicator + numeric keypad on the app surface. Calls [onComplete]
/// with the 4 digits; return true to accept, false to shake.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.onComplete, this.showBiometric = false, this.onBiometric});
  final Future<bool> Function(String code) onComplete;
  final bool showBiometric;
  final VoidCallback? onBiometric;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _code = '';
  bool _wrong = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _tap(String d) async {
    if (_code.length >= 4) return;
    HapticFeedback.selectionClick();
    setState(() {
      _code += d;
      _wrong = false;
    });
    if (_code.length == 4) {
      final ok = await widget.onComplete(_code);
      if (!mounted) return;
      if (!ok) {
        HapticFeedback.heavyImpact();
        _shake.forward(from: 0);
        setState(() => _wrong = true);
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
      if (mounted) setState(() => _code = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _wrong ? AppColors.expense : scheme.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            final t = _shake.value;
            final dx = (1 - t) * 14 * ((t * 14).floor().isEven ? 1 : -1);
            return Transform.translate(offset: Offset(_shake.isAnimating ? dx : 0, 0), child: child);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  margin: const EdgeInsets.symmetric(horizontal: 9),
                  width: i < _code.length ? 22 : 16,
                  height: i < _code.length ? 22 : 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _code.length ? accent : Colors.transparent,
                    border: Border.all(color: i < _code.length ? accent : scheme.outline, width: 2),
                    boxShadow: i < _code.length ? [BoxShadow(color: accent.withValues(alpha: 0.4), blurRadius: 10)] : null,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        for (var r = 0; r < 4; r++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final k in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['bio', '0', 'del']][r])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: k == 'bio'
                          ? (widget.showBiometric
                              ? IconButton(onPressed: widget.onBiometric, icon: Icon(Icons.fingerprint_rounded, size: 38, color: scheme.primary))
                              : const SizedBox())
                          : k == 'del'
                              ? IconButton(
                                  onPressed: () => setState(() => _code = _code.isEmpty ? '' : _code.substring(0, _code.length - 1)),
                                  icon: Icon(Icons.backspace_outlined, color: scheme.onSurfaceVariant, size: 26))
                              : Material(
                                  color: scheme.primary.withValues(alpha: 0.11),
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    splashColor: scheme.primary.withValues(alpha: 0.25),
                                    onTap: () => _tap(k),
                                    child: Center(child: Text(k, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w500, color: scheme.onSurface))),
                                  ),
                                ).animate().fadeIn(delay: (60 * r).ms, duration: 300.ms).scale(begin: const Offset(0.85, 0.85)),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.onUnlocked, this.onCancel, this.title = 'Welcome back'});
  final VoidCallback onUnlocked;

  /// When set (used for "show amounts"), shows a close button.
  final VoidCallback? onCancel;
  final String title;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  @override
  void initState() {
    super.initState();
    if (ref.read(settingsProvider).biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
    }
  }

  Future<void> _biometric() async {
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) return;
      final ok = await auth.authenticate(localizedReason: 'Unlock Hysab Barabar', biometricOnly: true);
      if (ok) widget.onUnlocked();
    } catch (_) {
      // Fall back to the passcode silently.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bio = ref.watch(settingsProvider.select((s) => s.biometric));
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          _LockHeader(subtitle: widget.title, onClose: widget.onCancel),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(0, 18, 0, MediaQuery.paddingOf(context).bottom + 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Enter your 4-digit passcode', style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 18),
                    PinPad(
                      showBiometric: bio,
                      onBiometric: _biometric,
                      onComplete: (code) async {
                        if (hashPasscode(code) == ref.read(settingsProvider).passcodeHash) {
                          widget.onUnlocked();
                          return true;
                        }
                        return false;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen "choose a passcode" flow (enter, then confirm). Returns the code.
Future<String?> askNewPasscode(BuildContext context) {
  return Navigator.of(context).push<String>(PageRouteBuilder(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (_, _, _) => const PasscodeSetupScreen(),
    transitionsBuilder: (_, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
}

class PasscodeSetupScreen extends StatefulWidget {
  const PasscodeSetupScreen({super.key});

  @override
  State<PasscodeSetupScreen> createState() => _PasscodeSetupScreenState();
}

class _PasscodeSetupScreenState extends State<PasscodeSetupScreen> {
  String? _first;
  String _message = '';

  @override
  Widget build(BuildContext context) {
    final confirming = _first != null;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          _LockHeader(subtitle: confirming ? 'Confirm your passcode' : 'Create a passcode', onClose: () => Navigator.of(context).pop()),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(0, 18, 0, MediaQuery.paddingOf(context).bottom + 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        _message.isNotEmpty ? _message : (confirming ? 'Enter the same 4 digits again' : 'Choose 4 digits you will remember'),
                        key: ValueKey('$confirming$_message'),
                        style: TextStyle(color: _message.isNotEmpty ? AppColors.expense : null),
                      ),
                    ),
                    const SizedBox(height: 18),
                    PinPad(
                      key: ValueKey(confirming),
                      onComplete: (code) async {
                        if (_first == null) {
                          setState(() {
                            _first = code;
                            _message = '';
                          });
                          return true;
                        }
                        if (code == _first) {
                          Navigator.of(context).pop(code);
                          return true;
                        }
                        setState(() {
                          _first = null;
                          _message = 'Those did not match. Start again.';
                        });
                        return false;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

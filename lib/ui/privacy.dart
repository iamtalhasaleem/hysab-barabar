import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/settings.dart';
import '../screens/lock_screen.dart';

/// Rebuilds every widget currently on screen without losing their state, so
/// masked/unmasked amounts update everywhere at once.
void rebuildAll() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

/// Asks the user to prove who they are before amounts are revealed.
/// Returns true when allowed. With no passcode set, nothing is asked.
Future<bool> authenticateToReveal(BuildContext context, WidgetRef ref) async {
  if (!ref.read(settingsProvider).hasPasscode) return true;
  final ok = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, _, _) => LockScreen(
        title: 'Show amounts',
        onUnlocked: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
      ),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
  return ok == true;
}

/// Hide amounts instantly; show them only after authentication (if set up).
Future<void> togglePrivacy(BuildContext context, WidgetRef ref) async {
  final n = ref.read(settingsProvider.notifier);
  final hidden = ref.read(settingsProvider).hideBalances;
  if (hidden) {
    if (!await authenticateToReveal(context, ref)) return;
    n.update((x) => x.copyWith(hideBalances: false));
  } else {
    n.update((x) => x.copyWith(hideBalances: true));
  }
  rebuildAll();
}

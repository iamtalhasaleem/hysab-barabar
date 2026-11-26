import 'package:material_ui/material_ui.dart';

import 'kit.dart';

/// "Exit Hysab Barabar?" bottom sheet, with the app logo, in the app's colours.
/// Returns true when the person confirms.
Future<bool> showExitSheet(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      final bottom = MediaQuery.paddingOf(ctx).bottom;
      return Container(
        padding: EdgeInsets.fromLTRB(24, 8, 24, bottom + 18),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.5],
            colors: [Color.alphaBlend(const Color(0xFF5870C8).withValues(alpha: 0.28), scheme.surface), scheme.surface],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(icon: const Icon(Icons.close_rounded, size: 28), tooltip: 'Stay', onPressed: () => Navigator.pop(ctx, false)),
            ),
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                boxShadow: [BoxShadow(color: const Color(0xFF5870C8).withValues(alpha: 0.35), blurRadius: 22, offset: const Offset(0, 10))],
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(26), child: Image.asset('assets/icon/icon_full.png', fit: BoxFit.cover)),
            ),
            const SizedBox(height: 18),
            Text('Exit Hysab Barabar', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Are you sure you want to exit Hysab Barabar?', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 24),
            GradientButton(label: 'Yes', onPressed: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 6),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: scheme.primary, width: 1.6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('No', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: scheme.primary)),
              ),
            ),
          ],
        ),
      );
    },
  );
  return ok == true;
}

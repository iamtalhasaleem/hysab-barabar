import 'package:material_ui/material_ui.dart';

import 'kit.dart';

/// One selectable row in a [showChoiceSheet].
class ChoiceOption<T> {
  const ChoiceOption({required this.value, required this.label, this.leading, this.subtitle});
  final T value;
  final String label;
  final Widget? leading;
  final String? subtitle;
}

/// Wraps the picked value so "nothing picked / cancelled" (null result) can be
/// told apart from picking an option whose value is null (e.g. "All accounts").
class Picked<T> {
  const Picked(this.value);
  final T value;
}

/// Themed replacement for dropdown menus: a bottom sheet of rounded options.
Future<Picked<T>?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<ChoiceOption<T>> options,
  required T selected,
}) {
  return showAppSheet<Picked<T>>(
    context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: o.value == selected ? scheme.primary.withValues(alpha: 0.14) : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.pop(ctx, Picked<T>(o.value)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        if (o.leading != null) ...[o.leading!, const SizedBox(width: 12)],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(o.label, style: TextStyle(fontWeight: o.value == selected ? FontWeight.w700 : FontWeight.w500, fontSize: 15)),
                              if (o.subtitle != null) Text(o.subtitle!, style: Theme.of(ctx).textTheme.bodySmall),
                            ],
                          ),
                        ),
                        if (o.value == selected) Icon(Icons.check_circle_rounded, color: scheme.primary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// A rounded, tinted field that opens a themed choice sheet. Use instead of a
/// DropdownButton.
class PickerField extends StatelessWidget {
  const PickerField({super.key, required this.label, required this.value, required this.onTap, this.leading, this.icon});
  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? leading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: scheme.primary.withValues(alpha: 0.18))),
          child: Row(
            children: [
              if (leading != null)
                leading!
              else if (icon != null)
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, size: 19, color: scheme.primary),
                ),
              if (leading != null || icon != null) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, fontSize: 11)),
                    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  ],
                ),
              ),
              Icon(Icons.expand_more_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

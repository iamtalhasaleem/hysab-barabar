import 'package:material_ui/material_ui.dart';

import '../data/profile_options.dart';
import '../theme/app_theme.dart';

/// The three gender options on ONE line, as equal-width tiles.
class GenderRow extends StatelessWidget {
  const GenderRow({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < genders.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(value == genders[i].$1 ? '' : genders[i].$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: value == genders[i].$1 ? AppColors.teal : scheme.primary.withValues(alpha: 0.09),
                  border: Border.all(color: value == genders[i].$1 ? AppColors.teal : scheme.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(genders[i].$2, size: 22, color: value == genders[i].$1 ? Colors.white : scheme.primary),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        genders[i].$1,
                        maxLines: 1,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: value == genders[i].$1 ? Colors.white : scheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

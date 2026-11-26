import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/category_order.dart';
import '../data/providers.dart';
import '../data/settings.dart';
import '../theme/app_theme.dart';
import '../ui/kit.dart';
import '../ui/tour.dart';
import 'accounts_screen.dart' show GroupHeader;
import 'category_edit_screen.dart';
import '../util/visuals.dart';

/// Manage categories: show/hide with the eye, edit, delete, add.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key, this.onMenu});

  /// Set when shown as a bottom-bar tab (shows a menu button instead of back).
  final VoidCallback? onMenu;

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  int _kind = 1;
  bool _grid = false;
  bool _showActive = true;
  bool _showInactive = false;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final saved = ref.watch(settingsProvider.select((s) => s.categoryOrder));
    final usage = ref.watch(categoryUsageProvider);
    final items = orderCategories(all.where((c) => c.kind == _kind).toList(), saved, usage);
    final active = items.where((c) => !c.archived).toList();
    final inactive = items.where((c) => c.archived).toList();

    return PageScaffold(
      title: 'Categories',
      showBack: widget.onMenu == null,
      actions: [KeyedSubtree(key: TourTargets.catsToggle, child: HeaderIcon(icon: _grid ? Icons.view_agenda_rounded : Icons.grid_view_rounded, tooltip: _grid ? 'List view' : 'Grid view', onTap: () => setState(() => _grid = !_grid)))],
      leading: widget.onMenu == null ? null : HeaderIcon(icon: Icons.menu_rounded, onTap: widget.onMenu!),
      headerBottom: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: GlassSegments<int>(
          items: const [('EXPENSE', 1), ('INCOME', 0)],
          value: _kind,
          onChanged: (v) => setState(() => _kind = v),
        ),
      ),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: KeyedSubtree(
            key: TourTargets.catsAdd,
            child: GradientButton(
              label: 'ADD CATEGORY',
              icon: Icons.add_rounded,
              onPressed: () => editCategory(context, ref, null, _kind),
            ),
          ),
        ),
      ),
      body: items.isEmpty
          ? const EmptyState(icon: Icons.category_rounded, title: 'No categories', message: 'Tap Add Category to create one.')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _mostUsed(),
                _section('Active', Icons.check_circle_rounded, AppColors.teal, active, _showActive, () => setState(() => _showActive = !_showActive), items),
                if (inactive.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _section('Deactivated', Icons.pause_circle_rounded, AppColors.expense, inactive, _showInactive, () => setState(() => _showInactive = !_showInactive), items),
                ],
              ],
            ),
    );
  }

  void _move(List<Category> shown, int movedId, int targetId) {
    final saved = ref.read(settingsProvider).categoryOrder;
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(
          categoryOrder: reorderSaved(saved: saved, shown: [for (final x in shown) x.id], movedId: movedId, targetId: targetId),
        ));
  }

  Widget _section(String title, IconData icon, Color tone, List<Category> list, bool open, VoidCallback onTap, List<Category> all) {
    final width = MediaQuery.of(context).size.width;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: tone.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(28), border: Border.all(color: tone.withValues(alpha: 0.28))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupHeader(title: title, count: list.length, icon: icon, color: tone, open: open, onTap: onTap),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: list.isEmpty
                        ? const Padding(padding: EdgeInsets.all(14), child: Center(child: Text('Nothing here.')))
                        : _grid
                            ? GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 124),
                                itemCount: list.length,
                                itemBuilder: (context, i) => KeyedSubtree(key: (title == 'Active' && i == 0) ? TourTargets.catsFirst : null, child: _gridTile(list[i], all, (width - 76) / 3)),
                              )
                            : Column(children: [for (var i = 0; i < list.length; i++) KeyedSubtree(key: (title == 'Active' && i == 0) ? TourTargets.catsFirst : null, child: _listRow(list[i], all, width - 56))]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _gridTile(Category c, List<Category> all, double w) {
    return MovableTile(
      id: c.id,
      width: w,
      height: 124,
      onMove: (m, t) => _move(all, m, t),
      child: Opacity(
        opacity: c.archived ? 0.6 : 1,
        child: ToneCard(
          radius: 18,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => editCategory(context, ref, c, c.kind),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(width: double.infinity, child: Center(child: CategoryAvatar(category: c, size: 48))),
                        const SizedBox(height: 8),
                        Text(c.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.1)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _listRow(Category c, List<Category> all, double w) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MovableTile(
        id: c.id,
        width: w,
        onMove: (m, t) => _move(all, m, t),
        child: Opacity(
          opacity: c.archived ? 0.6 : 1,
          child: ToneCard(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => editCategory(context, ref, c, c.kind),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                  child: Row(
                    children: [
                      CategoryAvatar(category: c, size: 46),
                      const SizedBox(width: 14),
                      Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mostUsed() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Align(
          alignment: Alignment.center,
          child: TextButton.icon(
            onPressed: () => ref.read(settingsProvider.notifier).update((s) => s.copyWith(categoryOrder: const [])),
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Most used first'),
          ),
        ),
      );
}

/// Opens the full-page category editor. Returns the category id when saved.
Future<int?> editCategory(BuildContext context, WidgetRef ref, Category? cat, int kind) {
  return Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => CategoryEditScreen(category: cat, kind: kind)));
}

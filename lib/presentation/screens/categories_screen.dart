import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/presentation/widgets/category_editor_sheet.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Screen for adding, editing, reordering, archiving, restoring, and safely
/// deleting expense categories.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  Future<void> _addCategory(BuildContext context) async {
    final result = await CategoryEditorSheet.show(context);
    if (result == null || !context.mounted) return;
    await context.read<CategoriesProvider>().addCategory(
          name: result.name,
          iconKey: result.iconKey,
          colorValue: result.colorValue,
          monthlyBudget: result.monthlyBudget,
        );
  }

  Future<void> _editCategory(BuildContext context, CategoryModel cat) async {
    final result = await CategoryEditorSheet.show(context, existing: cat);
    if (result == null || !context.mounted) return;
    await context.read<CategoriesProvider>().updateCategory(
          cat.copyWith(
            name: result.name,
            iconKey: result.iconKey,
            colorValue: result.colorValue,
            monthlyBudget: result.monthlyBudget,
          ),
        );
  }

  Future<void> _handleDelete(BuildContext context, CategoryModel cat) async {
    final id = cat.id;
    if (id == null) return;
    final categoriesProvider = context.read<CategoriesProvider>();
    final expensesProvider = context.read<ExpensesProvider>();
    final count = categoriesProvider.expenseCountFor(id);

    if (categoriesProvider.activeCategories.length <= 1 && !cat.isArchived) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب الإبقاء على قسم واحد نشط على الأقل'),
        ),
      );
      return;
    }

    if (count == 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('حذف قسم "${cat.name}"'),
          content: const Text('هذا القسم لا يحتوي على مصروفات. هل تريد حذفه؟'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حذف'),
            ),
          ],
        ),
      );
      if (confirmed == true && context.mounted) {
        await categoriesProvider.deleteCategory(id);
        await expensesProvider.loadExpenses();
      }
      return;
    }

    final fallbackCandidates =
        categoriesProvider.activeCategories.where((c) => c.id != id).toList();
    final fallback = fallbackCandidates.firstWhere(
      (c) => c.iconKey == 'other' || c.name == 'أخرى',
      orElse: () => fallbackCandidates.first,
    );

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إدارة قسم "${cat.name}"'),
        content: Text(
          'هذا القسم مرتبط بـ $count عملية مصروف. يمكنك أرشفته لإخفائه مع الاحتفاظ بالتاريخ، أو نقل المصروفات إلى "${fallback.name}" ثم حذفه.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('إلغاء'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop('archive'),
            child: const Text('أرشفة القسم'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop('reassign'),
            child: Text('نقل إلى ${fallback.name} وحذف'),
          ),
        ],
      ),
    );

    if (!context.mounted) return;
    if (choice == 'archive') {
      await categoriesProvider.archiveCategory(id, archived: true);
    } else if (choice == 'reassign' && fallback.id != null) {
      await categoriesProvider.deleteCategory(
        id,
        reassignToCategoryId: fallback.id,
      );
      await expensesProvider.loadExpenses();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CategoriesProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = provider.activeCategories;
    final archived = provider.archivedCategories;

    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                FilledButton.icon(
                  key: const Key('add_category_screen_button'),
                  onPressed: () => _addCategory(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('إضافة قسم جديد'),
                ),
                const SizedBox(height: 14),
                Text(
                  'الأقسام النشطة (${active.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'اسحب القسم أو استخدم الأسهم لتغيير الترتيب الظاهر',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverReorderableList(
            itemCount: active.length,
            onReorderItem: (oldIndex, newIndex) =>
                provider.reorderCategories(oldIndex, newIndex),
            itemBuilder: (context, index) {
              final cat = active[index];
              final id = cat.id;
              final count = id != null ? provider.expenseCountFor(id) : 0;
              final isFirst = index == 0;
              final isLast = index == active.length - 1;

              return Padding(
                key: ValueKey<String>('reorder_cat_${id ?? cat.name}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: <Widget>[
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: cat.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(cat.icon, color: cat.color, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _editCategory(context, cat),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  cat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${count == 0 ? "لا توجد مصروفات" : "$count عملية مصروف"}'
                                  '${cat.monthlyBudget > 0 ? " · سقف: ${CurrencyFormatter.format(cat.monthlyBudget, symbol: currency)}" : ""}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          key: Key('cat_up_${cat.name}'),
                          tooltip: 'تحريك لأعلى',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 20,
                          ),
                          onPressed: (isFirst || id == null)
                              ? null
                              : () => provider.moveCategory(id, moveUp: true),
                        ),
                        IconButton(
                          key: Key('cat_down_${cat.name}'),
                          tooltip: 'تحريك لأسفل',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                          ),
                          onPressed: (isLast || id == null)
                              ? null
                              : () => provider.moveCategory(id, moveUp: false),
                        ),
                        IconButton(
                          tooltip: 'تعديل',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _editCategory(context, cat),
                        ),
                        IconButton(
                          tooltip: 'حذف أو أرشفة',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: colors.error,
                          ),
                          onPressed: () => _handleDelete(context, cat),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (archived.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            sliver: SliverToBoxAdapter(
              child: Card(
                child: ExpansionTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  collapsedShape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: Icon(
                    Icons.archive_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                  title: Text(
                    'الأقسام المؤرشفة (${archived.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: archived.map((cat) {
                    final id = cat.id;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: cat.color.withValues(alpha: 0.14),
                        child: Icon(cat.icon, color: cat.color, size: 20),
                      ),
                      title: Text(cat.name),
                      trailing: TextButton.icon(
                        onPressed: id == null
                            ? null
                            : () =>
                                provider.archiveCategory(id, archived: false),
                        icon: const Icon(Icons.unarchive_outlined, size: 18),
                        label: const Text('استعادة'),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          )
        else
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

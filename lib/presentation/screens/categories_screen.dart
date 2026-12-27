import 'package:material_ui/material_ui.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/presentation/widgets/category_editor_sheet.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:provider/provider.dart';

/// Screen for adding, editing, archiving, restoring, and safely deleting
/// expense categories.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  Future<void> _addCategory(BuildContext context) async {
    final result = await CategoryEditorSheet.show(context);
    if (result == null || !context.mounted) return;
    await context.read<CategoriesProvider>().addCategory(
          name: result.name,
          iconKey: result.iconKey,
          colorValue: result.colorValue,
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

    // Category has linked expenses: offer Archive or Reassign & Delete.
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = provider.activeCategories;
    final archived = provider.archivedCategories;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: <Widget>[
        FilledButton.icon(
          key: const Key('add_category_screen_button'),
          onPressed: () => _addCategory(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('إضافة قسم جديد'),
        ),
        const SizedBox(height: 16),
        Text(
          'الأقسام النشطة (${active.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        ...active.map((cat) {
          final count = cat.id != null ? provider.expenseCountFor(cat.id!) : 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: cat.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(cat.icon, color: cat.color, size: 22),
                ),
                title: Text(
                  cat.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  count == 0 ? 'لا توجد مصروفات' : '$count عملية مصروف',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'تعديل',
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () => _editCategory(context, cat),
                    ),
                    IconButton(
                      tooltip: 'حذف أو أرشفة',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: colors.error,
                      ),
                      onPressed: () => _handleDelete(context, cat),
                    ),
                  ],
                ),
                onTap: () => _editCategory(context, cat),
              ),
            ),
          );
        }),
        if (archived.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Card(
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
                        : () => provider.archiveCategory(id, archived: false),
                    icon: const Icon(Icons.unarchive_outlined, size: 18),
                    label: const Text('استعادة'),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }
}

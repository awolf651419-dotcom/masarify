import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/presentation/screens/add_edit_expense_screen.dart';
import 'package:masarify/state/categories_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/notification_capture_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Review queue & settings screen for local automatic capture of Egyptian bank,
/// InstaPay, Vodafone Cash, and wallet notifications.
class BankNotificationsScreen extends StatefulWidget {
  const BankNotificationsScreen({super.key});

  @override
  State<BankNotificationsScreen> createState() =>
      _BankNotificationsScreenState();
}

class _BankNotificationsScreenState extends State<BankNotificationsScreen> {
  int _selectedTab = 0; // 0 = pending, 1 = history

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cats = context.read<CategoriesProvider>().activeCategories;
      final enabled = context.read<SettingsProvider>().bankNotificationCaptureEnabled;
      context.read<NotificationCaptureProvider>().refreshPermissionAndSync(
            cats,
            syncQueue: enabled,
          );
    });
  }

  Future<void> _toggleCapture(bool enabled) async {
    final settings = context.read<SettingsProvider>();
    final capture = context.read<NotificationCaptureProvider>();
    final cats = context.read<CategoriesProvider>().activeCategories;
    await settings.setBankNotificationCaptureEnabled(enabled);
    await capture.setCaptureEnabled(enabled, categories: cats);
    if (!mounted) return;
    if (enabled && !capture.permissionGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم التفعيل — اضغط "فتح إعدادات صلاحية الإشعارات" لمنح الإذن للتطبيق',
          ),
        ),
      );
    }
  }

  Future<void> _openManualPasteDialog() async {
    final submitted = await showDialog<({String source, String text})>(
      context: context,
      builder: (_) => const _ManualPasteDialog(),
    );
    if (submitted == null || submitted.text.isEmpty || !mounted) return;

    final cats = context.read<CategoriesProvider>().activeCategories;
    final added = await context
        .read<NotificationCaptureProvider>()
        .importManualText(
          sourceTitle: submitted.source,
          text: submitted.text,
          categories: cats,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added != null
              ? 'تم استخراج العملية (${added.sourceLabel}) وإضافتها للمراجعة'
              : 'تعذر استخراج عملية مالية واضحة من النص (أو سبق إضافتها)',
        ),
      ),
    );
  }

  Future<void> _quickApprove(CapturedNotificationModel item) async {
    final capture = context.read<NotificationCaptureProvider>();
    if (item.kind == CapturedTransactionKind.income) {
      await capture.approveAsIncome(item, context.read<IncomesProvider>());
    } else {
      await capture.approveAsExpense(item, context.read<ExpensesProvider>());
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          item.kind == CapturedTransactionKind.income
              ? 'تم تسجيل الدخل بنجاح'
              : 'تم تسجيل المصروف بنجاح',
        ),
      ),
    );
  }

  Future<void> _editAndApprove(CapturedNotificationModel item) async {
    final id = item.id;
    if (id == null) return;
    if (item.kind == CapturedTransactionKind.income) {
      await _quickApprove(item);
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditExpenseScreen(
          initialAmount: item.amount,
          initialTitle: item.suggestedTitle,
          initialCategoryId: item.suggestedCategoryId,
          initialNote: 'مصدر الإشعار: ${item.sourceLabel}',
          initialDate: item.receivedAt,
        ),
      ),
    );
    if (saved == true && mounted) {
      await context.read<NotificationCaptureProvider>().markApprovedManually(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final capture = context.watch<NotificationCaptureProvider>();
    final categoriesById = context.watch<CategoriesProvider>().byId;
    final currency = settings.currencySymbol;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final pending = capture.pendingItems;
    final history = capture.historyItems;
    final shown = _selectedTab == 0 ? pending : history;

    return Scaffold(
      appBar: AppBar(
        title: const Text('إشعارات البنوك والمحافظ'),
        actions: <Widget>[
          IconButton(
            tooltip: 'تحديث الآن',
            icon: capture.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            onPressed: capture.isSyncing
                ? null
                : () {
                    final cats =
                        context.read<CategoriesProvider>().activeCategories;
                    capture.refreshPermissionAndSync(
                      cats,
                      syncQueue: settings.bankNotificationCaptureEnabled,
                    );
                  },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SwitchListTile(
                    key: const Key('bank_notif_enable_switch'),
                    contentPadding: EdgeInsets.zero,
                    value: settings.bankNotificationCaptureEnabled,
                    onChanged: _toggleCapture,
                    title: const Text(
                      'تفعيل القراءة التلقائية لإشعارات البنوك والمحافظ',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'يلتقط إشعارات البنك الأهلي، مصر، القاهرة، CIB، إنستاباي، فودافون كاش وغيرها محلياً.',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: capture.permissionGranted
                          ? const Color(0xFF16A34A).withValues(alpha: 0.12)
                          : const Color(0xFFD97706).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          capture.permissionGranted
                              ? Icons.verified_user_rounded
                              : Icons.privacy_tip_outlined,
                          size: 18,
                          color: capture.permissionGranted
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            capture.permissionGranted
                                ? 'صلاحية قراءة الإشعارات مفعّلة · معالجة محلية 100% على جهازك فقط'
                                : 'الصلاحية غير مفعّلة بعد · لا يتم إرسال أي إشعار خارج جهازك',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: capture.permissionGranted
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!capture.permissionGranted) ...<Widget>[
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      key: const Key('bank_notif_open_settings_btn'),
                      onPressed: () => capture.openListenerSettings(),
                      icon: const Icon(Icons.settings_rounded, size: 18),
                      label: const Text('فتح إعدادات صلاحية الإشعارات'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('bank_notif_paste_manual_btn'),
                    onPressed: _openManualPasteDialog,
                    icon: const Icon(Icons.content_paste_go_rounded, size: 18),
                    label: const Text('لصق / اختبار رسالة بنكية يدوياً'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: <ButtonSegment<int>>[
              ButtonSegment<int>(
                value: 0,
                label: Text('بانتظار المراجعة (${pending.length})'),
              ),
              ButtonSegment<int>(
                value: 1,
                label: Text('السجل (${history.length})'),
              ),
            ],
            selected: <int>{_selectedTab},
            onSelectionChanged: (sel) =>
                setState(() => _selectedTab = sel.first),
          ),
          if (_selectedTab == 0 && pending.length > 1) ...<Widget>[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => capture.dismissAllPending(),
                icon: const Icon(Icons.clear_all_rounded, size: 18),
                label: const Text('تجاهل الكل'),
              ),
            ),
          ] else if (_selectedTab == 1 && history.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => capture.clearHistory(),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('مسح السجل'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 30,
                  horizontal: 16,
                ),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 44,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _selectedTab == 0
                          ? 'لا توجد عمليات مقترحة حالياً'
                          : 'سجل الإشعارات فارغ',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _selectedTab == 0
                          ? 'عند وصول إشعار شراء أو تحويل أو فودافون كاش أو إنستاباي سيظهر هنا لتسجيله بضغطة زر.'
                          : 'العمليات المسجلة أو المتجاهلة تظهر هنا للرجوع إليها.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...shown.map((item) {
              final isIncome = item.kind == CapturedTransactionKind.income;
              final accent = isIncome ? const Color(0xFF16A34A) : colors.primary;
              final catName = item.suggestedCategoryId != null
                  ? categoriesById[item.suggestedCategoryId!]?.name
                  : null;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  key: Key('notif_item_card_${item.id}'),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.sourceLabel.isNotEmpty
                                    ? item.sourceLabel
                                    : 'إشعار بنكي',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.kind.labelAr,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                CurrencyFormatter.format(
                                  item.amount,
                                  symbol: currency,
                                ),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.suggestedTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${DatePeriodCalculator.formatShortDate(item.receivedAt)} ${DatePeriodCalculator.formatTime(item.receivedAt)}'
                          '${catName != null && !isIncome ? " · القسم المقترح: $catName" : ""}'
                          '${item.remainingBalance != null ? " · الرصيد المتاح: ${CurrencyFormatter.format(item.remainingBalance!, symbol: currency)}" : ""}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.rawBody,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (item.isPending) ...<Widget>[
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  key: Key('notif_quick_approve_${item.id}'),
                                  onPressed: () => _quickApprove(item),
                                  icon: const Icon(Icons.check_rounded, size: 17),
                                  label: const Text('تسجيل سريع'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (!isIncome)
                                OutlinedButton(
                                  key: Key('notif_edit_approve_${item.id}'),
                                  onPressed: () => _editAndApprove(item),
                                  child: const Text('تعديل وحفظ'),
                                ),
                              if (!isIncome) const SizedBox(width: 4),
                              IconButton(
                                key: Key('notif_dismiss_${item.id}'),
                                tooltip: 'تجاهل',
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: colors.error,
                                ),
                                onPressed: item.id == null
                                    ? null
                                    : () => capture.dismissItem(item.id!),
                              ),
                            ],
                          ),
                        ] else ...<Widget>[
                          const SizedBox(height: 6),
                          Text(
                            item.status.labelAr,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: item.status ==
                                      CapturedNotificationStatus.approved
                                  ? const Color(0xFF16A34A)
                                  : colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ManualPasteDialog extends StatefulWidget {
  const _ManualPasteDialog();

  @override
  State<_ManualPasteDialog> createState() => _ManualPasteDialogState();
}

class _ManualPasteDialogState extends State<_ManualPasteDialog> {
  final _sourceController = TextEditingController();
  final _textController = TextEditingController();

  @override
  void dispose() {
    _sourceController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('لصق / اختبار رسالة بنكية'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'الصق نص رسالة فودافون كاش أو إنستاباي أو البنك لتحليلها محلياً وإضافتها لقائمة المراجعة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('bank_notif_manual_source_field'),
              controller: _sourceController,
              decoration: const InputDecoration(
                labelText: 'المرسل / البنك (اختياري)',
                hintText: 'مثال: Vodafone Cash / InstaPay / NBE',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('bank_notif_manual_text_field'),
              controller: _textController,
              maxLines: 4,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'نص الرسالة أو الإشعار',
                hintText: 'تم خصم 250 جنيه لدى كارفور...',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('bank_notif_manual_parse_btn'),
          onPressed: () => Navigator.of(context).pop(
            (
              source: _sourceController.text.trim(),
              text: _textController.text.trim(),
            ),
          ),
          child: const Text('تحليل وإضافة'),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:masarify/core/export/export_platform_bridge.dart';
import 'package:masarify/core/reminders/reminder_platform_bridge.dart';
import 'package:masarify/core/security/app_lock_service.dart';
import 'package:masarify/core/update/update_models.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/core/widget/home_widget_bridge.dart';
import 'package:masarify/data/models/app_settings.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/presentation/widgets/update_dialog.dart';
import 'package:masarify/state/balance_provider.dart';
import 'package:masarify/state/debts_provider.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/recurring_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:masarify/state/update_provider.dart';
import 'package:provider/provider.dart';

/// Settings screen for month start day, week start day, dark mode theme,
/// currency symbol, recurring expenses, debts, bank notifications, home widget,
/// automatic/manual backup/restore, and app info.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.onOpenCategories,
    this.onOpenRecurring,
    this.onOpenDebts,
    this.onOpenBankNotifications,
  });

  final VoidCallback onOpenCategories;
  final VoidCallback? onOpenRecurring;
  final VoidCallback? onOpenDebts;
  final VoidCallback? onOpenBankNotifications;

  static const List<String> _presetCurrencies = <String>[
    'ج.م',
    'ر.س',
    'د.إ',
    'د.ك',
    '\$',
    '€',
  ];

  Future<void> _pickMonthStartDay(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    var selectedDay = settings.monthStartDay;

    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final preview = DatePeriodCalculator.rangeForDate(
            DateTime.now(),
            PeriodType.monthly,
            monthStartDay: selectedDay,
          );
          final previewText = DatePeriodCalculator.formatPeriodLabel(
            preview,
            monthStartDay: selectedDay,
          );

          return AlertDialog(
            title: const Text('تحديد يوم بداية الشهر'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'اختر اليوم الذي يبدأ فيه حساب مصاريفك الشهرية (مثلاً يوم القبض).',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'الفترة الحالية: $previewText',
                      textAlign: TextAlign.center,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: List<Widget>.generate(31, (index) {
                      final day = index + 1;
                      final selected = day == selectedDay;
                      return SizedBox(
                        width: 42,
                        height: 40,
                        child: Material(
                          color: selected
                              ? Theme.of(ctx).colorScheme.primary
                              : Theme.of(ctx)
                                  .colorScheme
                                  .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            key: Key('month_day_$day'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                setDialogState(() => selectedDay = day),
                            child: Center(
                              child: Text(
                                '$day',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? Theme.of(ctx).colorScheme.onPrimary
                                      : Theme.of(ctx).colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'ملاحظة: في الشهور الأقصر مثل فبراير، يتم ضبط الأيام 29–31 تلقائياً إلى آخر يوم في الشهر.',
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                key: const Key('confirm_month_start_button'),
                onPressed: () => Navigator.of(ctx).pop(selectedDay),
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );

    if (chosen != null && context.mounted) {
      await settings.setMonthStartDay(chosen);
    }
  }

  Future<void> _pickCustomCurrency(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final controller = TextEditingController(text: settings.currencySymbol);
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('عملة مخصصة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'رمز العملة',
            hintText: 'مثال: د.أ، ل.ل، د.ت',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (chosen != null && chosen.isNotEmpty && context.mounted) {
      await settings.setCurrencySymbol(chosen);
    }
  }

  Future<void> _exportBackup(BuildContext context) async {
    final expenses = context.read<ExpensesProvider>();
    final incomesProvider = context.read<IncomesProvider>();
    final balanceProvider = context.read<BalanceProvider>();
    final recurringProvider = context.read<RecurringProvider>();
    final debtsProvider = context.read<DebtsProvider>();
    final settings = context.read<SettingsProvider>().settings;
    final incomes = await incomesProvider.getAllForBackup();
    final balanceData = await balanceProvider.getAllForBackup();
    final recurring = await recurringProvider.getAllForBackup();
    final debtData = await debtsProvider.getAllForBackup();
    if (!context.mounted) return;
    final json = await expenses.exportBackupJson(
      incomes: incomes,
      settingsJson: settings.toBackupJson(),
      balanceAccounts: balanceData.accounts,
      balanceSnapshots: balanceData.snapshots,
      recurringExpenses: recurring,
      debts: debtData.debts,
      debtPayments: debtData.payments,
    );
    await Clipboard.setData(ClipboardData(text: json));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ النسخة الاحتياطية (JSON) إلى الحافظة'),
      ),
    );
  }

  Future<void> _shareBackupFile(BuildContext context) async {
    final expenses = context.read<ExpensesProvider>();
    final incomesProvider = context.read<IncomesProvider>();
    final balanceProvider = context.read<BalanceProvider>();
    final recurringProvider = context.read<RecurringProvider>();
    final debtsProvider = context.read<DebtsProvider>();
    final exportBridge = context.read<ExportPlatformBridge>();
    final settings = context.read<SettingsProvider>().settings;
    final incomes = await incomesProvider.getAllForBackup();
    final balanceData = await balanceProvider.getAllForBackup();
    final recurring = await recurringProvider.getAllForBackup();
    final debtData = await debtsProvider.getAllForBackup();
    if (!context.mounted) return;
    final json = await expenses.exportBackupJson(
      incomes: incomes,
      settingsJson: settings.toBackupJson(),
      balanceAccounts: balanceData.accounts,
      balanceSnapshots: balanceData.snapshots,
      recurringExpenses: recurring,
      debts: debtData.debts,
      debtPayments: debtData.payments,
    );
    final now = DateTime.now();
    final fileName =
        'masarify_backup_${now.year}_${now.month.toString().padLeft(2, '0')}_${now.day.toString().padLeft(2, '0')}.json';
    final ok = await exportBridge.shareTextFile(
      fileName: fileName,
      mimeType: 'application/json',
      content: json,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم تجهيز ملف النسخة الاحتياطية ($fileName) للمشاركة'
              : 'تعذر مشاركة ملف النسخة الاحتياطية على هذا الجهاز',
        ),
      ),
    );
  }

  Future<bool> _signInWithGoogle(BuildContext context) async {
    final familyProvider = context.read<FamilyProvider>();
    final ok = await familyProvider.signInWithGoogle();
    if (!ok && context.mounted && familyProvider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(familyProvider.errorMessage!)),
      );
    }
    return ok;
  }

  Future<void> _uploadCloudBackup(BuildContext context) async {
    final familyProvider = context.read<FamilyProvider>();
    final expensesProvider = context.read<ExpensesProvider>();
    final incomesProvider = context.read<IncomesProvider>();
    final balanceProvider = context.read<BalanceProvider>();
    final recurringProvider = context.read<RecurringProvider>();
    final debtsProvider = context.read<DebtsProvider>();
    final settingsProvider = context.read<SettingsProvider>();

    if (!familyProvider.isSignedIn) {
      final ok = await _signInWithGoogle(context);
      if (!ok || !context.mounted) return;
    }

    final incomes = await incomesProvider.getAllForBackup();
    final balanceData = await balanceProvider.getAllForBackup();
    final recurring = await recurringProvider.getAllForBackup();
    final debtData = await debtsProvider.getAllForBackup();
    final bundle = await expensesProvider.exportBackupBundle(
      incomes: incomes,
      settingsJson: settingsProvider.settings.toBackupJson(),
      balanceAccounts: balanceData.accounts,
      balanceSnapshots: balanceData.snapshots,
      recurringExpenses: recurring,
      debts: debtData.debts,
      debtPayments: debtData.payments,
    );
    final label =
        'نسخة ${DatePeriodCalculator.formatShortDate(DateTime.now())}';
    final uploaded = await familyProvider.uploadCloudBackup(
      label: label,
      payloadJson: bundle.json,
      categoriesCount: bundle.categoriesCount,
      expensesCount: bundle.expensesCount,
      incomesCount: bundle.incomesCount,
    );
    if (!context.mounted) return;
    if (uploaded != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حفظ النسخة الاحتياطية على جوجل (${bundle.categoriesCount} قسم، ${bundle.expensesCount} مصروف، ${bundle.incomesCount} دخل، ${debtData.debts.length} دين)',
          ),
        ),
      );
    } else if (familyProvider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(familyProvider.errorMessage!)),
      );
    }
  }

  Future<void> _openCloudBackupsSheet(BuildContext context) async {
    final familyProvider = context.read<FamilyProvider>();
    if (!familyProvider.isSignedIn) {
      final ok = await _signInWithGoogle(context);
      if (!ok || !context.mounted) return;
    }
    await familyProvider.loadCloudBackups();
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CloudBackupsSheet(),
    );
  }

  Future<void> _importBackup(BuildContext context) async {
    final rawJson = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportJsonDialog(),
    );
    if (rawJson == null || rawJson.isEmpty || !context.mounted) return;

    try {
      final incomesProvider = context.read<IncomesProvider>();
      final balanceProvider = context.read<BalanceProvider>();
      final recurringProvider = context.read<RecurringProvider>();
      final debtsProvider = context.read<DebtsProvider>();
      final settingsProvider = context.read<SettingsProvider>();
      final result = await context.read<ExpensesProvider>().importBackupJson(
            rawJson,
            onRestoreIncomes: incomesProvider.restoreAll,
            onRestoreSettings: settingsProvider.applyBackupSettings,
            onRestoreBalance: balanceProvider.restoreAll,
            onRestoreRecurring: recurringProvider.restoreAll,
            onRestoreDebts: debtsProvider.restoreAll,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تمت الاستعادة بنجاح (${result.categoriesCount} قسم، ${result.expensesCount} مصروف، ${result.incomesCount} دخل)',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر استعادة النسخة الاحتياطية: $e'),
        ),
      );
    }
  }

  Future<void> _checkForUpdatesNow(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final updateProvider = context.read<UpdateProvider>();
    final effectiveUrl = resolveEffectiveUpdateManifestUrl(
      settings.updateManifestUrl,
    );

    final result = await updateProvider.checkForUpdates(
      effectiveUrl,
      silent: false,
    );
    if (!context.mounted) return;

    switch (result.status) {
      case UpdateCheckStatus.updateAvailable:
        await UpdateDialog.show(context);
        break;
      case UpdateCheckStatus.upToDate:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'أنت على أحدث إصدار بالفعل (v${result.installedInfo.versionName})',
            ),
          ),
        );
        break;
      case UpdateCheckStatus.notConfigured:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر الوصول إلى خدمة التحديثات حالياً'),
          ),
        );
        break;
      case UpdateCheckStatus.error:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.errorMessage ?? 'حدث خطأ أثناء التحقق من التحديثات',
            ),
          ),
        );
        break;
    }
  }

  String _formatReminderTime(int hour, int minute) {
    final period = hour >= 12 ? 'م' : 'ص';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mStr = minute.toString().padLeft(2, '0');
    return '$h12:$mStr $period';
  }

  Future<void> _toggleAppLock(BuildContext context, bool enable) async {
    final settings = context.read<SettingsProvider>();
    final lockService = context.read<AppLockService>();

    if (enable) {
      final pin = await showDialog<String>(
        context: context,
        builder: (_) => const _PinSetupDialog(title: 'إنشاء رمز سري جديد'),
      );
      if (pin == null || pin.length < 4 || !context.mounted) return;
      final salt = lockService.generateSalt();
      final hash = lockService.hashPin(pin, salt);
      await settings.setAppLockPin(pinHash: hash, pinSalt: salt, enabled: true);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تفعيل قفل التطبيق بالرمز السري')),
      );
    } else {
      final verified = await showDialog<bool>(
        context: context,
        builder: (_) => _VerifyPinDialog(
          title: 'تأكيد إيقاف القفل',
          expectedHash: settings.appLockPinHash,
          salt: settings.appLockPinSalt,
          service: lockService,
        ),
      );
      if (verified != true || !context.mounted) return;
      await settings.disableAppLock();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إيقاف قفل التطبيق')),
      );
    }
  }

  Future<void> _changeAppLockPin(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final lockService = context.read<AppLockService>();
    final verified = await showDialog<bool>(
      context: context,
      builder: (_) => _VerifyPinDialog(
        title: 'أدخل الرمز السري الحالي',
        expectedHash: settings.appLockPinHash,
        salt: settings.appLockPinSalt,
        service: lockService,
      ),
    );
    if (verified != true || !context.mounted) return;

    final newPin = await showDialog<String>(
      context: context,
      builder: (_) => const _PinSetupDialog(title: 'تعيين رمز سري جديد'),
    );
    if (newPin == null || newPin.length < 4 || !context.mounted) return;
    final salt = lockService.generateSalt();
    final hash = lockService.hashPin(newPin, salt);
    await settings.setAppLockPin(pinHash: hash, pinSalt: salt, enabled: true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تغيير الرمز السري بنجاح')),
    );
  }

  Future<void> _toggleBiometric(BuildContext context, bool enable) async {
    final settings = context.read<SettingsProvider>();
    final lockService = context.read<AppLockService>();
    if (!enable) {
      await settings.setAppLockBiometricEnabled(false);
      return;
    }

    final available = await lockService.canUseBiometrics();
    if (!context.mounted) return;
    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('البصمة غير متاحة أو غير مفعلة على هذا الجهاز'),
        ),
      );
      return;
    }

    final ok = await lockService.authenticateWithBiometrics(
      title: 'تفعيل الفتح بالبصمة',
      subtitle: 'تأكد من هويتك لتفعيل البصمة داخل مصاريفي',
      cancelText: 'إلغاء',
    );
    if (!ok || !context.mounted) return;
    await settings.setAppLockBiometricEnabled(true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تفعيل الفتح بالبصمة بنجاح')),
    );
  }

  Future<void> _toggleDailyReminder(BuildContext context, bool enable) async {
    final settings = context.read<SettingsProvider>();
    final bridge = context.read<ReminderPlatformBridge>();

    if (enable) {
      await bridge.scheduleDailyReminder(
        hour: settings.dailyBalanceReminderHour,
        minute: settings.dailyBalanceReminderMinute,
        title: 'تذكير تسجيل الرصيد اليومي',
        body: 'لا تنسَ تسجيل أرصدة اليوم في مصاريفي لمتابعة الصافي والمصاريف.',
      );
      await settings.setDailyBalanceReminder(enabled: true);
      if (!context.mounted) return;
      final t = _formatReminderTime(
        settings.dailyBalanceReminderHour,
        settings.dailyBalanceReminderMinute,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تفعيل التذكير اليومي الساعة $t')),
      );
    } else {
      await bridge.cancelDailyReminder();
      await settings.setDailyBalanceReminder(enabled: false);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إيقاف تذكير الرصيد اليومي')),
      );
    }
  }

  Future<void> _pickDailyReminderTime(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final bridge = context.read<ReminderPlatformBridge>();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: settings.dailyBalanceReminderHour,
        minute: settings.dailyBalanceReminderMinute,
      ),
      helpText: 'اختر وقت التذكير اليومي',
    );
    if (picked == null || !context.mounted) return;
    await settings.setDailyBalanceReminder(
      enabled: settings.dailyBalanceReminderEnabled,
      hour: picked.hour,
      minute: picked.minute,
    );
    if (settings.dailyBalanceReminderEnabled) {
      await bridge.scheduleDailyReminder(
        hour: picked.hour,
        minute: picked.minute,
        title: 'تذكير تسجيل الرصيد اليومي',
        body: 'لا تنسَ تسجيل أرصدة اليوم في مصاريفي لمتابعة الصافي والمصاريف.',
      );
    }
    if (!context.mounted) return;
    final t = _formatReminderTime(picked.hour, picked.minute);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم تحديث وقت التذكير إلى $t')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final updateProvider = context.watch<UpdateProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final installedVersion =
        updateProvider.installedInfo?.versionName ?? kFallbackVersionName;

    final currentCyclePreview = DatePeriodCalculator.formatPeriodLabel(
      DatePeriodCalculator.rangeForDate(
        DateTime.now(),
        PeriodType.monthly,
        monthStartDay: settings.monthStartDay,
      ),
      monthStartDay: settings.monthStartDay,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: <Widget>[
        _SectionLabel(label: 'الفترة والتقويم'),
        Card(
          child: Column(
            children: <Widget>[
              ListTile(
                key: const Key('setting_month_start_tile'),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                leading: _SettingIcon(
                  icon: Icons.event_repeat_rounded,
                  color: colors.primary,
                ),
                title: const Text(
                  'بداية تسجيل الشهر',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'يبدأ يوم ${settings.monthStartDay} · ($currentCyclePreview)',
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => _pickMonthStartDay(context),
              ),
              const Divider(indent: 68),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _SettingIcon(
                          icon: Icons.calendar_view_week_rounded,
                          color: const Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 14),
                        const Text(
                          'بداية الأسبوع',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<int>(
                      segments: const <ButtonSegment<int>>[
                        ButtonSegment<int>(
                          value: DateTime.saturday,
                          label: Text('السبت'),
                        ),
                        ButtonSegment<int>(
                          value: DateTime.sunday,
                          label: Text('الأحد'),
                        ),
                        ButtonSegment<int>(
                          value: DateTime.monday,
                          label: Text('الإثنين'),
                        ),
                      ],
                      selected: <int>{settings.weekStartDay},
                      onSelectionChanged: (selection) {
                        if (selection.isNotEmpty) {
                          settings.setWeekStartDay(selection.first);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionLabel(label: 'المظهر والعملة'),
        Card(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _SettingIcon(
                          icon: Icons.dark_mode_rounded,
                          color: const Color(0xFF7C3AED),
                        ),
                        const SizedBox(width: 14),
                        const Text(
                          'مظهر التطبيق',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<ThemeMode>(
                      segments: const <ButtonSegment<ThemeMode>>[
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          label: Text('تلقائي'),
                          icon: Icon(Icons.brightness_auto_rounded, size: 17),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          label: Text('فاتح'),
                          icon: Icon(Icons.light_mode_rounded, size: 17),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          label: Text('داكن'),
                          icon: Icon(Icons.dark_mode_rounded, size: 17),
                        ),
                      ],
                      selected: <ThemeMode>{settings.themeMode},
                      onSelectionChanged: (selection) {
                        if (selection.isNotEmpty) {
                          settings.setThemeMode(selection.first);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const Divider(indent: 68),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _SettingIcon(
                          icon: Icons.payments_rounded,
                          color: const Color(0xFF16A34A),
                        ),
                        const SizedBox(width: 14),
                        const Text(
                          'العملة',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        ..._presetCurrencies.map((symbol) {
                          final selected = settings.currencySymbol == symbol;
                          return ChoiceChip(
                            label: Text(symbol),
                            selected: selected,
                            onSelected: (_) =>
                                settings.setCurrencySymbol(symbol),
                          );
                        }),
                        ActionChip(
                          avatar: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('مخصصة'),
                          onPressed: () => _pickCustomCurrency(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(indent: 68),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _SettingIcon(
                          icon: Icons.text_fields_rounded,
                          color: const Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Text(
                            'حجم خط التطبيق',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          '${(settings.fontScale * 100).round()}%',
                          key: const Key('font_scale_value_text'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        IconButton.outlined(
                          key: const Key('font_scale_decrease'),
                          tooltip: 'تصغير الخط',
                          icon: const Icon(Icons.remove_rounded),
                          onPressed: settings.fontScale <= 0.85
                              ? null
                              : () => settings
                                  .setFontScale(settings.fontScale - 0.05),
                        ),
                        Expanded(
                          child: Slider(
                            key: const Key('font_scale_slider'),
                            value: settings.fontScale.clamp(0.85, 1.35),
                            min: 0.85,
                            max: 1.35,
                            divisions: 10,
                            label: '${(settings.fontScale * 100).round()}%',
                            onChanged: (value) => settings.setFontScale(value),
                          ),
                        ),
                        IconButton.outlined(
                          key: const Key('font_scale_increase'),
                          tooltip: 'تكبير الخط',
                          icon: const Icon(Icons.add_rounded),
                          onPressed: settings.fontScale >= 1.35
                              ? null
                              : () => settings
                                  .setFontScale(settings.fontScale + 0.05),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: <({String label, double scale})>[
                        (label: 'صغير', scale: 0.9),
                        (label: 'عادي', scale: 1.0),
                        (label: 'كبير', scale: 1.15),
                        (label: 'كبير جداً', scale: 1.3),
                      ].map((preset) {
                        final selected =
                            (settings.fontScale - preset.scale).abs() < 0.025;
                        return ChoiceChip(
                          label: Text(preset.label),
                          selected: selected,
                          onSelected: (_) =>
                              settings.setFontScale(preset.scale),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'معاينة: مصروفات اليوم 150 ج.م — مواصلات وأكل',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionLabel(label: 'الأمان والخصوصية'),
        Card(
          child: Column(
            children: <Widget>[
              SwitchListTile(
                key: const Key('setting_app_lock_switch'),
                shape: settings.appLockEnabled
                    ? const RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(16)),
                      )
                    : RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                secondary: _SettingIcon(
                  icon: Icons.lock_rounded,
                  color: const Color(0xFF0F766E),
                ),
                title: const Text(
                  'قفل التطبيق برمز سري',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  settings.appLockEnabled
                      ? 'مفعّل لحماية بياناتك المالية عند الفتح'
                      : 'اطلب رمز PIN أو بصمة عند فتح التطبيق',
                ),
                value: settings.appLockEnabled,
                onChanged: (value) => _toggleAppLock(context, value),
              ),
              if (settings.appLockEnabled) ...<Widget>[
                const Divider(indent: 68),
                ListTile(
                  key: const Key('setting_change_pin_tile'),
                  leading: _SettingIcon(
                    icon: Icons.password_rounded,
                    color: const Color(0xFF2563EB),
                  ),
                  title: const Text(
                    'تغيير الرمز السري',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('تحديث رمز القفل المكون من 4–6 أرقام'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => _changeAppLockPin(context),
                ),
                const Divider(indent: 68),
                SwitchListTile(
                  key: const Key('setting_biometric_switch'),
                  secondary: _SettingIcon(
                    icon: Icons.fingerprint_rounded,
                    color: const Color(0xFF7C3AED),
                  ),
                  title: const Text(
                    'الفتح بالبصمة',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('استخدام بصمة الإصبع أو الوجه لفتح التطبيق'),
                  value: settings.appLockBiometricEnabled,
                  onChanged: (value) => _toggleBiometric(context, value),
                ),
                const Divider(indent: 68),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          _SettingIcon(
                            icon: Icons.timer_outlined,
                            color: const Color(0xFFD97706),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Text(
                              'القفل التلقائي بعد الخلفية',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <({String label, int seconds})>[
                          (label: 'فوراً', seconds: 0),
                          (label: '30 ث', seconds: 30),
                          (label: '1 د', seconds: 60),
                          (label: '5 د', seconds: 300),
                        ].map((item) {
                          return ChoiceChip(
                            label: Text(item.label),
                            selected:
                                settings.appLockTimeoutSeconds == item.seconds,
                            onSelected: (_) => settings
                                .setAppLockTimeoutSeconds(item.seconds),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionLabel(label: 'التذكيرات الذكية'),
        Card(
          child: Column(
            children: <Widget>[
              SwitchListTile(
                key: const Key('setting_daily_reminder_switch'),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                secondary: _SettingIcon(
                  icon: Icons.notifications_active_rounded,
                  color: const Color(0xFFEA580C),
                ),
                title: const Text(
                  'تذكير يومي بتسجيل الرصيد',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'إشعار يومي لتذكيرك بتسجيل الأرصدة ومتابعة الصافي',
                ),
                value: settings.dailyBalanceReminderEnabled,
                onChanged: (value) => _toggleDailyReminder(context, value),
              ),
              const Divider(indent: 68),
              ListTile(
                key: const Key('setting_daily_reminder_time_tile'),
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                leading: _SettingIcon(
                  icon: Icons.schedule_rounded,
                  color: const Color(0xFF0284C7),
                ),
                title: const Text(
                  'وقت التذكير اليومي',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _formatReminderTime(
                    settings.dailyBalanceReminderHour,
                    settings.dailyBalanceReminderMinute,
                  ),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => _pickDailyReminderTime(context),
              ),
              const Divider(indent: 68),
              ListTile(
                key: const Key('setting_pin_widget_tile'),
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                leading: _SettingIcon(
                  icon: Icons.widgets_rounded,
                  color: const Color(0xFF0D9488),
                ),
                title: const Text(
                  'إضافة ويدجت للشاشة الرئيسية',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'عرض ملخص اليوم والشهر والصافي مع أزرار إضافة سريعة',
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () async {
                  final ok =
                      await context.read<HomeWidgetBridge>().requestPinWidget();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'تم إرسال طلب إضافة الويدجت إلى الشاشة الرئيسية'
                            : 'يمكنك إضافة الويدجت بالضغط مطولاً على الشاشة الرئيسية واختيار مصاريفي',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionLabel(label: 'النسخ الاحتياطي على جوجل (سحابي)'),
        Card(
          child: Column(
            children: <Widget>[
              if (!familyProvider.isSignedIn)
                ListTile(
                  key: const Key('cloud_backup_signin_tile'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: _SettingIcon(
                    icon: Icons.cloud_outlined,
                    color: const Color(0xFF2563EB),
                  ),
                  title: const Text(
                    'تسجيل الدخول بحساب جوجل',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'اربط حسابك لحفظ واستعادة نسخ احتياطية سحابية في أي وقت',
                  ),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: familyProvider.isBusy
                      ? null
                      : () => _signInWithGoogle(context),
                )
              else ...<Widget>[
                ListTile(
                  leading: _SettingIcon(
                    icon: Icons.cloud_done_rounded,
                    color: const Color(0xFF16A34A),
                  ),
                  title: Text(
                    familyProvider.currentUser!.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    familyProvider.currentUser!.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                  ),
                ),
                const Divider(indent: 68),
                ListTile(
                  key: const Key('cloud_backup_upload_tile'),
                  leading: _SettingIcon(
                    icon: Icons.cloud_upload_rounded,
                    color: colors.primary,
                  ),
                  title: const Text(
                    'رفع نسخة احتياطية إلى جوجل الآن',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('حفظ الأقسام والمصروفات والرواتب والإعدادات'),
                  onTap: familyProvider.isBusy
                      ? null
                      : () => _uploadCloudBackup(context),
                ),
                const Divider(indent: 68),
                ListTile(
                  key: const Key('cloud_backup_list_tile'),
                  leading: _SettingIcon(
                    icon: Icons.cloud_download_rounded,
                    color: const Color(0xFF2563EB),
                  ),
                  title: const Text(
                    'استعادة نسخة احتياطية من جوجل',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('عرض واسترجاع النسخ المحفوظة على حسابك'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: familyProvider.isBusy
                      ? null
                      : () => _openCloudBackupsSheet(context),
                ),
                const Divider(indent: 68),
                SwitchListTile(
                  key: const Key('setting_auto_cloud_backup_switch'),
                  shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(bottom: Radius.circular(16)),
                  ),
                  secondary: _SettingIcon(
                    icon: Icons.cloud_sync_rounded,
                    color: const Color(0xFF0D9488),
                  ),
                  title: const Text(
                    'النسخ الاحتياطي السحابي التلقائي',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    settings.lastAutoCloudBackupAt == null
                        ? 'يرفع نسخة صامتة تلقائياً عند فتح التطبيق حسب الجدول'
                        : 'آخر نسخة تلقائية: ${DatePeriodCalculator.formatShortDate(settings.lastAutoCloudBackupAt!)} ${DatePeriodCalculator.formatTime(settings.lastAutoCloudBackupAt!)}',
                    key: const Key('auto_backup_last_run_text'),
                  ),
                  value: settings.autoCloudBackupEnabled,
                  onChanged: (value) =>
                      settings.setAutoCloudBackup(enabled: value),
                ),
                if (settings.autoCloudBackupEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: AutoBackupFrequency.values.map((freq) {
                        final selected =
                            settings.autoCloudBackupFrequency == freq;
                        return ChoiceChip(
                          key: Key('auto_backup_freq_${freq.key}'),
                          label: Text(freq.labelAr),
                          selected: selected,
                          onSelected: (_) => settings.setAutoCloudBackup(
                            enabled: true,
                            frequency: freq,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionLabel(label: 'البيانات والأقسام'),
        Card(
          child: Column(
            children: <Widget>[
              ListTile(
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                leading: _SettingIcon(
                  icon: Icons.category_rounded,
                  color: const Color(0xFFEA580C),
                ),
                title: const Text(
                  'إدارة الأقسام',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('إضافة وتعديل وأرشفة أقسام المصروفات'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: onOpenCategories,
              ),
              const Divider(indent: 68),
              ListTile(
                key: const Key('setting_recurring_expenses_tile'),
                leading: _SettingIcon(
                  icon: Icons.repeat_rounded,
                  color: const Color(0xFF7C3AED),
                ),
                title: const Text(
                  'المصاريف المتكررة والاشتراكات',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('إيجار، باقات، واشتراكات تُسجل تلقائياً'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: onOpenRecurring,
              ),
              const Divider(indent: 68),
              ListTile(
                key: const Key('setting_debts_tile'),
                leading: _SettingIcon(
                  icon: Icons.handshake_outlined,
                  color: const Color(0xFF16A34A),
                ),
                title: const Text(
                  'دفتر الديون والسلف (ليّا / عليّا)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('متابعة المبالغ المستحقة والدفعات ومواعيد السداد'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: onOpenDebts,
              ),
              const Divider(indent: 68),
              ListTile(
                key: const Key('setting_bank_notifications_tile'),
                leading: _SettingIcon(
                  icon: Icons.notifications_active_outlined,
                  color: const Color(0xFF0284C7),
                ),
                title: const Text(
                  'قراءة إشعارات البنوك والمحافظ',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('فودافون كاش، إنستاباي، والبنوك محلياً 100%'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: onOpenBankNotifications,
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _SettingIcon(
                  icon: Icons.copy_all_rounded,
                  color: const Color(0xFF0891B2),
                ),
                title: const Text(
                  'تصدير نسخة احتياطية (JSON)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('نسخ كل البيانات والأقسام إلى الحافظة'),
                onTap: () => _exportBackup(context),
              ),
              const Divider(indent: 68),
              ListTile(
                key: const Key('setting_share_backup_file_tile'),
                leading: _SettingIcon(
                  icon: Icons.file_upload_outlined,
                  color: const Color(0xFF0D9488),
                ),
                title: const Text(
                  'مشاركة ملف النسخة الاحتياطية (.json)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('حفظ أو إرسال ملف نسخة كاملة شاملة الديون'),
                onTap: () => _shareBackupFile(context),
              ),
              const Divider(indent: 68),
              ListTile(
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                leading: _SettingIcon(
                  icon: Icons.restore_rounded,
                  color: const Color(0xFFD97706),
                ),
                title: const Text(
                  'استعادة نسخة احتياطية (JSON)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('لصق نسخة احتياطية سابقة واسترجاعها'),
                onTap: () => _importBackup(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionLabel(label: 'تحديثات التطبيق (OTA)'),
        Card(
          child: Column(
            children: <Widget>[
              ListTile(
                key: const Key('setting_check_updates_tile'),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                leading: _SettingIcon(
                  icon: Icons.system_update_rounded,
                  color: colors.primary,
                ),
                title: const Text(
                  'التحقق من التحديثات الآن',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  updateProvider.isChecking
                      ? 'جاري التحقق من توفر إصدار أحدث...'
                      : 'الإصدار الحالي: v$installedVersion',
                ),
                trailing: updateProvider.isChecking
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : const Icon(Icons.chevron_left_rounded),
                onTap: updateProvider.isChecking
                    ? null
                    : () => _checkForUpdatesNow(context),
              ),
              const Divider(indent: 68),
              SwitchListTile(
                key: const Key('setting_auto_update_switch'),
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                secondary: _SettingIcon(
                  icon: Icons.autorenew_rounded,
                  color: const Color(0xFF0284C7),
                ),
                title: const Text(
                  'التحقق تلقائياً عند فتح التطبيق',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('فحص صامت في الخلفية عند توفر إصدار أحدث'),
                value: settings.autoCheckUpdates,
                onChanged: (value) => settings.setAutoCheckUpdates(value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: _SettingIcon(
              icon: Icons.info_outline_rounded,
              color: colors.onSurfaceVariant,
            ),
            title: Text(
              'مصاريفي · الإصدار $installedVersion',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'تطبيق يعمل بدون إنترنت ويحفظ بياناتك محلياً على جهازك بأمان.',
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _SettingIcon extends StatelessWidget {
  const _SettingIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}

class _ImportJsonDialog extends StatefulWidget {
  const _ImportJsonDialog();

  @override
  State<_ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends State<_ImportJsonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('استعادة نسخة احتياطية'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'الصق نص النسخة الاحتياطية (JSON). سيتم استبدال البيانات الحالية بالبيانات المستعادة.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: 6,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText: '{ "categories": [...], "expenses": [...] }',
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('استعادة'),
        ),
      ],
    );
  }
}

class _CloudBackupsSheet extends StatelessWidget {
  const _CloudBackupsSheet();

  @override
  Widget build(BuildContext context) {
    final familyProvider = context.watch<FamilyProvider>();
    final backups = familyProvider.cloudBackups;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'النسخ الاحتياطية على جوجل',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'اختر أي نسخة محفوظة لاستعادة الأقسام والمصروفات والرواتب والإعدادات.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            if (backups.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'لا توجد نسخ احتياطية محفوظة على حسابك بعد.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ...backups.map((snap) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colors.primary.withValues(alpha: 0.14),
                        child: Icon(Icons.cloud_done_rounded,
                            color: colors.primary),
                      ),
                      title: Text(
                        snap.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${snap.categoriesCount} قسم · ${snap.expensesCount} مصروف · ${snap.incomesCount} دخل\n${DatePeriodCalculator.formatShortDate(snap.createdAt)} ${DatePeriodCalculator.formatTime(snap.createdAt)}',
                      ),
                      isThreeLine: true,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          FilledButton.tonal(
                            key: Key('restore_cloud_backup_${snap.id}'),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('استعادة النسخة'),
                                  content: const Text(
                                    'سيتم استبدال البيانات المحلية الحالية بهذه النسخة السحابية. هل تريد المتابعة؟',
                                  ),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(false),
                                      child: const Text('إلغاء'),
                                    ),
                                    FilledButton(
                                      key: const Key(
                                        'confirm_restore_cloud_backup',
                                      ),
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(true),
                                      child: const Text('استعادة'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true || !context.mounted) return;
                              final incomesProvider =
                                  context.read<IncomesProvider>();
                              final balanceProvider =
                                  context.read<BalanceProvider>();
                              final recurringProvider =
                                  context.read<RecurringProvider>();
                              final debtsProvider =
                                  context.read<DebtsProvider>();
                              final settingsProvider =
                                  context.read<SettingsProvider>();
                              final result = await context
                                  .read<ExpensesProvider>()
                                  .importBackupJson(
                                    snap.payloadJson,
                                    onRestoreIncomes:
                                        incomesProvider.restoreAll,
                                    onRestoreSettings:
                                        settingsProvider.applyBackupSettings,
                                    onRestoreBalance:
                                        balanceProvider.restoreAll,
                                    onRestoreRecurring:
                                        recurringProvider.restoreAll,
                                    onRestoreDebts: debtsProvider.restoreAll,
                                  );
                              if (!context.mounted) return;
                              Navigator.of(context).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تمت استعادة النسخة السحابية بنجاح (${result.categoriesCount} قسم، ${result.expensesCount} مصروف، ${result.incomesCount} دخل)',
                                  ),
                                ),
                              );
                            },
                            child: const Text('استعادة'),
                          ),
                          IconButton(
                            tooltip: 'حذف النسخة',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: colors.error,
                              size: 20,
                            ),
                            onPressed: () =>
                                familyProvider.deleteCloudBackup(snap.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _PinSetupDialog extends StatefulWidget {
  const _PinSetupDialog({required this.title});

  final String title;

  @override
  State<_PinSetupDialog> createState() => _PinSetupDialogState();
}

class _PinSetupDialogState extends State<_PinSetupDialog> {
  final _controller = TextEditingController();
  String? _firstPin;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onContinue() {
    final pin = ArabicNormalizer.normalizeDigits(_controller.text.trim());
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      setState(() => _errorText = 'أدخل من 4 إلى 6 أرقام إنجليزية أو عربية');
      return;
    }

    if (_firstPin == null) {
      setState(() {
        _firstPin = pin;
        _controller.clear();
        _errorText = null;
      });
    } else if (_firstPin != pin) {
      setState(() {
        _errorText = 'الرمز غير متطابق، أعد إدخاله';
        _controller.clear();
      });
    } else {
      Navigator.of(context).pop(pin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConfirmStep = _firstPin != null;
    return AlertDialog(
      title: Text(isConfirmStep ? 'تأكيد الرمز السري' : widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              isConfirmStep
                  ? 'أعد إدخال نفس الرمز السري للتأكيد.'
                  : 'اختر رمزاً سرياً مكوناً من 4 إلى 6 أرقام.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('pin_setup_field'),
                controller: _controller,
                autofocus: true,
                obscureText: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                onSubmitted: (_) => _onContinue(),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: InputDecoration(
                  labelText: isConfirmStep ? 'تأكيد الرمز' : 'الرمز السري',
                  errorText: _errorText,
                ),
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
          key: const Key('pin_confirm_button'),
          onPressed: _onContinue,
          child: Text(isConfirmStep ? 'حفظ القفل' : 'التالي'),
        ),
      ],
    );
  }
}

class _VerifyPinDialog extends StatefulWidget {
  const _VerifyPinDialog({
    required this.title,
    required this.expectedHash,
    required this.salt,
    required this.service,
  });

  final String title;
  final String expectedHash;
  final String salt;
  final AppLockService service;

  @override
  State<_VerifyPinDialog> createState() => _VerifyPinDialogState();
}

class _VerifyPinDialogState extends State<_VerifyPinDialog> {
  final _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onVerify() {
    final pin = ArabicNormalizer.normalizeDigits(_controller.text.trim());
    if (widget.service.verifyPin(
      pin,
      hash: widget.expectedHash,
      salt: widget.salt,
    )) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _errorText = 'الرمز السري غير صحيح';
        _controller.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            key: const Key('pin_verify_field'),
            controller: _controller,
            autofocus: true,
            obscureText: true,
            maxLength: 6,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            onSubmitted: (_) => _onVerify(),
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            decoration: InputDecoration(
              labelText: 'الرمز السري الحالي',
              errorText: _errorText,
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('pin_verify_button'),
          onPressed: _onVerify,
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}


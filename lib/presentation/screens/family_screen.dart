import 'package:flutter/services.dart';
import 'package:masarify/core/utils/arabic_normalizer.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/presentation/screens/member_detail_screen.dart';
import 'package:masarify/presentation/widgets/income_ledger_sheet.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/family_provider.dart';
import 'package:masarify/state/incomes_provider.dart';
import 'package:masarify/state/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Family hub allowing the Father to create a join code, add Wife/Children,
/// assign allowances/bonuses, and monitor their expenses live; and allowing
/// Wife/Children to link with the Father's code.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  final _joinCodeController = TextEditingController();

  @override
  void dispose() {
    _joinCodeController.dispose();
    super.dispose();
  }

  Future<void> _editDisplayName(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _SimpleTextDialog(
        title: 'الاسم الظاهر في الأسرة',
        label: 'الاسم',
        initialValue: settings.userDisplayName,
      ),
    );
    if (name != null && context.mounted) {
      await settings.setUserDisplayName(name);
    }
  }

  Future<void> _createFamilyGroup(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final familyProvider = context.read<FamilyProvider>();
    if (!familyProvider.isSignedIn) {
      final ok = await familyProvider.signInWithGoogle();
      if (!ok || !context.mounted) return;
    }

    final familyName = await showDialog<String>(
      context: context,
      builder: (_) => const _SimpleTextDialog(
        title: 'إنشاء مجموعة الأسرة',
        label: 'اسم الأسرة',
        initialValue: 'أسرتي',
      ),
    );
    if (familyName == null || !context.mounted) return;

    final group = await familyProvider.createFamily(
      familyName: familyName,
      ownerName: settings.userDisplayName,
    );
    if (group != null && context.mounted) {
      await settings.setActiveFamilyId(group.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إنشاء الأسرة! كود الربط: ${group.joinCode}'),
        ),
      );
    }
  }

  Future<void> _joinByCode(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final familyProvider = context.read<FamilyProvider>();
    final code = _joinCodeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كود الربط الذي شاركه الأب معك')),
      );
      return;
    }
    if (!familyProvider.isSignedIn) {
      final ok = await familyProvider.signInWithGoogle();
      if (!ok || !context.mounted) return;
    }

    final role = settings.familyRole.isFather
        ? FamilyRole.wife
        : settings.familyRole;
    final group = await familyProvider.joinFamilyByCode(
      code: code,
      memberName: settings.userDisplayName,
      role: role,
    );
    if (group != null && context.mounted) {
      await settings.setFamilyRole(role);
      await settings.setActiveFamilyId(group.id);
      _joinCodeController.clear();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم الربط بمجموعة "${group.familyName}" بنجاح!'),
        ),
      );
    } else if (familyProvider.errorMessage != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(familyProvider.errorMessage!)),
      );
    }
  }

  Future<void> _addLocalMember(BuildContext context) async {
    final result = await showDialog<({
      String name,
      FamilyRole role,
      double allowance,
    })>(
      context: context,
      builder: (_) => const _AddFamilyMemberDialog(),
    );
    if (result == null || !context.mounted) return;

    await context.read<FamilyProvider>().addLocalMember(
          name: result.name,
          role: result.role,
          monthlyAllowance: result.allowance,
        );
  }

  Future<void> _editLocalMember(
    BuildContext context,
    FamilyMemberSummary summary,
  ) async {
    final localId = summary.localId;
    if (localId == null) return;
    final familyProvider = context.read<FamilyProvider>();
    final existing = familyProvider.localMembers
        .where((m) => m.id == localId)
        .firstOrNull;
    if (existing == null) return;

    final result = await showDialog<({
      String name,
      FamilyRole role,
      double allowance,
    })>(
      context: context,
      builder: (_) => _AddFamilyMemberDialog(existing: existing),
    );
    if (result == null || !context.mounted) return;

    await familyProvider.updateLocalMember(
      existing.copyWith(
        name: result.name,
        role: result.role,
        monthlyAllowance: result.allowance,
      ),
    );
  }

  Future<void> _confirmDeleteLocalMember(
    BuildContext context,
    FamilyMemberSummary summary,
  ) async {
    final localId = summary.localId;
    if (localId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف فرد الأسرة'),
        content: Text('هل أنت متأكد من حذف "${summary.name}"؟'),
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
    if (confirmed != true || !context.mounted) return;
    await context.read<FamilyProvider>().deleteLocalMember(localId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حذف "${summary.name}"')),
      );
    }
  }

  Future<void> _refreshFamily(BuildContext context) async {
    await context.read<FamilyProvider>().refreshFamily(showIndicator: true);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final familyProvider = context.watch<FamilyProvider>();
    final expensesProvider = context.watch<ExpensesProvider>();
    final incomesProvider = context.watch<IncomesProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = settings.currencySymbol;
    final role = settings.familyRole;
    final range = expensesProvider.currentRange;
    final activeFamily = familyProvider.activeFamily;
    final summaries = familyProvider.buildMemberSummaries(range);
    final lastSyncedAt = familyProvider.lastSyncedAt;

    return RefreshIndicator(
      onRefresh: () => _refreshFamily(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: <Widget>[
        // Role & Google Account Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.badge_rounded, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'تحديد الدور والحساب',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _editDisplayName(context),
                      icon: const Icon(Icons.edit_rounded, size: 16),
                      label: Text(
                        settings.userDisplayName.isEmpty
                            ? 'اكتب اسمك'
                            : settings.userDisplayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SegmentedButton<FamilyRole>(
                  segments: FamilyRole.values
                      .map(
                        (r) => ButtonSegment<FamilyRole>(
                          value: r,
                          label: Text(
                            r.shortLabelAr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: Icon(r.icon, size: 17),
                        ),
                      )
                      .toList(),
                  selected: <FamilyRole>{role},
                  onSelectionChanged: (sel) {
                    if (sel.isNotEmpty) {
                      settings.setFamilyRole(sel.first);
                    }
                  },
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 8),
                if (familyProvider.isSignedIn)
                  Row(
                    children: <Widget>[
                      CircleAvatar(
                        backgroundColor: colors.primary.withValues(alpha: 0.14),
                        child: Icon(Icons.verified_user_rounded,
                            color: colors.primary),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              familyProvider.currentUser!.displayName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              familyProvider.currentUser!.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: familyProvider.isBusy
                            ? null
                            : () => familyProvider.signOut(),
                        child: const Text('خروج'),
                      ),
                    ],
                  )
                else
                  FilledButton.icon(
                    key: const Key('family_google_signin_button'),
                    onPressed: familyProvider.isBusy
                        ? null
                        : () => familyProvider.signInWithGoogle(),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('تسجيل الدخول بحساب جوجل للربط اللحظي'),
                  ),
                if (familyProvider.errorMessage != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    familyProvider.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (role.isFather) ...<Widget>[
          // Father Join Code Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'كود ربط الزوجة والأولاد',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activeFamily == null
                        ? 'أنشئ مجموعة الأسرة لتوليد كود مشاركة خاص بك لربط هواتف الزوجة والأولاد ومتابعة مصاريفهم أول بأول.'
                        : 'شارك هذا الكود مع الزوجة والأولاد لإدخاله في تطبيق "مصاريفي" على هواتفهم.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (activeFamily == null)
                    FilledButton.icon(
                      key: const Key('create_family_button'),
                      onPressed: familyProvider.isBusy
                          ? null
                          : () => _createFamilyGroup(context),
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: const Text('إنشاء مجموعة الأسرة وتوليد الكود'),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  activeFamily.familyName,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    activeFamily.joinCode,
                                    key: const Key('family_join_code_text'),
                                    style:
                                        theme.textTheme.headlineSmall?.copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: activeFamily.joinCode),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم نسخ كود الربط بنجاح'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            label: const Text('نسخ'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'أفراد الأسرة (${summaries.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (lastSyncedAt != null)
                      Text(
                        'آخر تحديث: ${DatePeriodCalculator.formatTime(lastSyncedAt)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('family_refresh_button'),
                tooltip: 'تحديث بيانات الأسرة',
                onPressed: familyProvider.isRefreshing
                    ? null
                    : () => _refreshFamily(context),
                icon: familyProvider.isRefreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 20),
              ),
              TextButton.icon(
                key: const Key('add_local_member_button'),
                onPressed: () => _addLocalMember(context),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('إضافة فرد'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (summaries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'لا يوجد أفراد مسجلون بعد. يمكنك إضافة الزوجة أو الأولاد محلياً أو مشاركة كود الربط ليظهروا هنا تلقائياً.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...summaries.map((m) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: InkWell(
                    key: Key('member_card_${m.name}'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MemberDetailScreen(
                            memberKey: m.key,
                            memberName: m.name,
                            memberRole: m.role,
                            fallbackAllowance: m.baseAllowance,
                            localId: m.localId,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              CircleAvatar(
                                backgroundColor:
                                    colors.primary.withValues(alpha: 0.14),
                                child: Icon(m.role.icon, color: colors.primary),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      m.name,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${m.role.shortLabelAr} · ${m.isLinked ? "مربوط لحظياً" : "محلي"}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        color: m.isLinked
                                            ? const Color(0xFF16A34A)
                                            : colors.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!m.isLinked && m.localId != null) ...<Widget>[
                                IconButton(
                                  key: Key('edit_member_${m.name}'),
                                  tooltip: 'تعديل الفرد',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  onPressed: () => _editLocalMember(context, m),
                                ),
                                IconButton(
                                  key: Key('delete_member_${m.name}'),
                                  tooltip: 'حذف الفرد',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: colors.error,
                                  ),
                                  onPressed: () =>
                                      _confirmDeleteLocalMember(context, m),
                                ),
                              ],
                              const Icon(Icons.chevron_left_rounded),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'المصروف: ${CurrencyFormatter.format(m.totalAssigned, symbol: currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  'صرفت: ${CurrencyFormatter.format(m.totalSpent, symbol: currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFEA580C),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  'باقي: ${CurrencyFormatter.format(m.remaining, symbol: currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: m.remaining < 0
                                        ? colors.error
                                        : const Color(0xFF16A34A),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ] else ...<Widget>[
          // Wife / Child View: Join by Code & Received Allowance Summary
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    activeFamily == null
                        ? 'الربط بحساب الأب بالكود'
                        : 'مرتبط بـ ${activeFamily.familyName}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (activeFamily == null) ...<Widget>[
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: const Key('join_family_code_field'),
                        controller: _joinCodeController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'كود الربط (8 حروف/أرقام)',
                          hintText: 'ABCD1234',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const Key('join_family_button'),
                      onPressed: familyProvider.isBusy
                          ? null
                          : () => _joinByCode(context),
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('ربط بحساب الأب الآن'),
                    ),
                  ] else ...<Widget>[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.sync_rounded,
                              color: Color(0xFF16A34A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              lastSyncedAt != null
                                  ? 'تم الربط مع الأب (${activeFamily.ownerName}) — آخر تحديث: ${DatePeriodCalculator.formatTime(lastSyncedAt)}'
                                  : 'تم الربط مع الأب (${activeFamily.ownerName}) — يتم مشاركة مصاريفك تلقائياً أول بأول.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF15803D),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'تحديث',
                            onPressed: familyProvider.isRefreshing
                                ? null
                                : () => _refreshFamily(context),
                            icon: familyProvider.isRefreshing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.refresh_rounded,
                                    color: Color(0xFF16A34A),
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            'المصروف والرصيد في هذه الفترة',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'من الأب: ${CurrencyFormatter.format(familyProvider.totalReceivedInRange(range), symbol: currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  'مصادر أخرى: ${CurrencyFormatter.format(incomesProvider.totalIncome, symbol: currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'الإجمالي المتاح: ${CurrencyFormatter.format(familyProvider.totalReceivedInRange(range) + incomesProvider.totalIncome, symbol: currency)}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: const Color(0xFF16A34A),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...familyProvider
                        .incomesForMember(
                          familyProvider.currentUser?.uid ?? '',
                          range,
                        )
                        .map((inc) {
                      final type = IncomeType.fromKey(inc.typeKey);
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(type.icon, color: type.color),
                        title: Text(
                          inc.title.isNotEmpty ? inc.title : type.labelAr,
                        ),
                        subtitle: Text(
                          'من الأب · ${type.labelAr} · ${DatePeriodCalculator.formatShortDate(inc.date)}',
                        ),
                        trailing: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            CurrencyFormatter.format(
                              inc.amount,
                              symbol: currency,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    FilledButton.tonalIcon(
                      key: const Key('member_add_manual_balance_button'),
                      onPressed: () => IncomeLedgerSheet.show(context),
                      icon: const Icon(Icons.add_card_rounded, size: 18),
                      label: const Text('إضافة رصيد يدوي / مصدر آخر'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await familyProvider.leaveFamily();
                        await settings.setActiveFamilyId('');
                      },
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('مغادرة المجموعة'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        ],
      ),
    );
  }
}

class _SimpleTextDialog extends StatefulWidget {
  const _SimpleTextDialog({
    required this.title,
    required this.label,
    this.initialValue = '',
  });

  final String title;
  final String label;
  final String initialValue;

  @override
  State<_SimpleTextDialog> createState() => _SimpleTextDialogState();
}

class _SimpleTextDialogState extends State<_SimpleTextDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _AddFamilyMemberDialog extends StatefulWidget {
  const _AddFamilyMemberDialog({this.existing});

  final FamilyMemberLocal? existing;

  @override
  State<_AddFamilyMemberDialog> createState() => _AddFamilyMemberDialogState();
}

class _AddFamilyMemberDialogState extends State<_AddFamilyMemberDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _allowanceController;
  late FamilyRole _role;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _allowanceController = TextEditingController(
      text: existing != null && existing.monthlyAllowance > 0
          ? existing.monthlyAllowance.toStringAsFixed(
              existing.monthlyAllowance % 1 == 0 ? 0 : 2,
            )
          : '',
    );
    _role = existing?.role == FamilyRole.child
        ? FamilyRole.child
        : FamilyRole.wife;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _allowanceController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اكتب اسم الفرد');
      return;
    }
    final allowance = double.tryParse(
          ArabicNormalizer.normalizeDigits(_allowanceController.text.trim()),
        ) ??
        0.0;
    Navigator.of(context).pop((
      name: name,
      role: _role,
      allowance: allowance < 0 ? 0.0 : allowance,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'تعديل فرد الأسرة' : 'إضافة فرد للأسرة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SegmentedButton<FamilyRole>(
              segments: const <ButtonSegment<FamilyRole>>[
                ButtonSegment<FamilyRole>(
                  value: FamilyRole.wife,
                  label: Text('الزوجة'),
                ),
                ButtonSegment<FamilyRole>(
                  value: FamilyRole.child,
                  label: Text('الأولاد'),
                ),
              ],
              selected: <FamilyRole>{_role},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) setState(() => _role = sel.first);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('local_member_name_field'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'الاسم',
                hintText: 'مثال: سارة / عمر',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _allowanceController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'المصروف الشهري الأساسي (اختياري)',
                  hintText: '0',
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
          key: const Key('save_local_member_button'),
          onPressed: _save,
          child: Text(_isEditing ? 'حفظ' : 'إضافة'),
        ),
      ],
    );
  }
}

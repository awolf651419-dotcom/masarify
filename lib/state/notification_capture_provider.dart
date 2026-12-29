import 'package:flutter/foundation.dart';
import 'package:masarify/core/notifications/bank_notification_parser.dart';
import 'package:masarify/core/notifications/notification_capture_bridge.dart';
import 'package:masarify/data/models/captured_notification_model.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/data/repositories/captured_notification_repository.dart';
import 'package:masarify/state/expenses_provider.dart';
import 'package:masarify/state/incomes_provider.dart';

/// Coordinates local Android bank/wallet notification ingestion, parsing,
/// deduplication, and 1-tap approval into expenses or incomes.
class NotificationCaptureProvider extends ChangeNotifier {
  NotificationCaptureProvider(
    this._repository,
    this._bridge, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final CapturedNotificationRepository _repository;
  final NotificationCaptureBridge _bridge;
  final DateTime Function() _clock;

  List<CapturedNotificationModel> _items = <CapturedNotificationModel>[];
  bool _permissionGranted = false;
  bool _isSyncing = false;
  bool _isLoaded = false;
  bool _listenerAttached = false;
  List<CategoryModel> _latestCategories = const <CategoryModel>[];

  List<CapturedNotificationModel> get items => List.unmodifiable(_items);
  List<CapturedNotificationModel> get pendingItems =>
      _items.where((i) => i.isPending).toList(growable: false);
  List<CapturedNotificationModel> get historyItems =>
      _items.where((i) => !i.isPending).toList(growable: false);
  int get pendingCount => _items.where((i) => i.isPending).length;
  bool get permissionGranted => _permissionGranted;
  bool get isSyncing => _isSyncing;
  bool get isLoaded => _isLoaded;

  void updateCategories(List<CategoryModel> activeCategories) {
    _latestCategories = activeCategories;
  }

  Future<void> initialize({
    required bool captureEnabled,
    required List<CategoryModel> categories,
  }) async {
    _latestCategories = categories;
    if (!_listenerAttached) {
      _listenerAttached = true;
      _bridge.setOnNotificationListener(() {
        refreshPermissionAndSync(_latestCategories);
      });
    }
    await _bridge.setCaptureEnabled(captureEnabled);
    _permissionGranted = await _bridge.isListenerPermissionGranted();
    _items = await _repository.getAll();
    _isLoaded = true;
    notifyListeners();
    if (captureEnabled) {
      await _drainAndStore(categories);
    }
  }

  @override
  void dispose() {
    if (_listenerAttached) {
      _bridge.setOnNotificationListener(null);
      _listenerAttached = false;
    }
    super.dispose();
  }

  Future<void> setCaptureEnabled(
    bool enabled, {
    required List<CategoryModel> categories,
  }) async {
    _latestCategories = categories;
    await _bridge.setCaptureEnabled(enabled);
    _permissionGranted = await _bridge.isListenerPermissionGranted();
    if (enabled) {
      await _drainAndStore(categories);
    } else {
      notifyListeners();
    }
  }

  Future<void> openListenerSettings() async {
    await _bridge.openListenerSettings();
  }

  Future<int> refreshPermissionAndSync(
    List<CategoryModel> categories, {
    bool syncQueue = true,
  }) async {
    _latestCategories = categories;
    _permissionGranted = await _bridge.isListenerPermissionGranted();
    if (!syncQueue) {
      notifyListeners();
      return 0;
    }
    return _drainAndStore(categories);
  }

  Future<int> _drainAndStore(List<CategoryModel> categories) async {
    if (_isSyncing) return 0;
    _isSyncing = true;
    notifyListeners();
    var added = 0;
    try {
      final rawList = await _bridge.drainPendingNotifications();
      final now = _clock();
      for (final raw in rawList) {
        final parsed = BankNotificationParser.parse(
          title: raw.title,
          body: raw.body,
          packageName: raw.packageName,
          appLabel: raw.appLabel,
          receivedAt: raw.timestampMs > 0 ? raw.timestamp : now,
        );
        if (parsed == null) continue;
        final suggestedCatId =
            BankNotificationParser.suggestCategoryId(parsed, categories);
        final inserted = await _repository.insertIfAbsent(
          parsed.toModel(
            suggestedCategoryId: suggestedCatId,
            createdAt: now,
          ),
        );
        if (inserted != null) {
          added++;
        }
      }
      _items = await _repository.getAll();
      _isLoaded = true;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
    return added;
  }

  /// Parses manually pasted SMS/notification text and enqueues it for review.
  Future<CapturedNotificationModel?> importManualText({
    required String text,
    String sourceTitle = '',
    required List<CategoryModel> categories,
  }) async {
    _latestCategories = categories;
    final parsed = BankNotificationParser.parse(
      title: sourceTitle,
      body: text,
      receivedAt: _clock(),
    );
    if (parsed == null) return null;
    final suggestedCatId =
        BankNotificationParser.suggestCategoryId(parsed, categories);
    final inserted = await _repository.insertIfAbsent(
      parsed.toModel(
        suggestedCategoryId: suggestedCatId,
        createdAt: _clock(),
      ),
    );
    _items = await _repository.getAll();
    notifyListeners();
    return inserted;
  }

  Future<int?> approveAsExpense(
    CapturedNotificationModel item,
    ExpensesProvider expenses, {
    int? categoryId,
    String? title,
    double? amount,
    DateTime? date,
    String? note,
  }) async {
    final itemId = item.id;
    final resolvedCategoryId =
        categoryId ?? item.suggestedCategoryId ?? _latestCategories.firstOrNull?.id;
    if (itemId == null || resolvedCategoryId == null) return null;

    final balanceNote = item.remainingBalance != null
        ? 'الرصيد المتاح بعد العملية: ${item.remainingBalance!.toStringAsFixed(2)}'
        : null;
    final mergedNote = <String>[
      if (note != null && note.trim().isNotEmpty) note.trim(),
      'مصدر الإشعار: ${item.sourceLabel}',
      ?balanceNote,
    ].join(' · ');

    final created = await expenses.addExpense(
      amount: amount ?? item.amount,
      categoryId: resolvedCategoryId,
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : item.suggestedTitle,
      note: mergedNote,
      date: date ?? item.receivedAt,
    );
    await _repository.updateStatus(
      itemId,
      CapturedNotificationStatus.approved,
      linkedExpenseId: created.id,
    );
    _items = await _repository.getAll();
    notifyListeners();
    return created.id;
  }

  Future<int?> approveAsIncome(
    CapturedNotificationModel item,
    IncomesProvider incomes, {
    IncomeType type = IncomeType.extra,
    String? title,
    double? amount,
    DateTime? date,
    String? note,
  }) async {
    final itemId = item.id;
    if (itemId == null) return null;

    final mergedNote = <String>[
      if (note != null && note.trim().isNotEmpty) note.trim(),
      'مصدر الإشعار: ${item.sourceLabel}',
    ].join(' · ');

    final created = await incomes.addIncome(
      amount: amount ?? item.amount,
      type: type,
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : item.suggestedTitle,
      note: mergedNote,
      date: date ?? item.receivedAt,
    );
    await _repository.updateStatus(
      itemId,
      CapturedNotificationStatus.approved,
      linkedIncomeId: created.id,
    );
    _items = await _repository.getAll();
    notifyListeners();
    return created.id;
  }

  Future<void> markApprovedManually(
    int id, {
    int? linkedExpenseId,
    int? linkedIncomeId,
  }) async {
    await _repository.updateStatus(
      id,
      CapturedNotificationStatus.approved,
      linkedExpenseId: linkedExpenseId,
      linkedIncomeId: linkedIncomeId,
    );
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<void> dismissItem(int id) async {
    await _repository.updateStatus(
      id,
      CapturedNotificationStatus.dismissed,
    );
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<void> dismissAllPending() async {
    await _repository.dismissAllPending();
    _items = await _repository.getAll();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    await _repository.clearProcessedHistory();
    _items = await _repository.getAll();
    notifyListeners();
  }
}

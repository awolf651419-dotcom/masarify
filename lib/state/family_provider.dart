import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/foundation.dart';
import 'package:masarify/core/backup/auto_backup_service.dart';
import 'package:masarify/data/cloud/cloud_backend_service.dart';
import 'package:masarify/data/models/category_model.dart';
import 'package:masarify/data/models/expense_model.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/data/models/income_model.dart';
import 'package:masarify/data/models/period_range.dart';
import 'package:masarify/data/repositories/family_member_repository.dart';

/// Unified member view combining cloud-linked family members and locally tracked
/// family members (Wife / Children).
class FamilyMemberSummary {
  const FamilyMemberSummary({
    required this.key,
    required this.name,
    required this.role,
    required this.isLinked,
    this.localId,
    this.remoteUid,
    this.baseAllowance = 0.0,
    this.totalAssigned = 0.0,
    this.totalSpent = 0.0,
    this.expenseCount = 0,
  });

  final String key;
  final String name;
  final FamilyRole role;
  final bool isLinked;
  final int? localId;
  final String? remoteUid;
  final double baseAllowance;
  final double totalAssigned;
  final double totalSpent;
  final int expenseCount;

  double get remaining => totalAssigned - totalSpent;
}

/// Manages Google Auth, family linking by join code, live Firestore expense
/// & allowance streams, local member records, and Google Cloud backups.
class FamilyProvider extends ChangeNotifier {
  FamilyProvider({
    required CloudBackendService cloudService,
    required FamilyMemberRepository memberRepository,
  })  : _cloud = cloudService,
        _memberRepo = memberRepository;

  final CloudBackendService _cloud;
  final FamilyMemberRepository _memberRepo;

  StreamSubscription<CloudUser?>? _authSub;
  StreamSubscription<FamilyGroup?>? _familySub;
  StreamSubscription<List<FamilyExpenseEntry>>? _expSub;
  StreamSubscription<List<FamilyIncomeEntry>>? _incSub;

  CloudUser? _currentUser;
  FamilyGroup? _activeFamily;
  List<FamilyMemberLocal> _localMembers = <FamilyMemberLocal>[];
  List<FamilyExpenseEntry> _familyExpenses = <FamilyExpenseEntry>[];
  List<FamilyIncomeEntry> _familyIncomes = <FamilyIncomeEntry>[];
  List<CloudBackupSnapshot> _cloudBackups = <CloudBackupSnapshot>[];

  bool _isBusy = false;
  bool _isRefreshing = false;
  DateTime? _lastSyncedAt;
  String? _errorMessage;
  FamilyRole _currentRole = FamilyRole.father;

  CloudUser? get currentUser => _currentUser;
  bool get isSignedIn => _currentUser != null;
  FamilyGroup? get activeFamily => _activeFamily;
  List<FamilyMemberLocal> get localMembers => List.unmodifiable(_localMembers);
  List<FamilyExpenseEntry> get familyExpenses =>
      List.unmodifiable(_familyExpenses);
  List<FamilyIncomeEntry> get familyIncomes =>
      List.unmodifiable(_familyIncomes);
  List<CloudBackupSnapshot> get cloudBackups =>
      List.unmodifiable(_cloudBackups);
  bool get isBusy => _isBusy;
  bool get isRefreshing => _isRefreshing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get errorMessage => _errorMessage;
  bool get isLinkedToFamily => _activeFamily != null;
  bool get isFamilyOwner =>
      _activeFamily != null &&
      _currentUser != null &&
      _activeFamily!.ownerId == _currentUser!.uid;
  bool get isLinkedMember =>
      _activeFamily != null &&
      _currentUser != null &&
      _activeFamily!.ownerId != _currentUser!.uid;

  void syncRole(FamilyRole role) {
    if (_currentRole == role) return;
    _currentRole = role;
    _attachFamilyStreams();
  }

  Future<void> initialize() async {
    _currentUser = _cloud.currentUser;
    _localMembers = await _memberRepo.getAll();
    _authSub?.cancel();
    _authSub = _cloud.authStateChanges().listen((user) async {
      _currentUser = user;
      if (user != null) {
        await refreshFamily();
      } else {
        _detachFamilyStreams();
        _activeFamily = null;
        _familyExpenses = <FamilyExpenseEntry>[];
        _familyIncomes = <FamilyIncomeEntry>[];
        _cloudBackups = <CloudBackupSnapshot>[];
      }
      notifyListeners();
    });
    if (_currentUser != null) {
      await refreshFamily();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _detachFamilyStreams();
    super.dispose();
  }

  Future<bool> signInWithGoogle() async {
    _setBusy(true);
    try {
      _currentUser = await _cloud.signInWithGoogle();
      await refreshFamily();
      return true;
    } catch (e) {
      _errorMessage = _formatAuthError(e);
      return false;
    } finally {
      _setBusy(false);
    }
  }

  String _formatAuthError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'web-context-canceled':
        case 'canceled':
          return 'تم إلغاء تسجيل الدخول بحساب جوجل.';
        case 'network-request-failed':
          return 'تعذر الاتصال بالإنترنت. تأكد من اتصالك بالشبكة وحاول مرة أخرى.';
        case 'invalid-cert-hash':
          return 'تعذر التحقق من توقيع التطبيق لدى Firebase (invalid-cert-hash).';
        case 'operation-not-allowed':
          return 'تسجيل الدخول بحساب جوجل غير مفعّل في إعدادات Firebase.';
      }
    }
    return 'تعذر تسجيل الدخول بحساب جوجل: $error';
  }

  Future<void> signOut() async {
    _setBusy(true);
    try {
      await _cloud.signOut();
      _detachFamilyStreams();
      _currentUser = null;
      _activeFamily = null;
      _familyExpenses = <FamilyExpenseEntry>[];
      _familyIncomes = <FamilyIncomeEntry>[];
      _cloudBackups = <CloudBackupSnapshot>[];
    } finally {
      _setBusy(false);
    }
  }

  Future<void> refreshFamily({bool showIndicator = false}) async {
    if (showIndicator) {
      _isRefreshing = true;
      _errorMessage = null;
      notifyListeners();
    }
    try {
      _localMembers = await _memberRepo.getAll();
      if (_currentUser == null) return;
      _activeFamily = await _cloud.loadMyFamily();
      final fam = _activeFamily;
      final user = _currentUser;
      if (fam != null && user != null && fam.memberRoles.containsKey(user.uid)) {
        _currentRole = FamilyRole.fromKey(fam.memberRoles[user.uid]);
      }
      _lastSyncedAt = DateTime.now();
      _errorMessage = null;
      _attachFamilyStreams();
    } catch (e) {
      _errorMessage = '$e';
    } finally {
      if (showIndicator) _isRefreshing = false;
      notifyListeners();
    }
  }

  Future<FamilyGroup?> createFamily({
    required String familyName,
    required String ownerName,
  }) async {
    _setBusy(true);
    try {
      _activeFamily = await _cloud.createFamily(
        familyName: familyName,
        ownerName: ownerName,
      );
      _attachFamilyStreams();
      return _activeFamily;
    } catch (e) {
      _errorMessage = '$e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<FamilyGroup?> joinFamilyByCode({
    required String code,
    required String memberName,
    required FamilyRole role,
  }) async {
    _setBusy(true);
    try {
      _currentRole = role;
      _activeFamily = await _cloud.joinFamilyByCode(
        code: code,
        memberName: memberName,
        role: role,
      );
      _attachFamilyStreams();
      return _activeFamily;
    } catch (e) {
      _errorMessage = '$e';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> leaveFamily() async {
    final fam = _activeFamily;
    final user = _currentUser;
    if (fam == null || user == null) return;
    if (fam.ownerId == user.uid) {
      _errorMessage = 'لا يمكن للأب (منشئ المجموعة) مغادرة المجموعة';
      notifyListeners();
      return;
    }
    _setBusy(true);
    try {
      await _cloud.leaveFamily(fam.id);
      _detachFamilyStreams();
      _activeFamily = null;
      _familyExpenses = <FamilyExpenseEntry>[];
      _familyIncomes = <FamilyIncomeEntry>[];
    } catch (e) {
      _errorMessage = '$e';
    } finally {
      _setBusy(false);
    }
  }

  Future<FamilyMemberLocal> addLocalMember({
    required String name,
    required FamilyRole role,
    double monthlyAllowance = 0.0,
  }) async {
    final created = await _memberRepo.insert(
      FamilyMemberLocal(
        name: name.trim(),
        role: role,
        monthlyAllowance: monthlyAllowance,
        isLinked: false,
        createdAt: DateTime.now(),
      ),
    );
    _localMembers = await _memberRepo.getAll();
    notifyListeners();
    return created;
  }

  Future<void> updateLocalMember(FamilyMemberLocal member) async {
    await _memberRepo.update(member);
    _localMembers = await _memberRepo.getAll();
    notifyListeners();
  }

  Future<void> deleteLocalMember(int id) async {
    await _memberRepo.delete(id);
    _localMembers = await _memberRepo.getAll();
    notifyListeners();
  }

  /// Syncs a locally saved expense to the linked Firestore family group.
  Future<void> syncExpenseToFamily({
    required ExpenseModel expense,
    required CategoryModel category,
    required String memberName,
    required FamilyRole role,
  }) async {
    final fam = _activeFamily;
    final user = _currentUser;
    if (fam == null || user == null) return;
    final remoteId = _resolveRemoteExpenseId(expense);
    if (remoteId == null) return;
    try {
      await _cloud.pushFamilyExpense(
        FamilyExpenseEntry(
          id: remoteId,
          familyId: fam.id,
          memberUid: user.uid,
          memberName: fam.memberNames[user.uid] ??
              (memberName.trim().isNotEmpty
                  ? memberName.trim()
                  : user.displayName),
          memberRole: fam.memberRoles[user.uid] ?? role.key,
          amount: expense.amount,
          categoryName: category.name,
          categoryIconKey: category.iconKey,
          categoryColorValue: category.colorValue,
          title: expense.title,
          note: expense.note,
          calculationExpression: expense.calculationExpression,
          date: expense.date,
          createdAt: expense.createdAt,
          updatedAt: expense.updatedAt,
        ),
      );
      _lastSyncedAt = DateTime.now();
      notifyListeners();
    } catch (_) {
      // Fail silently when offline; local SQLite remains source of truth.
    }
  }

  /// Deletes a locally deleted expense from the linked Firestore family group.
  Future<void> deleteExpenseFromFamily(ExpenseModel expense) async {
    final fam = _activeFamily;
    final user = _currentUser;
    if (fam == null || user == null) return;
    final remoteId = _resolveRemoteExpenseId(expense);
    if (remoteId == null) return;
    try {
      await _cloud.deleteFamilyExpense(fam.id, remoteId);
      _familyExpenses =
          _familyExpenses.where((e) => e.id != remoteId).toList();
      _lastSyncedAt = DateTime.now();
      notifyListeners();
    } catch (_) {
      // Best-effort cloud sync when offline.
    }
  }

  /// Deletes a synced family expense by Firestore document ID.
  Future<void> deleteFamilyExpenseById(String expenseId) async {
    final fam = _activeFamily;
    if (fam == null || expenseId.isEmpty) return;
    await _cloud.deleteFamilyExpense(fam.id, expenseId);
    _familyExpenses = _familyExpenses.where((e) => e.id != expenseId).toList();
    _lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  String? _resolveRemoteExpenseId(ExpenseModel expense) {
    final explicit = expense.remoteId?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (expense.id != null) return 'exp_${expense.id}';
    return null;
  }

  /// Sends an allowance, bonus, incentive, advance, or extra balance to a family member.
  Future<void> assignMemberIncome({
    required String targetMemberKey,
    required String targetMemberName,
    required IncomeType type,
    required double amount,
    String title = '',
    String? note,
    DateTime? date,
  }) async {
    final fam = _activeFamily;
    final user = _currentUser;
    if (fam == null || user == null) {
      throw StateError('لا توجد مجموعة أسرة مربوطة لإرسال الرصيد سحابياً.');
    }
    final now = DateTime.now();
    final entry = FamilyIncomeEntry(
      id: '',
      familyId: fam.id,
      targetMemberUid: targetMemberKey,
      targetMemberName: targetMemberName,
      createdByUid: user.uid,
      typeKey: type.key,
      amount: amount,
      title: title.trim(),
      note: note,
      date: date ?? now,
      createdAt: now,
      updatedAt: now,
    );
    final docId = await _cloud.pushFamilyIncome(entry);
    final stored = FamilyIncomeEntry(
      id: docId,
      familyId: entry.familyId,
      targetMemberUid: entry.targetMemberUid,
      targetMemberName: entry.targetMemberName,
      createdByUid: entry.createdByUid,
      typeKey: entry.typeKey,
      amount: entry.amount,
      title: entry.title,
      note: entry.note,
      date: entry.date,
      createdAt: entry.createdAt,
      updatedAt: entry.updatedAt,
    );
    _upsertLocalFamilyIncome(stored);
    _lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  /// Updates an existing allowance/bonus entry in Firestore.
  Future<void> updateFamilyIncome(FamilyIncomeEntry entry) async {
    final fam = _activeFamily;
    if (fam == null || entry.id.isEmpty) return;
    final updated = FamilyIncomeEntry(
      id: entry.id,
      familyId: fam.id,
      targetMemberUid: entry.targetMemberUid,
      targetMemberName: entry.targetMemberName,
      createdByUid: entry.createdByUid,
      typeKey: entry.typeKey,
      amount: entry.amount,
      title: entry.title.trim(),
      note: entry.note,
      date: entry.date,
      createdAt: entry.createdAt,
      updatedAt: DateTime.now(),
    );
    await _cloud.pushFamilyIncome(updated);
    _upsertLocalFamilyIncome(updated);
    _lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  void _upsertLocalFamilyIncome(FamilyIncomeEntry entry) {
    final next = _familyIncomes.where((i) => i.id != entry.id).toList()
      ..add(entry)
      ..sort((a, b) => b.date.compareTo(a.date));
    _familyIncomes = next;
  }

  /// Deletes an allowance/bonus entry from Firestore.
  Future<void> deleteFamilyIncomeById(String incomeId) async {
    final fam = _activeFamily;
    if (fam == null || incomeId.isEmpty) return;
    await _cloud.deleteFamilyIncome(fam.id, incomeId);
    _familyIncomes = _familyIncomes.where((i) => i.id != incomeId).toList();
    _lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  /// Returns unified summaries for Wife & Children members in [range].
  List<FamilyMemberSummary> buildMemberSummaries(DatePeriodRange range) {
    final map = <String, FamilyMemberSummary>{};
    final fam = _activeFamily;

    // 1. Add cloud-linked non-owner members (or all non-self members).
    if (fam != null) {
      for (final uid in fam.memberIds) {
        if (uid == fam.ownerId) continue;
        final name = fam.memberNames[uid] ?? 'عضو الأسرة';
        final role = FamilyRole.fromKey(fam.memberRoles[uid]);
        final memberExps = expensesForMember(uid, range);
        final memberIncs = incomesForMember(uid, range);
        final spent = memberExps.fold<double>(0.0, (s, e) => s + e.amount);
        final assigned = memberIncs.fold<double>(0.0, (s, i) => s + i.amount);
        map[uid] = FamilyMemberSummary(
          key: uid,
          name: name,
          role: role,
          isLinked: true,
          remoteUid: uid,
          totalAssigned: assigned,
          totalSpent: spent,
          expenseCount: memberExps.length,
        );
      }
    }

    // 2. Add locally tracked members not yet linked to a cloud UID.
    for (final local in _localMembers) {
      final key = local.effectiveKey;
      if (map.containsKey(key)) continue;
      final memberExps = expensesForMember(key, range);
      final memberIncs = incomesForMember(key, range);
      final spent = memberExps.fold<double>(0.0, (s, e) => s + e.amount);
      final assignedFromStream =
          memberIncs.fold<double>(0.0, (s, i) => s + i.amount);
      map[key] = FamilyMemberSummary(
        key: key,
        name: local.name,
        role: local.role,
        isLinked: false,
        localId: local.id,
        baseAllowance: local.monthlyAllowance,
        totalAssigned: assignedFromStream > 0
            ? assignedFromStream
            : local.monthlyAllowance,
        totalSpent: spent,
        expenseCount: memberExps.length,
      );
    }

    return map.values.toList();
  }

  List<FamilyExpenseEntry> expensesForMember(
    String memberKey,
    DatePeriodRange range,
  ) {
    return _familyExpenses
        .where((e) => e.memberUid == memberKey && range.contains(e.date))
        .toList();
  }

  List<FamilyIncomeEntry> incomesForMember(
    String memberKey,
    DatePeriodRange range,
  ) {
    return _familyIncomes
        .where((i) => i.targetMemberUid == memberKey && range.contains(i.date))
        .toList();
  }

  List<FamilyIncomeEntry> receivedIncomesInRange(DatePeriodRange range) {
    final user = _currentUser;
    if (user == null) return const <FamilyIncomeEntry>[];
    return incomesForMember(user.uid, range);
  }

  double totalReceivedInRange(DatePeriodRange range) {
    return receivedIncomesInRange(range)
        .fold<double>(0.0, (sum, i) => sum + i.amount);
  }

  /// Sums positive remaining allowances for all Wife/Child members in [range].
  double totalRemainingFamilyAllowances(DatePeriodRange range) {
    final summaries = buildMemberSummaries(range);
    return summaries.fold<double>(
      0.0,
      (sum, m) => sum + (m.remaining > 0 ? m.remaining : 0.0),
    );
  }

  int memberSummaryCount(DatePeriodRange range) =>
      buildMemberSummaries(range).length;

  // --- Google Cloud Backup & Restore ---

  Future<CloudBackupSnapshot?> uploadCloudBackup({
    required String label,
    required String payloadJson,
    required int categoriesCount,
    required int expensesCount,
    required int incomesCount,
    bool silent = false,
  }) async {
    if (!silent) _setBusy(true);
    try {
      final snap = await _cloud.uploadBackup(
        label: label,
        payloadJson: payloadJson,
        categoriesCount: categoriesCount,
        expensesCount: expensesCount,
        incomesCount: incomesCount,
      );
      if (!silent) {
        await loadCloudBackups();
      } else {
        _cloudBackups = await _cloud.listBackups();
        notifyListeners();
      }
      return snap;
    } catch (e) {
      if (!silent) _errorMessage = '$e';
      return null;
    } finally {
      if (!silent) _setBusy(false);
    }
  }

  /// Removes old automatic backups beyond [keepCount], leaving manual snapshots intact.
  Future<void> pruneAutoBackups({
    int keepCount = AutoBackupCoordinator.maxRetainedAutoBackups,
  }) async {
    if (_currentUser == null) return;
    try {
      final list = await _cloud.listBackups();
      final toDelete = AutoBackupCoordinator.snapshotIdsToPrune(
        list,
        keepCount: keepCount,
      );
      for (final id in toDelete) {
        await _cloud.deleteBackup(id);
      }
      _cloudBackups = toDelete.isEmpty ? list : await _cloud.listBackups();
      notifyListeners();
    } catch (_) {
      // Retention cleanup is best-effort and never blocks the user.
    }
  }

  Future<void> loadCloudBackups() async {
    if (_currentUser == null) return;
    try {
      _cloudBackups = await _cloud.listBackups();
      notifyListeners();
    } catch (e) {
      _errorMessage = '$e';
      notifyListeners();
    }
  }

  Future<void> deleteCloudBackup(String snapshotId) async {
    await _cloud.deleteBackup(snapshotId);
    await loadCloudBackups();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _attachFamilyStreams() {
    _detachFamilyStreams();
    final fam = _activeFamily;
    final user = _currentUser;
    if (fam == null || user == null) return;

    final isOwner = fam.ownerId == user.uid;
    final onlyMember = isOwner ? null : user.uid;

    _familySub = _cloud.watchFamily(fam.id).listen(
      (updatedFam) {
        if (updatedFam == null) {
          _activeFamily = null;
          _familyExpenses = <FamilyExpenseEntry>[];
          _familyIncomes = <FamilyIncomeEntry>[];
          _lastSyncedAt = DateTime.now();
          notifyListeners();
          return;
        }
        final wasMember =
            updatedFam.ownerId == user.uid ||
                updatedFam.memberIds.contains(user.uid);
        if (!wasMember) {
          _activeFamily = null;
          _familyExpenses = <FamilyExpenseEntry>[];
          _familyIncomes = <FamilyIncomeEntry>[];
          notifyListeners();
          return;
        }
        _activeFamily = updatedFam;
        if (updatedFam.memberRoles.containsKey(user.uid)) {
          _currentRole = FamilyRole.fromKey(updatedFam.memberRoles[user.uid]);
        }
        _lastSyncedAt = DateTime.now();
        notifyListeners();
      },
      onError: (Object e) {
        _errorMessage = '$e';
        notifyListeners();
      },
    );

    _expSub = _cloud
        .watchFamilyExpenses(fam.id, onlyMemberUid: onlyMember)
        .listen(
          (list) {
            _familyExpenses = list;
            _lastSyncedAt = DateTime.now();
            notifyListeners();
          },
          onError: (Object e) {
            _errorMessage = '$e';
            notifyListeners();
          },
        );

    _incSub = _cloud
        .watchFamilyIncomes(fam.id, onlyTargetMemberUid: onlyMember)
        .listen(
          (list) {
            _familyIncomes = list;
            _lastSyncedAt = DateTime.now();
            notifyListeners();
          },
          onError: (Object e) {
            _errorMessage = '$e';
            notifyListeners();
          },
        );
  }

  void _detachFamilyStreams() {
    _familySub?.cancel();
    _familySub = null;
    _expSub?.cancel();
    _expSub = null;
    _incSub?.cancel();
    _incSub = null;
  }

  void _setBusy(bool value) {
    _isBusy = value;
    if (value) _errorMessage = null;
    notifyListeners();
  }
}

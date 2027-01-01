import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:masarify/core/firebase/firestore_error_info.dart';
import 'package:masarify/data/models/family_models.dart';
import 'package:masarify/firebase_options.dart';

/// Authenticated cloud account descriptor (Google Sign-In via Firebase Auth).
class CloudUser {
  const CloudUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;
}

/// Abstraction over Firebase Auth & Firestore (named DB `masarify-db`).
abstract class CloudBackendService {
  CloudUser? get currentUser;
  Stream<CloudUser?> authStateChanges();
  Future<CloudUser> signInWithGoogle();
  Future<void> signOut();

  Future<FamilyGroup> createFamily({
    required String familyName,
    required String ownerName,
  });

  Future<FamilyGroup> joinFamilyByCode({
    required String code,
    required String memberName,
    required FamilyRole role,
  });

  Future<FamilyGroup?> loadMyFamily();
  Stream<FamilyGroup?> watchFamily(String familyId);
  Future<void> leaveFamily(String familyId);

  Future<String> pushFamilyExpense(FamilyExpenseEntry entry);
  Future<void> deleteFamilyExpense(String familyId, String expenseId);
  Stream<List<FamilyExpenseEntry>> watchFamilyExpenses(
    String familyId, {
    String? onlyMemberUid,
  });

  Future<String> pushFamilyIncome(FamilyIncomeEntry entry);
  Future<void> deleteFamilyIncome(String familyId, String incomeId);
  Stream<List<FamilyIncomeEntry>> watchFamilyIncomes(
    String familyId, {
    String? onlyTargetMemberUid,
  });

  Future<CloudBackupSnapshot> uploadBackup({
    required String label,
    required String payloadJson,
    required int categoriesCount,
    required int expensesCount,
    required int incomesCount,
  });

  Future<List<CloudBackupSnapshot>> listBackups();
  Future<void> deleteBackup(String snapshotId);
}

String _generateJoinCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rng = Random.secure();
  return List<String>.generate(
    8,
    (_) => chars[rng.nextInt(chars.length)],
  ).join();
}

/// Production Firebase Auth + Firestore Enterprise (`masarify-db`) implementation.
class FirebaseCloudBackendService implements CloudBackendService {
  FirebaseCloudBackendService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _authOverride = auth,
        _firestoreOverride = firestore;

  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _firestoreOverride;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseFirestore get _db =>
      _firestoreOverride ??
      FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: DefaultFirebaseOptions.firestoreDatabaseId,
      );

  static const int maxBackupBytes = 900000;

  CloudUser _toCloudUser(User user) {
    return CloudUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: (user.displayName ?? '').trim().isNotEmpty
          ? user.displayName!.trim()
          : (user.email ?? 'مستخدم'),
      photoUrl: user.photoURL,
    );
  }

  CloudUser _requireUser() {
    final user = currentUser;
    if (user == null) {
      throw StateError('سجّل الدخول بحساب جوجل أولاً');
    }
    return user;
  }

  @override
  CloudUser? get currentUser {
    try {
      final user = _auth.currentUser;
      return user == null ? null : _toCloudUser(user);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<CloudUser?> authStateChanges() {
    try {
      return _auth.authStateChanges().map(
            (user) => user == null ? null : _toCloudUser(user),
          );
    } catch (_) {
      return Stream<CloudUser?>.value(null);
    }
  }

  @override
  Future<CloudUser> signInWithGoogle() async {
    final provider = GoogleAuthProvider();
    final credential = await _auth.signInWithProvider(provider);
    final user = credential.user;
    if (user == null) {
      throw StateError('تعذر تسجيل الدخول بحساب جوجل');
    }
    return _toCloudUser(user);
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
  }

  @override
  Future<FamilyGroup> createFamily({
    required String familyName,
    required String ownerName,
  }) async {
    final user = _requireUser();
    final now = Timestamp.now();
    final cleanFamilyName =
        familyName.trim().isEmpty ? 'أسرتي' : familyName.trim();
    final cleanOwnerName =
        ownerName.trim().isEmpty ? user.displayName : ownerName.trim();
    final joinCode = _generateJoinCode();

    final familyRef = _db.collection('families').doc();
    final codeRef = _db.collection('family_codes').doc(joinCode);
    final userRef = _db.collection('users').doc(user.uid);

    final batch = _db.batch();
    batch.set(familyRef, <String, Object?>{
      'ownerId': user.uid,
      'ownerName': cleanOwnerName,
      'familyName': cleanFamilyName,
      'joinCode': joinCode,
      'memberIds': <String>[user.uid],
      'memberNames': <String, String>{user.uid: cleanOwnerName},
      'memberRoles': <String, String>{user.uid: FamilyRole.father.key},
      'createdAt': now,
      'updatedAt': now,
    });
    batch.set(codeRef, <String, Object?>{
      'familyId': familyRef.id,
      'ownerId': user.uid,
      'active': true,
      'createdAt': now,
    });
    batch.set(
      userRef,
      <String, Object?>{
        'uid': user.uid,
        'displayName': cleanOwnerName,
        'role': FamilyRole.father.key,
        'activeFamilyId': familyRef.id,
        'updatedAt': now,
      },
      SetOptions(merge: true),
    );

    try {
      await batch.commit();
    } catch (e) {
      handleFirestoreError(e, FirestoreOperationType.write, 'families');
      rethrow;
    }

    return FamilyGroup(
      id: familyRef.id,
      ownerId: user.uid,
      ownerName: cleanOwnerName,
      familyName: cleanFamilyName,
      joinCode: joinCode,
      memberIds: <String>[user.uid],
      memberNames: <String, String>{user.uid: cleanOwnerName},
      memberRoles: <String, String>{user.uid: FamilyRole.father.key},
      createdAt: now.toDate(),
      updatedAt: now.toDate(),
    );
  }

  @override
  Future<FamilyGroup> joinFamilyByCode({
    required String code,
    required String memberName,
    required FamilyRole role,
  }) async {
    final user = _requireUser();
    final normalizedCode = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(normalizedCode)) {
      throw StateError('أدخل كود الربط المكوّن من 8 حروف/أرقام إنجليزية');
    }
    if (role == FamilyRole.father) {
      throw StateError('الانضمام بالكود مخصص للزوجة أو الأولاد');
    }

    final codeSnap = await _db
        .collection('family_codes')
        .doc(normalizedCode)
        .get()
        .catchError((Object e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.get,
        'family_codes/$normalizedCode',
      );
      throw e;
    });

    if (!codeSnap.exists || codeSnap.data() == null) {
      throw StateError('كود الربط غير صحيح أو غير موجود');
    }
    final codeData = codeSnap.data()!;
    if (codeData['active'] != true) {
      throw StateError('كود الربط متوقف حالياً');
    }
    final familyId = codeData['familyId'] as String?;
    if (familyId == null || familyId.isEmpty) {
      throw StateError('بيانات مجموعة الأسرة غير مكتملة');
    }

    final familyRef = _db.collection('families').doc(familyId);
    final userRef = _db.collection('users').doc(user.uid);
    final now = Timestamp.now();
    final cleanName =
        memberName.trim().isEmpty ? user.displayName : memberName.trim();

    final batch = _db.batch();
    batch.update(familyRef, <String, Object?>{
      'memberIds': FieldValue.arrayUnion(<String>[user.uid]),
      'memberNames.${user.uid}': cleanName,
      'memberRoles.${user.uid}': role.key,
      'updatedAt': now,
    });
    batch.set(
      userRef,
      <String, Object?>{
        'uid': user.uid,
        'displayName': cleanName,
        'role': role.key,
        'activeFamilyId': familyId,
        'updatedAt': now,
      },
      SetOptions(merge: true),
    );

    try {
      await batch.commit();
    } catch (e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.update,
        'families/$familyId',
      );
      rethrow;
    }

    final familySnap = await familyRef.get().catchError((Object e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.get,
        'families/$familyId',
      );
      throw e;
    });
    if (!familySnap.exists || familySnap.data() == null) {
      throw StateError('مجموعة الأسرة غير موجودة');
    }

    return _familyFromDoc(familyId, familySnap.data()!);
  }

  @override
  Future<FamilyGroup?> loadMyFamily() async {
    final user = currentUser;
    if (user == null) return null;

    final userSnap = await _db
        .collection('users')
        .doc(user.uid)
        .get()
        .catchError((Object e) {
      handleFirestoreError(e, FirestoreOperationType.get, 'users/${user.uid}');
      throw e;
    });
    if (!userSnap.exists || userSnap.data() == null) return null;

    final activeFamilyId =
        (userSnap.data()!['activeFamilyId'] as String?) ?? '';
    if (activeFamilyId.isEmpty) return null;

    try {
      final famSnap =
          await _db.collection('families').doc(activeFamilyId).get();
      if (!famSnap.exists || famSnap.data() == null) return null;
      final fam = _familyFromDoc(famSnap.id, famSnap.data()!);
      if (fam.ownerId != user.uid && !fam.memberIds.contains(user.uid)) {
        return null;
      }
      return fam;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        return null;
      }
      handleFirestoreError(
        e,
        FirestoreOperationType.get,
        'families/$activeFamilyId',
      );
      rethrow;
    }
  }

  @override
  Stream<FamilyGroup?> watchFamily(String familyId) {
    return _db
        .collection('families')
        .doc(familyId)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return _familyFromDoc(snap.id, snap.data()!);
    });
  }

  @override
  Future<void> leaveFamily(String familyId) async {
    final user = _requireUser();
    final familyRef = _db.collection('families').doc(familyId);
    final userRef = _db.collection('users').doc(user.uid);
    final now = Timestamp.now();

    final userSnap = await userRef.get();
    final batch = _db.batch();
    batch.update(familyRef, <String, Object?>{
      'memberIds': FieldValue.arrayRemove(<String>[user.uid]),
      'memberNames.${user.uid}': FieldValue.delete(),
      'memberRoles.${user.uid}': FieldValue.delete(),
      'updatedAt': now,
    });
    if (userSnap.exists) {
      batch.update(userRef, <String, Object?>{
        'activeFamilyId': '',
        'updatedAt': now,
      });
    }
    await batch.commit();
  }

  @override
  Future<String> pushFamilyExpense(FamilyExpenseEntry entry) async {
    final col =
        _db.collection('families').doc(entry.familyId).collection('expenses');
    final docRef = entry.id.isNotEmpty ? col.doc(entry.id) : col.doc();
    await docRef.set(<String, Object?>{
      'familyId': entry.familyId,
      'memberUid': entry.memberUid,
      'memberName': entry.memberName,
      'memberRole': entry.memberRole,
      'amount': entry.amount,
      'categoryName': entry.categoryName,
      'categoryIconKey': entry.categoryIconKey,
      'categoryColorValue': entry.categoryColorValue,
      'title': entry.title,
      'note': entry.note ?? '',
      'calculationExpression': entry.calculationExpression ?? '',
      'date': Timestamp.fromDate(entry.date),
      'createdAt': Timestamp.fromDate(entry.createdAt),
      'updatedAt': Timestamp.fromDate(entry.updatedAt),
    }).catchError((Object e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.write,
        'families/${entry.familyId}/expenses/${docRef.id}',
      );
      throw e;
    });
    return docRef.id;
  }

  @override
  Future<void> deleteFamilyExpense(String familyId, String expenseId) async {
    await _db
        .collection('families')
        .doc(familyId)
        .collection('expenses')
        .doc(expenseId)
        .delete();
  }

  @override
  Stream<List<FamilyExpenseEntry>> watchFamilyExpenses(
    String familyId, {
    String? onlyMemberUid,
  }) {
    Query<Map<String, dynamic>> query =
        _db.collection('families').doc(familyId).collection('expenses');
    if (onlyMemberUid != null && onlyMemberUid.isNotEmpty) {
      query = query.where('memberUid', isEqualTo: onlyMemberUid);
    }
    return query.snapshots().map((snap) {
      final list = snap.docs
          .map((doc) => _expenseFromDoc(doc.id, doc.data()))
          .toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  @override
  Future<String> pushFamilyIncome(FamilyIncomeEntry entry) async {
    final col =
        _db.collection('families').doc(entry.familyId).collection('incomes');
    final docRef = entry.id.isNotEmpty ? col.doc(entry.id) : col.doc();
    await docRef.set(<String, Object?>{
      'familyId': entry.familyId,
      'targetMemberUid': entry.targetMemberUid,
      'targetMemberName': entry.targetMemberName,
      'createdByUid': entry.createdByUid,
      'typeKey': entry.typeKey,
      'amount': entry.amount,
      'title': entry.title,
      'note': entry.note ?? '',
      'date': Timestamp.fromDate(entry.date),
      'createdAt': Timestamp.fromDate(entry.createdAt),
      'updatedAt': Timestamp.fromDate(entry.updatedAt),
    }).catchError((Object e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.write,
        'families/${entry.familyId}/incomes/${docRef.id}',
      );
      throw e;
    });
    return docRef.id;
  }

  @override
  Future<void> deleteFamilyIncome(String familyId, String incomeId) async {
    await _db
        .collection('families')
        .doc(familyId)
        .collection('incomes')
        .doc(incomeId)
        .delete();
  }

  @override
  Stream<List<FamilyIncomeEntry>> watchFamilyIncomes(
    String familyId, {
    String? onlyTargetMemberUid,
  }) {
    Query<Map<String, dynamic>> query =
        _db.collection('families').doc(familyId).collection('incomes');
    if (onlyTargetMemberUid != null && onlyTargetMemberUid.isNotEmpty) {
      query = query.where('targetMemberUid', isEqualTo: onlyTargetMemberUid);
    }
    return query.snapshots().map((snap) {
      final list =
          snap.docs.map((doc) => _incomeFromDoc(doc.id, doc.data())).toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  @override
  Future<CloudBackupSnapshot> uploadBackup({
    required String label,
    required String payloadJson,
    required int categoriesCount,
    required int expensesCount,
    required int incomesCount,
  }) async {
    final user = _requireUser();
    final byteLen = utf8.encode(payloadJson).length;
    if (byteLen > maxBackupBytes) {
      throw StateError('حجم النسخة الاحتياطية يتجاوز الحد المسموح (900 KB)');
    }
    final now = Timestamp.now();
    final docRef = _db
        .collection('user_backups')
        .doc(user.uid)
        .collection('snapshots')
        .doc();

    await docRef.set(<String, Object?>{
      'uid': user.uid,
      'label': label.trim().isEmpty ? 'نسخة احتياطية' : label.trim(),
      'version': 5,
      'categoriesCount': categoriesCount,
      'expensesCount': expensesCount,
      'incomesCount': incomesCount,
      'payloadJson': payloadJson,
      'createdAt': now,
    }).catchError((Object e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.create,
        'user_backups/${user.uid}/snapshots/${docRef.id}',
      );
      throw e;
    });

    return CloudBackupSnapshot(
      id: docRef.id,
      uid: user.uid,
      label: label.trim().isEmpty ? 'نسخة احتياطية' : label.trim(),
      version: 5,
      categoriesCount: categoriesCount,
      expensesCount: expensesCount,
      incomesCount: incomesCount,
      payloadJson: payloadJson,
      createdAt: now.toDate(),
    );
  }

  @override
  Future<List<CloudBackupSnapshot>> listBackups() async {
    final user = _requireUser();
    final snap = await _db
        .collection('user_backups')
        .doc(user.uid)
        .collection('snapshots')
        .orderBy('createdAt', descending: true)
        .limit(25)
        .get()
        .catchError((Object e) {
      handleFirestoreError(
        e,
        FirestoreOperationType.list,
        'user_backups/${user.uid}/snapshots',
      );
      throw e;
    });

    return snap.docs.map((doc) {
      final d = doc.data();
      final ts = d['createdAt'];
      return CloudBackupSnapshot(
        id: doc.id,
        uid: (d['uid'] as String?) ?? user.uid,
        label: (d['label'] as String?) ?? 'نسخة احتياطية',
        version: (d['version'] as num?)?.toInt() ?? 2,
        categoriesCount: (d['categoriesCount'] as num?)?.toInt() ?? 0,
        expensesCount: (d['expensesCount'] as num?)?.toInt() ?? 0,
        incomesCount: (d['incomesCount'] as num?)?.toInt() ?? 0,
        payloadJson: (d['payloadJson'] as String?) ?? '{}',
        createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
      );
    }).toList();
  }

  @override
  Future<void> deleteBackup(String snapshotId) async {
    final user = _requireUser();
    await _db
        .collection('user_backups')
        .doc(user.uid)
        .collection('snapshots')
        .doc(snapshotId)
        .delete();
  }

  FamilyGroup _familyFromDoc(String id, Map<String, dynamic> d) {
    final created = d['createdAt'];
    final updated = d['updatedAt'];
    return FamilyGroup(
      id: id,
      ownerId: (d['ownerId'] as String?) ?? '',
      ownerName: (d['ownerName'] as String?) ?? '',
      familyName: (d['familyName'] as String?) ?? 'أسرتي',
      joinCode: (d['joinCode'] as String?) ?? '',
      memberIds: List<String>.from(d['memberIds'] as List<dynamic>? ?? const []),
      memberNames: Map<String, String>.from(
        (d['memberNames'] as Map<dynamic, dynamic>? ?? const {})
            .map((k, v) => MapEntry(k.toString(), v.toString())),
      ),
      memberRoles: Map<String, String>.from(
        (d['memberRoles'] as Map<dynamic, dynamic>? ?? const {})
            .map((k, v) => MapEntry(k.toString(), v.toString())),
      ),
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      updatedAt: updated is Timestamp ? updated.toDate() : DateTime.now(),
    );
  }

  FamilyExpenseEntry _expenseFromDoc(String id, Map<String, dynamic> d) {
    final date = d['date'];
    final created = d['createdAt'];
    final updated = d['updatedAt'];
    final note = (d['note'] as String?) ?? '';
    final expr = (d['calculationExpression'] as String?) ?? '';
    return FamilyExpenseEntry(
      id: id,
      familyId: (d['familyId'] as String?) ?? '',
      memberUid: (d['memberUid'] as String?) ?? '',
      memberName: (d['memberName'] as String?) ?? '',
      memberRole: (d['memberRole'] as String?) ?? 'child',
      amount: (d['amount'] as num?)?.toDouble() ?? 0.0,
      categoryName: (d['categoryName'] as String?) ?? 'أخرى',
      categoryIconKey: (d['categoryIconKey'] as String?) ?? 'other',
      categoryColorValue:
          (d['categoryColorValue'] as num?)?.toInt() ?? 0xFF64748B,
      title: (d['title'] as String?) ?? '',
      note: note.isEmpty ? null : note,
      calculationExpression: expr.isEmpty ? null : expr,
      date: date is Timestamp ? date.toDate() : DateTime.now(),
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      updatedAt: updated is Timestamp ? updated.toDate() : DateTime.now(),
    );
  }

  FamilyIncomeEntry _incomeFromDoc(String id, Map<String, dynamic> d) {
    final date = d['date'];
    final created = d['createdAt'];
    final updated = d['updatedAt'];
    final note = (d['note'] as String?) ?? '';
    return FamilyIncomeEntry(
      id: id,
      familyId: (d['familyId'] as String?) ?? '',
      targetMemberUid: (d['targetMemberUid'] as String?) ?? '',
      targetMemberName: (d['targetMemberName'] as String?) ?? '',
      createdByUid: (d['createdByUid'] as String?) ?? '',
      typeKey: (d['typeKey'] as String?) ?? 'allowance',
      amount: (d['amount'] as num?)?.toDouble() ?? 0.0,
      title: (d['title'] as String?) ?? '',
      note: note.isEmpty ? null : note,
      date: date is Timestamp ? date.toDate() : DateTime.now(),
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      updatedAt: updated is Timestamp ? updated.toDate() : DateTime.now(),
    );
  }
}

/// Deterministic in-memory [CloudBackendService] for unit & widget tests.
class InMemoryCloudBackendService implements CloudBackendService {
  InMemoryCloudBackendService({
    CloudUser? initialUser,
  }) : _currentUser = initialUser;

  final _authController = StreamController<CloudUser?>.broadcast();
  final _familyController = StreamController<FamilyGroup?>.broadcast();
  final _expensesController =
      StreamController<List<FamilyExpenseEntry>>.broadcast();
  final _incomesController =
      StreamController<List<FamilyIncomeEntry>>.broadcast();

  CloudUser? _currentUser;
  final Map<String, FamilyGroup> _families = <String, FamilyGroup>{};
  final Map<String, String> _codes = <String, String>{};
  final List<FamilyExpenseEntry> _expenses = <FamilyExpenseEntry>[];
  final List<FamilyIncomeEntry> _incomes = <FamilyIncomeEntry>[];
  final List<CloudBackupSnapshot> _backups = <CloudBackupSnapshot>[];
  int _seq = 1;

  void setActiveUser(CloudUser? user) {
    _currentUser = user;
    _authController.add(user);
  }

  @override
  CloudUser? get currentUser => _currentUser;

  @override
  Stream<CloudUser?> authStateChanges() => _authController.stream;

  @override
  Future<CloudUser> signInWithGoogle() async {
    final user = _currentUser ??
        const CloudUser(
          uid: 'father-uid',
          email: 'father@example.com',
          displayName: 'أحمد (الأب)',
        );
    setActiveUser(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    setActiveUser(null);
  }

  @override
  Future<FamilyGroup> createFamily({
    required String familyName,
    required String ownerName,
  }) async {
    final user = _currentUser!;
    final id = 'fam_${_seq++}';
    final code = _generateJoinCode();
    final now = DateTime.now();
    final group = FamilyGroup(
      id: id,
      ownerId: user.uid,
      ownerName: ownerName.trim().isEmpty ? user.displayName : ownerName.trim(),
      familyName: familyName.trim().isEmpty ? 'أسرتي' : familyName.trim(),
      joinCode: code,
      memberIds: <String>[user.uid],
      memberNames: <String, String>{
        user.uid:
            ownerName.trim().isEmpty ? user.displayName : ownerName.trim(),
      },
      memberRoles: <String, String>{user.uid: FamilyRole.father.key},
      createdAt: now,
      updatedAt: now,
    );
    _families[id] = group;
    _codes[code] = id;
    _familyController.add(group);
    return group;
  }

  @override
  Future<FamilyGroup> joinFamilyByCode({
    required String code,
    required String memberName,
    required FamilyRole role,
  }) async {
    final user = _currentUser!;
    final familyId = _codes[code.trim().toUpperCase()];
    if (familyId == null || !_families.containsKey(familyId)) {
      throw StateError('كود الربط غير صحيح');
    }
    final existing = _families[familyId]!;
    final nextMembers = List<String>.from(existing.memberIds);
    if (!nextMembers.contains(user.uid)) nextMembers.add(user.uid);
    final nextNames = Map<String, String>.from(existing.memberNames)
      ..[user.uid] = memberName.trim().isEmpty ? user.displayName : memberName.trim();
    final nextRoles = Map<String, String>.from(existing.memberRoles)
      ..[user.uid] = role.key;
    final updated = existing.copyWith(
      memberIds: nextMembers,
      memberNames: nextNames,
      memberRoles: nextRoles,
      updatedAt: DateTime.now(),
    );
    _families[familyId] = updated;
    _familyController.add(updated);
    return updated;
  }

  @override
  Future<FamilyGroup?> loadMyFamily() async {
    final user = _currentUser;
    if (user == null) return null;
    for (final fam in _families.values) {
      if (fam.memberIds.contains(user.uid)) return fam;
    }
    return null;
  }

  @override
  Stream<FamilyGroup?> watchFamily(String familyId) async* {
    yield _families[familyId];
    yield* _familyController.stream
        .where((fam) => fam == null || fam.id == familyId);
  }

  @override
  Future<void> leaveFamily(String familyId) async {
    final user = _currentUser;
    final fam = _families[familyId];
    if (user == null || fam == null) return;
    final updated = fam.copyWith(
      memberIds: List<String>.from(fam.memberIds)..remove(user.uid),
      memberNames: Map<String, String>.from(fam.memberNames)..remove(user.uid),
      memberRoles: Map<String, String>.from(fam.memberRoles)..remove(user.uid),
    );
    _families[familyId] = updated;
    _familyController.add(updated);
  }

  @override
  Future<String> pushFamilyExpense(FamilyExpenseEntry entry) async {
    final id = entry.id.isNotEmpty ? entry.id : 'fexp_${_seq++}';
    final stored = FamilyExpenseEntry(
      id: id,
      familyId: entry.familyId,
      memberUid: entry.memberUid,
      memberName: entry.memberName,
      memberRole: entry.memberRole,
      amount: entry.amount,
      categoryName: entry.categoryName,
      categoryIconKey: entry.categoryIconKey,
      categoryColorValue: entry.categoryColorValue,
      title: entry.title,
      note: entry.note,
      calculationExpression: entry.calculationExpression,
      date: entry.date,
      createdAt: entry.createdAt,
      updatedAt: entry.updatedAt,
    );
    _expenses.removeWhere((e) => e.id == id);
    _expenses.insert(0, stored);
    _expensesController.add(List<FamilyExpenseEntry>.from(_expenses));
    return id;
  }

  @override
  Future<void> deleteFamilyExpense(String familyId, String expenseId) async {
    _expenses.removeWhere((e) => e.familyId == familyId && e.id == expenseId);
    _expensesController.add(List<FamilyExpenseEntry>.from(_expenses));
  }

  @override
  Stream<List<FamilyExpenseEntry>> watchFamilyExpenses(
    String familyId, {
    String? onlyMemberUid,
  }) async* {
    List<FamilyExpenseEntry> filter(List<FamilyExpenseEntry> all) => all
        .where(
          (e) =>
              e.familyId == familyId &&
              (onlyMemberUid == null || e.memberUid == onlyMemberUid),
        )
        .toList();
    yield filter(_expenses);
    yield* _expensesController.stream.map(filter);
  }

  @override
  Future<String> pushFamilyIncome(FamilyIncomeEntry entry) async {
    final id = entry.id.isNotEmpty ? entry.id : 'finc_${_seq++}';
    final stored = FamilyIncomeEntry(
      id: id,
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
    _incomes.removeWhere((i) => i.id == id);
    _incomes.insert(0, stored);
    _incomesController.add(List<FamilyIncomeEntry>.from(_incomes));
    return id;
  }

  @override
  Future<void> deleteFamilyIncome(String familyId, String incomeId) async {
    _incomes.removeWhere((i) => i.familyId == familyId && i.id == incomeId);
    _incomesController.add(List<FamilyIncomeEntry>.from(_incomes));
  }

  @override
  Stream<List<FamilyIncomeEntry>> watchFamilyIncomes(
    String familyId, {
    String? onlyTargetMemberUid,
  }) async* {
    List<FamilyIncomeEntry> filter(List<FamilyIncomeEntry> all) => all
        .where(
          (i) =>
              i.familyId == familyId &&
              (onlyTargetMemberUid == null ||
                  i.targetMemberUid == onlyTargetMemberUid),
        )
        .toList();
    yield filter(_incomes);
    yield* _incomesController.stream.map(filter);
  }

  @override
  Future<CloudBackupSnapshot> uploadBackup({
    required String label,
    required String payloadJson,
    required int categoriesCount,
    required int expensesCount,
    required int incomesCount,
  }) async {
    final user = _currentUser!;
    final snap = CloudBackupSnapshot(
      id: 'bkp_${_seq++}',
      uid: user.uid,
      label: label,
      version: 5,
      categoriesCount: categoriesCount,
      expensesCount: expensesCount,
      incomesCount: incomesCount,
      payloadJson: payloadJson,
      createdAt: DateTime.now(),
    );
    _backups.insert(0, snap);
    return snap;
  }

  @override
  Future<List<CloudBackupSnapshot>> listBackups() async {
    final user = _currentUser;
    if (user == null) return const <CloudBackupSnapshot>[];
    return _backups.where((b) => b.uid == user.uid).toList();
  }

  @override
  Future<void> deleteBackup(String snapshotId) async {
    _backups.removeWhere((b) => b.id == snapshotId);
  }
}

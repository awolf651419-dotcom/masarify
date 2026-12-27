import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Operation types surfaced in structured Firestore permission error logs.
enum FirestoreOperationType {
  create,
  update,
  delete,
  list,
  get,
  write,
}

/// Structured Firestore error diagnostic payload per firebase-integration §3.
class FirestoreErrorInfo {
  const FirestoreErrorInfo({
    required this.error,
    required this.operationType,
    required this.path,
    required this.authInfo,
  });

  final String error;
  final FirestoreOperationType operationType;
  final String? path;
  final Map<String, Object?> authInfo;

  Map<String, Object?> toJson() => <String, Object?>{
        'error': error,
        'operationType': operationType.name,
        'path': path,
        'authInfo': authInfo,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// Formats and logs structured JSON diagnostic info for Firestore failures.
String handleFirestoreError(
  Object error,
  FirestoreOperationType operationType,
  String? path,
) {
  final user = FirebaseAuth.instance.currentUser;
  final info = FirestoreErrorInfo(
    error: error.toString(),
    operationType: operationType,
    path: path,
    authInfo: <String, Object?>{
      'userId': user?.uid,
      'email': user?.email,
      'emailVerified': user?.emailVerified,
      'isAnonymous': user?.isAnonymous,
      'providerInfo': user?.providerData
              .map(
                (p) => <String, Object?>{
                  'providerId': p.providerId,
                  'displayName': p.displayName,
                  'email': p.email,
                },
              )
              .toList() ??
          const <Object?>[],
    },
  );
  final jsonPayload = info.toJsonString();
  debugPrint('Firestore Error: $jsonPayload');
  return jsonPayload;
}

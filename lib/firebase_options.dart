import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Generated Firebase configuration for `cedar-arcanum-l9nlt`.
///
/// Always pass [firestoreDatabaseId] to `FirebaseFirestore.instanceFor` so
/// reads/writes hit the provisioned named Firestore Enterprise database.
class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static const String firestoreDatabaseId = 'masarify-db';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCPf-QqerenuUZEtQhyNry2RIEiDbKy3pk',
    appId: '1:825247939116:web:6810fd9e9e7fa9a4602f89',
    messagingSenderId: '825247939116',
    projectId: 'cedar-arcanum-l9nlt',
    authDomain: 'cedar-arcanum-l9nlt.firebaseapp.com',
    storageBucket: 'cedar-arcanum-l9nlt.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAHWnoYJVZBKxIoh_D1PaVC3-uLMSgKZ6U',
    appId: '1:825247939116:android:2f6c2195df511502602f89',
    messagingSenderId: '825247939116',
    projectId: 'cedar-arcanum-l9nlt',
    authDomain: 'cedar-arcanum-l9nlt.firebaseapp.com',
    storageBucket: 'cedar-arcanum-l9nlt.firebasestorage.app',
  );
}

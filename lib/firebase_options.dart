// Configuration Firebase du projet « hfolow » (application Android com.hfolow.app).
// Ces valeurs ne sont pas secrètes : elles identifient le projet. La sécurité des
// données repose sur les règles Firestore (firestore.rules).

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'La version web n\'est pas encore configurée : ajoutez une application Web dans Firebase.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError('HFolow est configuré pour Android seulement.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyB7dL39-dsntL4LaphBLKr7CSZXb4olv-s',
    appId: '1:496701618751:android:861e610ce2365fee4f968a',
    messagingSenderId: '496701618751',
    projectId: 'hfolow',
  );
}

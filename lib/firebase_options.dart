// Firebase configuration for the existing "monotask-e0e25" project.
//
// The web values below are the same ones the React Native app uses, so the
// web build works as-is. For Android and iOS, register native apps once by
// running (from this folder):
//
//   dart pub global activate flutterfire_cli
//   flutterfire configure --project=monotask-e0e25
//
// That command overwrites this file with native options too.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return ios;
      default:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyA6-1-KDg2OmN36uX8Tl2TXDxwK2LepASk',
    appId: '1:309449070629:web:824f4f3b09734f627007cc',
    messagingSenderId: '309449070629',
    projectId: 'monotask-e0e25',
    authDomain: 'monotask-e0e25.firebaseapp.com',
    storageBucket: 'monotask-e0e25.firebasestorage.app',
    measurementId: 'G-V6ECFBY3K7',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBFT9Qhc4PdcJXx3j-sbyZ7XU3GoIEc8qY',
    appId: '1:309449070629:ios:3fad6812df5f5ea77007cc',
    messagingSenderId: '309449070629',
    projectId: 'monotask-e0e25',
    storageBucket: 'monotask-e0e25.firebasestorage.app',
    iosBundleId: 'com.youcantguardme.monotask',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBWG7OGEJ5PCAPNZgHE38NRiK5gbzSCqeQ',
    appId: '1:309449070629:android:64b66187f4225d6c7007cc',
    messagingSenderId: '309449070629',
    projectId: 'monotask-e0e25',
    storageBucket: 'monotask-e0e25.firebasestorage.app',
  );
}

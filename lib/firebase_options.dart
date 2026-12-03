// Публичная клиентская конфигурация Firebase для Android и iOS.
//
// Эти значения не являются секретами: они всё равно попадают в каждый
// собранный APK/IPA. Секретным является только сервисный аккаунт Firebase,
// который хранится на сервере и в репозиторий не попадает.
//
// Файл можно переопределить при сборке через --dart-define-from-file:
// значения из FIREBASE_* имеют приоритет над указанными ниже.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Конфигурация Firebase по умолчанию для текущей платформы.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Для веб-версии Firebase не настроен.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions не поддерживает эту платформу.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBGmMGCfdmpiQZzKe9JN92Kj5CcE9FbRcw',
    appId: '1:556910162193:android:25bb6f21f2d56882ee1cb0',
    messagingSenderId: '556910162193',
    projectId: 'messenger-a43ec',
    storageBucket: 'messenger-a43ec.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBT4upFt8nn5l8O7N69pE5Z54TgMHCkLXI',
    appId: '1:556910162193:ios:888639ec87f65e43ee1cb0',
    messagingSenderId: '556910162193',
    projectId: 'messenger-a43ec',
    storageBucket: 'messenger-a43ec.firebasestorage.app',
    iosBundleId: 'com.andrey.messenger',
  );
}

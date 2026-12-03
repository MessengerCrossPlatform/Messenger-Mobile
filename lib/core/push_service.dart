import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../firebase_options.dart';
import '../screens/chats/chat_screen.dart';
import 'api_client.dart';
import 'app_keys.dart';
import 'session.dart';

/// Push-уведомления через Firebase Cloud Messaging.
///
/// По умолчанию используется публичная конфигурация из
/// `lib/firebase_options.dart`, поэтому push работают в обычной релизной
/// сборке. При необходимости проект можно переопределить параметрами
/// `--dart-define` (FIREBASE_*).
class PushService extends ChangeNotifier {
  static const String _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String _androidAppId =
      String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const String _iosAppId =
      String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const String _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String _androidApiKey =
      String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static const String _iosApiKey =
      String.fromEnvironment('FIREBASE_IOS_API_KEY');
  static const String _projectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const String _senderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const String _storageBucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const String _iosBundleId = String.fromEnvironment(
    'FIREBASE_IOS_BUNDLE_ID',
    defaultValue: 'com.andrey.messenger',
  );

  final Session session;
  final ApiClient api;

  bool _initialized = false;
  bool _initializing = false;
  bool _permissionGranted = false;
  String? _token;
  String? _error;
  int? _pendingChatId;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  StreamSubscription<String>? _tokenSub;
  bool _wasLoggedIn = false;
  bool _notificationsWereEnabled = true;

  PushService({required this.session, required this.api}) {
    _wasLoggedIn = session.isLoggedIn;
    _notificationsWereEnabled = session.notificationsEnabled;
    session.addListener(_onSessionChanged);
  }

  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// В Firebase у Android и iOS разные приложения и, как правило, разные
  /// API-ключи. Общие FIREBASE_APP_ID/FIREBASE_API_KEY оставлены для
  /// совместимости со старыми сборками.
  static String get _platformAppId {
    if (_isIOS) return _iosAppId.isNotEmpty ? _iosAppId : _appId;
    return _androidAppId.isNotEmpty ? _androidAppId : _appId;
  }

  static String get _platformApiKey {
    if (_isIOS) return _iosApiKey.isNotEmpty ? _iosApiKey : _apiKey;
    return _androidApiKey.isNotEmpty ? _androidApiKey : _apiKey;
  }

  /// Параметры сборки имеют приоритет над встроенной конфигурацией: так
  /// можно собрать приложение с другим Firebase-проектом, не меняя код.
  static FirebaseOptions? get _options {
    if (_platformAppId.isNotEmpty &&
        _platformApiKey.isNotEmpty &&
        _projectId.isNotEmpty &&
        _senderId.isNotEmpty) {
      return FirebaseOptions(
        apiKey: _platformApiKey,
        appId: _platformAppId,
        messagingSenderId: _senderId,
        projectId: _projectId,
        storageBucket: _storageBucket.isEmpty ? null : _storageBucket,
        iosBundleId: _iosBundleId,
      );
    }
    try {
      return DefaultFirebaseOptions.currentPlatform;
    } on UnsupportedError {
      return null;
    }
  }

  static bool get configured =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      _options != null;

  bool get initialized => _initialized;
  bool get permissionGranted => _permissionGranted;
  String? get token => _token;
  String? get error => _error;

  String get statusText {
    if (kIsWeb) return 'Недоступно в веб-версии';
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return 'Только для Android и iOS';
    }
    if (!configured) return 'Не настроены (нужен Firebase)';
    if (_error != null) return 'Ошибка: $_error';
    if (!_permissionGranted) return 'Разрешение не выдано';
    if (_token != null) return 'Включены';
    return 'Подключаются…';
  }

  Future<void> initialize() async {
    if (_initialized || _initializing) return;
    if (!configured) return;
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    final options = _options;
    if (options == null) return;

    _initializing = true;
    try {
      await Firebase.initializeApp(options: options);

      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      _permissionGranted = settings.authorizationStatus ==
              AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      _foregroundSub = FirebaseMessaging.onMessage.listen(_onForeground);
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(_openFromMessage);
      _tokenSub = messaging.onTokenRefresh.listen((value) {
        _token = value;
        notifyListeners();
        _registerToken(value);
      });

      _token = await messaging.getToken();
      if (_token != null) _registerToken(_token!);

      final initial = await messaging.getInitialMessage();
      if (initial != null) _openFromMessage(initial, defer: true);

      _initialized = true;
      _error = null;
    } catch (error) {
      _error = '$error';
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  void _onSessionChanged() {
    final loggedIn = session.isLoggedIn;
    final enabled = session.notificationsEnabled;

    // Сессия уведомляет о любом изменении: тема, масштаб, обои. Регистрировать
    // токен заново нужно только при входе или переключении уведомлений.
    if (loggedIn == _wasLoggedIn && enabled == _notificationsWereEnabled) {
      return;
    }
    _wasLoggedIn = loggedIn;
    _notificationsWereEnabled = enabled;

    if (loggedIn && enabled) {
      if (!_initialized) {
        unawaited(initialize());
      } else if (_token != null) {
        unawaited(_registerToken(_token!));
      }
    }
  }

  Future<void> syncRegistration() async {
    if (!configured) return;
    if (!session.notificationsEnabled) {
      await unregisterCurrent();
      return;
    }
    if (!session.isLoggedIn) return;
    if (!_initialized) {
      await initialize();
    }
    if (_token != null) {
      await _registerToken(_token!);
    }
  }

  Future<void> _registerToken(String value) async {
    if (!session.isLoggedIn || !session.notificationsEnabled) return;
    try {
      await api.registerPushDevice(
        value,
        platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      );
    } catch (_) {
      // Старый сервер может не знать про push-эндпоинты — это не критично.
    }
  }

  Future<void> unregisterCurrent() async {
    final value = _token;
    if (value == null) return;
    try {
      await api.unregisterPushDevice(value);
    } catch (_) {
      // Токен всё равно будет перезаписан при следующем входе.
    }
  }

  void _onForeground(RemoteMessage message) {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Новое сообщение';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        '';
    final chatId = int.tryParse('${message.data['chat_id'] ?? ''}');

    final messenger = AppKeys.messengerKey.currentState;
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(
          body.isEmpty ? title : '$title\n$body',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        action: chatId == null
            ? null
            : SnackBarAction(
                label: 'Открыть',
                onPressed: () => _openChat(chatId),
              ),
      ),
    );
  }

  void _openFromMessage(RemoteMessage message, {bool defer = false}) {
    final chatId = int.tryParse('${message.data['chat_id'] ?? ''}');
    if (chatId == null || chatId <= 0) return;
    if (defer) {
      _pendingChatId = chatId;
      return;
    }
    _openChat(chatId);
  }

  void _openChat(int chatId) {
    if (!session.isLoggedIn) {
      _pendingChatId = chatId;
      return;
    }
    final navigator = AppKeys.navigatorKey.currentState;
    if (navigator == null) {
      _pendingChatId = chatId;
      return;
    }
    _pendingChatId = null;
    navigator.push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(chatId: chatId),
      ),
    );
  }

  /// Вызывается после построения домашнего экрана: уведомление могли нажать
  /// до того, как навигатор успел появиться.
  void flushPending() {
    final chatId = _pendingChatId;
    if (chatId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openChat(chatId));
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    _foregroundSub?.cancel();
    _openedSub?.cancel();
    _tokenSub?.cancel();
    super.dispose();
  }
}

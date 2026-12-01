import 'package:flutter/material.dart';

/// Глобальные ключи нужны пуш-уведомлениям: по нажатию на уведомление
/// приложение должно открыть чат даже из фона или после запуска.
class AppKeys {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();
}

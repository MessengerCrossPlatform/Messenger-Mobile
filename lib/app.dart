import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/app_keys.dart';
import 'core/designs.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'widgets/global_mini_player.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/banned_screen.dart';
import 'screens/home/home_shell.dart';

class MessengerApp extends StatelessWidget {
  const MessengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final theme = AppTheme.themeFor(session);
    final style = AppTheme.resolve(session);

    return MaterialApp(
      title: 'Messenger',
      debugShowCheckedModeBanner: false,
      navigatorKey: AppKeys.navigatorKey,
      scaffoldMessengerKey: AppKeys.messengerKey,
      theme: theme,
      darkTheme: theme,
      themeMode:
          style.isDark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('ru'),
      supportedLocales: const [
        Locale('ru'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final systemScale = media.textScaler.scale(1);
        final scaled = media.copyWith(
          textScaler: TextScaler.linear(
            (systemScale * session.uiScale).clamp(0.75, 2.0),
          ),
        );
        return MediaQuery(
          data: scaled,
          child: Column(
            children: [
              const GlobalMiniPlayer(),
              Expanded(
                child: _DesignBackdrop(
                  style: style,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
      },
      // Ключ по активному аккаунту: при мгновенном переключении всё дерево
      // вкладок пересоздаётся и не показывает данные прежнего пользователя.
      home: session.isLoggedIn
          ? (session.isBanned
              ? const BannedScreen()
              : HomeShell(
                  key: ValueKey<String>(
                    session.activeAccountId ?? '${session.userId}',
                  ),
                ))
          : const AuthScreen(),
    );
  }
}

/// Фон для «стеклянных» дизайнов: градиент рисуется за всеми экранами,
/// а сами экраны используют прозрачный scaffold.
class _DesignBackdrop extends StatelessWidget {
  final DesignStyle style;
  final Widget child;

  const _DesignBackdrop({required this.style, required this.child});

  @override
  Widget build(BuildContext context) {
    final gradient = style.backdropGradient;
    if (gradient == null || gradient.isEmpty) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
      ),
      child: child,
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/push_service.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/update_service.dart';
import '../../widgets/empty_state.dart';
import '../chats/chats_screen.dart';
import '../statistics/statistics_screen.dart';
import '../settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final GlobalKey<StatisticsScreenState> _statisticsKey =
      GlobalKey<StatisticsScreenState>();
  final GlobalKey<SettingsScreenState> _settingsKey =
      GlobalKey<SettingsScreenState>();

  /// Логический раздел, а не позиция в панели: порядок кнопок может
  /// меняться в «Кастомизации», а открытый раздел должен остаться прежним.
  String _selectedTab = Session.navChats;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().refreshAll();
      _registerDevice();
      context.read<UpdateService>().check();
      // Разрешение на уведомления спрашиваем после первого кадра, когда
      // Activity уже точно готова показать системный диалог.
      context.read<PushService>().syncRegistration();
      context.read<PushService>().flushPending();
    });
  }

  Future<void> _registerDevice() async {
    final session = context.read<Session>();
    if (!session.isLoggedIn || session.deviceId.isEmpty) return;
    try {
      await context.read<ApiClient>().registerStatsDevice(session.deviceId);
    } catch (_) {
      // Statistics must not interfere with normal app startup.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final appState = context.read<AppState>();
    appState.realtime.ensureConnected();
    appState.refreshAll();
    context.read<UpdateService>().check();
    context.read<PushService>().syncRegistration();
    _registerDevice();
    if (_selectedTab == Session.navContacts) {
      _statisticsKey.currentState?.refresh();
    }
    if (_selectedTab == Session.navSettings) {
      _settingsKey.currentState?.refresh();
    }
  }

  void _selectTab(int index) {
    final order = context.read<Session>().navOrder;
    if (index < 0 || index >= order.length) return;
    final tab = order[index];
    if (_selectedTab == tab) return;
    setState(() => _selectedTab = tab);
    if (tab == Session.navContacts) _statisticsKey.currentState?.refresh();
    if (tab == Session.navSettings) _settingsKey.currentState?.refresh();
  }

  Widget _buildTab(String tab) {
    if (tab == Session.navContacts) {
      return StatisticsScreen(key: _statisticsKey);
    }
    if (tab == Session.navSettings) {
      return SettingsScreen(key: _settingsKey);
    }
    return const ChatsScreen(key: ValueKey<String>('home-tab-chats'));
  }

  NavigationDestination _buildDestination(
    String tab,
    int unread,
    String badgeText,
  ) {
    if (tab == Session.navContacts) {
      return const NavigationDestination(
        icon: Icon(Icons.query_stats_outlined),
        selectedIcon: Icon(Icons.query_stats_rounded),
        label: 'Статистика',
      );
    }
    if (tab == Session.navSettings) {
      return const NavigationDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings_rounded),
        label: 'Настройки',
      );
    }
    return NavigationDestination(
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(badgeText),
        child: const Icon(Icons.chat_bubble_outline_rounded),
      ),
      selectedIcon: Badge(
        isLabelVisible: unread > 0,
        label: Text(badgeText),
        child: const Icon(Icons.chat_bubble_rounded),
      ),
      label: 'Чаты',
    );
  }

  Future<void> _installUpdate(UpdateService update) async {
    await update.downloadAndInstall();
    if (!mounted) return;
    final error = update.error;
    if (error != null) {
      showAppSnack(context, error, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<AppState>().unreadTotal;
    final badgeText = unread > 99 ? '99+' : '$unread';
    final update = context.watch<UpdateService>();
    final navOrder = context.watch<Session>().navOrder;
    final selectedIndex = navOrder.contains(_selectedTab)
        ? navOrder.indexOf(_selectedTab)
        : navOrder.indexOf(Session.navChats);
    final showUpdate =
        update.supported && update.available && !update.dismissed;

    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: [
          for (final tab in navOrder) _buildTab(tab),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showUpdate) _UpdateBar(
            update: update,
            onInstall: () => _installUpdate(update),
            onDismiss: update.dismiss,
          ),
          NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: _selectTab,
            destinations: [
              for (final tab in navOrder)
                _buildDestination(tab, unread, badgeText),
            ],
          ),
        ],
      ),
    );
  }
}

class _UpdateBar extends StatelessWidget {
  final UpdateService update;
  final VoidCallback onInstall;
  final VoidCallback onDismiss;

  const _UpdateBar({
    required this.update,
    required this.onInstall,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final busy = update.downloading;

    return Material(
      color: AppTheme.surfaceCard(context),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: AppTheme.styleOf(context).divider),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.system_update_rounded,
                  size: 21,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Доступно обновление ${update.remoteVersion}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      busy
                          ? 'Скачиваем… ${(update.progress * 100).round()}%'
                          : 'Установите новую версию с GitHub',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: subtle),
                    ),
                    if (busy) ...[
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: update.progress == 0 ? null : update.progress,
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (busy)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '${(update.progress * 100).round()}%',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                )
              else ...[
                FilledButton(
                  onPressed: onInstall,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: const Text('Обновить'),
                ),
                IconButton(
                  tooltip: 'Скрыть',
                  onPressed: onDismiss,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

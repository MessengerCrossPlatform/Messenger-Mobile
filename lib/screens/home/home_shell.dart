import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/push_service.dart';
import '../../core/theme.dart';
import '../../core/update_service.dart';
import '../../widgets/empty_state.dart';
import '../chats/chats_screen.dart';
import '../contacts/contacts_screen.dart';
import '../settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final GlobalKey<ContactsScreenState> _contactsKey =
      GlobalKey<ContactsScreenState>();
  final GlobalKey<SettingsScreenState> _settingsKey =
      GlobalKey<SettingsScreenState>();

  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().refreshAll();
      context.read<UpdateService>().check();
      // Разрешение на уведомления спрашиваем после первого кадра, когда
      // Activity уже точно готова показать системный диалог.
      context.read<PushService>().syncRegistration();
      context.read<PushService>().flushPending();
    });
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
    if (_index == 1) _contactsKey.currentState?.refresh();
    if (_index == 2) _settingsKey.currentState?.refresh();
  }

  void _selectTab(int index) {
    if (_index == index) return;
    setState(() => _index = index);
    if (index == 1) _contactsKey.currentState?.refresh();
    if (index == 2) _settingsKey.currentState?.refresh();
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
    final showUpdate =
        update.supported && update.available && !update.dismissed;

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          const ChatsScreen(),
          ContactsScreen(key: _contactsKey),
          SettingsScreen(key: _settingsKey),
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
            selectedIndex: _index,
            onDestinationSelected: _selectTab,
            destinations: [
              NavigationDestination(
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
              ),
              const NavigationDestination(
                icon: Icon(Icons.people_outline_rounded),
                selectedIcon: Icon(Icons.people_rounded),
                label: 'Контакты',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Настройки',
              ),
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

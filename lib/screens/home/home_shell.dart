import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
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
    if (_index == 1) _contactsKey.currentState?.refresh();
    if (_index == 2) _settingsKey.currentState?.refresh();
  }

  void _selectTab(int index) {
    if (_index == index) return;
    setState(() => _index = index);
    if (index == 1) _contactsKey.currentState?.refresh();
    if (index == 2) _settingsKey.currentState?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<AppState>().unreadTotal;
    final badgeText = unread > 99 ? '99+' : '$unread';

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          const ChatsScreen(),
          ContactsScreen(key: _contactsKey),
          SettingsScreen(key: _settingsKey),
        ],
      ),
      bottomNavigationBar: NavigationBar(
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
    );
  }
}

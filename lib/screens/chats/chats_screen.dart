import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../models/chat.dart';
import '../../widgets/chat_tile.dart';
import '../../widgets/empty_state.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';
import 'search_screen.dart';

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final appState = context.read<AppState>();
      if (appState.chats.isEmpty) {
        appState.loadChats();
      }
    });
  }

  /// Поиск открывается отдельным экраном: он ищет по всей истории сообщений
  Future<void> _openSearch() async {
    final chat = await Navigator.of(context)
        .push<Chat>(MaterialPageRoute(builder: (_) => const SearchScreen()));
    if (!mounted || chat == null) return;
    await _openChat(chat);
  }

  Future<void> _openChat(Chat chat) async {
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => ChatScreen(chatId: chat.id, initialChat: chat),
      ),
    );
    if (!mounted) return;
    context.read<AppState>().refreshChats(immediate: true);
  }

  Future<void> _openNewChat() async {
    final chat = await Navigator.of(context)
        .push<Chat>(MaterialPageRoute(builder: (_) => const NewChatScreen()));
    if (!mounted) return;
    final appState = context.read<AppState>();
    appState.refreshChats(immediate: true);
    if (chat != null) {
      await Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ChatScreen(chatId: chat.id, initialChat: chat),
        ),
      );
      if (!mounted) return;
      appState.refreshChats(immediate: true);
    }
  }

  /// Долгое нажатие на строку чата: закрепить/открепить или открыть действия.
  Future<void> _showChatActions(Chat chat) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                dense: true,
                title: Text(
                  chat.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ListTile(
                leading: Icon(
                  chat.isPinned
                      ? Icons.push_pin_outlined
                      : Icons.push_pin_rounded,
                ),
                title: Text(chat.isPinned ? 'Открепить чат' : 'Закрепить чат'),
                onTap: () => Navigator.pop(sheetContext, 'pin'),
              ),
              if (!chat.isFavorites) ...[
                ListTile(
                  leading: Icon(
                    chat.isMuted
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  ),
                  title: Text(
                    chat.isMuted
                        ? 'Включить уведомления'
                        : 'Выключить уведомления',
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'mute'),
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    'Удалить чат',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'delete'),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    if (action == 'pin') {
      await _togglePin(chat);
    } else if (action == 'mute') {
      await _toggleMute(chat);
    } else if (action == 'delete') {
      await _deleteChat(chat);
    }
  }

  Future<void> _togglePin(Chat chat) async {
    final api = context.read<ApiClient>();
    final appState = context.read<AppState>();
    try {
      if (chat.isPinned) {
        await api.unpinChat(chat.id);
      } else {
        await api.pinChat(chat.id);
      }
      if (!mounted) return;
      showAppSnack(context, chat.isPinned ? 'Чат откреплён' : 'Чат закреплён');
      await appState.loadChats(showLoading: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _toggleMute(Chat chat) async {
    final api = context.read<ApiClient>();
    final appState = context.read<AppState>();
    try {
      if (chat.isMuted) {
        await api.unmuteChat(chat.id);
      } else {
        await api.muteChat(chat.id);
      }
      if (!mounted) return;
      showAppSnack(
        context,
        chat.isMuted ? 'Уведомления включены' : 'Уведомления выключены',
      );
      await appState.loadChats(showLoading: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _deleteChat(Chat chat) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Удалить чат?'),
          content: Text(
            chat.isPrivate
                ? '«${chat.title}»: вся переписка и вложения будут безвозвратно удалены у обоих участников. Аккаунты останутся.'
                : '«${chat.title}» будет скрыт из вашего списка.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final api = context.read<ApiClient>();
    final appState = context.read<AppState>();
    try {
      await api.deleteChat(chat.id);
      appState.removeChatLocal(chat.id);
      if (!mounted) return;
      showAppSnack(context, 'Чат удалён');
      await appState.loadChats(showLoading: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Чаты'),
        actions: [
          IconButton(
            tooltip: 'Новый чат',
            onPressed: _openNewChat,
            icon: const Icon(Icons.edit_square),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Material(
              color: Theme.of(context).inputDecorationTheme.fillColor,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _openSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: AppTheme.subtleText(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Поиск по чатам и сообщениям',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            color: AppTheme.subtleText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: appState.refreshAll,
              child: _buildBody(appState),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppState appState) {
    if (appState.loadingChats && appState.chats.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (appState.chatsError != null && appState.chats.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Не удалось загрузить чаты',
            message: appState.chatsError,
            action: FilledButton.icon(
              onPressed: () => appState.loadChats(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Повторить'),
            ),
          ),
        ],
      );
    }

    final chats = appState.chats;
    if (chats.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Пока нет чатов',
            message: 'Начните переписку с другом или создайте группу.',
            action: FilledButton.icon(
              onPressed: _openNewChat,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Начать общение'),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];
        return ChatTile(
          chat: chat,
          draft: appState.draftFor(chat.id),
          online: appState.isOnline(chat.peerId),
          onTap: () => _openChat(chat),
          onLongPress: () => _showChatActions(chat),
        );
      },
    );
  }
}

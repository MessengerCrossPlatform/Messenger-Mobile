import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../models/chat.dart';
import '../../widgets/chat_tile.dart';
import '../../widgets/empty_state.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openChat(Chat chat) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(chatId: chat.id, initialChat: chat),
      ),
    );
    if (!mounted) return;
    context.read<AppState>().refreshChats(immediate: true);
  }

  Future<void> _openNewChat() async {
    final chat = await Navigator.of(context).push<Chat>(
      MaterialPageRoute(builder: (_) => const NewChatScreen()),
    );
    if (!mounted) return;
    final appState = context.read<AppState>();
    appState.refreshChats(immediate: true);
    if (chat != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(chatId: chat.id, initialChat: chat),
        ),
      );
      if (!mounted) return;
      appState.refreshChats(immediate: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final query = _query.trim().toLowerCase();
    final chats = query.isEmpty
        ? appState.chats
        : appState.chats
            .where((chat) =>
                chat.title.toLowerCase().contains(query) ||
                (chat.lastMessage ?? '').toLowerCase().contains(query))
            .toList();

    return Scaffold(
      appBar: AppBar(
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
      floatingActionButton: FloatingActionButton(
        onPressed: _openNewChat,
        tooltip: 'Новый чат',
        child: const Icon(Icons.add_comment_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: TextField(
              controller: _search,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Поиск по чатам',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: appState.refreshAll,
              child: _buildBody(appState, chats),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppState appState, List<Chat> chats) {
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

    if (chats.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: _query.isEmpty
                ? Icons.chat_bubble_outline_rounded
                : Icons.search_off_rounded,
            title: _query.isEmpty ? 'Пока нет чатов' : 'Ничего не найдено',
            message: _query.isEmpty
                ? 'Начните переписку с другом или создайте группу.'
                : 'Попробуйте изменить запрос.',
            action: _query.isEmpty
                ? FilledButton.icon(
                    onPressed: _openNewChat,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Начать общение'),
                  )
                : null,
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 90),
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];
        return ChatTile(
          chat: chat,
          online: appState.isOnline(chat.peerId),
          onTap: () => _openChat(chat),
        );
      },
    );
  }
}

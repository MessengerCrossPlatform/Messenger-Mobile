import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../models/chat.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/person_tile.dart';

class ForwardScreen extends StatefulWidget {
  final List<int> messageIds;

  const ForwardScreen({super.key, required this.messageIds});

  @override
  State<ForwardScreen> createState() => _ForwardScreenState();
}

class _ForwardScreenState extends State<ForwardScreen> {
  final TextEditingController _search = TextEditingController();
  List<Chat> _chats = <Chat>[];
  final Set<int> _selected = <int>{};
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final appState = context.read<AppState>();
    final cached = appState.chats.where((chat) => !chat.isFavorites).toList();
    if (cached.isNotEmpty) {
      setState(() {
        _chats = cached;
        _loading = false;
      });
      return;
    }
    try {
      final chats = await context.read<ApiClient>().getChats();
      if (!mounted) return;
      setState(() {
        _chats = chats.where((chat) => !chat.isFavorites).toList();
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  bool _canForwardTo(Chat chat) {
    if (!chat.isChannel) return true;
    return chat.ownerId != null &&
        chat.ownerId == context.read<AppState>().session.userId;
  }

  Future<void> _send() async {
    if (_selected.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<ApiClient>().forwardMessages(
            widget.messageIds,
            _selected.toList(),
          );
      if (!mounted) return;
      context.read<AppState>().refreshChats();
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final chats = query.isEmpty
        ? _chats
        : _chats.where((chat) {
            return chat.title.toLowerCase().contains(query);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Переслать'),
        actions: [
          TextButton(
            onPressed: _selected.isEmpty || _sending ? null : _send,
            child: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('Готово (${_selected.length})'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: TextField(
              controller: _search,
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'Поиск чата',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(child: _buildList(chats)),
        ],
      ),
    );
  }

  Widget _buildList(List<Chat> chats) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Не удалось загрузить чаты',
        message: _error,
        action: FilledButton(
          onPressed: _load,
          child: const Text('Повторить'),
        ),
      );
    }
    if (chats.isEmpty) {
      return const EmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Нет доступных чатов',
        message: 'Сначала начните переписку или создайте группу.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];
        final allowed = _canForwardTo(chat);
        final selected = _selected.contains(chat.id);
        return PersonTile(
          name: chat.title,
          subtitle: !allowed
              ? 'Публиковать может только владелец канала'
              : (chat.isGroup
                  ? 'Группа'
                  : chat.isChannel
                      ? 'Канал'
                      : 'Личный чат'),
          imageUrl: context.read<ApiClient>().mediaUrl(chat.avatarUrl),
          selected: selected,
          onTap: !allowed
              ? null
              : () {
                  setState(() {
                    if (selected) {
                      _selected.remove(chat.id);
                    } else {
                      _selected.add(chat.id);
                    }
                  });
                },
          trailing: Checkbox(
            value: selected,
            onChanged: allowed
                ? (_) {
                    setState(() {
                      if (selected) {
                        _selected.remove(chat.id);
                      } else {
                        _selected.add(chat.id);
                      }
                    });
                  }
                : null,
          ),
        );
      },
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../models/chat_search.dart';
import '../../models/user.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/chat_tile.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/person_tile.dart';

/// Поиск: сначала недавние контакты и чаты, затем — вся история сообщений.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const int _recentChatsLimit = 12;
  static const int _recentContactsLimit = 14;
  static const Duration _debounceDelay = Duration(milliseconds: 250);

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  Timer? _debounce;
  int _generation = 0;
  String _query = '';
  String _resultsQuery = '';
  bool _loading = false;
  bool _creating = false;
  String? _error;
  List<ChatSearchResult> _messageResults = <ChatSearchResult>[];
  List<User> _users = <User>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      final appState = context.read<AppState>();
      if (appState.chats.isEmpty) {
        appState.loadChats();
      } else {
        appState.refreshChats(immediate: true);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();

    if (query.isEmpty) {
      _generation += 1;
      setState(() {
        _query = '';
        _resultsQuery = '';
        _loading = false;
        _error = null;
        _messageResults = <ChatSearchResult>[];
        _users = <User>[];
      });
      return;
    }

    final generation = ++_generation;
    setState(() {
      _query = query;
      _resultsQuery = '';
      _loading = true;
      _error = null;
      _messageResults = <ChatSearchResult>[];
      _users = <User>[];
    });
    _debounce = Timer(_debounceDelay, () => _runSearch(query, generation));
  }

  Future<void> _runSearch(String query, int generation) async {
    final api = context.read<ApiClient>();
    final usersQuery = query.replaceFirst(RegExp(r'^@+'), '');

    try {
      final chatsFuture = api.searchChats(query);
      final usersFuture = usersQuery.isEmpty
          ? Future<List<User>>.value(const <User>[])
          : api.searchUsers(usersQuery).catchError((Object _) => <User>[]);

      final chats = await chatsFuture;
      final users = await usersFuture;
      if (!mounted || generation != _generation) return;

      setState(() {
        _messageResults = chats;
        _users = users;
        _resultsQuery = query;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.message;
        _resultsQuery = '';
        _messageResults = <ChatSearchResult>[];
        _users = <User>[];
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = 'Не удалось выполнить поиск';
        _resultsQuery = '';
        _messageResults = <ChatSearchResult>[];
        _users = <User>[];
      });
    }
  }

  void _retry() {
    final query = _query;
    if (query.isEmpty) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _messageResults = <ChatSearchResult>[];
      _users = <User>[];
    });
    _runSearch(query, generation);
  }

  void _clear() {
    _controller.clear();
    _onQueryChanged('');
    _focus.requestFocus();
  }

  void _selectChat(Chat chat) {
    Navigator.of(context).pop(chat);
  }

  Future<void> _submit() async {
    final query = _query;
    if (query.isEmpty) return;

    if (_resultsQuery == query) {
      final handle = query.replaceFirst(RegExp(r'^@+'), '').toLowerCase();
      User? exactUser;
      for (final user in _users) {
        if (user.usernameWithoutAt.toLowerCase() == handle) {
          exactUser = user;
          break;
        }
      }
      if (exactUser != null) {
        await _createChat(exactUser.usernameWithoutAt);
        return;
      }
      if (_messageResults.isNotEmpty) {
        _selectChat(_messageResults.first.chat);
        return;
      }
    }

    final handle = query.replaceFirst(RegExp(r'^@+'), '').trim();
    final error = validateUsername(handle);
    if (error != null) {
      // Это скорее фраза для поиска, чем username: результаты уже показаны.
      return;
    }
    await _createChat(handle);
  }

  Future<void> _createChat(String username) async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final chat = await context.read<ApiClient>().createChat(username);
      if (!mounted) return;
      Navigator.of(context).pop(chat);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focus,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onQueryChanged,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: 'Поиск по чатам и сообщениям',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            isDense: true,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Очистить',
                    onPressed: _clear,
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
      ),
      body: _query.isEmpty
          ? _buildSuggestions(appState)
          : _buildResults(appState),
    );
  }

  Widget _buildSuggestions(AppState appState) {
    final chats = appState.chats;
    if (chats.isEmpty) {
      if (appState.loadingChats) {
        return const Center(child: CircularProgressIndicator());
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 60),
          EmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Пока нет чатов',
            message: 'Здесь появятся недавние собеседники и переписки.',
          ),
        ],
      );
    }

    final contacts = chats
        .where((chat) => chat.isPrivate && chat.peerId != null)
        .take(_recentContactsLimit)
        .toList();
    final recent = chats.take(_recentChatsLimit).toList();
    final api = context.read<ApiClient>();

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (contacts.isNotEmpty) ...[
          const _SectionTitle('Недавние контакты'),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: contacts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 4),
              itemBuilder: (context, index) {
                final chat = contacts[index];
                return SizedBox(
                  width: 72,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _selectChat(chat),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          AppAvatar(
                            name: chat.title,
                            imageUrl: api.mediaUrl(chat.avatarUrl),
                            size: 50,
                            online: appState.isOnline(chat.peerId),
                            showOnline: true,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            chat.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.subtleText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        if (recent.isNotEmpty) ...[
          const _SectionTitle('Недавние чаты'),
          for (final chat in recent)
            ChatTile(
              chat: chat,
              online: appState.isOnline(chat.peerId),
              onTap: () => _selectChat(chat),
            ),
        ],
      ],
    );
  }

  Widget _buildResults(AppState appState) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Не удалось выполнить поиск',
            message: _error,
            action: FilledButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Повторить'),
            ),
          ),
        ],
      );
    }

    final startHandle = _query.replaceFirst(RegExp(r'^@+'), '').trim();
    final canStartChat =
        startHandle.isNotEmpty && validateUsername(startHandle) == null;
    final hasResults =
        _messageResults.isNotEmpty || _users.isNotEmpty || canStartChat;

    if (!hasResults) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 60),
          EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Ничего не найдено',
            message: 'Попробуйте изменить запрос или найти собеседника по имени.',
          ),
        ],
      );
    }

    final api = context.read<ApiClient>();

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (_messageResults.isNotEmpty) ...[
          const _SectionTitle('Сообщения'),
          for (final result in _messageResults)
            _MessageResultTile(
              result: result,
              query: _resultsQuery,
              online: appState.isOnline(result.chat.peerId),
              imageUrl: api.mediaUrl(result.chat.avatarUrl),
              onTap: () => _selectChat(result.chat),
            ),
        ],
        if (_users.isNotEmpty || canStartChat) ...[
          const _SectionTitle('Пользователи'),
          for (final user in _users)
            PersonTile(
              name: user.nickname,
              subtitle: '@${user.usernameWithoutAt}',
              imageUrl: api.mediaUrl(user.avatarUrl),
              online: appState.isOnline(user.id),
              showOnline: true,
              onTap: () => _createChat(user.usernameWithoutAt),
            ),
          if (canStartChat)
            ListTile(
              onTap: () => _createChat(startHandle),
              leading: CircleAvatar(
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.14),
                child: Icon(
                  Icons.add_comment_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              title: Text('Начать чат с @$startHandle'),
            ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AppTheme.subtleText(context),
        ),
      ),
    );
  }
}

class _MessageResultTile extends StatelessWidget {
  final ChatSearchResult result;
  final String query;
  final bool online;
  final String? imageUrl;
  final VoidCallback onTap;

  const _MessageResultTile({
    required this.result,
    required this.query,
    required this.online,
    required this.imageUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    final chat = result.chat;
    final time = formatChatTime(result.matchedAt);
    final meta = result.isTitleMatch
        ? 'Название чата'
        : [
            messagesLabel(result.matchesCount),
            if (result.senderNickname != null) result.senderNickname!,
          ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppAvatar(
              name: chat.title,
              imageUrl: imageUrl,
              size: 46,
              online: online,
              showOnline: chat.isPrivate && chat.peerId != null,
              isFavorites: chat.isFavorites,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          chat.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (time.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          time,
                          style: TextStyle(fontSize: 11.5, color: subtle),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  _HighlightedText(
                    text: result.snippet ?? 'Совпадение в названии чата',
                    query: result.isTitleMatch ? '' : query,
                    style: TextStyle(fontSize: 13.5, color: subtle),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    style: TextStyle(fontSize: 11.5, color: subtle),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle style;
  final int maxLines;

  const _HighlightedText({
    required this.text,
    required this.query,
    required this.style,
    this.maxLines = 2,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    var index = 0;

    while (index < text.length) {
      final found = lowerQuery.isEmpty
          ? -1
          : lowerText.indexOf(lowerQuery, index);
      if (found < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (found > index) {
        spans.add(TextSpan(text: text.substring(index, found)));
      }
      spans.add(
        TextSpan(
          text: text.substring(found, found + query.length),
          style: TextStyle(
            color: scheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      index = found + query.length;
    }

    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

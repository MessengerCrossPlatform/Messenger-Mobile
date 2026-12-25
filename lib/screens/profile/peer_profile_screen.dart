import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../models/user.dart';
import '../../widgets/app_avatar.dart';
import '../chats/chat_screen.dart';
import 'photo_viewer_screen.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/thin_divider.dart';

/// Профиль собеседника: аватар, имя, био и дата рождения.
///
/// Данные берутся из `/api/users/{id}` — сервер отдаёт их любому
/// авторизованному пользователю, как и веб-версия.
class PeerProfileScreen extends StatefulWidget {
  final int userId;
  final String fallbackName;
  final String? fallbackUsername;
  final String? fallbackAvatar;
  final bool isContact;

  const PeerProfileScreen({
    super.key,
    required this.userId,
    required this.fallbackName,
    this.fallbackUsername,
    this.fallbackAvatar,
    this.isContact = false,
  });

  @override
  State<PeerProfileScreen> createState() => _PeerProfileScreenState();
}

class _PeerProfileScreenState extends State<PeerProfileScreen> {
  User? _user;
  bool _loading = true;
  bool _contactBusy = false;
  bool _isBlocked = false;
  bool _blocking = false;
  bool _isContact = false;
  bool _isMuted = false;
  bool _openingChat = false;
  bool _muting = false;
  int? _privateChatId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _isContact = widget.isContact;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<ApiClient>();
      final user = await api.getUser(widget.userId);
      var blocked = false;
      var isContact = widget.isContact;
      var muted = false;
      int? privateChatId;
      try {
        final blocks = await api.getBlocks();
        blocked = blocks.any((item) => (item['user_id'] as num?)?.toInt() == widget.userId);
      } catch (_) {}
      try {
        final contacts = await api.getContacts();
        isContact = contacts.any((item) => item.id == widget.userId);
      } catch (_) {}
      try {
        final chats = await api.getChats();
        for (final chat in chats) {
          if (chat.isPrivate && chat.peerId == widget.userId) {
            privateChatId = chat.id;
            muted = chat.isMuted;
            break;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _user = user;
        _isBlocked = blocked;
        _isContact = isContact;
        _isMuted = muted;
        _privateChatId = privateChatId;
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

  Future<void> _addContact() async {
    final username = _user?.usernameWithoutAt ?? widget.fallbackUsername;
    if (username == null || username.isEmpty || _contactBusy) return;
    setState(() => _contactBusy = true);
    try {
      await context.read<ApiClient>().addContact(username);
      if (!mounted) return;
      setState(() {
        _isContact = true;
        _contactBusy = false;
      });
      context.read<AppState>().refreshChats(immediate: true);
      showAppSnack(context, 'Контакт добавлен');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _contactBusy = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _removeContact() async {
    if (_contactBusy) return;
    setState(() => _contactBusy = true);
    try {
      await context.read<ApiClient>().removeContact(widget.userId);
      if (!mounted) return;
      setState(() {
        _isContact = false;
        _contactBusy = false;
      });
      context.read<AppState>().refreshChats(immediate: true);
      showAppSnack(context, 'Контакт удалён');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _contactBusy = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<Chat> _getOrCreatePrivateChat() async {
    final cachedId = _privateChatId;
    if (cachedId != null) {
      final chats = await context.read<ApiClient>().getChats();
      for (final chat in chats) {
        if (chat.id == cachedId && chat.isPrivate && chat.peerId == widget.userId) {
          return chat;
        }
      }
    }

    final api = context.read<ApiClient>();
    final chats = await api.getChats();
    for (final chat in chats) {
      if (chat.isPrivate && chat.peerId == widget.userId) {
        _privateChatId = chat.id;
        return chat;
      }
    }

    final username = _user?.usernameWithoutAt ?? widget.fallbackUsername;
    if (username == null || username.isEmpty) {
      throw const ApiException('Не удалось определить имя пользователя');
    }
    final chat = await api.createChat(username);
    _privateChatId = chat.id;
    return chat;
  }

  Future<void> _openChat() async {
    if (_openingChat) return;
    setState(() => _openingChat = true);
    try {
      final chat = await _getOrCreatePrivateChat();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(chatId: chat.id, initialChat: chat),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _toggleMute() async {
    if (_muting) return;
    setState(() => _muting = true);
    try {
      final api = context.read<ApiClient>();
      final chat = await _getOrCreatePrivateChat();
      if (_isMuted) {
        await api.unmuteChat(chat.id);
      } else {
        await api.muteChat(chat.id);
      }
      if (!mounted) return;
      setState(() {
        _isMuted = !_isMuted;
        _privateChatId = chat.id;
        _muting = false;
      });
      context.read<AppState>().refreshChats(immediate: true);
      showAppSnack(context, _isMuted ? 'Уведомления отключены' : 'Звук уведомлений включён');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _muting = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _toggleBlock() async {
    if (_blocking) return;
    setState(() => _blocking = true);
    try {
      final api = context.read<ApiClient>();
      if (_isBlocked) {
        await api.unblockUser(widget.userId);
      } else {
        await api.blockUser(widget.userId);
      }
      if (!mounted) return;
      setState(() {
        _isBlocked = !_isBlocked;
        _blocking = false;
      });
      context.read<AppState>().refreshChats(immediate: true);
      showAppSnack(context, _isBlocked ? 'Пользователь заблокирован' : 'Пользователь разблокирован');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _blocking = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final session = context.watch<Session>();
    final api = context.read<ApiClient>();
    final user = _user;
    final name = user?.nickname ?? widget.fallbackName;
    final username = user?.usernameWithoutAt ?? widget.fallbackUsername;
    final avatar = user?.avatarUrl ?? widget.fallbackAvatar;
    final avatarUrl = api.mediaUrl(avatar);
    final online = appState.isOnline(widget.userId);
    final subtle = AppTheme.subtleText(context);
    final isMe = session.userId == widget.userId;

    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && user == null
              ? EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Не удалось загрузить профиль',
                  message: _error,
                  action: FilledButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Повторить'),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      const SizedBox(height: 12),
                      Center(
                        child: GestureDetector(
                          onTap: avatarUrl == null
                              ? null
                              : () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => PhotoViewerScreen(
                                        imageUrl: avatarUrl,
                                      ),
                                      fullscreenDialog: true,
                                    ),
                                  ),
                          child: AppAvatar(
                            name: name,
                            imageUrl: avatarUrl,
                            size: 116,
                            online: online,
                            showOnline: !isMe,
                            borderColor: Theme.of(context).scaffoldBackgroundColor,
                            onlineDotSize: 20,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (username != null && username.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '@${username.startsWith('@') ? username.substring(1) : username}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: subtle),
                        ),
                      ],
                      if (!isMe) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (online)
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF35D07F),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            if (online) const SizedBox(width: 5),
                            Text(
                              appState.presenceText(widget.userId),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: online
                                    ? const Color(0xFF35D07F)
                                    : subtle,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (!isMe) ...[
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _openingChat ? null : _openChat,
                                icon: _openingChat
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.chat_bubble_outline_rounded),
                                label: const Text('Чат'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _muting ? null : _toggleMute,
                                icon: _muting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Icon(_isMuted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
                                label: Text(_isMuted ? 'Включить звук' : 'Убрать звук'),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),
                      Container(
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceCard(context),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            _InfoRow(
                              icon: Icons.info_outline_rounded,
                              label: 'О себе',
                              value: (user?.bio?.trim().isNotEmpty ?? false)
                                  ? user!.bio!.trim()
                                  : 'Не указано',
                              empty: !(user?.bio?.trim().isNotEmpty ?? false),
                            ),
                            const ThinDivider(),
                            _InfoRow(
                              icon: Icons.cake_outlined,
                              label: 'Дата рождения',
                              value: user?.birthDate == null
                                  ? 'Не указана'
                                  : formatBirthDate(user!.birthDate!),
                              empty: user?.birthDate == null,
                            ),
                            if (user?.createdAt != null) ...[
                              const ThinDivider(),
                              _InfoRow(
                                icon: Icons.auto_awesome_outlined,
                                label: 'В Messenger с',
                                value: formatBirthDate(user!.createdAt!),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!isMe) ...[
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: _contactBusy
                              ? null
                              : (_isContact ? _removeContact : _addContact),
                          icon: _contactBusy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(
                                  _isContact
                                      ? Icons.person_remove_alt_1_rounded
                                      : Icons.person_add_alt_1_rounded,
                                ),
                          label: Text(
                            _isContact ? 'Удалить из контактов' : 'Добавить в контакты',
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _blocking ? null : _toggleBlock,
                          icon: _blocking
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : Icon(_isBlocked ? Icons.lock_open_rounded : Icons.block_rounded),
                          label: Text(_isBlocked ? 'Разблокировать' : 'Заблокировать'),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool empty;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.empty = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.subtleText(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.35,
                    color: empty
                        ? AppTheme.subtleText(context)
                        : null,
                    fontStyle: empty ? FontStyle.italic : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

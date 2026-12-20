import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/image_picker_helper.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../models/chat_member.dart';
import '../../models/user.dart';
import '../profile/peer_profile_screen.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/person_tile.dart';

/// Информация о группе: участники, название, аватар, добавление и удаление.
///
/// Название и аватар может менять любой участник, удалять других —
/// только владелец. Выйти из группы может каждый.
class GroupInfoScreen extends StatefulWidget {
  final Chat chat;

  const GroupInfoScreen({super.key, required this.chat});

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  late Chat _chat;
  late final TextEditingController _nameController;

  List<ChatMember> _members = <ChatMember>[];
  List<User> _contacts = <User>[];
  List<User> _candidates = <User>[];

  bool _loadingMembers = true;
  bool _savingName = false;
  bool _uploadingAvatar = false;
  int? _addingId;
  int? _removingId;
  String? _error;

  final TextEditingController _search = TextEditingController();
  Timer? _searchDebounce;
  int _searchGeneration = 0;

  Session get _session => context.read<Session>();
  ApiClient get _api => context.read<ApiClient>();
  AppState get _app => context.read<AppState>();

  bool get _isOwner =>
      _chat.ownerId != null && _chat.ownerId == _session.userId;

  @override
  void initState() {
    super.initState();
    _chat = widget.chat;
    _nameController = TextEditingController(text: _chat.title);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMembers();
      _loadContacts();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _nameController.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    setState(() {
      _loadingMembers = true;
      _error = null;
    });
    try {
      final members = await _api.getChatMembers(_chat.id);
      if (!mounted) return;
      final query = _search.text.trim();
      setState(() {
        _members = members;
        _loadingMembers = false;
        _renderCandidates(query.isEmpty ? _contacts : _candidates);
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loadingMembers = false;
      });
    }
  }

  Future<void> _loadContacts() async {
    try {
      final contacts = await _api.getContacts();
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        if (_search.text.trim().isEmpty) {
          _renderCandidates(contacts);
        }
      });
    } catch (_) {
      // Без контактов остаётся поиск через /api/users.
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 280),
      () => _searchUsers(value.trim()),
    );
  }

  Future<void> _searchUsers(String query) async {
    final generation = ++_searchGeneration;
    if (query.isEmpty) {
      setState(() => _renderCandidates(_contacts));
      return;
    }
    try {
      final users = await _api.searchUsers(query);
      if (!mounted || generation != _searchGeneration) return;
      setState(() => _renderCandidates(users));
    } on ApiException catch (error) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _candidates = <User>[];
        _error = error.message;
      });
    }
  }

  void _renderCandidates(List<User> users) {
    final memberIds = _members.map((member) => member.id).toSet();
    _candidates = users.where((user) => !memberIds.contains(user.id)).toList();
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    final error = validateChatName(name, 'группы');
    if (error != null) {
      showAppSnack(context, error, error: true);
      return;
    }
    if (name == _chat.title || _savingName) return;

    setState(() => _savingName = true);
    try {
      final updated = await _api.updateChat(_chat.id, name: name);
      if (!mounted) return;
      setState(() {
        _chat = updated;
        _nameController.text = updated.title;
        _savingName = false;
      });
      _app.updateChatLocal(updated);
      showAppSnack(context, 'Название изменено');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _savingName = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _uploadAvatar() async {
    if (_uploadingAvatar) return;
    try {
      final file = await pickImageForUpload();
      if (file == null || !mounted) return;

      setState(() => _uploadingAvatar = true);
      final updated = await _api.updateChat(_chat.id, file: file);
      if (!mounted) return;
      setState(() {
        _chat = updated;
        _uploadingAvatar = false;
      });
      _app.updateChatLocal(updated);
      showAppSnack(context, 'Аватар группы обновлён');
    } on ImagePickException catch (error) {
      if (!mounted) return;
      setState(() => _uploadingAvatar = false);
      showAppSnack(context, error.message, error: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _uploadingAvatar = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _addMember(User user) async {
    if (_addingId != null) return;
    setState(() {
      _addingId = user.id;
      _error = null;
    });
    try {
      await _api.addChatMember(_chat.id, user.id);
      if (!mounted) return;
      await _loadMembers();
      if (!mounted) return;
      setState(() => _addingId = null);
      _app.refreshChats(immediate: true);
      showAppSnack(context, 'Участник добавлен');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _addingId = null;
        _error = error.message;
      });
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _removeMember(ChatMember member) async {
    if (_removingId != null) return;
    final isSelf = member.id == _session.userId;
    final ok = await confirmAction(
      context,
      title: isSelf ? 'Выйти из группы?' : 'Удалить участника?',
      message: isSelf
          ? 'Группа исчезнет из вашего списка чатов.'
          : '${member.nickname} потеряет доступ к группе.',
      confirmLabel: isSelf ? 'Выйти' : 'Удалить',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() => _removingId = member.id);
    try {
      await _api.removeChatMember(_chat.id, member.id);
      if (!mounted) return;
      if (isSelf) {
        _app.removeChatLocal(_chat.id);
        _app.refreshChats(immediate: true);
        Navigator.of(context).pop(true);
        return;
      }
      await _loadMembers();
      if (!mounted) return;
      setState(() => _removingId = null);
      _app.refreshChats(immediate: true);
      showAppSnack(context, 'Участник удалён');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _removingId = null);
      showAppSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Информация о группе')),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadMembers();
          await _loadContacts();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: [
            const SizedBox(height: 8),
            Center(
              child: GestureDetector(
                onTap: _uploadingAvatar ? null : _uploadAvatar,
                child: Stack(
                  children: [
                    AppAvatar(
                      name: _chat.title,
                      imageUrl: _api.mediaUrl(_chat.avatarUrl),
                      size: 104,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            width: 2.5,
                          ),
                        ),
                        child: _uploadingAvatar
                            ? const Padding(
                                padding: EdgeInsets.all(8),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.photo_camera_rounded,
                                size: 17,
                                color: Colors.white,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    maxLength: 50,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration(
                      counterText: '',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onSubmitted: (_) => _saveName(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Сохранить название',
                  onPressed: _savingName ? null : _saveName,
                  icon: _savingName
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                _loadingMembers
                    ? 'Загрузка участников…'
                    : membersLabel(_members.length),
                style: TextStyle(fontSize: 12.5, color: subtle),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: scheme.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: scheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            _SectionTitle(
              title: 'Участники',
              trailing: Text(
                '${_members.length}',
                style: TextStyle(fontSize: 13, color: subtle),
              ),
            ),
            const SizedBox(height: 6),
            if (_loadingMembers && _members.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (var index = 0; index < _members.length; index++) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 64,
                          color: AppTheme.isDark(context)
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFEDEFF5),
                        ),
                      _buildMemberTile(_members[index]),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 24),
            _SectionTitle(
              title: 'Добавить участников',
              trailing: Text(
                'Поиск по нику',
                style: TextStyle(fontSize: 12, color: subtle),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              decoration: const InputDecoration(
                hintText: 'Имя или username',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            if (_candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  _search.text.trim().isEmpty
                      ? 'Нет доступных пользователей'
                      : 'Никого не найдено',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: subtle),
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (var index = 0;
                        index < _candidates.length;
                        index++) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 64,
                          color: AppTheme.isDark(context)
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFEDEFF5),
                        ),
                      PersonTile(
                        name: _candidates[index].nickname,
                        subtitle: '@${_candidates[index].usernameWithoutAt}',
                        imageUrl: _api.mediaUrl(_candidates[index].avatarUrl),
                        trailing: _addingId == _candidates[index].id
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : TextButton(
                                onPressed: () =>
                                    _addMember(_candidates[index]),
                                child: const Text('Добавить'),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberTile(ChatMember member) {
    final isSelf = member.id == _session.userId;
    final isOwner = member.id == _chat.ownerId;
    final canRemove = isSelf || _isOwner;
    final busy = _removingId == member.id;

    return PersonTile(
      name: isSelf ? '${member.nickname} (вы)' : member.nickname,
      subtitle: member.username == null || member.username!.isEmpty
          ? null
          : (member.username!.startsWith('@')
              ? member.username
              : '@${member.username}'),
      imageUrl: _api.mediaUrl(member.avatarUrl),
      onTap: member.id <= 0
          ? null
          : () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PeerProfileScreen(
                    userId: member.id,
                    fallbackName: member.nickname,
                    fallbackUsername: member.username,
                    fallbackAvatar: member.avatarUrl,
                  ),
                ),
              );
            },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOwner)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'владелец',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          if (canRemove) ...[
            const SizedBox(width: 4),
            busy
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : TextButton(
                    onPressed: () => _removeMember(member),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(isSelf ? 'Выйти' : 'Удалить'),
                  ),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionTitle({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          if (trailing != null) ?trailing,
        ],
      ),
    );
  }
}

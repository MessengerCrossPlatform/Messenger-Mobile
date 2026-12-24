import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../models/chat_member.dart';
import '../../models/user.dart';
import '../../widgets/person_tile.dart';
import '../../widgets/empty_state.dart';
import '../profile/peer_profile_screen.dart';

class ChannelMembersScreen extends StatefulWidget {
  final Chat chat;
  const ChannelMembersScreen({super.key, required this.chat});

  @override
  State<ChannelMembersScreen> createState() => _ChannelMembersScreenState();
}

class _ChannelMembersScreenState extends State<ChannelMembersScreen> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  List<ChatMember> _members = [];
  List<User> _contacts = [];
  List<User> _candidates = [];
  bool _loading = true;
  int? _busyId;
  String? _error;

  ApiClient get _api => context.read<ApiClient>();
  Session get _session => context.read<Session>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMembers();
      _loadContacts();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      final members = await _api.getChannelMembers(widget.chat.id);
      if (!mounted) return;
      setState(() {
        _members = members;
        _loading = false;
        _filterCandidates(_search.text.trim().isEmpty ? _contacts : _candidates);
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _loadContacts() async {
    try {
      final contacts = await _api.getContacts();
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        if (_search.text.trim().isEmpty) _filterCandidates(contacts);
      });
    } catch (_) {}
  }

  void _filterCandidates(List<User> users) {
    final ids = _members.map((member) => member.id).toSet();
    _candidates = users.where((user) => !ids.contains(user.id)).toList();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () => _searchUsers(value.trim()));
  }

  Future<void> _searchUsers(String query) async {
    final generation = ++_generation;
    if (query.isEmpty) {
      setState(() => _filterCandidates(_contacts));
      return;
    }
    try {
      final users = await _api.searchUsers(query);
      if (!mounted || generation != _generation) return;
      setState(() => _filterCandidates(users));
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _add(User user) async {
    if (_busyId != null) return;
    setState(() {
      _busyId = user.id;
      _error = null;
    });
    try {
      await _api.addChannelMember(widget.chat.id, user.id);
      if (!mounted) return;
      await _loadMembers();
      if (!mounted) return;
      setState(() => _busyId = null);
      showAppSnack(context, 'Подписчик добавлен');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = error.message;
      });
    }
  }

  Future<void> _remove(ChatMember member) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить подписчика?',
      message: member.nickname + ' будет отписан от канала.',
      confirmLabel: 'Удалить',
      destructive: true,
    );
    if (!ok || !mounted || _busyId != null) return;
    setState(() => _busyId = member.id);
    try {
      await _api.removeChannelMember(widget.chat.id, member.id);
      if (!mounted) return;
      await _loadMembers();
      if (!mounted) return;
      setState(() => _busyId = null);
      showAppSnack(context, 'Подписчик удалён');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Подписчики канала')),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadMembers();
          await _loadContacts();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Text('Подписчики · ' + _members.length.toString(),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_loading && _members.isEmpty)
              const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ))
            else if (_members.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Пока нет подписчиков', textAlign: TextAlign.center),
              )
            else
              ..._members.map((member) => PersonTile(
                name: member.id == _session.userId ? member.nickname + ' (вы)' : member.nickname,
                subtitle: member.username == null || member.username!.isEmpty
                    ? null
                    : (member.username!.startsWith('@') ? member.username : '@' + member.username!),
                imageUrl: _api.mediaUrl(member.avatarUrl),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => PeerProfileScreen(
                    userId: member.id,
                    fallbackName: member.nickname,
                    fallbackUsername: member.username,
                    fallbackAvatar: member.avatarUrl,
                  ),
                )),
                trailing: _busyId == member.id
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        tooltip: 'Удалить подписчика',
                        onPressed: member.id == widget.chat.ownerId ? null : () => _remove(member),
                        icon: const Icon(Icons.person_remove_outlined),
                      ),
              )),
            const SizedBox(height: 24),
            Text('Добавить подписчиков', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              onChanged: _onSearch,
              decoration: const InputDecoration(
                hintText: 'Имя или username',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 8),
            if (_candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _search.text.trim().isEmpty ? 'Нет доступных пользователей' : 'Никого не найдено',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: subtle),
                ),
              )
            else
              ..._candidates.map((user) => PersonTile(
                name: user.nickname,
                subtitle: '@' + user.usernameWithoutAt,
                imageUrl: _api.mediaUrl(user.avatarUrl),
                trailing: _busyId == user.id
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : TextButton(onPressed: () => _add(user), child: const Text('Добавить')),
              )),
          ],
        ),
      ),
    );
  }
}

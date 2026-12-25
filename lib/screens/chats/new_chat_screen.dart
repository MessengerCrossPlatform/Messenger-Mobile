import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../models/user.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/person_tile.dart';
import '../profile/peer_profile_screen.dart';

class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final TextEditingController _peopleSearch = TextEditingController();
  final TextEditingController _groupSearch = TextEditingController();
  final TextEditingController _groupName = TextEditingController();
  final TextEditingController _channelSearch = TextEditingController();

  List<User> _users = <User>[];
  List<User> _groupUsers = <User>[];
  List<Chat> _channels = <Chat>[];
  final Set<int> _selected = <int>{};

  bool _loadingUsers = true;
  bool _loadingGroupUsers = true;
  bool _loadingChannels = true;
  String? _usersError;
  String? _groupUsersError;
  String? _channelsError;

  Timer? _peopleDebounce;
  Timer? _groupDebounce;
  Timer? _channelDebounce;
  int _peopleGeneration = 0;
  int _groupGeneration = 0;
  int _channelGeneration = 0;

  bool _creating = false;
  int? _openingUserId;
  int? _subscribingId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadUsers('');
      _loadGroupUsers('');
      _loadChannels('');
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _peopleSearch.dispose();
    _groupSearch.dispose();
    _groupName.dispose();
    _channelSearch.dispose();
    _peopleDebounce?.cancel();
    _groupDebounce?.cancel();
    _channelDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadUsers(String query) async {
    final generation = ++_peopleGeneration;
    setState(() {
      _loadingUsers = true;
      _usersError = null;
    });
    try {
      final users = await context.read<ApiClient>().searchUsers(query);
      if (!mounted || generation != _peopleGeneration) return;
      setState(() {
        _users = users;
        _loadingUsers = false;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _peopleGeneration) return;
      setState(() {
        _usersError = error.message;
        _loadingUsers = false;
      });
    }
  }

  Future<void> _loadGroupUsers(String query) async {
    final generation = ++_groupGeneration;
    setState(() {
      _loadingGroupUsers = true;
      _groupUsersError = null;
    });
    try {
      final users = await context.read<ApiClient>().searchUsers(query);
      if (!mounted || generation != _groupGeneration) return;
      setState(() {
        _groupUsers = users;
        _loadingGroupUsers = false;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _groupGeneration) return;
      setState(() {
        _groupUsersError = error.message;
        _loadingGroupUsers = false;
      });
    }
  }

  Future<void> _loadChannels(String query) async {
    final generation = ++_channelGeneration;
    setState(() {
      _loadingChannels = true;
      _channelsError = null;
    });
    try {
      final channels =
          await context.read<ApiClient>().getChannels(query: query);
      if (!mounted || generation != _channelGeneration) return;
      setState(() {
        _channels = channels;
        _loadingChannels = false;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _channelGeneration) return;
      setState(() {
        _channelsError = error.message;
        _loadingChannels = false;
      });
    }
  }

  Future<void> _openChatWith(User user) async {
    if (_openingUserId != null) return;
    setState(() => _openingUserId = user.id);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PeerProfileScreen(
            userId: user.id,
            fallbackName: user.nickname,
            fallbackUsername: user.username,
            fallbackAvatar: user.avatarUrl,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingUserId = null);
    }
  }

  Future<String?> _askChatName(String title, String hint, String entity) async {
    final formKey = GlobalKey<FormState>();
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            maxLength: 50,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: const Icon(Icons.drive_file_rename_outline_rounded),
            ),
            validator: (value) => validateChatName(value, entity),
            onFieldSubmitted: (_) {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(context, controller.text.trim());
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    return result;
  }

  Future<void> _createGroup() async {
    final name = _groupName.text.trim();
    final nameError = validateChatName(name, 'группы');
    if (nameError != null) {
      showAppSnack(context, nameError, error: true);
      return;
    }
    if (_selected.isEmpty) {
      showAppSnack(context, 'Выберите хотя бы одного участника', error: true);
      return;
    }
    if (_creating) return;

    setState(() => _creating = true);
    try {
      final chat = await context
          .read<ApiClient>()
          .createGroup(name, _selected.toList());
      if (!mounted) return;
      Navigator.of(context).pop(chat);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _createChannel() async {
    final name = await _askChatName('Новый канал', 'Название канала', 'канала');
    if (name == null || !mounted) return;
    if (_creating) return;

    setState(() => _creating = true);
    try {
      final chat = await context.read<ApiClient>().createChannel(name);
      if (!mounted) return;
      Navigator.of(context).pop(chat);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _toggleSubscription(Chat chat) async {
    if (_subscribingId != null) return;
    setState(() => _subscribingId = chat.id);
    try {
      final api = context.read<ApiClient>();
      final updated = chat.isSubscribed
          ? await api.unsubscribeChannel(chat.id)
          : await api.subscribeChannel(chat.id);
      if (!mounted) return;
      setState(() {
        final index = _channels.indexWhere((item) => item.id == chat.id);
        if (index >= 0) _channels[index] = updated;
      });
      context.read<AppState>().refreshChats();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _subscribingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Новое'),
        actions: [
          if (_tabController.index == 2)
            IconButton(
              tooltip: 'Создать канал',
              onPressed: _creating ? null : _createChannel,
              icon: const Icon(Icons.add_rounded),
            ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          tabs: const [
            Tab(text: 'Люди'),
            Tab(text: 'Группа'),
            Tab(text: 'Каналы'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPeopleTab(),
          _buildGroupTab(),
          _buildChannelsTab(),
        ],
      ),
    );
  }

  Widget _buildPeopleTab() {
    return Column(
      children: [
        _SearchField(
          controller: _peopleSearch,
          hint: 'Найти человека по нику',
          onChanged: (value) {
            _peopleDebounce?.cancel();
            _peopleDebounce = Timer(
              const Duration(milliseconds: 350),
              () => _loadUsers(value),
            );
          },
        ),
        Expanded(child: _buildPeopleList()),
      ],
    );
  }

  Widget _buildPeopleList() {
    if (_loadingUsers && _users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_usersError != null && _users.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 40),
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Не удалось найти людей',
            message: _usersError,
            action: FilledButton(
              onPressed: () => _loadUsers(_peopleSearch.text),
              child: const Text('Повторить'),
            ),
          ),
        ],
      );
    }
    if (_users.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 50),
          EmptyState(
            icon: Icons.person_search_rounded,
            title: 'Никого не нашли',
            message: 'Попробуйте другой username или ник.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _users.length,
      itemBuilder: (context, index) {
        final user = _users[index];
        return PersonTile(
          name: user.nickname,
          subtitle: '@${user.usernameWithoutAt}',
          imageUrl: context.read<ApiClient>().mediaUrl(user.avatarUrl),
          trailing: _openingUserId == user.id
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 20,
                  color: AppTheme.subtleText(context),
                ),
          onTap: () => _openChatWith(user),
        );
      },
    );
  }

  Widget _buildGroupTab() {
    final canCreate = _groupName.text.trim().isNotEmpty &&
        _selected.isNotEmpty &&
        !_creating;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            controller: _groupName,
            maxLength: 50,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Название группы',
              prefixIcon: Icon(Icons.groups_rounded),
              counterText: '',
            ),
          ),
        ),
        _SearchField(
          controller: _groupSearch,
          hint: 'Добавить участников',
          onChanged: (value) {
            _groupDebounce?.cancel();
            _groupDebounce = Timer(
              const Duration(milliseconds: 350),
              () => _loadGroupUsers(value),
            );
          },
        ),
        if (_selected.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Выбрано: ${_selected.length}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.subtleText(context),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: const Text('Сбросить'),
                ),
              ],
            ),
          ),
        Expanded(child: _buildGroupList()),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(
              onPressed: canCreate ? _createGroup : null,
              icon: _creating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.group_add_rounded),
              label: Text(
                _selected.isEmpty
                    ? 'Создать группу'
                    : 'Создать группу (${_selected.length})',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGroupList() {
    if (_loadingGroupUsers && _groupUsers.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_groupUsersError != null && _groupUsers.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 30),
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Не удалось загрузить людей',
            message: _groupUsersError,
            action: FilledButton(
              onPressed: () => _loadGroupUsers(_groupSearch.text),
              child: const Text('Повторить'),
            ),
          ),
        ],
      );
    }
    if (_groupUsers.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 30),
          EmptyState(
            icon: Icons.person_search_rounded,
            title: 'Никого не нашли',
            message: 'Попробуйте другой username или ник.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: _groupUsers.length,
      itemBuilder: (context, index) {
        final user = _groupUsers[index];
        final selected = _selected.contains(user.id);
        return PersonTile(
          name: user.nickname,
          subtitle: '@${user.usernameWithoutAt}',
          imageUrl: context.read<ApiClient>().mediaUrl(user.avatarUrl),
          selected: selected,
          trailing: Checkbox(
            value: selected,
            onChanged: (_) {
              setState(() {
                if (selected) {
                  _selected.remove(user.id);
                } else {
                  _selected.add(user.id);
                }
              });
            },
          ),
          onTap: () {
            setState(() {
              if (selected) {
                _selected.remove(user.id);
              } else {
                _selected.add(user.id);
              }
            });
          },
        );
      },
    );
  }

  Widget _buildChannelsTab() {
    return Column(
      children: [
        _SearchField(
          controller: _channelSearch,
          hint: 'Поиск каналов',
          onChanged: (value) {
            _channelDebounce?.cancel();
            _channelDebounce = Timer(
              const Duration(milliseconds: 350),
              () => _loadChannels(value),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _creating ? null : _createChannel,
              icon: const Icon(Icons.campaign_rounded),
              label: const Text('Создать свой канал'),
            ),
          ),
        ),
        Expanded(child: _buildChannelsList()),
      ],
    );
  }

  Widget _buildChannelsList() {
    if (_loadingChannels && _channels.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_channelsError != null && _channels.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 30),
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Не удалось загрузить каналы',
            message: _channelsError,
            action: FilledButton(
              onPressed: () => _loadChannels(_channelSearch.text),
              child: const Text('Повторить'),
            ),
          ),
        ],
      );
    }
    if (_channels.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 30),
          EmptyState(
            icon: Icons.campaign_outlined,
            title: 'Каналов пока нет',
            message: 'Создайте первый канал и публикуйте посты.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _channels.length,
      itemBuilder: (context, index) {
        final channel = _channels[index];
        final busy = _subscribingId == channel.id;
        final isOwner = channel.ownerId != null &&
            channel.ownerId == context.read<AppState>().session.userId;
        return ListTile(
          onTap: () => Navigator.of(context).pop(channel),
          leading: AppAvatar(
            name: channel.title,
            imageUrl: context.read<ApiClient>().mediaUrl(channel.avatarUrl),
            size: 48,
          ),
          title: Text(
            channel.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            channel.membersCount != null
                ? subscribersLabel(channel.membersCount!)
                : 'Канал',
            style: TextStyle(
              fontSize: 12.5,
              color: AppTheme.subtleText(context),
            ),
          ),
          trailing: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : IconButton(
                  tooltip: isOwner
                      ? 'Ваш канал'
                      : (channel.isSubscribed
                          ? 'Отписаться'
                          : 'Подписаться'),
                  onPressed: isOwner || busy
                      ? null
                      : () => _toggleSubscription(channel),
                  icon: Icon(
                    channel.isSubscribed
                        ? Icons.check_circle_rounded
                        : Icons.add_circle_outline_rounded,
                    color: channel.isSubscribed
                        ? Theme.of(context).colorScheme.primary
                        : AppTheme.subtleText(context),
                  ),
                ),
        );
      },
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search_rounded),
        ),
      ),
    );
  }
}

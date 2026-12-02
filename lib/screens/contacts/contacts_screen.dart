import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/user.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/person_tile.dart';
import '../chats/chat_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => ContactsScreenState();
}

class ContactsScreenState extends State<ContactsScreen> {
  List<User> _contacts = <User>[];
  bool _loading = true;
  String? _error;
  String _query = '';
  int? _openingId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = _contacts.isEmpty;
      _error = null;
    });
    try {
      final contacts = await context.read<ApiClient>().getContacts();
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить контакты';
        _loading = false;
      });
    }
  }

  Future<void> _addContact() async {
    final formKey = GlobalKey<FormState>();
    final controller = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Добавить в контакты'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: 'username без @',
              prefixIcon: Icon(Icons.alternate_email_rounded),
            ),
            validator: (value) => validateUsername(value),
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
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    if (username == null || username.isEmpty || !mounted) return;

    try {
      await context.read<ApiClient>().addContact(username);
      await refresh();
      if (!mounted) return;
      showAppSnack(context, 'Контакт добавлен');
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _openChat(User user) async {
    if (_openingId != null) return;
    setState(() => _openingId = user.id);
    try {
      final chat = await context
          .read<ApiClient>()
          .createChat(user.usernameWithoutAt);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(chatId: chat.id, initialChat: chat),
        ),
      );
      if (!mounted) return;
      context.read<AppState>().refreshChats(immediate: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final query = _query.trim().toLowerCase();
    final contacts = query.isEmpty
        ? _contacts
        : _contacts
            .where((user) =>
                user.nickname.toLowerCase().contains(query) ||
                user.username.toLowerCase().contains(query))
            .toList();

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Контакты'),
        actions: [
          IconButton(
            tooltip: 'Добавить контакт',
            onPressed: _addContact,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Поиск по контактам',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => setState(() => _query = ''),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: refresh,
              child: _buildBody(appState, contacts),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppState appState, List<User> contacts) {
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
            title: 'Не удалось загрузить контакты',
            message: _error,
            action: FilledButton.icon(
              onPressed: refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Повторить'),
            ),
          ),
        ],
      );
    }
    if (contacts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: _query.isEmpty
                ? Icons.people_outline_rounded
                : Icons.search_off_rounded,
            title: _query.isEmpty ? 'Контактов пока нет' : 'Ничего не найдено',
            message: _query.isEmpty
                ? 'Добавьте человека по username, чтобы быстро найти его.'
                : 'Попробуйте изменить запрос.',
            action: _query.isEmpty
                ? FilledButton.icon(
                    onPressed: _addContact,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Добавить контакт'),
                  )
                : null,
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: contacts.length,
      itemBuilder: (context, index) {
        final user = contacts[index];
        return PersonTile(
          name: user.nickname,
          subtitle: '@${user.usernameWithoutAt}',
          imageUrl: context.read<ApiClient>().mediaUrl(user.avatarUrl),
          online: appState.isOnline(user.id),
          showOnline: true,
          trailing: _openingId == user.id
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.subtleText(context),
                ),
          onTap: () => _openChat(user),
        );
      },
    );
  }
}

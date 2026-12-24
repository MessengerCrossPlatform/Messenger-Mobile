import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/image_picker_helper.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/thin_divider.dart';
import 'channel_members_screen.dart';

/// Информация о канале: название, аватар, подписчики и подписка.
///
/// Владелец может менять название и аватар, остальные — подписываться
/// и отписываться. Канал остаётся доступным для чтения даже без подписки.
class ChannelInfoScreen extends StatefulWidget {
  final Chat chat;

  const ChannelInfoScreen({super.key, required this.chat});

  @override
  State<ChannelInfoScreen> createState() => _ChannelInfoScreenState();
}

class _ChannelInfoScreenState extends State<ChannelInfoScreen> {
  late Chat _chat;
  late final TextEditingController _nameController;

  bool _loading = true;
  bool _savingName = false;
  bool _uploadingAvatar = false;
  bool _subscribing = false;
  String? _error;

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final chat = await _api.getChannel(_chat.id);
      if (!mounted) return;
      setState(() {
        _chat = chat;
        _nameController.text = chat.title;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    final error = validateChatName(name, 'канала');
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
      showAppSnack(context, 'Аватар канала обновлён');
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

  Future<void> _deleteChannel() async {
    final ok = await confirmAction(
      context,
      title: 'Удалить канал?',
      message: 'Канал, публикации и список подписчиков будут удалены без возможности восстановления.',
      confirmLabel: 'Удалить канал',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await _api.deleteChannel(_chat.id);
      if (!mounted) return;
      _app.removeChatLocal(_chat.id);
      _app.refreshChats(immediate: true);
      Navigator.of(context).pop(true);
      showAppSnack(context, 'Канал удалён');
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _toggleSubscription() async {
    if (_subscribing) return;
    setState(() => _subscribing = true);
    try {
      final updated = _chat.isSubscribed
          ? await _api.unsubscribeChannel(_chat.id)
          : await _api.subscribeChannel(_chat.id);
      if (!mounted) return;
      setState(() {
        _chat = updated;
        _subscribing = false;
      });
      if (updated.isSubscribed) {
        _app.updateChatLocal(updated);
      } else {
        _app.removeChatLocal(updated.id);
      }
      _app.refreshChats();
      showAppSnack(
        context,
        updated.isSubscribed ? 'Вы подписались' : 'Вы отписались',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _subscribing = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Информация о канале')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: [
            const SizedBox(height: 8),
            Center(
              child: GestureDetector(
                onTap: _isOwner && !_uploadingAvatar ? _uploadAvatar : null,
                child: Stack(
                  children: [
                    AppAvatar(
                      name: _chat.title,
                      imageUrl: _api.mediaUrl(_chat.avatarUrl),
                      size: 104,
                    ),
                    if (_isOwner)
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
                              color:
                                  Theme.of(context).scaffoldBackgroundColor,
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
            if (_isOwner)
              Row(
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
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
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
              )
            else
              Text(
                _chat.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                _loading
                    ? 'Загрузка…'
                    : (_chat.membersCount != null
                        ? subscribersLabel(_chat.membersCount!)
                        : 'Канал'),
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
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  const _InfoRow(
                    icon: Icons.campaign_outlined,
                    label: 'Тип',
                    value: 'Публичный канал',
                  ),
                  const ThinDivider(),
                  _InfoRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Владелец',
                    value: _isOwner
                        ? 'Вы'
                        : (_chat.ownerId == null
                            ? 'Неизвестно'
                            : 'Пользователь #${_chat.ownerId}'),
                  ),
                  const ThinDivider(),
                  _InfoRow(
                    icon: Icons.visibility_outlined,
                    label: 'Публикации',
                    value: _isOwner
                        ? 'Вы можете публиковать посты'
                        : 'Публиковать посты может только владелец',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (!_isOwner)
              FilledButton.icon(
                onPressed: _subscribing ? null : _toggleSubscription,
                icon: _subscribing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _chat.isSubscribed
                            ? Icons.notifications_off_outlined
                            : Icons.notifications_active_outlined,
                      ),
                label: Text(
                  _chat.isSubscribed ? 'Отписаться от канала' : 'Подписаться',
                ),
              )
            else ...[
              OutlinedButton.icon(
                onPressed: _uploadAvatar,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Изменить аватар канала'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChannelMembersScreen(chat: _chat),
                    ),
                  );
                  if (mounted) _refresh();
                },
                icon: const Icon(Icons.people_outline_rounded),
                label: const Text('Управление подписчиками'),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _deleteChannel,
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Удалить канал'),
              ),
            ],
            if (!_isOwner) ...[
              const SizedBox(height: 10),
              Text(
                _chat.isSubscribed
                    ? 'Вы получаете новые посты канала в списке чатов.'
                    : 'Канал доступен для чтения и без подписки.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.4, color: subtle),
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

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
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
                  style: const TextStyle(fontSize: 14.5, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

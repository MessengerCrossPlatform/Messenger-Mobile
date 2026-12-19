import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/image_picker_helper.dart';
import '../../core/push_service.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/saved_account.dart';
import '../../models/user.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/thin_divider.dart';
import '../auth/auth_screen.dart';
import 'chat_settings_screen.dart';
import 'customization_screen.dart';
import 'delete_account_screen.dart';
import 'design_settings_screen.dart';
import 'edit_profile_screen.dart';
import 'scale_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => SettingsScreenState();
}

class SettingsScreenState extends State<SettingsScreen> {
  User? _me;
  bool _loading = true;
  bool _uploadingAvatar = false;
  String? _error;

  Session get _session => context.read<Session>();
  ApiClient get _api => context.read<ApiClient>();
  PushService get _push => context.read<PushService>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      refresh();
    });
  }

  Future<void> refresh() async {
    if (!mounted) return;
    try {
      final me = await _api.getMe();
      if (!mounted) return;
      await _session.setIdentity(
        username: me.username,
        nickname: me.nickname,
      );
      await _session.setAvatar(me.avatarUrl);
      if (!mounted) return;
      setState(() {
        _me = me;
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

  Future<void> _uploadAvatar() async {
    if (_uploadingAvatar) return;
    try {
      final file = await pickImageForUpload();
      if (file == null || !mounted) return;

      setState(() => _uploadingAvatar = true);
      final me = await _api.uploadAvatar(file);
      await _session.setAvatar(me.avatarUrl);
      if (!mounted) return;
      setState(() {
        _me = me;
        _uploadingAvatar = false;
      });
      showAppSnack(context, 'Аватар обновлён');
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

  Future<void> _openEditProfile() async {
    final me = _me;
    if (me == null) return;
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: me)),
    );
    if (!mounted || updated != true) return;
    await refresh();
  }

  Future<void> _openDesign() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const DesignSettingsScreen()),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openCustomization() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CustomizationScreen()),
    );
  }

  Future<void> _logout() async {
    final ok = await confirmAction(
      context,
      title: 'Выйти из аккаунта?',
      message: 'Аккаунт останется в списке на этом устройстве — '
          'вернуться в него можно одним нажатием.',
      confirmLabel: 'Выйти',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _push.unregisterCurrent();
    await _session.clear();
  }

  Future<void> _addAccount() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AuthScreen(addAccount: true)),
    );
  }

  Future<void> _switchAccount(SavedAccount account) async {
    final session = context.read<Session>();
    if (session.isActiveAccount(account)) return;

    // Токен протух — открываем экран входа с подставленным логином.
    if (account.isTokenExpired) {
      showAppSnack(
        context,
        'Сессия истекла — введите пароль, чтобы войти снова',
        error: true,
      );
      await _addAccountFor(account);
      return;
    }

    final switched = await session.switchAccount(account.id);
    if (!mounted) return;
    if (!switched) {
      showAppSnack(context, 'Не удалось открыть аккаунт', error: true);
    }
  }

  Future<void> _addAccountFor(SavedAccount account) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AuthScreen(
          addAccount: true,
          initialUsername: account.usernameWithoutAt,
        ),
      ),
    );
  }

  Future<void> _removeSavedAccount(SavedAccount account) async {
    final username = account.usernameWithoutAt;
    final ok = await confirmAction(
      context,
      title: 'Убрать аккаунт с устройства?',
      message: username.isEmpty
          ? 'Аккаунт останется на сервере — войти в него можно будет по паролю.'
          : 'Аккаунт @$username останется на сервере. Войти в него можно будет по паролю.',
      confirmLabel: 'Убрать',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await context.read<Session>().removeSavedAccount(account.id);
  }

  Widget _buildAccountTile(
    SavedAccount account,
    Session session,
    ApiClient api,
    ColorScheme scheme,
    Color subtle,
  ) {
    final active = session.isActiveAccount(account);
    final expired = !active && account.isTokenExpired;
    final name = account.displayName.trim().isEmpty
        ? '?'
        : account.displayName.trim();
    final username = account.usernameWithoutAt;
    final subtitle = username.isEmpty
        ? (expired ? 'Сессия истекла' : '')
        : expired
            ? '@$username · сессия истекла'
            : '@$username';

    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      leading: AppAvatar(
        name: name,
        imageUrl: api.mediaUrlForBase(account.baseUrl, account.avatarUrl),
        size: 42,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (active) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Активный',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: expired ? scheme.error : subtle,
              ),
            ),
      trailing: active
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Убрать с устройства',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _removeSavedAccount(account),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: subtle,
                  ),
                ),
                Icon(
                  expired
                      ? Icons.lock_clock_rounded
                      : Icons.chevron_right_rounded,
                  size: 20,
                  color: subtle,
                ),
              ],
            ),
      onTap: active ? null : () => _switchAccount(account),
    );
  }

  Future<void> _deleteAccount() async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const DeleteAccountScreen()),
    );
    if (!mounted || deleted != true) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final api = context.read<ApiClient>();
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final me = _me;
    final accounts = session.savedAccounts;
    final name = me?.nickname ?? session.nickname;
    final username = me?.usernameWithoutAt ?? session.username;
    final avatar = me?.avatarUrl ?? session.avatarUrl;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Настройки'),
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: scheme.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 18,
                      color: scheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: scheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: refresh,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _uploadingAvatar ? null : _uploadAvatar,
                    child: Stack(
                      children: [
                        AppAvatar(
                          name: name.isEmpty ? '?' : name,
                          imageUrl: _api.mediaUrl(avatar),
                          size: 92,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 31,
                            height: 31,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppTheme.surfaceCard(context),
                                width: 2.5,
                              ),
                            ),
                            child: _uploadingAvatar
                                ? Padding(
                                    padding: const EdgeInsets.all(7),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: scheme.onPrimary,
                                    ),
                                  )
                                : Icon(
                                    Icons.photo_camera_rounded,
                                    size: 15,
                                    color: scheme.onPrimary,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    name.isEmpty ? 'Без имени' : name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (username.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      '@${username.startsWith('@') ? username.substring(1) : username}',
                      style: TextStyle(fontSize: 13, color: subtle),
                    ),
                  ],
                  if (me?.createdAt != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      'В Messenger с ${formatBirthDate(me!.createdAt!)}',
                      style: TextStyle(fontSize: 11.5, color: subtle),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _loading ? null : _openEditProfile,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Редактировать профиль'),
                    ),
                  ),
                ],
              ),
            ),
            if (_loading) ...[
              const SizedBox(height: 18),
              const Center(child: CircularProgressIndicator()),
            ],
            const SizedBox(height: 22),
            const _SectionTitle('Профиль'),
            const SizedBox(height: 6),
            _SettingsCard(
              child: Column(
                children: [
                  _ValueRow(
                    icon: Icons.alternate_email_rounded,
                    label: 'Имя пользователя',
                    value: username.isEmpty
                        ? 'Не указано'
                        : '@${username.startsWith('@') ? username.substring(1) : username}',
                  ),
                  const ThinDivider(),
                  _ValueRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Имя',
                    value: name.isEmpty ? 'Не указано' : name,
                  ),
                  const ThinDivider(),
                  _ValueRow(
                    icon: Icons.info_outline_rounded,
                    label: 'О себе',
                    value: (me?.bio?.trim().isNotEmpty ?? false)
                        ? me!.bio!.trim()
                        : 'Не указано',
                  ),
                  const ThinDivider(),
                  _ValueRow(
                    icon: Icons.cake_outlined,
                    label: 'Дата рождения',
                    value: me?.birthDate == null
                        ? 'Не указана'
                        : formatBirthDate(me!.birthDate!),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Мои аккаунты'),
            const SizedBox(height: 6),
            _SettingsCard(
              child: Column(
                children: [
                  for (final account in accounts) ...[
                    _buildAccountTile(account, session, api, scheme, subtle),
                    const ThinDivider(),
                  ],
                  if (accounts.isEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Аккаунты, в которые вы входили на этом устройстве, '
                          'появятся здесь.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: subtle,
                          ),
                        ),
                      ),
                    ),
                    const ThinDivider(),
                  ],
                  ListTile(
                    leading: Icon(
                      Icons.person_add_alt_1_rounded,
                      color: scheme.primary,
                    ),
                    title: const Text(
                      'Добавить аккаунт',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Войти в другой аккаунт, не выходя из текущего',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _addAccount,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Оформление'),
            const SizedBox(height: 6),
            _SettingsCard(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.palette_outlined,
                      color: scheme.primary,
                    ),
                    title: const Text(
                      'Дизайн',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      session.design.name,
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _openDesign,
                  ),
                  const ThinDivider(),
                  ListTile(
                    leading: Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: scheme.primary,
                    ),
                    title: const Text(
                      'Настройки чатов',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Тема, обои и компактный список',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ChatSettingsScreen(),
                      ),
                    ),
                  ),
                  const ThinDivider(),
                  ListTile(
                    leading: Icon(
                      Icons.tune_rounded,
                      color: scheme.primary,
                    ),
                    title: const Text(
                      'Кастомизация',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Порядок кнопок навигации',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _openCustomization,
                  ),
                  const ThinDivider(),
                  ListTile(
                    leading: Icon(
                      Icons.zoom_out_map_rounded,
                      color: scheme.primary,
                    ),
                    title: const Text(
                      'Масштаб',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${session.uiScalePercent}%',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ScaleSettingsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Аккаунт'),
            const SizedBox(height: 6),
            _SettingsCard(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.logout_rounded, color: scheme.error),
                    title: Text(
                      'Выйти из аккаунта',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                    onTap: _logout,
                  ),
                  const ThinDivider(),
                  ListTile(
                    leading:
                        Icon(Icons.delete_forever_rounded, color: scheme.error),
                    title: Text(
                      'Удалить аккаунт',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                    subtitle: Text(
                      'Безвозвратно удалит профиль и переписку',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    onTap: _deleteAccount,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            Center(
              child: Text(
                'Messenger для Android и iOS',
                style: TextStyle(fontSize: 11.5, color: subtle),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final Widget child;

  const _SettingsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class _ValueRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ValueRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final empty = value == 'Не указано' || value == 'Не указана';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12, color: subtle)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    color: empty ? subtle : null,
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

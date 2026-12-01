import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/image_picker_helper.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/user.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/thin_divider.dart';
import 'delete_account_screen.dart';
import 'edit_profile_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => SettingsScreenState();
}

class SettingsScreenState extends State<SettingsScreen> {
  User? _me;
  bool _loading = true;
  bool _uploadingAvatar = false;
  bool _uploadingWallpaper = false;
  bool _savingTheme = false;
  String? _error;

  Session get _session => context.read<Session>();
  ApiClient get _api => context.read<ApiClient>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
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

  Future<void> _uploadWallpaper() async {
    if (_uploadingWallpaper) return;
    try {
      final file = await pickImageForUpload(
        maxBytes: 10 * 1024 * 1024,
        maxWidth: 3000,
        quality: 90,
      );
      if (file == null || !mounted) return;

      setState(() => _uploadingWallpaper = true);
      final url = await _api.uploadWallpaper(file);
      await _session.setWallpaper(url);
      if (!mounted) return;
      setState(() => _uploadingWallpaper = false);
      showAppSnack(context, 'Обои обновлены');
    } on ImagePickException catch (error) {
      if (!mounted) return;
      setState(() => _uploadingWallpaper = false);
      showAppSnack(context, error.message, error: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _uploadingWallpaper = false);
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _removeWallpaper() async {
    await _session.setWallpaper(null);
    if (!mounted) return;
    showAppSnack(context, 'Обои убраны');
  }

  Future<void> _setTheme(String theme) async {
    if (_savingTheme || _session.theme == theme) return;
    setState(() => _savingTheme = true);
    await _session.setTheme(theme);
    try {
      await _api.updateMe({'theme': theme});
    } catch (_) {
      // Тема уже применена локально; сервер догонит при следующем сохранении.
    }
    if (!mounted) return;
    setState(() => _savingTheme = false);
  }

  Future<void> _editServer() async {
    final controller = TextEditingController(text: _session.baseUrl);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Адрес сервера'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'http://92.63.97.79:8000',
            prefixIcon: Icon(Icons.dns_outlined),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;

    final value = result.trim();
    if (value.isEmpty) return;
    final normalized =
        value.startsWith('http://') || value.startsWith('https://')
            ? value
            : 'http://$value';
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      showAppSnack(context, 'Некорректный адрес сервера', error: true);
      return;
    }

    await _session.setBaseUrl(value);
    if (!mounted) return;
    setState(() {});
    context.read<AppState>().refreshAll();
    showAppSnack(context, 'Адрес сервера сохранён');
  }

  Future<void> _checkServer() async {
    final ok = await _api.ping();
    if (!mounted) return;
    showAppSnack(
      context,
      ok ? 'Сервер доступен' : 'Сервер не отвечает по адресу ${_session.baseUrl}',
      error: !ok,
    );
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

  Future<void> _logout() async {
    final ok = await confirmAction(
      context,
      title: 'Выйти из аккаунта?',
      message: 'История чатов останется на сервере — войти можно снова.',
      confirmLabel: 'Выйти',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _session.clear();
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
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final me = _me;
    final name = me?.nickname ?? session.nickname;
    final username = me?.usernameWithoutAt ?? session.username;
    final avatar = me?.avatarUrl ?? session.avatarUrl;
    final wallpaper = _api.mediaUrl(session.wallpaperUrl);

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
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
                                ? const Padding(
                                    padding: EdgeInsets.all(7),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.photo_camera_rounded,
                                    size: 15,
                                    color: Colors.white,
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
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
              ),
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
            const _SectionTitle('Настройки чатов'),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Тема интерфейса',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Применяется сразу ко всем экранам.',
                    style: TextStyle(fontSize: 12, color: subtle),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ThemeOption(
                          label: 'Светлая',
                          icon: Icons.light_mode_rounded,
                          selected: session.isLightTheme,
                          onTap: () => _setTheme('light'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ThemeOption(
                          label: 'Тёмная',
                          icon: Icons.dark_mode_rounded,
                          selected: session.isLightTheme == false,
                          onTap: () => _setTheme('dark'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Обои чата',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Фон области сообщений. Файл хранится на сервере.',
                    style: TextStyle(fontSize: 12, color: subtle),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: wallpaper == null
                          ? Container(
                              color: AppTheme.inputFill(context),
                              alignment: Alignment.center,
                              child: Text(
                                'Обои не выбраны',
                                style: TextStyle(fontSize: 12.5, color: subtle),
                              ),
                            )
                          : Image.network(
                              wallpaper,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: AppTheme.inputFill(context),
                                alignment: Alignment.center,
                                child: Text(
                                  'Не удалось загрузить обои',
                                  style:
                                      TextStyle(fontSize: 12.5, color: subtle),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed:
                              _uploadingWallpaper ? null : _uploadWallpaper,
                          icon: _uploadingWallpaper
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.wallpaper_rounded, size: 19),
                          label: const Text('Загрузить'),
                        ),
                      ),
                      if (wallpaper != null) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _removeWallpaper,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            label: const Text('Убрать'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Сервер'),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.dns_outlined, color: scheme.primary),
                    title: const Text(
                      'Адрес сервера',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      session.baseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: TextButton(
                      onPressed: _editServer,
                      child: const Text('Изменить'),
                    ),
                  ),
                  const ThinDivider(),
                  ListTile(
                    leading:
                        Icon(Icons.wifi_tethering_rounded, color: scheme.primary),
                    title: const Text(
                      'Проверить соединение',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Тот же сервер и та же база, что у веб-версии',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _checkServer,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Аккаунт'),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
              ),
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

class _ThemeOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: 0.14)
              : AppTheme.inputFill(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? scheme.primary
                : (AppTheme.isDark(context)
                    ? Colors.white.withValues(alpha: 0.07)
                    : const Color(0xFFE4E7EF)),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? scheme.primary : AppTheme.subtleText(context),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color:
                    selected ? scheme.primary : AppTheme.subtleText(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

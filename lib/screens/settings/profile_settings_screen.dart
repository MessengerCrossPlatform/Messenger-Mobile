import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/user.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/thin_divider.dart';
import 'edit_profile_screen.dart';

class ProfileSettingsScreen extends StatefulWidget {
  final User user;
  final Future<void> Function() onChangePassword;
  final Future<void> Function() onLogout;
  final Future<void> Function() onDeleteAccount;

  const ProfileSettingsScreen({
    super.key,
    required this.user,
    required this.onChangePassword,
    required this.onLogout,
    required this.onDeleteAccount,
  });

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  late User _user;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
  }

  Future<void> _editProfile() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: _user)),
    );
    if (!mounted) return;
    try {
      final updated = await context.read<ApiClient>().getMe();
      await context.read<Session>().setIdentity(
        username: updated.username,
        nickname: updated.nickname,
      );
      await context.read<Session>().setAvatar(updated.avatarUrl);
      if (mounted) setState(() => _user = updated);
    } on ApiException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final username = _user.usernameWithoutAt;

    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Профиль')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _ProfileCard(
            child: Column(
              children: [
                _ProfileValue(
                  icon: Icons.alternate_email_rounded,
                  label: 'Имя пользователя',
                  value: username.isEmpty ? 'Не указано' : '@$username',
                ),
                const ThinDivider(),
                _ProfileValue(
                  icon: Icons.person_outline_rounded,
                  label: 'Полное имя',
                  value: _user.nickname.isEmpty ? 'Не указано' : _user.nickname,
                ),
                const ThinDivider(),
                _ProfileValue(
                  icon: Icons.info_outline_rounded,
                  label: 'О себе',
                  value: _user.bio?.trim().isNotEmpty == true
                      ? _user.bio!.trim()
                      : 'Не указано',
                ),
                const ThinDivider(),
                _ProfileValue(
                  icon: Icons.cake_outlined,
                  label: 'Дата рождения',
                  value: _user.birthDate == null
                      ? 'Не указана'
                      : formatBirthDate(_user.birthDate!),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _ProfileCard(
            child: ListTile(
              leading: Icon(Icons.edit_outlined, color: scheme.primary),
              title: const Text(
                'Редактировать профиль',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _editProfile,
            ),
          ),
          const SizedBox(height: 18),
          _ProfileCard(
            child: ListTile(
              leading: Icon(Icons.lock_reset_rounded, color: scheme.primary),
              title: const Text(
                'Изменить пароль',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: widget.onChangePassword,
            ),
          ),
          const SizedBox(height: 18),
          _ProfileCard(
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
                  onTap: widget.onLogout,
                ),
                const ThinDivider(),
                ListTile(
                  leading: Icon(Icons.delete_forever_rounded, color: scheme.error),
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
                  onTap: widget.onDeleteAccount,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final Widget child;
  const _ProfileCard({required this.child});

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

class _ProfileValue extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ProfileValue({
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
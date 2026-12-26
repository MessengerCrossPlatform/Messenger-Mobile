import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/image_picker_helper.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/user.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';

class EditProfileScreen extends StatefulWidget {
  final User user;

  const EditProfileScreen({super.key, required this.user});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _username;
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _bio;

  DateTime? _birthDate;
  bool _saving = false;
  bool _uploadingAvatar = false;
  late String? _avatarUrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _username = TextEditingController(text: widget.user.usernameWithoutAt);
    final nameParts = widget.user.nickname.trim().split(RegExp(r'\s+'));
    _firstName = TextEditingController(
      text: nameParts.isEmpty ? '' : nameParts.first,
    );
    _lastName = TextEditingController(
      text: nameParts.length < 2 ? '' : nameParts.skip(1).join(' '),
    );
    _bio = TextEditingController(text: widget.user.bio ?? '');
    _birthDate = widget.user.birthDate;
    _avatarUrl = widget.user.avatarUrl;
  }

  @override
  void dispose() {
    _username.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _bio.dispose();
    super.dispose();
  }

  String _dateToApi(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final initial = _birthDate ?? DateTime(now.year - 18, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: 'Дата рождения',
      cancelText: 'Отмена',
      confirmText: 'Готово',
    );
    if (picked == null || !mounted) return;
    setState(() => _birthDate = picked);
  }

  Future<void> _uploadAvatar() async {
    if (_uploadingAvatar || _saving) return;
    try {
      final file = await pickImageForUpload();
      if (file == null || !mounted) return;

      setState(() => _uploadingAvatar = true);
      final updated = await context.read<ApiClient>().uploadAvatar(file);
      await context.read<Session>().setAvatar(updated.avatarUrl);
      if (!mounted) return;
      setState(() {
        _avatarUrl = updated.avatarUrl;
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

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (_formKey.currentState?.validate() != true) return;

    final fullName = [_firstName.text.trim(), _lastName.text.trim()]
        .where((part) => part.isNotEmpty)
        .join(' ');
    if (fullName.isEmpty) {
      setState(() => _error = 'Введите имя');
      return;
    }
    if (fullName.contains('@')) {
      setState(() => _error = 'Имя и фамилия не должны содержать символ @');
      return;
    }
    if (fullName.length > 30) {
      setState(() => _error = 'Имя и фамилия вместе не могут быть длиннее 30 символов');
      return;
    }

    final bio = _bio.text.trim();
    if (bio.length > 150) {
      setState(() => _error = 'О себе не может быть длиннее 150 символов');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final api = context.read<ApiClient>();
    final session = context.read<Session>();

    try {
      final updated = await api.updateMe({
        'username': _username.text.trim(),
        'nickname': fullName,
        'bio': bio,
        'birth_date': _birthDate == null ? null : _dateToApi(_birthDate!),
      });
      await session.setIdentity(
        username: updated.username,
        nickname: updated.nickname,
      );
      await session.setAvatar(updated.avatarUrl);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Не удалось сохранить профиль';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    final scheme = Theme.of(context).colorScheme;
    final api = context.read<ApiClient>();

    return Scaffold(
      appBar: AppBar(title: const Text('Редактировать профиль')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AppAvatar(
                    name: _firstName.text.trim().isEmpty
                        ? widget.user.nickname
                        : _firstName.text.trim(),
                    imageUrl: api.mediaUrl(_avatarUrl),
                    size: 92,
                  ),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Material(
                      color: scheme.primary,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Изменить фотографию',
                        onPressed: _saving || _uploadingAvatar
                            ? null
                            : _uploadAvatar,
                        color: scheme.onPrimary,
                        icon: _uploadingAvatar
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.photo_camera_rounded, size: 19),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Нажмите на значок камеры, чтобы изменить фото',
                style: TextStyle(fontSize: 11.5, color: subtle),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Имя пользователя',
              style: TextStyle(fontSize: 12.5, color: subtle),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _username,
              enabled: !_saving,
              autocorrect: false,
              maxLength: 30,
              decoration: const InputDecoration(
                prefixText: '@',
                hintText: 'username',
                counterText: '',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              validator: (value) => validateUsername(value),
            ),
            const SizedBox(height: 16),
            Text('Имя', style: TextStyle(fontSize: 12.5, color: subtle)),
            const SizedBox(height: 6),
            TextFormField(
              controller: _firstName,
              enabled: !_saving,
              maxLength: 30,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Обязательное имя',
                counterText: '',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Введите имя'
                  : value.trim().contains('@')
                      ? 'Имя не должно содержать символ @'
                      : null,
            ),
            const SizedBox(height: 16),
            Text('Фамилия (необязательно)', style: TextStyle(fontSize: 12.5, color: subtle)),
            const SizedBox(height: 6),
            TextFormField(
              controller: _lastName,
              enabled: !_saving,
              maxLength: 30,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Фамилия',
                counterText: '',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (value) => value != null && value.trim().contains('@')
                  ? 'Фамилия не должна содержать символ @'
                  : null,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('О себе', style: TextStyle(fontSize: 12.5, color: subtle)),
                const Spacer(),
                Text(
                  '${_bio.text.length}/150',
                  style: TextStyle(fontSize: 11, color: subtle),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _bio,
              enabled: !_saving,
              maxLines: 4,
              maxLength: 150,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Пара слов о себе',
                counterText: '',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            Text('Дата рождения', style: TextStyle(fontSize: 12.5, color: subtle)),
            const SizedBox(height: 6),
            InkWell(
              onTap: _saving ? null : _pickBirthDate,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                decoration: BoxDecoration(
                  color: AppTheme.inputFill(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.cake_outlined, size: 20, color: subtle),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _birthDate == null
                            ? 'Не указана'
                            : formatBirthDate(_birthDate!),
                        style: TextStyle(
                          fontSize: 14.5,
                          color: _birthDate == null ? subtle : null,
                        ),
                      ),
                    ),
                    if (_birthDate != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Убрать дату',
                        onPressed: _saving
                            ? null
                            : () => setState(() => _birthDate = null),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                    else
                      Icon(Icons.chevron_right_rounded, color: subtle),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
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
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Сохранить изменения'),
            ),
            const SizedBox(height: 12),
            Text(
              'Имя пользователя можно менять — вход по паролю останется прежним.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, height: 1.4, color: subtle),
            ),
          ],
        ),
      ),
    );
  }
}

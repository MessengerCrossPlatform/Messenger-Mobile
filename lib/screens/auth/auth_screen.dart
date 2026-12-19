import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/saved_account.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/empty_state.dart';

class AuthScreen extends StatefulWidget {
  /// Экран открыт поверх приложения, чтобы добавить ещё один аккаунт:
  /// текущая сессия остаётся активной до успешного входа.
  final bool addAccount;

  /// Логин, подставленный в форму заранее (например, у аккаунта истёк токен).
  final String? initialUsername;

  const AuthScreen({
    super.key,
    this.addAccount = false,
    this.initialUsername,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();

  bool _isLogin = true;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUsername?.trim() ?? '';
    if (initial.isNotEmpty) {
      _username.text = initial.startsWith('@') ? initial.substring(1) : initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _passwordFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _setMode(bool login) {
    if (_isLogin == login) return;
    setState(() {
      _isLogin = login;
      _error = null;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final username = _username.text.trim();
    final usernameError = validateUsername(username);
    if (usernameError != null) {
      setState(() => _error = usernameError);
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = 'Введите пароль');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final api = context.read<ApiClient>();
    final session = context.read<Session>();

    try {
      if (_isLogin) {
        final data = await api.login(username, _password.text);
        await session.saveLogin(data);
        if (widget.addAccount && mounted) {
          // Возвращаемся к приложению: домашний экран уже перестроен
          // под новый активный аккаунт.
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
        return;
      }

      await api.register(username, _password.text);
      if (!mounted) return;
      setState(() {
        _isLogin = true;
        _password.clear();
        _busy = false;
      });
      showAppSnack(context, 'Аккаунт создан. Теперь войдите.');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openSavedAccount(SavedAccount account) async {
    if (_busy) return;
    final session = context.read<Session>();
    if (session.isActiveAccount(account)) {
      if (widget.addAccount) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      return;
    }

    // Токен протух — не отправляем его на сервер, а сразу просим пароль.
    if (account.isTokenExpired) {
      _setMode(true);
      setState(() {
        _username.text = account.usernameWithoutAt;
        _password.clear();
        _error = null;
      });
      _passwordFocus.requestFocus();
      showAppSnack(
        context,
        'Сессия истекла — введите пароль, чтобы войти снова',
        error: true,
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final switched = await session.switchAccount(account.id);
    if (!mounted) return;
    if (!switched) {
      setState(() {
        _busy = false;
        _error = 'Не удалось открыть аккаунт';
      });
      return;
    }
    if (widget.addAccount) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setState(() => _busy = false);
    }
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

  Widget _buildAccountsSection(
    List<SavedAccount> accounts,
    Session session,
    ApiClient api,
    bool dark,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFE4E1F2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.06),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              widget.addAccount ? 'Мои аккаунты' : 'Сохранённые аккаунты',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          for (final account in accounts)
            _buildAccountTile(account, session, api),
        ],
      ),
    );
  }

  Widget _buildAccountTile(
    SavedAccount account,
    Session session,
    ApiClient api,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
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

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppTheme.inputFill(context),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _busy ? null : () => _openSavedAccount(account),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
            child: Row(
              children: [
                AppAvatar(
                  name: name,
                  imageUrl: api.mediaUrlForBase(account.baseUrl, account.avatarUrl),
                  size: 42,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: expired ? scheme.error : subtle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (active)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Активный',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  )
                else
                  PopupMenuButton<String>(
                    tooltip: 'Действия с аккаунтом',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: subtle,
                    ),
                    onSelected: (_) => _removeSavedAccount(account),
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        value: 'remove',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: scheme.error,
                            ),
                            const SizedBox(width: 10),
                            const Text('Убрать с устройства'),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editServer() async {
    final session = context.read<Session>();
    final controller = TextEditingController(text: session.baseUrl);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Адрес сервера'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'http://92.63.97.79:8000',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Для Android-эмулятора локальный сервер доступен по адресу '
              'http://10.0.2.2:8000.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppTheme.subtleText(context),
              ),
            ),
          ],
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

    await session.setBaseUrl(value);
    if (!mounted) return;
    setState(() {});
    showAppSnack(context, 'Адрес сервера сохранён');
  }

  Future<void> _checkServer() async {
    final api = context.read<ApiClient>();
    final ok = await api.ping();
    if (!mounted) return;
    showAppSnack(
      context,
      ok ? 'Сервер доступен' : 'Сервер не отвечает по адресу ${api.session.baseUrl}',
      error: !ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final api = context.read<ApiClient>();
    final accounts = session.savedAccounts;
    final dark = AppTheme.isDark(context);
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);

    return Scaffold(
      appBar: widget.addAccount
          ? AppBar(title: const Text('Добавить аккаунт'))
          : null,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [
                          Color(0xFF0B0D13),
                          Color(0xFF171129),
                          Color(0xFF0B0D13),
                        ]
                      : const [
                          Color(0xFFF5F2FF),
                          Color(0xFFE9E3FF),
                          Color(0xFFF7F8FC),
                        ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -110,
            right: -80,
            child: _Glow(
              size: 300,
              color: scheme.primary.withValues(alpha: dark ? 0.35 : 0.20),
            ),
          ),
          Positioned(
            bottom: -140,
            left: -100,
            child: _Glow(
              size: 320,
              color: const Color(0xFF2F80ED)
                  .withValues(alpha: dark ? 0.22 : 0.14),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF8B7CFF), Color(0xFF5B4BD6)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.4),
                              blurRadius: 30,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.forum_rounded,
                          color: Colors.white,
                          size: 38,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Messenger',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: dark
                              ? Colors.white
                              : const Color(0xFF16131F),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Общайтесь где угодно',
                        style: TextStyle(fontSize: 14, color: subtle),
                      ),
                      if (accounts.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _buildAccountsSection(accounts, session, api, dark),
                        const SizedBox(height: 16),
                      ] else
                        const SizedBox(height: 28),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceCard(context),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: dark
                                ? Colors.white.withValues(alpha: 0.06)
                                : const Color(0xFFE4E1F2),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: dark ? 0.35 : 0.06,
                              ),
                              blurRadius: 40,
                              offset: const Offset(0, 18),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.addAccount) ...[
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 18,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Текущий аккаунт останется в списке — '
                                        'вернуться к нему можно в любой момент.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          height: 1.35,
                                          color: subtle,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            _ModeSwitch(
                              isLogin: _isLogin,
                              onChanged: _setMode,
                            ),
                            const SizedBox(height: 18),
                            TextField(
                              controller: _username,
                              enabled: !_busy,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              keyboardType: TextInputType.text,
                              decoration: const InputDecoration(
                                hintText: 'Имя пользователя',
                                prefixIcon: Icon(Icons.alternate_email_rounded),
                              ),
                              onSubmitted: (_) => _passwordFocus.requestFocus(),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _password,
                              focusNode: _passwordFocus,
                              enabled: !_busy,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              decoration: InputDecoration(
                                hintText: 'Пароль',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              onSubmitted: (_) => _submit(),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: scheme.error.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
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
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: _busy ? null : _submit,
                              child: _busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      _isLogin
                                          ? 'Войти'
                                          : 'Зарегистрироваться',
                                    ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _isLogin
                                  ? 'Вход по логину, без символа @'
                                  : 'Имя создастся автоматически из логина',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: subtle),
                            ),
                            const SizedBox(height: 14),
                            Divider(
                              color: dark
                                  ? Colors.white.withValues(alpha: 0.07)
                                  : const Color(0xFFE9E6F3),
                              height: 1,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.dns_outlined,
                                  size: 17,
                                  color: subtle,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    session.baseUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: subtle,
                                    ),
                                  ),
                                ),
                                // В режиме добавления адрес сервера не меняем:
                                // активный аккаунт привязан к текущему серверу.
                                if (!widget.addAccount) ...[
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Проверить соединение',
                                    onPressed: _checkServer,
                                    icon: Icon(
                                      Icons.wifi_tethering_rounded,
                                      size: 18,
                                      color: subtle,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _editServer,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: const Text('Изменить'),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Тот же сервер и та же база, что у веб-версии',
                        style: TextStyle(fontSize: 11.5, color: subtle),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  final bool isLogin;
  final ValueChanged<bool> onChanged;

  const _ModeSwitch({required this.isLogin, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);

    Widget tab(String label, bool login) {
      final selected = isLogin == login;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(login),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? scheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : subtle,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.inputFill(context),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          tab('Вход', true),
          tab('Регистрация', false),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;

  const _Glow({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/empty_state.dart';

/// Удаление аккаунта: пароль и точная контрольная фраза.
///
/// Сервер помечает аккаунт удалённым и инвалидирует токен, поэтому после
/// успеха сессия очищается и приложение возвращается ко входу.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  static const String _confirmPhrase = 'УДАЛИТЬ АККАУНТ';

  final TextEditingController _password = TextEditingController();
  final TextEditingController _phrase = TextEditingController();

  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _phrase.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    final password = _password.text;
    final phrase = _phrase.text.trim();
    if (password.isEmpty) {
      setState(() => _error = 'Введите пароль');
      return;
    }
    if (phrase != _confirmPhrase) {
      setState(() => _error = 'Напишите ровно: $_confirmPhrase');
      return;
    }

    final ok = await confirmAction(
      context,
      title: 'Удалить аккаунт навсегда?',
      message: 'Профиль, контакты и переписка будут удалены без возможности '
          'восстановления. Это действие нельзя отменить.',
      confirmLabel: 'Удалить навсегда',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    final api = context.read<ApiClient>();
    final session = context.read<Session>();

    try {
      await api.deleteAccount(password, phrase);
      await session.clear();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не удалось удалить аккаунт';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Удаление аккаунта')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.error.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.error.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: scheme.error,
                      size: 24,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      'Это действие необратимо',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.error,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Аккаунт будет помечен удалённым, активные сессии завершатся, '
                  'а профиль и переписка исчезнут. Восстановить данные после '
                  'этого нельзя.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppTheme.isDark(context)
                        ? const Color(0xFFE7C9C9)
                        : const Color(0xFF6B3434),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'Пароль',
            style: TextStyle(fontSize: 12.5, color: subtle),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: 'Текущий пароль',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Контрольная фраза',
            style: TextStyle(fontSize: 12.5, color: subtle),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _phrase,
            enabled: !_busy,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              hintText: _confirmPhrase,
              prefixIcon: Icon(Icons.text_fields_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Напишите ровно: $_confirmPhrase',
            style: TextStyle(fontSize: 11.5, color: subtle),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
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
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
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
                : const Text('Удалить аккаунт навсегда'),
          ),
          const SizedBox(height: 14),
          Text(
            'Если передумали — просто вернитесь назад.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: subtle),
          ),
        ],
      ),
    );
  }
}

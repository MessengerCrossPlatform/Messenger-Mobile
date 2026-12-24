import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/image_picker_helper.dart';
import '../../core/reactions.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/reaction_choice.dart';

class ChatSettingsScreen extends StatefulWidget {
  const ChatSettingsScreen({super.key});

  @override
  State<ChatSettingsScreen> createState() => _ChatSettingsScreenState();
}

class _ChatSettingsScreenState extends State<ChatSettingsScreen> {
  bool _uploadingWallpaper = false;

  ApiClient get _api => context.read<ApiClient>();
  Session get _session => context.read<Session>();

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
    if (_session.theme == theme) return;
    await _session.setTheme(theme);
    try {
      await _api.updateMe({'theme': theme});
    } catch (_) {
      // Тема уже применена локально; сервер догонит при следующем сохранении.
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final wallpaper = _api.mediaUrl(session.wallpaperUrl);
    final forced = session.design.forcedBrightness;
    final designBackground = session.currentDesignOptions['chatBackground'];
    final lightWallpaper = forced == null
        ? session.isLightTheme
        : designBackground != 'dark';
    final backgroundAsset = lightWallpaper ? 'bg-white.png' : 'bg.png';

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки чатов')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Тема интерфейса',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  forced == null
                      ? 'Применяется сразу ко всем экранам.'
                      : 'Дизайн «${session.design.name}» использует '
                            '${forced == Brightness.dark ? 'тёмную' : 'светлую'} '
                            'тему. Светлый или тёмный фон переписки можно выбрать в настройках дизайна.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: subtle),
                ),
                if (forced == null) ...[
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
                          selected: !session.isLightTheme,
                          onTap: () => _setTheme('dark'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Обои чата',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  'Фон области сообщений. Светлая или тёмная тема выбирает соответствующие стандартные обои. '
                  'Загруженные вами обои имеют приоритет.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: subtle),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: wallpaper == null
                        ? Image.asset(backgroundAsset, fit: BoxFit.cover)
                        : Image.network(
                            wallpaper,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Image.asset(
                              backgroundAsset,
                              fit: BoxFit.cover,
                            ),
                          ),
                  ),
                ),
                if (!lightWallpaper) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Затемнение обоев',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                      ),
                    ),
                    Text(
                      '${(session.wallpaperDim * 100).round()}%',
                      style: TextStyle(fontSize: 12, color: subtle),
                    ),
                  ],
                ),
                Slider(
                  value: session.wallpaperDim,
                  min: 0,
                  max: 0.8,
                  divisions: 16,
                  label: '${(session.wallpaperDim * 100).round()}%',
                  onChanged: session.setWallpaperDim,
                ),
                const SizedBox(height: 4),
                Text(
                  'Настройка применяется ко всем чатам и сохраняется на устройстве.',
                  style: TextStyle(fontSize: 11.5, height: 1.35, color: subtle),
                ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _uploadingWallpaper
                            ? null
                            : _uploadWallpaper,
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
          const SizedBox(height: 12),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Быстрая реакция',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  'Эмодзи, которое ставится двойным нажатием по сообщению. '
                  'Остальные реакции доступны из меню сообщения.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: subtle),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final emoji in reactionEmojis)
                      ReactionChoice(
                        emoji: emoji,
                        active: session.quickReaction == emoji,
                        onTap: () => session.setQuickReaction(emoji),
                        size: 42,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Список чатов',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  'Компактный режим показывает больше чатов на экране.',
                  style: TextStyle(fontSize: 12, color: subtle),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.view_agenda_outlined,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Компактный список',
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                    Switch(
                      value: session.compactChats,
                      onChanged: session.setCompactChats,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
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
                color: selected ? scheme.primary : AppTheme.subtleText(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

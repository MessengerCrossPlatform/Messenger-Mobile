import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';

class ScaleSettingsScreen extends StatelessWidget {
  const ScaleSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final subtle = AppTheme.subtleText(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Масштаб')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Масштаб интерфейса',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${session.uiScalePercent}%',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: session.uiScalePercent.toDouble(),
                  min: 85,
                  max: 150,
                  divisions: 13,
                  label: '${session.uiScalePercent}%',
                  onChanged: (value) => session.setUiScale(value.round()),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('85%', style: TextStyle(fontSize: 11, color: subtle)),
                    Text('150%', style: TextStyle(fontSize: 11, color: subtle)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Масштаб применяется сразу и сохраняется на этом устройстве. '
                  'Он увеличивает текст, элементы управления и сообщения.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: subtle),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: session.uiScalePercent == 100
                      ? null
                      : () => session.setUiScale(100),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Сбросить (100%)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Предпросмотр',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: subtle,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.chatBackground(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PreviewMessage(
                  text: 'Привет! Как дела?',
                  mine: false,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: _PreviewMessage(
                    text: 'Всё отлично, обновляю мессенджер 🙂',
                    mine: true,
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

class _PreviewMessage extends StatelessWidget {
  final String text;
  final bool mine;

  const _PreviewMessage({required this.text, required this.mine});

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.styleOf(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: mine ? style.bubbleMine : style.bubbleOther,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(style.bubbleRadius),
          topRight: Radius.circular(style.bubbleRadius),
          bottomLeft:
              Radius.circular(mine ? style.bubbleRadius : style.bubbleRadius * 0.3),
          bottomRight:
              Radius.circular(mine ? style.bubbleRadius * 0.3 : style.bubbleRadius),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          height: 1.35,
          color: mine ? style.bubbleMineText : style.bubbleOtherText,
        ),
      ),
    );
  }
}

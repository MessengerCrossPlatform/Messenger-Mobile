import 'package:flutter/material.dart';

import '../core/media_playback.dart';
import '../core/messenger_audio.dart';
import '../core/utils.dart';

class MusicMessagePlayer extends StatelessWidget {
  final String url;
  final String name;
  final int? size;
  final Color textColor;
  final Color secondaryColor;
  final Color accentColor;

  const MusicMessagePlayer({
    super.key,
    required this.url,
    required this.name,
    required this.size,
    required this.textColor,
    required this.secondaryColor,
    required this.accentColor,
  });

  Future<void> _toggle() async {
    final audio = MessengerAudio.instance;
    if (audio == null) return;
    await MediaPlayback.request(this, audio.pause);
    await audio.toggle(url, name, 'Музыка');
  }

  @override
  Widget build(BuildContext context) {
    final audio = MessengerAudio.instance;
    if (audio == null) return const SizedBox.shrink();
    return StreamBuilder(
      stream: audio.mediaItem,
      initialData: audio.mediaItem.value,
      builder: (context, mediaSnapshot) {
        final active = mediaSnapshot.data?.id == url;
        return StreamBuilder(
          stream: audio.playbackState,
          initialData: audio.playbackState.value,
          builder: (context, stateSnapshot) {
            final playing = active && (stateSnapshot.data?.playing ?? false);
            return Container(
              constraints: const BoxConstraints(minWidth: 210, maxWidth: 330),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: textColor.withValues(alpha: 0.055),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: textColor.withValues(alpha: 0.08)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(Icons.music_note_rounded, color: accentColor, size: 24),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(size == null ? 'Аудиофайл' : humanBytes(size!),
                          style: TextStyle(color: secondaryColor, fontSize: 11)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: playing ? 'Пауза' : 'Воспроизвести',
                    onPressed: _toggle,
                    icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

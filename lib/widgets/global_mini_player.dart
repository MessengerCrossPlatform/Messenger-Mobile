import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import '../core/messenger_audio.dart';

class GlobalMiniPlayer extends StatelessWidget {
  const GlobalMiniPlayer({super.key});

  String _format(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final audio = MessengerAudio.instance;
    if (audio == null) return const SizedBox.shrink();

    return StreamBuilder<MediaItem?>(
      stream: audio.mediaItem,
      initialData: audio.mediaItem.value,
      builder: (context, mediaSnapshot) {
        final item = mediaSnapshot.data;
        if (item == null) return const SizedBox.shrink();
        return StreamBuilder<PlaybackState>(
          stream: audio.playbackState,
          initialData: audio.playbackState.value,
          builder: (context, stateSnapshot) {
            final playing = stateSnapshot.data?.playing ?? false;
            return Material(
              color: Theme.of(context).colorScheme.surface,
              elevation: 3,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
                  child: Row(
                    children: [
                      Icon(
                        item.artist == 'Музыка'
                            ? Icons.music_note_rounded
                            : Icons.graphic_eq_rounded,
                        size: 21,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 3),
                            StreamBuilder<Duration>(
                              stream: audio.player.positionStream,
                              initialData: audio.player.position,
                              builder: (context, positionSnapshot) {
                                final position = positionSnapshot.data ?? Duration.zero;
                                final duration = item.duration ?? audio.player.duration ?? Duration.zero;
                                final value = duration.inMilliseconds > 0
                                    ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0).toDouble()
                                    : 0.0;
                                return Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(3),
                                        child: LinearProgressIndicator(
                                          value: value,
                                          minHeight: 3,
                                          backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text('${_format(position)} / ${_format(duration)}',
                                      style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: playing ? 'Пауза' : 'Продолжить',
                        visualDensity: VisualDensity.compact,
                        onPressed: playing ? audio.pause : audio.play,
                        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      ),
                      IconButton(
                        tooltip: 'Закрыть плеер',
                        visualDensity: VisualDensity.compact,
                        onPressed: audio.stop,
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

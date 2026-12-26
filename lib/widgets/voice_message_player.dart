import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/media_playback.dart';
import '../core/messenger_audio.dart';
import 'voice_waveform.dart';

class VoiceMessagePlayer extends StatelessWidget {
  final String url;
  final int durationSeconds;
  final Color textColor;
  final Color secondaryColor;
  final Color accentColor;

  const VoiceMessagePlayer({
    super.key,
    required this.url,
    required this.durationSeconds,
    required this.textColor,
    required this.secondaryColor,
    required this.accentColor,
  });

  String _format(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  Future<void> _toggle() async {
    final audio = MessengerAudio.instance;
    if (audio == null) return;
    await MediaPlayback.request(this, audio.pause);
    await audio.toggle(url, 'Голосовое сообщение', 'Голосовое сообщение');
  }

  Future<void> _seek(Duration duration, double ratio, bool active) async {
    if (!active || duration.inMilliseconds <= 0) return;
    await MessengerAudio.instance?.seek(Duration(
      milliseconds: (duration.inMilliseconds * ratio.clamp(0.0, 1.0)).round(),
    ));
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
            return StreamBuilder<Duration>(
              stream: audio.player.positionStream,
              initialData: active ? audio.player.position : Duration.zero,
              builder: (context, positionSnapshot) {
                final position = active
                    ? positionSnapshot.data ?? Duration.zero
                    : Duration.zero;
                return StreamBuilder<Duration?>(
                  stream: audio.player.durationStream,
                  initialData: active ? audio.player.duration : null,
                  builder: (context, durationSnapshot) {
                    final total = active
                        ? durationSnapshot.data ??
                            Duration(
                              seconds: durationSeconds.clamp(0, 86400).toInt(),
                            )
                        : Duration(
                            seconds: durationSeconds.clamp(0, 86400).toInt(),
                          );
                    final progress = total.inMilliseconds > 0
                        ? (position.inMilliseconds / total.inMilliseconds)
                            .clamp(0.0, 1.0)
                            .toDouble()
                        : 0.0;
                    return FutureBuilder<List<double>>(
                      future: VoiceWaveformCache.load(url),
                      builder: (context, waveformSnapshot) {
                        final waveform = waveformSnapshot.data;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 40,
                                height: 40,
                                child: Material(
                                  color: textColor.withValues(alpha: 0.12),
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _toggle,
                                    child: Icon(
                                      playing
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 26,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: LayoutBuilder(
                                  builder: (context, constraints) =>
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTapDown: constraints.maxWidth > 0
                                            ? (details) => _seek(
                                                  total,
                                                  details.localPosition.dx /
                                                      constraints.maxWidth,
                                                  active,
                                                )
                                            : null,
                                        child: SizedBox(
                                          height: 30,
                                          child: VoiceWaveformBars(
                                            amplitudes: waveform == null ||
                                                    waveform.isEmpty
                                                ? List<double>.filled(48, 0.18)
                                                : waveform,
                                            progress: progress,
                                            activeColor: accentColor,
                                            inactiveColor:
                                                secondaryColor.withValues(
                                                  alpha: 0.42,
                                                ),
                                          ),
                                        ),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _format(
                                  playing || position > Duration.zero
                                      ? position
                                      : total,
                                ),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: secondaryColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

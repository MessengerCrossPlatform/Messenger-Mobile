import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

class MessengerAudio extends BaseAudioHandler with SeekHandler {
  MessengerAudio() {
    player.playerStateStream.listen(_publishState);
    player.positionStream.listen((_) => _publishState(player.playerState));
    player.bufferedPositionStream.listen((_) => _publishState(player.playerState));
    player.durationStream.listen((duration) {
      final current = mediaItem.value;
      if (current != null && duration != null) {
        mediaItem.add(current.copyWith(duration: duration));
      }
    });
  }

  static MessengerAudio? instance;
  final AudioPlayer player = AudioPlayer();

  static Future<void> initialize() async {
    if (instance != null) return;
    instance = await AudioService.init<MessengerAudio>(
      builder: MessengerAudio.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.messenger.audio',
        androidNotificationChannelName: 'Воспроизведение',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: false,
      ),
    );
  }

  String? get currentUrl => mediaItem.value?.id;

  Future<void> playMedia(String url, String title, String type) async {
    if (currentUrl != url) {
      await player.setUrl(url);
      await player.setVolume(1);
      await player.setLoopMode(
        type == 'Видеосообщение' ? LoopMode.one : LoopMode.off,
      );
      mediaItem.add(MediaItem(
        id: url,
        title: title,
        artist: type,
        album: 'Messenger',
      ));
    } else if (player.processingState == ProcessingState.completed) {
      await player.seek(Duration.zero);
    }
    await play();
  }

  Future<void> toggle(String url, String title, String type) async {
    if (currentUrl == url && player.playing) {
      await pause();
    } else if (currentUrl == url) {
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }
      await play();
    } else {
      await playMedia(url, title, type);
    }
  }

  @override
  Future<void> play() async {
    _publishState(player.playerState);
    unawaited(player.play());
  }

  @override
  Future<void> pause() async {
    await player.pause();
    _publishState(player.playerState);
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> stop() async {
    await player.stop();
    mediaItem.add(null);
    await super.stop();
    _publishState(player.playerState);
  }

  void _publishState(PlayerState state) {
    final processing = switch (state.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    playbackState.add(PlaybackState(
      controls: [
        if (state.playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0],
      processingState: processing,
      playing: state.playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
    ));
  }
}

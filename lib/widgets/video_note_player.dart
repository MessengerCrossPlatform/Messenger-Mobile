import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/media_playback.dart';
import '../core/messenger_audio.dart';

/// Круглый плеер видеосообщения.
///
/// Загрузка начинается только после первого нажатия: в длинной переписке
/// десятки кружков, и держать их все в памяти незачем. Одновременно играет
/// либо голосовое, либо видеосообщение — за это отвечает [MediaPlayback].
class VideoNotePlayer extends StatefulWidget {
  final String url;
  final int durationSeconds;
  final Color accentColor;
  final Color textColor;

  const VideoNotePlayer({
    super.key,
    required this.url,
    required this.durationSeconds,
    required this.accentColor,
    required this.textColor,
  });

  @override
  State<VideoNotePlayer> createState() => _VideoNotePlayerState();
}

class _VideoNotePlayerState extends State<VideoNotePlayer> {
  VideoPlayerController? _controller;
  bool _initializing = false;
  bool _muted = false;
  bool _failed = false;

  @override
  void dispose() {
    MediaPlayback.release(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _pauseFromOther() async {
    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    await MessengerAudio.instance?.pause();
    if (!mounted) return;
    setState(() {});
  }

  Future<bool> _ensureController() async {
    final existing = _controller;
    if (existing != null) return existing.value.isInitialized;
    if (_initializing) return false;
    setState(() => _initializing = true);
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
      controller.addListener(_onTick);
      if (!mounted) {
        await controller.dispose();
        return false;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
        _failed = false;
      });
      return true;
    } catch (_) {
      await controller.dispose();
      if (!mounted) return false;
      setState(() {
        _initializing = false;
        _failed = true;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Не удалось загрузить видеосообщение')),
      );
      return false;
    }
  }

  void _onTick() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _toggle() async {
    var controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      final ready = await _ensureController();
      if (!ready || !mounted) return;
      controller = _controller;
      if (controller == null) return;
    }

    if (controller.value.isPlaying) {
      await controller.pause();
      await MessengerAudio.instance?.pause();
      if (mounted) setState(() {});
      return;
    }

    await MediaPlayback.request(this, _pauseFromOther);
    try {
      await MessengerAudio.instance?.playMedia(
        widget.url,
        'Видеосообщение',
        'Видеосообщение',
      );
      await controller.setVolume(0);
      await controller.play();
    } catch (_) {
      MediaPlayback.release(this);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Не удалось воспроизвести видеосообщение')),
      );
    }
    if (mounted) setState(() {});
  }

  void _toggleMute() {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _muted = !_muted);
    controller.setVolume(0);
    MessengerAudio.instance?.player.setVolume(_muted ? 0 : 1);
  }

  String _format(Duration value) {
    final total = value.inSeconds;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final size = math.min(210.0, MediaQuery.sizeOf(context).width * 0.62);
    final controller = _controller;
    final value = controller?.value;
    final initialized = value?.isInitialized ?? false;
    final playing = value?.isPlaying ?? false;
    final total = initialized && value!.duration > Duration.zero
        ? value.duration
        : Duration(seconds: widget.durationSeconds);
    final progress = initialized && total.inMilliseconds > 0
        ? (value!.position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final label = initialized && value!.position > Duration.zero
        ? _format(value.position)
        : _format(total);

    return SizedBox(
      width: size,
      height: size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _VideoNoteRingPainter(
                progress: progress.toDouble(),
                color: widget.accentColor,
                trackColor: widget.textColor.withValues(alpha: 0.22),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(3),
              child: ClipOval(
                child: SizedBox.expand(
                  child: initialized
                      ? FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox(
                            width: value!.size.width,
                            height: value.size.height,
                            child: VideoPlayer(controller!),
                          ),
                        )
                      : ColoredBox(
                          color: Colors.black.withValues(alpha: 0.55),
                          child: Center(
                            child: _initializing
                                ? const SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    _failed
                                        ? Icons.videocam_off_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 48,
                                    color: Colors.white,
                                  ),
                          ),
                        ),
                ),
              ),
            ),
            if (initialized)
              AnimatedOpacity(
                opacity: playing ? 0 : 1,
                duration: const Duration(milliseconds: 140),
                child: IgnorePointer(
                  child: Container(
                    width: size - 6,
                    height: size - 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withValues(alpha: 0.18),
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 52,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: Colors.black.withValues(alpha: 0.5),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: GestureDetector(
                onTap: _toggleMute,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.5),
                  ),
                  child: Icon(
                    _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoNoteRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  const _VideoNoteRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = trackColor;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;

    canvas.drawCircle(center, radius, track);
    if (progress <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      ring,
    );
  }

  @override
  bool shouldRepaint(covariant _VideoNoteRingPainter oldDelegate) {
    return oldDelegate.progress != progress
        || oldDelegate.color != color
        || oldDelegate.trackColor != trackColor;
  }
}

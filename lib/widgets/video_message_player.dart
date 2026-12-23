import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/media_playback.dart';
import '../core/messenger_audio.dart';

class VideoMessagePlayer extends StatefulWidget {
  final String url;
  final String? thumbnailUrl;
  final String name;
  final Color textColor;
  final Color secondaryColor;
  final Color accentColor;

  const VideoMessagePlayer({
    super.key,
    required this.url,
    required this.thumbnailUrl,
    required this.name,
    required this.textColor,
    required this.secondaryColor,
    required this.accentColor,
  });

  @override
  State<VideoMessagePlayer> createState() => _VideoMessagePlayerState();
}

class _VideoMessagePlayerState extends State<VideoMessagePlayer> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;

  @override
  void dispose() {
    MediaPlayback.release(this);
    _controller?.removeListener(_onChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _pauseFromOther() async {
    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
  }

  Future<void> _toggle() async {
    final current = _controller;
    if (current != null && current.value.isInitialized) {
      if (current.value.isPlaying) {
        await current.pause();
        return;
      }
      await MediaPlayback.request(this, _pauseFromOther);
      await current.setVolume(0);
      await MessengerAudio.instance?.playMedia(widget.url, widget.name, 'Видео');
      await current.play();
      return;
    }
    if (_loading) return;
    setState(() { _loading = true; _failed = false; });
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) { await controller.dispose(); return; }
      controller.addListener(_onChanged);
      await MediaPlayback.request(this, _pauseFromOther);
      await controller.play();
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      await controller.dispose();
      if (!mounted) return;
      setState(() { _controller = null; _loading = false; _failed = true; });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Не удалось открыть видео')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller?.value.isInitialized ?? false;
    final playing = ready && controller!.value.isPlaying;
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: AspectRatio(
        aspectRatio: ready ? controller!.value.aspectRatio : 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (ready)
              VideoPlayer(controller!)
            else if (widget.thumbnailUrl != null)
              Image.network(
                widget.thumbnailUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallback(),
              )
            else
              _fallback(),
            if (!playing)
              ColoredBox(color: Colors.black.withValues(alpha: 0.18)),
            Center(
              child: _loading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: 0.56),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _toggle,
                      iconSize: 34,
                      icon: Icon(
                        _failed ? Icons.refresh_rounded : Icons.play_arrow_rounded,
                      ),
                    ),
            ),
            if (playing)
              Positioned(
                right: 8,
                bottom: 8,
                child: IconButton.filledTonal(
                  onPressed: _toggle,
                  icon: const Icon(Icons.pause_rounded),
                ),
              ),
            Positioned(
              left: 9,
              right: 9,
              bottom: 8,
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  shadows: [Shadow(color: Colors.black87, blurRadius: 5)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallback() => const ColoredBox(
    color: Color(0xFF202633),
    child: Center(child: Icon(Icons.movie_outlined, size: 42, color: Colors.white70)),
  );
}

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../core/media_playback.dart';
import '../core/utils.dart';

class MusicMessagePlayer extends StatefulWidget {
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

  @override
  State<MusicMessagePlayer> createState() => _MusicMessagePlayerState();
}

class _MusicMessagePlayerState extends State<MusicMessagePlayer> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  bool _playing = false;
  bool _started = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (!mounted || _disposed) return;
      setState(() { _playing = false; _started = false; });
      MediaPlayback.release(this);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    MediaPlayback.release(this);
    _completeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _pauseFromOther() async {
    if (!_playing) return;
    await _player.pause();
    if (!mounted || _disposed) return;
    setState(() => _playing = false);
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      if (mounted && !_disposed) setState(() => _playing = false);
      return;
    }
    await MediaPlayback.request(this, _pauseFromOther);
    try {
      if (_started) {
        await _player.resume();
      } else {
        await _player.play(UrlSource(widget.url));
      }
      if (!mounted || _disposed) return;
      setState(() { _playing = true; _started = true; });
    } catch (_) {
      MediaPlayback.release(this);
      if (!mounted || _disposed) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Не удалось воспроизвести аудио')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 330),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: widget.textColor.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: widget.textColor.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: widget.accentColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.music_note_rounded, color: widget.accentColor, size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: widget.textColor, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.size == null ? 'Аудиофайл' : humanBytes(widget.size!),
                  style: TextStyle(color: widget.secondaryColor, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: _playing ? 'Пауза' : 'Воспроизвести',
            onPressed: _toggle,
            icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
        ],
      ),
    );
  }
}

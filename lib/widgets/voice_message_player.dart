import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// Плеер голосового сообщения в пузыре.
///
/// Одновременно играет только одна запись: при запуске новой предыдущая
/// ставится на паузу. Прогресс можно перемотать нажатием по полосе.
class VoiceMessagePlayer extends StatefulWidget {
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

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  static _VoiceMessagePlayerState? _active;

  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  Duration _position = Duration.zero;
  Duration? _total;
  bool _playing = false;
  bool _started = false;
  bool _disposed = false;

  Duration get _duration =>
      _total ??
      Duration(
        seconds: widget.durationSeconds > 0 ? widget.durationSeconds : 0,
      );

  @override
  void initState() {
    super.initState();
    unawaited(
      _player.setReleaseMode(ReleaseMode.stop).catchError((Object _) {}),
    );
    _positionSub = _player.onPositionChanged.listen((position) {
      if (!mounted || _disposed) return;
      setState(() => _position = position);
    });
    _durationSub = _player.onDurationChanged.listen((duration) {
      if (!mounted || _disposed) return;
      setState(() => _total = duration);
    });
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (!mounted || _disposed) return;
      setState(() {
        _playing = false;
        _started = false;
        _position = Duration.zero;
      });
      if (_active == this) _active = null;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    if (_active == this) _active = null;
    _positionSub?.cancel();
    _durationSub?.cancel();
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
      if (!mounted || _disposed) return;
      setState(() => _playing = false);
      return;
    }

    if (_active != null && _active != this) {
      await _active!._pauseFromOther();
    }
    _active = this;

    try {
      if (_started) {
        await _player.resume();
      } else {
        await _player.play(UrlSource(widget.url));
      }
      if (!mounted || _disposed) return;
      setState(() {
        _playing = true;
        _started = true;
      });
    } catch (_) {
      if (_active == this) _active = null;
      if (!mounted || _disposed) return;
      setState(() => _playing = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Не удалось воспроизвести запись')),
      );
    }
  }

  Future<void> _seek(double ratio) async {
    final total = _total;
    if (total == null || total.inMilliseconds <= 0) return;
    final position = Duration(
      milliseconds: (total.inMilliseconds * ratio.clamp(0.0, 1.0)).round(),
    );
    await _player.seek(position);
    if (!mounted || _disposed) return;
    setState(() => _position = position);
  }

  String _format(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _duration.inMilliseconds;
    final progress = totalMs > 0
        ? (_position.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final label = _format(
      _playing || _position > Duration.zero ? _position : _duration,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: Material(
              color: widget.textColor.withValues(alpha: 0.12),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _toggle,
                child: Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 26,
                  color: widget.textColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: width > 0
                      ? (details) => _seek(details.localPosition.dx / width)
                      : null,
                  child: SizedBox(
                    height: 24,
                    child: Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: widget.secondaryColor.withValues(
                            alpha: 0.28,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            widget.accentColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: widget.secondaryColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/media_playback.dart';
import '../core/messenger_audio.dart';

/// Круглый плеер видеосообщения.
///
/// До первого воспроизведения показывает кадр-превью (первый кадр видео),
/// а не тёмный круг. Нажатие ставит воспроизведение на паузу и продолжает
/// его, кнопка звука отключает и включает звук, а кнопка разворачивания
/// плавно увеличивает кружок до ширины экрана чата и так же возвращает
/// его обратно при закрытии полноэкранного просмотра.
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
  Future<bool>? _posterFuture;
  bool _initializing = false;
  bool _failed = false;
  bool _openingFullscreen = false;
  final ValueNotifier<bool> _muted = ValueNotifier<bool>(false);
  final GlobalKey _circleKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Заранее готовим кадр-превью, чтобы до воспроизведения вместо
    // тёмного круга был виден первый кадр видеосообщения.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_ensurePoster());
    });
  }

  @override
  void dispose() {
    MediaPlayback.release(this);
    final wasPlaying = _controller?.value.isPlaying ?? false;
    _muted.dispose();
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_onTick);
    if (controller != null) _disposeSilently(controller);
    if (wasPlaying) {
      final audio = MessengerAudio.instance;
      if (audio != null) unawaited(audio.pause().catchError((_) {}));
    }
    super.dispose();
  }

  void _disposeSilently(VideoPlayerController controller) {
    // Если initialize() упал до создания платформенного плеера, dispose()
    // может никогда не завершиться — не ждём его.
    try {
      controller.dispose().catchError((_) {});
    } catch (_) {}
  }

  Future<bool> _ensurePoster({bool retry = false}) {
    final existing = _controller;
    if (existing != null && existing.value.isInitialized) {
      return Future<bool>.value(true);
    }
    final pending = _posterFuture;
    if (pending != null) return pending;
    if (_failed && !retry) return Future<bool>.value(false);
    final future = _initializePoster();
    _posterFuture = future;
    future.whenComplete(() {
      if (identical(_posterFuture, future)) _posterFuture = null;
    });
    return future;
  }

  Future<bool> _initializePoster() async {
    if (!mounted) return false;
    setState(() {
      _initializing = true;
      _failed = false;
    });
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      // Звук кружка идёт через общий аудиоплеер, как и раньше.
      await controller.setVolume(0);
      try {
        await controller.seekTo(Duration.zero);
      } catch (_) {}
      if (!mounted) {
        _disposeSilently(controller);
        return false;
      }
      controller.addListener(_onTick);
      setState(() {
        _controller = controller;
        _initializing = false;
        _failed = false;
      });
      return true;
    } catch (_) {
      _disposeSilently(controller);
      if (!mounted) return false;
      setState(() {
        _initializing = false;
        _failed = true;
      });
      return false;
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  Future<void> _pauseFromOther() async {
    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    await MessengerAudio.instance?.pause();
    if (mounted) setState(() {});
  }

  Future<void> _togglePlayback() async {
    var controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      final ready = await _ensurePoster(retry: true);
      if (!mounted) return;
      controller = _controller;
      if (!ready || controller == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Не удалось загрузить видеосообщение')),
        );
        return;
      }
    }

    if (controller.value.isPlaying) {
      await controller.pause();
      await MessengerAudio.instance?.pause();
      if (mounted) setState(() {});
      return;
    }

    await MediaPlayback.request(this, _pauseFromOther);
    try {
      await controller.setVolume(0);
      final audio = MessengerAudio.instance;
      if (audio != null) {
        // Синхронизируем начало звука и картинки, если этот кружок уже
        // открывали или до этого играло другое медиа.
        final syncPosition = audio.currentUrl == widget.url
            ? audio.player.position
            : Duration.zero;
        try {
          await controller.seekTo(syncPosition);
        } catch (_) {}
        await audio.playMedia(widget.url, 'Видеосообщение', 'Видеосообщение');
        await audio.player.setVolume(_muted.value ? 0 : 1);
      }
      await controller.play();
    } catch (_) {
      MediaPlayback.release(this);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Не удалось воспроизвести видеосообщение'),
        ),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _seekTo(Duration position) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.seekTo(position);
    } catch (_) {}
    final audio = MessengerAudio.instance;
    if (audio != null && audio.currentUrl == widget.url) {
      try {
        await audio.player.seek(position);
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  void _toggleMute() {
    _muted.value = !_muted.value;
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      controller.setVolume(0).catchError((_) {});
    }
    final audio = MessengerAudio.instance;
    if (audio != null && audio.currentUrl == widget.url) {
      audio.player.setVolume(_muted.value ? 0 : 1).catchError((_) {});
    }
    HapticFeedback.selectionClick();
    if (mounted) setState(() {});
  }

  Future<void> _openFullscreen() async {
    if (_openingFullscreen) return;
    var controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      final ready = await _ensurePoster(retry: true);
      if (!mounted) return;
      controller = _controller;
      if (!ready || controller == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Не удалось загрузить видеосообщение')),
        );
        return;
      }
    }
    if (!mounted) return;
    _openingFullscreen = true;
    HapticFeedback.selectionClick();

    final screen = MediaQuery.sizeOf(context);
    var startScale = 0.42;
    var origin = Alignment.center;
    final box = _circleKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && screen.width > 0) {
      final center = box.localToGlobal(box.size.center(Offset.zero));
      startScale = (box.size.width / screen.width).clamp(0.08, 0.92);
      final offset = center - Offset(screen.width / 2, screen.height / 2);
      final factor = (1 - startScale) * screen.width;
      if (factor > 0) {
        origin = Alignment(offset.dx * 2 / factor, offset.dy * 2 / factor);
      }
    }

    final activeController = controller;
    final muted = _muted;
    final fallback = Duration(
      seconds: widget.durationSeconds.clamp(0, 24 * 60 * 60),
    );
    try {
      await Navigator.of(context).push<void>(
        PageRouteBuilder<void>(
          opaque: false,
          barrierDismissible: false,
          barrierColor: Colors.transparent,
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (pageContext, animation, secondaryAnimation) {
            return _FullscreenVideoNote(
              animation: animation,
              origin: origin,
              startScale: startScale,
              controller: activeController,
              muted: muted,
              fallbackDuration: fallback,
              accentColor: widget.accentColor,
              onTogglePlayback: _togglePlayback,
              onToggleMute: _toggleMute,
              onSeek: _seekTo,
              onClose: () => Navigator.of(pageContext).pop(),
            );
          },
          transitionsBuilder: (_, _, _, child) => child,
        ),
      );
    } finally {
      _openingFullscreen = false;
      if (mounted) setState(() {});
    }
  }

  String _format(Duration value) {
    final total = value.inSeconds < 0 ? 0 : value.inSeconds;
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
        : Duration(seconds: widget.durationSeconds.clamp(0, 24 * 60 * 60));
    final progress = initialized && total.inMilliseconds > 0
        ? (value!.position.inMilliseconds / total.inMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble()
        : 0.0;
    final label = initialized && value!.position > Duration.zero
        ? _format(value.position)
        : _format(total);
    final muted = _muted.value;

    return SizedBox(
      key: _circleKey,
      width: size,
      height: size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _togglePlayback,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _VideoNoteRingPainter(
                progress: progress,
                color: widget.accentColor,
                trackColor: widget.textColor.withValues(alpha: 0.22),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(3),
              child: ClipOval(
                child: SizedBox.expand(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (initialized)
                        FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox(
                            width: value!.size.width,
                            height: value.size.height,
                            child: VideoPlayer(controller!),
                          ),
                        )
                      else
                        _VideoNotePoster(
                          accentColor: widget.accentColor,
                          failed: _failed,
                          loading: _initializing,
                        ),
                      // Мягкая подложка только у нижних кнопок, чтобы
                      // превью и кадр видео оставались хорошо видны.
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.30),
                              ],
                              stops: const [0.62, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Центральная кнопка play/pause: видна только на паузе,
            // чтобы не закрывать кадр-превью.
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: initialized && playing ? 0 : 1,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                child: Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.34),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Icon(
                    initialized && playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 44,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: _GlassPill(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (initialized)
              Positioned(
                left: 8,
                bottom: 8,
                child: _CircleIconButton(
                  icon: Icons.open_in_full_rounded,
                  tooltip: 'Развернуть на весь экран',
                  onTap: _openFullscreen,
                ),
              ),
            Positioned(
              right: 8,
              bottom: 8,
              child: _CircleIconButton(
                icon: muted
                    ? Icons.volume_off_rounded
                    : Icons.volume_up_rounded,
                tooltip: muted ? 'Включить звук' : 'Отключить звук',
                onTap: _toggleMute,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Кадр-превью до загрузки первого кадра: мягкий градиент в цветах
/// акцента вместо чёрного круга.
class _VideoNotePoster extends StatelessWidget {
  final Color accentColor;
  final bool failed;
  final bool loading;

  const _VideoNotePoster({
    required this.accentColor,
    required this.failed,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final top = Color.lerp(accentColor, Colors.white, 0.56)!;
    final middle = Color.lerp(accentColor, const Color(0xFF6C7A93), 0.42)!;
    final bottom = Color.lerp(accentColor, const Color(0xFF2B3345), 0.68)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, middle, bottom],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Icon(
              failed ? Icons.videocam_off_rounded : Icons.videocam_rounded,
              size: 42,
              color: Colors.white.withValues(alpha: 0.42),
            ),
          ),
          if (failed)
            Positioned(
              left: 10,
              right: 10,
              bottom: 44,
              child: Text(
                'Превью недоступно',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 10.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  final Widget child;

  const _GlassPill({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.black.withValues(alpha: 0.48),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: child,
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.46),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Полноэкранный просмотр видеосообщения.
///
/// Карточка видео стартует ровно с места кружка в чате (через масштаб и
/// выравнивание) и плавно вырастает до ширины экрана; при закрытии маршрута
/// анимация проигрывается в обратную сторону до исходного размера кружка.
class _FullscreenVideoNote extends StatelessWidget {
  final Animation<double> animation;
  final Alignment origin;
  final double startScale;
  final VideoPlayerController controller;
  final ValueNotifier<bool> muted;
  final Duration fallbackDuration;
  final Color accentColor;
  final Future<void> Function() onTogglePlayback;
  final VoidCallback onToggleMute;
  final Future<void> Function(Duration position) onSeek;
  final VoidCallback onClose;

  const _FullscreenVideoNote({
    required this.animation,
    required this.origin,
    required this.startScale,
    required this.controller,
    required this.muted,
    required this.fallbackDuration,
    required this.accentColor,
    required this.onTogglePlayback,
    required this.onToggleMute,
    required this.onSeek,
    required this.onClose,
  });

  String _format(Duration value) {
    final total = value.inSeconds < 0 ? 0 : value.inSeconds;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final side = screen.width;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(
          animation.value.clamp(0.0, 1.0),
        );
        final scale = startScale + (1 - startScale) * t;
        final scrimOpacity = (t * 1.3).clamp(0.0, 1.0);
        final chromeOpacity = ((t - 0.52) / 0.48).clamp(0.0, 1.0);
        final radius = (side / 2) + (24 - side / 2) * t;
        final chromeActive = chromeOpacity > 0.75;

        return Material(
          color: Colors.transparent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: scrimOpacity,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.86),
                  ),
                ),
              ),
              Center(
                child: Transform.scale(
                  scale: scale,
                  alignment: origin,
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (context, value, _) {
                        final initialized = value.isInitialized;
                        final playing = initialized && value.isPlaying;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTogglePlayback(),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(radius),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (initialized)
                                  FittedBox(
                                    fit: BoxFit.cover,
                                    clipBehavior: Clip.hardEdge,
                                    child: SizedBox(
                                      width: value.size.width,
                                      height: value.size.height,
                                      child: VideoPlayer(controller),
                                    ),
                                  )
                                else
                                  _VideoNotePoster(
                                    accentColor: accentColor,
                                    failed: false,
                                    loading: true,
                                  ),
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black38,
                                      ],
                                      stops: [0.6, 1.0],
                                    ),
                                  ),
                                ),
                                IgnorePointer(
                                  child: AnimatedOpacity(
                                    opacity: playing ? 0 : 1,
                                    duration: const Duration(milliseconds: 160),
                                    child: Center(
                                      child: Container(
                                        width: 76,
                                        height: 76,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.black.withValues(
                                            alpha: 0.38,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: 0.26,
                                            ),
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 50,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !chromeActive,
                  child: Opacity(
                    opacity: chromeOpacity,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                        child: Row(
                          children: [
                            _GlassRoundButton(
                              icon: Icons.close_rounded,
                              tooltip: 'Закрыть',
                              onTap: onClose,
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Видеосообщение',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Нажмите на видео, чтобы поставить паузу',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: !chromeActive,
                  child: Opacity(
                    opacity: chromeOpacity,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                        child: _FullscreenControls(
                          controller: controller,
                          muted: muted,
                          fallbackDuration: fallbackDuration,
                          accentColor: accentColor,
                          onTogglePlayback: onTogglePlayback,
                          onToggleMute: onToggleMute,
                          onSeek: onSeek,
                          format: _format,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FullscreenControls extends StatelessWidget {
  final VideoPlayerController controller;
  final ValueNotifier<bool> muted;
  final Duration fallbackDuration;
  final Color accentColor;
  final Future<void> Function() onTogglePlayback;
  final VoidCallback onToggleMute;
  final Future<void> Function(Duration position) onSeek;
  final String Function(Duration) format;

  const _FullscreenControls({
    required this.controller,
    required this.muted,
    required this.fallbackDuration,
    required this.accentColor,
    required this.onTogglePlayback,
    required this.onToggleMute,
    required this.onSeek,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final initialized = value.isInitialized;
          final total = initialized && value.duration > Duration.zero
              ? value.duration
              : fallbackDuration;
          final totalMs = math.max(total.inMilliseconds, 1);
          final posMs = initialized
              ? value.position.inMilliseconds.clamp(0, totalMs)
              : 0;
          final playing = initialized && value.isPlaying;
          return Row(
            children: [
              Semantics(
                button: true,
                label: playing ? 'Пауза' : 'Воспроизвести',
                child: Material(
                  color: accentColor,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onTogglePlayback(),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        activeTrackColor: accentColor,
                        inactiveTrackColor: Colors.white.withValues(
                          alpha: 0.22,
                        ),
                        thumbColor: Colors.white,
                        overlayColor: accentColor.withValues(alpha: 0.18),
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 13,
                        ),
                      ),
                      child: Slider(
                        value: posMs.toDouble().clamp(0, totalMs.toDouble()),
                        max: totalMs.toDouble(),
                        onChanged: initialized
                            ? (next) =>
                                  onSeek(Duration(milliseconds: next.round()))
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Text(
                            format(Duration(milliseconds: posMs)),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const Spacer(),
                          Text(
                            format(total),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.62),
                              fontSize: 11,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              ValueListenableBuilder<bool>(
                valueListenable: muted,
                builder: (context, isMuted, _) {
                  return Tooltip(
                    message: isMuted ? 'Включить звук' : 'Отключить звук',
                    child: IconButton(
                      onPressed: onToggleMute,
                      color: Colors.white,
                      icon: Icon(
                        isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GlassRoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _GlassRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.black.withValues(alpha: 0.42),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 42,
              height: 42,
              child: Icon(icon, size: 23, color: Colors.white),
            ),
          ),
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
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}

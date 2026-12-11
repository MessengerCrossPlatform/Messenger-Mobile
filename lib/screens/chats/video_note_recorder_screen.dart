import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../widgets/empty_state.dart';

/// Результат записи кружка: файл и измеренная длительность.
class VideoNoteResult {
  final XFile file;
  final int durationSeconds;

  const VideoNoteResult({
    required this.file,
    required this.durationSeconds,
  });
}

/// Полноэкранная запись видеосообщения-кружка.
///
/// Камера включается сразу: пользователь видит себя (или окружение) в круге,
/// может переключить фронтальную/основную камеру и нажать большую кнопку.
/// Повторное нажатие останавливает запись и возвращает файл в чат.
class VideoNoteRecorderScreen extends StatefulWidget {
  /// Максимальная длина кружка — минута, как в Telegram.
  static const int maxSeconds = 60;

  const VideoNoteRecorderScreen({super.key});

  @override
  State<VideoNoteRecorderScreen> createState() =>
      _VideoNoteRecorderScreenState();
}

class _VideoNoteRecorderScreenState extends State<VideoNoteRecorderScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _initializing = true;
  bool _recording = false;
  bool _startingRecording = false;
  bool _stopping = false;
  bool _closing = false;
  String? _error;

  DateTime? _startedAt;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  bool get _isFront =>
      _controller?.description.lensDirection == CameraLensDirection.front;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCameras();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    final controller = _controller;
    _controller = null;
    controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && _recording) {
      _stopRecording(send: false);
    }
  }

  Future<void> _loadCameras({int? index}) async {
    setState(() {
      _initializing = true;
      _error = null;
    });

    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        throw CameraException('NoCamera', 'Камера не найдена');
      }

      var nextIndex = index ?? _cameraIndex;
      if (index == null) {
        // По умолчанию, как в Telegram, открываем фронтальную камеру.
        final front = _cameras.indexWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
        );
        if (front >= 0) nextIndex = front;
      }
      nextIndex = nextIndex.clamp(0, _cameras.length - 1);

      final old = _controller;
      _controller = null;
      await old?.dispose();

      final controller = CameraController(
        _cameras[nextIndex],
        ResolutionPreset.medium,
        enableAudio: true,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraIndex = nextIndex;
        _controller = controller;
        _initializing = false;
      });
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = _cameraErrorText(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = 'Не удалось включить камеру';
      });
    }
  }

  String _cameraErrorText(CameraException error) {
    switch (error.code) {
      case 'CameraAccessDenied':
      case 'CameraAccessDeniedWithoutPrompt':
      case 'CameraAccessRestricted':
        return 'Разрешите доступ к камере в настройках';
      case 'AudioAccessDenied':
      case 'AudioAccessDeniedWithoutPrompt':
      case 'AudioAccessRestricted':
        return 'Разрешите доступ к микрофону в настройках';
      case 'NoCamera':
        return 'Камера не найдена';
      default:
        return 'Не удалось включить камеру';
    }
  }

  Future<void> _switchCamera() async {
    if (_recording || _startingRecording || _stopping || _cameras.length < 2) {
      return;
    }
    final next = (_cameraIndex + 1) % _cameras.length;
    await _loadCameras(index: next);
  }

  Future<void> _startRecording() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _recording ||
        _startingRecording ||
        _stopping) {
      return;
    }

    setState(() => _startingRecording = true);
    try {
      await controller.startVideoRecording();
      if (!mounted) {
        await controller.stopVideoRecording();
        return;
      }
      setState(() {
        _startingRecording = false;
        _recording = true;
        _startedAt = DateTime.now();
        _elapsed = Duration.zero;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!_recording || !mounted) return;
        final elapsed = DateTime.now().difference(_startedAt!);
        setState(() => _elapsed = elapsed);
        if (elapsed >= const Duration(seconds: VideoNoteRecorderScreen.maxSeconds)) {
          showAppSnack(
            context,
            'Максимальная длина видеосообщения — 1 минута',
          );
          _stopRecording(send: true);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _startingRecording = false);
      showAppSnack(context, 'Не удалось начать запись видео', error: true);
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    if (!_recording || _stopping) return;
    _timer?.cancel();
    _timer = null;
    final elapsed = _startedAt == null
        ? Duration.zero
        : DateTime.now().difference(_startedAt!);
    setState(() {
      _recording = false;
      _stopping = true;
    });

    XFile? file;
    try {
      file = await _controller?.stopVideoRecording();
    } catch (_) {
      file = null;
    }

    if (file == null) {
      if (!mounted) return;
      setState(() => _stopping = false);
      showAppSnack(context, 'Не удалось сохранить видеосообщение', error: true);
      return;
    }

    if (!send || elapsed.inMilliseconds < 1000) {
      try {
        await File(file.path).delete();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _stopping = false;
        _elapsed = Duration.zero;
      });
      if (send) {
        showAppSnack(
          context,
          'Нажмите на кнопку, чтобы записать видеосообщение',
        );
      }
      return;
    }

    final seconds = (elapsed.inMilliseconds / 1000)
        .round()
        .clamp(1, VideoNoteRecorderScreen.maxSeconds);
    if (!mounted) return;
    _closing = true;
    Navigator.of(context).pop(
      VideoNoteResult(file: file, durationSeconds: seconds),
    );
  }

  Future<void> _cancelAndClose() async {
    if (_closing) return;
    if (_recording) {
      await _stopRecording(send: false);
    }
    if (!mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  String _clock(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final circle = math.min(
      size.width * 0.74,
      math.min(size.height * 0.44, 330.0),
    );
    final progress = (_elapsed.inMilliseconds /
            (VideoNoteRecorderScreen.maxSeconds * 1000))
        .clamp(0.0, 1.0);
    final busy = _startingRecording || _stopping;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancelAndClose();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0D12),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    _RoundButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Закрыть',
                      onTap: _cancelAndClose,
                    ),
                    const Expanded(
                      child: Text(
                        'Видеосообщение',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        _clock(_elapsed),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox.square(
                        dimension: circle + 8,
                        child: CustomPaint(
                          painter: _RecorderRingPainter(
                            progress: _recording ? progress : 0,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: _buildPreview(circle),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _initializing
                            ? 'Включаем камеру…'
                            : _error != null
                            ? _error!
                            : _recording
                            ? 'Нажмите, чтобы остановить и отправить · до 1:00'
                            : 'Нажмите на кнопку, чтобы записать',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 30),
                child: Row(
                  children: [
                    if (_cameras.length > 1 && _error == null)
                      _RoundButton(
                        icon: Icons.cameraswitch_rounded,
                        tooltip: 'Переключить камеру',
                        onTap: _switchCamera,
                        disabled: _recording || busy || _initializing,
                      )
                    else
                      const SizedBox(width: 54, height: 54),
                    const Spacer(),
                    _RecordButton(
                      recording: _recording,
                      busy: busy,
                      disabled: _initializing || _error != null,
                      onTap: _recording
                          ? () => _stopRecording(send: true)
                          : _startRecording,
                    ),
                    const Spacer(),
                    const SizedBox(width: 54, height: 54),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(double size) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return ClipOval(
        child: ColoredBox(
          color: Colors.white.withValues(alpha: 0.06),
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
                    Icons.videocam_off_rounded,
                    size: 46,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
          ),
        ),
      );
    }

    final aspect = controller.value.aspectRatio;
    final previewAspect = aspect > 0 ? 1 / aspect : 1.0;
    final width = previewAspect >= 1 ? size * previewAspect : size;
    final height = previewAspect >= 1 ? size : size / previewAspect;

    return ClipOval(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: width,
          height: height,
          child: Transform.flip(
            flipX: _isFront,
            child: CameraPreview(controller),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool disabled;

  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.38 : 1,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.white.withValues(alpha: 0.14),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: disabled ? null : onTap,
            child: SizedBox(
              width: 54,
              height: 54,
              child: Icon(icon, color: Colors.white, size: 25),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  final bool recording;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;

  const _RecordButton({
    required this.recording,
    required this.busy,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled || busy ? 0.5 : 1,
      child: GestureDetector(
        onTap: disabled || busy ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
          ),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: recording ? 30 : 58,
              height: recording ? 30 : 58,
              decoration: BoxDecoration(
                color: const Color(0xFFE5484D),
                borderRadius: BorderRadius.circular(recording ? 8 : 999),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecorderRingPainter extends CustomPainter {
  final double progress;

  const _RecorderRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.white.withValues(alpha: 0.16);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF4EA1FF);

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
  bool shouldRepaint(covariant _RecorderRingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/video_note_concat.dart';
import '../../widgets/empty_state.dart';

/// Результат записи кружка: файл и измеренная длительность.
class VideoNoteResult {
  final XFile file;
  final int durationSeconds;

  const VideoNoteResult({required this.file, required this.durationSeconds});
}

/// Запись видеосообщения-кружка поверх открытого чата.
///
/// Экран прозрачный: переписка остаётся видна за круглым превью камеры.
/// Поддерживает удержание и запись без рук, блокировку свайпом вверх,
/// отмену свайпом влево или отдельной кнопкой, паузу с предпросмотром,
/// продолжение записи, переключение камер во время записи, вспышку,
/// подсветку экрана для фронтальной камеры и приближение жестом.
class VideoNoteRecorderScreen extends StatefulWidget {
  /// Максимальная длина кружка — минута, как в Telegram.
  static const int maxSeconds = 60;

  const VideoNoteRecorderScreen({super.key});

  /// Прозрачный маршрут с плавным появлением и закрытием поверх чата.
  static Route<VideoNoteResult> overlayRoute() {
    return PageRouteBuilder<VideoNoteResult>(
      opaque: false,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (context, animation, secondaryAnimation) =>
          const VideoNoteRecorderScreen(),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.955, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<VideoNoteRecorderScreen> createState() =>
      _VideoNoteRecorderScreenState();
}

class _VideoNoteRecorderScreenState extends State<VideoNoteRecorderScreen>
    with WidgetsBindingObserver {
  static const Duration _maxDuration = Duration(
    seconds: VideoNoteRecorderScreen.maxSeconds,
  );
  static const Color _recordColor = Color(0xFFE5484D);

  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraController? _controller;
  int _cameraIndex = 0;
  int _loadToken = 0;
  bool _initializing = true;
  bool _switchingCamera = false;
  String? _error;

  bool _starting = false;
  bool _recording = false;
  bool _handsFree = false;
  bool _locked = false;
  bool _stopping = false;
  bool _preparingPreview = false;
  bool _finishing = false;
  bool _closing = false;
  bool _cancelPending = false;
  bool _stopAfterSwitch = false;
  bool _stopLimitAfterSwitch = false;

  Timer? _timer;
  DateTime? _segmentStartedAt;
  Duration _accumulated = Duration.zero;
  final List<XFile> _segments = <XFile>[];

  bool _previewMode = false;
  bool _previewError = false;
  bool _previewMuted = false;
  bool _previewIsMerged = false;
  VideoPlayerController? _previewController;
  String? _previewPath;
  String? _previewMergedPath;

  bool _torchOn = false;
  bool _screenLightOn = false;
  double _zoomLevel = 1;
  double _minZoom = 1;
  double _maxZoom = 1;
  double _zoomStartValue = 1;
  bool _zoomWriting = false;
  double? _pendingZoom;

  bool _pointerDown = false;
  DateTime? _pointerDownAt;
  bool _activeDownWasStopTap = false;
  bool _handsFreeAfterStart = false;
  bool _cancelArmed = false;
  Offset _dragOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadCameras());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadToken++;
    _timer?.cancel();
    _timer = null;
    final preview = _previewController;
    _previewController = null;
    _disposePreviewController(preview);
    final merged = _previewMergedPath;
    _previewMergedPath = null;
    if (merged != null) unawaited(_deletePath(merged));
    final segments = _segments.map((segment) => segment.path).toList();
    _segments.clear();
    for (final path in segments) {
      if (path != merged) unawaited(_deletePath(path));
    }
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      try {
        controller.dispose().catchError((_) {});
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (_recording &&
          !_stopping &&
          !_finishing &&
          !_closing &&
          !_preparingPreview &&
          !_switchingCamera) {
        unawaited(_pauseToPreview());
      }
    }
  }

  bool get _isFront {
    final controller = _controller;
    if (controller != null) {
      return controller.description.lensDirection == CameraLensDirection.front;
    }
    if (_cameras.isNotEmpty && _cameraIndex < _cameras.length) {
      return _cameras[_cameraIndex].lensDirection == CameraLensDirection.front;
    }
    return false;
  }

  bool get _recordDisabled =>
      _initializing ||
      _error != null ||
      _closing ||
      _finishing ||
      _stopping ||
      _preparingPreview ||
      _starting ||
      _previewMode ||
      _controller == null ||
      !(_controller?.value.isInitialized ?? false);

  Duration get _liveElapsed {
    final started = _segmentStartedAt;
    if (_recording && started != null) {
      final total = _accumulated + DateTime.now().difference(started);
      return total > _maxDuration ? _maxDuration : total;
    }
    return _accumulated > _maxDuration ? _maxDuration : _accumulated;
  }

  Future<void> _loadCameras({int? index}) async {
    final token = ++_loadToken;
    if (mounted) {
      setState(() {
        _initializing = true;
        _error = null;
      });
    }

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
      if (old != null) {
        try {
          await old.dispose();
        } catch (_) {}
      }

      final controller = CameraController(
        _cameras[nextIndex],
        ResolutionPreset.medium,
        enableAudio: true,
      );
      await controller.initialize();
      if (!mounted || token != _loadToken) {
        try {
          await controller.dispose();
        } catch (_) {}
        return;
      }
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {}
      await _readZoomRange(controller);
      if (!mounted || token != _loadToken) {
        try {
          await controller.dispose();
        } catch (_) {}
        return;
      }
      setState(() {
        _cameraIndex = nextIndex;
        _controller = controller;
        _initializing = false;
        _torchOn = false;
        _screenLightOn = false;
      });
    } on CameraException catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _initializing = false;
        _error = _cameraErrorText(error);
      });
    } catch (_) {
      if (!mounted || token != _loadToken) return;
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

  Future<void> _readZoomRange(CameraController controller) async {
    var min = 1.0;
    var max = 1.0;
    try {
      min = await controller.getMinZoomLevel();
      max = await controller.getMaxZoomLevel();
    } catch (_) {}
    if (max < min) max = min;
    _minZoom = min;
    _maxZoom = max;
    _zoomLevel = min;
  }

  Future<void> _switchCamera() async {
    if (_switchingCamera ||
        _closing ||
        _finishing ||
        _stopping ||
        _preparingPreview ||
        _previewMode ||
        _initializing ||
        _starting ||
        _error != null ||
        _cameras.length < 2) {
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final next = (_cameraIndex + 1) % _cameras.length;
    final wasRecording = _recording;

    HapticFeedback.selectionClick();
    setState(() {
      _switchingCamera = true;
      _torchOn = false;
      _screenLightOn = false;
    });

    try {
      // Во время записи переключаем камеру без остановки ролика.
      await controller.setDescription(_cameras[next]);
      if (!mounted) return;
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {}
      await _readZoomRange(controller);
      try {
        await controller.setZoomLevel(_minZoom);
      } catch (_) {}
      if (!mounted) return;
      setState(() => _cameraIndex = next);
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, 'Не удалось переключить камеру', error: true);
      if (!wasRecording) unawaited(_loadCameras(index: _cameraIndex));
    } finally {
      if (mounted) {
        setState(() => _switchingCamera = false);
        if (_stopAfterSwitch && _recording) {
          _stopAfterSwitch = false;
          final limitReached = _stopLimitAfterSwitch;
          _stopLimitAfterSwitch = false;
          unawaited(_stopAndSend(limitReached: limitReached));
        }
      }
    }
  }

  Future<void> _toggleTorchOrLight() async {
    if (_previewMode ||
        _preparingPreview ||
        _switchingCamera ||
        _initializing ||
        _starting ||
        _stopping ||
        _finishing ||
        _closing) {
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    HapticFeedback.selectionClick();
    if (_isFront) {
      setState(() => _screenLightOn = !_screenLightOn);
      return;
    }

    final next = !_torchOn;
    setState(() => _torchOn = next);
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
    } catch (_) {
      if (!mounted) return;
      setState(() => _torchOn = !_torchOn);
      showAppSnack(context, 'Не удалось переключить вспышку', error: true);
    }
  }

  void _onZoomStart(ScaleStartDetails details) {
    _zoomStartValue = _zoomLevel;
  }

  void _onZoomUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount < 2) return;
    if (_previewMode || _switchingCamera || _stopping || _preparingPreview) {
      return;
    }
    final next = (_zoomStartValue * details.scale)
        .clamp(_minZoom, _maxZoom)
        .toDouble();
    if ((next - _zoomLevel).abs() < 0.01) return;
    setState(() => _zoomLevel = next);
    _queueZoom(next);
  }

  void _resetZoom() {
    if (_zoomLevel <= _minZoom + 0.01) return;
    HapticFeedback.selectionClick();
    setState(() => _zoomLevel = _minZoom);
    _queueZoom(_minZoom);
  }

  void _queueZoom(double target) {
    _pendingZoom = target;
    if (_zoomWriting) return;
    _zoomWriting = true;
    unawaited(_drainZoomQueue());
  }

  Future<void> _drainZoomQueue() async {
    try {
      while (_pendingZoom != null && mounted) {
        final next = _pendingZoom!;
        _pendingZoom = null;
        final controller = _controller;
        if (controller == null || !controller.value.isInitialized) break;
        try {
          await controller.setZoomLevel(next);
        } catch (_) {
          break;
        }
      }
    } finally {
      _zoomWriting = false;
      if (_pendingZoom != null && mounted && _controller != null && !_closing) {
        _zoomWriting = true;
        unawaited(_drainZoomQueue());
      }
    }
  }

  void _onRecordPointerDown(PointerDownEvent event) {
    if (_recordDisabled || _closing) return;
    HapticFeedback.selectionClick();
    _pointerDown = true;
    _pointerDownAt = DateTime.now();
    _dragOffset = Offset.zero;
    _cancelArmed = false;
    if (_recording) {
      _activeDownWasStopTap = true;
      return;
    }
    _activeDownWasStopTap = false;
    _handsFreeAfterStart = false;
    unawaited(_startRecording(handsFree: false));
  }

  void _onRecordPointerMove(PointerMoveEvent event) {
    if (!_pointerDown) return;
    _dragOffset += event.delta;
    if (!_recording && !_starting) return;

    final cancelNow =
        _dragOffset.dx < -72 && _dragOffset.dx.abs() > _dragOffset.dy.abs();
    if (cancelNow != _cancelArmed) {
      setState(() => _cancelArmed = cancelNow);
      if (cancelNow) HapticFeedback.mediumImpact();
    }

    if (!_locked &&
        !_handsFree &&
        !_cancelArmed &&
        _dragOffset.dy < -64 &&
        _dragOffset.dy.abs() > _dragOffset.dx.abs()) {
      _lockFromSwipe();
    }
  }

  void _lockFromSwipe() {
    if (_locked) return;
    _locked = true;
    _handsFreeAfterStart = true;
    if (_recording) _handsFree = true;
    HapticFeedback.mediumImpact();
    if (mounted) setState(() {});
  }

  void _onRecordPointerUp(PointerUpEvent event) {
    if (!_pointerDown) return;
    _pointerDown = false;
    final downAt = _pointerDownAt;
    _pointerDownAt = null;
    final wasCancel = _cancelArmed;
    final wasStopTap = _activeDownWasStopTap;
    _activeDownWasStopTap = false;
    _cancelArmed = false;
    _dragOffset = Offset.zero;
    if (mounted) setState(() {});

    if (wasCancel) {
      unawaited(_cancelAndClose());
      return;
    }
    if (_starting) {
      // Короткое нажатие: после старта запись продолжится без удержания.
      _handsFreeAfterStart = true;
      if (mounted) setState(() {});
      return;
    }
    if (!_recording) return;

    final isTap =
        downAt != null &&
        DateTime.now().difference(downAt) < const Duration(milliseconds: 280);
    if (isTap && !_handsFree && !_locked) {
      _handsFree = true;
      _handsFreeAfterStart = true;
      HapticFeedback.selectionClick();
      if (mounted) setState(() {});
      return;
    }

    if (_handsFree || _locked) {
      if (wasStopTap) {
        HapticFeedback.mediumImpact();
        unawaited(_stopAndSend());
      }
      return;
    }

    HapticFeedback.mediumImpact();
    unawaited(_stopAndSend());
  }

  void _onRecordPointerCancel(PointerCancelEvent event) {
    if (!_pointerDown) return;
    _pointerDown = false;
    _pointerDownAt = null;
    _activeDownWasStopTap = false;
    _cancelArmed = false;
    _dragOffset = Offset.zero;
    if (_starting) _handsFreeAfterStart = true;
    if (_recording && !_handsFree) _handsFree = true;
    if (mounted) setState(() {});
  }

  Future<void> _startRecording({required bool handsFree}) async {
    if (_starting ||
        _recording ||
        _stopping ||
        _finishing ||
        _preparingPreview ||
        _closing ||
        _previewMode) {
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    setState(() {
      _starting = true;
      _handsFreeAfterStart = handsFree;
      _handsFree = handsFree;
      _locked = false;
      _cancelArmed = false;
    });

    try {
      await controller.startVideoRecording(enablePersistentRecording: true);
    } catch (_) {
      if (!mounted) return;
      final pendingCancel = _cancelPending || _closing;
      _cancelPending = false;
      setState(() {
        _starting = false;
        _handsFree = false;
        _locked = false;
        _handsFreeAfterStart = false;
      });
      if (pendingCancel) {
        _closing = true;
        Navigator.of(context).pop();
        return;
      }
      showAppSnack(context, 'Не удалось начать запись видео', error: true);
      return;
    }

    if (!mounted) {
      try {
        await controller.stopVideoRecording();
      } catch (_) {}
      return;
    }

    if (_cancelPending || _closing) {
      _cancelPending = false;
      try {
        final file = await controller.stopVideoRecording();
        await _deletePath(file.path);
      } catch (_) {}
      await _cleanupFiles();
      if (!mounted) return;
      _closing = true;
      Navigator.of(context).pop();
      return;
    }

    final handsFreeNow = _handsFreeAfterStart || handsFree;
    setState(() {
      _starting = false;
      _recording = true;
      _handsFree = handsFreeNow;
      if (!handsFreeNow) _locked = false;
      _segmentStartedAt = DateTime.now();
    });
    _startTicker();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !_recording) return;
      if (_liveElapsed.inMilliseconds >= _maxDuration.inMilliseconds) {
        unawaited(_stopAndSend(limitReached: true));
        return;
      }
      setState(() {});
    });
  }

  Future<void> _stopAndSend({bool limitReached = false}) async {
    if (_stopping || _finishing || _closing || _preparingPreview) return;
    if (!_recording) return;
    if (_switchingCamera) {
      _stopAfterSwitch = true;
      if (limitReached) _stopLimitAfterSwitch = true;
      return;
    }

    _timer?.cancel();
    _timer = null;
    final controller = _controller;
    final started = _segmentStartedAt;
    final segmentElapsed = started == null
        ? Duration.zero
        : DateTime.now().difference(started);
    final allowed = _maxDuration - _accumulated;
    final segmentDuration = segmentElapsed > allowed ? allowed : segmentElapsed;

    setState(() {
      _recording = false;
      _handsFree = false;
      _locked = false;
      _stopping = true;
      _segmentStartedAt = null;
      _cancelArmed = false;
      _dragOffset = Offset.zero;
      _pointerDown = false;
      _pointerDownAt = null;
      _activeDownWasStopTap = false;
    });

    XFile? file;
    try {
      file = await controller?.stopVideoRecording();
    } catch (_) {
      file = null;
    }
    if (!mounted) {
      if (file != null) await _deletePath(file.path);
      return;
    }
    if (file == null) {
      setState(() => _stopping = false);
      showAppSnack(context, 'Не удалось сохранить видеосообщение', error: true);
      return;
    }

    final totalMs =
        _accumulated.inMilliseconds + segmentDuration.inMilliseconds;
    if (totalMs < 1000 && _segments.isEmpty) {
      await _deletePath(file.path);
      if (!mounted) return;
      setState(() => _stopping = false);
      showAppSnack(
        context,
        'Удерживайте кнопку дольше, чтобы записать видеосообщение',
      );
      return;
    }

    _segments.add(XFile(file.path));
    _accumulated += segmentDuration;
    if (_accumulated > _maxDuration) _accumulated = _maxDuration;
    if (limitReached && mounted) {
      showAppSnack(context, 'Максимальная длина видеосообщения — 1 минута');
    }
    await _finishAndSendCurrent();
  }

  Future<void> _pauseToPreview() async {
    if (_closing ||
        _finishing ||
        _stopping ||
        _preparingPreview ||
        _switchingCamera) {
      return;
    }
    if (!_recording) return;

    _timer?.cancel();
    _timer = null;
    final controller = _controller;
    final started = _segmentStartedAt;
    final segmentElapsed = started == null
        ? Duration.zero
        : DateTime.now().difference(started);
    final allowed = _maxDuration - _accumulated;
    final segmentDuration = segmentElapsed > allowed ? allowed : segmentElapsed;

    setState(() {
      _recording = false;
      _handsFree = false;
      _locked = false;
      _stopping = true;
      _segmentStartedAt = null;
      _cancelArmed = false;
      _dragOffset = Offset.zero;
      _pointerDown = false;
      _pointerDownAt = null;
      _activeDownWasStopTap = false;
    });

    XFile? file;
    try {
      file = await controller?.stopVideoRecording();
    } catch (_) {
      file = null;
    }
    if (!mounted) {
      if (file != null) await _deletePath(file.path);
      return;
    }
    if (file == null) {
      setState(() => _stopping = false);
      showAppSnack(context, 'Не удалось сохранить видеосообщение', error: true);
      return;
    }

    _segments.add(XFile(file.path));
    _accumulated += segmentDuration;
    if (_accumulated > _maxDuration) _accumulated = _maxDuration;

    final torchWasOn = _torchOn;
    _torchOn = false;
    if (torchWasOn) {
      try {
        await controller?.setFlashMode(FlashMode.off);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _stopping = false;
      _screenLightOn = false;
    });
    await _enterPreview();
  }

  Future<void> _finishAndSendCurrent() async {
    if (_closing) return;
    if (mounted) setState(() => _finishing = true);
    try {
      final finalPath = await _resolveFinalPath();
      if (!mounted) {
        await _deletePath(finalPath);
        return;
      }
      final seconds = _secondsFrom(_accumulated);
      _closing = true;
      Navigator.of(
        context,
      ).pop(VideoNoteResult(file: XFile(finalPath), durationSeconds: seconds));
    } on VideoNoteConcatException catch (error) {
      if (!mounted) return;
      setState(() {
        _finishing = false;
        _stopping = false;
      });
      showAppSnack(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _finishing = false;
        _stopping = false;
      });
      showAppSnack(
        context,
        'Не удалось подготовить видеосообщение',
        error: true,
      );
    }
  }

  Future<void> _enterPreview() async {
    if (!mounted || _closing || _segments.isEmpty) return;
    setState(() {
      _preparingPreview = true;
      _previewError = false;
    });
    await _clearPreview();
    if (!mounted || _closing) {
      if (mounted) setState(() => _preparingPreview = false);
      return;
    }

    String? path;
    var merged = false;
    if (_segments.length > 1) {
      try {
        final dir = await _videoNotesDir();
        final output = _joinPath(
          dir.path,
          'preview_${DateTime.now().microsecondsSinceEpoch}.mp4',
        );
        path = await VideoNoteConcat.concat(
          _segments.map((segment) => segment.path).toList(growable: false),
          output,
        );
        merged = true;
      } on VideoNoteConcatException {
        path = _segments.last.path;
        merged = false;
      } catch (_) {
        path = _segments.last.path;
        merged = false;
      }
    } else {
      path = _segments.first.path;
    }

    if (!mounted || _closing) {
      if (merged) await _deletePath(path);
      if (mounted) setState(() => _preparingPreview = false);
      return;
    }

    try {
      final controller = VideoPlayerController.file(File(path));
      try {
        await controller.initialize();
        await controller.setLooping(true);
        await controller.setVolume(1);
      } catch (_) {
        _disposePreviewController(controller);
        rethrow;
      }
      if (!mounted || _closing) {
        _disposePreviewController(controller);
        if (merged) await _deletePath(path);
        if (mounted) setState(() => _preparingPreview = false);
        return;
      }
      setState(() {
        _previewController = controller;
        _previewPath = path;
        _previewIsMerged = merged;
        _previewMergedPath = merged ? path : null;
        _previewMuted = false;
        _previewError = false;
        _previewMode = true;
        _preparingPreview = false;
      });
      unawaited(controller.play().catchError((_) {}));
    } catch (_) {
      if (merged) await _deletePath(path);
      if (!mounted) return;
      setState(() {
        _previewController = null;
        _previewPath = _segments.isNotEmpty ? _segments.last.path : null;
        _previewIsMerged = false;
        _previewMergedPath = null;
        _previewError = true;
        _previewMode = true;
        _preparingPreview = false;
      });
    }
  }

  Future<void> _clearPreview({bool deleteMergedFile = true}) async {
    final controller = _previewController;
    _previewController = null;
    if (controller != null) {
      try {
        await controller.pause();
      } catch (_) {}
      _disposePreviewController(controller);
    }
    if (deleteMergedFile) {
      final merged = _previewMergedPath;
      _previewMergedPath = null;
      if (merged != null) await _deletePath(merged);
    }
    _previewPath = null;
    _previewIsMerged = false;
    _previewMode = false;
    _previewError = false;
    _previewMuted = false;
  }

  Future<void> _resumeFromPreview() async {
    if (!_previewMode || _finishing || _closing || _preparingPreview) return;
    if ((_maxDuration - _accumulated).inMilliseconds < 500) {
      showAppSnack(context, 'Достигнута максимальная длина видеосообщения');
      return;
    }
    HapticFeedback.selectionClick();
    await _clearPreview();
    if (!mounted || _closing) return;
    setState(() {
      _previewMode = false;
      _previewError = false;
    });
    await _startRecording(handsFree: true);
  }

  Future<void> _sendFromPreview() async {
    if (_finishing || _closing || _preparingPreview || !_previewMode) return;
    if (_accumulated.inMilliseconds < 1000) {
      showAppSnack(
        context,
        'Видеосообщение слишком короткое — продолжите запись',
      );
      return;
    }
    setState(() => _finishing = true);
    try {
      String finalPath;
      if (_previewIsMerged && _previewPath != null) {
        finalPath = _previewPath!;
        final raw = _segments
            .map((segment) => segment.path)
            .toList(growable: false);
        _segments.clear();
        for (final path in raw) {
          if (path != finalPath) await _deletePath(path);
        }
        // Объединённый файл предпросмотра становится результатом.
        _previewMergedPath = null;
      } else {
        try {
          await _previewController?.pause();
        } catch (_) {}
        finalPath = await _resolveFinalPath();
      }
      if (!mounted) {
        await _deletePath(finalPath);
        return;
      }
      final seconds = _secondsFrom(_accumulated);
      _closing = true;
      Navigator.of(
        context,
      ).pop(VideoNoteResult(file: XFile(finalPath), durationSeconds: seconds));
    } on VideoNoteConcatException catch (error) {
      if (!mounted) return;
      setState(() => _finishing = false);
      showAppSnack(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _finishing = false);
      showAppSnack(context, 'Не удалось отправить видеосообщение', error: true);
    }
  }

  Future<void> _cancelAndClose() async {
    if (_closing ||
        _finishing ||
        _stopping ||
        _preparingPreview ||
        _switchingCamera) {
      return;
    }
    if (_starting) {
      _cancelPending = true;
      _pointerDown = false;
      _pointerDownAt = null;
      _cancelArmed = false;
      _dragOffset = Offset.zero;
      if (mounted) setState(() {});
      return;
    }

    _closing = true;
    _pointerDown = false;
    _pointerDownAt = null;
    _cancelArmed = false;
    _dragOffset = Offset.zero;
    _timer?.cancel();
    _timer = null;

    if (_recording) {
      _recording = false;
      _handsFree = false;
      _locked = false;
      _segmentStartedAt = null;
      try {
        final file = await _controller?.stopVideoRecording();
        if (file != null) await _deletePath(file.path);
      } catch (_) {}
    }
    if (_torchOn) {
      _torchOn = false;
      try {
        await _controller?.setFlashMode(FlashMode.off);
      } catch (_) {}
    }
    await _cleanupFiles();
    _accumulated = Duration.zero;
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _togglePreviewPlayback() async {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized) return;
    HapticFeedback.selectionClick();
    try {
      if (controller.value.isPlaying) {
        await controller.pause();
      } else {
        await controller.setLooping(true);
        await controller.play();
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  void _togglePreviewMuted() {
    if (_previewController == null) return;
    HapticFeedback.selectionClick();
    setState(() => _previewMuted = !_previewMuted);
    _previewController?.setVolume(_previewMuted ? 0 : 1).catchError((_) {});
  }

  Future<String> _resolveFinalPath() async {
    if (_segments.isEmpty) {
      throw const VideoNoteConcatException('Нет записи');
    }
    if (_segments.length == 1) {
      final single = _segments.first.path;
      _segments.clear();
      return single;
    }
    final dir = await _videoNotesDir();
    final output = _joinPath(
      dir.path,
      'note_${DateTime.now().microsecondsSinceEpoch}.mp4',
    );
    final merged = await VideoNoteConcat.concat(
      _segments.map((segment) => segment.path).toList(growable: false),
      output,
    );
    final raw = _segments
        .map((segment) => segment.path)
        .toList(growable: false);
    _segments.clear();
    for (final path in raw) {
      if (path != merged) await _deletePath(path);
    }
    return merged;
  }

  Future<void> _cleanupFiles() async {
    final preview = _previewController;
    _previewController = null;
    if (preview != null) {
      try {
        await preview.pause();
      } catch (_) {}
      _disposePreviewController(preview);
    }
    final merged = _previewMergedPath;
    _previewMergedPath = null;
    _previewPath = null;
    _previewIsMerged = false;
    _previewMode = false;
    _previewError = false;
    _previewMuted = false;
    final paths = _segments
        .map((segment) => segment.path)
        .toList(growable: false);
    _segments.clear();
    for (final path in paths) {
      if (path != merged) await _deletePath(path);
    }
    if (merged != null) await _deletePath(merged);
  }

  Future<Directory> _videoNotesDir() async {
    final temp = await getTemporaryDirectory();
    final dir = Directory('${temp.path}${Platform.pathSeparator}video_notes');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _joinPath(String dir, String name) =>
      '$dir${Platform.pathSeparator}$name';

  Future<void> _deletePath(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  void _disposePreviewController(VideoPlayerController? controller) {
    if (controller == null) return;
    try {
      controller.dispose().catchError((_) {});
    } catch (_) {}
  }

  String _clock(Duration value) {
    final total = value.inSeconds < 0 ? 0 : value.inSeconds;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  String _remainingClock(Duration elapsed) {
    final remainingMs = _maxDuration.inMilliseconds - elapsed.inMilliseconds;
    final seconds = remainingMs <= 0 ? 0 : (remainingMs / 1000).ceil();
    return _clock(Duration(seconds: seconds));
  }

  int _secondsFrom(Duration value) {
    return (value.inMilliseconds / 1000)
        .round()
        .clamp(1, VideoNoteRecorderScreen.maxSeconds)
        .toInt();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final onAccent = scheme.onPrimary;
    final screenLight = _screenLightOn && _isFront && !_previewMode;
    final fg = screenLight ? const Color(0xFF12161D) : Colors.white;
    final screen = MediaQuery.sizeOf(context);
    final circle = math.min(
      screen.width * 0.72,
      math.min(screen.height * 0.40, 320.0),
    );
    final live = _liveElapsed;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_cancelAndClose());
      },
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Подсветка экрана для фронтальной камеры в темноте.
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: screenLight ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  child: const ColoredBox(color: Color(0xFFF7F9FC)),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _buildTopBar(fg, accent, screenLight),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildStatusPill(accent, live),
                            const SizedBox(height: 14),
                            _buildCircle(
                              circle: circle,
                              fg: fg,
                              accent: accent,
                              onAccent: onAccent,
                              screenLight: screenLight,
                              live: live,
                            ),
                            const SizedBox(height: 16),
                            _buildHint(screenLight),
                          ],
                        ),
                      ),
                    ),
                    _previewMode
                        ? _buildPreviewControls(accent, onAccent)
                        : _buildRecordControls(accent, onAccent, screenLight),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(Color fg, Color accent, bool screenLight) {
    final cancelMode =
        _recording ||
        _starting ||
        _stopping ||
        _previewMode ||
        _preparingPreview ||
        _accumulated > Duration.zero;
    final canCancel =
        !(_finishing ||
            _preparingPreview ||
            _switchingCamera ||
            _closing ||
            _stopping);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: _GlassRoundButton(
                icon: cancelMode
                    ? Icons.delete_outline_rounded
                    : Icons.close_rounded,
                tooltip: cancelMode ? 'Отменить запись' : 'Закрыть',
                tint: cancelMode && _recording
                    ? const Color(0xFFFF8A8A)
                    : Colors.white,
                onTap: canCancel ? _cancelAndClose : null,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'Видеосообщение',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fg,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    shadows: screenLight
                        ? null
                        : [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 8,
                            ),
                          ],
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              height: 44,
              child: _buildTopRightButton(accent, screenLight),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopRightButton(Color accent, bool screenLight) {
    final scheme = Theme.of(context).colorScheme;
    if (_previewMode) {
      final ready = _previewController?.value.isInitialized ?? false;
      if (!ready) return const SizedBox.shrink();
      return _GlassRoundButton(
        icon: _previewMuted
            ? Icons.volume_off_rounded
            : Icons.volume_up_rounded,
        tooltip: _previewMuted
            ? 'Включить звук предпросмотра'
            : 'Отключить звук предпросмотра',
        active: _previewMuted,
        accent: accent,
        onAccent: scheme.onPrimary,
        onTap: _togglePreviewMuted,
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    final front = _isFront;
    final active = front ? _screenLightOn : _torchOn;
    final enabled =
        !(_initializing ||
            _switchingCamera ||
            _starting ||
            _stopping ||
            _preparingPreview ||
            _finishing ||
            _closing);
    return _GlassRoundButton(
      icon: front
          ? (active ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded)
          : (active ? Icons.flash_on_rounded : Icons.flash_off_rounded),
      tooltip: front
          ? (active ? 'Выключить подсветку экрана' : 'Подсветить экран')
          : (active ? 'Выключить вспышку' : 'Включить вспышку'),
      active: active,
      accent: accent,
      onAccent: scheme.onPrimary,
      onTap: enabled ? _toggleTorchOrLight : null,
    );
  }

  Widget _buildStatusPill(Color accent, Duration live) {
    Widget leading;
    String text;
    if (_finishing) {
      leading = const _SmallSpinner();
      text = 'Отправляем…';
    } else if (_preparingPreview) {
      leading = const _SmallSpinner();
      text = 'Готовим предпросмотр…';
    } else if (_stopping) {
      leading = const _SmallSpinner();
      text = 'Сохраняем запись…';
    } else if (_previewMode) {
      leading = Icon(
        Icons.play_circle_fill_rounded,
        size: 15,
        color: accent.withValues(alpha: 0.95),
      );
      text = 'Предпросмотр · ${_clock(_accumulated)}';
    } else if (_recording || _starting) {
      final wave = (live.inMilliseconds % 1000) / 1000;
      final opacity = 0.45 + 0.55 * (0.5 + 0.5 * math.cos(wave * 2 * math.pi));
      leading = Opacity(
        opacity: opacity,
        child: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: _recordColor,
          ),
        ),
      );
      text = '${_clock(live)} · осталось ${_remainingClock(live)}';
    } else if (_accumulated > Duration.zero) {
      leading = Icon(
        Icons.videocam_rounded,
        size: 15,
        color: Colors.white.withValues(alpha: 0.72),
      );
      text = 'Записано ${_clock(_accumulated)} · до ${_clock(_maxDuration)}';
    } else {
      leading = Icon(
        Icons.videocam_rounded,
        size: 15,
        color: Colors.white.withValues(alpha: 0.72),
      );
      text = 'Кружок · до ${_clock(_maxDuration)}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading,
          const SizedBox(width: 7),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (_locked) ...[
            const SizedBox(width: 7),
            const Icon(Icons.lock_rounded, size: 14, color: Color(0xFF8CC4FF)),
          ],
        ],
      ),
    );
  }

  Widget _buildCircle({
    required double circle,
    required Color fg,
    required Color accent,
    required Color onAccent,
    required bool screenLight,
    required Duration live,
  }) {
    final progress = _previewMode
        ? 1.0
        : (_recording || _starting)
        ? (live.inMilliseconds / _maxDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final ringColor = _cancelArmed
        ? _recordColor
        : (_locked ? const Color(0xFF6AB4FF) : accent);
    final trackColor = fg.withValues(alpha: screenLight ? 0.16 : 0.24);
    final showZoom =
        !_previewMode &&
        _zoomLevel > _minZoom + 0.04 &&
        !_switchingCamera &&
        !_preparingPreview;

    return SizedBox.square(
      dimension: circle + 10,
      child: CustomPaint(
        painter: _RecorderRingPainter(
          progress: progress.toDouble(),
          color: ringColor,
          trackColor: trackColor,
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: ClipOval(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_previewMode)
                  _buildPreviewContent()
                else
                  _buildCameraContent(circle),
                if (showZoom)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Center(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _resetZoom,
                        child: _GlassPill(
                          child: Text(
                            '${_zoomLevel.toStringAsFixed(1)}×',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_cancelArmed) ...[
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: _recordColor.withValues(alpha: 0.40),
                      ),
                    ),
                  ),
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: 48,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
                if (_switchingCamera)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: Color.fromRGBO(0, 0, 0, 0.20),
                        child: Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_preparingPreview)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: Color.fromRGBO(0, 0, 0, 0.38),
                        child: Center(
                          child: SizedBox(
                            width: 30,
                            height: 30,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCameraContent(double size) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return _buildPlaceholder(loading: _initializing && _error == null);
    }
    final aspect = controller.value.aspectRatio;
    final previewAspect = aspect > 0 ? 1 / aspect : 1.0;
    final width = previewAspect >= 1 ? size * previewAspect : size;
    final height = previewAspect >= 1 ? size : size / previewAspect;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: _onZoomStart,
      onScaleUpdate: _onZoomUpdate,
      onScaleEnd: (_) {},
      child: AnimatedScale(
        scale: _switchingCamera ? 0.90 : 1.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _switchingCamera ? 0.45 : 1.0,
          duration: const Duration(milliseconds: 160),
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: width,
              height: height,
              // CameraPreview сам зеркалит фронтальную камеру.
              child: CameraPreview(controller),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewContent() {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _togglePreviewPlayback,
        child: _buildPlaceholder(loading: false),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePreviewPlayback,
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final initialized = value.isInitialized;
          final playing = initialized && value.isPlaying;
          return Stack(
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
                _buildPlaceholder(loading: false),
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
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: playing ? 0 : 1,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.38),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 40,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPlaceholder({required bool loading}) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A5872), Color(0xFF242D3D), Color(0xFF151B26)],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              )
            : Icon(
                Icons.videocam_off_rounded,
                size: 46,
                color: Colors.white.withValues(alpha: 0.62),
              ),
      ),
    );
  }

  Widget _buildHint(bool screenLight) {
    String text;
    IconData? icon;
    Color? accentBg;
    if (_error != null) {
      text = _error!;
      icon = Icons.error_outline_rounded;
    } else if (_closing) {
      text = 'Закрываем…';
    } else if (_finishing) {
      text = 'Отправляем видеосообщение…';
    } else if (_preparingPreview) {
      text = 'Готовим предпросмотр…';
    } else if (_stopping) {
      text = 'Сохраняем запись…';
    } else if (_starting) {
      text = 'Начинаем запись…';
    } else if (_cancelArmed) {
      text = 'Отпустите, чтобы отменить запись';
      icon = Icons.delete_outline_rounded;
      accentBg = _recordColor;
    } else if (_previewMode) {
      if (_previewError) {
        text = 'Не удалось открыть предпросмотр · отправьте или продолжите';
        icon = Icons.info_outline_rounded;
      } else {
        text = 'Нажмите на видео, чтобы поставить паузу';
        icon = Icons.touch_app_rounded;
      }
    } else if (_locked) {
      text = 'Запись закреплена · нажмите на кнопку, чтобы отправить';
      icon = Icons.lock_rounded;
    } else if (_recording && _handsFree) {
      text = 'Запись без рук · нажмите на кнопку, чтобы остановить и отправить';
    } else if (_recording) {
      text = 'Отпустите — отправить · свайп вверх — закрепить · влево — отмена';
    } else if (_initializing) {
      text = 'Включаем камеру…';
    } else if (_accumulated > Duration.zero) {
      text = 'Нажмите, чтобы продолжить запись, или откройте предпросмотр';
    } else {
      text =
          'Нажмите, чтобы записать · удерживайте и отпустите, чтобы отправить';
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 350),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: accentBg != null
                  ? accentBg.withValues(alpha: 0.78)
                  : Colors.black.withValues(alpha: 0.46),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: Colors.white),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null && !_initializing) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _closing ? null : () => unawaited(_loadCameras()),
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Повторить'),
              style: TextButton.styleFrom(
                foregroundColor: screenLight
                    ? const Color(0xFF1B4F9C)
                    : Colors.white,
                backgroundColor: Colors.black.withValues(
                  alpha: screenLight ? 0.08 : 0.38,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecordControls(Color accent, Color onAccent, bool screenLight) {
    final controller = _controller;
    final canSwitch =
        _cameras.length > 1 &&
        !_initializing &&
        _error == null &&
        !_switchingCamera &&
        !_closing &&
        !_finishing &&
        !_stopping &&
        !_preparingPreview &&
        !_previewMode &&
        !_starting &&
        controller != null &&
        controller.value.isInitialized;
    final busy = _starting || _stopping || _preparingPreview || _finishing;
    Widget rightSlot;
    if (_closing) {
      rightSlot = const SizedBox.shrink();
    } else if (_recording) {
      final canPause =
          !_starting &&
          !_switchingCamera &&
          !_closing &&
          !_finishing &&
          !_stopping &&
          !_preparingPreview;
      rightSlot = _GlassRoundButton(
        icon: Icons.pause_rounded,
        tooltip: 'Пауза и предпросмотр',
        size: 52,
        onTap: canPause ? _pauseToPreview : null,
      );
    } else if (busy) {
      rightSlot = const Padding(
        padding: EdgeInsets.all(14),
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: Colors.white70,
        ),
      );
    } else if (_accumulated > Duration.zero && _segments.isNotEmpty) {
      rightSlot = _GlassRoundButton(
        icon: Icons.play_arrow_rounded,
        tooltip: 'Предпросмотр',
        size: 52,
        onTap: (_switchingCamera || _finishing || _stopping)
            ? null
            : () => unawaited(_enterPreview()),
      );
    } else if (_zoomLevel > _minZoom + 0.05 && controller != null) {
      rightSlot = _GlassRoundButton(
        icon: Icons.zoom_out_map_rounded,
        tooltip: 'Сбросить приближение',
        size: 52,
        onTap: _resetZoom,
      );
    } else {
      rightSlot = const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: Center(
              child: _GlassRoundButton(
                icon: Icons.cameraswitch_rounded,
                tooltip: 'Переключить камеру',
                size: 52,
                turns: _switchingCamera ? 0.5 : 0.0,
                onTap: canSwitch ? _switchCamera : null,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: _RecordButton(
                enabled: !_recordDisabled && !_closing,
                recording: _recording,
                busy: busy,
                locked: _locked,
                cancelArmed: _cancelArmed,
                foreground: screenLight
                    ? const Color(0xFF12161D)
                    : Colors.white,
                screenLight: screenLight,
                onPointerDown: _onRecordPointerDown,
                onPointerMove: _onRecordPointerMove,
                onPointerUp: _onRecordPointerUp,
                onPointerCancel: _onRecordPointerCancel,
              ),
            ),
          ),
          SizedBox(width: 56, height: 56, child: Center(child: rightSlot)),
        ],
      ),
    );
  }

  Widget _buildPreviewControls(Color accent, Color onAccent) {
    final disabled = _finishing || _closing || _preparingPreview;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.48),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: disabled ? null : _sendFromPreview,
                    icon: _finishing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 19),
                    label: Text(_finishing ? 'Отправляем…' : 'Отправить'),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: onAccent,
                      disabledBackgroundColor: accent.withValues(alpha: 0.55),
                      disabledForegroundColor: onAccent.withValues(alpha: 0.85),
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: disabled ? null : _resumeFromPreview,
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: const Text('Продолжить'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white.withValues(alpha: 0.92),
                        disabledForegroundColor: Colors.white38,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    TextButton.icon(
                      onPressed: disabled ? null : _cancelAndClose,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Удалить'),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF7A7A),
                        disabledForegroundColor: Colors.white38,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallSpinner extends StatelessWidget {
  const _SmallSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 13,
      height: 13,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
  }
}

class _GlassRoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final bool active;
  final Color? accent;
  final Color? onAccent;
  final Color? tint;
  final double turns;

  const _GlassRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 44,
    this.active = false,
    this.accent,
    this.onAccent,
    this.tint,
    this.turns = 0,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeBg = accent ?? scheme.primary;
    final activeFg = onAccent ?? scheme.onPrimary;
    final disabled = onTap == null;
    final iconColor = disabled
        ? Colors.white
        : active
        ? activeFg
        : (tint ?? Colors.white);
    return Semantics(
      button: true,
      enabled: !disabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Opacity(
          opacity: disabled ? 0.38 : 1,
          child: Material(
            color: active ? activeBg : Colors.black.withValues(alpha: 0.44),
            shape: CircleBorder(
              side: BorderSide(
                color: active
                    ? Colors.white.withValues(alpha: 0.24)
                    : Colors.white.withValues(alpha: 0.14),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: size,
                height: size,
                child: Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: turns),
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) => Transform.rotate(
                      angle: value * 2 * math.pi,
                      child: child,
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      child: Icon(
                        icon,
                        key: ValueKey<IconData>(icon),
                        size: size * 0.48,
                        color: iconColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  static const Color _color = Color(0xFFE5484D);

  final bool enabled;
  final bool recording;
  final bool busy;
  final bool locked;
  final bool cancelArmed;
  final bool screenLight;
  final Color foreground;
  final PointerDownEventListener onPointerDown;
  final PointerMoveEventListener onPointerMove;
  final PointerUpEventListener onPointerUp;
  final PointerCancelEventListener onPointerCancel;

  const _RecordButton({
    required this.enabled,
    required this.recording,
    required this.busy,
    required this.locked,
    required this.cancelArmed,
    required this.screenLight,
    required this.foreground,
    required this.onPointerDown,
    required this.onPointerMove,
    required this.onPointerUp,
    required this.onPointerCancel,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = cancelArmed
        ? _color
        : (locked ? const Color(0xFF6AB4FF) : foreground);
    return Semantics(
      button: true,
      enabled: enabled,
      label: recording
          ? 'Остановить и отправить видеосообщение'
          : 'Записать видеосообщение',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: onPointerDown,
        onPointerMove: onPointerMove,
        onPointerUp: onPointerUp,
        onPointerCancel: onPointerCancel,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: enabled ? 1 : 0.62,
          child: AnimatedScale(
            scale: cancelArmed ? 0.92 : (recording ? 1.02 : 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: 92,
              height: 92,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withValues(
                        alpha: screenLight ? 0.06 : 0.20,
                      ),
                      border: Border.all(color: borderColor, width: 4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: screenLight ? 0.12 : 0.28,
                          ),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Center(
                      child: busy
                          ? const SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.6,
                                color: _color,
                              ),
                            )
                          : AnimatedContainer(
                              duration: const Duration(milliseconds: 170),
                              curve: Curves.easeOutCubic,
                              width: recording ? 32 : 60,
                              height: recording ? 32 : 60,
                              decoration: BoxDecoration(
                                color: _color,
                                borderRadius: BorderRadius.circular(
                                  recording ? 9 : 999,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: _color.withValues(alpha: 0.30),
                                    blurRadius: 12,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                  if (locked)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF2F7DF6),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.lock_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.black.withValues(alpha: 0.52),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: child,
    );
  }
}

class _RecorderRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  const _RecorderRingPainter({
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
      ..strokeWidth = 4
      ..color = trackColor;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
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
  bool shouldRepaint(covariant _RecorderRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}

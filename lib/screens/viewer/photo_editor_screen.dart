import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/image_picker_helper.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../widgets/empty_state.dart';

/// Редактор фото перед отправкой: поворот, отражение, кадрирование и зум.
///
/// Работает без сторонних библиотек: картинка декодируется через dart:ui,
/// а результат сохраняется в PNG. Если файл получается больше 5 МБ, сторона
/// кадра уменьшается и кодирование повторяется.
class PhotoEditorScreen extends StatefulWidget {
  final LocalImage image;

  const PhotoEditorScreen({super.key, required this.image});

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  static const double _maxExportSide = 1600;
  static const int _maxBytes = 5 * 1024 * 1024;
  static const int _targetBytes = 4 * 1024 * 1024;

  ui.Image? _image;
  String? _error;
  bool _saving = false;

  double _angle = 0;
  bool _flipped = false;
  double _zoom = 1;
  // Смещение в долях стороны кадра: так оно не зависит от размера экрана
  // и одинаково применяется к превью и к экспорту.
  Offset _pan = Offset.zero;
  double? _ratio;
  String _ratioId = 'original';

  bool get _rotated => (_angle ~/ 90) % 2 == 1;

  double get _imageAspect {
    final image = _image;
    if (image == null) return 1;
    final width = _rotated ? image.height : image.width;
    final height = _rotated ? image.width : image.height;
    return width / height;
  }

  double get _stageAspect => _ratio ?? _imageAspect;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.image.upload.bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось открыть изображение');
    }
  }

  double _baseScale(Size stage) {
    final image = _image;
    if (image == null) return 1;
    final width = _rotated ? image.height.toDouble() : image.width.toDouble();
    final height = _rotated ? image.width.toDouble() : image.height.toDouble();
    if (width <= 0 || height <= 0) return 1;
    if (_ratio != null) {
      return math.max(stage.width / width, stage.height / height);
    }
    return math.min(stage.width / width, stage.height / height);
  }

  Offset _clampPan(Offset value, Size stage) {
    final image = _image;
    if (image == null || stage.width <= 0 || stage.height <= 0) {
      return Offset.zero;
    }
    final width = _rotated ? image.height.toDouble() : image.width.toDouble();
    final height = _rotated ? image.width.toDouble() : image.height.toDouble();
    final scale = _baseScale(stage) * _zoom;
    final maxX = math.max(0.0, (width * scale - stage.width) / 2);
    final maxY = math.max(0.0, (height * scale - stage.height) / 2);
    return Offset(
      clampDouble(value.dx, -maxX / stage.width, maxX / stage.width),
      clampDouble(value.dy, -maxY / stage.height, maxY / stage.height),
    );
  }

  void _rotate(double delta) {
    setState(() {
      _angle = (_angle + delta + 360) % 360;
      _pan = Offset.zero;
    });
  }

  void _reset() {
    setState(() {
      _angle = 0;
      _flipped = false;
      _zoom = 1;
      _pan = Offset.zero;
      _ratio = null;
      _ratioId = 'original';
    });
  }

  void _setRatio(String id, double? ratio) {
    if (_ratioId == id) return;
    setState(() {
      _ratioId = id;
      _ratio = ratio;
      _zoom = 1;
      _pan = Offset.zero;
    });
  }

  Future<void> _save() async {
    if (_saving || _image == null) return;
    setState(() => _saving = true);
    try {
      final aspect = _stageAspect;
      Uint8List? bytes;
      var side = _maxExportSide;

      // PNG без потерь может весить много. Уменьшаем кадр, пока не влезем
      // в лимит сервера (5 МБ), оставляя запас на multipart-обвязку.
      for (var attempt = 0; attempt < 5; attempt++) {
        final int width;
        final int height;
        if (aspect >= 1) {
          width = math.max(1, side.round());
          height = math.max(1, (side / aspect).round());
        } else {
          height = math.max(1, side.round());
          width = math.max(1, (side * aspect).round());
        }
        bytes = await _renderPng(width, height);
        if (bytes.length <= _targetBytes) break;
        side *= 0.8;
      }

      if (bytes == null || bytes.length > _maxBytes) {
        throw const _EditorException(
          'Не удалось сохранить фото в пределах 5 МБ',
        );
      }
      if (!mounted) return;

      final baseName = widget.image.upload.filename
          .replaceAll(RegExp(r'\.[^.]+$'), '')
          .trim();
      Navigator.of(context).pop(
        UploadData(
          bytes: bytes,
          filename: '${baseName.isEmpty ? 'photo' : baseName}-edited.png',
          mimeType: 'image/png',
        ),
      );
    } on _EditorException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, 'Не удалось сохранить изображение', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<Uint8List> _renderPng(int width, int height) async {
    final recorder = ui.PictureRecorder();
    final size = Size(width.toDouble(), height.toDouble());
    final painter = _PhotoPainter(
      image: _image!,
      angle: _angle,
      flipped: _flipped,
      zoom: _zoom,
      pan: _pan,
      crop: _ratio != null,
    );
    painter.paint(ui.Canvas(recorder), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const _EditorException('Не удалось сохранить изображение');
      }
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return PopScope(
      // Пока идёт экспорт, картинку нельзя закрыть: иначе она освободится
      // посреди отрисовки.
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: const Color(0xFF101218),
        appBar: AppBar(
          backgroundColor: const Color(0xFF101218),
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Отменить',
            onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded),
          ),
          title: const Text('Редактирование фото'),
          actions: [
            TextButton(
              onPressed: _saving || image == null ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Готово',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              )
            : image == null
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final stage = _fitStage(
                          Size(constraints.maxWidth, constraints.maxHeight),
                          _stageAspect,
                        );
                        return Center(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (details) {
                              setState(() {
                                _pan = _clampPan(
                                  _pan +
                                      Offset(
                                        details.delta.dx / stage.width,
                                        details.delta.dy / stage.height,
                                      ),
                                  stage,
                                );
                              });
                            },
                            child: SizedBox(
                              width: stage.width,
                              height: stage.height,
                              child: ClipRect(
                                child: CustomPaint(
                                  painter: _PhotoPainter(
                                    image: image,
                                    angle: _angle,
                                    flipped: _flipped,
                                    zoom: _zoom,
                                    pan: _pan,
                                    crop: _ratio != null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  _buildControls(context),
                ],
              ),
      ),
    );
  }

  Size _fitStage(Size available, double aspect) {
    final maxWidth = math.max(1.0, available.width - 24);
    final maxHeight = math.max(1.0, available.height - 24);
    var width = maxWidth;
    var height = width / aspect;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * aspect;
    }
    return Size(math.max(1.0, width), math.max(1.0, height));
  }

  Widget _buildControls(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    return Container(
      color: AppTheme.surfaceCard(context),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _ratioChip('Оригинал', 'original', null),
                    _ratioChip('1:1', 'square', 1),
                    _ratioChip('4:5', 'portrait', 4 / 5),
                    _ratioChip('16:9', 'wide', 16 / 9),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _tool(
                    icon: Icons.rotate_left_rounded,
                    label: 'Влево',
                    onTap: () => _rotate(-90),
                  ),
                  _tool(
                    icon: Icons.rotate_right_rounded,
                    label: 'Вправо',
                    onTap: () => _rotate(90),
                  ),
                  _tool(
                    icon: Icons.flip_rounded,
                    label: 'Отразить',
                    onTap: () => setState(() => _flipped = !_flipped),
                  ),
                  _tool(
                    icon: Icons.restart_alt_rounded,
                    label: 'Сбросить',
                    onTap: _reset,
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    'Масштаб',
                    style: TextStyle(fontSize: 12, color: subtle),
                  ),
                  Expanded(
                    child: Slider(
                      value: _zoom,
                      min: 1,
                      max: 3,
                      onChanged: (value) {
                        setState(() {
                          _zoom = value;
                          _pan = Offset.zero;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ratioChip(String label, String id, double? ratio) {
    final active = _ratioId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => _setRatio(id, ratio),
      ),
    );
  }

  Widget _tool({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorException implements Exception {
  final String message;

  const _EditorException(this.message);
}

class _PhotoPainter extends CustomPainter {
  final ui.Image image;
  final double angle;
  final bool flipped;
  final double zoom;
  final Offset pan;
  final bool crop;

  const _PhotoPainter({
    required this.image,
    required this.angle,
    required this.flipped,
    required this.zoom,
    required this.pan,
    required this.crop,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0B0D12),
    );

    final rotated = (angle ~/ 90) % 2 == 1;
    final width = rotated ? image.height.toDouble() : image.width.toDouble();
    final height = rotated ? image.width.toDouble() : image.height.toDouble();
    if (width <= 0 || height <= 0) return;

    final base = crop
        ? math.max(size.width / width, size.height / height)
        : math.min(size.width / width, size.height / height);
    final scale = base * zoom;

    canvas.save();
    canvas.translate(
      size.width / 2 + pan.dx * size.width,
      size.height / 2 + pan.dy * size.height,
    );
    canvas.rotate(angle * math.pi / 180);
    canvas.scale(flipped ? -1 : 1, 1);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(
        center: Offset.zero,
        width: image.width * scale,
        height: image.height * scale,
      ),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PhotoPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.angle != angle ||
        oldDelegate.flipped != flipped ||
        oldDelegate.zoom != zoom ||
        oldDelegate.pan != pan ||
        oldDelegate.crop != crop;
  }
}

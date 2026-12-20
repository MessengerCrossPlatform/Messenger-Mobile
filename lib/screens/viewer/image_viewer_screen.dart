import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

/// Полноэкранный просмотр изображений с зумом и листанием.
///
/// Hero-теги страниц совпадают с тегами сетки в пузыре сообщения, поэтому
/// картинка «перелетает» из чата в просмотрщик.
class ImageViewerScreen extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  final String Function(int index)? heroTagBuilder;

  const ImageViewerScreen({
    super.key,
    required this.urls,
    this.initialIndex = 0,
    this.heroTagBuilder,
  }) : assert(urls.length > 0);

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final PageController _pages;
  late int _index;
  bool _saving = false;

  Future<void> _saveCurrentImage() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final response = await http.get(Uri.parse(widget.urls[_index]));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      await Gal.putImageBytes(
        response.bodyBytes,
        name: 'messenger_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Изображение сохранено в галерею')),
      );
    } on GalException catch (error) {
      if (!mounted) return;
      final message = error.type == GalExceptionType.permissionDenied
          ? 'Нет разрешения на сохранение изображений'
          : 'Не удалось сохранить изображение: ${error.type.message}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось загрузить изображение для сохранения')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.length - 1);
    _pages = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final multiple = widget.urls.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: multiple ? Text('${_index + 1} из ${widget.urls.length}') : null,
        actions: [
          IconButton(
            tooltip: 'Сохранить изображение',
            onPressed: _saving ? null : _saveCurrentImage,
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.urls.length,
        onPageChanged: (value) => setState(() => _index = value),
        itemBuilder: (context, index) {
          final tag = widget.heroTagBuilder?.call(index);
          Widget image = _ViewerImage(url: widget.urls[index]);
          if (tag != null && tag.isNotEmpty) {
            image = Hero(tag: tag, child: image);
          }
          return image;
        },
      ),
    );
  }
}

class _ViewerImage extends StatelessWidget {
  final String url;

  const _ViewerImage({required this.url});

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      minScale: 0.8,
      maxScale: 5,
      child: Center(
        child: Image.network(
          url,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const Center(
              child: SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              ),
            );
          },
          errorBuilder: (_, _, _) => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.broken_image_outlined,
                  size: 48,
                  color: Colors.white54,
                ),
                SizedBox(height: 10),
                Text(
                  'Не удалось загрузить изображение',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

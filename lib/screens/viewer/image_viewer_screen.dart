import 'package:flutter/material.dart';

/// Полноэкранный просмотр изображения с зумом.
///
/// Hero-тег совпадает с тегом пузыря сообщения, поэтому картинка
/// «перелетает» из чата в просмотрщик.
class ImageViewerScreen extends StatelessWidget {
  final String url;
  final String? heroTag;

  const ImageViewerScreen({super.key, required this.url, this.heroTag});

  @override
  Widget build(BuildContext context) {
    final image = InteractiveViewer(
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
          errorBuilder: (_, __, ___) => const Center(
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

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Закрыть',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ),
      extendBodyBehindAppBar: true,
      body: SafeArea(
        child: heroTag == null
            ? image
            : Hero(tag: heroTag!, child: image),
      ),
    );
  }
}

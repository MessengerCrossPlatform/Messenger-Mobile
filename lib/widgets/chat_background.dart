import 'package:flutter/material.dart';

import '../core/designs.dart';

/// Фон области переписки: цвет дизайна, градиент Liquid Glass или
/// едва заметный узор (точки Midnight, строки развёртки Терминала).
class ChatBackground extends StatelessWidget {
  final DesignStyle style;
  final Widget child;

  const ChatBackground({
    super.key,
    required this.style,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = style.backdropGradient;
    if (gradient != null && gradient.isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
            ),
          ),
          if (style.chatTint > 0)
            ColoredBox(
              color: Colors.black.withValues(alpha: style.chatTint),
            ),
          Positioned.fill(child: child),
        ],
      );
    }

    if (style.pattern == DesignPattern.none) {
      return ColoredBox(color: style.chatBackground, child: child);
    }

    return CustomPaint(
      painter: _PatternPainter(
        background: style.chatBackground,
        pattern: style.pattern,
        color: style.isDark ? Colors.white : Colors.black,
      ),
      child: child,
    );
  }
}

class _PatternPainter extends CustomPainter {
  final Color background;
  final DesignPattern pattern;
  final Color color;

  const _PatternPainter({
    required this.background,
    required this.pattern,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);

    switch (pattern) {
      case DesignPattern.dots:
        final paint = Paint()..color = color.withValues(alpha: 0.055);
        const step = 26.0;
        for (var y = step / 2; y < size.height; y += step) {
          for (var x = step / 2; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 1.35, paint);
          }
        }
        break;
      case DesignPattern.scanlines:
        final paint = Paint()
          ..color = color.withValues(alpha: 0.035)
          ..strokeWidth = 1;
        for (var y = 0.0; y < size.height; y += 3) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        }
        break;
      case DesignPattern.none:
        break;
    }
  }

  @override
  bool shouldRepaint(_PatternPainter oldDelegate) =>
      oldDelegate.background != background ||
      oldDelegate.pattern != pattern ||
      oldDelegate.color != color;
}

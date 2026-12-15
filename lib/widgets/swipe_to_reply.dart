import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Смахивание сообщения влево — быстрый ответ.
///
/// Виджет только рисует сдвиг пузыря и иконку ответа. Само действие
/// выполняет экран чата: он передаёт [onReply], который открывает
/// тот же ответ, что и пункт «Ответить» в меню долгого нажатия.
class SwipeToReply extends StatefulWidget {
  /// Идентификатор сообщения. Нужен, чтобы сбросить сдвиг, если
  /// ListView переиспользовал виджет для другой строки.
  final Object? identity;
  final Widget child;
  final bool enabled;
  final VoidCallback? onReply;

  /// Насколько нужно увести палец влево, чтобы ответ сработал.
  final double threshold;

  /// Максимальный сдвиг пузыря при перетаскивании.
  final double maxDrag;

  const SwipeToReply({
    super.key,
    required this.child,
    this.identity,
    this.enabled = true,
    this.onReply,
    this.threshold = 56,
    this.maxDrag = 84,
  });

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  double _drag = 0;
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant SwipeToReply oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Строку могли переиспользовать под другое сообщение или выключить
    // жест (режим выбора) — сдвиг в этом случае не должен «залипнуть».
    if (oldWidget.identity != widget.identity ||
        (!widget.enabled && (_drag != 0 || _dragging))) {
      _drag = 0;
      _dragging = false;
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled || widget.onReply == null) return;
    final next = (_drag - details.delta.dx)
        .clamp(0.0, widget.maxDrag)
        .toDouble();
    setState(() {
      _drag = next;
      _dragging = true;
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    final trigger = widget.enabled && _drag >= widget.threshold;
    setState(() {
      _drag = 0;
      _dragging = false;
    });
    if (!trigger) return;
    HapticFeedback.lightImpact();
    widget.onReply?.call();
  }

  void _onDragCancel() {
    if (_drag == 0 && !_dragging) return;
    setState(() {
      _drag = 0;
      _dragging = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = (_drag / widget.threshold).clamp(0.0, 1.0).toDouble();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: widget.enabled && widget.onReply != null
          ? _onDragUpdate
          : null,
      onHorizontalDragEnd: widget.enabled && widget.onReply != null
          ? _onDragEnd
          : null,
      onHorizontalDragCancel: widget.enabled && widget.onReply != null
          ? _onDragCancel
          : null,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerRight,
        children: [
          Positioned(
            right: 6,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Center(
                child: Opacity(
                  opacity: progress,
                  child: Transform.scale(
                    scale: 0.7 + progress * 0.3,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.reply_rounded,
                        size: 18,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedContainer(
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(-_drag, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

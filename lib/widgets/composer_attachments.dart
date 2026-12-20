import 'package:flutter/material.dart';

import '../core/image_picker_helper.dart';
import '../core/theme.dart';

/// Максимум фотографий в одном сообщении. Совпадает с проверкой сервера.
const int maxComposerImages = 10;

/// Предпросмотр выбранных фотографий над полем ввода.
///
/// Виджет только рисует список: выбор, удаление и редактирование выполняет
/// экран чата, чтобы отправка и состояние поля ввода жили в одном месте.
class ComposerAttachmentsPreview extends StatelessWidget {
  final List<LocalImage> images;
  final bool busy;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onEdit;
  final VoidCallback onClear;

  const ComposerAttachmentsPreview({
    super.key,
    required this.images,
    required this.busy,
    required this.onAdd,
    required this.onRemove,
    required this.onEdit,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();

    final subtle = AppTheme.subtleText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'Фотографии: ${images.length} из $maxComposerImages',
                style: TextStyle(fontSize: 12, color: subtle),
              ),
              const Spacer(),
              TextButton(
                onPressed: busy ? null : onClear,
                child: const Text('Очистить'),
              ),
            ],
          ),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount:
                  images.length + (images.length < maxComposerImages ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                if (index >= images.length) {
                  return _AddTile(busy: busy, onTap: busy ? null : onAdd);
                }
                return _ImageTile(
                  image: images[index],
                  busy: busy,
                  onRemove: () => onRemove(index),
                  onEdit: () => onEdit(index),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  final LocalImage image;
  final bool busy;
  final VoidCallback onRemove;
  final VoidCallback onEdit;

  const _ImageTile({
    required this.image,
    required this.busy,
    required this.onRemove,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              image.upload.bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: Color(0xFF262B38),
                child: Icon(Icons.broken_image_outlined, color: Colors.white54),
              ),
            ),
          ),
          Positioned(
            top: 3,
            right: 3,
            child: _RoundButton(
              tooltip: 'Убрать фото',
              icon: Icons.close_rounded,
              busy: busy,
              onTap: onRemove,
            ),
          ),
          Positioned(
            right: 3,
            bottom: 3,
            child: _RoundButton(
              tooltip: 'Редактировать фото',
              icon: Icons.edit_outlined,
              busy: busy,
              onTap: onEdit,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  final bool busy;
  final VoidCallback? onTap;

  const _AddTile({required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.styleOf(context).divider),
            ),
            child: Icon(
              Icons.add_rounded,
              color: busy ? Colors.white24 : AppTheme.subtleText(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final bool busy;
  final VoidCallback onTap;

  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.62),
      shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: busy ? null : onTap,
        child: SizedBox(
          width: 22,
          height: 22,
          child: Icon(
            icon,
            size: 14,
            color: busy ? Colors.white38 : Colors.white,
            semanticLabel: tooltip,
          ),
        ),
      ),
    );
  }
}

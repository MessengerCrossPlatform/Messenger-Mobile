import 'package:flutter/material.dart';

import '../core/media_picker_helper.dart';
import '../core/theme.dart';

const int maxComposerImages = 10;

/// Mixed image/video preview; sending and selection state remain in ChatScreen.
class ComposerAttachmentsPreview extends StatelessWidget {
  final List<LocalAttachment> attachments;
  final bool busy;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onEdit;
  final VoidCallback onClear;

  const ComposerAttachmentsPreview({
    super.key,
    required this.attachments,
    required this.busy,
    required this.onAdd,
    required this.onRemove,
    required this.onEdit,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final subtle = AppTheme.subtleText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Text('Вложения: ${attachments.length} из $maxComposerImages', style: TextStyle(fontSize: 12, color: subtle)),
            const Spacer(),
            TextButton(onPressed: busy ? null : onClear, child: const Text('Очистить')),
          ]),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: attachments.length + (attachments.length < maxComposerImages ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                if (index >= attachments.length) return _AddTile(busy: busy, onTap: busy ? null : onAdd);
                final item = attachments[index];
                return _AttachmentTile(
                  attachment: item,
                  busy: busy,
                  onRemove: () => onRemove(index),
                  onEdit: item.type == 'image' ? () => onEdit(index) : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  final LocalAttachment attachment;
  final bool busy;
  final VoidCallback onRemove;
  final VoidCallback? onEdit;
  const _AttachmentTile({required this.attachment, required this.busy, required this.onRemove, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final bytes = attachment.type == 'video' ? attachment.thumbnail?.bytes : attachment.upload.bytes;
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(fit: StackFit.expand, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: bytes == null
              ? const ColoredBox(color: Color(0xFF262B38))
              : Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
        ),
        if (attachment.type == 'video')
          const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 30)),
        Positioned(top: 3, right: 3, child: _RoundButton(icon: Icons.close_rounded, busy: busy, onTap: onRemove)),
        if (onEdit != null)
          Positioned(right: 3, bottom: 3, child: _RoundButton(icon: Icons.edit_outlined, busy: busy, onTap: onEdit!)),
      ]),
    );
  }
}

class _AddTile extends StatelessWidget {
  final bool busy;
  final VoidCallback? onTap;
  const _AddTile({required this.busy, required this.onTap});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 72,
    height: 72,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.styleOf(context).divider)),
          child: Icon(Icons.add_rounded, color: busy ? Colors.white24 : AppTheme.subtleText(context)),
        ),
      ),
    ),
  );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final bool busy;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.busy, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black.withValues(alpha: 0.62),
    shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: busy ? null : onTap,
      child: SizedBox(width: 22, height: 22, child: Icon(icon, size: 14, color: busy ? Colors.white38 : Colors.white)),
    ),
  );
}

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../models/message.dart';

class MessageBubble extends StatelessWidget {
  final Message message;
  final bool isMine;
  final bool showSender;
  final bool showStatus;
  final bool isChannel;
  final bool selectionMode;
  final bool selected;
  final String? imageUrl;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;
  final VoidCallback? onImageTap;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.showSender = false,
    this.showStatus = false,
    this.isChannel = false,
    this.selectionMode = false,
    this.selected = false,
    this.imageUrl,
    this.onLongPress,
    this.onTap,
    this.onImageTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = AppTheme.styleOf(context);
    final dark = AppTheme.isDark(context);
    final bubbleColor = isMine ? style.bubbleMine : style.bubbleOther;
    final textColor =
        isMine ? style.bubbleMineText : style.bubbleOtherText;
    final secondaryColor = isMine
        ? textColor.withValues(alpha: 0.70)
        : AppTheme.subtleText(context);
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;

    final radiusValue = style.bubbleRadius;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(radiusValue),
      topRight: Radius.circular(radiusValue),
      bottomLeft: Radius.circular(isMine ? radiusValue : radiusValue * 0.3),
      bottomRight: Radius.circular(isMine ? radiusValue * 0.3 : radiusValue),
    );

    final hasImage = message.hasImage && !message.isDeleted;
    final text = message.isDeleted ? null : message.text;
    final showQuote = !message.isDeleted && message.hasReply;
    final showForwarded = !message.isDeleted &&
        message.forwardedFromNickname != null &&
        message.forwardedFromNickname!.isNotEmpty;

    final quoteBackground = isMine
        ? Colors.black.withValues(alpha: 0.17)
        : (dark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.04));
    final quoteAccent = isMine ? textColor.withValues(alpha: 0.7) : scheme.primary;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isMine ? 52 : 10,
        2,
        isMine ? 10 : 52,
        2,
      ),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (selectionMode) ...[
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 21,
              color: selected ? scheme.primary : secondaryColor,
            ),
            const SizedBox(width: 7),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: GestureDetector(
                onLongPress: onLongPress,
                onTap: selectionMode ? onTap : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  decoration: BoxDecoration(
                    color: bubbleColor,
                    borderRadius: radius,
                    border: selected
                        ? Border.all(
                            color: isMine
                                ? textColor
                                : scheme.primary,
                            width: 2,
                          )
                        : (style.bubbleBorderWidth > 0
                            ? Border.all(
                                color: style.bubbleBorder ?? style.divider,
                                width: style.bubbleBorderWidth,
                              )
                            : null),
                    boxShadow: style.bubbleShadow.isNotEmpty
                        ? style.bubbleShadow
                        : (isMine
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: dark ? 0.16 : 0.05,
                                  ),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ]),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      hasImage ? 4 : 12,
                      hasImage ? 4 : 8,
                      hasImage ? 4 : 12,
                      6,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showSender)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 7 : 0,
                              0,
                              0,
                              4,
                            ),
                            child: Text(
                              message.senderNickname ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: isMine
                                    ? textColor.withValues(alpha: 0.85)
                                    : scheme.primary,
                              ),
                            ),
                          ),
                        if (showForwarded)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 7 : 0,
                              0,
                              0,
                              5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.forward_rounded,
                                  size: 13,
                                  color: secondaryColor,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    'Переслано от ${message.forwardedFromNickname}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontStyle: FontStyle.italic,
                                      color: secondaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (showQuote)
                          Container(
                            margin: EdgeInsets.fromLTRB(
                              hasImage ? 4 : 0,
                              0,
                              hasImage ? 4 : 0,
                              6,
                            ),
                            padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                            decoration: BoxDecoration(
                              color: quoteBackground,
                              borderRadius: BorderRadius.circular(9),
                              border: Border(
                                left: BorderSide(color: quoteAccent, width: 3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  message.replyToNickname ?? 'Сообщение',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: quoteAccent,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  message.quoteText,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.3,
                                    color: isMine
                                        ? textColor.withValues(alpha: 0.86)
                                        : textColor.withValues(alpha: 0.82),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (hasImage)
                          GestureDetector(
                            onTap: selectionMode ? onTap : onImageTap,
                            child: Hero(
                              tag: 'message-image-${message.id}',
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: _MessageImage(
                                  url: imageUrl ?? '',
                                  textColor: textColor,
                                  dark: dark,
                                ),
                              ),
                            ),
                          ),
                        if (text != null && text.trim().isNotEmpty)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 8 : 0,
                              hasImage ? 7 : 0,
                              hasImage ? 8 : 0,
                              0,
                            ),
                            child: Text(
                              text,
                              style: TextStyle(
                                fontSize: 15.5,
                                height: 1.35,
                                color: textColor,
                              ),
                            ),
                          ),
                        if (message.isDeleted)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 8 : 0,
                              0,
                              hasImage ? 8 : 0,
                              0,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.block_rounded,
                                  size: 15,
                                  color: secondaryColor,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Сообщение удалено',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontStyle: FontStyle.italic,
                                    color: secondaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            hasImage ? 8 : 0,
                            hasImage ? 4 : 2,
                            hasImage ? 8 : 0,
                            0,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatTime(message.createdAt),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: secondaryColor,
                                ),
                              ),
                              if (message.editedAt != null) ...[
                                const SizedBox(width: 4),
                                Text(
                                  'изм.',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontStyle: FontStyle.italic,
                                    color: secondaryColor,
                                  ),
                                ),
                              ],
                              if (showStatus && !message.isDeleted) ...[
                                const SizedBox(width: 4),
                                _StatusIcon(
                                  status: message.status,
                                  fallbackColor: secondaryColor,
                                ),
                              ],
                              if (isChannel) ...[
                                const SizedBox(width: 9),
                                Icon(
                                  Icons.visibility_outlined,
                                  size: 13,
                                  color: secondaryColor,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${message.viewsCount}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: secondaryColor,
                                  ),
                                ),
                              ],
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
        ],
      ),
    );
  }
}

class _MessageImage extends StatelessWidget {
  final String url;
  final Color textColor;
  final bool dark;

  const _MessageImage({
    required this.url,
    required this.textColor,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    final width =
        clampDouble(MediaQuery.sizeOf(context).width * 0.62, 170, 270);
    final placeholderColor =
        dark ? const Color(0xFF262B38) : const Color(0xFFEDEFF5);

    return Image.network(
      url,
      width: width,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          width: width,
          height: 190,
          color: placeholderColor,
          alignment: Alignment.center,
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              value: progress.expectedTotalBytes != null
                  ? progress.cumulativeBytesLoaded /
                      progress.expectedTotalBytes!
                  : null,
            ),
          ),
        );
      },
      errorBuilder: (_, _, _) => Container(
        width: width,
        height: 160,
        color: placeholderColor,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 32,
              color: textColor.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 6),
            Text(
              'Не удалось загрузить',
              style: TextStyle(
                fontSize: 12,
                color: textColor.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final String status;
  final Color fallbackColor;

  const _StatusIcon({required this.status, required this.fallbackColor});

  @override
  Widget build(BuildContext context) {
    if (status == 'pending') {
      return Icon(Icons.schedule, size: 13, color: fallbackColor);
    }
    final isRead = status == 'read';
    final isDelivered = status == 'delivered' || isRead;
    return Icon(
      isDelivered ? Icons.done_all_rounded : Icons.done_rounded,
      size: 15,
      color: isRead ? const Color(0xFF9BD9FF) : fallbackColor,
    );
  }
}

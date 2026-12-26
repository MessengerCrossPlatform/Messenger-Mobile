import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../models/message.dart';
import '../models/message_reaction.dart';
import 'video_note_player.dart';
import 'voice_message_player.dart';
import 'video_message_player.dart';
import 'music_message_player.dart';

class MessageBubble extends StatelessWidget {
  final Message message;
  final bool isMine;
  final bool showSender;
  final bool showStatus;
  final bool isChannel;
  final bool selectionMode;
  final bool selected;

  /// Полные ссылки на все картинки сообщения по порядку.
  final List<String> imageUrls;
  final List<MessageMediaItem> mediaItems;

  /// Полная ссылка на голосовое сообщение, если оно есть.
  final String? audioUrl;

  /// Полная ссылка на видеосообщение-кружок, если оно есть.
  final String? videoNoteUrl;
  final String? videoUrl;
  final String? videoThumbnailUrl;
  final String? musicUrl;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;

  /// Нажатие на ник автора в групповом чате — переход в профиль.
  final VoidCallback? onSenderTap;

  /// Нажатие на картинку: индекс в [imageUrls].
  final ValueChanged<int>? onImageTap;

  /// Можно ли ставить реакции: в канале — только подписчикам и владельцу.
  final bool canReact;
  final ValueChanged<String>? onReactionTap;
  final ValueChanged<String>? onReactionLongPress;

  /// Двойное нажатие по пузырю — быстрая реакция.
  final VoidCallback? onDoubleTap;

  /// Нажатие на галочки — список прочитавших.
  final VoidCallback? onStatusTap;
  final Widget? channelFooter;
  final Widget? leadingAvatar;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.showSender = false,
    this.showStatus = false,
    this.isChannel = false,
    this.selectionMode = false,
    this.selected = false,
    this.imageUrls = const <String>[],
    this.mediaItems = const <MessageMediaItem>[],
    this.audioUrl,
    this.videoNoteUrl,
    this.videoUrl,
    this.videoThumbnailUrl,
    this.musicUrl,
    this.onLongPress,
    this.onTap,
    this.onSenderTap,
    this.onImageTap,
    this.canReact = false,
    this.onReactionTap,
    this.onReactionLongPress,
    this.onDoubleTap,
    this.onStatusTap,
    this.channelFooter,
    this.leadingAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = AppTheme.styleOf(context);
    final dark = AppTheme.isDark(context);
    final bubbleColor = isMine ? style.bubbleMine : style.bubbleOther;
    final textColor = isMine ? style.bubbleMineText : style.bubbleOtherText;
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

    final hasMixedMedia = mediaItems.isNotEmpty && !message.isDeleted;
    final hasImage = (imageUrls.isNotEmpty || hasMixedMedia) && !message.isDeleted;
    final hasAudio =
        audioUrl != null && audioUrl!.isNotEmpty && !message.isDeleted;
    final hasVideoNote =
        videoNoteUrl != null &&
        videoNoteUrl!.isNotEmpty &&
        !message.isDeleted;
    final hasVideo = videoUrl != null && videoUrl!.isNotEmpty && !message.isDeleted;
    final hasMusic = musicUrl != null && musicUrl!.isNotEmpty && !message.isDeleted;
    final text = message.isDeleted ? null : message.text;
    final showQuote = !message.isDeleted && message.hasReply;
    final showForwarded =
        !message.isDeleted &&
        message.forwardedFromNickname != null &&
        message.forwardedFromNickname!.isNotEmpty;

    // A standalone video note is rendered without the standard message bubble.
    final isStandaloneVideoNote =
        hasVideoNote &&
        !hasImage &&
        !hasAudio &&
        !hasVideo &&
        !hasMusic &&
        (text == null || text.trim().isEmpty) &&
        !showSender &&
        !showQuote &&
        !showForwarded &&
        message.reactions.isEmpty &&
        !isChannel &&
        channelFooter == null;

    final quoteBackground = isMine
        ? Colors.black.withValues(alpha: 0.17)
        : (dark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.04));
    final quoteAccent = isMine
        ? textColor.withValues(alpha: 0.7)
        : scheme.primary;

    return Padding(
      padding: EdgeInsets.fromLTRB(isMine ? 52 : 10, 2, isMine ? 10 : 52, 2),
      child: Row(
        mainAxisAlignment: isMine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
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
          if (leadingAvatar != null) ...[
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: leadingAvatar!,
            ),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: GestureDetector(
                onLongPress: onLongPress,
                onTap: selectionMode ? onTap : null,
                onDoubleTap: selectionMode ? null : onDoubleTap,
                child: Builder(
                  builder: (context) {
                    final content = Padding(
                      padding: isStandaloneVideoNote
                          ? EdgeInsets.zero
                          : EdgeInsets.fromLTRB(
                              hasImage ? 4 : 12,
                              hasImage ? 4 : 8,
                              hasImage ? 4 : 12,
                              6,
                            ),
                      child: Column(
                      crossAxisAlignment: isStandaloneVideoNote
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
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
                            child: _SenderName(
                              name: message.senderNickname ?? '',
                              color: isMine
                                  ? textColor.withValues(alpha: 0.85)
                                  : scheme.primary,
                              onTap: onSenderTap,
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
                        if (hasMixedMedia)
                          _MixedMediaGrid(
                            items: mediaItems,
                            messageId: message.id,
                            textColor: textColor,
                            dark: dark,
                            onImageTap: selectionMode ? null : onImageTap,
                          )
                        else ...[
                        if (hasImage && imageUrls.length == 1)
                          GestureDetector(
                            onTap: selectionMode
                                ? onTap
                                : () => onImageTap?.call(0),
                            child: Hero(
                              tag: 'message-image-${message.id}-0',
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: _MessageImage(
                                  url: imageUrls.first,
                                  textColor: textColor,
                                  dark: dark,
                                ),
                              ),
                            ),
                          ),
                        if (hasImage && imageUrls.length > 1)
                          _MessageMediaGrid(
                            urls: imageUrls,
                            messageId: message.id,
                            textColor: textColor,
                            dark: dark,
                            onTap: selectionMode
                                ? (_) => onTap?.call()
                                : onImageTap,
                          ),

                        ],
                        if (hasVideoNote)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 8 : 0,
                              hasImage ? 6 : 0,
                              hasImage ? 8 : 0,
                              0,
                            ),
                            child: VideoNotePlayer(
                              url: videoNoteUrl!,
                              durationSeconds: message.videoNoteDuration ?? 0,
                              textColor: textColor,
                              accentColor: isMine ? textColor : scheme.primary,
                            ),
                          ),
                        if (hasVideo)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 6, 0, 0),
                            child: VideoMessagePlayer(
                              url: videoUrl!,
                              thumbnailUrl: videoThumbnailUrl,
                              name: message.videoName ?? 'Видео',
                              textColor: textColor,
                              secondaryColor: secondaryColor,
                              accentColor: isMine ? textColor : scheme.primary,
                            ),
                          ),
                        if (hasMusic)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 6, 0, 0),
                            child: MusicMessagePlayer(
                              url: musicUrl!,
                              name: message.musicName ?? 'Аудиофайл',
                              size: message.musicSize,
                              textColor: textColor,
                              secondaryColor: secondaryColor,
                              accentColor: isMine ? textColor : scheme.primary,
                            ),
                          ),
                        if (hasAudio)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 8 : 0,
                              hasImage ? 6 : 0,
                              hasImage ? 8 : 0,
                              0,
                            ),
                            child: VoiceMessagePlayer(
                              url: audioUrl!,
                              durationSeconds: message.audioDuration ?? 0,
                              textColor: textColor,
                              secondaryColor: secondaryColor,
                              accentColor: isMine ? textColor : scheme.primary,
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
                        if (message.reactions.isNotEmpty && !message.isDeleted)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              hasImage ? 8 : 0,
                              6,
                              hasImage ? 8 : 0,
                              0,
                            ),
                            child: _ReactionsBar(
                              reactions: message.reactions,
                              isMine: isMine,
                              dark: dark,
                              textColor: textColor,
                              secondaryColor: secondaryColor,
                              canReact: canReact,
                              onTap: onReactionTap,
                              onLongPress: onReactionLongPress,
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            isStandaloneVideoNote ? 0 : (hasImage ? 8 : 0),
                            isStandaloneVideoNote ? 5 : (hasImage ? 4 : 2),
                            isStandaloneVideoNote ? 0 : (hasImage ? 8 : 0),
                            0,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: isStandaloneVideoNote
                                ? MainAxisAlignment.end
                                : MainAxisAlignment.start,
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
                              if (message.isPinned && !message.isDeleted) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.push_pin_rounded,
                                  size: 12,
                                  color: secondaryColor,
                                ),
                              ],
                              if (showStatus && !message.isDeleted) ...[
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: onStatusTap,
                                  behavior: HitTestBehavior.opaque,
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: _StatusIcon(
                                      status: message.status,
                                      fallbackColor: secondaryColor,
                                    ),
                                  ),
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
                        if (channelFooter != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Divider(
                              height: 1,
                              color: textColor.withValues(alpha: 0.12),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: channelFooter!,
                          ),
                        ],
                      ],
                    ),
                    );
                    if (isStandaloneVideoNote) return content;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      decoration: BoxDecoration(
                      color: bubbleColor,
                      borderRadius: radius,
                      border: selected
                      ? Border.all(
                      color: isMine ? textColor : scheme.primary,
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
                      child: content,
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Сетка фото в сообщении.
///
/// Раскладка повторяет веб-версию: 2 или 4 фото — две колонки, 3 или 5 —
/// три; пятое фото занимает две колонки во втором ряду.
class _MessageMediaGrid extends StatelessWidget {
  final List<String> urls;
  final int messageId;
  final Color textColor;
  final bool dark;
  final ValueChanged<int>? onTap;

  const _MessageMediaGrid({
    required this.urls,
    required this.messageId,
    required this.textColor,
    required this.dark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 3.0;
        final columns = urls.length == 2 || urls.length == 4 ? 2 : 3;
        final width = clampDouble(constraints.maxWidth, 0, 300);
        final cell = (width - gap * (columns - 1)) / columns;

        return SizedBox(
          width: width,
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: List.generate(urls.length, (index) {
              // Последнее из пяти фото шире остальных
              final wide = urls.length == 5 && index == 4;
              final itemWidth = wide ? cell * 2 + gap : cell;
              return GestureDetector(
                onTap: onTap == null ? null : () => onTap!(index),
                child: Hero(
                  tag: 'message-image-$messageId-$index',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: itemWidth,
                      height: cell,
                      child: _MessageImage(
                        url: urls[index],
                        textColor: textColor,
                        dark: dark,
                        width: itemWidth,
                        height: cell,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

class _MixedMediaGrid extends StatelessWidget {
  final List<MessageMediaItem> items;
  final int messageId;
  final Color textColor;
  final bool dark;
  final ValueChanged<int>? onImageTap;
  const _MixedMediaGrid({required this.items, required this.messageId, required this.textColor, required this.dark, this.onImageTap});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 3.0;
      final columns = items.length == 1 ? 1 : (items.length == 2 || items.length == 4 ? 2 : 3);
      final width = clampDouble(constraints.maxWidth, 0, 300);
      final cell = (width - gap * (columns - 1)) / columns;
      return SizedBox(width: width, child: Wrap(spacing: gap, runSpacing: gap,
        children: List.generate(items.length, (index) {
          final item = items[index];
          final imageIndex = items.take(index).where((entry) => entry.type == 'image').length;
          final itemWidth = items.length == 5 && index == 4 ? cell * 2 + gap : cell;
          return SizedBox(width: itemWidth, height: cell, child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: item.type == 'video'
              ? Stack(fit: StackFit.expand, children: [
                  if (item.thumbnailUrl != null) Image.network(item.thumbnailUrl!, fit: BoxFit.cover)
                  else const ColoredBox(color: Color(0xFF262B38)),
                  const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 38)),
                  Material(color: Colors.transparent, child: InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
                      _AlbumVideoScreen(url: item.url, thumbnailUrl: item.thumbnailUrl, name: item.name ?? 'Видео'))),
                  )),
                ])
              : GestureDetector(
                  onTap: onImageTap == null ? null : () => onImageTap!(imageIndex),
                  child: _MessageImage(url: item.url, textColor: textColor, dark: dark, width: itemWidth, height: cell),
                ),
          ));
        }),
      ));
    });
  }
}

class _AlbumVideoScreen extends StatelessWidget {
  final String url;
  final String? thumbnailUrl;
  final String name;
  const _AlbumVideoScreen({required this.url, required this.thumbnailUrl, required this.name});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name)),
    body: Center(child: VideoMessagePlayer(
      url: url, thumbnailUrl: thumbnailUrl, name: name,
      textColor: Theme.of(context).colorScheme.onSurface,
      secondaryColor: Theme.of(context).colorScheme.onSurfaceVariant,
      accentColor: Theme.of(context).colorScheme.primary,
    )),
  );
}

class _MessageImage extends StatelessWidget {
  final String url;
  final Color textColor;
  final bool dark;
  final double? width;
  final double? height;

  const _MessageImage({
    required this.url,
    required this.textColor,
    required this.dark,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final imageWidth =
        width ?? clampDouble(MediaQuery.sizeOf(context).width * 0.62, 170, 270);
    final placeholderHeight = height ?? 190;
    final placeholderColor = dark
        ? const Color(0xFF262B38)
        : const Color(0xFFEDEFF5);

    return Image.network(
      url,
      width: imageWidth,
      height: height,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          width: imageWidth,
          height: placeholderHeight,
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
        width: imageWidth,
        height: height ?? 160,
        color: placeholderColor,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: height == null ? 32 : 22,
              color: textColor.withValues(alpha: 0.5),
            ),
            if (height == null) ...[
              const SizedBox(height: 6),
              Text(
                'Не удалось загрузить',
                style: TextStyle(
                  fontSize: 12,
                  color: textColor.withValues(alpha: 0.6),
                ),
              ),
            ],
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

/// Полоса реакций под текстом сообщения.
class _ReactionsBar extends StatelessWidget {
  final List<MessageReaction> reactions;
  final bool isMine;
  final bool dark;
  final Color textColor;
  final Color secondaryColor;
  final bool canReact;
  final ValueChanged<String>? onTap;
  final ValueChanged<String>? onLongPress;

  const _ReactionsBar({
    required this.reactions,
    required this.isMine,
    required this.dark,
    required this.textColor,
    required this.secondaryColor,
    required this.canReact,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (final reaction in reactions)
          _ReactionPill(
            reaction: reaction,
            isMine: isMine,
            dark: dark,
            textColor: textColor,
            secondaryColor: secondaryColor,
            canTap: canReact && onTap != null,
            onTap: onTap == null ? null : () => onTap!(reaction.emoji),
            onLongPress: onLongPress == null
                ? null
                : () => onLongPress!(reaction.emoji),
          ),
      ],
    );
  }
}

class _ReactionPill extends StatelessWidget {
  final MessageReaction reaction;
  final bool isMine;
  final bool dark;
  final Color textColor;
  final Color secondaryColor;
  final bool canTap;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _ReactionPill({
    required this.reaction,
    required this.isMine,
    required this.dark,
    required this.textColor,
    required this.secondaryColor,
    required this.canTap,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = reaction.reacted;
    final background = active
        ? scheme.primary.withValues(alpha: isMine ? 0.34 : 0.16)
        : (isMine
              ? Colors.black.withValues(alpha: 0.16)
              : Colors.black.withValues(alpha: dark ? 0.22 : 0.06));
    final border = active
        ? scheme.primary
        : (isMine
              ? Colors.white.withValues(alpha: 0.24)
              : Colors.black.withValues(alpha: 0.10));
    final countColor = isMine
        ? textColor.withValues(alpha: 0.86)
        : (active ? scheme.primary : secondaryColor);

    return GestureDetector(
      onTap: canTap ? onTap : null,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border, width: active ? 1.4 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              reaction.emoji,
              style: const TextStyle(fontSize: 13.5, height: 1.2),
            ),
            const SizedBox(width: 4),
            Text(
              '${reaction.count}',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: countColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ник автора в групповом чате. Если известен профиль, по нажатию
/// открывается карточка пользователя; без обработчика остаётся текстом.
class _SenderName extends StatelessWidget {
  final String name;
  final Color color;
  final VoidCallback? onTap;

  const _SenderName({
    required this.name,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: color,
    );

    if (onTap == null) {
      return Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    return Semantics(
      button: true,
      label: 'Открыть профиль $name',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ),
    );
  }
}

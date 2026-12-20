import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/chat.dart';
import 'app_avatar.dart';

class ChatTile extends StatelessWidget {
  final Chat chat;
  final String? draft;
  final bool online;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const ChatTile({
    super.key,
    required this.chat,
    this.draft,
    required this.online,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final compact = context.watch<Session>().compactChats;
    final api = context.read<ApiClient>();
    final hasUnread = chat.unreadCount > 0;
    final hasDraft = draft?.trim().isNotEmpty == true;
    final preview = hasDraft ? draft!.trim() : (chat.lastMessage ?? 'Нет сообщений');
    final time = formatChatTime(chat.lastMessageAt);

    return Material(
      // Закреплённый чат слегка подсвечен, чтобы отличаться от обычных строк.
      color: chat.isPinned
          ? scheme.primary.withValues(alpha: 0.07)
          : Colors.transparent,
      borderRadius: chat.isPinned
          ? BorderRadius.zero
          : BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: chat.isPinned
          ? BorderRadius.zero
          : BorderRadius.circular(18),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: compact ? 5 : 9,
          ),
          child: Row(
            children: [
              AppAvatar(
                name: chat.title,
                // Сервер хранит относительный путь /uploads/... — без этого
                // Image.network не мог загрузить аватар в списке чатов.
                imageUrl: api.mediaUrl(chat.avatarUrl),
                size: compact ? 44 : 54,
                online: online,
                showOnline: chat.isPrivate && chat.peerId != null,
                isFavorites: chat.isFavorites,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (chat.isChannel) ...[
                          Icon(
                            Icons.campaign_outlined,
                            size: 16,
                            color: subtle,
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (chat.isPinned) ...[
                          Icon(
                            Icons.push_pin_rounded,
                            size: 14,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (chat.isMuted) ...[
                          Tooltip(
                            message: 'Уведомления выключены',
                            child: Icon(
                              Icons.notifications_off_rounded,
                              size: 14,
                              color: subtle,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            chat.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: hasUnread ? scheme.primary : subtle,
                              fontWeight: hasUnread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: hasDraft
                              ? Text.rich(
                                  TextSpan(
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: subtle,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: 'Черновик: ',
                                        style: TextStyle(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      TextSpan(text: preview),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : Text(
                                  preview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: hasUnread
                                        ? (AppTheme.isDark(context)
                                              ? const Color(0xFFC9CEDA)
                                              : const Color(0xFF444A58))
                                        : subtle,
                                    fontWeight: hasUnread
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                  ),
                                ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 21),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(
                              chat.unreadCount > 99
                                  ? '99+'
                                  : '${chat.unreadCount}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import '../core/reactions.dart';
import 'json_utils.dart';

/// Сводка реакций на сообщение: эмодзи, количество и отметка «моя реакция».
class MessageReaction {
  final String emoji;
  final int count;
  final bool reacted;

  /// Сервер прислал отметку `reacted` явно. События для остальных участников
  /// её не содержат — тогда мою реакцию сохраняем из предыдущей сводки.
  final bool reactedKnown;

  const MessageReaction({
    required this.emoji,
    required this.count,
    this.reacted = false,
    this.reactedKnown = false,
  });

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    final rawReacted = json['reacted'];
    return MessageReaction(
      emoji: normalizeReactionEmoji(jsonString(json['emoji']) ?? ''),
      count: jsonInt(json['count']) ?? 0,
      reacted: jsonBool(rawReacted),
      reactedKnown: rawReacted is bool,
    );
  }

  /// Разбирает список из ответа API, отбрасывая пустые и нулевые значения.
  static List<MessageReaction> parse(dynamic raw) {
    if (raw is! List) return const <MessageReaction>[];
    final reactions = <MessageReaction>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final reaction = MessageReaction.fromJson(
        Map<String, dynamic>.from(item),
      );
      if (reaction.emoji.isNotEmpty && reaction.count > 0) {
        reactions.add(reaction);
      }
    }
    return reactions;
  }

  MessageReaction copyWith({int? count, bool? reacted}) {
    return MessageReaction(
      emoji: emoji,
      count: count ?? this.count,
      reacted: reacted ?? this.reacted,
      reactedKnown: reactedKnown,
    );
  }
}

/// Ответ на переключение реакции: актуальная сводка и активное эмодзи.
class ReactionToggleResult {
  final int messageId;
  final int chatId;
  final String? activeEmoji;
  final List<MessageReaction> reactions;

  const ReactionToggleResult({
    required this.messageId,
    required this.chatId,
    this.activeEmoji,
    this.reactions = const <MessageReaction>[],
  });

  factory ReactionToggleResult.fromJson(Map<String, dynamic> json) {
    return ReactionToggleResult(
      messageId: jsonInt(json['message_id']) ?? 0,
      chatId: jsonInt(json['chat_id']) ?? 0,
      activeEmoji: jsonString(json['active_emoji']),
      reactions: MessageReaction.parse(json['reactions']),
    );
  }
}

/// Пользователь, поставивший реакцию.
class ReactionAuthor {
  final int id;
  final String nickname;
  final String? username;
  final String? avatarUrl;
  final String emoji;
  final DateTime? reactedAt;

  const ReactionAuthor({
    required this.id,
    required this.nickname,
    this.username,
    this.avatarUrl,
    required this.emoji,
    this.reactedAt,
  });

  factory ReactionAuthor.fromJson(Map<String, dynamic> json) {
    return ReactionAuthor(
      id: jsonInt(json['id']) ?? 0,
      nickname: jsonString(json['nickname']) ?? '',
      username: jsonString(json['username']),
      avatarUrl: jsonString(json['avatar_url']),
      emoji: normalizeReactionEmoji(jsonString(json['emoji']) ?? ''),
      reactedAt: jsonDate(json['reacted_at']),
    );
  }
}

/// Полный список реакций на сообщение: сводка и авторы.
class MessageReactions {
  final int messageId;
  final int chatId;
  final int totalCount;
  final List<MessageReaction> summaries;
  final List<ReactionAuthor> authors;

  const MessageReactions({
    required this.messageId,
    required this.chatId,
    this.totalCount = 0,
    this.summaries = const <MessageReaction>[],
    this.authors = const <ReactionAuthor>[],
  });

  factory MessageReactions.fromJson(Map<String, dynamic> json) {
    final rawAuthors = json['authors'];
    return MessageReactions(
      messageId: jsonInt(json['message_id']) ?? 0,
      chatId: jsonInt(json['chat_id']) ?? 0,
      totalCount: jsonInt(json['total_count']) ?? 0,
      summaries: MessageReaction.parse(json['summaries']),
      authors: rawAuthors is List
          ? rawAuthors
                .whereType<Map>()
                .map(
                  (item) =>
                      ReactionAuthor.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const <ReactionAuthor>[],
    );
  }
}

import 'chat.dart';
import 'json_utils.dart';

/// Найденный чат: совпадение в названии или в тексте сообщений.
class ChatSearchResult {
  final Chat chat;

  /// "message" — совпал текст переписки, "title" — название или @username.
  final String matchType;

  /// Последнее подходящее сообщение: по нему открывается переписка.
  final int? messageId;

  /// Фрагмент текста вокруг совпадения; у совпадения по названию — null.
  final String? snippet;

  final DateTime? matchedAt;

  /// Сколько сообщений в этом чате содержат запрос.
  final int matchesCount;

  final String? senderNickname;

  const ChatSearchResult({
    required this.chat,
    this.matchType = 'message',
    this.messageId,
    this.snippet,
    this.matchedAt,
    this.matchesCount = 0,
    this.senderNickname,
  });

  factory ChatSearchResult.fromJson(Map<String, dynamic> json) {
    final rawChat = json['chat'];
    return ChatSearchResult(
      chat: rawChat is Map
          ? Chat.fromJson(Map<String, dynamic>.from(rawChat))
          : Chat.fromJson(json),
      matchType: jsonString(json['match_type']) ?? 'message',
      messageId: jsonInt(json['message_id']),
      snippet: jsonString(json['snippet']),
      matchedAt: jsonDate(json['matched_at']),
      matchesCount: jsonInt(json['matches_count']) ?? 0,
      senderNickname: jsonString(json['sender_nickname']),
    );
  }

  bool get isTitleMatch => matchType == 'title';
}

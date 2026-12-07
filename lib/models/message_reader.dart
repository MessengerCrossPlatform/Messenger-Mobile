import 'json_utils.dart';

/// Пользователь, прочитавший сообщение.
class MessageReader {
  final int id;
  final String nickname;
  final String? username;
  final String? avatarUrl;

  const MessageReader({
    required this.id,
    required this.nickname,
    this.username,
    this.avatarUrl,
  });

  factory MessageReader.fromJson(Map<String, dynamic> json) {
    return MessageReader(
      id: jsonInt(json['id']) ?? 0,
      nickname: jsonString(json['nickname']) ?? '',
      username: jsonString(json['username']),
      avatarUrl: jsonString(json['avatar_url']),
    );
  }
}

/// Список прочитавших сообщение и общее число получателей.
class MessageReaders {
  final int messageId;
  final int chatId;
  final int totalEligible;
  final List<MessageReader> readers;

  const MessageReaders({
    required this.messageId,
    required this.chatId,
    this.totalEligible = 0,
    this.readers = const <MessageReader>[],
  });

  factory MessageReaders.fromJson(Map<String, dynamic> json) {
    final raw = json['readers'];
    return MessageReaders(
      messageId: jsonInt(json['message_id']) ?? 0,
      chatId: jsonInt(json['chat_id']) ?? 0,
      totalEligible: jsonInt(json['total_eligible']) ?? 0,
      readers: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (item) =>
                      MessageReader.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const <MessageReader>[],
    );
  }
}

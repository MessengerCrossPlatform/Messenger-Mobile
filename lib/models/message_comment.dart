import 'json_utils.dart';

class MessageComment {
  final int id;
  final int messageId;
  final int userId;
  final String nickname;
  final String? avatarUrl;
  final String text;
  final DateTime createdAt;

  const MessageComment({
    required this.id,
    required this.messageId,
    required this.userId,
    required this.nickname,
    this.avatarUrl,
    required this.text,
    required this.createdAt,
  });

  factory MessageComment.fromJson(Map<String, dynamic> json) {
    return MessageComment(
      id: jsonInt(json['id']) ?? 0,
      messageId: jsonInt(json['message_id']) ?? 0,
      userId: jsonInt(json['user_id']) ?? 0,
      nickname: jsonString(json['nickname']) ?? 'Пользователь',
      avatarUrl: jsonString(json['avatar_url']),
      text: jsonString(json['text']) ?? '',
      createdAt: jsonDate(json['created_at']) ?? DateTime.now(),
    );
  }
}

class MessageComments {
  final int messageId;
  final List<MessageComment> comments;
  final int commentsCount;

  const MessageComments({
    required this.messageId,
    required this.comments,
    required this.commentsCount,
  });

  factory MessageComments.fromJson(Map<String, dynamic> json) {
    final raw = json['comments'];
    return MessageComments(
      messageId: jsonInt(json['message_id']) ?? 0,
      comments: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (item) => MessageComment.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList()
          : const <MessageComment>[],
      commentsCount: jsonInt(json['comments_count']) ?? 0,
    );
  }
}

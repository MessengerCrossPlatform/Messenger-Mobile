import 'json_utils.dart';

class Message {
  final int id;
  final int chatId;
  final int senderId;
  final String? senderNickname;
  final String? text;
  final String? mediaUrl;
  final DateTime createdAt;
  final int? replyToId;
  final String? replyToNickname;
  final String? replyToText;
  final DateTime? editedAt;
  final String? forwardedFromNickname;
  final bool isDeleted;
  final String status;
  final int viewsCount;

  const Message({
    required this.id,
    required this.chatId,
    required this.senderId,
    this.senderNickname,
    this.text,
    this.mediaUrl,
    required this.createdAt,
    this.replyToId,
    this.replyToNickname,
    this.replyToText,
    this.editedAt,
    this.forwardedFromNickname,
    this.isDeleted = false,
    this.status = 'sent',
    this.viewsCount = 0,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: jsonInt(json['id']) ?? 0,
      chatId: jsonInt(json['chat_id']) ?? -1,
      senderId: jsonInt(json['sender_id']) ?? 0,
      senderNickname: jsonString(json['sender_nickname']),
      text: jsonString(json['text']),
      mediaUrl: jsonString(json['media_url']),
      createdAt: jsonDate(json['created_at']) ?? DateTime.now(),
      replyToId: jsonInt(json['reply_to_id']),
      replyToNickname: jsonString(json['reply_to_nickname']),
      replyToText: jsonString(json['reply_to_text']),
      editedAt: jsonDate(json['edited_at']),
      forwardedFromNickname: jsonString(json['forwarded_from_nickname']),
      isDeleted: jsonBool(json['is_deleted']),
      status: jsonString(json['status']) ?? 'sent',
      viewsCount: jsonInt(json['views_count']) ?? 0,
    );
  }

  bool get hasImage => mediaUrl != null && mediaUrl!.isNotEmpty;

  bool get hasReply =>
      replyToId != null ||
      (replyToNickname != null && replyToNickname!.isNotEmpty) ||
      (replyToText != null && replyToText!.isNotEmpty);

  String get quoteText {
    if (isDeleted) return 'Сообщение удалено';
    final text = replyToText;
    if (text != null && text.isNotEmpty) return text;
    return 'Сообщение';
  }

  Message copyWith({
    String? text,
    String? mediaUrl,
    DateTime? editedAt,
    bool? isDeleted,
    String? status,
    int? viewsCount,
    String? replyToText,
  }) {
    return Message(
      id: id,
      chatId: chatId,
      senderId: senderId,
      senderNickname: senderNickname,
      text: text ?? this.text,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      createdAt: createdAt,
      replyToId: replyToId,
      replyToNickname: replyToNickname,
      replyToText: replyToText ?? this.replyToText,
      editedAt: editedAt ?? this.editedAt,
      forwardedFromNickname: forwardedFromNickname,
      isDeleted: isDeleted ?? this.isDeleted,
      status: status ?? this.status,
      viewsCount: viewsCount ?? this.viewsCount,
    );
  }

  static const Map<String, int> _statusRank = {
    'pending': -1,
    'sent': 0,
    'delivered': 1,
    'read': 2,
  };

  /// Статус только растёт: запоздавшее событие не откатит «прочитано».
  Message withStatusFrom({required int deliveredTo, required int readTo}) {
    final next = id <= readTo
        ? 'read'
        : id <= deliveredTo
            ? 'delivered'
            : 'sent';
    final current = _statusRank[status] ?? 0;
    if ((_statusRank[next] ?? 0) <= current) return this;
    return copyWith(status: next);
  }
}

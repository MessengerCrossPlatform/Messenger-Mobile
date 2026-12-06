import 'json_utils.dart';

class Message {
  final int id;
  final int chatId;
  final int senderId;
  final String? senderNickname;
  final String? text;
  final String? mediaUrl;
  /// Все картинки сообщения. У старых записей сервер присылает только mediaUrl.
  final List<String> mediaUrls;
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
    this.mediaUrls = const <String>[],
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
      mediaUrls: _parseMediaUrls(json),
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

  /// Список картинок: новый сервер присылает media_urls, старый — media_url.
  static List<String> _parseMediaUrls(Map<String, dynamic> json) {
    final raw = json['media_urls'];
    if (raw is List) {
      final urls = raw
          .map((value) => value?.toString() ?? '')
          .where((value) => value.isNotEmpty)
          .toList();
      if (urls.isNotEmpty) return urls;
    }
    final single = jsonString(json['media_url']);
    return single == null ? const <String>[] : <String>[single];
  }

  bool get hasImage => mediaUrls.isNotEmpty;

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
    List<String>? mediaUrls,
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
      mediaUrls: mediaUrls ?? this.mediaUrls,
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

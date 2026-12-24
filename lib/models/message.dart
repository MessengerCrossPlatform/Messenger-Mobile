import 'json_utils.dart';
import 'message_reaction.dart';

class MessageMediaItem {
  final String type;
  final String url;
  final String? thumbnailUrl;
  final String? name;
  final int? size;

  const MessageMediaItem({
    required this.type,
    required this.url,
    this.thumbnailUrl,
    this.name,
    this.size,
  });

  factory MessageMediaItem.fromJson(Map<String, dynamic> json) {
    return MessageMediaItem(
      type: jsonString(json['type']) ?? 'image',
      url: jsonString(json['url']) ?? '',
      thumbnailUrl: jsonString(json['thumbnail_url']),
      name: jsonString(json['name']),
      size: jsonInt(json['size']),
    );
  }
}

class Message {
  final int id;
  final int chatId;
  final int senderId;
  final String? senderNickname;
  final String? text;
  final String? mediaUrl;

  /// Все картинки сообщения. У старых записей сервер присылает только mediaUrl.
  final List<String> mediaUrls;
  final List<MessageMediaItem> mediaItems;

  /// Голосовое сообщение: ссылка на запись и длительность в секундах.
  final String? audioUrl;
  final int? audioDuration;

  /// Видеосообщение-кружок: ссылка на файл и длительность в секундах.
  final String? videoNoteUrl;
  final int? videoNoteDuration;
  final String? videoUrl;
  final String? videoName;
  final int? videoSize;
  final String? videoThumbnailUrl;
  final String? musicUrl;
  final String? musicName;
  final int? musicSize;
  final DateTime createdAt;
  final int? replyToId;
  final String? replyToNickname;
  final String? replyToText;
  final DateTime? editedAt;
  final String? forwardedFromNickname;
  final bool isDeleted;
  final String status;

  /// Закреплено ли сообщение в чате: одновременно не больше одного.
  final bool isPinned;

  /// Сколько активных получателей прочли своё сообщение (в группе — хотя бы один).
  final int readByCount;
  final int viewsCount;
  final int commentsCount;

  /// Сводка реакций; у удалённых сообщений всегда пусто.
  final List<MessageReaction> reactions;

  const Message({
    required this.id,
    required this.chatId,
    required this.senderId,
    this.senderNickname,
    this.text,
    this.mediaUrl,
    this.mediaUrls = const <String>[],
    this.mediaItems = const <MessageMediaItem>[],
    this.audioUrl,
    this.audioDuration,
    this.videoNoteUrl,
    this.videoNoteDuration,
    this.videoUrl,
    this.videoName,
    this.videoSize,
    this.videoThumbnailUrl,
    this.musicUrl,
    this.musicName,
    this.musicSize,
    required this.createdAt,
    this.replyToId,
    this.replyToNickname,
    this.replyToText,
    this.editedAt,
    this.forwardedFromNickname,
    this.isDeleted = false,
    this.status = 'sent',
    this.isPinned = false,
    this.readByCount = 0,
    this.viewsCount = 0,
    this.commentsCount = 0,
    this.reactions = const <MessageReaction>[],
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    final deleted = jsonBool(json['is_deleted']);
    return Message(
      id: jsonInt(json['id']) ?? 0,
      chatId: jsonInt(json['chat_id']) ?? -1,
      senderId: jsonInt(json['sender_id']) ?? 0,
      senderNickname: jsonString(json['sender_nickname']),
      text: jsonString(json['text']),
      mediaUrl: jsonString(json['media_url']),
      mediaUrls: _parseMediaUrls(json),
      mediaItems: _parseMediaItems(json['media_items']),
      audioUrl: jsonString(json['audio_url']),
      audioDuration: jsonInt(json['audio_duration']),
      videoNoteUrl: jsonString(json['video_note_url']),
      videoNoteDuration: jsonInt(json['video_note_duration']),
      videoUrl: jsonString(json['video_url']),
      videoName: jsonString(json['video_name']),
      videoSize: jsonInt(json['video_size']),
      videoThumbnailUrl: jsonString(json['video_thumbnail_url']),
      musicUrl: jsonString(json['music_url']),
      musicName: jsonString(json['music_name']),
      musicSize: jsonInt(json['music_size']),
      createdAt: jsonDate(json['created_at']) ?? DateTime.now(),
      replyToId: jsonInt(json['reply_to_id']),
      replyToNickname: jsonString(json['reply_to_nickname']),
      replyToText: jsonString(json['reply_to_text']),
      editedAt: jsonDate(json['edited_at']),
      forwardedFromNickname: jsonString(json['forwarded_from_nickname']),
      isDeleted: deleted,
      status: jsonString(json['status']) ?? 'sent',
      isPinned: !deleted && jsonBool(json['is_pinned']),
      readByCount: deleted ? 0 : (jsonInt(json['read_by_count']) ?? 0),
      viewsCount: jsonInt(json['views_count']) ?? 0,
      commentsCount: jsonInt(json['comments_count']) ?? 0,
      reactions: deleted
          ? const <MessageReaction>[]
          : MessageReaction.parse(json['reactions']),
    );
  }

  static List<MessageMediaItem> _parseMediaItems(dynamic raw) {
    if (raw is! List) return const <MessageMediaItem>[];
    return raw
        .whereType<Map>()
        .map((item) => MessageMediaItem.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => item.url.isNotEmpty)
        .toList(growable: false);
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

  bool get hasAudio => audioUrl != null && audioUrl!.isNotEmpty && !isDeleted;

  bool get hasVideoNote =>
      videoNoteUrl != null && videoNoteUrl!.isNotEmpty && !isDeleted;

  bool get hasVideo => videoUrl != null && videoUrl!.isNotEmpty && !isDeleted;

  bool get hasMusic => musicUrl != null && musicUrl!.isNotEmpty && !isDeleted;

  bool get hasReply =>
      replyToId != null ||
      (replyToNickname != null && replyToNickname!.isNotEmpty) ||
      (replyToText != null && replyToText!.isNotEmpty);

  String get quoteText {
    if (isDeleted) return '';
    final text = replyToText;
    if (text != null && text.isNotEmpty) return text;
    if (hasVideoNote || hasVideo) return '📹 Видео';
    if (hasMusic) return '🎵 Музыка';
    if (hasAudio) return '🎤 Голосовое сообщение';
    if (hasImage) return '📷 Изображение';
    return 'Сообщение';
  }

  Message copyWith({
    String? text,
    String? mediaUrl,
    List<String>? mediaUrls,
    List<MessageMediaItem>? mediaItems,
    String? audioUrl,
    int? audioDuration,
    String? videoNoteUrl,
    int? videoNoteDuration,
    String? videoUrl,
    String? videoName,
    int? videoSize,
    String? videoThumbnailUrl,
    String? musicUrl,
    String? musicName,
    int? musicSize,
    DateTime? editedAt,
    bool? isDeleted,
    String? status,
    bool? isPinned,
    int? readByCount,
    int? viewsCount,
    int? commentsCount,
    List<MessageReaction>? reactions,
    String? replyToText,
    bool clearReply = false,
  }) {
    return Message(
      id: id,
      chatId: chatId,
      senderId: senderId,
      senderNickname: senderNickname,
      text: text ?? this.text,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      mediaItems: mediaItems ?? this.mediaItems,
      audioUrl: audioUrl ?? this.audioUrl,
      audioDuration: audioDuration ?? this.audioDuration,
      videoNoteUrl: videoNoteUrl ?? this.videoNoteUrl,
      videoNoteDuration: videoNoteDuration ?? this.videoNoteDuration,
      videoUrl: videoUrl ?? this.videoUrl,
      videoName: videoName ?? this.videoName,
      videoSize: videoSize ?? this.videoSize,
      videoThumbnailUrl: videoThumbnailUrl ?? this.videoThumbnailUrl,
      musicUrl: musicUrl ?? this.musicUrl,
      musicName: musicName ?? this.musicName,
      musicSize: musicSize ?? this.musicSize,
      createdAt: createdAt,
      replyToId: clearReply ? null : replyToId,
      replyToNickname: clearReply ? null : replyToNickname,
      replyToText: clearReply ? null : (replyToText ?? this.replyToText),
      editedAt: editedAt ?? this.editedAt,
      forwardedFromNickname: forwardedFromNickname,
      isDeleted: isDeleted ?? this.isDeleted,
      status: status ?? this.status,
      isPinned: isPinned ?? this.isPinned,
      readByCount: readByCount ?? this.readByCount,
      viewsCount: viewsCount ?? this.viewsCount,
      commentsCount: commentsCount ?? this.commentsCount,
      reactions: reactions ?? this.reactions,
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

  /// Применяет сводку реакций, сохраняя мою отметку там, где сервер её
  /// не прислал: события для остальных участников не содержат `reacted`.
  Message withReactionsFrom(List<MessageReaction> incoming) {
    if (isDeleted) {
      return reactions.isEmpty
          ? this
          : copyWith(reactions: const <MessageReaction>[]);
    }
    final mine = <String, bool>{
      for (final item in reactions) item.emoji: item.reacted,
    };
    final next = <MessageReaction>[];
    for (final item in incoming) {
      if (item.count <= 0) continue;
      next.add(
        item.copyWith(
          reacted: item.reactedKnown
              ? item.reacted
              : (mine[item.emoji] ?? false),
        ),
      );
    }
    return copyWith(reactions: next);
  }

  /// Применяет точные отметки участников: статус и число прочитавших.
  ///
  /// `receipts` — список словарей с `user_id`, `last_delivered_message_id`
  /// и `last_read_message_id`; сервер присылает его в событии `status`.
  Message withReceipts(List<Map<String, dynamic>> receipts) {
    var read = 0;
    var delivered = false;
    for (final receipt in receipts) {
      final userId = jsonInt(receipt['user_id']);
      if (userId == null || userId == senderId) continue;
      final lastRead = jsonInt(receipt['last_read_message_id']) ?? 0;
      final lastDelivered = jsonInt(receipt['last_delivered_message_id']) ?? 0;
      if (id <= lastRead) {
        read += 1;
        delivered = true;
      } else if (id <= lastDelivered) {
        delivered = true;
      }
    }
    final next = read > 0
        ? 'read'
        : delivered
        ? 'delivered'
        : 'sent';
    final current = _statusRank[status] ?? 0;
    final nextStatus = (_statusRank[next] ?? 0) > current ? next : status;
    return copyWith(status: nextStatus, readByCount: read);
  }
}

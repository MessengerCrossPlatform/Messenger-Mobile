import 'json_utils.dart';

class Chat {
  final int id;
  final String title;
  final bool isFavorites;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final int? peerId;
  final String? peerUsername;
  final String? avatarUrl;
  final bool isContact;
  final int unreadCount;
  final String chatType;
  final int? membersCount;
  final int? ownerId;
  final bool isSubscribed;

  /// Закреплён ли чат у текущего пользователя: такие идут первыми.
  final bool isPinned;
  final DateTime? pinnedAt;

  /// «Без звука»: push по чату не приходит, но бейдж непрочитанных остаётся.
  final bool isMuted;

  const Chat({
    required this.id,
    required this.title,
    this.isFavorites = false,
    this.lastMessage,
    this.lastMessageAt,
    this.peerId,
    this.peerUsername,
    this.avatarUrl,
    this.isContact = false,
    this.unreadCount = 0,
    this.chatType = 'private',
    this.membersCount,
    this.ownerId,
    this.isSubscribed = false,
    this.isPinned = false,
    this.pinnedAt,
    this.isMuted = false,
  });

  factory Chat.fromJson(Map<String, dynamic> json) {
    return Chat(
      id: jsonInt(json['id']) ?? 0,
      title: jsonString(json['title']) ?? 'Без названия',
      isFavorites: jsonBool(json['is_favorites']),
      lastMessage: jsonString(json['last_message']),
      lastMessageAt: jsonDate(json['last_message_at']),
      peerId: jsonInt(json['peer_id']),
      peerUsername: jsonString(json['peer_username']),
      avatarUrl: jsonString(json['avatar_url']),
      isContact: jsonBool(json['is_contact']),
      unreadCount: jsonInt(json['unread_count']) ?? 0,
      chatType: jsonString(json['chat_type']) ?? 'private',
      membersCount: jsonInt(json['members_count']),
      ownerId: jsonInt(json['owner_id']),
      isSubscribed: jsonBool(json['is_subscribed']),
      isPinned: jsonBool(json['is_pinned']),
      pinnedAt: jsonDate(json['pinned_at']),
      isMuted: jsonBool(json['is_muted']),
    );
  }

  static Chat favorites() => const Chat(
    id: -1,
    title: 'Избранное',
    isFavorites: true,
    chatType: 'favorites',
  );

  bool get isPrivate => chatType == 'private';
  bool get isGroup => chatType == 'group';
  bool get isChannel => chatType == 'channel';

  Chat copyWith({
    String? title,
    String? avatarUrl,
    bool? isContact,
    int? unreadCount,
    int? membersCount,
    bool? isSubscribed,
    bool? isPinned,
    DateTime? pinnedAt,
    bool? isMuted,
    String? lastMessage,
    DateTime? lastMessageAt,
  }) {
    return Chat(
      id: id,
      title: title ?? this.title,
      isFavorites: isFavorites,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      peerId: peerId,
      peerUsername: peerUsername,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isContact: isContact ?? this.isContact,
      unreadCount: unreadCount ?? this.unreadCount,
      chatType: chatType,
      membersCount: membersCount ?? this.membersCount,
      ownerId: ownerId,
      isSubscribed: isSubscribed ?? this.isSubscribed,
      isPinned: isPinned ?? this.isPinned,
      pinnedAt: pinnedAt ?? this.pinnedAt,
      isMuted: isMuted ?? this.isMuted,
    );
  }
}

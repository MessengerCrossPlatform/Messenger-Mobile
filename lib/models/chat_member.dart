import 'json_utils.dart';

class ChatMember {
  final int id;
  final String nickname;
  final String? avatarUrl;
  final String? username;

  const ChatMember({
    required this.id,
    required this.nickname,
    this.avatarUrl,
    this.username,
  });

  factory ChatMember.fromJson(Map<String, dynamic> json) {
    return ChatMember(
      id: jsonInt(json['id']) ?? 0,
      nickname: jsonString(json['nickname']) ?? '',
      avatarUrl: jsonString(json['avatar_url']),
      username: jsonString(json['username']),
    );
  }
}

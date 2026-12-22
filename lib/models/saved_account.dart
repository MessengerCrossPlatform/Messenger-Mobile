/// Аккаунт, в который входили на этом устройстве.
///
/// Хранит данные профиля, чтобы переключаться между аккаунтами без
/// повторного ввода пароля. Идентификатор сервера входит в ключ: на разных
/// серверах user_id может совпадать.
class SavedAccount {
  final int userId;
  final String username;
  final String nickname;
  final String? avatarUrl;
  final String baseUrl;
  final DateTime lastUsedAt;

  const SavedAccount({
    required this.userId,
    required this.username,
    required this.nickname,
    this.avatarUrl,
    required this.baseUrl,
    required this.lastUsedAt,
  });

  /// Уникальный ключ записи в реестре устройства.
  String get id => '$baseUrl|$userId';

  String get displayName => nickname.isNotEmpty ? nickname : username;

  String get usernameWithoutAt =>
      username.startsWith('@') ? username.substring(1) : username;

  SavedAccount copyWith({
    String? username,
    String? nickname,
    String? baseUrl,
    DateTime? lastUsedAt,
  }) {
    return SavedAccount(
      userId: userId,
      username: username ?? this.username,
      nickname: nickname ?? this.nickname,
      avatarUrl: avatarUrl,
      baseUrl: baseUrl ?? this.baseUrl,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  SavedAccount withAvatar(String? url) {
    return SavedAccount(
      userId: userId,
      username: username,
      nickname: nickname,
      avatarUrl: url == null || url.isEmpty ? null : url,
      baseUrl: baseUrl,
      lastUsedAt: lastUsedAt,
    );
  }

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    final lastRaw = json['last_used_at'];
    DateTime lastUsed = DateTime.fromMillisecondsSinceEpoch(0);
    if (lastRaw is num) {
      lastUsed = DateTime.fromMillisecondsSinceEpoch(lastRaw.toInt());
    } else if (lastRaw is String) {
      lastUsed = DateTime.tryParse(lastRaw) ?? lastUsed;
    }
    final avatar = json['avatar_url'] as String?;
    return SavedAccount(
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      username: (json['username'] as String?) ?? '',
      nickname: (json['nickname'] as String?) ?? '',
      avatarUrl: avatar == null || avatar.isEmpty ? null : avatar,
      baseUrl: (json['base_url'] as String?) ?? '',
      lastUsedAt: lastUsed,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user_id': userId,
        'username': username,
        'nickname': nickname,
        'avatar_url': avatarUrl ?? '',
        'base_url': baseUrl,
        'last_used_at': lastUsedAt.millisecondsSinceEpoch,
      };
}

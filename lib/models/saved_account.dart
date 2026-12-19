import 'dart:convert';

/// Аккаунт, в который входили на этом устройстве.
///
/// Хранит JWT и данные профиля, чтобы переключаться между аккаунтами без
/// повторного ввода пароля. Адрес сервера входит в идентификатор: на разных
/// серверах user_id может совпадать.
class SavedAccount {
  final int userId;
  final String token;
  final String username;
  final String nickname;
  final String? avatarUrl;
  final String baseUrl;
  final DateTime lastUsedAt;

  const SavedAccount({
    required this.userId,
    required this.token,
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
    String? token,
    String? username,
    String? nickname,
    String? baseUrl,
    DateTime? lastUsedAt,
  }) {
    return SavedAccount(
      userId: userId,
      token: token ?? this.token,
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
      token: token,
      username: username,
      nickname: nickname,
      avatarUrl: url == null || url.isEmpty ? null : url,
      baseUrl: baseUrl,
      lastUsedAt: lastUsedAt,
    );
  }

  /// Срок жизни JWT известен из поля exp. Подпись на клиенте не проверяем:
  /// она нужна только чтобы заранее подсказать «сессия истекла».
  bool get isTokenExpired {
    final parts = token.split('.');
    if (parts.length < 2) return false;
    try {
      final decoded = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final payload = jsonDecode(decoded);
      if (payload is! Map) return false;
      final exp = payload['exp'];
      if (exp is! num) return false;
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        exp.toInt() * 1000,
        isUtc: true,
      );
      return !expiresAt.isAfter(DateTime.now().toUtc());
    } catch (_) {
      return false;
    }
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
      token: (json['token'] as String?) ?? '',
      username: (json['username'] as String?) ?? '',
      nickname: (json['nickname'] as String?) ?? '',
      avatarUrl: avatar == null || avatar.isEmpty ? null : avatar,
      baseUrl: (json['base_url'] as String?) ?? '',
      lastUsedAt: lastUsed,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user_id': userId,
        'token': token,
        'username': username,
        'nickname': nickname,
        'avatar_url': avatarUrl ?? '',
        'base_url': baseUrl,
        'last_used_at': lastUsedAt.millisecondsSinceEpoch,
      };
}

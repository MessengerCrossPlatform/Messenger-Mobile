import 'json_utils.dart';

class User {
  final int id;
  final String username;
  final String nickname;
  final String? bio;
  final DateTime? birthDate;
  final String? avatarUrl;
  final String theme;
  final DateTime? createdAt;

  const User({
    required this.id,
    required this.username,
    required this.nickname,
    this.bio,
    this.birthDate,
    this.avatarUrl,
    this.theme = 'dark',
    this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: jsonInt(json['id']) ?? 0,
      username: jsonString(json['username']) ?? '',
      nickname: jsonString(json['nickname']) ?? '',
      bio: jsonString(json['bio']),
      birthDate: jsonDate(json['birth_date']),
      avatarUrl: jsonString(json['avatar_url']),
      theme: jsonString(json['theme']) ?? 'dark',
      createdAt: jsonDate(json['created_at']),
    );
  }

  /// Логин без ведущего «@» — так его вводят в полях.
  String get usernameWithoutAt =>
      username.startsWith('@') ? username.substring(1) : username;
}

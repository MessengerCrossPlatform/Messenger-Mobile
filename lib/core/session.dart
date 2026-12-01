import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Сессия: адрес сервера, JWT и данные пользователя.
///
/// Всё хранится в SharedPreferences и переживает перезапуск приложения.
/// Тема и обои — клиентские настройки, они не сбрасываются при выходе.
class Session extends ChangeNotifier {
  static const String defaultBaseUrl = 'http://92.63.97.79:8000';

  static const String _kBaseUrl = 'messenger_base_url';
  static const String _kToken = 'messenger_token';
  static const String _kUserId = 'messenger_user_id';
  static const String _kUsername = 'messenger_username';
  static const String _kNickname = 'messenger_nickname';
  static const String _kAvatar = 'messenger_avatar';
  static const String _kTheme = 'messenger_theme';
  static const String _kWallpaper = 'messenger_wallpaper';

  SharedPreferences? _prefs;

  String _baseUrl = defaultBaseUrl;
  String? _token;
  int? _userId;
  String _username = '';
  String _nickname = '';
  String? _avatarUrl;
  String _theme = 'dark';
  String? _wallpaperUrl;

  String get baseUrl => _baseUrl;
  String? get token => _token;
  int? get userId => _userId;
  String get username => _username;
  String get nickname => _nickname;
  String? get avatarUrl => _avatarUrl;
  String get theme => _theme;
  String? get wallpaperUrl => _wallpaperUrl;

  bool get isLoggedIn => _token != null && _userId != null;
  bool get isLightTheme => _theme == 'light';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;

    final storedBase = prefs.getString(_kBaseUrl);
    if (storedBase != null && storedBase.trim().isNotEmpty) {
      _baseUrl = _normalizeBaseUrl(storedBase);
    }
    _token = prefs.getString(_kToken);
    final storedId = prefs.getInt(_kUserId);
    _userId = storedId;
    _username = prefs.getString(_kUsername) ?? '';
    _nickname = prefs.getString(_kNickname) ?? '';
    _avatarUrl = _emptyToNull(prefs.getString(_kAvatar));
    _theme = prefs.getString(_kTheme) == 'light' ? 'light' : 'dark';
    _wallpaperUrl = _emptyToNull(prefs.getString(_kWallpaper));
  }

  static String _normalizeBaseUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return defaultBaseUrl;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'http://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static String? _emptyToNull(String? value) =>
      value == null || value.isEmpty ? null : value;

  Future<void> saveLogin(Map<String, dynamic> data) async {
    _token = data['access_token'] as String?;
    _userId = (data['user_id'] as num?)?.toInt();
    _username = (data['username'] as String?) ?? '';
    _nickname = (data['nickname'] as String?) ?? '';
    _avatarUrl = _emptyToNull(data['avatar_url'] as String?);

    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        if (_token != null) prefs.setString(_kToken, _token!),
        if (_userId != null) prefs.setInt(_kUserId, _userId!),
        prefs.setString(_kUsername, _username),
        prefs.setString(_kNickname, _nickname),
        prefs.setString(_kAvatar, _avatarUrl ?? ''),
      ]);
    }
    notifyListeners();
  }

  Future<void> clear() async {
    _token = null;
    _userId = null;
    _username = '';
    _nickname = '';
    _avatarUrl = null;

    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        prefs.remove(_kToken),
        prefs.remove(_kUserId),
        prefs.remove(_kUsername),
        prefs.remove(_kNickname),
        prefs.remove(_kAvatar),
      ]);
    }
    notifyListeners();
  }

  Future<void> setIdentity({String? username, String? nickname}) async {
    if (username != null) _username = username;
    if (nickname != null) _nickname = nickname;
    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        prefs.setString(_kUsername, _username),
        prefs.setString(_kNickname, _nickname),
      ]);
    }
    notifyListeners();
  }

  Future<void> setAvatar(String? url) async {
    _avatarUrl = _emptyToNull(url);
    await _prefs?.setString(_kAvatar, _avatarUrl ?? '');
    notifyListeners();
  }

  Future<void> setTheme(String theme) async {
    _theme = theme == 'light' ? 'light' : 'dark';
    await _prefs?.setString(_kTheme, _theme);
    notifyListeners();
  }

  Future<void> setWallpaper(String? url) async {
    _wallpaperUrl = _emptyToNull(url);
    if (_wallpaperUrl == null) {
      await _prefs?.remove(_kWallpaper);
    } else {
      await _prefs?.setString(_kWallpaper, _wallpaperUrl!);
    }
    notifyListeners();
  }

  Future<void> setBaseUrl(String raw) async {
    _baseUrl = _normalizeBaseUrl(raw);
    await _prefs?.setString(_kBaseUrl, _baseUrl);
    notifyListeners();
  }
}

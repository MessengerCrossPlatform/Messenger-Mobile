import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'designs.dart';
import 'reactions.dart';

/// Сессия: адрес сервера, JWT и данные пользователя.
///
/// Всё хранится в SharedPreferences и переживает перезапуск приложения.
/// Тема, дизайн, масштаб, обои и порядок кнопок навигации — клиентские
/// настройки, они не сбрасываются при выходе из аккаунта.
class Session extends ChangeNotifier {
  static const String defaultBaseUrl = 'http://92.63.97.79:8000';

  /// Логические разделы нижней панели навигации.
  static const String navContacts = 'contacts';
  static const String navChats = 'chats';
  static const String navSettings = 'settings';

  /// Порядок кнопок навигации по умолчанию.
  static const List<String> defaultNavOrder = <String>[
    navContacts,
    navChats,
    navSettings,
  ];

  static const String _kBaseUrl = 'messenger_base_url';
  static const String _kToken = 'messenger_token';
  static const String _kUserId = 'messenger_user_id';
  static const String _kUsername = 'messenger_username';
  static const String _kNickname = 'messenger_nickname';
  static const String _kAvatar = 'messenger_avatar';
  static const String _kTheme = 'messenger_theme';
  static const String _kWallpaper = 'messenger_wallpaper';
  static const String _kDesign = 'messenger_design';
  static const String _kDesignOptions = 'messenger_design_options';
  static const String _kScale = 'messenger_ui_scale';
  static const String _kCompactChats = 'messenger_compact_chats';
  static const String _kNotificationsEnabled = 'messenger_notifications';
  static const String _kQuickReaction = 'messenger_quick_reaction';
  static const String _kNavOrder = 'messenger_nav_order';

  SharedPreferences? _prefs;

  String _baseUrl = defaultBaseUrl;
  String? _token;
  int? _userId;
  String _username = '';
  String _nickname = '';
  String? _avatarUrl;
  String _theme = 'dark';
  String? _wallpaperUrl;
  String _design = 'classic';
  Map<String, Map<String, dynamic>> _designOptions =
      <String, Map<String, dynamic>>{};
  int _uiScalePercent = 100;
  bool _compactChats = false;
  bool _notificationsEnabled = true;
  String _quickReaction = defaultQuickReaction;
  List<String> _navOrder = List<String>.of(defaultNavOrder);

  String get baseUrl => _baseUrl;
  String? get token => _token;
  int? get userId => _userId;
  String get username => _username;
  String get nickname => _nickname;
  String? get avatarUrl => _avatarUrl;
  String get theme => _theme;
  String? get wallpaperUrl => _wallpaperUrl;
  String get designId => _design;
  DesignSpec get design => designById(_design);
  int get uiScalePercent => _uiScalePercent;
  double get uiScale => _uiScalePercent / 100;
  bool get compactChats => _compactChats;
  bool get notificationsEnabled => _notificationsEnabled;
  String get quickReaction => _quickReaction;

  /// Сохранённый порядок кнопок нижней панели навигации.
  List<String> get navOrder => List<String>.unmodifiable(_navOrder);

  Map<String, dynamic> optionsFor(String designId) {
    final saved = _designOptions[designId];
    if (saved == null) return <String, dynamic>{};
    return Map<String, dynamic>.from(saved);
  }

  Map<String, dynamic> get currentDesignOptions => optionsFor(_design);

  bool hasCustomOptions(String designId) =>
      (_designOptions[designId] ?? const {}).isNotEmpty;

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
    _design = designById(prefs.getString(_kDesign) ?? 'classic').id;
    _designOptions = _decodeDesignOptions(prefs.getString(_kDesignOptions));
    _uiScalePercent = (prefs.getInt(_kScale) ?? 100).clamp(85, 150).toInt();
    _compactChats = prefs.getBool(_kCompactChats) ?? false;
    _notificationsEnabled = prefs.getBool(_kNotificationsEnabled) ?? true;
    _quickReaction = resolveQuickReaction(prefs.getString(_kQuickReaction));
    _navOrder = _decodeNavOrder(prefs.getString(_kNavOrder));
  }

  static bool _validNavOrder(List<String> order) {
    if (order.length != defaultNavOrder.length) return false;
    final seen = <String>{};
    for (final id in order) {
      if (!defaultNavOrder.contains(id) || !seen.add(id)) return false;
    }
    return true;
  }

  static List<String> _decodeNavOrder(String? raw) {
    if (raw == null || raw.isEmpty) return List<String>.of(defaultNavOrder);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return List<String>.of(defaultNavOrder);
      final order = <String>[];
      for (final item in decoded) {
        if (item is! String) return List<String>.of(defaultNavOrder);
        order.add(item);
      }
      if (!_validNavOrder(order)) return List<String>.of(defaultNavOrder);
      return order;
    } catch (_) {
      return List<String>.of(defaultNavOrder);
    }
  }

  static Map<String, Map<String, dynamic>> _decodeDesignOptions(String? raw) {
    if (raw == null || raw.isEmpty) return <String, Map<String, dynamic>>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, Map<String, dynamic>>{};
      final result = <String, Map<String, dynamic>>{};
      decoded.forEach((key, value) {
        if (value is Map) {
          result[key.toString()] = Map<String, dynamic>.from(value);
        }
      });
      return result;
    } catch (_) {
      return <String, Map<String, dynamic>>{};
    }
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

  Future<void> setDesign(String designId) async {
    _design = designById(designId).id;
    await _prefs?.setString(_kDesign, _design);
    notifyListeners();
  }

  Future<void> setDesignOption(
    String designId,
    String key,
    dynamic value,
  ) async {
    final id = designById(designId).id;
    final options = Map<String, dynamic>.from(_designOptions[id] ?? const {});
    options[key] = value;
    _designOptions[id] = options;
    await _saveDesignOptions();
    notifyListeners();
  }

  Future<void> resetDesignOptions(String designId) async {
    _designOptions.remove(designById(designId).id);
    await _saveDesignOptions();
    notifyListeners();
  }

  Future<void> _saveDesignOptions() async {
    await _prefs?.setString(_kDesignOptions, jsonEncode(_designOptions));
  }

  Future<void> setUiScale(int percent) async {
    _uiScalePercent = percent.clamp(85, 150).toInt();
    await _prefs?.setInt(_kScale, _uiScalePercent);
    notifyListeners();
  }

  Future<void> setCompactChats(bool value) async {
    _compactChats = value;
    await _prefs?.setBool(_kCompactChats, value);
    notifyListeners();
  }

  Future<void> setNotificationsEnabled(bool value) async {
    _notificationsEnabled = value;
    await _prefs?.setBool(_kNotificationsEnabled, value);
    notifyListeners();
  }

  /// Эмодзи для двойного нажатия по сообщению.
  Future<void> setQuickReaction(String emoji) async {
    final normalized = normalizeReactionEmoji(emoji);
    if (!reactionEmojis.contains(normalized)) return;
    _quickReaction = normalized;
    await _prefs?.setString(_kQuickReaction, _quickReaction);
    notifyListeners();
  }

  /// Меняет порядок кнопок навигации. Некорректный список игнорируется.
  Future<void> setNavOrder(List<String> order) async {
    if (!_validNavOrder(order)) return;
    final next = List<String>.of(order);
    if (listEquals(_navOrder, next)) return;
    _navOrder = next;
    await _prefs?.setString(_kNavOrder, jsonEncode(_navOrder));
    notifyListeners();
  }

  /// Возвращает кнопки навигации в исходный порядок.
  Future<void> resetNavOrder() => setNavOrder(defaultNavOrder);

  Future<void> setBaseUrl(String raw) async {
    _baseUrl = _normalizeBaseUrl(raw);
    await _prefs?.setString(_kBaseUrl, _baseUrl);
    notifyListeners();
  }
}

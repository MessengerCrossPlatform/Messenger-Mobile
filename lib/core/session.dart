import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_account.dart';
import 'designs.dart';
import 'reactions.dart';

/// Сессия: адрес сервера, выбранный аккаунт и данные пользователя.
///
/// Всё хранится в SharedPreferences и переживает перезапуск приложения.
/// Тема, дизайн, масштаб, обои и порядок кнопок навигации — клиентские
/// настройки, они не сбрасываются при выходе из аккаунта.
///
/// Здесь же хранится реестр аккаунтов устройства: вошедшие аккаунты
/// запоминаются, чтобы переключаться между ними без пароля.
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
  static const String _kUserId = 'messenger_user_id';
  static const String _kUsername = 'messenger_username';
  static const String _kNickname = 'messenger_nickname';
  static const String _kAvatar = 'messenger_avatar';
  static const String _kTheme = 'messenger_theme';
  static const String _kWallpaper = 'messenger_wallpaper';
  static const String _kWallpaperDim = 'messenger_wallpaper_dim';
  static const String _kDesign = 'messenger_design';
  static const String _kDesignOptions = 'messenger_design_options';
  static const String _kScale = 'messenger_ui_scale';
  static const String _kCompactChats = 'messenger_compact_chats';
  static const String _kNotificationsEnabled = 'messenger_notifications';
  static const String _kQuickReaction = 'messenger_quick_reaction';
  static const String _kNavOrder = 'messenger_nav_order';
  static const String _kAccounts = 'messenger_accounts';
  static const String _kDeviceId = 'messenger_device_id';

  SharedPreferences? _prefs;
  List<SavedAccount> _accounts = <SavedAccount>[];

  String _baseUrl = defaultBaseUrl;
  String _deviceId = '';
  int? _userId;
  String _username = '';
  String _nickname = '';
  String? _avatarUrl;
  String _theme = 'dark';
  String? _wallpaperUrl;
  double _wallpaperDim = 0.25;
  String _design = 'classic';
  Map<String, Map<String, dynamic>> _designOptions =
      <String, Map<String, dynamic>>{};
  int _uiScalePercent = 100;
  bool _compactChats = false;
  bool _notificationsEnabled = true;
  bool _isBanned = false;
  String? _banReason;
  String _quickReaction = defaultQuickReaction;
  List<String> _navOrder = List<String>.of(defaultNavOrder);

  String get baseUrl => _baseUrl;
  String get deviceId => _deviceId;
  int? get userId => _userId;
  String get username => _username;
  String get nickname => _nickname;
  String? get avatarUrl => _avatarUrl;
  String get theme => _theme;
  String? get wallpaperUrl => _wallpaperUrl;
  double get wallpaperDim => _wallpaperDim;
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

  bool get isLoggedIn => _userId != null;
  bool get isBanned => _isBanned;
  String? get banReason => _banReason;

  void setBanStatus(bool banned, String? reason) {
    if (_isBanned == banned && _banReason == reason) return;
    _isBanned = banned;
    _banReason = banned ? (reason?.trim().isNotEmpty == true ? reason!.trim() : 'Причина не указана') : null;
    notifyListeners();
  }
  bool get isLightTheme => _theme == 'light';

  /// Аккаунты, в которые входили на этом устройстве (сначала недавние).
  List<SavedAccount> get savedAccounts {
    final list = List<SavedAccount>.of(_accounts);
    list.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return List<SavedAccount>.unmodifiable(list);
  }

  /// Ключ активного аккаунта в реестре устройства.
  String? get activeAccountId {
    if (!isLoggedIn) return null;
    return '$_baseUrl|$_userId';
  }

  bool isActiveAccount(SavedAccount account) =>
      isLoggedIn &&
      account.userId == _userId &&
      account.baseUrl == _baseUrl;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _deviceId = prefs.getString(_kDeviceId) ?? '';
    if (_deviceId.isEmpty) {
      _deviceId = _newDeviceId();
      await prefs.setString(_kDeviceId, _deviceId);
    }

    final storedBase = prefs.getString(_kBaseUrl);
    if (storedBase != null && storedBase.trim().isNotEmpty) {
      _baseUrl = _normalizeBaseUrl(storedBase);
    }
    final storedId = prefs.getInt(_kUserId);
    _userId = storedId;
    _username = prefs.getString(_kUsername) ?? '';
    _nickname = prefs.getString(_kNickname) ?? '';
    _avatarUrl = _emptyToNull(prefs.getString(_kAvatar));
    _accounts = _decodeAccounts(prefs.getString(_kAccounts));
    // Старые установки переносят активный аккаунт в реестр по user_id.
    // JWT больше не читается и удаляется из локального хранилища.
    if (prefs.getString(_kAccounts) == null && _userId != null) {
      _accounts = <SavedAccount>[
        SavedAccount(
          userId: _userId!,
          username: _username,
          nickname: _nickname,
          avatarUrl: _avatarUrl,
          baseUrl: _baseUrl,
          lastUsedAt: DateTime.now(),
        ),
      ];
    }
    // Перезаписываем старый реестр в формате без token-полей и удаляем
    // отдельный JWT-ключ из SharedPreferences.
    await _saveAccounts();
    await prefs.remove('messenger_token');
    _theme = prefs.getString(_kTheme) == 'light' ? 'light' : 'dark';
    _wallpaperUrl = _emptyToNull(prefs.getString(_kWallpaper));
    _wallpaperDim = (prefs.getDouble(_kWallpaperDim) ?? 0.25).clamp(0.0, 0.8).toDouble();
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

  static String _newDeviceId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static String? _emptyToNull(String? value) =>
      value == null || value.isEmpty ? null : value;

  static List<SavedAccount> _decodeAccounts(String? raw) {
    if (raw == null || raw.isEmpty) return <SavedAccount>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <SavedAccount>[];
      final result = <SavedAccount>[];
      final seen = <String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        final account = SavedAccount.fromJson(Map<String, dynamic>.from(item));
        if (account.userId <= 0 || account.baseUrl.isEmpty) {
          continue;
        }
        if (seen.add(account.id)) result.add(account);
      }
      return result;
    } catch (_) {
      return <SavedAccount>[];
    }
  }

  Future<void> _saveAccounts() async {
    final raw = jsonEncode(_accounts.map((account) => account.toJson()).toList());
    await _prefs?.setString(_kAccounts, raw);
  }

  void _upsertAccount(SavedAccount account) {
    final index = _accounts.indexWhere((item) => item.id == account.id);
    if (index >= 0) {
      _accounts[index] = account;
    } else {
      _accounts.add(account);
    }
  }

  /// Обновляет запись активного аккаунта в памяти. Возвращает, была ли
  /// найдена запись (нужно, чтобы не переписывать реестр впустую).
  bool _updateActiveAccountSync(
    SavedAccount Function(SavedAccount account) update,
  ) {
    final id = activeAccountId;
    if (id == null) return false;
    final index = _accounts.indexWhere((account) => account.id == id);
    if (index < 0) return false;
    _accounts[index] = update(_accounts[index]);
    return true;
  }

  Future<void> saveLogin(Map<String, dynamic> data) async {
    _userId = (data['user_id'] as num?)?.toInt();
    _username = (data['username'] as String?) ?? '';
    _nickname = (data['nickname'] as String?) ?? '';
    _avatarUrl = _emptyToNull(data['avatar_url'] as String?);
    _isBanned = data['is_banned'] == true;
    _banReason = _isBanned ? (data['ban_reason'] as String? ?? 'Причина не указана') : null;

    final loggedIn = _userId != null;
    if (loggedIn) {
      _upsertAccount(
        SavedAccount(
          userId: _userId!,
          username: _username,
          nickname: _nickname,
          avatarUrl: _avatarUrl,
          baseUrl: _baseUrl,
          lastUsedAt: DateTime.now(),
        ),
      );
    }

    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        if (_userId != null) prefs.setInt(_kUserId, _userId!),
        prefs.setString(_kUsername, _username),
        prefs.setString(_kNickname, _nickname),
        prefs.setString(_kAvatar, _avatarUrl ?? ''),
        if (loggedIn) _saveAccounts(),
      ]);
    }
    notifyListeners();
  }

  /// Выход из аккаунта: активная сессия снимается, но запись остаётся
  /// в списке сохранённых — войти обратно можно одним нажатием.
  Future<void> clear() async {
    _userId = null;
    _username = '';
    _nickname = '';
    _avatarUrl = null;
    _isBanned = false;
    _banReason = null;

    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        prefs.remove(_kUserId),
        prefs.remove(_kUsername),
        prefs.remove(_kNickname),
        prefs.remove(_kAvatar),
      ]);
    }
    notifyListeners();
  }

  /// Убирает активный аккаунт из реестра устройства и снимает сессию.
  /// Остальные сохранённые аккаунты при этом не трогаются.
  Future<void> removeActiveAccount() async {
    final id = activeAccountId;
    if (id == null) {
      if (isLoggedIn) await clear();
      return;
    }
    final before = _accounts.length;
    _accounts.removeWhere((account) => account.id == id);
    if (_accounts.length != before) {
      await _saveAccounts();
    }
    await clear();
  }

  /// Убирает сохранённый аккаунт с устройства. Активный при этом выходит.
  Future<void> removeSavedAccount(String id) async {
    final before = _accounts.length;
    _accounts.removeWhere((account) => account.id == id);
    if (_accounts.length == before) return;
    await _saveAccounts();
    if (activeAccountId == id) {
      await clear();
    } else {
      notifyListeners();
    }
  }

  /// Делает сохранённый аккаунт активным без запроса к серверу.
  /// Возвращает false, если записи с таким id нет.
  Future<bool> switchAccount(String id) async {
    final index = _accounts.indexWhere((account) => account.id == id);
    if (index < 0) return false;
    final account = _accounts[index].copyWith(lastUsedAt: DateTime.now());
    _accounts[index] = account;

    _baseUrl = account.baseUrl;
    _userId = account.userId;
    _username = account.username;
    _nickname = account.nickname;
    _avatarUrl = account.avatarUrl;
    _isBanned = false;
    _banReason = null;

    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        prefs.setString(_kBaseUrl, _baseUrl),
        prefs.setInt(_kUserId, account.userId),
        prefs.setString(_kUsername, account.username),
        prefs.setString(_kNickname, account.nickname),
        prefs.setString(_kAvatar, account.avatarUrl ?? ''),
        _saveAccounts(),
      ]);
    }
    notifyListeners();
    return true;
  }

  Future<void> setIdentity({String? username, String? nickname}) async {
    if (username != null) _username = username;
    if (nickname != null) _nickname = nickname;
    final changed = _updateActiveAccountSync(
      (account) => account.copyWith(
        username: _username,
        nickname: _nickname,
      ),
    );
    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        prefs.setString(_kUsername, _username),
        prefs.setString(_kNickname, _nickname),
        if (changed) _saveAccounts(),
      ]);
    }
    notifyListeners();
  }

  Future<void> setAvatar(String? url) async {
    _avatarUrl = _emptyToNull(url);
    final changed = _updateActiveAccountSync(
      (account) => account.withAvatar(_avatarUrl),
    );
    final prefs = _prefs;
    if (prefs != null) {
      await Future.wait([
        prefs.setString(_kAvatar, _avatarUrl ?? ''),
        if (changed) _saveAccounts(),
      ]);
    }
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

  Future<void> setWallpaperDim(double value) async {
    _wallpaperDim = value.clamp(0.0, 0.8).toDouble();
    await _prefs?.setDouble(_kWallpaperDim, _wallpaperDim);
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

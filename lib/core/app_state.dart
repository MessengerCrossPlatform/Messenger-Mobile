import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat.dart';
import '../models/presence.dart';
import 'api_client.dart';
import 'realtime.dart';
import 'session.dart';
import 'utils.dart';

/// Общее состояние приложения: список чатов и присутствие пользователей.
///
/// Экран чата слушает события WebSocket сам, а здесь собрано то, что нужно
/// списку чатов и шапкам: превью, непрочитанные, зелёные точки.
class AppState extends ChangeNotifier {
  final Session session;
  final ApiClient api;
  final RealtimeClient realtime;

  List<Chat> chats = <Chat>[];
  bool loadingChats = false;
  String? chatsError;

  Set<int> _online = <int>{};
  Map<int, DateTime?> _lastSeen = <int, DateTime?>{};

  StreamSubscription<Map<String, dynamic>>? _eventsSub;
  Timer? _refreshTimer;
  int _chatsGeneration = 0;
  bool _running = false;
  String? _activeAccountId;
  Map<int, String> _drafts = <int, String>{};
  Future<void> _draftsLoadFuture = Future<void>.value();
  Future<void> _draftSaveQueue = Future<void>.value();

  AppState({
    required this.session,
    required this.api,
    required this.realtime,
  }) {
    session.addListener(_onSessionChanged);
    api.onUnauthorized = _onUnauthorized;
    api.onBanned = (reason) => session.setBanStatus(true, reason);
    realtime.connected.addListener(_onConnectionChanged);
    if (session.isLoggedIn) {
      _start();
    }
  }

  bool get isRunning => _running;

  int get unreadTotal =>
      chats.fold<int>(0, (sum, chat) => sum + chat.unreadCount);

  Chat? findChat(int chatId) {
    for (final chat in chats) {
      if (chat.id == chatId) return chat;
    }
    return null;
  }

  void _onSessionChanged() {
    if (session.isBanned) {
      if (_running) _stop();
      return;
    }
    final accountId = session.activeAccountId;
    if (accountId == _activeAccountId) return;
    // Аккаунт сменился без выхода: старые чаты, присутствие и сокет
    // принадлежат прежнему пользователю — перезапускаем всё заново.
    if (_running) _stop();
    if (accountId != null) _start();
  }

  void _onUnauthorized() {
    if (session.isLoggedIn) {
      // Протух только токен активного аккаунта: убираем его из реестра
      // устройства, остальные сохранённые аккаунты остаются.
      session.removeActiveAccount();
    }
  }

  void _start() {
    if (_running) return;
    _running = true;
    _activeAccountId = session.activeAccountId;
    _draftsLoadFuture = _loadDrafts(_activeAccountId);
    _eventsSub = realtime.events.listen(_onRealtimeEvent);
    // Подключение не блокирует загрузку списка: если сервер недоступен,
    // чаты всё равно попробуют загрузиться и покажут понятную ошибку.
    realtime.connect();
    loadChats();
    loadPresence();
  }

  void _stop() {
    _running = false;
    _activeAccountId = null;
    _drafts = <int, String>{};
    _draftsLoadFuture = Future<void>.value();
    _eventsSub?.cancel();
    _eventsSub = null;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    realtime.disconnect();
    chats = <Chat>[];
    _online = <int>{};
    _lastSeen = <int, DateTime?>{};
    loadingChats = false;
    chatsError = null;
    notifyListeners();
  }

  void _onConnectionChanged() {
    if (!_running || !realtime.connected.value) return;
    // После обрыва события могли потеряться — сверяемся с сервером.
    loadPresence();
    refreshChats(immediate: true);
  }

  Future<void> loadChats({bool showLoading = true}) async {
    final generation = ++_chatsGeneration;
    if (showLoading && chats.isEmpty) {
      loadingChats = true;
      notifyListeners();
    }
    try {
      final result = await api.getChats();
      if (generation != _chatsGeneration) return;
      chats = result;
      chatsError = null;
    } on ApiException catch (error) {
      if (generation != _chatsGeneration) return;
      chatsError = error.message;
    } catch (_) {
      if (generation != _chatsGeneration) return;
      chatsError = 'Не удалось загрузить чаты';
    } finally {
      if (generation == _chatsGeneration) {
        loadingChats = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadPresence() async {
    try {
      final PresenceSnapshot snapshot = await api.getPresence();
      _online = snapshot.online;
      _lastSeen = snapshot.lastSeen;
      notifyListeners();
    } catch (_) {
      // Присутствие — вспомогательная информация; чат работает и без него.
    }
  }

  void refreshChats({bool immediate = false}) {
    _refreshTimer?.cancel();
    if (immediate) {
      loadChats(showLoading: false);
      return;
    }
    _refreshTimer = Timer(
      const Duration(milliseconds: 280),
      () => loadChats(showLoading: false),
    );
  }

  void _onRealtimeEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    switch (type) {
      case 'message':
        _onIncomingMessage(event);
        break;
      case 'presence':
        _onPresence(event);
        break;
      case 'avatar_updated':
        final userId = _asInt(event['user_id']);
        if (userId == session.userId) {
          session.setAvatar(event['avatar_url'] as String?);
        }
        refreshChats();
        break;
      case 'chat_updated':
        refreshChats();
        break;
    }
  }

  void _onIncomingMessage(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    final messageId = _asInt(event['id']);
    final senderId = _asInt(event['sender_id']);
    final viewsCount = _asInt(event['views_count']) ?? 0;
    final mine = senderId != null && senderId == session.userId;

    // Список чатов открыт, сообщение получено — отмечаем доставку, чтобы
    // отправитель увидел вторую галочку. В канале считаются только просмотры.
    if (!mine &&
        chatId != null &&
        chatId > 0 &&
        messageId != null &&
        viewsCount == 0) {
      api.markDelivered(chatId, messageId).catchError((Object _) {});
    }
    refreshChats();
  }

  void _onPresence(Map<String, dynamic> event) {
    final userId = _asInt(event['user_id']);
    if (userId == null || userId <= 0) return;
    final online = event['online'] == true;
    if (online) {
      _online.add(userId);
    } else {
      _online.remove(userId);
    }
    if (event.containsKey('last_seen_at')) {
      final lastSeen = parseServerDate(event['last_seen_at']);
      if (lastSeen == null) {
        _lastSeen.remove(userId);
      } else {
        _lastSeen[userId] = lastSeen;
      }
    }
    notifyListeners();
  }

  bool isOnline(int? userId) =>
      userId != null && userId > 0 && _online.contains(userId);

  DateTime? lastSeenOf(int? userId) =>
      userId == null ? null : _lastSeen[userId];

  String presenceText(int? userId) {
    if (userId == null || userId <= 0) return '';
    if (isOnline(userId)) return 'в сети';
    final lastSeen = _lastSeen[userId];
    return lastSeen == null ? 'не в сети' : formatLastSeen(lastSeen);
  }


  String? draftFor(int chatId) => _drafts[chatId];

  Future<String?> loadDraft(int chatId) async {
    final accountId = session.activeAccountId;
    await _draftsLoadFuture;
    if (accountId == null ||
        accountId != _activeAccountId ||
        accountId != session.activeAccountId) {
      return null;
    }
    return _drafts[chatId];
  }

  Future<void> setDraft(int chatId, String text) async {
    final accountId = session.activeAccountId;
    if (accountId == null) return;
    await _draftsLoadFuture;
    if (accountId != _activeAccountId ||
        accountId != session.activeAccountId) {
      return;
    }

    final value = text.trim().isEmpty ? null : text;
    if (value == null) {
      _drafts.remove(chatId);
    } else {
      _drafts[chatId] = value;
    }
    notifyListeners();

    final snapshot = <String, String>{
      for (final entry in _drafts.entries) entry.key.toString(): entry.value,
    };
    final raw = jsonEncode(snapshot);
    final key = _draftStorageKey(accountId);
    _draftSaveQueue = _draftSaveQueue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (snapshot.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, raw);
      }
    }).catchError((Object _) {});
    await _draftSaveQueue;
  }

  Future<void> clearDraft(int chatId) => setDraft(chatId, '');

  Future<void> _loadDrafts(String? accountId) async {
    _drafts = <int, String>{};
    if (accountId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (accountId != _activeAccountId) return;
      final raw = prefs.getString(_draftStorageKey(accountId));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final chatId = int.tryParse(entry.key.toString());
            final text = entry.value;
            if (chatId != null && text is String && text.trim().isNotEmpty) {
              _drafts[chatId] = text;
            }
          }
        }
      }
    } catch (_) {
      if (accountId != _activeAccountId) return;
      _drafts = <int, String>{};
    }
    if (accountId == _activeAccountId) notifyListeners();
  }

  String _draftStorageKey(String accountId) {
    final encoded = base64Url.encode(utf8.encode(accountId)).replaceAll('=', '');
    return 'messenger_drafts_$encoded';
  }

  void updateChatLocal(Chat updated) {
    final index = chats.indexWhere((chat) => chat.id == updated.id);
    if (index >= 0) {
      chats[index] = updated;
    } else {
      chats.insert(0, updated);
    }
    notifyListeners();
  }

  void removeChatLocal(int chatId) {
    chats.removeWhere((chat) => chat.id == chatId);
    notifyListeners();
  }

  Future<void> refreshAll() async {
    await Future.wait([
      loadChats(showLoading: false),
      loadPresence(),
    ]);
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value');
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    realtime.connected.removeListener(_onConnectionChanged);
    _eventsSub?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }
}

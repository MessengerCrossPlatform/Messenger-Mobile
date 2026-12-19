import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'session.dart';

/// WebSocket-соединение с сервером: сообщения, правки, удаления, статусы,
/// присутствие и «печатает…». Переподключается сам с растущей паузой.
class RealtimeClient {
  final Session session;

  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();
  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  bool _manuallyClosed = false;
  bool _connecting = false;
  int _backoffMs = 1000;
  // Номер попытки подключения: после disconnect() старые попытки, которые
  // ещё не успели открыться, не должны перебивать новое соединение.
  int _generation = 0;

  final Set<int> _seen = <int>{};
  final Map<int, int> _typingSentAt = <int, int>{};

  static const int _maxSeen = 500;
  static const int _typingIntervalMs = 2000;

  RealtimeClient(this.session);

  Stream<Map<String, dynamic>> get events => _events.stream;

  Future<void> connect() async {
    _manuallyClosed = false;
    await _open();
  }

  Future<void> ensureConnected() async {
    if (_manuallyClosed) {
      await connect();
      return;
    }
    if (!connected.value) await _open();
  }

  Future<void> _open() async {
    if (_manuallyClosed || _connecting || _channel != null) return;

    final token = session.token;
    final userId = session.userId;
    if (token == null || token.isEmpty || userId == null) return;

    final generation = _generation;
    _connecting = true;
    WebSocketChannel? channel;
    try {
      final base = Uri.parse(session.baseUrl);
      final uri = base.replace(
        scheme: base.scheme == 'https' ? 'wss' : 'ws',
        path: '/ws/$userId',
        queryParameters: {'token': token},
      );
      channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 12));

      if (_manuallyClosed || generation != _generation) {
        await channel.sink.close();
        return;
      }

      _channel = channel;
      _backoffMs = 1000;
      _typingSentAt.clear();
      connected.value = true;
      _subscription = channel.stream.listen(
        _onData,
        onDone: _onDisconnected,
        onError: (_) => _onDisconnected(),
        cancelOnError: true,
      );
    } catch (_) {
      try {
        await channel?.sink.close();
      } catch (_) {
        // Сокет мог не открыться — закрывать нечего.
      }
      if (generation == _generation) _scheduleRetry();
    } finally {
      if (generation == _generation) _connecting = false;
    }
  }

  void _onDisconnected() {
    _subscription?.cancel();
    _subscription = null;
    _channel = null;
    if (connected.value) connected.value = false;
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_manuallyClosed || _retryTimer != null) return;
    final delay = Duration(milliseconds: _backoffMs);
    _backoffMs = min(_backoffMs * 2, 15000);
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      _open();
    });
  }

  void _onData(dynamic raw) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw as String);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;

    final event = <String, dynamic>{};
    decoded.forEach((key, value) => event[key.toString()] = value);

    // Сервер присылает error в ответ на некорректный ввод по сокету.
    if (event['error'] != null) return;

    final type = event['type']?.toString();
    if (type == null || type == 'message') {
      final id = _asInt(event['id']);
      if (id != null) {
        if (_seen.contains(id)) return;
        _seen.add(id);
        if (_seen.length > _maxSeen) {
          final list = _seen.toList();
          _seen
            ..clear()
            ..addAll(list.sublist(list.length - _maxSeen ~/ 2));
        }
      }
    }

    _events.add(event);
  }

  /// Своё сообщение уже показано по ответу HTTP — сокетную копию пропускаем.
  void markSeen(int id) {
    _seen.add(id);
    if (_seen.length > _maxSeen) {
      final list = _seen.toList();
      _seen
        ..clear()
        ..addAll(list.sublist(list.length - _maxSeen ~/ 2));
    }
  }

  bool send(Map<String, dynamic> data) {
    final channel = _channel;
    if (channel == null || !connected.value) return false;
    try {
      channel.sink.add(jsonEncode(data));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Не чаще раза в две секунды на чат: сервер не хранит состояние,
  /// а получатель сам гасит индикатор по таймауту.
  void sendTyping(int chatId) {
    if (chatId <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _typingSentAt[chatId] ?? 0;
    if (now - last < _typingIntervalMs) return;
    if (send({'type': 'typing', 'chat_id': chatId})) {
      _typingSentAt[chatId] = now;
    }
  }

  Future<void> disconnect() async {
    _manuallyClosed = true;
    _generation++;
    _connecting = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    final subscription = _subscription;
    _subscription = null;
    final channel = _channel;
    _channel = null;
    if (connected.value) connected.value = false;
    await subscription?.cancel();
    try {
      await channel?.sink.close();
    } catch (_) {
      // Соединение уже могло закрыться само.
    }
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value');
  }

  void dispose() {
    disconnect();
    connected.dispose();
    _events.close();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../models/chat.dart';
import '../models/chat_member.dart';
import '../models/chat_search.dart';
import '../models/message.dart';
import '../models/message_comment.dart';
import '../models/message_reader.dart';
import '../models/message_reaction.dart';
import '../models/message_removal.dart';
import '../models/presence.dart';
import '../models/user.dart';
import 'session.dart';
import 'utils.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

/// Загружаемый файл: байты, имя и MIME-тип.
class UploadData {
  final Uint8List bytes;
  final String filename;
  final String mimeType;

  const UploadData({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });

  int get size => bytes.length;
}

String guessMimeType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.bmp')) return 'image/bmp';
  return 'image/jpeg';
}

String guessAudioMimeType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.m4a') ||
      lower.endsWith('.mp4') ||
      lower.endsWith('.aac')) {
    return 'audio/mp4';
  }
  if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
  if (lower.endsWith('.wav')) return 'audio/wav';
  if (lower.endsWith('.mp3')) return 'audio/mpeg';
  return 'audio/webm';
}

String guessVideoMimeType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.mov')) return 'video/quicktime';
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  return 'video/mp4';
}

String guessMusicMimeType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.mp3')) return 'audio/mpeg';
  if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
  if (lower.endsWith('.wav')) return 'audio/wav';
  if (lower.endsWith('.flac')) return 'audio/flac';
  if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
  return 'application/octet-stream';
}

String guessVideoNoteMimeType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.ogv')) return 'video/ogg';
  return 'video/mp4';
}

/// HTTP-клиент к тому же FastAPI, что и веб-версия.
class ApiClient {
  final Session session;
  final http.Client _client = http.Client();

  void Function(String reason)? onBanned;

  ApiClient(this.session);

  String absoluteUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    return '${session.baseUrl}$path';
  }

  String? mediaUrl(String? path) => mediaUrlForBase(session.baseUrl, path);

  /// Ссылка на файл для конкретного адреса сервера: сохранённый аккаунт
  /// может относиться к другому серверу, чем текущий активный.
  String? mediaUrlForBase(String baseUrl, String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return '$base$path';
  }

  Map<String, String> _headers({bool auth = true}) {
    final headers = <String, String>{'Accept': 'application/json'};
    final userId = session.userId;
    if (auth && userId != null) {
      headers['X-User-ID'] = '$userId';
    }
    return headers;
  }

  Future<dynamic> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    try {
      final request = http.Request(method, Uri.parse(absoluteUrl(path)));
      request.headers.addAll(_headers(auth: auth));
      if (body != null) {
        request.headers['Content-Type'] = 'application/json; charset=utf-8';
        request.body = jsonEncode(body);
      }
      final streamed = await _client.send(request).timeout(timeout);
      final bytes = await streamed.stream.toBytes();
      return _decode(
        streamed.statusCode,
        bytes,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('Сервер не ответил. Проверьте соединение.');
    } catch (_) {
      throw const ApiException(
        'Не удалось подключиться к серверу. Проверьте адрес и интернет.',
      );
    }
  }

  Future<dynamic> _requestMultipart(
    String method,
    String path, {
    Map<String, String> fields = const {},
    UploadData? file,
    List<UploadData> files = const <UploadData>[],
    List<UploadData> thumbnails = const <UploadData>[],
    bool auth = true,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    try {
      final request = http.MultipartRequest(
        method,
        Uri.parse(absoluteUrl(path)),
      );
      request.headers.addAll(_headers(auth: auth));
      request.fields.addAll(fields);
      if (file != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            file.bytes,
            filename: file.filename,
            contentType: MediaType.parse(file.mimeType),
          ),
        );
      }
      for (var index = 0; index < files.length; index++) {
        final item = files[index];
        final field = path == '/api/messages/video' && index == 0 ? 'file' : 'files';
        request.files.add(http.MultipartFile.fromBytes(field, item.bytes, filename: item.filename, contentType: MediaType.parse(item.mimeType)));
      }
      for (final item in thumbnails) {
        request.files.add(http.MultipartFile.fromBytes(path == '/api/messages/video' ? 'thumbnail' : 'thumbnails', item.bytes, filename: item.filename, contentType: MediaType.parse(item.mimeType)));
      }
      final streamed = await _client.send(request).timeout(timeout);
      final bytes = await streamed.stream.toBytes();
      return _decode(
        streamed.statusCode,
        bytes,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('Сервер не ответил. Проверьте соединение.');
    } catch (_) {
      throw const ApiException(
        'Не удалось отправить файл. Проверьте соединение и размер файла.',
      );
    }
  }

  dynamic _decode(
    int status,
    List<int> bytes,
  ) {
    final raw = utf8.decode(bytes, allowMalformed: true).trim();
    dynamic data;
    if (raw.isNotEmpty) {
      try {
        data = jsonDecode(raw);
      } catch (_) {
        data = null;
      }
    }

    if (status >= 200 && status < 300) return data;

    var message = 'Ошибка сервера ($status)';
    if (data is Map) {
      final detail = data['detail'];
      if (status == 403 && detail is Map && detail['code'] == 'ACCOUNT_BANNED') {
        final reason = detail['reason']?.toString() ?? 'Причина не указана';
        onBanned?.call(reason);
        message = 'Аккаунт заблокирован: $reason';
      } else if (status == 403 && detail is Map && detail['code'] == 'USER_BLOCKED') {
        message = detail['message']?.toString() ?? 'Пользователь запретил вам писать ему';
      } else if (detail is String && detail.isNotEmpty) {
        message = detail;
      } else if (detail is List && detail.isNotEmpty) {
        message = 'Проверьте введённые данные';
      } else if (detail != null) {
        message = detail.toString();
      }
    }
    throw ApiException(_localize(message), status);
  }

  /// Сервер отвечает техническими терминами — показываем их по-русски.
  String _localize(String message) {
    return message
        .replaceAll(
          'Этот username уже занят',
          'Это имя пользователя уже занято',
        )
        .replaceAll(
          'Неверный username или пароль',
          'Неверное имя пользователя или пароль',
        )
        .replaceAll(
          'Пользователь с таким username не найден',
          'Пользователь с таким именем пользователя не найден',
        )
        .replaceAll('Введите username', 'Введите имя пользователя')
        .replaceAll(
          'Пишите username без символа @',
          'Пишите имя пользователя без символа @',
        )
        .replaceAll(
          'Username не может быть длиннее',
          'Имя пользователя не может быть длиннее',
        )
        .replaceAll('Username: только', 'Имя пользователя: только')
        .replaceAll('Введите nickname', 'Введите имя')
        .replaceAll('Пишите nickname без символа @', 'Пишите имя без символа @')
        .replaceAll(
          'Nickname не может быть длиннее',
          'Имя не может быть длиннее',
        )
        .replaceAll('Nickname: только', 'Имя: только');
  }

  // ==========================================
  // Аккаунт
  // ==========================================

  Future<User> register(String username, String password) async {
    final data = await _requestJson(
      'POST',
      '/api/register',
      body: {'username': username, 'password': password},
      auth: false,
    );
    return User.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    final data = await _requestJson(
      'POST',
      '/api/login',
      body: {'username': username, 'password': password},
      auth: false,
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<User> getMe() async {
    final data = await _requestJson('GET', '/api/me');
    final map = Map<String, dynamic>.from(data as Map);
    session.setBanStatus(map['is_banned'] == true, map['ban_reason']?.toString());
    return User.fromJson(map);
  }

  Future<User> updateMe(Map<String, dynamic> changes) async {
    final data = await _requestJson('PATCH', '/api/me', body: changes);
    return User.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<User> getUser(int userId) async {
    final data = await _requestJson('GET', '/api/users/$userId');
    return User.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<List<User>> searchUsers(String query) async {
    final suffix = query.trim().isEmpty
        ? ''
        : '?q=${Uri.encodeQueryComponent(query.trim())}';
    final data = await _requestJson('GET', '/api/users$suffix');
    return _list(data).map(User.fromJson).toList();
  }

  Future<User> uploadAvatar(UploadData file) async {
    final data = await _requestMultipart(
      'POST',
      '/api/accounts/avatar',
      file: file,
    );
    return User.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<String> uploadWallpaper(UploadData file) async {
    final data = await _requestMultipart(
      'POST',
      '/api/accounts/wallpaper',
      file: file,
    );
    final map = Map<String, dynamic>.from(data as Map);
    return map['url'] as String? ?? '';
  }

  Future<void> changePassword(String currentPassword, String newPassword) async {
    await _requestJson(
      'POST',
      '/api/account/change-password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
  }

  Future<void> deleteAccount(String password) async {
    await _requestJson(
      'POST',
      '/api/account/delete',
      body: {'password': password},
    );
  }

  // ==========================================
  // Push-уведомления
  // ==========================================

  Future<void> registerPushDevice(
    String token, {
    required String platform,
  }) async {
    await _requestJson(
      'POST',
      '/api/push/devices',
      body: {'token': token, 'platform': platform},
    );
  }

  Future<void> unregisterPushDevice(String token) async {
    await _requestJson('DELETE', '/api/push/devices', body: {'token': token});
  }

  // ==========================================
  // Статистика

  Future<void> registerStatsDevice(String deviceId) async {
    await _requestJson(
      'POST',
      '/api/stats/device',
      body: {'device_id': deviceId, 'platform': 'mobile'},
    );
  }

  Future<Map<String, dynamic>> getStats() async {
    final data = await _requestJson('GET', '/api/stats');
    return Map<String, dynamic>.from(data as Map);
  }

  // Контакты
  // ==========================================

  Future<List<User>> getContacts() async {
    final data = await _requestJson('GET', '/api/contacts');
    return _list(data).map(User.fromJson).toList();
  }

  Future<User> addContact(String username) async {
    final data = await _requestJson(
      'POST',
      '/api/contacts',
      body: {'username': username},
    );
    return User.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> removeContact(int userId) async {
    await _requestJson('DELETE', '/api/contacts/$userId');
  }

  Future<List<Map<String, dynamic>>> getBlocks() async {
    final data = await _requestJson('GET', '/api/blocks');
    return _list(data).map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<void> blockUser(int userId) async {
    await _requestJson('POST', '/api/blocks/$userId');
  }

  Future<void> unblockUser(int userId) async {
    await _requestJson('DELETE', '/api/blocks/$userId');
  }

  // ==========================================
  // Чаты
  // ==========================================

  Future<List<Chat>> getChats() async {
    final data = await _requestJson('GET', '/api/chats');
    final map = Map<String, dynamic>.from(data as Map);
    return _list(map['chats']).map(Chat.fromJson).toList();
  }

  /// Поиск по всей истории: сервер возвращает чаты с фрагментами сообщений.
  Future<List<ChatSearchResult>> searchChats(String query) async {
    final suffix = query.trim().isEmpty
        ? ''
        : '?q=${Uri.encodeQueryComponent(query.trim())}';
    final data = await _requestJson('GET', '/api/chats/search$suffix');
    final map = Map<String, dynamic>.from(data as Map);
    return _list(map['results']).map(ChatSearchResult.fromJson).toList();
  }

  Future<PresenceSnapshot> getPresence() async {
    final data = await _requestJson('GET', '/api/presence');
    final map = Map<String, dynamic>.from(data as Map);
    final online = <int>{};
    final rawOnline = map['online'];
    if (rawOnline is List) {
      for (final value in rawOnline) {
        final id = value is num ? value.toInt() : int.tryParse('$value');
        if (id != null) online.add(id);
      }
    }
    final lastSeen = <int, DateTime?>{};
    final rawLastSeen = map['last_seen'];
    if (rawLastSeen is Map) {
      rawLastSeen.forEach((key, value) {
        final id = key is num ? key.toInt() : int.tryParse('$key');
        if (id != null) lastSeen[id] = parseServerDate(value);
      });
    }
    return PresenceSnapshot(online: online, lastSeen: lastSeen);
  }

  Future<Chat> createChat(String username) async {
    final data = await _requestJson(
      'POST',
      '/api/chats',
      body: {'username': username},
    );
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Chat> createGroup(String name, List<int> userIds) async {
    final data = await _requestJson(
      'POST',
      '/api/chats/group',
      body: {'name': name, 'user_ids': userIds},
    );
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Chat> createChannel(String name) async {
    final data = await _requestJson(
      'POST',
      '/api/chats/channels',
      body: {'name': name},
    );
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<List<Chat>> getChannels({String query = ''}) async {
    final suffix = query.trim().isEmpty
        ? ''
        : '?query=${Uri.encodeQueryComponent(query.trim())}';
    final data = await _requestJson('GET', '/api/chats/channels$suffix');
    final map = Map<String, dynamic>.from(data as Map);
    return _list(map['channels']).map(Chat.fromJson).toList();
  }

  Future<Chat> getChannel(int chatId) async {
    final data = await _requestJson('GET', '/api/chats/channels/$chatId');
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Chat> subscribeChannel(int chatId) async {
    final data = await _requestJson('POST', '/api/chats/$chatId/subscribe');
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Chat> unsubscribeChannel(int chatId) async {
    final data = await _requestJson('DELETE', '/api/chats/$chatId/subscribe');
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> deleteChannel(int chatId) async {
    await _requestJson('DELETE', '/api/chats/channels/$chatId');
  }

  Future<List<ChatMember>> getChannelMembers(int chatId) async {
    final data = await _requestJson('GET', '/api/chats/channels/$chatId/members');
    return _list(data).map(ChatMember.fromJson).toList();
  }

  Future<ChatMember> addChannelMember(int chatId, int userId) async {
    final data = await _requestJson(
      'POST',
      '/api/chats/channels/$chatId/members',
      body: {'user_id': userId},
    );
    return ChatMember.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> removeChannelMember(int chatId, int userId) async {
    await _requestJson('DELETE', '/api/chats/channels/$chatId/members/$userId');
  }

  /// Закрепление чата: личная настройка, порядок меняется только у меня.
  Future<void> pinChat(int chatId) async {
    await _requestJson('POST', '/api/chats/$chatId/pin');
  }

  Future<void> unpinChat(int chatId) async {
    await _requestJson('DELETE', '/api/chats/$chatId/pin');
  }

  /// «Без звука»: push по чату выключается, бейдж непрочитанных остаётся.
  Future<void> muteChat(int chatId) async {
    await _requestJson('POST', '/api/chats/$chatId/mute');
  }

  Future<void> unmuteChat(int chatId) async {
    await _requestJson('DELETE', '/api/chats/$chatId/mute');
  }

  /// Безвозвратно удаляет личный диалог у обоих участников; группы скрывает локально.
  Future<void> deleteChat(int chatId) async {
    await _requestJson('DELETE', '/api/chats/$chatId');
  }

  /// Закреплённое сообщение чата или null, если ничего не закреплено.
  Future<Message?> getPinnedMessage(int chatId) async {
    final data = await _requestJson('GET', '/api/chats/$chatId/pinned');
    if (data is! Map) return null;
    final raw = data['message'];
    if (raw is! Map) return null;
    return Message.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<List<ChatMember>> getChatMembers(int chatId) async {
    final data = await _requestJson('GET', '/api/chats/$chatId/members');
    return _list(data).map(ChatMember.fromJson).toList();
  }

  Future<ChatMember> addChatMember(int chatId, int userId) async {
    final data = await _requestJson(
      'POST',
      '/api/chats/$chatId/members',
      body: {'user_id': userId},
    );
    return ChatMember.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> removeChatMember(int chatId, int userId) async {
    await _requestJson('DELETE', '/api/chats/$chatId/members/$userId');
  }

  Future<Chat> updateChat(int chatId, {String? name, UploadData? file}) async {
    final fields = <String, String>{};
    if (name != null) fields['name'] = name;
    final data = await _requestMultipart(
      'PATCH',
      '/api/chats/$chatId',
      fields: fields,
      file: file,
    );
    return Chat.fromJson(Map<String, dynamic>.from(data as Map));
  }

  // ==========================================
  // Сообщения
  // ==========================================

  Future<List<Message>> getMessages(
    int chatId, {
    int limit = 50,
    int? beforeId,
  }) async {
    var suffix = '?limit=$limit';
    if (beforeId != null) suffix += '&before_id=$beforeId';
    final data = await _requestJson('GET', '/api/messages/$chatId$suffix');
    return _list(data).map(Message.fromJson).toList();
  }

  Future<MessageComments> getMessageComments(int messageId) async {
    final data = await _requestJson(
      'GET',
      '/api/messages/$messageId/comments',
    );
    return MessageComments.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<MessageComment> sendMessageComment(int messageId, String text) async {
    final data = await _requestJson(
      'POST',
      '/api/messages/$messageId/comments',
      body: {'text': text},
    );
    return MessageComment.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Message> sendMessage(int chatId, String text, {int? replyToId}) async {
    final body = <String, dynamic>{'chat_id': chatId, 'text': text};
    if (replyToId != null) body['reply_to_id'] = replyToId;
    final data = await _requestJson('POST', '/api/messages', body: body);
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Закрепить сообщение: сервер сам снимет предыдущее закрепление.
  Future<Message> pinMessage(int messageId) async {
    final data = await _requestJson('POST', '/api/messages/$messageId/pin');
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Message> unpinMessage(int messageId) async {
    final data = await _requestJson('DELETE', '/api/messages/$messageId/pin');
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Message> uploadImage(
    int chatId,
    UploadData file, {
    String? caption,
    int? replyToId,
  }) {
    return uploadImages(
      chatId,
      <UploadData>[file],
      caption: caption,
      replyToId: replyToId,
    );
  }

  /// Загружает до 10 фото одним запросом: сервер создаёт одно сообщение.
  Future<Message> uploadImages(
    int chatId,
    List<UploadData> files, {
    String? caption,
    int? replyToId,
  }) async {
    if (files.isEmpty) {
      throw const ApiException('Выберите хотя бы одну фотографию');
    }
    if (files.length > 10) {
      throw const ApiException('Можно прикрепить не больше 10 фотографий');
    }
    final fields = <String, String>{'chat_id': '$chatId'};
    if (caption != null && caption.trim().isNotEmpty) {
      fields['caption'] = caption.trim();
    }
    if (replyToId != null) fields['reply_to_id'] = '$replyToId';
    final data = await _requestMultipart(
      'POST',
      '/api/messages/upload',
      fields: fields,
      // Одно фото отправляем старым полем `file`: так запрос понимает и
      // предыдущая версия сервера.
      file: files.length == 1 ? files.first : null,
      files: files.length == 1 ? const <UploadData>[] : files,
    );
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Sends up to ten images and videos as one ordered album message.
  Future<Message> uploadMediaAlbum(int chatId, List<UploadData> files, List<String> mediaTypes, List<UploadData> thumbnails, {String? caption, int? replyToId}) async {
    if (files.isEmpty || files.length > 10 || files.length != mediaTypes.length) throw const ApiException('Можно прикрепить от 1 до 10 фото и видео');
    final fields = <String, String>{'chat_id': '$chatId', 'media_types': jsonEncode(mediaTypes)};
    if (caption != null && caption.trim().isNotEmpty) fields['caption'] = caption.trim();
    if (replyToId != null) fields['reply_to_id'] = '$replyToId';
    final data = await _requestMultipart('POST', '/api/messages/media-album', fields: fields, files: files, thumbnails: thumbnails, timeout: const Duration(minutes: 15));
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Обычный музыкальный файл (до 500 МБ).
  Future<Message> uploadMusic(
    int chatId,
    UploadData file, {
    String? caption,
    int? replyToId,
  }) async {
    final fields = <String, String>{'chat_id': '$chatId'};
    if (caption != null && caption.trim().isNotEmpty) {
      fields['caption'] = caption.trim();
    }
    if (replyToId != null) fields['reply_to_id'] = '$replyToId';
    final data = await _requestMultipart(
      'POST',
      '/api/messages/music',
      fields: fields,
      file: file,
      timeout: const Duration(minutes: 15),
    );
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Обычное видео и его JPEG-превью (до 500 МБ).
  Future<Message> uploadVideo(
    int chatId,
    UploadData file,
    UploadData thumbnail, {
    String? caption,
    int? replyToId,
  }) async {
    final fields = <String, String>{'chat_id': '$chatId'};
    if (caption != null && caption.trim().isNotEmpty) {
      fields['caption'] = caption.trim();
    }
    if (replyToId != null) fields['reply_to_id'] = '$replyToId';
    final data = await _requestMultipart(
      'POST',
      '/api/messages/video',
      fields: fields,
      file: file,
      thumbnails: <UploadData>[thumbnail],
      timeout: const Duration(minutes: 15),
    );
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Голосовое сообщение: запись и её длительность в секундах.
  Future<Message> uploadVoice(
    int chatId,
    UploadData file,
    int durationSeconds, {
    int? replyToId,
  }) async {
    final fields = <String, String>{
      'chat_id': '$chatId',
      'duration': '$durationSeconds',
    };
    if (replyToId != null) fields['reply_to_id'] = '$replyToId';
    final data = await _requestMultipart(
      'POST',
      '/api/messages/voice',
      fields: fields,
      file: file,
      timeout: const Duration(seconds: 120),
    );
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Видеосообщение-кружок: файл записи и её длительность в секундах.
  Future<Message> uploadVideoNote(
    int chatId,
    UploadData file,
    int durationSeconds, {
    int? replyToId,
  }) async {
    final fields = <String, String>{
      'chat_id': '$chatId',
      'duration': '$durationSeconds',
    };
    if (replyToId != null) fields['reply_to_id'] = '$replyToId';
    final data = await _requestMultipart(
      'POST',
      '/api/messages/video-note',
      fields: fields,
      file: file,
      timeout: const Duration(seconds: 180),
    );
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<Message> editMessage(
    int messageId,
    String text, {
    UploadData? file,
  }) async {
    final data = await _requestMultipart(
      'PATCH',
      '/api/messages/$messageId',
      fields: {'text': text},
      file: file,
    );
    return Message.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<MessageRemoval> deleteMessage(int messageId) async {
    final data = await _requestJson('DELETE', '/api/messages/$messageId');
    return MessageRemoval.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<List<MessageRemoval>> deleteMessages(List<int> messageIds) async {
    final data = await _requestJson(
      'POST',
      '/api/messages/batch-delete',
      body: {'message_ids': messageIds},
    );
    return _list(data).map(MessageRemoval.fromJson).toList();
  }

  Future<List<Message>> forwardMessages(
    List<int> messageIds,
    List<int> chatIds, {
    bool keepReply = false,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/messages/forward',
      body: {
        'message_ids': messageIds,
        'chat_ids': chatIds,
        'keep_reply': keepReply,
      },
    );
    return _list(data).map(Message.fromJson).toList();
  }

  Future<int> viewMessage(int messageId) async {
    final data = await _requestJson('POST', '/api/messages/$messageId/view');
    final map = Map<String, dynamic>.from(data as Map);
    return (map['views_count'] as num?)?.toInt() ?? 0;
  }

  Future<void> markDelivered(int chatId, int messageId) async {
    await _requestJson(
      'POST',
      '/api/chats/$chatId/delivered',
      body: {'message_id': messageId},
    );
  }

  Future<void> markRead(int chatId, int messageId) async {
    await _requestJson(
      'POST',
      '/api/chats/$chatId/read',
      body: {'message_id': messageId},
    );
  }

  /// Список участников, прочитавших своё сообщение (только для отправителя).
  Future<MessageReaders> getMessageReaders(int messageId) async {
    final data = await _requestJson('GET', '/api/messages/$messageId/readers');
    return MessageReaders.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Ставит, заменяет или снимает реакцию текущего пользователя.
  Future<ReactionToggleResult> toggleReaction(
    int messageId,
    String emoji,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/messages/$messageId/reaction',
      body: {'emoji': emoji},
    );
    return ReactionToggleResult.fromJson(
      Map<String, dynamic>.from(data as Map),
    );
  }

  /// Кто поставил реакции: сводка и авторы (кроме каналов и «Избранного»).
  Future<MessageReactions> getMessageReactions(int messageId) async {
    final data = await _requestJson(
      'GET',
      '/api/messages/$messageId/reactions',
    );
    return MessageReactions.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<bool> ping() async {
    try {
      final data = await _requestJson('GET', '/api/health', auth: false);
      return data is Map && data['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  List<Map<String, dynamic>> _list(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return const [];
  }

  void dispose() => _client.close();
}

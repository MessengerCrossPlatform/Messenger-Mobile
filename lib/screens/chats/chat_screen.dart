import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/image_picker_helper.dart';
import '../../core/media_picker_helper.dart';
import '../../core/message_grouping.dart';
import '../../core/reactions.dart';
import '../../core/realtime.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/chat.dart';
import '../../models/chat_member.dart';
import '../../models/message.dart';
import '../../models/message_reaction.dart';
import '../../models/message_removal.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/chat_background.dart';
import '../../widgets/composer_attachments.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/message_bubble.dart';
import '../../widgets/message_readers_sheet.dart';
import '../../widgets/message_reactions_sheet.dart';
import '../../widgets/media_picker_sheet.dart';
import '../../widgets/reaction_choice.dart';
import '../../widgets/swipe_to_reply.dart';
import '../../widgets/voice_waveform.dart';
import '../viewer/image_viewer_screen.dart';
import '../viewer/photo_editor_screen.dart';
import 'channel_info_screen.dart';
import 'channel_comments_screen.dart';
import 'forward_screen.dart';
import 'group_info_screen.dart';
import 'video_note_recorder_screen.dart';
import '../profile/peer_profile_screen.dart';

class ChatScreen extends StatefulWidget {
  final int chatId;
  final Chat? initialChat;

  const ChatScreen({super.key, required this.chatId, this.initialChat});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _TypingUser {
  final int userId;
  final String nickname;
  Timer? timer;

  _TypingUser(this.userId, this.nickname);
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const int _pageSize = 50;

  Chat? _chat;
  final List<Message> _messages = <Message>[];
  final Map<int, ChatMember> _groupMembers = <int, ChatMember>{};
  int? _groupMembersChatId;
  Message? _pinnedMessage;
  final GlobalKey _pinnedAnchorKey = GlobalKey();

  bool _loading = true;
  bool _loadingOlder = false;
  bool _hasMore = true;
  String? _error;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  Message? _replyingTo;
  Message? _editing;
  // Фото, выбранные для следующего сообщения (до 10)
  final List<LocalAttachment> _attachments = <LocalAttachment>[];
  bool _sending = false;
  bool _uploading = false;
  bool _deleting = false;
  bool _sendEnabled = false;

  // Голосовые сообщения: запись идёт, пока кнопка микрофона нажата.
  final AudioRecorder _recorder = AudioRecorder();
  static const RecordConfig _voiceConfig = RecordConfig(
    encoder: AudioEncoder.aacLc,
    bitRate: 96000,
    sampleRate: 44100,
    numChannels: 1,
    echoCancel: true,
    noiseSuppress: true,
    autoGain: true,
  );
  bool _recording = false;
  bool _recordStarting = false;
  bool _recordHeld = false;
  bool _recordPaused = false;
  bool _voiceLocked = false;
  bool _stopLockedVoiceOnPointerUp = false;
  bool _sendingVoice = false;
  bool _sendingVideoNote = false;
  double? _voicePointerStartY;
  DateTime? _recordStartedAt;
  Duration _recordElapsed = Duration.zero;
  Duration _recordAccumulated = Duration.zero;
  final List<double> _recordWaveform = <double>[];
  StreamSubscription<Amplitude>? _voiceAmplitudeSub;
  Timer? _recordTimer;
  Timer? _voiceHoldTimer;

  bool _selectionMode = false;
  final Set<int> _selected = <int>{};

  final Map<int, _TypingUser> _typing = <int, _TypingUser>{};
  final Set<int> _reactionPending = <int>{};

  StreamSubscription<Map<String, dynamic>>? _eventsSub;
  int _lastDelivered = 0;
  int _lastRead = 0;
  bool _contactBannerDismissed = false;
  bool _subscribing = false;
  bool _muting = false;

  Session get _session => context.read<Session>();
  ApiClient get _api => context.read<ApiClient>();
  AppState get _app => context.read<AppState>();
  RealtimeClient get _rt => context.read<RealtimeClient>();

  bool get _isFavorites => widget.chatId == -1;
  bool get _isChannel => _chat?.isChannel ?? false;
  bool get _isGroup => _chat?.isGroup ?? false;
  bool get _isOwner =>
      _chat?.ownerId != null && _chat?.ownerId == _session.userId;
  bool get _canPost => !_isChannel || _isOwner;
  bool get _isNearBottom =>
      !_scroll.hasClients || _scroll.position.pixels < 120;

  bool get _isVisible =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  @override
  void initState() {
    super.initState();
    _chat = widget.initialChat ?? (_isFavorites ? Chat.favorites() : null);
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _eventsSub = context.read<RealtimeClient>().events.listen(_onRealtimeEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreDraft();
      _loadChatInfo();
      _loadMessages();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventsSub?.cancel();
    _scroll.dispose();
    _input.dispose();
    _inputFocus.dispose();
    _recordTimer?.cancel();
    _voiceHoldTimer?.cancel();
    _voiceAmplitudeSub?.cancel();
    _recorder.dispose();
    for (final entry in _typing.values) {
      entry.timer?.cancel();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _acknowledgeHistory();
    _loadChatInfo();
    _loadPinned();
    _app.loadPresence();
  }

  // ==========================================
  // Загрузка
  // ==========================================

  Future<void> _loadChatInfo() async {
    if (_isFavorites) {
      if (mounted) setState(() => _chat = Chat.favorites());
      return;
    }
    try {
      final chats = await _api.getChats();
      if (!mounted) return;
      Chat? found;
      for (final chat in chats) {
        if (chat.id == widget.chatId) {
          found = chat;
          break;
        }
      }
      if (found != null) {
        setState(() => _chat = found);
        if (found.isGroup) {
          unawaited(_loadGroupMembers(found.id));
        } else {
          _groupMembersChatId = null;
          _groupMembers.clear();
        }
        _app.updateChatLocal(found);
        return;
      }
      // Личный чат может быть скрыт самим пользователем и поэтому
      // отсутствовать в общем списке. Если экран открыт через профиль
      // собеседника, initialChat уже содержит данные для повторного входа.
      if (widget.initialChat != null &&
          !widget.initialChat!.isGroup &&
          !widget.initialChat!.isChannel) {
        return;
      }
      if (widget.chatId > 0) {
        try {
          final channel = await _api.getChannel(widget.chatId);
          if (!mounted) return;
          setState(() => _chat = channel);
          return;
        } on ApiException {
          // Ни чата, ни канала — доступа больше нет.
        }
      }
      _closeMissingChat();
    } on ApiException {
      // Сеть недоступна — остаёмся с тем, что уже знаем из списка чатов.
    }
  }

  Future<void> _loadGroupMembers(int chatId) async {
    if (_groupMembersChatId == chatId) return;
    _groupMembersChatId = chatId;
    try {
      final members = await _api.getChatMembers(chatId);
      if (!mounted || _chat?.id != chatId) return;
      setState(() {
        _groupMembers
          ..clear()
          ..addEntries(members.map((member) => MapEntry(member.id, member)));
      });
    } catch (_) {
      // Аватарки не должны влиять на загрузку и работу переписки.
      if (_groupMembersChatId == chatId) _groupMembersChatId = null;
    }
  }

  void _closeMissingChat() {
    if (!mounted) return;
    showAppSnack(context, 'Чат больше недоступен', error: true);
    Navigator.of(context).maybePop();
  }

  Future<void> _loadMessages({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final messages = await _api.getMessages(widget.chatId, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(messages);
        _loading = false;
        _error = null;
        _hasMore = messages.length >= _pageSize;
      });
      await _loadPinned();
      _acknowledgeHistory();
      _scrollToBottom(animate: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  /// Закреплённое сообщение грузим отдельно: оно может быть старше первой
  /// страницы истории. Заодно сверяем флаги в уже загруженной ленте.
  Future<void> _loadPinned() async {
    try {
      final pinned = await _api.getPinnedMessage(widget.chatId);
      if (!mounted) return;
      setState(() {
        _pinnedMessage = pinned;
        for (var index = 0; index < _messages.length; index++) {
          final shouldPin = pinned != null && _messages[index].id == pinned.id;
          if (_messages[index].isPinned != shouldPin) {
            _messages[index] = _messages[index].copyWith(isPinned: shouldPin);
          }
        }
      });
    } catch (_) {
      // Полоса не критична для переписки: без неё чат продолжает работать.
    }
  }

  void _acknowledgeHistory() {
    if (_isFavorites || _isChannel) return;
    var latest = 0;
    for (final message in _messages) {
      if (message.senderId != _session.userId &&
          !message.isDeleted &&
          message.id > latest) {
        latest = message.id;
      }
    }
    if (latest > 0) _markRead(latest);
  }

  Future<void> _markRead(int messageId) async {
    if (_isFavorites || _isChannel) return;
    try {
      await _api.markRead(widget.chatId, messageId);
      if (!mounted) return;
      _app.refreshChats();
    } catch (_) {
      // Отметки не критичны: повторятся при следующем открытии чата.
    }
  }

  Future<void> _markDelivered(int messageId) async {
    if (_isFavorites || _isChannel) return;
    try {
      await _api.markDelivered(widget.chatId, messageId);
      if (!mounted) return;
      _app.refreshChats();
    } catch (_) {
      // см. markRead
    }
  }

  Future<void> _markPostViewed(int messageId) async {
    try {
      final count = await _api.viewMessage(messageId);
      if (!mounted) return;
      final index = _messages.indexWhere((message) => message.id == messageId);
      if (index < 0) return;
      setState(() {
        _messages[index] = _messages[index].copyWith(viewsCount: count);
      });
    } catch (_) {
      // Счётчик обновится при следующей загрузке истории.
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasMore || _messages.isEmpty) return;
    setState(() => _loadingOlder = true);
    try {
      final older = await _api.getMessages(
        widget.chatId,
        limit: _pageSize,
        beforeId: _messages.first.id,
      );
      if (!mounted) return;
      setState(() {
        _messages.insertAll(0, older);
        _hasMore = older.length >= _pageSize;
        _loadingOlder = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _loadingOlder = false);
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadOlder();
    }
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (animate) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(0);
      }
    });
  }

  // ==========================================
  // Realtime
  // ==========================================

  void _onRealtimeEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    switch (type) {
      case 'message':
        _handleIncomingMessage(event);
        break;
      case 'status':
        _handleStatus(event);
        break;
      case 'typing':
        _handleTyping(event);
        break;
      case 'presence':
        _handlePresence(event);
        break;
      case 'message_edited':
        _handleEdited(event);
        break;
      case 'message_deleted':
        _handleDeleted(event);
        break;
      case 'message_reactions':
        _handleReactions(event);
        break;
      case 'message_pinned':
        _handlePinned(event, pinned: true);
        break;
      case 'message_unpinned':
        _handlePinned(event, pinned: false);
        break;
      case 'chat_updated':
        _loadChatInfo();
        break;
      case 'avatar_updated':
        if (_asInt(event['user_id']) == _chat?.peerId) {
          _loadChatInfo();
        }
        break;
    }
  }

  void _handleIncomingMessage(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    if (chatId != widget.chatId) return;
    final message = Message.fromJson(event);
    if (message.id == 0) return;
    if (_messages.any((item) => item.id == message.id)) return;

    final wasNearBottom = _isNearBottom;
    setState(() {
      _addMessage(message);
      _removeTyping(message.senderId);
    });

    final mine = message.senderId == _session.userId;
    if (!mine) {
      if (_isChannel) {
        _markPostViewed(message.id);
      } else if (_isVisible) {
        _markRead(message.id);
      } else {
        _markDelivered(message.id);
      }
    }
    if (wasNearBottom) _scrollToBottom();
  }

  void _handleStatus(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    if (chatId != widget.chatId) return;

    final delivered = _asInt(event['last_delivered_message_id']) ?? 0;
    final read = _asInt(event['last_read_message_id']) ?? 0;
    final receipts = _receiptsFrom(event['receipts']);
    // Старый сервер присылает только агрегированные отметки — их хватает,
    // чтобы обновить галочки, но не счётчик прочитавших.
    if (receipts == null && delivered <= _lastDelivered && read <= _lastRead) {
      return;
    }
    if (delivered > _lastDelivered) _lastDelivered = delivered;
    if (read > _lastRead) _lastRead = read;

    setState(() {
      for (var index = 0; index < _messages.length; index++) {
        final message = _messages[index];
        if (message.senderId != _session.userId || message.isDeleted) {
          continue;
        }
        _messages[index] = receipts != null
            ? message.withReceipts(receipts)
            : message.withStatusFrom(
                deliveredTo: _lastDelivered,
                readTo: _lastRead,
              );
      }
    });
  }

  /// Точные отметки участников из события `status`; null — сервер их не прислал.
  List<Map<String, dynamic>>? _receiptsFrom(dynamic raw) {
    if (raw is! List) return null;
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  void _handleReactions(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    if (chatId != widget.chatId) return;
    final messageId = _asInt(event['message_id']);
    if (messageId == null) return;

    final index = _messages.indexWhere((message) => message.id == messageId);
    if (index < 0) return;
    final reactions = MessageReaction.parse(event['reactions']);
    setState(() {
      _messages[index] = _messages[index].withReactionsFrom(reactions);
    });
  }

  void _handleTyping(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    final userId = _asInt(event['user_id']);
    if (chatId != widget.chatId || userId == null || userId <= 0) return;
    if (userId == _session.userId) return;

    var nickname = (event['nickname'] ?? event['sender_nickname'] ?? '')
        .toString()
        .trim();
    if (nickname.isEmpty) {
      nickname = _typing[userId]?.nickname ?? 'Кто-то';
    }

    _typing.remove(userId)?.timer?.cancel();
    final entry = _TypingUser(userId, nickname);
    entry.timer = Timer(const Duration(milliseconds: 3500), () {
      if (!mounted) return;
      setState(() => _typing.remove(userId));
    });
    setState(() => _typing[userId] = entry);
  }

  void _handlePresence(Map<String, dynamic> event) {
    if (event['online'] == true) return;
    final userId = _asInt(event['user_id']);
    if (userId == null) return;
    if (_typing.containsKey(userId)) {
      setState(() => _removeTyping(userId));
    }
  }

  void _removeTyping(int userId) {
    _typing.remove(userId)?.timer?.cancel();
  }

  void _handleEdited(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    if (chatId != widget.chatId) return;
    final updated = Message.fromJson(event);
    final index = _messages.indexWhere((message) => message.id == updated.id);
    if (index < 0) {
      if (_pinnedMessage?.id == updated.id) {
        setState(() => _pinnedMessage = updated);
      }
      return;
    }
    // В событии правки нет отметки «моя реакция» — сохраняем её.
    setState(() {
      _messages[index] = updated.withReactionsFrom(updated.reactions);
      if (_pinnedMessage?.id == updated.id) {
        _pinnedMessage = _messages[index];
      }
    });
  }

  void _handlePinned(Map<String, dynamic> event, {required bool pinned}) {
    final chatId = _asInt(event['chat_id']);
    if (chatId != widget.chatId) return;
    final updated = Message.fromJson(event);
    if (updated.id == 0) return;

    setState(() {
      for (var index = 0; index < _messages.length; index++) {
        final shouldPin = pinned && _messages[index].id == updated.id;
        if (_messages[index].isPinned != shouldPin) {
          _messages[index] = _messages[index].copyWith(isPinned: shouldPin);
        }
      }
      final index = _messages.indexWhere((message) => message.id == updated.id);
      if (index >= 0) _messages[index] = updated;
      if (pinned) {
        _pinnedMessage = updated;
      } else if (_pinnedMessage?.id == updated.id) {
        _pinnedMessage = null;
      }
    });
  }

  void _handleDeleted(Map<String, dynamic> event) {
    final chatId = _asInt(event['chat_id']);
    if (chatId != widget.chatId) return;
    final id = _asInt(event['id']);
    if (id == null) return;

    final index = _messages.indexWhere((message) => message.id == id);
    setState(() {
      for (var messageIndex = 0; messageIndex < _messages.length; messageIndex++) {
        if (_messages[messageIndex].replyToId == id) {
          _messages[messageIndex] = _messages[messageIndex].copyWith(clearReply: true);
        }
      }
      if (index >= 0) _messages.removeAt(index);
      if (_pinnedMessage?.id == id) _pinnedMessage = null;
    });
  }

  // ==========================================
  // Отправка
  // ==========================================

  /// Добавляет сообщение, только если его ещё нет.
  ///
  /// Сервер присылает копию своего сообщения по WebSocket, и она может
  /// прийти раньше HTTP-ответа. Без этой проверки сообщение показывалось
  /// дважды.
  bool _addMessage(Message message) {
    if (message.id == 0) return false;
    if (_messages.any((item) => item.id == message.id)) return false;
    _messages.add(message);
    return true;
  }

  bool get _hasDraft =>
      _input.text.trim().isNotEmpty ||
      _attachments.isNotEmpty ||
      (_editing?.hasImage ?? false);

  Future<void> _restoreDraft() async {
    final draft = await _app.loadDraft(widget.chatId);
    if (!mounted ||
        draft == null ||
        draft.isEmpty ||
        _editing != null ||
        _input.text.isNotEmpty) {
      return;
    }
    _input.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    setState(() => _sendEnabled = _hasDraft);
  }

  void _onInputChanged(String value) {
    if (_editing == null) {
      unawaited(_app.setDraft(widget.chatId, value));
    }
    final enabled = _hasDraft;
    if (enabled != _sendEnabled) {
      setState(() => _sendEnabled = enabled);
    }
    if (_editing == null && value.trim().isNotEmpty) {
      _rt.sendTyping(widget.chatId);
    }
  }

  Future<void> _openEmojiPicker() async {
    if (_sending || _uploading || _recording || _recordStarting) return;
    _inputFocus.unfocus();
    final emoji = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard(context),
      builder: (_) => const _EmojiPickerSheet(),
    );
    if (emoji == null || !mounted) return;

    final value = _input.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final text = value.text.replaceRange(start, end, emoji);
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + emoji.length),
      composing: TextRange.empty,
    );
    _onInputChanged(text);
    _inputFocus.requestFocus();
  }

  void _setAttachments(List<LocalAttachment> images) {
    setState(() {
      _attachments
        ..clear()
        ..addAll(images);
      _sendEnabled = _hasDraft;
    });
  }

  void _clearAttachments() {
    if (_attachments.isEmpty) return;
    setState(() {
      _attachments.clear();
      _sendEnabled = _hasDraft;
    });
  }

  Future<void> _sendText() async {
    if (_sending || !_canPost) return;
    final text = _input.text.trim();
    final editing = _editing;
    final attachments = List<LocalAttachment>.from(_attachments);
    if (text.isEmpty && attachments.isEmpty && !(editing?.hasImage ?? false)) {
      return;
    }

    setState(() => _sending = true);
    try {
      if (editing != null) {
        final updated = await _api.editMessage(editing.id, text);
        if (!mounted) return;
        _replaceMessage(updated);
        setState(() {
          _editing = null;
          _input.clear();
          _sendEnabled = false;
        });
        _restoreDraft();
      } else if (attachments.isNotEmpty) {
        final message = await _api.uploadMediaAlbum(
          widget.chatId,
          attachments.map((item) => item.upload).toList(),
          attachments.map((item) => item.type).toList(),
          attachments.where((item) => item.type == 'video').map((item) => item.thumbnail!).toList(),
          caption: text.isEmpty ? null : text,
          replyToId: _replyingTo?.id,
        );
        _rt.markSeen(message.id);
        if (!mounted) return;
        setState(() {
          _addMessage(message);
          _replyingTo = null;
          _attachments.clear();
          _input.clear();
          _sendEnabled = false;
        });
        unawaited(_app.clearDraft(widget.chatId));
        _scrollToBottom();
      } else {
        final message = await _api.sendMessage(
          widget.chatId,
          text,
          replyToId: _replyingTo?.id,
        );
        _rt.markSeen(message.id);
        if (!mounted) return;
        setState(() {
          _addMessage(message);
          _replyingTo = null;
          _input.clear();
          _sendEnabled = false;
        });
        unawaited(_app.clearDraft(widget.chatId));
        _scrollToBottom();
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ==========================================
  // Голосовые сообщения
  // ==========================================

  String _recordClock(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  void _onVoicePointerDown(PointerDownEvent event) {
    if (!_canPost || _editing != null || _attachments.isNotEmpty) return;
    if (_recording && _voiceLocked) {
      _stopLockedVoiceOnPointerUp = true;
      return;
    }
    if (_recording ||
        _recordStarting ||
        _sendingVoice ||
        _sendingVideoNote) {
      return;
    }
    _recordHeld = true;
    _voicePointerStartY = event.position.dy;
    _voiceLocked = false;
    _stopLockedVoiceOnPointerUp = false;
    // Короткое нажатие открывает запись видеокружка, удержание — голосовую запись.
    _voiceHoldTimer?.cancel();
    _voiceHoldTimer = Timer(const Duration(milliseconds: 260), () {
      if (!_recordHeld || !mounted) return;
      _startVoiceRecording();
    });
  }

  void _onVoicePointerMove(PointerMoveEvent event) {
    if (!_recording || _voiceLocked || _recordPaused) return;
    final startY = _voicePointerStartY;
    if (startY == null || startY - event.position.dy < 56) return;

    setState(() {
      _voiceLocked = true;
      _recordHeld = false;
    });
    _voicePointerStartY = null;
  }

  void _onVoicePointerUp(PointerUpEvent event) {
    if (_stopLockedVoiceOnPointerUp) {
      _stopLockedVoiceOnPointerUp = false;
      _stopVoiceRecording(send: true);
      return;
    }

    _recordHeld = false;
    _voicePointerStartY = null;
    final pendingTap = _voiceHoldTimer?.isActive ?? false;
    _voiceHoldTimer?.cancel();
    _voiceHoldTimer = null;

    if (_recording) {
      if (_voiceLocked) return;
      _stopVoiceRecording(send: true);
      return;
    }
    if (_recordStarting) {
      // Разрешение ещё запрашивается — запись отменится сама.
      return;
    }
    if (pendingTap) {
      _openVideoNoteRecorder();
    }
  }

  void _onVoicePointerCancel(PointerCancelEvent event) {
    _recordHeld = false;
    _voicePointerStartY = null;
    _voiceHoldTimer?.cancel();
    _voiceHoldTimer = null;
    if (_recording && !_voiceLocked) {
      _stopVoiceRecording(send: false);
    }
  }

  Future<void> _listenVoiceAmplitude() async {
    await _voiceAmplitudeSub?.cancel();
    if (!_recording || _recordPaused) return;
    _voiceAmplitudeSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 90))
        .listen((amplitude) {
          if (!mounted || !_recording || _recordPaused) return;
          final level = ((amplitude.current + 60) / 60)
              .clamp(0.07, 1.0)
              .toDouble();
          setState(() {
            if (_recordWaveform.length >= 72) {
              _recordWaveform.removeAt(0);
            }
            _recordWaveform.add(level);
          });
        });
  }

  Future<void> _startVoiceRecording() async {
    if (_recordStarting || _recording || _sendingVoice) return;
    setState(() => _recordStarting = true);
    String? path;
    try {
      final allowed = await _recorder.hasPermission();
      if (!mounted) return;
      if (!allowed) {
        showAppSnack(context, 'Разрешите доступ к микрофону', error: true);
        return;
      }

      final dir = await getTemporaryDirectory();
      path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(_voiceConfig, path: path);
      if (!mounted) {
        await _recorder.cancel();
        return;
      }

      // Кнопку отпустили, пока запрашивалось разрешение или готовилась запись.
      if (!_recordHeld) {
        await _recorder.cancel();
        if (mounted) {
          showAppSnack(context, 'Удерживайте кнопку, чтобы записать голосовое');
        }
        return;
      }

      setState(() {
        _recording = true;
        _recordPaused = false;
        _voiceLocked = false;
        _recordStartedAt = DateTime.now();
        _recordElapsed = Duration.zero;
        _recordAccumulated = Duration.zero;
        _recordWaveform.clear();
      });
      unawaited(_listenVoiceAmplitude());

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!_recording || _recordPaused || !mounted) return;
        final startedAt = _recordStartedAt;
        if (startedAt == null) return;
        final elapsed = _recordAccumulated + DateTime.now().difference(startedAt);
        setState(() => _recordElapsed = elapsed);
        if (elapsed >= const Duration(minutes: 5)) {
          _stopVoiceRecording(send: true);
          if (mounted) {
            showAppSnack(context, 'Максимальная длина голосового — 5 минут');
          }
        }
      });
    } catch (_) {
      if (path != null) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
      if (mounted) {
        showAppSnack(context, 'Не удалось начать запись', error: true);
      }
    } finally {
      if (mounted) setState(() => _recordStarting = false);
    }
  }

  Future<void> _toggleVoiceRecordingPause() async {
    if (!_recording) return;
    try {
      if (_recordPaused) {
        await _recorder.resume();
        if (!mounted) return;
        setState(() {
          _recordPaused = false;
          _recordStartedAt = DateTime.now();
        });
        unawaited(_listenVoiceAmplitude());
      } else {
        await _voiceAmplitudeSub?.cancel();
        _voiceAmplitudeSub = null;
        await _recorder.pause();
        if (!mounted) return;
        final startedAt = _recordStartedAt;
        setState(() {
          if (startedAt != null) {
            _recordAccumulated += DateTime.now().difference(startedAt);
          }
          _recordElapsed = _recordAccumulated;
          _recordStartedAt = null;
          _recordPaused = true;
          _voiceLocked = true;
          _recordHeld = false;
        });
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Не удалось изменить состояние записи', error: true);
      }
    }
  }

  Future<void> _cancelVoiceRecording() async {
    if (!_recording) return;
    _recordTimer?.cancel();
    _recordTimer = null;
    _voiceHoldTimer?.cancel();
    _voiceHoldTimer = null;
    await _voiceAmplitudeSub?.cancel();
    _voiceAmplitudeSub = null;
    try {
      await _recorder.cancel();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recordPaused = false;
      _recordHeld = false;
      _voiceLocked = false;
      _stopLockedVoiceOnPointerUp = false;
      _recordStartedAt = null;
      _recordElapsed = Duration.zero;
      _recordAccumulated = Duration.zero;
      _recordWaveform.clear();
    });
  }

  Future<void> _stopVoiceRecording({required bool send}) async {
    if (!_recording) return;
    _recordTimer?.cancel();
    _recordTimer = null;
    final startedAt = _recordStartedAt;
    final elapsed = startedAt == null
        ? _recordAccumulated
        : _recordAccumulated + DateTime.now().difference(startedAt);
    await _voiceAmplitudeSub?.cancel();
    _voiceAmplitudeSub = null;
    if (mounted) {
      setState(() {
        _recording = false;
        _recordPaused = false;
        _voiceLocked = false;
      });
    }
    _recordStartedAt = null;

    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {
      path = null;
    }
    if (path == null) {
      _recordElapsed = Duration.zero;
      _recordAccumulated = Duration.zero;
      return;
    }

    if (!send || elapsed.inSeconds < 1) {
      try {
        await File(path).delete();
      } catch (_) {}
      _recordElapsed = Duration.zero;
      _recordAccumulated = Duration.zero;
      if (send && mounted) {
        showAppSnack(context, 'Удерживайте кнопку, чтобы записать голосовое');
      }
      return;
    }

    if (mounted) setState(() => _sendingVoice = true);
    try {
      final bytes = await File(path).readAsBytes();
      final upload = UploadData(
        bytes: bytes,
        filename: path.split('/').last,
        mimeType: guessAudioMimeType(path),
      );
      final message = await _api.uploadVoice(
        widget.chatId,
        upload,
        (elapsed.inMilliseconds / 1000).round().clamp(1, 300),
        replyToId: _replyingTo?.id,
      );
      _rt.markSeen(message.id);
      if (!mounted) return;
      setState(() {
        _addMessage(message);
        _replyingTo = null;
      });
      _scrollToBottom();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
      _recordElapsed = Duration.zero;
      _recordAccumulated = Duration.zero;
      if (mounted) setState(() => _sendingVoice = false);
    }
  }

  Future<void> _openVideoNoteRecorder() async {
    if (!_canPost ||
        _editing != null ||
        _attachments.isNotEmpty ||
        _sendingVideoNote) {
      return;
    }
    _inputFocus.unfocus();
    final result = await Navigator.of(context).push<VideoNoteResult>(
      VideoNoteRecorderScreen.overlayRoute(),
    );
    if (result == null || !mounted) return;
    await _sendVideoNote(result);
  }

  Future<void> _sendVideoNote(VideoNoteResult result) async {
    if (_sendingVideoNote || _sending) return;
    setState(() => _sendingVideoNote = true);
    final path = result.file.path;
    try {
      final bytes = await File(path).readAsBytes();
      final upload = UploadData(
        bytes: bytes,
        filename: path.split('/').last,
        mimeType: guessVideoNoteMimeType(path),
      );
      final message = await _api.uploadVideoNote(
        widget.chatId,
        upload,
        result.durationSeconds.clamp(1, VideoNoteRecorderScreen.maxSeconds),
        replyToId: _replyingTo?.id,
      );
      _rt.markSeen(message.id);
      if (!mounted) return;
      setState(() {
        _addMessage(message);
        _replyingTo = null;
      });
      _scrollToBottom();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
      if (mounted) setState(() => _sendingVideoNote = false);
    }
  }

  Future<void> _openAttachmentPicker() async {
    if (_sending || _uploading || !_canPost || _recording || _recordStarting || _editing != null) return;
    final result = await showModalBottomSheet<MediaPickerResult>(
      context: context, useSafeArea: true, isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard(context),
      builder: (_) => const MediaPickerSheet(),
    );
    if (!mounted || result == null) return;
    switch (result.kind) {
      case MediaPickerResultKind.cameraImage: await _captureImage(); break;
      case MediaPickerResultKind.cameraVideo: await _captureVideo(); break;
      case MediaPickerResultKind.gallery: await _addGalleryAssets(result.assets); break;
      case MediaPickerResultKind.music: await _pickAndSendMusic(); break;
    }
  }

  Future<void> _captureImage() async {
    if (_attachments.length >= maxComposerImages) { showAppSnack(context, 'Можно прикрепить не больше 10 файлов', error: true); return; }
    try {
      setState(() => _uploading = true);
      final image = await pickCameraImageForUpload();
      if (image == null || !mounted) return;
      _setAttachments([..._attachments, LocalAttachment.fromImage(image)]);
    } on ImagePickException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    } finally { if (mounted) setState(() => _uploading = false); }
  }

  Future<void> _captureVideo() async {
    if (_attachments.length >= maxComposerImages) { showAppSnack(context, 'Можно прикрепить не больше 10 файлов', error: true); return; }
    try {
      setState(() => _uploading = true);
      final video = await pickCameraVideoForUpload();
      if (video == null || !mounted) return;
      _setAttachments([..._attachments, LocalAttachment.fromVideo(video)]);
    } on MediaPickException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    } finally { if (mounted) setState(() => _uploading = false); }
  }

  Future<void> _addGalleryAssets(List<AssetEntity> assets) async {
    if (assets.isEmpty) return;
    final room = maxComposerImages - _attachments.length;
    if (room <= 0) { showAppSnack(context, 'Можно прикрепить не больше 10 файлов', error: true); return; }
    try {
      setState(() => _uploading = true);
      final added = <LocalAttachment>[];
      for (final asset in assets.take(room)) {
        final file = await asset.file;
        if (file == null) continue;
        if (asset.type == AssetType.image) {
          added.add(LocalAttachment.fromImage(await prepareGalleryImage(file)));
        } else if (asset.type == AssetType.video) {
          added.add(LocalAttachment.fromVideo(await prepareVideoFile(file, asset.title)));
        }
      }
      if (!mounted || added.isEmpty) return;
      _setAttachments([..._attachments, ...added]);
      if (assets.length > room && mounted) showAppSnack(context, 'Добавлено $room файлов: общий лимит — 10');
    } on MediaPickException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Не удалось обработать выбранные файлы', error: true);
    } finally {
      try { await PhotoManager.clearFileCache(); } catch (_) {}
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickAndSendMusic() async {
    if (_sending || _uploading || !_canPost || _editing != null) return;
    try {
      setState(() => _uploading = true);
      final picked = await pickMusicForUpload();
      if (picked == null || !mounted) return;
      final message = await _api.uploadMusic(
        widget.chatId,
        picked,
        caption: _input.text.trim().isEmpty ? null : _input.text.trim(),
        replyToId: _replyingTo?.id,
      );
      _rt.markSeen(message.id);
      if (!mounted) return;
      setState(() {
        _addMessage(message);
        _replyingTo = null;
        _input.clear();
        _sendEnabled = false;
      });
      unawaited(_app.clearDraft(widget.chatId));
      _scrollToBottom();
    } on MediaPickException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    } on ApiException catch (error) {
      if (mounted) showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _replaceEditingImage(Message editing) async {
    try {
      final file = await pickImageForUpload();
      if (file == null || !mounted) return;

      setState(() => _uploading = true);
      final updated = await _api.editMessage(
        editing.id,
        _input.text.trim(),
        file: file,
      );
      if (!mounted) return;
      _replaceMessage(updated);
      setState(() {
        _editing = null;
        _input.clear();
        _sendEnabled = false;
      });
    } on ImagePickException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _removeAttachment(int index) {
    if (index < 0 || index >= _attachments.length) return;
    final next = [..._attachments]..removeAt(index);
    _setAttachments(next);
  }

  Future<void> _editAttachment(int index) async {
    if (index < 0 || index >= _attachments.length) return;
    if (_sending || _uploading) return;

    final current = _attachments[index];
    if (current.image == null) return;
    final edited = await Navigator.of(context).push<UploadData>(
      MaterialPageRoute(builder: (_) => PhotoEditorScreen(image: current.image!)),
    );
    if (edited == null || !mounted) return;

    final next = [..._attachments];
    next[index] = current.withImageUpload(edited);
    _setAttachments(next);
  }

  void _replaceMessage(Message updated) {
    final index = _messages.indexWhere((message) => message.id == updated.id);
    if (index < 0) return;
    setState(() => _messages[index] = updated);
  }

  // ==========================================
  // Действия с сообщениями
  // ==========================================

  Future<void> _showMessageActions(Message message) async {
    final mine = message.senderId == _session.userId;
    final canEdit =
        mine &&
        !message.isDeleted &&
        !message.hasAudio &&
        !message.hasVideoNote &&
        !message.hasVideo &&
        !message.hasMusic &&
        message.forwardedFromNickname == null;
    final canDelete = mine && !message.isDeleted;
    final canCopy =
        !message.isDeleted && (message.text?.trim().isNotEmpty ?? false);
    final canReply = !_isChannel && !message.isDeleted;
    final canReact = _canReactMessage(message);
    final reactionsTotal = message.reactions.fold<int>(
      0,
      (sum, item) => sum + item.count,
    );
    final canInspectReactions =
        !_isFavorites &&
        !_isChannel &&
        !message.isDeleted &&
        reactionsTotal > 0;
    final canInspectReaders =
        mine && !_isFavorites && !_isChannel && !message.isDeleted;
    final canPin = _canPinMessage(message);

    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canReact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final emoji in reactionEmojis)
                          Expanded(
                            child: Center(
                              child: ReactionChoice(
                                emoji: emoji,
                                active: message.reactions.any(
                                  (item) => item.reacted && item.emoji == emoji,
                                ),
                                onTap: () => Navigator.pop(
                                  sheetContext,
                                  'reaction:$emoji',
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (canReply)
                  _sheetItem(
                    sheetContext,
                    Icons.reply_rounded,
                    'Ответить',
                    'reply',
                  ),
                if (canCopy)
                  _sheetItem(
                    sheetContext,
                    Icons.copy_rounded,
                    'Копировать текст',
                    'copy',
                  ),
                if (!message.isDeleted)
                  _sheetItem(
                    sheetContext,
                    Icons.forward_rounded,
                    'Переслать',
                    'forward',
                  ),
                if (canInspectReactions)
                  _sheetItem(
                    sheetContext,
                    Icons.emoji_emotions_outlined,
                    'Реакции ($reactionsTotal)',
                    'reactions',
                  ),
                if (canInspectReaders)
                  _sheetItem(
                    sheetContext,
                    Icons.done_all_rounded,
                    'Прочитали (${message.readByCount})',
                    'readers',
                  ),
                if (canPin)
                  _sheetItem(
                    sheetContext,
                    Icons.push_pin_outlined,
                    message.isPinned ? 'Открепить' : 'Закрепить',
                    'pin',
                  ),
                if (canEdit)
                  _sheetItem(
                    sheetContext,
                    Icons.edit_outlined,
                    'Изменить',
                    'edit',
                  ),
                if (canDelete)
                  _sheetItem(
                    sheetContext,
                    Icons.delete_outline_rounded,
                    'Удалить',
                    'delete',
                    destructive: true,
                  ),
                if (!message.isDeleted)
                  _sheetItem(
                    sheetContext,
                    Icons.checklist_rounded,
                    'Выбрать',
                    'select',
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    if (action.startsWith('reaction:')) {
      await _toggleReaction(message, action.substring('reaction:'.length));
      return;
    }
    switch (action) {
      case 'reply':
        _startReply(message);
        break;
      case 'copy':
        await _copyMessage(message);
        break;
      case 'forward':
        await _forwardMessages(<int>[message.id]);
        break;
      case 'reactions':
        await _showReactionDetails(message);
        break;
      case 'readers':
        await _showReaders(message);
        break;
      case 'pin':
        await _togglePinned(message);
        break;
      case 'edit':
        _startEdit(message);
        break;
      case 'delete':
        await _deleteMessages(<int>[message.id]);
        break;
      case 'select':
        setState(() {
          _selectionMode = true;
          _selected
            ..clear()
            ..add(message.id);
        });
        break;
    }
  }

  bool _canReactMessage(Message message) {
    if (_isFavorites || message.isDeleted) return false;
    if (!_isChannel) return true;
    return _isOwner || (_chat?.isSubscribed ?? false);
  }

  /// В канале закрепляет только владелец, в «Избранном» — автор заметки.
  bool _canPinMessage(Message message) {
    if (message.isDeleted) return false;
    if (_isChannel) return _isOwner;
    if (_isFavorites) return message.senderId == _session.userId;
    return true;
  }

  Future<void> _togglePinned(Message message) async {
    if (!_canPinMessage(message)) return;
    try {
      final updated = message.isPinned
          ? await _api.unpinMessage(message.id)
          : await _api.pinMessage(message.id);
      if (!mounted) return;
      setState(() {
        for (var index = 0; index < _messages.length; index++) {
          final shouldPin =
              updated.isPinned && _messages[index].id == updated.id;
          if (_messages[index].isPinned != shouldPin) {
            _messages[index] = _messages[index].copyWith(isPinned: shouldPin);
          }
        }
        final index = _messages.indexWhere((item) => item.id == updated.id);
        if (index >= 0) _messages[index] = updated;
        if (updated.isPinned) {
          _pinnedMessage = updated;
        } else if (_pinnedMessage?.id == updated.id) {
          _pinnedMessage = null;
        }
      });
      showAppSnack(
        context,
        updated.isPinned ? 'Сообщение закреплено' : 'Сообщение откреплено',
      );
      _app.refreshChats();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _unpinPinnedMessage() async {
    final pinned = _pinnedMessage;
    if (pinned == null) return;
    await _togglePinned(pinned);
  }

  void _jumpToPinnedMessage() {
    final context = _pinnedAnchorKey.currentContext;
    if (context == null) {
      showAppSnack(this.context, 'Сообщение не загружено');
      return;
    }
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      alignment: 0.4,
    );
  }

  Future<void> _toggleReaction(Message message, String emoji) async {
    if (!_canReactMessage(message) || _reactionPending.contains(message.id)) {
      return;
    }
    final normalized = normalizeReactionEmoji(emoji);
    if (!reactionEmojis.contains(normalized)) return;

    setState(() => _reactionPending.add(message.id));
    try {
      final result = await _api.toggleReaction(message.id, normalized);
      if (!mounted) return;
      setState(() {
        final index = _messages.indexWhere(
          (item) => item.id == result.messageId,
        );
        if (index < 0) return;
        _messages[index] = _messages[index].copyWith(
          reactions: result.reactions,
        );
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) {
        setState(() => _reactionPending.remove(message.id));
      }
    }
  }

  Future<void> _showReaders(Message message) async {
    if (message.isDeleted || _isFavorites || _isChannel) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => MessageReadersSheet(
        api: _api,
        messageId: message.id,
        onLoaded: (count) {
          if (!mounted) return;
          final index = _messages.indexWhere((item) => item.id == message.id);
          if (index < 0) return;
          if (_messages[index].readByCount == count) return;
          setState(() {
            _messages[index] = _messages[index].copyWith(readByCount: count);
          });
        },
      ),
    );
  }

  Future<void> _showReactionDetails(
    Message message, {
    String? initialEmoji,
  }) async {
    if (message.isDeleted || _isFavorites || _isChannel) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => MessageReactionsSheet(
        api: _api,
        messageId: message.id,
        initialFilter: initialEmoji,
      ),
    );
  }

  Widget _sheetItem(
    BuildContext sheetContext,
    IconData icon,
    String label,
    String value, {
    bool destructive = false,
  }) {
    final color = destructive ? Theme.of(context).colorScheme.error : null;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      onTap: () => Navigator.pop(sheetContext, value),
    );
  }

  Future<void> _copyMessage(Message message) async {
    final text = message.text;
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showAppSnack(context, 'Текст скопирован');
  }

  void _startReply(Message message) {
    if (_isChannel) return;
    setState(() {
      _replyingTo = message;
      _editing = null;
    });
    _inputFocus.requestFocus();
  }

  void _startEdit(Message message) {
    final text = message.text ?? '';
    setState(() {
      _editing = message;
      _replyingTo = null;
      // Неотправленные фото к правке не относятся: не смешиваем их с
      // заменой картинки сообщения.
      _attachments.clear();
      _input.text = text;
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
      _sendEnabled = text.trim().isNotEmpty || message.hasImage;
    });
    _inputFocus.requestFocus();
  }

  void _cancelEditing() {
    setState(() {
      _editing = null;
      _input.clear();
      _sendEnabled = false;
    });
    _restoreDraft();
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selected.clear();
    });
  }

  void _toggleSelected(Message message) {
    setState(() {
      if (_selected.contains(message.id)) {
        _selected.remove(message.id);
      } else {
        _selected.add(message.id);
      }
      if (_selected.isEmpty) _selectionMode = false;
    });
  }

  List<Message> get _selectedMessages =>
      _messages.where((message) => _selected.contains(message.id)).toList();

  Future<void> _copySelected() async {
    final text = _selectedMessages
        .where((message) => !message.isDeleted)
        .map((message) => message.text ?? '')
        .where((value) => value.trim().isNotEmpty)
        .join('\n');
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _exitSelection();
    showAppSnack(context, 'Текст скопирован');
  }

  Future<void> _forwardMessages(List<int> ids) async {
    if (ids.isEmpty) return;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ForwardScreen(messageIds: ids)),
    );
    if (!mounted) return;
    if (result == true) {
      if (_selectionMode) _exitSelection();
      showAppSnack(context, 'Сообщения пересланы');
    }
  }

  Future<void> _deleteMessages(List<int> ids) async {
    if (ids.isEmpty || _deleting) return;
    final ok = await confirmAction(
      context,
      title: ids.length == 1 ? 'Удалить сообщение?' : 'Удалить сообщения?',
      message: ids.length == 1
          ? 'Сообщение и все его вложения будут безвозвратно удалены.'
          : 'Выбранные сообщения и все их вложения будут безвозвратно удалены.',
      confirmLabel: 'Удалить',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() => _deleting = true);
    try {
      final results = await _api.deleteMessages(ids);
      if (!mounted) return;
      setState(() {
        _applyRemovals(results);
        _selectionMode = false;
        _selected.clear();
      });
      _app.refreshChats();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _applyRemovals(List<MessageRemoval> removals) {
    for (final removal in removals) {
      for (var index = 0; index < _messages.length; index++) {
        if (_messages[index].replyToId == removal.id) {
          _messages[index] = _messages[index].copyWith(clearReply: true);
        }
      }
      _messages.removeWhere((message) => message.id == removal.id);
    }
  }

  Future<void> _addPeerContact() async {
    final rawUsername = _chat?.peerUsername?.trim();
    if (rawUsername == null || rawUsername.isEmpty) return;
    final username = rawUsername.startsWith('@')
        ? rawUsername.substring(1)
        : rawUsername;
    if (username.isEmpty) return;
    try {
      await _api.addContact(username);
      if (!mounted) return;
      setState(() {
        _chat = _chat?.copyWith(isContact: true);
        _contactBannerDismissed = true;
      });
      _app.refreshChats();
      showAppSnack(context, 'Контакт добавлен');
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    }
  }

  Future<void> _toggleMute() async {
    final chat = _chat;
    if (chat == null || _muting) return;
    setState(() => _muting = true);
    try {
      if (chat.isMuted) {
        await _api.unmuteChat(chat.id);
      } else {
        await _api.muteChat(chat.id);
      }
      final updated = chat.copyWith(isMuted: !chat.isMuted);
      if (!mounted) return;
      setState(() => _chat = updated);
      _app.updateChatLocal(updated);
      showAppSnack(
        context,
        updated.isMuted ? 'Уведомления выключены' : 'Уведомления включены',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _muting = false);
    }
  }

  Future<void> _toggleSubscribe() async {
    final chat = _chat;
    if (chat == null || !chat.isChannel || _subscribing) return;
    setState(() => _subscribing = true);
    try {
      final updated = chat.isSubscribed
          ? await _api.unsubscribeChannel(chat.id)
          : await _api.subscribeChannel(chat.id);
      if (!mounted) return;
      setState(() => _chat = updated);
      if (updated.isSubscribed) {
        _app.updateChatLocal(updated);
      } else {
        _app.removeChatLocal(updated.id);
      }
      _app.refreshChats();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _subscribing = false);
    }
  }

  // ==========================================
  // Переходы
  // ==========================================

  String _infoLabel(Chat chat) {
    if (chat.isGroup) return 'Информация о группе';
    if (chat.isChannel) return 'Информация о канале';
    return 'Профиль собеседника';
  }

  /// Переход в профиль автора по клику на ник в групповом чате.
  /// Ник в сообщении — единственное, что известно до запроса,
  /// остальное PeerProfileScreen загрузит по id.
  void _openSenderProfile(Message message) {
    if (message.senderId <= 0 || message.senderId == _session.userId) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PeerProfileScreen(
          userId: message.senderId,
          fallbackName: message.senderNickname ?? 'Пользователь',
        ),
      ),
    );
  }

  Future<void> _openInfo() async {
    final chat = _chat;
    if (chat == null || _isFavorites) return;

    Widget? screen;
    if (chat.isGroup) {
      screen = GroupInfoScreen(chat: chat);
    } else if (chat.isChannel) {
      screen = ChannelInfoScreen(chat: chat);
    } else if (chat.peerId != null) {
      screen = PeerProfileScreen(
        userId: chat.peerId!,
        fallbackName: chat.title,
        fallbackUsername: chat.peerUsername,
        fallbackAvatar: chat.avatarUrl,
        isContact: chat.isContact,
      );
    }
    if (screen == null) return;

    final result = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => screen!));
    if (!mounted) return;
    if (result == true) {
      Navigator.of(context).maybePop();
      return;
    }
    _loadChatInfo();
  }

  /// Полные ссылки на все фото сообщения в том же порядке, что и в пузыре.
  List<String> _mediaUrls(Message message) {
    final albumImages = message.mediaItems
        .where((item) => item.type == 'image')
        .map((item) => _api.mediaUrl(item.url))
        .whereType<String>()
        .toList(growable: false);
    if (albumImages.isNotEmpty) return albumImages;
    return message.mediaUrls
        .map(_api.mediaUrl)
        .whereType<String>()
        .toList(growable: false);
  }

  List<MessageMediaItem> _resolvedMediaItems(Message message) {
    return message.mediaItems.map((item) => MessageMediaItem(
      type: item.type,
      url: _api.mediaUrl(item.url) ?? item.url,
      thumbnailUrl: item.thumbnailUrl == null
          ? null
          : _api.mediaUrl(item.thumbnailUrl),
      name: item.name,
      size: item.size,
    )).toList(growable: false);
  }

  void _openImage(Message message, int index) {
    final urls = _mediaUrls(message);
    if (urls.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageViewerScreen(
          urls: urls,
          initialIndex: index,
          heroTagBuilder: (value) => 'message-image-${message.id}-$value',
        ),
      ),
    );
  }

  Future<void> _onMenuSelected(String value, AppState appState) async {
    switch (value) {
      case 'info':
        await _openInfo();
        break;
      case 'mute':
        await _toggleMute();
        break;
      case 'contact':
        await _addPeerContact();
        break;
      case 'subscribe':
        await _toggleSubscribe();
        break;
      case 'refresh':
        _app.loadPresence();
        await _loadChatInfo();
        await _loadMessages(showLoading: false);
        break;
    }
  }

  // ==========================================
  // Интерфейс
  // ==========================================

  String? _typingText() {
    if (_typing.isEmpty) return null;
    if (_chat?.isPrivate == true) return 'печатает...';

    final names = _typing.values.map((entry) => entry.nickname).toList();
    if (names.length == 1) return '${names[0]} печатает...';
    if (names.length == 2) {
      return '${names[0]} и ${names[1]} печатают...';
    }
    if (names.length == 3) {
      return '${names[0]}, ${names[1]} и ${names[2]} печатают...';
    }
    return '${names[0]}, ${names[1]} и ещё ${names.length - 2} печатают...';
  }

  Widget? _buildSubtitle(AppState appState) {
    if (_isFavorites) return null;
    final subtle = AppTheme.subtleText(context);
    final primary = Theme.of(context).colorScheme.primary;

    final typing = _typingText();
    if (typing != null) {
      return Text(
        typing,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: primary,
        ),
      );
    }

    final chat = _chat;
    if (chat == null) return null;

    if (chat.isChannel) {
      return Text(
        chat.membersCount != null
            ? subscribersLabel(chat.membersCount!)
            : 'Канал',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: subtle),
      );
    }
    if (chat.isGroup) {
      return Text(
        chat.membersCount != null ? membersLabel(chat.membersCount!) : 'Группа',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: subtle),
      );
    }
    if (chat.isPrivate && chat.peerId != null) {
      final online = appState.isOnline(chat.peerId);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (online) ...[
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFF35D07F),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              appState.presenceText(chat.peerId),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: online ? const Color(0xFF35D07F) : subtle,
              ),
            ),
          ),
        ],
      );
    }
    return null;
  }

  PreferredSizeWidget _buildChatAppBar(AppState appState) {
    final chat = _chat;
    final title = _isFavorites ? 'Избранное' : (chat?.title ?? 'Чат');
    final subtitle = _buildSubtitle(appState);
    final subtle = AppTheme.subtleText(context);

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      titleSpacing: 0,
      title: InkWell(
        onTap: _isFavorites ? null : _openInfo,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              if (!_isFavorites)
                AppAvatar(
                  name: title,
                  imageUrl: _api.mediaUrl(chat?.avatarUrl),
                  size: 38,
                  online: appState.isOnline(chat?.peerId),
                  showOnline: chat?.isPrivate == true && chat?.peerId != null,
                  borderColor: Theme.of(context).scaffoldBackgroundColor,
                  onlineDotSize: 11,
                ),
              if (!_isFavorites) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: subtitle,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Ещё',
          icon: Icon(Icons.more_vert_rounded, color: subtle),
          onSelected: (value) => _onMenuSelected(value, appState),
          itemBuilder: (context) {
            final items = <PopupMenuEntry<String>>[];
            if (!_isFavorites && chat != null) {
              items.add(
                PopupMenuItem(
                  value: 'info',
                  child: _menuRow(Icons.info_outline_rounded, _infoLabel(chat)),
                ),
              );
            }
            if (!_isFavorites &&
                chat != null &&
                (!chat.isChannel || chat.isSubscribed)) {
              items.add(
                PopupMenuItem(
                  value: 'mute',
                  child: _menuRow(
                    chat.isMuted
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    chat.isMuted
                        ? 'Включить уведомления'
                        : 'Выключить уведомления',
                  ),
                ),
              );
            }
            if (chat != null &&
                chat.isPrivate &&
                chat.peerUsername != null &&
                !chat.isContact) {
              items.add(
                PopupMenuItem(
                  value: 'contact',
                  child: _menuRow(
                    Icons.person_add_alt_1_rounded,
                    'Добавить в контакты',
                  ),
                ),
              );
            }
            if (chat != null &&
                chat.isChannel &&
                chat.ownerId != _session.userId) {
              items.add(
                PopupMenuItem(
                  value: 'subscribe',
                  child: _menuRow(
                    chat.isSubscribed
                        ? Icons.remove_circle_outline_rounded
                        : Icons.add_circle_outline_rounded,
                    chat.isSubscribed ? 'Отписаться' : 'Подписаться',
                  ),
                ),
              );
            }
            items.add(
              PopupMenuItem(
                value: 'refresh',
                child: _menuRow(Icons.refresh_rounded, 'Обновить'),
              ),
            );
            return items;
          },
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _menuRow(IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 13.5)),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar() {
    final selected = _selectedMessages;
    final allMine =
        selected.isNotEmpty &&
        selected.every((message) => message.senderId == _session.userId);
    final hasText = selected.any(
      (message) => message.text?.trim().isNotEmpty ?? false,
    );

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close_rounded),
        onPressed: _exitSelection,
      ),
      title: Text('Выбрано: ${_selected.length}'),
      actions: [
        if (hasText)
          IconButton(
            tooltip: 'Копировать',
            onPressed: _copySelected,
            icon: const Icon(Icons.copy_rounded),
          ),
        IconButton(
          tooltip: 'Переслать',
          onPressed: selected.isEmpty
              ? null
              : () => _forwardMessages(_selected.toList()),
          icon: const Icon(Icons.forward_rounded),
        ),
        if (allMine)
          IconButton(
            tooltip: 'Удалить',
            onPressed: _deleting
                ? null
                : () => _deleteMessages(_selected.toList()),
            icon: _deleting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.delete_outline_rounded),
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget? _buildContactBanner() {
    final chat = _chat;
    if (chat == null ||
        !chat.isPrivate ||
        chat.peerUsername == null ||
        chat.isContact ||
        _contactBannerDismissed) {
      return null;
    }
    final scheme = Theme.of(context).colorScheme;
    final username = chat.peerUsername!.startsWith('@')
        ? chat.peerUsername!.substring(1)
        : chat.peerUsername!;

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.person_add_alt_1_rounded, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '@$username ещё не в контактах',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: _addPeerContact,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: const Text('Добавить'),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _contactBannerDismissed = true),
            icon: const Icon(Icons.close_rounded, size: 17),
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesArea(String? wallpaper) {
    final list = _buildMessageList();
    final style = AppTheme.styleOf(context);
    final session = context.watch<Session>();
    final designBackground = session.currentDesignOptions['chatBackground'];
    final lightWallpaper = session.design.forcedBrightness == null
        ? session.isLightTheme
        : designBackground != 'dark';
    final backgroundAsset = lightWallpaper ? 'bg-white.png' : 'bg.png';
    final dim = lightWallpaper ? 0.0 : session.wallpaperDim;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (wallpaper != null)
          Image.network(
            wallpaper,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Image.asset(
              backgroundAsset,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(color: style.chatBackground),
            ),
          )
        else
          Image.asset(
            backgroundAsset,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => ColoredBox(color: style.chatBackground),
          ),
        if (dim > 0)
          ColoredBox(color: Colors.black.withValues(alpha: dim)),
        Positioned.fill(child: list),
      ],
    );
  }

  Widget _buildPinnedBar() {
    final pinned = _pinnedMessage;
    if (pinned == null || pinned.isDeleted) return const SizedBox.shrink();

    final subtle = AppTheme.subtleText(context);
    final scheme = Theme.of(context).colorScheme;
    final author = pinned.senderNickname?.trim();
    final text = pinned.text?.trim();
    final preview = text != null && text.isNotEmpty
        ? text
        : (pinned.hasImage
              ? '📷 Изображение'
              : pinned.hasVideoNote
              ? '📹 Видеосообщение'
              : pinned.hasAudio
              ? '🎤 Голосовое сообщение'
              : 'Сообщение');
    final canUnpin = _canPinMessage(pinned);

    return Material(
      color: AppTheme.surfaceCard(context),
      child: InkWell(
        onTap: _jumpToPinnedMessage,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppTheme.styleOf(context).divider),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.push_pin_rounded, size: 17, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'ЗАКРЕПЛЁННОЕ СООБЩЕНИЕ',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      author != null && author.isNotEmpty
                          ? '$author: $preview'
                          : preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: subtle),
                    ),
                  ],
                ),
              ),
              if (canUnpin)
                IconButton(
                  tooltip: 'Открепить',
                  visualDensity: VisualDensity.compact,
                  onPressed: _unpinPinnedMessage,
                  icon: Icon(Icons.close_rounded, size: 18, color: subtle),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openComments(Message message) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChannelCommentsScreen(
          post: message,
          channelTitle: _chat?.title ?? 'Канал',
          onCommentCountChanged: (count) {
            if (!mounted) return;
            final index = _messages.indexWhere((item) => item.id == message.id);
            if (index < 0 || _messages[index].commentsCount == count) return;
            setState(() {
              _messages[index] = _messages[index].copyWith(
                commentsCount: count,
              );
            });
          },
        ),
      ),
    );
  }

  Widget _buildMessageList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Не удалось загрузить сообщения',
        message: _error,
        action: FilledButton.icon(
          onPressed: () => _loadMessages(),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Повторить'),
        ),
      );
    }
    if (_messages.isEmpty) {
      return EmptyState(
        icon: _isChannel
            ? Icons.campaign_outlined
            : Icons.chat_bubble_outline_rounded,
        title: _isChannel ? 'Постов пока нет' : 'Начните переписку',
        message: _isChannel
            ? 'Здесь появятся публикации канала.'
            : _isFavorites
            ? 'Сохраняйте здесь заметки и пересланные сообщения.'
            : 'Напишите первое сообщение — собеседник увидит его сразу.',
      );
    }

    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      itemCount: _messages.length + (_loadingOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _messages.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          );
        }

        final message = _messages[_messages.length - 1 - index];
        final older = index + 1 < _messages.length
            ? _messages[_messages.length - 2 - index]
            : null;
        final showDate =
            older == null || !isSameDay(message.createdAt, older.createdAt);
        final mine = message.senderId == _session.userId;
        // В группе ник показываем только у первого сообщения серии
        // подряд идущих сообщений одного отправителя.
        final showSender = showSenderForMessage(
          isChannel: _isChannel,
          isGroup: _isGroup,
          isMine: mine,
          senderId: message.senderId,
          previousSenderId: older?.senderId,
        );
        // ListView.reverse: index 0 is the newest (bottom) message.
        // Show the avatar only beside the bottom message in each sender run.
        final newer = index > 0
            ? _messages[_messages.length - index]
            : null;
        final showAvatar =
            _isGroup && !mine && (newer == null || newer.senderId != message.senderId);
        final canReact = _canReactMessage(message);

        return KeyedSubtree(
          key: message.id == _pinnedMessage?.id ? _pinnedAnchorKey : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showDate) _DateSeparator(date: message.createdAt),
              SwipeToReply(
                identity: message.id,
                enabled:
                    !_selectionMode && !_isChannel && !message.isDeleted,
                onReply: () => _startReply(message),
                child: MessageBubble(
                  message: message,
                  isMine: mine,
                  showSender: showSender,
                  leadingAvatar: showAvatar
                      ? AppAvatar(
                          name: message.senderNickname ?? 'Пользователь',
                          imageUrl: _api.mediaUrl(
                            _groupMembers[message.senderId]?.avatarUrl,
                          ),
                          size: 28,
                        )
                      : (_isGroup && !mine
                            ? const SizedBox(width: 28)
                            : null),
                  showStatus: mine && !_isFavorites && !_isChannel,
                  isChannel: _isChannel,
                  selectionMode: _selectionMode,
                  selected: _selected.contains(message.id),
                  imageUrls: _mediaUrls(message),
                  mediaItems: _resolvedMediaItems(message),
                  audioUrl: _api.mediaUrl(message.audioUrl),
                  videoNoteUrl: _api.mediaUrl(message.videoNoteUrl),
                  videoUrl: _api.mediaUrl(message.videoUrl),
                  videoThumbnailUrl: _api.mediaUrl(message.videoThumbnailUrl),
                  musicUrl: _api.mediaUrl(message.musicUrl),
                  canReact: canReact,
                  onReactionTap: (emoji) => _toggleReaction(message, emoji),
                  onReactionLongPress: !_isFavorites && !_isChannel
                      ? (emoji) =>
                            _showReactionDetails(message, initialEmoji: emoji)
                      : null,
                  onDoubleTap: !_selectionMode && canReact
                      ? () => _toggleReaction(message, _session.quickReaction)
                      : null,
                  onStatusTap:
                      mine && !_isFavorites && !_isChannel && !message.isDeleted
                      ? () => _showReaders(message)
                      : null,
                  onLongPress: _selectionMode || message.isDeleted
                      ? null
                      : () => _showMessageActions(message),
                  onTap: _selectionMode
                      ? () => _toggleSelected(message)
                      : null,
                  onSenderTap: showSender && _isGroup && !_isChannel
                      ? () => _openSenderProfile(message)
                      : null,
                  onImageTap: _selectionMode
                      ? (_) => _toggleSelected(message)
                      : (index) => _openImage(message, index),
                  channelFooter:
                      _isChannel && !message.isDeleted && !_selectionMode
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => _openComments(message),
                            icon: const Icon(
                              Icons.mode_comment_outlined,
                              size: 16,
                            ),
                            label: Text(
                              message.commentsCount > 0
                                  ? 'Комментарии · ${message.commentsCount}'
                                  : 'Комментарии',
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildComposerBanner() {
    final editing = _editing;
    if (editing != null) {
      return _ComposerBanner(
        icon: Icons.edit_rounded,
        title: 'Редактирование',
        text: editing.text?.trim().isNotEmpty == true
            ? editing.text!
            : (editing.hasImage ? 'Изображение' : ''),
        onClose: _cancelEditing,
      );
    }
    final reply = _replyingTo;
    if (reply != null) {
      return _ComposerBanner(
        icon: Icons.reply_rounded,
        title: 'Ответ ${reply.senderNickname ?? ''}'.trim(),
        text: reply.isDeleted
            ? 'Сообщение удалено'
            : (reply.text?.trim().isNotEmpty == true
                  ? reply.text!
                  : (reply.hasVideoNote || reply.hasVideo
                        ? '📹 Видео'
                        : reply.hasMusic
                        ? '🎵 Музыка'
                        : reply.hasAudio
                        ? '🎤 Голосовое сообщение'
                        : reply.hasImage
                        ? '📷 Изображение'
                        : 'Сообщение')),
        onClose: () => setState(() => _replyingTo = null),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildComposer() {
    if (_isChannel && !_isOwner) return _buildChannelBar();

    final editing = _editing;
    final canSend = _sendEnabled && !_sending && !_uploading;
    // Пока идёт запись, микрофон остаётся на месте: иначе listener исчезнет
    // вместе с кнопкой и отпускание пальца не остановит запись.
    final showMic =
        _recording ||
        _recordStarting ||
        (editing == null && _attachments.isEmpty && _input.text.trim().isEmpty);
    final hint = editing != null
        ? (editing.hasImage ? 'Подпись к изображению' : 'Изменить сообщение')
        : (_isChannel ? 'Написать пост...' : 'Введите сообщение...');
    final subtle = AppTheme.subtleText(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        border: Border(
          top: BorderSide(color: AppTheme.styleOf(context).divider),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildComposerBanner(),
            if (_attachments.isNotEmpty)
              ComposerAttachmentsPreview(
                attachments: _attachments,
                busy: _sending || _uploading,
                onAdd: _openAttachmentPicker,
                onRemove: _removeAttachment,
                onEdit: _editAttachment,
                onClear: _clearAttachments,
              ),
            if (_recording) _buildVoiceRecordingBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Прикрепить файл',
                    onPressed: _sending || _uploading
                        ? null
                        : _openAttachmentPicker,
                    icon: Icon(Icons.add_circle_outline_rounded, color: subtle),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _inputFocus,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: _onInputChanged,
                      decoration: InputDecoration(
                        hintText: hint,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 11,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Эмодзи',
                    onPressed: _sending || _uploading || _recording || _recordStarting
                        ? null
                        : _openEmojiPicker,
                    icon: Icon(Icons.emoji_emotions_outlined, color: subtle),
                  ),
                  const SizedBox(width: 2),
                  if (_sending || _uploading || _sendingVoice || _sendingVideoNote)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                    )
                  else if (showMic)
                    Listener(
                      onPointerDown: _onVoicePointerDown,
                      onPointerUp: _onVoicePointerUp,
                      onPointerMove: _onVoicePointerMove,
                      onPointerCancel: _onVoicePointerCancel,
                      child: IconButton(
                        tooltip: _recording
                            ? (_voiceLocked
                                ? 'Нажмите, чтобы отправить'
                                : 'Отпустите, чтобы отправить')
                            : 'Удерживайте для голосового, нажмите для видео',
                        onPressed: () {},
                        icon: Icon(
                          _recording
                              ? (_voiceLocked
                                  ? Icons.send_rounded
                                  : Icons.stop_rounded)
                              : Icons.mic_rounded,
                          color: _recording ? Colors.redAccent : subtle,
                        ),
                      ),
                    )
                  else
                    IconButton.filled(
                      tooltip: 'Отправить',
                      onPressed: canSend ? _sendText : null,
                      icon: const Icon(Icons.send_rounded),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceRecordingBar() {
    final red = Colors.redAccent;
    final subtle = AppTheme.subtleText(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      color: red.withValues(alpha: 0.10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Отменить запись',
            visualDensity: VisualDensity.compact,
            onPressed: _cancelVoiceRecording,
            icon: Icon(Icons.delete_outline_rounded, color: red, size: 21),
          ),
          Icon(Icons.fiber_manual_record, size: 11, color: red),
          const SizedBox(width: 6),
          Text(
            _recordClock(_recordElapsed),
            style: TextStyle(
              color: red,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 30,
              child: VoiceWaveformBars(
                amplitudes: List<double>.of(_recordWaveform),
                progress: 1,
                activeColor: red,
                inactiveColor: red.withValues(alpha: 0.30),
              ),
            ),
          ),
          IconButton(
            tooltip: _recordPaused ? 'Продолжить запись' : 'Пауза записи',
            visualDensity: VisualDensity.compact,
            onPressed: _toggleVoiceRecordingPause,
            icon: Icon(
              _recordPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              color: subtle,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChannelBar() {
    final chat = _chat;
    final subscribed = chat?.isSubscribed ?? false;
    final muted = chat?.isMuted ?? false;
    final subtle = AppTheme.subtleText(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        border: Border(
          top: BorderSide(color: AppTheme.styleOf(context).divider),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subscribed
                          ? 'Вы подписаны на канал'
                          : 'Канал доступен для чтения',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subscribed
                          ? (muted
                              ? 'Уведомления о новых постах выключены'
                              : 'Уведомления о новых постах включены')
                          : 'Подпишитесь, чтобы канал был в списке чатов',
                      style: TextStyle(fontSize: 11.5, color: subtle),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.tonal(
                onPressed: subscribed
                    ? (_muting ? null : _toggleMute)
                    : (_subscribing ? null : _toggleSubscribe),
                child: (subscribed ? _muting : _subscribing)
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        subscribed
                            ? (muted ? 'Вернуть звук' : 'Убрать звук')
                            : 'Подписаться',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final session = context.watch<Session>();
    final wallpaper = _api.mediaUrl(session.wallpaperUrl);
    final banner = _buildContactBanner();

    return Scaffold(
      appBar: _selectionMode
          ? _buildSelectionAppBar()
          : _buildChatAppBar(appState),
      body: Column(
        children: [
          ?banner,
          if (!_selectionMode) _buildPinnedBar(),
          Expanded(child: _buildMessagesArea(wallpaper)),
          if (!_selectionMode) _buildComposer(),
        ],
      ),
    );
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value');
  }
}

class _ComposerBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onClose;

  const _ComposerBanner({
    required this.icon,
    required this.title,
    required this.text,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(11),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: subtle),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _DateSeparator extends StatelessWidget {
  final DateTime date;

  const _DateSeparator({required this.date});

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.styleOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: style.isDark
                ? Colors.white.withValues(alpha: 0.07)
                : style.surface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            formatDateHeader(date),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppTheme.subtleText(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmojiPickerSheet extends StatefulWidget {
  const _EmojiPickerSheet();

  @override
  State<_EmojiPickerSheet> createState() => _EmojiPickerSheetState();
}

class _EmojiPickerSheetState extends State<_EmojiPickerSheet> {
  static const _categories = <({IconData icon, String label, List<String> emojis})>[
    (
      icon: Icons.access_time_rounded,
      label: 'Популярные',
      emojis: ['😀', '😂', '🥹', '😍', '🥰', '😘', '😊', '😉', '😭', '😎', '🤔', '🙃'],
    ),
    (
      icon: Icons.emoji_emotions_outlined,
      label: 'Смайлики',
      emojis: [
        '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '🥲', '🥹', '😊', '😇',
        '🙂', '🙃', '😉', '😍', '🥰', '😘', '😗', '😙', '😚', '😋', '😛', '😜',
        '🤪', '😝', '🤑', '🤗', '🤭', '🫢', '🫣', '🤫', '🤔', '🫡', '🤐', '🤨',
        '😐', '😑', '😶', '🫥', '😏', '😒', '🙄', '😬', '😮‍💨', '🤥', '😌', '😔',
        '😪', '🤤', '😴', '😷', '🤒', '🤕', '🤢', '🤮', '🥵', '🥶', '🥴', '😵',
        '🤯', '🥳', '🥸', '😎', '🤓', '🧐', '😕', '🫤', '😟', '🙁', '☹️', '😮',
        '😯', '😲', '😳', '🥺', '😦', '😧', '😨', '😰', '😥', '😢', '😭', '😱',
        '😖', '😣', '😞', '😓', '😩', '😫', '🥱', '😤', '😡', '😠', '🤬', '😈',
        '👿', '💀', '☠️', '💩', '🤡', '👻', '👽', '🤖', '🎃',
      ],
    ),
    (
      icon: Icons.front_hand_outlined,
      label: 'Жесты',
      emojis: [
        '👋', '🤚', '🖐️', '✋', '🖖', '👌', '🤌', '🤏', '✌️', '🤞', '🫰', '🤟',
        '🤘', '🤙', '👈', '👉', '👆', '🖕', '👇', '☝️', '👍', '👎', '✊', '👊',
        '🤛', '🤜', '👏', '🙌', '👐', '🤲', '🤝', '🙏', '✍️', '💅', '🤳', '💪',
      ],
    ),
    (
      icon: Icons.favorite_border_rounded,
      label: 'Символы',
      emojis: [
        '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔', '❤️‍🔥',
        '💕', '💞', '💓', '💗', '💖', '💘', '💝', '💟', '❣️', '💌', '💋',
        '✨', '⭐', '🌟', '💫', '🔥', '💥', '💯', '💢', '💦', '💤', '🎉', '🎊',
      ],
    ),
    (
      icon: Icons.pets_outlined,
      label: 'Животные',
      emojis: [
        '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🐨', '🐯', '🦁', '🐮',
        '🐷', '🐸', '🐵', '🐔', '🐧', '🐦', '🦄', '🐝', '🦋', '🐢', '🐬', '🐳',
        '🦖', '🐙', '🦀', '🐞',
      ],
    ),
    (
      icon: Icons.fastfood_outlined,
      label: 'Еда',
      emojis: [
        '🍏', '🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇', '🍓', '🫐', '🍒', '🍑',
        '🥭', '🍍', '🥥', '🥝', '🍅', '🥑', '🍆', '🥕', '🌽', '🌶️', '🍕', '🍔',
        '🍟', '🌭', '🍿', '🍩', '🍪', '🎂', '🍫', '☕', '🧋',
      ],
    ),
    (
      icon: Icons.sports_soccer_outlined,
      label: 'Активности',
      emojis: [
        '⚽', '🏀', '🏈', '⚾', '🎾', '🏐', '🏓', '🏸', '🥊', '🥋', '🎯', '🎮',
        '🎲', '🎸', '🎧', '🎤', '🎬', '🏆', '🥇', '🚗', '✈️', '🚀', '🌈', '☀️',
        '🌙', '🌸', '🌍', '🎄',
      ],
    ),
  ];

  int _selectedCategory = 1;

  @override
  Widget build(BuildContext context) {
    final category = _categories[_selectedCategory];
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 340,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Эмодзи',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 4),
              itemBuilder: (context, index) {
                final item = _categories[index];
                final selected = index == _selectedCategory;
                return IconButton(
                  tooltip: item.label,
                  onPressed: () => setState(() => _selectedCategory = index),
                  style: IconButton.styleFrom(
                    backgroundColor: selected
                        ? colors.primary.withValues(alpha: 0.14)
                        : Colors.transparent,
                    foregroundColor: selected
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                  icon: Icon(item.icon),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                mainAxisSpacing: 4,
                crossAxisSpacing: 2,
              ),
              itemCount: category.emojis.length,
              itemBuilder: (context, index) {
                final emoji = category.emojis[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => Navigator.pop(context, emoji),
                  child: Center(
                    child: Text(emoji, style: const TextStyle(fontSize: 25)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}


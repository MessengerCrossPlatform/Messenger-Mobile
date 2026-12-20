import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/message.dart';
import '../../models/message_comment.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/message_bubble.dart';

class ChannelCommentsScreen extends StatefulWidget {
  final Message post;
  final String channelTitle;
  final ValueChanged<int> onCommentCountChanged;

  const ChannelCommentsScreen({
    super.key,
    required this.post,
    required this.channelTitle,
    required this.onCommentCountChanged,
  });

  @override
  State<ChannelCommentsScreen> createState() => _ChannelCommentsScreenState();
}

class _ChannelCommentsScreenState extends State<ChannelCommentsScreen> {
  final TextEditingController _input = TextEditingController();
  List<MessageComment> _comments = <MessageComment>[];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  ApiClient get _api => context.read<ApiClient>();

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    try {
      final result = await _api.getMessageComments(widget.post.id);
      if (!mounted) return;
      setState(() {
        _comments = result.comments;
        _loading = false;
        _error = null;
      });
      widget.onCommentCountChanged(result.commentsCount);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _sendComment() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final comment = await _api.sendMessageComment(widget.post.id, text);
      if (!mounted) return;
      setState(() {
        _comments = <MessageComment>[..._comments, comment];
        _input.clear();
        _sending = false;
        _error = null;
      });
      widget.onCommentCountChanged(_comments.length);
      FocusScope.of(context).unfocus();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);
    final imageUrls = widget.post.mediaUrls.isNotEmpty
        ? widget.post.mediaUrls
        : (widget.post.mediaUrl == null
              ? const <String>[]
              : <String>[widget.post.mediaUrl!]);

    return Scaffold(
      appBar: AppBar(title: const Text('Комментарии')),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadComments,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 20),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.campaign_outlined,
                          size: 17,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            widget.channelTitle,
                            style: TextStyle(
                              color: subtle,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  MessageBubble(
                    message: widget.post,
                    isMine: false,
                    isChannel: true,
                    imageUrls: imageUrls
                        .map((url) => _api.mediaUrl(url))
                        .whereType<String>()
                        .toList(),
                    audioUrl: _api.mediaUrl(widget.post.audioUrl),
                    videoNoteUrl: _api.mediaUrl(widget.post.videoNoteUrl),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Text(
                          'Комментарии',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${_comments.length}',
                          style: TextStyle(
                            color: subtle,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: subtle),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _loadComments,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Повторить'),
                          ),
                        ],
                      ),
                    )
                  else if (_comments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
                      child: Column(
                        children: [
                          Icon(
                            Icons.mode_comment_outlined,
                            size: 32,
                            color: subtle,
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'Комментариев пока нет',
                            style: TextStyle(color: subtle, fontSize: 13),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Оставьте первый комментарий',
                            style: TextStyle(color: subtle, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final comment in _comments)
                      _CommentTile(comment: comment),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard(context),
              border: Border(
                top: BorderSide(color: AppTheme.styleOf(context).divider),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 4000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Написать комментарий...',
                        counterText: '',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(22)),
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => _sendComment(),
                    ),
                  ),
                  const SizedBox(width: 7),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendComment,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final MessageComment comment;

  const _CommentTile({required this.comment});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final subtle = AppTheme.subtleText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            name: comment.nickname,
            imageUrl: api.mediaUrl(comment.avatarUrl),
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        comment.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatTime(comment.createdAt),
                      style: TextStyle(fontSize: 11, color: subtle),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  comment.text,
                  style: const TextStyle(fontSize: 14, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/message_reaction.dart';
import 'app_avatar.dart';

/// Нижний лист «кто поставил реакции» с фильтром по эмодзи.
class MessageReactionsSheet extends StatefulWidget {
  final ApiClient api;
  final int messageId;
  final String? initialFilter;

  const MessageReactionsSheet({
    super.key,
    required this.api,
    required this.messageId,
    this.initialFilter,
  });

  @override
  State<MessageReactionsSheet> createState() => _MessageReactionsSheetState();
}

class _MessageReactionsSheetState extends State<MessageReactionsSheet> {
  bool _loading = true;
  String? _error;
  MessageReactions? _data;
  String? _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.getMessageReactions(widget.messageId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    final data = _data;
    final authors = data?.authors ?? const <ReactionAuthor>[];
    final visible = _filter == null
        ? authors
        : authors.where((author) => author.emoji == _filter).toList();
    final summaries = data?.summaries ?? const <MessageReaction>[];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Реакции',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  if (data != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'Всего ${data.totalCount}',
                        style: TextStyle(fontSize: 12.5, color: subtle),
                      ),
                    ),
                ],
              ),
            ),
            if (!_loading && _error == null && summaries.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    _ReactionFilter(
                      label: 'Все',
                      count: authors.length,
                      active: _filter == null,
                      onTap: () => setState(() => _filter = null),
                    ),
                    for (final summary in summaries) ...[
                      const SizedBox(width: 6),
                      _ReactionFilter(
                        label: summary.emoji,
                        count: summary.count,
                        active: _filter == summary.emoji,
                        onTap: () => setState(() {
                          _filter = _filter == summary.emoji
                              ? null
                              : summary.emoji;
                        }),
                      ),
                    ],
                  ],
                ),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 34),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              )
            else if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Text(
                  'Реакций пока нет',
                  style: TextStyle(fontSize: 13.5, color: subtle),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 72,
                    color: AppTheme.styleOf(context).divider,
                  ),
                  itemBuilder: (context, index) {
                    final author = visible[index];
                    return ListTile(
                      leading: AppAvatar(
                        name: author.nickname,
                        imageUrl: widget.api.mediaUrl(author.avatarUrl),
                        size: 44,
                      ),
                      title: Text(
                        author.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle:
                          author.username == null || author.username!.isEmpty
                          ? null
                          : Text(
                              author.username!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: subtle),
                            ),
                      trailing: Text(
                        author.emoji,
                        style: const TextStyle(fontSize: 20),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReactionFilter extends StatelessWidget {
  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  const _ReactionFilter({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? scheme.primary.withValues(alpha: 0.16)
              : AppTheme.inputFill(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? scheme.primary : AppTheme.styleOf(context).divider,
          ),
        ),
        child: Text(
          '$label $count',
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? scheme.primary : null,
          ),
        ),
      ),
    );
  }
}

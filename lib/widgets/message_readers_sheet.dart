import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/message_reader.dart';
import 'app_avatar.dart';

/// Нижний лист со списком прочитавших сообщение.
///
/// Доступен только отправителю в личных и групповых чатах; в каналах
/// и «Избранном» сервер отметок о прочтении не хранит.
class MessageReadersSheet extends StatefulWidget {
  final ApiClient api;
  final int messageId;
  final ValueChanged<int>? onLoaded;

  const MessageReadersSheet({
    super.key,
    required this.api,
    required this.messageId,
    this.onLoaded,
  });

  @override
  State<MessageReadersSheet> createState() => _MessageReadersSheetState();
}

class _MessageReadersSheetState extends State<MessageReadersSheet> {
  bool _loading = true;
  String? _error;
  MessageReaders? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.getMessageReaders(widget.messageId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
      widget.onLoaded?.call(data.readers.length);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  String get _subtitle {
    final data = _data;
    if (data == null) return '';
    final total = data.totalEligible;
    final read = data.readers.length;
    if (total > 1) return 'Прочитали $read из $total';
    if (read > 0) return 'Прочитано собеседником';
    return 'Пока никто не прочитал';
  }

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    final data = _data;
    final readers = data?.readers ?? const <MessageReader>[];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Прочитали',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  if (_subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      _subtitle,
                      style: TextStyle(fontSize: 12.5, color: subtle),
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
            else if (readers.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Text(
                  'Сообщение ещё никто не прочитал',
                  style: TextStyle(fontSize: 13.5, color: subtle),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: readers.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 72,
                    color: AppTheme.styleOf(context).divider,
                  ),
                  itemBuilder: (context, index) {
                    final reader = readers[index];
                    return ListTile(
                      leading: AppAvatar(
                        name: reader.nickname,
                        imageUrl: widget.api.mediaUrl(reader.avatarUrl),
                        size: 44,
                      ),
                      title: Text(
                        reader.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle:
                          reader.username == null || reader.username!.isEmpty
                          ? null
                          : Text(
                              reader.username!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: subtle),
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

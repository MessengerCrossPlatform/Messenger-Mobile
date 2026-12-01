import 'json_utils.dart';
import 'message.dart';

class MessageRemoval {
  final int id;
  final int chatId;
  final bool removed;
  final Message? message;

  const MessageRemoval({
    required this.id,
    required this.chatId,
    required this.removed,
    this.message,
  });

  factory MessageRemoval.fromJson(Map<String, dynamic> json) {
    final rawMessage = json['message'];
    return MessageRemoval(
      id: jsonInt(json['id']) ?? 0,
      chatId: jsonInt(json['chat_id']) ?? -1,
      removed: jsonBool(json['removed']),
      message: rawMessage is Map
          ? Message.fromJson(Map<String, dynamic>.from(rawMessage))
          : null,
    );
  }
}

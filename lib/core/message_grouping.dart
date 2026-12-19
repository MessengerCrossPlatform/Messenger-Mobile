/// Правила подписи автора над сообщениями в ленте чата.
///
/// В канале подпись — это название канала, поэтому она показывается у
/// каждого поста, включая посты владельца. В группе ник виден только над
/// первым сообщением серии подряд идущих сообщений одного отправителя;
/// свои сообщения не подписываются. В личном чате и «Избранном» подписей нет.
bool showSenderForMessage({
  required bool isChannel,
  required bool isGroup,
  required bool isMine,
  required int senderId,
  required int? previousSenderId,
}) {
  if (isChannel) return true;
  if (!isGroup || isMine) return false;
  // Без надёжного id отправителя не скрываем ник: иначе два сообщения
  // разных людей с пустым sender_id выглядели бы серией одного автора.
  if (senderId <= 0) return true;
  return previousSenderId != senderId;
}

/// Реакции на сообщения: тот же набор эмодзи, что и в веб-версии.
///
/// Сервер принимает только эти значения, поэтому список — единый источник
/// правды и для панели реакций, и для настройки «Быстрая реакция».
const List<String> reactionEmojis = <String>[
  '👍',
  '❤️',
  '😂',
  '😮',
  '😢',
  '🔥',
  '👎',
];

/// Эмодзи, которое ставится двойным нажатием по сообщению.
const String defaultQuickReaction = '❤️';

/// Сервер хранит «❤» без вариационного селектора — приводим к канону.
String normalizeReactionEmoji(String emoji) {
  final trimmed = emoji.trim();
  return trimmed == '\u2764' ? '❤️' : trimmed;
}

/// Возвращает допустимое эмодзи или значение по умолчанию.
String resolveQuickReaction(String? stored) {
  final normalized = normalizeReactionEmoji(stored ?? '');
  return reactionEmojis.contains(normalized)
      ? normalized
      : defaultQuickReaction;
}

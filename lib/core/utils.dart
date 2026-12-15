import 'dart:math';

const List<String> _monthsGenitive = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

const List<String> _monthsShort = [
  'янв',
  'фев',
  'мар',
  'апр',
  'мая',
  'июн',
  'июл',
  'авг',
  'сен',
  'окт',
  'ноя',
  'дек',
];

/// Разбирает дату с сервера. Если часовой пояс не указан, считаем время UTC:
/// база хранит UTC без пояса, и без этого часы сдвинулись бы на разницу зон.
DateTime? parseServerDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value.toLocal();

  var text = value.toString().trim();
  if (text.isEmpty) return null;
  text = text.replaceFirst(' ', 'T');

  // Дата без времени — это календарный день, а не момент UTC. Если
  // приписать к ней Z, DateTime.parse не разберёт строку, а пересчёт
  // в локальную зону сдвинул бы день рождения на сутки.
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) {
    final parts = text.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  if (!RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(text)) {
    text = '${text}Z';
  }

  final parsed = DateTime.tryParse(text);
  return parsed?.toLocal();
}

String _two(int value) => value.toString().padLeft(2, '0');

String formatTime(DateTime date) => '${_two(date.hour)}:${_two(date.minute)}';

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool _sameDay(DateTime a, DateTime b) => isSameDay(a, b);

String formatDateHeader(DateTime date) {
  final now = DateTime.now();
  if (_sameDay(date, now)) return 'Сегодня';
  if (_sameDay(date, now.subtract(const Duration(days: 1)))) return 'Вчера';
  final month = _monthsGenitive[date.month - 1];
  if (date.year == now.year) return '${date.day} $month';
  return '${date.day} $month ${date.year}';
}

String formatChatTime(DateTime? date) {
  if (date == null) return '';
  final now = DateTime.now();
  if (_sameDay(date, now)) return formatTime(date);
  if (_sameDay(date, now.subtract(const Duration(days: 1)))) return 'вчера';
  if (date.year == now.year) return '${date.day} ${_monthsShort[date.month - 1]}';
  return '${_two(date.day)}.${_two(date.month)}.${_two(date.year % 100)}';
}

String formatLastSeen(DateTime? date) {
  if (date == null) return 'не в сети';
  final now = DateTime.now();
  final time = formatTime(date);
  if (_sameDay(date, now)) return 'был в $time';
  if (_sameDay(date, now.subtract(const Duration(days: 1)))) {
    return 'был вчера в $time';
  }
  final month = _monthsGenitive[date.month - 1];
  if (date.year == now.year) return 'был ${date.day} $month в $time';
  return 'был ${date.day} $month ${date.year} в $time';
}

String formatBirthDate(DateTime date) =>
    '${date.day} ${_monthsGenitive[date.month - 1]} ${date.year}';

/// Русские склонения: 1 участник, 2 участника, 5 участников.
String pluralRu(int count, String one, String few, String many) {
  final value = count.abs() % 100;
  if (value >= 11 && value <= 14) return many;
  switch (value % 10) {
    case 1:
      return one;
    case 2:
    case 3:
    case 4:
      return few;
    default:
      return many;
  }
}

String membersLabel(int count) =>
    '$count ${pluralRu(count, 'участник', 'участника', 'участников')}';

String subscribersLabel(int count) =>
    '$count ${pluralRu(count, 'подписчик', 'подписчика', 'подписчиков')}';

String viewsLabel(int count) =>
    '$count ${pluralRu(count, 'просмотр', 'просмотра', 'просмотров')}';

String messagesLabel(int count) =>
    '$count ${pluralRu(count, 'сообщение', 'сообщения', 'сообщений')}';

bool isValidUsername(String value) {
  for (final rune in value.runes) {
    final isLatin = (rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A);
    final isDigit = rune >= 0x30 && rune <= 0x39;
    final isUnderscore = rune == 0x5F;
    final isCyrillic = rune >= 0x0400 && rune <= 0x04FF;
    if (!isLatin && !isDigit && !isUnderscore && !isCyrillic) {
      return false;
    }
  }
  return true;
}

String? validateUsername(String? raw) {
  final value = (raw ?? '').trim();
  if (value.isEmpty) return 'Введите имя пользователя';
  if (value.contains('@')) return 'Пишите имя пользователя без символа @';
  if (value.length > 30) {
    return 'Имя пользователя не может быть длиннее 30 символов';
  }
  if (!isValidUsername(value)) {
    return 'Имя пользователя: только латиница, кириллица, цифры и _';
  }
  return null;
}

String? validateNickname(String? raw) {
  final value = (raw ?? '').trim();
  if (value.isEmpty) return 'Введите имя';
  if (value.contains('@')) return 'Пишите имя без символа @';
  if (value.length > 30) return 'Имя не может быть длиннее 30 символов';
  if (!isValidUsername(value)) {
    return 'Имя: только латиница, кириллица, цифры и _';
  }
  return null;
}

String? validateChatName(String? raw, String entity) {
  final value = (raw ?? '').trim();
  if (value.isEmpty) return 'Введите название $entity';
  if (value.length > 50) {
    return 'Название $entity не может быть длиннее 50 символов';
  }
  return null;
}

String initialOf(String name) {
  final value = name.trim();
  if (value.isEmpty) return '?';
  return String.fromCharCode(value.runes.first).toUpperCase();
}

int stableHash(String value) {
  var hash = 0;
  for (final rune in value.runes) {
    hash = (hash * 31 + rune) & 0x7FFFFFFF;
  }
  return hash;
}

String humanBytes(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} КБ';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
}

/// Обрезает строку по графемам, не разрывая эмодзи на половинки.
String trimText(String value, int max) {
  final runes = value.runes.toList();
  if (runes.length <= max) return value;
  return '${String.fromCharCodes(runes.take(max))}…';
}

double clampDouble(double value, double minValue, double maxValue) =>
    min(maxValue, max(minValue, value));

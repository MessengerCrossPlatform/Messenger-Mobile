import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/utils.dart';
import 'package:messenger/models/message.dart';

void main() {
  group('Русские склонения', () {
    test('участники', () {
      expect(membersLabel(1), '1 участник');
      expect(membersLabel(2), '2 участника');
      expect(membersLabel(5), '5 участников');
      expect(membersLabel(11), '11 участников');
      expect(membersLabel(21), '21 участник');
      expect(membersLabel(104), '104 участника');
    });

    test('подписчики', () {
      expect(subscribersLabel(1), '1 подписчик');
      expect(subscribersLabel(3), '3 подписчика');
      expect(subscribersLabel(12), '12 подписчиков');
    });
  });

  group('Валидация', () {
    test('username', () {
      expect(validateUsername('andrey'), isNull);
      expect(validateUsername('Андрей_2005'), isNull);
      expect(validateUsername(''), isNotNull);
      expect(validateUsername('@andrey'), isNotNull);
      expect(validateUsername('bad name'), isNotNull);
      expect(validateUsername('a' * 31), isNotNull);
    });

    test('nickname', () {
      expect(validateNickname('Андрей'), isNull);
      expect(validateNickname(''), isNotNull);
      expect(validateNickname('@andrey'), isNotNull);
    });

    test('название чата', () {
      expect(validateChatName('Друзья', 'группы'), isNull);
      expect(validateChatName('', 'группы'), isNotNull);
      expect(validateChatName('a' * 51, 'группы'), isNotNull);
    });
  });

  test('Обрезка текста не рвёт эмодзи', () {
    expect(trimText('привет', 10), 'привет');
    expect(trimText('привет', 3), 'при…');
    expect(trimText('😀😀😀', 2), '😀😀…');
  });

  test('Размер файла', () {
    expect(humanBytes(512), '512 Б');
    expect(humanBytes(2048), '2 КБ');
    expect(humanBytes(5 * 1024 * 1024), '5.0 МБ');
  });

  group('Картинки сообщения', () {
    Map<String, dynamic> json(Map<String, dynamic> extra) => {
      'id': 1,
      'chat_id': 2,
      'sender_id': 3,
      'created_at': '2026-12-06T10:00:00Z',
      ...extra,
    };

    test('берёт все ссылки из media_urls', () {
      final message = Message.fromJson(
        json({
          'media_url': '/uploads/first.png',
          'media_urls': ['/uploads/first.png', '/uploads/second.png'],
        }),
      );
      expect(message.mediaUrls, ['/uploads/first.png', '/uploads/second.png']);
      expect(message.hasImage, isTrue);
    });

    test('падает обратно на media_url старого сервера', () {
      final message = Message.fromJson(
        json({'media_url': '/uploads/old.png', 'media_urls': []}),
      );
      expect(message.mediaUrls, ['/uploads/old.png']);
      expect(message.hasImage, isTrue);
    });

    test('правка подписи не теряет фото', () {
      final message = Message.fromJson(
        json({
          'media_urls': ['/uploads/a.png', '/uploads/b.png'],
        }),
      );
      expect(message.copyWith(text: 'Новая подпись').mediaUrls, hasLength(2));
    });
  });
}

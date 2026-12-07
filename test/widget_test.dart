import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/reactions.dart';
import 'package:messenger/core/utils.dart';
import 'package:messenger/models/message.dart';
import 'package:messenger/models/message_reader.dart';
import 'package:messenger/models/message_reaction.dart';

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

  Map<String, dynamic> messageJson(Map<String, dynamic> extra) => {
        'id': 1,
        'chat_id': 2,
        'sender_id': 3,
        'created_at': '2026-12-06T10:00:00Z',
        ...extra,
      };

  group('Реакции на сообщения', () {
    test('разбирает сводку и счётчик прочитавших', () {
      final message = Message.fromJson(
        messageJson({
          'read_by_count': 3,
          'reactions': [
            {'emoji': '👍', 'count': 2, 'reacted': false},
            {'emoji': '❤️', 'count': 1, 'reacted': true},
            {'emoji': '😂', 'count': 0},
          ],
        }),
      );

      expect(message.readByCount, 3);
      expect(message.reactions, hasLength(2));
      expect(message.reactions.first.emoji, '👍');
      expect(message.reactions.last.reacted, isTrue);
    });

    test('событие без reacted сохраняет мою реакцию', () {
      final message = Message.fromJson(
        messageJson({
          'reactions': [
            {'emoji': '❤️', 'count': 1, 'reacted': true},
          ],
        }),
      );

      final updated = message.withReactionsFrom(
        MessageReaction.parse([
          {'emoji': '❤️', 'count': 2},
        ]),
      );

      expect(updated.reactions.single.count, 2);
      expect(updated.reactions.single.reacted, isTrue);
    });

    test('явная отметка reacted=false снимает мою реакцию', () {
      final message = Message.fromJson(
        messageJson({
          'reactions': [
            {'emoji': '❤️', 'count': 1, 'reacted': true},
          ],
        }),
      );

      final updated = message.withReactionsFrom(
        MessageReaction.parse([
          {'emoji': '❤️', 'count': 2, 'reacted': false},
        ]),
      );

      expect(updated.reactions.single.reacted, isFalse);
    });

    test('удалённое сообщение не показывает реакции', () {
      final message = Message.fromJson(
        messageJson({
          'is_deleted': true,
          'reactions': [
            {'emoji': '🔥', 'count': 1},
          ],
        }),
      );

      final updated = message.withReactionsFrom(
        MessageReaction.parse([
          {'emoji': '🔥', 'count': 3},
        ]),
      );

      expect(updated.reactions, isEmpty);
    });

    test('разбирает результат переключения реакции', () {
      final result = ReactionToggleResult.fromJson({
        'message_id': 7,
        'chat_id': 2,
        'active_emoji': '🔥',
        'reactions': [
          {'emoji': '🔥', 'count': 1, 'reacted': true},
        ],
      });

      expect(result.messageId, 7);
      expect(result.activeEmoji, '🔥');
      expect(result.reactions.single.count, 1);
    });

    test('быстрая реакция: только разрешённые эмодзи', () {
      expect(resolveQuickReaction(null), defaultQuickReaction);
      expect(resolveQuickReaction('🔥'), '🔥');
      expect(resolveQuickReaction('🍕'), defaultQuickReaction);
      expect(normalizeReactionEmoji('\u2764'), '❤️');
    });
  });

  group('Отметки о прочтении', () {
    test('считает прочитавших и поднимает статус до read', () {
      final message = Message.fromJson(
        messageJson({'id': 10, 'status': 'sent'}),
      );

      final updated = message.withReceipts([
        {
          'user_id': 4,
          'last_delivered_message_id': 12,
          'last_read_message_id': 11,
        },
        {
          'user_id': 5,
          'last_delivered_message_id': 9,
          'last_read_message_id': 8,
        },
        // Отправитель в подсчёте не участвует
        {
          'user_id': 3,
          'last_delivered_message_id': 12,
          'last_read_message_id': 12,
        },
      ]);

      expect(updated.readByCount, 1);
      expect(updated.status, 'read');
    });

    test('доставка без прочтения даёт статус delivered', () {
      final message = Message.fromJson(messageJson({'id': 10}));

      final updated = message.withReceipts([
        {
          'user_id': 4,
          'last_delivered_message_id': 12,
          'last_read_message_id': 8,
        },
      ]);

      expect(updated.readByCount, 0);
      expect(updated.status, 'delivered');
    });

    test('пустые отметки не откатывают прочитанное', () {
      final message = Message.fromJson(
        messageJson({'id': 10, 'status': 'read', 'read_by_count': 2}),
      );

      final updated = message.withReceipts(const []);

      expect(updated.status, 'read');
      expect(updated.readByCount, 0);
    });

    test('разбирает список прочитавших', () {
      final data = MessageReaders.fromJson({
        'message_id': 10,
        'chat_id': 2,
        'total_eligible': 3,
        'readers': [
          {
            'id': 4,
            'nickname': 'Аня',
            'username': '@anya',
            'avatar_url': '/uploads/anya.png',
          },
        ],
      });

      expect(data.totalEligible, 3);
      expect(data.readers.single.nickname, 'Аня');
      expect(data.readers.single.username, '@anya');
    });
  });
}

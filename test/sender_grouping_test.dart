import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/message_grouping.dart';

void main() {
  group('Подписи отправителей в ленте', () {
    bool group({
      required int senderId,
      required int? previousSenderId,
      bool isMine = false,
    }) {
      return showSenderForMessage(
        isChannel: false,
        isGroup: true,
        isMine: isMine,
        senderId: senderId,
        previousSenderId: previousSenderId,
      );
    }

    test('в группе ник только у первого сообщения серии', () {
      expect(group(senderId: 7, previousSenderId: null), isTrue);
      expect(group(senderId: 7, previousSenderId: 7), isFalse);
      expect(group(senderId: 7, previousSenderId: 8), isTrue);
    });

    test('свои сообщения в группе не подписываются', () {
      expect(group(senderId: 3, previousSenderId: 7, isMine: true), isFalse);
      expect(group(senderId: 3, previousSenderId: 3, isMine: true), isFalse);
    });

    test('своё сообщение разрывает серию собеседника', () {
      expect(group(senderId: 7, previousSenderId: 3), isTrue);
    });

    test('неизвестный отправитель не скрывает ник', () {
      expect(group(senderId: 0, previousSenderId: 0), isTrue);
    });

    test('в канале подпись есть у каждого поста, включая свой', () {
      for (final isMine in [false, true]) {
        expect(
          showSenderForMessage(
            isChannel: true,
            isGroup: false,
            isMine: isMine,
            senderId: 3,
            previousSenderId: 3,
          ),
          isTrue,
        );
      }
    });

    test('в личном чате и избранном подписей нет', () {
      expect(
        showSenderForMessage(
          isChannel: false,
          isGroup: false,
          isMine: false,
          senderId: 7,
          previousSenderId: null,
        ),
        isFalse,
      );
      expect(
        showSenderForMessage(
          isChannel: false,
          isGroup: false,
          isMine: false,
          senderId: 7,
          previousSenderId: 7,
        ),
        isFalse,
      );
    });
  });
}

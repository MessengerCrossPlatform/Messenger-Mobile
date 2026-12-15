import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/widgets/swipe_to_reply.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: 260, child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('смахивание влево вызывает ответ', (tester) async {
    var replies = 0;
    await tester.pumpWidget(
      _wrap(
        SwipeToReply(
          onReply: () => replies++,
          child: const SizedBox(height: 48, child: Text('Сообщение')),
        ),
      ),
    );

    await tester.drag(find.text('Сообщение'), const Offset(-80, 0));
    await tester.pumpAndSettle();

    expect(replies, 1);
  });

  testWidgets('короткое смахивание не вызывает ответ', (tester) async {
    var replies = 0;
    await tester.pumpWidget(
      _wrap(
        SwipeToReply(
          onReply: () => replies++,
          child: const SizedBox(height: 48, child: Text('Сообщение')),
        ),
      ),
    );

    await tester.drag(find.text('Сообщение'), const Offset(-20, 0));
    await tester.pumpAndSettle();

    expect(replies, 0);
  });

  testWidgets('смахивание вправо не вызывает ответ', (tester) async {
    var replies = 0;
    await tester.pumpWidget(
      _wrap(
        SwipeToReply(
          onReply: () => replies++,
          child: const SizedBox(height: 48, child: Text('Сообщение')),
        ),
      ),
    );

    await tester.drag(find.text('Сообщение'), const Offset(80, 0));
    await tester.pumpAndSettle();

    expect(replies, 0);
  });

  testWidgets('выключенный жест не вызывает ответ', (tester) async {
    var replies = 0;
    await tester.pumpWidget(
      _wrap(
        SwipeToReply(
          enabled: false,
          onReply: () => replies++,
          child: const SizedBox(height: 48, child: Text('Сообщение')),
        ),
      ),
    );

    await tester.drag(find.text('Сообщение'), const Offset(-80, 0));
    await tester.pumpAndSettle();

    expect(replies, 0);
  });
}

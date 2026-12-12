import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/models/message.dart';
import 'package:messenger/models/message_reaction.dart';
import 'package:messenger/widgets/message_bubble.dart';

void main() {
  Message message({String status = 'read', String? senderNickname}) => Message(
    id: 10,
    chatId: 2,
    senderId: 3,
    senderNickname: senderNickname,
    text: 'Привет',
    createdAt: DateTime(2026, 12, 7, 10),
    status: status,
    readByCount: 1,
    reactions: const <MessageReaction>[
      MessageReaction(emoji: '❤️', count: 2, reacted: true, reactedKnown: true),
      MessageReaction(emoji: '👍', count: 1),
    ],
  );

  Future<void> pumpBubble(
    WidgetTester tester, {
    Message? data,
    String? audioUrl,
    String? videoNoteUrl,
    ValueChanged<String>? onReactionTap,
    ValueChanged<String>? onReactionLongPress,
    VoidCallback? onDoubleTap,
    VoidCallback? onStatusTap,
    bool showSender = false,
    VoidCallback? onSenderTap,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            message: data ?? message(),
            isMine: true,
            showStatus: true,
            canReact: true,
            audioUrl: audioUrl,
            videoNoteUrl: videoNoteUrl,
            onReactionTap: onReactionTap,
            onReactionLongPress: onReactionLongPress,
            onDoubleTap: onDoubleTap,
            onStatusTap: onStatusTap,
            showSender: showSender,
            onSenderTap: onSenderTap,
          ),
        ),
      ),
    );
  }

  testWidgets('показывает плеер голосового сообщения', (tester) async {
    final voice = Message(
      id: 11,
      chatId: 2,
      senderId: 3,
      audioUrl: '/uploads/audio/voice.m4a',
      audioDuration: 75,
      createdAt: DateTime(2026, 12, 7, 10),
      status: 'read',
    );

    await pumpBubble(
      tester,
      data: voice,
      audioUrl: 'http://localhost/uploads/audio/voice.m4a',
    );

    expect(find.text('Привет'), findsNothing);
    expect(find.text('1:15'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('показывает круглый плеер видеосообщения', (tester) async {
    final note = Message(
      id: 12,
      chatId: 2,
      senderId: 3,
      videoNoteUrl: '/uploads/video_notes/note.mp4',
      videoNoteDuration: 12,
      createdAt: DateTime(2026, 12, 7, 10),
      status: 'read',
    );

    await pumpBubble(
      tester,
      data: note,
      videoNoteUrl: 'http://localhost/uploads/video_notes/note.mp4',
    );

    expect(find.text('0:12'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('показывает реакции и переключает их нажатием', (tester) async {
    String? tapped;
    await pumpBubble(tester, onReactionTap: (emoji) => tapped = emoji);

    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('👍'), findsOneWidget);

    await tester.tap(find.text('👍'));
    expect(tapped, '👍');
  });

  testWidgets('долгое нажатие открывает авторов реакции', (tester) async {
    String? inspected;
    await pumpBubble(tester, onReactionLongPress: (emoji) => inspected = emoji);

    await tester.longPress(find.text('❤️'));
    expect(inspected, '❤️');
  });

  testWidgets('двойное нажатие вызывает быструю реакцию', (tester) async {
    var quick = 0;
    await pumpBubble(tester, onDoubleTap: () => quick += 1);

    await tester.tap(find.text('Привет'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('Привет'));
    await tester.pump(const Duration(milliseconds: 350));

    expect(quick, 1);
  });

  testWidgets('нажатие на ник автора открывает профиль', (tester) async {
    var opened = 0;
    await pumpBubble(
      tester,
      data: message(senderNickname: 'Аня'),
      showSender: true,
      onSenderTap: () => opened += 1,
    );

    await tester.tap(find.text('Аня'));
    expect(opened, 1);
  });

  testWidgets('нажатие на галочки открывает прочитавших', (tester) async {
    var opened = 0;
    await pumpBubble(tester, onStatusTap: () => opened += 1);

    await tester.tap(find.byIcon(Icons.done_all_rounded));
    expect(opened, 1);
  });
}

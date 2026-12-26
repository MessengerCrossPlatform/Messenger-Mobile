import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/screens/chats/video_note_recorder_screen.dart';

void main() {
  testWidgets('запись кружка открывается поверх чата и закрывается', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Переписка'),
                  ElevatedButton(
                    onPressed: () =>
                        Navigator.of(context)
                            .push(VideoNoteRecorderScreen.overlayRoute()),
                    child: const Text('Открыть'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Открыть'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Переписка'), findsOneWidget);
    expect(find.text('Видеосообщение'), findsOneWidget);
    expect(find.textContaining('до 1:00'), findsOneWidget);
    expect(find.byTooltip('Закрыть'), findsOneWidget);

    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Видеосообщение'), findsNothing);
    expect(find.text('Переписка'), findsOneWidget);
  });

  testWidgets('макет записи помещается на компактном экране', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: VideoNoteRecorderScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.text('Видеосообщение'), findsOneWidget);
  });
}

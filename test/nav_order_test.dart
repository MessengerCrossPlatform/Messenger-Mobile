import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('по умолчанию кнопки навигации в исходном порядке', () async {
    final session = Session();
    await session.load();

    expect(session.navOrder, <String>[
      Session.navContacts,
      Session.navChats,
      Session.navSettings,
    ]);
  });

  test('новый порядок сохраняется и восстанавливается', () async {
    final session = Session();
    await session.load();

    await session.setNavOrder(<String>[
      Session.navSettings,
      Session.navChats,
      Session.navContacts,
    ]);

    final restored = Session();
    await restored.load();
    expect(restored.navOrder, <String>[
      Session.navSettings,
      Session.navChats,
      Session.navContacts,
    ]);
  });

  test('сброс возвращает порядок по умолчанию', () async {
    final session = Session();
    await session.load();
    await session.setNavOrder(<String>[
      Session.navChats,
      Session.navSettings,
      Session.navContacts,
    ]);
    await session.resetNavOrder();

    expect(session.navOrder, Session.defaultNavOrder);
  });

  test('некорректный сохранённый порядок заменяется стандартным', () async {
    for (final raw in <String>[
      '["chats","chats","settings"]',
      '["chats","settings"]',
      '{"order":["chats","contacts","settings"]}',
      'not-json',
    ]) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'messenger_nav_order': raw,
      });
      final session = Session();
      await session.load();
      expect(session.navOrder, Session.defaultNavOrder, reason: raw);
    }
  });

  test('некорректный новый порядок не ломает текущий', () async {
    final session = Session();
    await session.load();
    await session.setNavOrder(<String>[
      Session.navSettings,
      Session.navChats,
      Session.navContacts,
    ]);
    await session.setNavOrder(<String>[Session.navChats, Session.navChats]);

    expect(session.navOrder, <String>[
      Session.navSettings,
      Session.navChats,
      Session.navContacts,
    ]);
  });
}

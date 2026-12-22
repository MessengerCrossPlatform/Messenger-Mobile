import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/session.dart';
import 'package:messenger/models/saved_account.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _loginData({
  required int userId,
  required String username,
  required String nickname,
  String? avatarUrl,
}) {
  return <String, dynamic>{
    'user_id': userId,
    'username': username,
    'nickname': nickname,
    'avatar_url': avatarUrl,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('вход сохраняет аккаунт в списке устройства', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );

    expect(session.savedAccounts, hasLength(1));
    final saved = session.savedAccounts.single;
    expect(saved.userId, 1);
    expect(saved.username, 'anna');
    expect(saved.nickname, 'Аня');
    expect(saved.baseUrl, Session.defaultBaseUrl);
    expect(session.isActiveAccount(saved), isTrue);
    expect(session.activeAccountId, '${Session.defaultBaseUrl}|1');
  });

  test('несколько аккаунтов и мгновенное переключение', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.saveLogin(
      _loginData(
        userId: 2,
        username: 'boris',
        nickname: 'Борис',
        avatarUrl: '/media/b.png',
      ),
    );

    expect(session.savedAccounts, hasLength(2));
    expect(session.userId, 2);

    final first = session.savedAccounts.firstWhere((a) => a.userId == 1);
    expect(await session.switchAccount(first.id), isTrue);
    expect(session.userId, 1);
    expect(session.username, 'anna');
    expect(session.nickname, 'Аня');
    expect(session.avatarUrl, isNull);
    expect(session.isActiveAccount(first), isTrue);

    // Переключение и список переживают перезапуск приложения.
    final restored = Session();
    await restored.load();
    expect(restored.userId, 1);
    expect(restored.savedAccounts, hasLength(2));
  });

  test('повторный вход обновляет профиль, а не добавляет дубль', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Анна'),
    );

    expect(session.savedAccounts, hasLength(1));
    expect(session.savedAccounts.single.nickname, 'Анна');
  });

  test('выход снимает сессию, но оставляет аккаунт в списке', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.clear();

    expect(session.isLoggedIn, isFalse);
    expect(session.savedAccounts, hasLength(1));

    final restored = Session();
    await restored.load();
    expect(restored.isLoggedIn, isFalse);
    expect(restored.savedAccounts, hasLength(1));
    expect(await restored.switchAccount(restored.savedAccounts.single.id), isTrue);
    expect(restored.isLoggedIn, isTrue);
  });

  test('удалённый аккаунт убирается только один', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.saveLogin(
      _loginData(userId: 2, username: 'boris', nickname: 'Борис'),
    );
    await session.removeActiveAccount();

    expect(session.isLoggedIn, isFalse);
    expect(session.savedAccounts.map((a) => a.userId), <int>[1]);

    final restored = Session();
    await restored.load();
    expect(restored.isLoggedIn, isFalse);
    expect(restored.savedAccounts.map((a) => a.userId), <int>[1]);
  });

  test('удаление сохранённого аккаунта с устройства', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.saveLogin(
      _loginData(userId: 2, username: 'boris', nickname: 'Борис'),
    );

    final first = session.savedAccounts.firstWhere((a) => a.userId == 1);
    await session.removeSavedAccount(first.id);
    expect(session.userId, 2);
    expect(session.savedAccounts.map((a) => a.userId), <int>[2]);

    // Удаление активного аккаунта снимает и сессию.
    await session.removeSavedAccount(session.savedAccounts.single.id);
    expect(session.isLoggedIn, isFalse);
    expect(session.savedAccounts, isEmpty);
  });

  test('смена имени и аватара обновляет запись в реестре', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.setIdentity(username: 'anna_new', nickname: 'Анна');
    await session.setAvatar('/media/a.png');

    final restored = Session();
    await restored.load();
    final saved = restored.savedAccounts.single;
    expect(saved.username, 'anna_new');
    expect(saved.nickname, 'Анна');
    expect(saved.avatarUrl, '/media/a.png');
    expect(restored.username, 'anna_new');
    expect(restored.nickname, 'Анна');
    expect(restored.avatarUrl, '/media/a.png');
  });

  test('активная сессия без реестра переносится в список', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'messenger_token': 'legacy',
      'messenger_user_id': 7,
      'messenger_username': 'old',
      'messenger_nickname': 'Старый',
    });
    final session = Session();
    await session.load();

    expect(session.savedAccounts, hasLength(1));
    expect(session.savedAccounts.single.userId, 7);
    expect(session.isActiveAccount(session.savedAccounts.single), isTrue);
  });

  test('старые сохранённые токены удаляются при загрузке реестра', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'messenger_user_id': 7,
      'messenger_username': 'old',
      'messenger_nickname': 'Старый',
      'messenger_accounts':
          '[{"user_id":7,"username":"old","nickname":"Старый","base_url":"http://92.63.97.79:8000","token":"legacy"}]',
      'messenger_token': 'legacy-active',
    });
    final session = Session();
    await session.load();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('messenger_token'), isNull);
    expect(prefs.getString('messenger_accounts'), isNot(contains('"token"')));
    expect(session.savedAccounts.single.userId, 7);
  });

  test('аккаунты на разных серверах не смешиваются', () async {
    final session = Session();
    await session.load();
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );
    await session.setBaseUrl('http://10.0.0.2:8000');
    await session.saveLogin(
      _loginData(userId: 1, username: 'anna', nickname: 'Аня'),
    );

    expect(session.savedAccounts, hasLength(2));
    final prod = session.savedAccounts.firstWhere(
      (a) => a.baseUrl == Session.defaultBaseUrl,
    );
    expect(await session.switchAccount(prod.id), isTrue);
    expect(session.baseUrl, Session.defaultBaseUrl);
    expect(session.isActiveAccount(prod), isTrue);
  });
}

# Messenger — Mobile

Мессенджер (чаты, группы, каналы, избранное) на Flutter.
Один репозиторий: общий код в `lib/`, Android-часть в `android/`, iOS-часть в `ios/`.

## Разработка

```bash
flutter pub get
flutter run            # выбрать устройство/симулятор
```

- **Android Studio** — открывать корень проекта.
- **Xcode** — открывать папку `ios/` (Runner.xcworkspace).

## Готовые сборки

В репозитории лежат собранные бинарники:

- `messenger.apk` — Android, установить напрямую.
- `messenger.ipa` + `source.json` — iOS через SideStore/AltStore
  (источник: `https://raw.githubusercontent.com/andreyvol2005/Messenger-Mobile/main/source.json`).

## Обновление

Поднять версию в `pubspec.yaml` и запустить `./sync-repo.sh` —
он соберёт APK и IPA и запушит всё в этот репозиторий.

# Messenger — Mobile

Мессенджер на Flutter для Android и iOS: личные чаты, группы, каналы,
избранное, вложения, push-уведомления и автообновление Android.

Один репозиторий: общий код в `lib/`, Android-часть в `android/`,
iOS-часть в `ios/`.

## Разработка

```bash
flutter pub get
flutter run            # выбрать устройство/симулятор
```

- **Android Studio** — открывать корень проекта.
- **Xcode** — открывать папку `ios/` (`Runner.xcworkspace`).
- Сервер по умолчанию: `http://92.63.97.79:8000` (меняется в настройках
  приложения).

## Возможности

- **8 дизайнов**: классика, Midnight, Liquid Glass, бумага, брутализм,
  терминал, ретро-98 и «Воздух». У каждого — свои цвета, форма пузырей,
  фон переписки и параметры.
- **Настройки чатов**: светлая/тёмная тема (для дизайнов без фиксированной),
  обои чата и компактный список.
- **Масштаб интерфейса** 85–150 %: текст и элементы увеличиваются сразу
  и сохраняются на устройстве.
- **Push-уведомления** через Firebase Cloud Messaging (нужна настройка,
  см. ниже).
- **Автообновление Android**: приложение сравнивает свою версию с
  `pubspec.yaml` в GitHub, показывает кнопку «Обновить» внизу экрана,
  скачивает APK и открывает системный установщик.

## Готовые сборки

В репозитории лежат собранные бинарники:

- `messenger.apk` — Android, установить напрямую.
- `messenger.ipa` + `source.json` — iOS через SideStore/AltStore
  (источник: `https://raw.githubusercontent.com/MessengerCrossPlatform/Messenger-Mobile/main/source.json`).

Приложение само проверяет обновления Android по `pubspec.yaml`
и файлу `messenger.apk` в ветке `main`.

## Настройка push-уведомлений

Push-уведомления работают через Firebase Cloud Messaging. Без настройки
приложение запускается и работает как обычно, просто уведомлений не будет.

### 1. Firebase-проект

1. Создайте проект в [Firebase Console](https://console.firebase.google.com/).
2. Добавьте Android-приложение с package name `com.example.messenger`.
3. Добавьте iOS-приложение с bundle id `com.andrey.messenger`.
4. В настройках проекта создайте **сервисный аккаунт** и скачайте JSON
   (Project settings → Service accounts → Generate new private key).

### 2. Параметры клиента

Скопируйте `firebase.example.json` в `firebase.json` и заполните значения
из Firebase Console (Project settings → General → Your apps). Для Android
и iOS нужны **разные** `appId` и обычно разные API-ключи — они лежат
в настройках каждого приложения:

- `FIREBASE_ANDROID_APP_ID` / `FIREBASE_ANDROID_API_KEY` — приложение
  с package name `com.example.messenger`;
- `FIREBASE_IOS_APP_ID` / `FIREBASE_IOS_API_KEY` — приложение
  с bundle id `com.andrey.messenger`.

`FIREBASE_PROJECT_ID`, `FIREBASE_MESSAGING_SENDER_ID` и
`FIREBASE_STORAGE_BUCKET` общие для проекта.

```bash
cp firebase.example.json firebase.json
# отредактируйте firebase.json
```

`firebase.json` не коммитится: он содержит ключи проекта. Сборка сама
подхватит его, если файл существует:

```bash
flutter build apk --release --dart-define-from-file=firebase.json
flutter build ios --release --dart-define-from-file=firebase.json
```

### 3. Сервер

На сервере (там же, где FastAPI) задайте переменные окружения перед
запуском backend:

```bash
export FIREBASE_SERVICE_ACCOUNT_JSON=/path/to/service-account.json
# или JSON целиком:
# export FIREBASE_SERVICE_ACCOUNT_JSON='{"type":"service_account",...}'
export FIREBASE_PROJECT_ID=messenger-xxxxx   # необязательно
```

Backend сам получает OAuth2-токен сервисного аккаунта и отправляет
уведомления на `/api/push/devices` зарегистрированные устройства.

В репозитории `Messenger-Web` деплой уже настроен: GitHub Actions берёт
JSON из секрета `FIREBASE_SERVICE_ACCOUNT_JSON`, кладёт его в
`/root/firebase-service-account.json` и через systemd drop-in передаёт
путь сервису. Секрет задаётся один раз:

```bash
gh secret set FIREBASE_SERVICE_ACCOUNT_JSON \
  --repo MessengerCrossPlatform/Messenger-Web \
  < service-account.json
```

### 4. iOS

В проекте уже включена capability Push Notifications и добавлен
`ios/Runner/Runner.entitlements` с `aps-environment`. Но текущая сборка
подписана бесплатной Personal Team (`S3W2T7VSP8`): в таком профиле нет
`aps-environment`, поэтому iOS push не работают. Кроме того, IPA для
SideStore собирается с `--no-codesign`, а push требует подписи.

Для iOS нужен платный Apple Developer аккаунт: выберите его Team в Xcode,
убедитесь, что в профиле появился `aps-environment`, загрузите APNs-ключ
в Firebase (Project settings → Cloud Messaging) и соберите приложение
с подписью.

### 5. Проверка

1. Соберите и установите APK:
   `flutter build apk --release --dart-define-from-file=firebase.json`.
2. Войдите в аккаунт — приложение запросит разрешение на уведомления
   и отправит FCM-токен на сервер. Статус виден в настройках.
3. Отправьте сообщение с другого аккаунта: уведомление должно появиться
   в шторке Android.

Версии `firebase_core` и `firebase_messaging` закреплены в `pubspec.yaml`:
ветки 5.x/17.x требуют Firebase iOS SDK 13.2 и Xcode 26.2+, а текущая
сборка проверена на Xcode 26.0.1 с Firebase iOS SDK 12.19.3.

## Обновление версии

1. Поднимите версию в `pubspec.yaml` (`version: 1.1.1+4`).
2. Запустите `./sync-repo.sh` — он соберёт APK/IPA, обновит `source.json`
   и запушит всё в `MessengerCrossPlatform/Messenger-Mobile`.
3. Установленные приложения увидят новую версию и предложат «Обновить».

## Проверки

```bash
flutter analyze
flutter test
```

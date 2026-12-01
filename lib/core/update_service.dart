import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Проверка обновлений Android-приложения через GitHub.
///
/// Версия и APK лежат в репозитории Messenger-Mobile: sync-repo.sh обновляет
/// pubspec.yaml, кладёт свежий messenger.apk и source.json. Приложение читает
/// pubspec.yaml с raw.githubusercontent.com и сравнивает версию со своей.
class UpdateService extends ChangeNotifier {
  static const String repository = 'MessengerCrossPlatform/Messenger-Mobile';
  static const String branch = 'main';
  static const String _rawBase =
      'https://raw.githubusercontent.com/$repository/$branch';
  static const MethodChannel _channel = MethodChannel('messenger/updater');

  bool _checking = false;
  bool _downloading = false;
  bool _available = false;
  bool _dismissed = false;
  double _progress = 0;
  String? _error;
  String _localVersion = '';
  String _localBuild = '';
  String _remoteVersion = '';
  String _remoteBuild = '';
  DateTime? _lastCheck;

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get checking => _checking;
  bool get downloading => _downloading;
  bool get available => _available;
  bool get dismissed => _dismissed;
  double get progress => _progress;
  String? get error => _error;
  String get localVersion => _localVersion;
  String get localBuild => _localBuild;
  String get remoteVersion => _remoteVersion;

  String get localVersionText => _localVersion.isEmpty
      ? '…'
      : '$_localVersion${_localBuild.isEmpty ? '' : ' ($_localBuild)'}';

  String get remoteVersionText => _remoteVersion.isEmpty
      ? ''
      : '$_remoteVersion${_remoteBuild.isEmpty ? '' : ' ($_remoteBuild)'}';

  Future<void> loadLocalVersion() async {
    if (_localVersion.isNotEmpty) return;
    try {
      final info = await PackageInfo.fromPlatform();
      _localVersion = info.version;
      _localBuild = info.buildNumber;
      notifyListeners();
    } catch (_) {
      // На некоторых платформах PackageInfo может быть недоступен.
    }
  }

  Future<void> check({bool force = false}) async {
    if (!supported || _checking) return;
    final now = DateTime.now();
    if (!force &&
        _lastCheck != null &&
        now.difference(_lastCheck!) < const Duration(hours: 6)) {
      return;
    }

    await loadLocalVersion();
    _checking = true;
    _error = null;
    notifyListeners();

    try {
      final remote = await _fetchRemoteVersion();
      if (remote == null) {
        _error = 'Не удалось проверить обновления';
        return;
      }
      final isNewer = _isNewer(
        remote,
        _Version.parse(_localVersion, int.tryParse(_localBuild) ?? 0),
      );
      final changedVersion = _remoteVersion != remote.raw;
      _remoteVersion = remote.version;
      _remoteBuild = remote.build > 0 ? '${remote.build}' : '';
      _available = isNewer;
      if (isNewer && changedVersion) _dismissed = false;
      _lastCheck = now;
    } catch (_) {
      _error = 'Не удалось проверить обновления';
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<_Version?> _fetchRemoteVersion() async {
    final stamp = DateTime.now().millisecondsSinceEpoch;

    // Основной источник — pubspec.yaml: там есть и версия, и номер сборки.
    final pubspec = await _getText('$_rawBase/pubspec.yaml?$stamp');
    if (pubspec != null) {
      final match = RegExp(
        r'^\s*version:\s*([0-9]+(?:\.[0-9]+)*)(?:\+([0-9]+))?',
        multiLine: true,
      ).firstMatch(pubspec);
      if (match != null) {
        return _Version.parse(
          match.group(1) ?? '',
          int.tryParse(match.group(2) ?? '') ?? 0,
        );
      }
    }

    // Резерв — source.json для SideStore/AltStore.
    final source = await _getText('$_rawBase/source.json?$stamp');
    if (source != null) {
      try {
        final data = jsonDecode(source);
        if (data is Map && data['apps'] is List && (data['apps'] as List).isNotEmpty) {
          final app = (data['apps'] as List).first;
          if (app is Map && app['version'] is String) {
            return _Version.parse(app['version'] as String, 0);
          }
        }
      } catch (_) {
        // Ниже вернём null.
      }
    }
    return null;
  }

  Future<String?> _getText(String url) async {
    try {
      final response = await http
          .get(
            Uri.parse(url),
            headers: const {'Cache-Control': 'no-cache'},
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) return response.body;
    } catch (_) {
      // Сеть недоступна — попробуем другой источник.
    }
    return null;
  }

  bool _isNewer(_Version remote, _Version local) {
    if (remote.major != local.major) return remote.major > local.major;
    if (remote.minor != local.minor) return remote.minor > local.minor;
    if (remote.patch != local.patch) return remote.patch > local.patch;
    return remote.build > local.build;
  }

  void dismiss() {
    _dismissed = true;
    notifyListeners();
  }

  Future<void> downloadAndInstall() async {
    if (!supported || _downloading || !_available) return;
    _downloading = true;
    _progress = 0;
    _error = null;
    notifyListeners();

    // Android 8+ требует явное разрешение на установку APK из приложения.
    // Просим его до скачивания, чтобы не тратить трафик впустую.
    try {
      final allowed =
          await _channel.invokeMethod<bool>('canInstallPackages') ?? true;
      if (!allowed) {
        await _channel.invokeMethod<bool>('requestInstallPermission');
        _error = 'Разрешите установку из этого источника и нажмите «Обновить» ещё раз.';
        _downloading = false;
        notifyListeners();
        return;
      }
    } on MissingPluginException {
      // Не Android или канал недоступен — ниже установка всё равно не нужна.
    } on PlatformException {
      // Разрешение проверим ещё раз перед самой установкой.
    }

    final client = http.Client();
    IOSink? sink;
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/messenger-${_remoteVersion.replaceAll('.', '_')}.apk',
      );
      if (await file.exists()) {
        await file.delete();
      }

      final request = http.Request(
        'GET',
        Uri.parse('$_rawBase/messenger.apk?${DateTime.now().millisecondsSinceEpoch}'),
      );
      final response = await client.send(request).timeout(
            const Duration(seconds: 45),
          );
      if (response.statusCode != 200) {
        throw const HttpException('Не удалось скачать обновление');
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      sink = file.openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final next = (received / total).clamp(0.0, 1.0);
          if (next - _progress > 0.01 || next == 1) {
            _progress = next;
            notifyListeners();
          }
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      await _channel.invokeMethod<bool>('installApk', {'path': file.path});
    } on PlatformException catch (error) {
      if (error.code == 'permission_required') {
        _error = 'Разрешите установку из этого источника и повторите.';
      } else {
        _error = error.message ?? 'Не удалось запустить установку';
      }
    } on TimeoutException {
      _error = 'Скачивание заняло слишком много времени';
    } catch (_) {
      _error = 'Не удалось скачать или установить обновление';
    } finally {
      await sink?.close();
      client.close();
      _downloading = false;
      notifyListeners();
    }
  }
}

class _Version {
  final String raw;
  final String version;
  final int major;
  final int minor;
  final int patch;
  final int build;

  const _Version({
    required this.raw,
    required this.version,
    required this.major,
    required this.minor,
    required this.patch,
    required this.build,
  });

  static _Version parse(String text, int build) {
    final clean = text.trim().split('+').first;
    final parts = clean.split('.');
    int part(int index) =>
        index < parts.length ? int.tryParse(parts[index]) ?? 0 : 0;
    return _Version(
      raw: text.trim(),
      version: clean,
      major: part(0),
      minor: part(1),
      patch: part(2),
      build: build,
    );
  }
}

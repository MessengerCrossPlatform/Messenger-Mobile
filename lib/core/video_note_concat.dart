import 'package:flutter/services.dart';

/// Ошибка склейки фрагментов видеосообщения.
class VideoNoteConcatException implements Exception {
  final String message;

  const VideoNoteConcatException(this.message);

  @override
  String toString() => message;
}

/// Склейка нескольких фрагментов записи видеосообщения в один MP4.
///
/// Фрагменты появляются, когда пользователь ставит запись на паузу
/// (чтобы посмотреть предпросмотр) или продолжает запись после неё.
/// На Android используется MediaExtractor + MediaMuxer, на iOS —
/// AVMutableComposition + AVAssetExportSession (passthrough, без перекодирования).
class VideoNoteConcat {
  static const MethodChannel _channel = MethodChannel('messenger/video_tools');

  const VideoNoteConcat._();

  static Future<String> concat(List<String> inputs, String outputPath) async {
    if (inputs.isEmpty) {
      throw const VideoNoteConcatException('Нет фрагментов записи');
    }
    if (inputs.length == 1) return inputs.first;
    try {
      final result = await _channel.invokeMethod<String>('concatVideos', {
        'inputs': inputs,
        'output': outputPath,
      });
      if (result == null || result.isEmpty) {
        throw const VideoNoteConcatException('Не удалось склеить видео');
      }
      return result;
    } on MissingPluginException {
      throw const VideoNoteConcatException(
        'Склейка видео не поддерживается на этом устройстве',
      );
    } on PlatformException catch (error) {
      throw VideoNoteConcatException(
        error.message?.trim().isNotEmpty == true
            ? error.message!
            : 'Не удалось склеить видео',
      );
    }
  }
}

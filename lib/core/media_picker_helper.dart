import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import 'api_client.dart';

const int maxMediaUploadBytes = 500 * 1024 * 1024;

class MediaPickException implements Exception {
  final String message;
  const MediaPickException(this.message);
  @override
  String toString() => message;
}

class PickedVideo {
  final UploadData video;
  final UploadData thumbnail;
  const PickedVideo({required this.video, required this.thumbnail});
}

Future<PickedVideo?> pickVideoForUpload() async {
  XFile? picked;
  try {
    picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
  } catch (_) {
    throw const MediaPickException('Не удалось открыть галерею видео');
  }
  if (picked == null) return null;
  final length = await picked.length();
  if (length <= 0) throw const MediaPickException('Выбранный видеофайл пуст');
  if (length > maxMediaUploadBytes) {
    throw const MediaPickException('Видео не должно превышать 500 МБ');
  }
  final thumbnailBytes = await VideoThumbnail.thumbnailData(
    video: picked.path,
    imageFormat: ImageFormat.JPEG,
    maxWidth: 960,
    quality: 82,
  );
  if (thumbnailBytes == null || thumbnailBytes.isEmpty) {
    throw const MediaPickException('Не удалось создать превью видео');
  }
  final bytes = await picked.readAsBytes();
  final name = picked.name.trim().isEmpty ? 'video.mp4' : picked.name;
  return PickedVideo(
    video: UploadData(
      bytes: bytes,
      filename: name,
      mimeType: guessVideoMimeType(name),
    ),
    thumbnail: UploadData(
      bytes: thumbnailBytes,
      filename: 'preview.jpg',
      mimeType: 'image/jpeg',
    ),
  );
}

Future<UploadData?> pickMusicForUpload() async {
  FilePickerResult? result;
  try {
    result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
      withData: false,
    );
  } catch (_) {
    throw const MediaPickException('Не удалось открыть выбор файлов');
  }
  if (result == null || result.files.isEmpty) return null;
  final picked = result.files.single;
  if (picked.size <= 0) throw const MediaPickException('Выбранный аудиофайл пуст');
  if (picked.size > maxMediaUploadBytes) {
    throw const MediaPickException('Музыкальный файл не должен превышать 500 МБ');
  }
  final path = picked.path;
  if (path == null || path.isEmpty) {
    throw const MediaPickException('Не удалось получить выбранный файл');
  }
  final bytes = await File(path).readAsBytes();
  if (bytes.isEmpty) throw const MediaPickException('Выбранный аудиофайл пуст');
  final name = picked.name.trim().isEmpty ? 'audio' : picked.name;
  return UploadData(
    bytes: bytes,
    filename: name,
    mimeType: guessMusicMimeType(name),
  );
}

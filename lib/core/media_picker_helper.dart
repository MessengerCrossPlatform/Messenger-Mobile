import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_thumbnail_gdx_plus/video_thumbnail_gdx_plus.dart';

import 'api_client.dart';
import 'image_picker_helper.dart';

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

Future<PickedVideo?> pickVideoForUpload({ImageSource source = ImageSource.gallery}) async {
  XFile? picked;
  try {
    picked = await ImagePicker().pickVideo(source: source);
  } catch (_) {
    throw const MediaPickException('Не удалось открыть камеру или галерею видео');
  }
  if (picked == null) return null;
  return prepareVideoFile(File(picked.path), picked.name);
}

Future<PickedVideo> prepareVideoFile(File file, [String? originalName]) async {
  final length = await file.length();
  if (length <= 0) throw const MediaPickException('Выбранный видеофайл пуст');
  if (length > maxMediaUploadBytes) throw const MediaPickException('Видео не должно превышать 500 МБ');
  final thumbnailBytes = await VideoThumbnail.thumbnailData(
    video: file.path, imageFormat: ImageFormat.JPEG, maxWidth: 960, quality: 82,
  );
  if (thumbnailBytes == null || thumbnailBytes.isEmpty) throw const MediaPickException('Не удалось создать превью видео');
  final bytes = await file.readAsBytes();
  final name = (originalName ?? file.uri.pathSegments.last).trim().isEmpty
      ? 'video.mp4' : (originalName ?? file.uri.pathSegments.last);
  return PickedVideo(
    video: UploadData(bytes: bytes, filename: name, mimeType: guessVideoMimeType(name)),
    thumbnail: UploadData(bytes: thumbnailBytes, filename: 'preview.jpg', mimeType: 'image/jpeg'),
  );
}

Future<LocalImage> prepareGalleryImage(File file) async {
  final compressed = await FlutterImageCompress.compressWithFile(
    file.path, minWidth: 2400, minHeight: 2400, quality: 88, format: CompressFormat.jpeg,
  );
  if (compressed == null || compressed.isEmpty) throw const MediaPickException('Не удалось обработать изображение');
  if (compressed.length > 5 * 1024 * 1024) throw const MediaPickException('Изображение после сжатия больше 5 МБ');
  return LocalImage(
    path: file.path,
    upload: UploadData(bytes: compressed, filename: 'image.jpg', mimeType: 'image/jpeg'),
  );
}

Future<PickedVideo?> pickCameraVideoForUpload() => pickVideoForUpload(source: ImageSource.camera);

class LocalAttachment {
  final String type;
  final UploadData upload;
  final UploadData? thumbnail;
  final LocalImage? image;
  const LocalAttachment._({required this.type, required this.upload, this.thumbnail, this.image});
  factory LocalAttachment.fromImage(LocalImage image) => LocalAttachment._(type: 'image', upload: image.upload, image: image);
  factory LocalAttachment.fromVideo(PickedVideo video) => LocalAttachment._(type: 'video', upload: video.video, thumbnail: video.thumbnail);
  LocalAttachment withImageUpload(UploadData next) => LocalAttachment._(
    type: 'image', upload: next, image: LocalImage(upload: next),
  );
}

Future<UploadData?> pickMusicForUpload() async {
  PlatformFile? picked;
  try {
    picked = await FilePicker.pickFile(type: FileType.audio);
  } catch (_) {
    throw const MediaPickException('Не удалось открыть выбор файлов');
  }
  if (picked == null) return null;
  final size = await picked.length();
  if (size <= 0) throw const MediaPickException('Выбранный аудиофайл пуст');
  if (size > maxMediaUploadBytes) {
    throw const MediaPickException('Музыкальный файл не должен превышать 500 МБ');
  }
  final bytes = await picked.readAsBytes();
  if (bytes.isEmpty) throw const MediaPickException('Выбранный аудиофайл пуст');
  final name = picked.name.trim().isEmpty ? 'audio' : picked.name;
  return UploadData(
    bytes: bytes,
    filename: name,
    mimeType: guessMusicMimeType(name),
  );
}

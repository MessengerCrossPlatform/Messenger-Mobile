import 'package:image_picker/image_picker.dart';

import 'api_client.dart';
import 'utils.dart';

class ImagePickException implements Exception {
  final String message;

  const ImagePickException(this.message);

  @override
  String toString() => message;
}

/// Фото, выбранное для отправки, и его превью.
///
/// После редактора путь к временному файлу не нужен: превью строится прямо
/// из байтов, поэтому edited-фото хранит только [upload].
class LocalImage {
  final String? path;
  final UploadData upload;

  const LocalImage({this.path, required this.upload});

  LocalImage withUpload(UploadData next) => LocalImage(upload: next);
}

/// Открывает галерею и возвращает файл, готовый к загрузке.
///
/// Лимиты совпадают с серверными: 5 МБ для сообщений и аватарок, 10 МБ
/// для обоев. Фото предварительно сжимаются, чтобы не упираться в лимит.
Future<LocalImage?> pickCameraImageForUpload() async {
  try {
    final picked = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 88);
    if (picked == null) return null;
    return LocalImage(path: picked.path, upload: await _toUpload(picked, 5 * 1024 * 1024));
  } catch (_) {
    throw const ImagePickException('Не удалось сделать фотографию');
  }
}

Future<UploadData?> pickImageForUpload({
  int maxBytes = 5 * 1024 * 1024,
  double maxWidth = 2400,
  int quality = 88,
}) async {
  final picker = ImagePicker();
  XFile? picked;
  try {
    picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: maxWidth,
      imageQuality: quality,
    );
  } catch (_) {
    throw const ImagePickException('Не удалось открыть галерею');
  }
  if (picked == null) return null;

  return _toUpload(picked, maxBytes);
}

/// Выбор нескольких фото сразу. Системная галерея позволяет отметить
/// несколько снимков, а лишние сверх лимита отсекает вызывающий экран.
Future<List<LocalImage>> pickImagesForUpload({
  int maxBytes = 5 * 1024 * 1024,
  int limit = 10,
  double maxWidth = 2400,
  int quality = 88,
}) async {
  if (limit <= 0) return const <LocalImage>[];

  final picker = ImagePicker();
  List<XFile> picked;
  try {
    picked = await picker.pickMultiImage(
      maxWidth: maxWidth,
      imageQuality: quality,
      limit: limit,
    );
  } catch (_) {
    throw const ImagePickException('Не удалось открыть галерею');
  }
  if (picked.isEmpty) return const <LocalImage>[];

  final result = <LocalImage>[];
  for (final file in picked.take(limit)) {
    final upload = await _toUpload(file, maxBytes);
    result.add(LocalImage(path: file.path, upload: upload));
  }
  return result;
}

Future<UploadData> _toUpload(XFile picked, int maxBytes) async {
  final bytes = await picked.readAsBytes();
  if (bytes.isEmpty) {
    throw const ImagePickException('Выбранный файл пуст');
  }
  if (bytes.length > maxBytes) {
    throw ImagePickException(
      'Файл больше ${humanBytes(maxBytes)}. Выберите изображение поменьше.',
    );
  }

  final name = picked.name.trim().isEmpty ? 'image.jpg' : picked.name;
  return UploadData(
    bytes: bytes,
    filename: name,
    mimeType: picked.mimeType ?? guessMimeType(name),
  );
}

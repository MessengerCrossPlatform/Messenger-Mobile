import 'package:image_picker/image_picker.dart';

import 'api_client.dart';
import 'utils.dart';

class ImagePickException implements Exception {
  final String message;

  const ImagePickException(this.message);

  @override
  String toString() => message;
}

/// Открывает галерею и возвращает файл, готовый к загрузке.
///
/// Лимиты совпадают с серверными: 5 МБ для сообщений и аватарок, 10 МБ
/// для обоев. Фото предварительно сжимаются, чтобы не упираться в лимит.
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

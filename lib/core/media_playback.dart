/// Единая точка воспроизведения медиа в чате.
///
/// Одновременно звучит только одно голосовое или видеосообщение. Плееры
/// регистрируются здесь, поэтому запуск кружка ставит на паузу голосовое
/// и наоборот, даже если виджеты находятся в разных пузырях.
class MediaPlayback {
  static Object? _owner;
  static Future<void> Function()? _pause;

  /// Делает [owner] активным плеером и ставит на паузу предыдущий.
  static Future<void> request(
    Object owner,
    Future<void> Function() pause,
  ) async {
    if (_owner != null && !identical(_owner, owner)) {
      final previous = _pause;
      _owner = null;
      _pause = null;
      if (previous != null) {
        try {
          await previous();
        } catch (_) {
          // Предыдущий плеер мог уже освободить ресурсы
        }
      }
    }
    _owner = owner;
    _pause = pause;
  }

  /// Освобождает активную позицию, если её занимает [owner].
  static void release(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _pause = null;
  }
}

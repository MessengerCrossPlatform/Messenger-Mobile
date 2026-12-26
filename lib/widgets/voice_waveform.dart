import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_waveform/just_waveform.dart';
import 'package:path_provider/path_provider.dart';

/// Извлекает и кэширует реальные уровни громкости из аудиофайла на устройстве.
/// Серверу не нужно хранить дополнительные данные waveform.
class VoiceWaveformCache {
  VoiceWaveformCache._();

  static final Map<String, Future<List<double>>> _pending = {};

  static Future<List<double>> load(String url) {
    return _pending.putIfAbsent(url, () => _extract(url));
  }

  static Future<List<double>> _extract(String url) async {
    try {
      final directory = await getTemporaryDirectory();
      final key = url.hashCode.toUnsigned(32).toRadixString(16);
      final audioFile = File('${directory.path}/voice_wave_${key}.m4a');
      final waveformFile = File('${directory.path}/voice_wave_${key}.wave');

      if (!await audioFile.exists() || await audioFile.length() == 0) {
        final response = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 30));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return const <double>[];
        }
        await audioFile.writeAsBytes(response.bodyBytes, flush: true);
      }

      if (!await waveformFile.exists() || await waveformFile.length() == 0) {
        final result = await JustWaveform.extract(
          audioInFile: audioFile,
          waveOutFile: waveformFile,
          zoom: const WaveformZoom.pixelsPerSecond(20),
        ).lastWhere((progress) => progress.waveform != null);
        if (result.waveform == null) return const <double>[];
      }

      final waveform = await JustWaveform.parse(waveformFile);
      if (waveform.length <= 0) return const <double>[];

      final count = math.min(72, waveform.length);
      final scale = waveform.flags == 0 ? 32768.0 : 128.0;
      final values = <double>[];
      for (var index = 0; index < count; index++) {
        final first = (index * waveform.length / count).floor();
        final afterLast = math.min(
          waveform.length,
          ((index + 1) * waveform.length / count).ceil(),
        );
        var peak = 0;
        for (var pixel = first; pixel < afterLast; pixel++) {
          peak = math.max(
            peak,
            math.max(
              waveform.getPixelMin(pixel).abs(),
              waveform.getPixelMax(pixel).abs(),
            ),
          );
        }
        values.add((peak / scale).clamp(0.07, 1.0).toDouble());
      }
      return values;
    } catch (_) {
      return const <double>[];
    }
  }
}

/// Рисует компактную waveform с отдельными цветами до и после позиции плеера.
class VoiceWaveformBars extends StatelessWidget {
  final List<double> amplitudes;
  final double progress;
  final Color activeColor;
  final Color inactiveColor;

  const VoiceWaveformBars({
    super.key,
    required this.amplitudes,
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _VoiceWaveformPainter(
        amplitudes: amplitudes,
        progress: progress.clamp(0.0, 1.0).toDouble(),
        activeColor: activeColor,
        inactiveColor: inactiveColor,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _VoiceWaveformPainter extends CustomPainter {
  final List<double> amplitudes;
  final double progress;
  final Color activeColor;
  final Color inactiveColor;

  const _VoiceWaveformPainter({
    required this.amplitudes,
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const barWidth = 2.4;
    const gap = 1.8;
    final step = barWidth + gap;
    final count = math.max(1, (size.width / step).floor());
    final source = amplitudes.isEmpty ? const <double>[0.12] : amplitudes;
    final denominator = math.max(1, count - 1);

    for (var index = 0; index < count; index++) {
      final sourceIndex = (index / denominator * (source.length - 1)).round();
      final amplitude = source[sourceIndex].clamp(0.0, 1.0).toDouble();
      final height = math.max(3.0, size.height * amplitude);
      final left = index * step;
      final top = (size.height - height) / 2;
      final played = left + barWidth / 2 <= size.width * progress;
      final paint = Paint()
        ..color = played ? activeColor : inactiveColor
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWaveformPainter oldDelegate) {
    return !identical(oldDelegate.amplitudes, amplitudes) ||
        oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor;
  }
}

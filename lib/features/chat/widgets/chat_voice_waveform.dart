import 'dart:math' as math;

import 'package:flutter/material.dart';

class ChatVoiceWaveformPainter extends CustomPainter {
  ChatVoiceWaveformPainter.live({
    required Listenable waveformChanges,
    required List<double> Function() readSamples,
    required Color color,
  }) : _readLiveSamples = readSamples,
       _samples = const [],
       _progress = 1,
       _played = color,
       _upcoming = color,
       super(repaint: waveformChanges);

  const ChatVoiceWaveformPainter.playback({
    required List<double> samples,
    required double progress,
    required Color played,
    required Color upcoming,
  }) : _readLiveSamples = null,
       _samples = samples,
       _progress = progress,
       _played = played,
       _upcoming = upcoming;

  static const _liveSpacing = 4.0;
  static const _noiseFloor = .0005;
  static const _gain = 180.0;
  static final _logRange = math.log(1 + _gain);

  final List<double> Function()? _readLiveSamples;
  final List<double> _samples;
  final double _progress;
  final Color _played;
  final Color _upcoming;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = _readLiveSamples?.call() ?? _samples;
    if (size.isEmpty || samples.isEmpty) return;

    final live = _readLiveSamples != null;
    final step = live
        ? math.min(size.width, _liveSpacing)
        : size.width / samples.length;
    final first = live
        ? math.max(0, samples.length - (size.width / step).floor())
        : 0;
    final stroke = (step * .55).clamp(.5, 3.0);
    final center = size.height / 2;
    final maxHalfHeight = (center - stroke / 2).clamp(0.0, 15.0);
    final minHalfHeight = math.min(1.0, maxHalfHeight);
    final playedUntil = size.width * _progress;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;

    for (var index = first; index < samples.length; index++) {
      final x = (index - first + .5) * step;
      final halfHeight =
          minHalfHeight +
          (maxHalfHeight - minHalfHeight) * _displayLevel(samples[index]);
      paint.color = x <= playedUntil ? _played : _upcoming;
      canvas.drawLine(
        Offset(x, center - halfHeight),
        Offset(x, center + halfHeight),
        paint,
      );
    }
  }

  // Give quiet samples more visual range while leaving silence at the baseline.
  static double _displayLevel(double sample) {
    if (!sample.isFinite) return 0;
    final signal =
        (sample.abs().clamp(0.0, 1.0) - _noiseFloor) / (1 - _noiseFloor);
    return signal <= 0 ? 0 : math.log(1 + signal * _gain) / _logRange;
  }

  @override
  bool shouldRepaint(ChatVoiceWaveformPainter old) =>
      _readLiveSamples != old._readLiveSamples ||
      _samples != old._samples ||
      _progress != old._progress ||
      _played != old._played ||
      _upcoming != old._upcoming;
}

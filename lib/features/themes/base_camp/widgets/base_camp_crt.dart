import 'dart:ui' as ui;

import 'package:flutter/material.dart';

abstract final class BaseCampCrt {
  static const background = Color(0xFF09170D);
  static const phosphor = Color(0xFFA8D18D);
  static const highlight = Color(0xFFD0F4B5);
  static const inactive = Color(0xFF263B25);
  static const error = Color(0xFFD48D75);

  // Bound retained GPU resources even when the viewport is resized repeatedly.
  static final _scanlines = <Size, ui.Picture>{};

  static void scanlines(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final picture = _scanlines.putIfAbsent(size, () {
      final recorder = ui.PictureRecorder();
      final raster = Canvas(recorder)..clipRect(Offset.zero & size);
      final ink = Paint()..color = Colors.black.withValues(alpha: .23);
      for (var y = 0.0; y < size.height; y += 3) {
        raster.drawRect(Rect.fromLTWH(0, y, size.width, .7), ink);
      }
      return recorder.endRecording();
    });
    if (_scanlines.length > 8) {
      _scanlines.remove(_scanlines.keys.first)?.dispose();
    }
    canvas.drawPicture(picture);
  }

  static double reveal(int elapsed, int duration) =>
      (elapsed.clamp(0, duration) * 4 ~/ duration) / 4;

  static void trail(Canvas canvas, int elapsed, Rect? Function(int) bounds) {
    for (final (age, opacity) in [(120, .03), (80, .08), (40, .18)]) {
      if (elapsed < age) continue;
      final rect = bounds(elapsed - age);
      if (rect != null) {
        canvas.drawRect(
          rect,
          Paint()..color = phosphor.withValues(alpha: opacity),
        );
      }
    }
  }

  static void pixel(Canvas canvas, Rect rect, {Color core = phosphor}) {
    canvas.drawRect(
      rect.inflate(1),
      Paint()..color = phosphor.withValues(alpha: .12),
    );
    canvas.drawRect(rect, Paint()..color = core);
  }
}

class BaseCampCrtScanlines extends CustomPainter {
  const BaseCampCrtScanlines();

  @override
  void paint(Canvas canvas, Size size) => BaseCampCrt.scanlines(canvas, size);

  @override
  bool shouldRepaint(BaseCampCrtScanlines oldDelegate) => false;
}

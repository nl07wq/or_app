import 'dart:math' as math;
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

/// Bounds are supplied by the existing display so its housing stays outside
/// both the raster clip and scanlines.
class BaseCampBootCrt extends StatelessWidget {
  const BaseCampBootCrt({
    super.key,
    required this.elapsedMs,
    required this.child,
  });

  final int elapsedMs;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _BootRaster(elapsedMs),
      key: const ValueKey('base-camp-terminal-lcd-grid'),
      foregroundPainter: _BootScanlines(elapsedMs),
      child: ClipRect(clipper: _BootReveal(elapsedMs), child: child),
    ),
  );
}

Rect _bootRaster(Size size, int elapsed) {
  final u = ((elapsed - 100) / 180).clamp(0.0, 1.0);
  final e = 1 - math.pow(1 - u, 3);
  return Rect.fromCenter(
    center: size.center(Offset.zero),
    width: size.width * (.90 + .10 * e),
    height: size.height * (.008 + .992 * e),
  );
}

class _BootReveal extends CustomClipper<Rect> {
  const _BootReveal(this.elapsed);
  final int elapsed;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width,
    size.height * ((elapsed - 280) / 120).clamp(0, 1),
  );

  @override
  bool shouldReclip(_BootReveal oldClipper) => oldClipper.elapsed != elapsed;
}

class _BootRaster extends CustomPainter {
  const _BootRaster(this.elapsed);
  final int elapsed;

  @override
  void paint(Canvas canvas, Size size) {
    if (elapsed >= 400) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = BaseCampCrt.background,
    );
    final line = Rect.fromLTWH(
      (.05 * size.width).roundToDouble(),
      (size.height / 2).roundToDouble(),
      (.90 * size.width).roundToDouble(),
      math.max(1, (.008 * size.height).round()).toDouble(),
    );
    if (elapsed < 280) {
      final raster = _bootRaster(size, elapsed);
      final expansion =
          1 - math.pow(1 - ((elapsed - 100) / 180).clamp(0, 1), 3);
      final fade = elapsed < 100
          ? (elapsed / 60).clamp(0.0, 1.0)
          : (1 - expansion).toDouble();
      canvas.save();
      if (elapsed >= 100) {
        canvas.clipRect(raster);
        canvas.drawRect(
          raster,
          Paint()
            ..color = BaseCampCrt.phosphor.withValues(
              alpha: .10 + .08 * (1 - expansion),
            ),
        );
        BaseCampCrt.trail(
          canvas,
          elapsed,
          (past) => past < 100 ? line : _bootRaster(size, past).intersect(line),
        );
      }
      canvas.drawRect(
        line.expandVertically(2),
        Paint()..color = BaseCampCrt.phosphor.withValues(alpha: .20 * fade),
      );
      canvas.drawRect(
        line,
        Paint()..color = BaseCampCrt.highlight.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BootRaster oldDelegate) => elapsed != oldDelegate.elapsed;
}

class _BootScanlines extends CustomPainter {
  const _BootScanlines(this.elapsed);
  final int elapsed;

  @override
  void paint(Canvas canvas, Size size) {
    if (elapsed < 100) return;
    canvas.save();
    canvas.clipRect(
      elapsed < 280 ? _bootRaster(size, elapsed) : Offset.zero & size,
    );
    if (elapsed >= 280 && elapsed < 400) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = BaseCampCrt.phosphor.withValues(
            alpha: .10 * (400 - elapsed) / 120,
          ),
      );
    }
    BaseCampCrt.scanlines(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BootScanlines oldDelegate) =>
      elapsed != oldDelegate.elapsed;
}

extension on Rect {
  Rect expandVertically(double amount) =>
      Rect.fromLTRB(left, top - amount, right, bottom + amount);
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../base_camp_retro_theme.dart';

const _black = Color(0xff020c04);
const _ambient = Color(0xff163d1c);
const _green = Color(0xff80ef70);
const _peak = Color(0xffb6ffa1);
const _divider = Color(0xff357230);
const _inactive = Color(0xff123716);
const _sw = 356.0;
const _sh = 363.0;
const _crt = Rect.fromLTWH(0, 0, _sw, _sh);
const _mid = 181.0;
const _logs = [
  '> POWER ON',
  '> INITIALIZING DISPLAY',
  '> LOADING TERMINAL SHELL',
];
const _checks = ['DATABASE', 'STATUS', 'SYSTEM'];

double baseCampBootClock(int elapsedMs) {
  const times = [0, 300, 700, 950, 1550, 1850, 2500, 3250, 3550, 4000];
  const values = [0.0, 0.0, .16, .55, .95, 1.20, 2.05, 3.05, 3.40, 4.0];
  final t = elapsedMs.clamp(0, 4000);
  for (var i = 1; i < times.length; i++) {
    if (t == times[i]) return values[i];
    if (t < times[i]) {
      return values[i - 1] +
          (values[i] - values[i - 1]) *
              (t - times[i - 1]) /
              (times[i] - times[i - 1]);
    }
  }
  return 4;
}

double _ramp(double s, double a, double b) => ((s - a) / (b - a)).clamp(0, 1);

@immutable
class BaseCampBootFrame {
  const BaseCampBootFrame(
    this.elapsedMs, {
    this.databaseReady = false,
    this.statusReady = false,
    this.systemReady = false,
  });

  final int elapsedMs;
  final bool databaseReady, statusReady, systemReady;

  double get clock => baseCampBootClock(elapsedMs);
  bool get complete => clock >= 3.40 && systemReady;
  bool checkVisible(int row) => clock >= const [2.05, 2.32, 2.60][row];
  bool checkReady(int row) =>
      clock >= const [2.50, 2.80, 3.05][row] &&
      [databaseReady, statusReady, systemReady][row];

  String logPrefix(int row) {
    final age = clock - const [1.20, 1.48, 1.76][row];
    if (age < 0) return '';
    return _logs[row].substring(
      0,
      math.min(_logs[row].length, (age / .065).floor() * 3 + 3),
    );
  }

  bool blockOn(int index) =>
      complete || (((clock - 2.65) / .05).floor() - index) % 24 < 5;

  @override
  bool operator ==(Object other) =>
      other is BaseCampBootFrame &&
      other.elapsedMs == elapsedMs &&
      other.databaseReady == databaseReady &&
      other.statusReady == statusReady &&
      other.systemReady == systemReady;

  @override
  int get hashCode =>
      Object.hash(elapsedMs, databaseReady, statusReady, systemReady);
}

class BaseCampBootTerminal extends StatelessWidget {
  const BaseCampBootTerminal({
    super.key,
    required this.frame,
    required this.onSkip,
  });

  final ValueListenable<BaseCampBootFrame> frame;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const ValueKey('base-camp-boot'),
    color: const Color(0xff0f1511),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final scale = math.min(
            1.0,
            math.min(bounds.maxWidth / 420, bounds.maxHeight / 912),
          );
          return Center(
            child: SizedBox(
              width: 420 * scale,
              height: 912 * scale,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('base-camp-boot-housing'),
                        painter: _Housing(scale),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 32 * scale,
                    top: 300 * scale,
                    width: _sw * scale,
                    height: _sh * scale,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('base-camp-boot-crt'),
                        painter: _CrtPainter(frame, scale),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 30 * scale,
                    top: 678 * scale,
                    width: 8 * scale,
                    height: 8 * scale,
                    child: CustomPaint(painter: _PowerLed(frame)),
                  ),
                  Positioned.fill(
                    child: Semantics(
                      button: true,
                      label: 'Skip boot animation',
                      onTap: onSkip,
                      child: GestureDetector(
                        key: const ValueKey('base-camp-boot-skip'),
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: onSkip,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Retain laid out glyphs, including only the finite, specified log prefixes.
/// Pictures below cache the raster, mask and enclosure at reference size.
final _glyphs = <(String, double, Color), TextPainter>{};

void _text(
  Canvas canvas,
  String text,
  double x,
  double y,
  Color color, {
  bool large = false,
  bool right = false,
}) {
  if (text.isEmpty) return;
  final size = large ? 14.0 : 7.0;
  final tp = _glyphs.putIfAbsent(
    (text, size, color),
    () => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: baseCampPixelFontFamily,
          color: color,
          fontSize: size,
          height: 12 / 7,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(),
  );
  tp.paint(canvas, Offset((right ? x - tp.width : x).roundToDouble(), y));
}

ui.Picture _picture(void Function(Canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  return recorder.endRecording();
}

Paint _ink(Color color) => Paint()..color = color;

void _box(
  Canvas canvas,
  Rect rect,
  double radius,
  Color fill, [
  Color? edge,
  double width = 1,
]) {
  final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
  canvas.drawRRect(shape, _ink(fill));
  if (edge != null) {
    canvas.drawRRect(
      shape,
      _ink(edge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }
}

final _housing = _picture((canvas) {
  _box(
    canvas,
    const Rect.fromLTRB(14, 242, 406, 700),
    14,
    const Color(0xff6c8059),
    const Color(0xff303e2a),
    3,
  );
  for (final point in const [
    Offset(23, 251),
    Offset(397, 251),
    Offset(23, 691),
    Offset(397, 691),
  ]) {
    canvas.drawCircle(point, 2, _ink(const Color(0xff34452b)));
  }
  _box(
    canvas,
    const Rect.fromLTRB(30, 257, 390, 284),
    3,
    const Color(0xff283623),
  );
  _text(canvas, 'COMMAND TERMINAL', 39, 263, const Color(0xffcfdab5));
  _text(
    canvas,
    'BASE CAMP LINK',
    382,
    263,
    const Color(0xffcfdab5),
    right: true,
  );
  _box(
    canvas,
    const Rect.fromLTRB(29, 297, 391, 666),
    7,
    const Color(0xff050b05),
    const Color(0xff34432a),
    2,
  );
  _text(canvas, 'PWR', 45, 675, const Color(0xff212f1b));
  _text(
    canvas,
    'OR-BC / CT-01',
    390,
    675,
    const Color(0xff212f1b),
    right: true,
  );
});

class _Housing extends CustomPainter {
  const _Housing(this.scale);
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.drawPicture(_housing);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Housing oldDelegate) => oldDelegate.scale != scale;
}

class _PowerLed extends CustomPainter {
  _PowerLed(this.frame) : super(repaint: frame);
  final ValueListenable<BaseCampBootFrame> frame;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    canvas.drawOval(
      rect,
      _ink(frame.value.clock >= .03 ? _peak : const Color(0xff34452b)),
    );
    canvas.drawOval(
      rect,
      _ink(const Color(0xff293923))..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_PowerLed oldDelegate) => frame != oldDelegate.frame;
}

final _raster = _picture((canvas) {
  // With elliptical normalization, r is exactly the square of one minus
  // the squared radius. A radial shader interpolates the rounded 8-bit
  // channels at 257 stops, cached once at reference size.
  final colors = <Color>[];
  final stops = <double>[];
  for (var i = 0; i <= 256; i++) {
    final radius = i / 256;
    final factor = .55 * math.pow(1 - radius * radius, 2).toDouble();
    colors.add(Color.lerp(_black, _ambient, factor)!);
    stops.add(radius);
  }
  canvas.save();
  canvas.clipRect(_crt);
  canvas.translate(_sw / 2, _sh / 2);
  canvas.scale(_sw * .68, _sh * .76);
  canvas.drawRect(
    const Rect.fromLTRB(-1, -1, 1, 1),
    Paint()..shader = ui.Gradient.radial(Offset.zero, 1, colors, stops),
  );
  canvas.restore();
});

final _scanlines = _picture((canvas) {
  final ink = _ink(const Color(0x33000000))..isAntiAlias = false;
  for (var y = 0.0; y < _sh; y += 3) {
    canvas.drawRect(Rect.fromLTWH(0, y, _sw, 1), ink);
  }
});

final _screenClip = RRect.fromRectAndRadius(_crt, const Radius.circular(5));
const _lineHalo = MaskFilter.blur(BlurStyle.normal, 5);
final _glow = Paint()
  ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2)
  ..color = const Color(0x73000000)
  ..blendMode = BlendMode.plus;

class _CrtPainter extends CustomPainter {
  _CrtPainter(this.frame, this.scale) : super(repaint: frame);
  final ValueListenable<BaseCampBootFrame> frame;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame.value;
    final s = f.clock;
    canvas.save();
    canvas.scale(scale);
    canvas.clipRRect(_screenClip);
    canvas.drawRect(_crt, _ink(_black));
    if (s < .55) {
      final alpha = _ramp(s, 0, .16);
      if (alpha > 0) {
        final rect = Rect.fromLTWH(18, _mid - 1, _sw - 36, 3);
        final ink = _ink(_peak.withValues(alpha: alpha))
          ..blendMode = BlendMode.plus;
        canvas.drawRect(rect, ink..maskFilter = _lineHalo);
        canvas.drawRect(rect, ink..maskFilter = null);
      }
    } else if (s < .95) {
      final u = _ramp(s, .55, .95);
      final e = 1 - math.pow(1 - u, 3).toDouble();
      final height = math.max(2, (_sh * e).round()).toDouble();
      final top = ((_sh - height) / 2).floorToDouble();
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, top, _sw, height));
      canvas.drawPicture(_raster);
      canvas.restore();
      canvas.drawLine(
        const Offset(12, _mid),
        const Offset(_sw - 12, _mid),
        _ink(_peak.withValues(alpha: 1 - e))
          ..strokeWidth = 2
          ..blendMode = BlendMode.plus,
      );
    } else {
      canvas.drawPicture(_raster);
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, _sw, _sh * _ramp(s, .95, 1.20)));
      canvas.saveLayer(const Rect.fromLTWH(10, 11, 336, 329), _glow);
      _foreground(canvas, f, s);
      canvas.restore();
      _foreground(canvas, f, s);
      canvas.restore();
    }
    canvas.drawPicture(_scanlines);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CrtPainter oldDelegate) =>
      frame != oldDelegate.frame || scale != oldDelegate.scale;
}

void _foreground(Canvas canvas, BaseCampBootFrame frame, double s) {
  _text(canvas, 'OPERATION REBOOT', 15, 16, _green, large: true);
  _text(canvas, 'BASE CAMP / COMMAND TERMINAL', 15, 43, _green);
  canvas.drawLine(
    const Offset(15, 59),
    const Offset(_sw - 15, 59),
    _ink(_divider)..strokeWidth = 1,
  );
  for (var i = 0; i < _logs.length; i++) {
    _text(canvas, frame.logPrefix(i), 15, 70.0 + 15 * i, _green);
  }
  for (var i = 0; i < _checks.length; i++) {
    if (!frame.checkVisible(i)) continue;
    final y = 126.0 + 25 * i;
    final ready = frame.checkReady(i);
    canvas.drawRect(
      Rect.fromLTWH(16, y + 3, 7, 7),
      _ink(_green)..style = ready ? PaintingStyle.fill : PaintingStyle.stroke,
    );
    _text(canvas, _checks[i], 31, y, _green, large: true);
    _text(
      canvas,
      ready ? 'READY' : 'CHECKING',
      _sw - 16,
      y + 3,
      ready ? _peak : _green,
      right: true,
    );
  }
  if (s >= 1.90 && s < 3.40 && (s / .10).floor().isEven) {
    canvas.drawRect(const Rect.fromLTRB(15, 189, 21, 199), _ink(_peak));
  }
  if (s >= 2.65) {
    canvas.drawRect(
      const Rect.fromLTRB(15, 210, _sw - 15, 238),
      _ink(_divider)..style = PaintingStyle.stroke,
    );
    _text(canvas, 'BASE CAMP LINK', 23, 218, _green);
    _text(
      canvas,
      frame.complete ? 'LINKED' : 'LINKING...',
      _sw - 22,
      218,
      frame.complete ? _peak : _green,
      right: true,
    );
    for (var i = 0; i < 24; i++) {
      canvas.drawRect(
        Rect.fromLTWH(16.0 + 13 * i, 250, 10, 13),
        _ink(frame.blockOn(i) ? _green : _inactive),
      );
    }
  }
  if (frame.complete) {
    _text(canvas, 'SYSTEM READY', 15, 287, _peak, large: true);
    _text(canvas, 'BASE CAMP ONLINE', 15, 315, _green);
  }
}

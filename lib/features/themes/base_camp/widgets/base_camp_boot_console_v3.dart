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
const _housing = Color(0xff6c8059);
const _outline = Color(0xff303e2a);
const _surround = Color(0xff0f1511);
const _ink = Color(0xffcfdab5);
const _footer = Color(0xff212f1b);

double _ramp(int t, int start, int end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0);

const baseCampBootLogs = <(int, String)>[
  (0, 'ORLO_SYS::boot(0x00000001);'),
  (0, "[INIT] kernel.mount('/orlo/system');"),
  (0, '[INIT] display.mode = CRT_MONO;'),
  (0, '[INIT] memory.map(0x0000,0xFFFF);'),
  (0, '[LOAD] config / operation profile'),
  (0, ''),
  (1, '> DATABASE INITIALIZATION'),
  (0, "  db.open('record_archive');"),
  (0, '  db.index.sync();  checksum.verify();'),
  (2, '  database.state ............. READY'),
  (0, ''),
  (1, '> STATUS DATA INITIALIZATION'),
  (0, '  status.resolve(operation_date);'),
  (0, '  activity.bind();  nutrition.bind();'),
  (0, '  daily_state.restore(snapshot);'),
  (2, '  status.state ............... READY'),
  (0, ''),
  (1, '> SYSTEM / BASE CAMP'),
  (0, '  map.mount();  terminal.attach();'),
  (0, '  renderer.bind(BC_MAP,CT_01);'),
  (0, '  command.link(session_id);'),
  (2, '  system.state ............... READY'),
];

final _typing = _Typing();

class _Typing {
  _Typing() {
    var raw = 0;
    for (final (type, line) in baseCampBootLogs) {
      final delay = const [3, 7, 9][type];
      final content = [for (var i = 0; i < line.length; i++) raw += delay];
      final newline = raw += delay;
      raw += const [7, 45, 85][type];
      rows.add((content, newline, raw));
    }
    total = raw;
  }

  final rows = <(List<int>, int, int)>[];
  late final int total;
  double position(int elapsed) => (elapsed - 1295) * total / 2180;
}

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

  double get lineIntensity => _ramp(elapsedMs, 210, 490);
  double get rasterFraction {
    final u = 1 - _ramp(elapsedMs, 665, 1085);
    return 1 - u * u * u;
  }

  bool get complete => elapsedMs >= 3600 && systemReady;
  bool blockOn(int index) =>
      elapsedMs >= 3000 &&
      (complete || ((elapsedMs - 3000) ~/ 50 - index) % 24 < 5);

  String logPrefix(int row) {
    final raw = _typing.position(elapsedMs);
    final (events, _, _) = _typing.rows[row];
    var length = 0;
    while (length < events.length && events[length] <= raw) {
      length++;
    }
    final text = baseCampBootLogs[row].$2;
    final ready = switch (row) {
      9 => databaseReady,
      15 => statusReady,
      21 => systemReady,
      _ => true,
    };
    if (ready || length < text.length - 4) return text.substring(0, length);
    return text.substring(0, text.length - 5) +
        ('CHECKING').substring(
          0,
          length == text.length ? 8 : length - text.length + 5,
        );
  }

  (int, int)? get cursor {
    if (elapsedMs < 1295 || elapsedMs >= 3475) return null;
    final raw = _typing.position(elapsedMs);
    for (var i = 0; i < _typing.rows.length; i++) {
      final (_, newline, end) = _typing.rows[i];
      if (raw < newline) return (i, logPrefix(i).length);
      if (raw < end) {
        final pauseMs = (raw - newline) * 2180 / _typing.total;
        return i + 1 < _typing.rows.length && (pauseMs ~/ 100).isEven
            ? (i + 1, 0)
            : null;
      }
    }
    return null;
  }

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

@immutable
class BaseCampBootTargets {
  const BaseCampBootTargets({
    required this.appBar,
    required this.terminal,
    required this.map,
    required this.mapViewport,
    required this.soldier,
    this.terminalContent,
  });

  final Rect appBar, terminal, map, mapViewport, soldier;
  final Rect? terminalContent;

  Map<String, Object> get diagnostics => {
    for (final (label, rect) in [
      ('appBar', appBar),
      ('terminal', terminal),
      ('map', map),
      ('mapViewport', mapViewport),
      ('soldier', soldier),
      if (terminalContent case final rect?) ('terminalContent', rect),
    ])
      label: [rect.left, rect.top, rect.width, rect.height],
    'panelGap': map.top - terminal.bottom,
  };

  (Rect, Rect) shells(Rect housing, int elapsedMs) {
    final split =
        housing.top +
        housing.height * terminal.height / (terminal.height + map.height);
    final top = Rect.fromLTRB(housing.left, housing.top, housing.right, split);
    final bottom = Rect.fromLTRB(
      housing.left,
      split,
      housing.right,
      housing.bottom,
    );
    final u = _ramp(elapsedMs, 4000, 4300);
    final e = u * u * (3 - 2 * u);
    return (Rect.lerp(top, terminal, e)!, Rect.lerp(bottom, map, e)!);
  }

  @override
  bool operator ==(Object other) =>
      other is BaseCampBootTargets &&
      appBar == other.appBar &&
      terminal == other.terminal &&
      map == other.map &&
      mapViewport == other.mapViewport &&
      soldier == other.soldier &&
      terminalContent == other.terminalContent;

  @override
  int get hashCode =>
      Object.hash(appBar, terminal, map, mapViewport, soldier, terminalContent);
}

class BaseCampBootTerminal extends StatelessWidget {
  const BaseCampBootTerminal({
    super.key,
    required this.frame,
    required this.onSkip,
    this.targets,
  });

  final ValueListenable<BaseCampBootFrame> frame;
  final VoidCallback onSkip;
  final BaseCampBootTargets? targets;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final rect = Rect.fromLTRB(
          safe.left + 8,
          safe.top + 8,
          size.width - safe.right - 8,
          size.height - safe.bottom - 8,
        );
        final screen = Rect.fromLTRB(
          rect.left + 18,
          rect.top + 57,
          rect.right - 18,
          rect.bottom - 37,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(
              rect: rect,
              child: const SizedBox(key: ValueKey('base-camp-boot-housing')),
            ),
            Positioned.fromRect(
              rect: screen,
              child: const SizedBox(key: ValueKey('base-camp-boot-crt')),
            ),
            RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('base-camp-boot'),
                painter: _BootPainter(frame, rect, screen, targets),
              ),
            ),
            Semantics(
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
          ],
        );
      },
    );
  }
}

Paint _paint(Color color) => Paint()..color = color;

ui.Picture _picture(void Function(Canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  return recorder.endRecording();
}

RRect _rounded(Rect rect, double radius) =>
    RRect.fromRectAndRadius(rect, Radius.circular(radius));

void _box(
  Canvas canvas,
  Rect rect,
  double radius,
  Color fill, [
  Color? border,
  double width = 1,
]) {
  final shape = _rounded(rect, radius);
  canvas.drawRRect(shape, _paint(fill));
  if (border != null) {
    canvas.drawRRect(
      shape,
      _paint(border)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }
}

final _rasterColors = List.generate(257, (i) {
  final r = i / 256;
  final remaining = 1 - r * r;
  return Color.lerp(_black, _ambient, .55 * remaining * remaining)!;
});
final _rasterStops = List.generate(257, (i) => i / 256);

const _lineHalo = MaskFilter.blur(BlurStyle.normal, 5);
final _glow = Paint()
  ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2)
  ..color = const Color(0x73000000)
  ..blendMode = BlendMode.plus;

class _BootPainter extends CustomPainter {
  _BootPainter(this.frame, this.housing, this.screen, this.targets)
    : super(repaint: frame);

  final ValueListenable<BaseCampBootFrame> frame;
  final Rect housing, screen;
  final BaseCampBootTargets? targets;
  late final artwork = _BootArtwork(housing, screen);

  @override
  void paint(Canvas canvas, Size size) {
    final current = frame.value;
    final t = current.elapsedMs;
    final target = targets;
    if (target == null || t < 4000) {
      canvas.drawRect(Offset.zero & size, _paint(_surround));
      artwork.draw(canvas, current);
      return;
    }
    if (t >= 4550) return;
    final (upper, lower) = target.shells(housing, t);
    final u = _ramp(t, 4000, 4300);
    final e = u * u * (3 - 2 * u);
    final reveal = _ramp(t, 4100, 4550);

    // Punch apertures in the temporary layer. The already-laid-out navigator
    // underneath supplies every visible Dashboard pixel at its final position.
    final openings = Path();
    void open(Rect bounds, {Rect? moving, double radius = 0}) {
      final visible = Rect.fromLTWH(
        bounds.left,
        bounds.top,
        bounds.width,
        bounds.height * reveal,
      );
      if (!visible.isEmpty) {
        final aperture = Path()..addRRect(_rounded(bounds, radius));
        final mask = Path()..addRect(visible);
        var clip = Path.combine(PathOperation.intersect, aperture, mask);
        if (moving != null) {
          clip = Path.combine(
            PathOperation.intersect,
            clip,
            Path()..addRRect(_rounded(moving, radius)),
          );
        }
        openings.addPath(clip, Offset.zero);
      }
    }

    open(target.appBar);
    open(target.terminal, moving: upper, radius: 14);
    open(target.map, moving: lower, radius: 12);
    canvas.save();
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        openings,
      ),
    );
    canvas.drawRect(
      Offset.zero & size,
      _paint(Color.lerp(_surround, const Color(0xff11150f), e)!),
    );

    if (t == 4000) {
      // The first split frame is still one continuous frame, with no seam.
      artwork.draw(canvas, current);
    } else {
      // The two shells share a seam on departure. Keep the original border
      // across that seam while it separates, then let both frames close.
      _box(
        canvas,
        upper,
        14,
        Color.lerp(_housing, const Color(0xff2a3020), e)!,
        Color.lerp(_outline, const Color(0xff8d8968), e)!,
        3 - 1.6 * e,
      );
      _box(
        canvas,
        lower,
        14 - 2 * e,
        Color.lerp(_housing, const Color(0xff293022), e)!,
        Color.lerp(_outline, const Color(0xff888363), e)!,
        3 - 1.6 * e,
      );
      if (e < .15) {
        final seamFill = Path()
          ..addRect(
            Rect.fromLTRB(
              upper.left + 3,
              upper.bottom - 12,
              upper.right - 3,
              upper.bottom + 2,
            ),
          )
          ..addRect(
            Rect.fromLTRB(
              lower.left + 3,
              lower.top - 2,
              lower.right - 3,
              lower.top + 12,
            ),
          );
        canvas.drawPath(
          seamFill,
          _paint(_housing.withValues(alpha: 1 - e / .15)),
        );
      }
      final opacity = 1 - _ramp(t, 4000, 4200);
      if (opacity > 0) {
        final shells = Path()
          ..addRRect(_rounded(upper, 14))
          ..addRRect(_rounded(lower, 14 - 2 * e));
        canvas.save();
        canvas.clipPath(shells);
        canvas.saveLayer(
          housing,
          _paint(Colors.white.withValues(alpha: opacity)),
        );
        artwork.draw(canvas, current, exterior: false);
        canvas.restore();
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BootPainter oldDelegate) =>
      frame != oldDelegate.frame ||
      housing != oldDelegate.housing ||
      screen != oldDelegate.screen ||
      targets != oldDelegate.targets;
}

class _BootArtwork {
  _BootArtwork(this.housing, this.screen) {
    final unit = math.min(1.0, math.max(.1, (screen.height - 12) / 500));
    final width = screen.width - 28;
    const subtitle = 'O.R.L.O. BASE CAMP / COMMAND TERMINAL';
    final widest = [
      _label(subtitle, 9, _green, pixel: true).width,
      _label('OPERATION REBOOT', 17, _green, pixel: true).width,
      for (final (_, line) in baseCampBootLogs)
        _label(line.replaceFirst('READY', 'CHECKING'), 10, _green).width +
            _label('|', 10, _green).width,
    ].reduce(math.max);
    scale = math.min(unit, width / widest);
    gap = math.max(0, (screen.height - 500 * scale) / 5);
    final rect = Offset.zero & screen.size;
    raster = _picture((canvas) {
      canvas.clipRect(rect);
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.scale(rect.width * .68, rect.height * .76);
      canvas.drawRect(
        const Rect.fromLTRB(-1, -1, 1, 1),
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            1,
            _rasterColors,
            _rasterStops,
          ),
      );
    });
    scanlines = _picture((canvas) {
      final ink = _paint(const Color(0x33000000))..isAntiAlias = false;
      for (var y = 0.0; y < rect.height; y += 3) {
        canvas.drawRect(Rect.fromLTWH(0, y, rect.width, 1), ink);
      }
    });
    frame = _picture((canvas) {
      _box(canvas, housing, 14, _housing, _outline, 3);
      for (final corner in [
        housing.topLeft + const Offset(9, 9),
        housing.topRight + const Offset(-9, 9),
        housing.bottomLeft + const Offset(9, -9),
        housing.bottomRight + const Offset(-9, -9),
      ]) {
        canvas.drawCircle(corner, 2, _paint(const Color(0xff34452b)));
      }
      final plate = Rect.fromLTWH(
        housing.left + 16,
        housing.top + 14,
        housing.width - 32,
        30,
      );
      _box(canvas, plate, 3, const Color(0xff283623));
      final plateScale = math.min(1.0, (plate.width - 18) / 256);
      _text(
        canvas,
        'COMMAND TERMINAL',
        plate.left + 9,
        plate.top + 8,
        8 * plateScale,
        _ink,
      );
      _text(
        canvas,
        'BASE CAMP LINK',
        plate.right - 9,
        plate.top + 8,
        8 * plateScale,
        _ink,
        right: true,
      );
      _box(
        canvas,
        screen.inflate(3),
        7,
        const Color(0xff050b05),
        const Color(0xff34432a),
        2,
      );
      _text(canvas, 'PWR', housing.left + 37, housing.bottom - 24, 7, _footer);
      _text(
        canvas,
        'OR-BC / CT-01',
        housing.right - 16,
        housing.bottom - 24,
        7,
        _footer,
        right: true,
      );
    });
  }

  final Rect housing, screen;
  late final double scale, gap;
  late final ui.Picture raster, scanlines, frame;

  // Bounded across the finite headings, logs and result prefixes.
  final _glyphs = <(String, double, Color, bool), TextPainter>{};

  TextPainter _label(
    String text,
    double size,
    Color color, {
    bool pixel = false,
  }) {
    return _glyphs.putIfAbsent((text, size, color, pixel), () {
      if (_glyphs.length >= 1024) {
        _glyphs.remove(_glyphs.keys.first)?.dispose();
      }
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: size,
            height: 1.6,
            fontFamily: pixel ? baseCampPixelFontFamily : 'MPlus1Code',
            fontFamilyFallback: const ['monospace'],
            fontVariations: const [ui.FontVariation('wght', 550)],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    });
  }

  void _text(
    Canvas canvas,
    String text,
    double x,
    double y,
    double size,
    Color color, {
    bool right = false,
    bool pixel = true,
  }) {
    final painter = _label(text, size, color, pixel: pixel);
    painter.paint(canvas, Offset(right ? x - painter.width : x, y));
  }

  void draw(Canvas canvas, BaseCampBootFrame boot, {bool exterior = true}) {
    if (exterior) canvas.drawPicture(frame);
    final led = Rect.fromLTWH(housing.left + 22, housing.bottom - 23, 8, 8);
    canvas.drawOval(
      led,
      _paint(boot.elapsedMs >= 263 ? _peak : const Color(0xff34452b)),
    );
    canvas.drawOval(
      led,
      _paint(const Color(0xff293923))..style = PaintingStyle.stroke,
    );
    canvas.save();
    canvas.translate(screen.left, screen.top);
    final rect = Offset.zero & screen.size;
    canvas.clipRRect(_rounded(rect, 5));
    canvas.drawRect(rect, _paint(_black));
    final t = boot.elapsedMs;
    final center = rect.center.dy.floorToDouble();
    if (t < 665) {
      final alpha = boot.lineIntensity;
      if (alpha > 0) {
        final line = Rect.fromLTWH(18, center - 1, rect.width - 36, 3);
        final ink = _paint(_peak.withValues(alpha: alpha))
          ..blendMode = BlendMode.plus;
        canvas.drawRect(line, ink..maskFilter = _lineHalo);
        canvas.drawRect(line, ink..maskFilter = null);
      }
    } else if (t < 1085) {
      final e = boot.rasterFraction;
      final height = math.max(2.0, rect.height * e);
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(0, (rect.height - height) / 2, rect.width, height),
      );
      canvas.drawPicture(raster);
      canvas.restore();
      canvas.drawLine(
        Offset(12, center),
        Offset(rect.right - 12, center),
        _paint(_peak.withValues(alpha: 1 - e))
          ..strokeWidth = 2
          ..blendMode = BlendMode.plus,
      );
    } else {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(0, 0, rect.width, rect.height * _ramp(t, 1085, 1295)),
      );
      canvas.drawPicture(raster);
      final foreground = _picture((local) => _foreground(local, boot));
      canvas.saveLayer(rect.deflate(7), _glow);
      canvas.drawPicture(foreground);
      canvas.restore();
      canvas.drawPicture(foreground);
      foreground.dispose();
      canvas.restore();
    }
    canvas.drawPicture(scanlines);
    canvas.restore();
  }

  void _foreground(Canvas canvas, BaseCampBootFrame boot) {
    final width = screen.width;
    final headingY = 8 * scale + gap;
    final font = 10 * scale;
    final logY = headingY + 50 * scale + gap;
    final linkY = logY + 354 * scale + gap;
    final doneY = linkY + 43 * scale + gap;
    _text(canvas, 'OPERATION REBOOT', 14, headingY, 17 * scale, _green);
    _text(
      canvas,
      'O.R.L.O. BASE CAMP / COMMAND TERMINAL',
      14,
      headingY + 25 * scale,
      9 * scale,
      _green,
    );
    canvas.drawLine(
      Offset(14, headingY + 43 * scale),
      Offset(width - 14, headingY + 43 * scale),
      _paint(_divider),
    );
    for (var i = 0; i < baseCampBootLogs.length; i++) {
      final prefix = boot.logPrefix(i);
      if (prefix.isEmpty) continue;
      _text(
        canvas,
        prefix,
        14,
        logY + i * 16 * scale,
        font,
        baseCampBootLogs[i].$1 == 2 ? _peak : _green,
        pixel: false,
      );
    }
    if (boot.cursor case (final row, final column)) {
      final text = boot.logPrefix(row);
      final prefix = _label(
        text.substring(0, math.min(text.length, column)),
        font,
        _green,
        pixel: false,
      );
      final glyph = _label('|', font, _green, pixel: false);
      canvas.drawRect(
        Rect.fromLTWH(
          14 + prefix.width,
          logY + row * 16 * scale,
          math.max(1, glyph.width * .1),
          glyph.height,
        ),
        _paint(_peak),
      );
    }
    if (boot.elapsedMs >= 3000) {
      final link = Rect.fromLTWH(14, linkY, width - 28, 22 * scale);
      canvas.drawRect(link, _paint(_divider)..style = PaintingStyle.stroke);
      _text(canvas, 'BASE CAMP LINK', 20, linkY + 4 * scale, 9 * scale, _green);
      _text(
        canvas,
        boot.complete ? 'LINKED' : 'LINKING...',
        width - 20,
        linkY + 4 * scale,
        9 * scale,
        boot.complete ? _peak : _green,
        right: true,
      );
      final pitch = (width - 28) / 24;
      for (var i = 0; i < 24; i++) {
        canvas.drawRect(
          Rect.fromLTWH(
            14 + i * pitch,
            linkY + 27 * scale,
            pitch * .77,
            11 * scale,
          ),
          _paint(boot.blockOn(i) ? _green : _inactive),
        );
      }
    }
    if (boot.complete) {
      _text(canvas, 'SYSTEM READY', 14, doneY, 19 * scale, _peak);
      _text(
        canvas,
        'BASE CAMP ONLINE',
        14,
        doneY + 25 * scale,
        10 * scale,
        _green,
      );
    }
  }
}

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

  int _prefixLength(int row, double raw) {
    final (events, _, _) = _typing.rows[row];
    if (events.isEmpty || raw < events.first) return 0;
    if (raw >= events.last) return events.length;
    final delay = const [3, 7, 9][baseCampBootLogs[row].$1];
    return 1 + ((raw - events.first) / delay).floor();
  }

  bool _readyFor(int row) => switch (row) {
    9 => databaseReady,
    15 => statusReady,
    21 => systemReady,
    _ => true,
  };

  (bool, int) _visiblePrefix(int row, double raw) {
    final length = _prefixLength(row, raw);
    final full = baseCampBootLogs[row].$2.length;
    if (_readyFor(row) || length <= full - 5) return (true, length);
    return (false, length == full ? full + 3 : length);
  }

  String logPrefix(int row) {
    final (ready, length) = _visiblePrefix(row, _typing.position(elapsedMs));
    final text = baseCampBootLogs[row].$2;
    return (ready ? text : _pendingText(text)).substring(0, length);
  }

  static String _pendingText(String text) =>
      '${text.substring(0, text.length - 5)}CHECKING';

  int get expectedCharacterCount {
    final raw = _typing.position(elapsedMs);
    var count = 0;
    for (var row = 0; row < baseCampBootLogs.length; row++) {
      count += _prefixLength(row, raw);
    }
    return count;
  }

  int get visibleCharacterCount {
    final raw = _typing.position(elapsedMs);
    var count = 0;
    for (var row = 0; row < baseCampBootLogs.length; row++) {
      count += _visiblePrefix(row, raw).$2;
    }
    return count;
  }

  /// Continuous effects use elapsed time. Holds and discrete console events
  /// repaint only when their actual visible state changes.
  bool changesArtworkFrom(BaseCampBootFrame previous) {
    final t = elapsedMs;
    final before = previous.elapsedMs;
    if (t == before && this == previous) return false;
    if (t < 210 && before < 210 ||
        t >= 490 && t < 665 && before >= 490 && before < 665 ||
        t >= 4550 && before >= 4550) {
      return false;
    }
    if (t < 1295 || before < 1295 || t >= 4000 || before >= 4000) {
      return t != before || this != previous;
    }
    if (complete != previous.complete ||
        (t >= 3000) != (before >= 3000) ||
        t >= 3000 && !complete && (t - 3000) ~/ 50 != (before - 3000) ~/ 50 ||
        cursor != previous.cursor) {
      return true;
    }
    final raw = _typing.position(t);
    final oldRaw = _typing.position(before);
    for (var row = 0; row < baseCampBootLogs.length; row++) {
      if (_visiblePrefix(row, raw) != previous._visiblePrefix(row, oldRaw)) {
        return true;
      }
    }
    return false;
  }

  (int, int)? get cursor {
    if (elapsedMs < 1295 || elapsedMs >= 3475) return null;
    final raw = _typing.position(elapsedMs);
    for (var i = 0; i < _typing.rows.length; i++) {
      final (_, newline, end) = _typing.rows[i];
      if (raw < newline) return (i, _visiblePrefix(i, raw).$2);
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

class BaseCampBootTerminal extends StatefulWidget {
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
  State<BaseCampBootTerminal> createState() => _BaseCampBootTerminalState();
}

class _BaseCampBootTerminalState extends State<BaseCampBootTerminal> {
  _BootArtwork? _artwork;
  _BootPainter? _painter;

  @override
  void initState() {
    super.initState();
    widget.frame.addListener(_syncFrame);
  }

  @override
  void didUpdateWidget(BaseCampBootTerminal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frame != widget.frame) {
      oldWidget.frame.removeListener(_syncFrame);
      widget.frame.addListener(_syncFrame);
    }
  }

  void _syncFrame() => _painter?.syncFrame();

  @override
  void dispose() {
    widget.frame.removeListener(_syncFrame);
    _artwork?.dispose();
    super.dispose();
  }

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
        if (_artwork?.housing != rect || _artwork?.screen != screen) {
          _artwork?.dispose();
          _artwork = _BootArtwork(rect, screen);
        }
        _painter = _BootPainter(widget.frame, _artwork!, widget.targets);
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
                painter: _painter,
              ),
            ),
            Semantics(
              button: true,
              label: 'Skip boot animation',
              onTap: widget.onSkip,
              child: GestureDetector(
                key: const ValueKey('base-camp-boot-skip'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: widget.onSkip,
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
  _BootPainter(this.frame, this.artwork, this.targets)
    : super(repaint: artwork);

  void syncFrame() {
    final current = frame.value;
    if (current.changesArtworkFrom(artwork.lastPainted)) artwork.invalidate();
  }

  final ValueListenable<BaseCampBootFrame> frame;
  final BaseCampBootTargets? targets;
  final _BootArtwork artwork;
  Rect get housing => artwork.housing;

  @override
  void paint(Canvas canvas, Size size) {
    final current = frame.value;
    artwork.lastPainted = current;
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
    final cover = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    void open(Rect bounds, {Rect? moving, double radius = 0}) {
      var visible = Rect.fromLTWH(
        bounds.left,
        bounds.top,
        bounds.width,
        bounds.height * reveal,
      );
      if (moving != null) visible = visible.intersect(moving);
      visible = visible.intersect(Offset.zero & size);
      if (!visible.isEmpty) {
        cover.addRRect(
          RRect.fromRectAndCorners(
            visible,
            topLeft: Radius.circular(radius),
            topRight: Radius.circular(radius),
            bottomLeft: Radius.circular(reveal == 1 ? radius : 0),
            bottomRight: Radius.circular(reveal == 1 ? radius : 0),
          ),
        );
      }
    }

    open(target.appBar);
    open(target.terminal, moving: upper, radius: 14);
    open(target.map, moving: lower, radius: 12);
    canvas.save();
    canvas.clipPath(cover);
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
      artwork != oldDelegate.artwork ||
      targets != oldDelegate.targets;
}

class _BootArtwork extends ChangeNotifier {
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
    logLayouts = [
      for (var row = 0; row < baseCampBootLogs.length; row++)
        (_line(baseCampBootLogs[row].$2, row), _pendingLine(row)),
    ];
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

  _BootLine _line(String text, int row) => _BootLine(
    _label(text, 10 * scale, baseCampBootLogs[row].$1 == 2 ? _peak : _green),
    text.length,
  );

  _BootLine? _pendingLine(int row) => switch (row) {
    9 ||
    15 ||
    21 => _line(BaseCampBootFrame._pendingText(baseCampBootLogs[row].$2), row),
    _ => null,
  };

  late final List<(_BootLine, _BootLine?)> logLayouts;

  BaseCampBootFrame lastPainted = const BaseCampBootFrame(0);

  void invalidate() => notifyListeners();

  @override
  void dispose() {
    for (final painter in _glyphs.values) {
      painter.dispose();
    }
    _foregroundPicture?.dispose();
    for (final picture in [raster, scanlines, frame]) {
      picture.dispose();
    }
    super.dispose();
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
      final foreground = _foregroundPictureFor(boot);
      canvas.saveLayer(_foregroundBounds(boot), _glow);
      canvas.drawPicture(foreground);
      canvas.restore();
      canvas.drawPicture(foreground);
      canvas.restore();
    }
    canvas.drawPicture(scanlines);
    canvas.restore();
  }

  ui.Picture? _foregroundPicture;
  BaseCampBootFrame? _foregroundFrame;

  ui.Picture _foregroundPictureFor(BaseCampBootFrame boot) {
    final before = _foregroundFrame;
    final bothStabilizing =
        before != null &&
        before.elapsedMs >= 1085 &&
        before.elapsedMs < 1295 &&
        boot.elapsedMs >= 1085 &&
        boot.elapsedMs < 1295;
    if (before == null ||
        !bothStabilizing &&
            boot.changesArtworkFrom(before) &&
            (boot.elapsedMs < 4000 ||
                before.elapsedMs < 3600 ||
                boot.complete != before.complete)) {
      _foregroundPicture?.dispose();
      _foregroundPicture = _picture((canvas) => _foreground(canvas, boot));
      _foregroundFrame = boot;
    }
    return _foregroundPicture!;
  }

  Rect _foregroundBounds(BaseCampBootFrame boot) {
    final headingY = 8 * scale + gap;
    final logY = headingY + 50 * scale + gap;
    final linkY = logY + 354 * scale + gap;
    final raw = _typing.position(boot.elapsedMs);
    var bottom = headingY + 44 * scale;
    for (var row = 0; row < logLayouts.length; row++) {
      if (boot._prefixLength(row, raw) != 0) {
        bottom = logY + (row + 1) * 16 * scale;
      }
    }
    if (boot.cursor case (final row, _)) {
      bottom = math.max(bottom, logY + (row + 1) * 16 * scale);
    }
    if (boot.elapsedMs >= 3000) bottom = linkY + 38 * scale;
    if (boot.complete) bottom = linkY + 84 * scale + gap;
    return Rect.fromLTRB(
      7,
      math.max(7, headingY - 8),
      screen.width - 7,
      math.min(screen.height - 7, bottom + 8),
    );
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
    final raw = _typing.position(boot.elapsedMs);
    _BootLine layout(bool ready, int row) =>
        ready ? logLayouts[row].$1 : logLayouts[row].$2!;
    for (var i = 0; i < logLayouts.length; i++) {
      final (ready, length) = boot._visiblePrefix(i, raw);
      if (length == 0) continue;
      layout(ready, i).paint(canvas, Offset(14, logY + i * 16 * scale), length);
    }
    if (boot.cursor case (final row, final column)) {
      final (ready, _) = boot._visiblePrefix(row, raw);
      final advance = layout(ready, row).advances[column];
      final glyph = _label('|', font, _green, pixel: false);
      canvas.drawRect(
        Rect.fromLTWH(
          14 + advance,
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

/// The approved log uses left-to-right ASCII in the bundled monospaced face.
class _BootLine {
  _BootLine(this.painter, int length)
    : advances = [
        0,
        for (var i = 1; i < length; i++)
          painter.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx,
        if (length > 0) painter.width,
      ];

  final TextPainter painter;
  final List<double> advances;

  void paint(Canvas canvas, Offset origin, int count) {
    if (count == advances.length - 1) {
      painter.paint(canvas, origin);
      return;
    }
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        origin.dx - 2,
        origin.dy - 2,
        advances[count] + 2,
        painter.height + 4,
      ),
      doAntiAlias: false,
    );
    painter.paint(canvas, origin);
    canvas.restore();
  }
}

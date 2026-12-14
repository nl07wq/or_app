import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../command_center/models/daily_command_read_model.dart';
import '../base_camp_retro_theme.dart';

const _width = 360.0;
const _appBar = 47.0;
const _height = 588.0;
const _sweep = Duration(milliseconds: 400);
const _meter = Rect.fromLTWH(33, 145, 294, 124);
const _panel = Rect.fromLTWH(23, 108, 314, 493);
const _percentageLcd = Rect.fromLTWH(157, 203, 164, 61);
const _nameLcd = Rect.fromLTWH(27, 5, 128, 25);
const _stateLcd = Rect.fromLTWH(162, 5, 124, 25);
const _sectionInk = Color(0xff9ca88b);
const _digitScale = .86;
const _digitAdvance = 29.0;
const _required = ['STATUS', 'FOOD', 'ACTIVITY', 'BRIEF', 'DEBRIEF'];

class BaseCampExpandedProgress extends StatefulWidget {
  const BaseCampExpandedProgress({
    super.key,
    required this.requiredStates,
    required this.trainingState,
    required this.negative,
    required this.onShrink,
    required this.onRecord,
    required this.onCommand,
  }) : assert(requiredStates.length == 5);

  final List<DailyCommandModuleState> requiredStates;
  final DailyCommandModuleState trainingState;
  final bool negative;
  final VoidCallback onShrink;
  final ValueChanged<int> onRecord;
  final VoidCallback onCommand;

  @override
  State<BaseCampExpandedProgress> createState() =>
      _BaseCampExpandedProgressState();
}

class _BaseCampExpandedProgressState extends State<BaseCampExpandedProgress>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _meterClock = AnimationController(vsync: this, duration: _sweep);
  double _from = 0;
  double _target = 0;
  bool _initialized = false;
  bool _foreground = true;

  int get _count => widget.requiredStates
      .where((state) => state == DailyCommandModuleState.recorded)
      .length;
  double get _display => _from + (_target - _from) * _meterClock.value;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTarget();
  }

  @override
  void didUpdateWidget(BaseCampExpandedProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTarget();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (mounted) _syncTarget();
  }

  void _syncTarget() {
    final target = _count / 5;
    final visible =
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.of(context).accessibleNavigation;
    if (!visible || reduced || target == 0 && !_initialized) {
      _target = target;
      _from = target;
      _meterClock.value = 1;
    } else if (!_initialized || target != _target) {
      _from = _initialized ? _display : 0;
      _target = target;
      _meterClock.forward(from: 0);
    }
    _initialized = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _meterClock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.negative ? _Palette.dark : _Palette.light;
    final states = [...widget.requiredStates, widget.trainingState];
    return LayoutBuilder(
      builder: (context, bounds) {
        // Keep the reference proportions on phones and limit the width on
        // desktop. A short viewport scrolls the complete terminal.
        final width = math.min(bounds.maxWidth, 540.0);
        final scale = width / _width;
        return Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            key: const ValueKey('base-camp-expanded-progress-scroll'),
            child: SizedBox(
              width: width,
              child: Column(
                children: [
                  SizedBox(
                    height: _height * scale,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _TerminalPainter(
                                palette,
                                states,
                                _count,
                                scale,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: _meter.left * scale,
                          top: (_meter.top - _appBar) * scale,
                          width: _meter.width * scale,
                          height: _meter.height * scale,
                          child: RepaintBoundary(
                            child: CustomPaint(
                              key: const ValueKey('base-camp-expanded-meter'),
                              painter: BaseCampMeterPainter._(
                                palette,
                                scale,
                                _meterClock,
                                _from,
                                _target,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 37.5 * scale - 22,
                          top: (88.5 - _appBar) * scale - 22,
                          width: 44,
                          height: 44,
                          child: IconButton(
                            key: const ValueKey('base-camp-shrink-progress'),
                            tooltip: 'Shrink operation progress',
                            padding: EdgeInsets.zero,
                            onPressed: widget.onShrink,
                            icon: Icon(
                              Icons.close_fullscreen,
                              size: 19 * scale,
                              color: const Color(0xffe3e0c8),
                            ),
                          ),
                        ),
                        for (var i = 0; i < states.length; i++)
                          Positioned(
                            left: 34 * scale,
                            top: (_rowY(i) - _appBar) * scale,
                            width: 292 * scale,
                            height: 35 * scale,
                            child: Semantics(
                              button: true,
                              label:
                                  '${i == 5 ? 'TRAINING' : _required[i]}, ${_label(states[i])}',
                              onTap: () => widget.onRecord(i),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  key: ValueKey('base-camp-expanded-record-$i'),
                                  excludeFromSemantics: true,
                                  onTap: () => widget.onRecord(i),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          left: 34 * scale,
                          top: (107 - _appBar) * scale,
                          child: Semantics(
                            label: 'Formal record state, $_count of 5 complete',
                            child: const SizedBox(width: 1, height: 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(10 * scale, 0, 10 * scale, 10),
                    child: OutlinedButton(
                      onPressed: widget.onCommand,
                      child: const Text('COMMAND CENTER'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

double _rowY(int index) => index == 5 ? 549 : 305 + 43.0 * index;

String _label(DailyCommandModuleState state) => DailyCommandCompletionItem(
  label: '',
  state: state,
  missingRequirements: const [],
).displayState;

class _Palette {
  const _Palette(
    this.background,
    this.ink,
    this.muted,
    this.inactive,
    this.border,
  );

  final Color background, ink, muted, inactive, border;

  static const light = _Palette(
    Color(0xffbcc9a5),
    Color(0xff34452d),
    Color(0xff647653),
    Color(0xffa0b18f),
    Color(0xff879a77),
  );
  static const dark = _Palette(
    Color(0xff101a0e),
    Color(0xffb6d578),
    Color(0xff849b70),
    Color(0xff263923),
    Color(0xff526647),
  );
}

RRect _rounded(Rect rect, double radius) =>
    RRect.fromRectAndRadius(rect, Radius.circular(radius));

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width;

void _box(
  Canvas canvas,
  Rect rect,
  double radius,
  Color fill,
  Color line,
  double width,
) {
  final shape = _rounded(rect, radius);
  canvas.drawRRect(shape, Paint()..color = fill);
  canvas.drawRRect(shape, _stroke(line, width));
}

void _text(
  Canvas canvas,
  String text,
  double x,
  double baseline,
  double size,
  Color color, {
  TextAlign align = TextAlign.left,
  double? fit,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: baseCampPixelFontFamily,
        fontSize: size,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final scale = fit == null || painter.width <= fit ? 1.0 : fit / painter.width;
  final offset = switch (align) {
    TextAlign.right => painter.width,
    TextAlign.center => painter.width / 2,
    _ => 0.0,
  };
  canvas.save();
  canvas.translate(x - offset * scale, baseline);
  canvas.scale(scale, 1);
  painter.paint(
    canvas,
    Offset(
      0,
      -painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    ),
  );
  canvas.restore();
  painter.dispose();
}

@visibleForTesting
class BaseCampGaugeGeometry {
  // The zero glyph otherwise overlaps the panel edge by a fraction of a pixel.
  // All instrument elements share this translation in reference space.
  static const horizontalClearance = .5;
  static const segmentCount = 50;

  static Offset center(double u) {
    final v = 1 - u;
    return Offset(44 + 272 * u, 248 - 83 * (1 - v * v * v));
  }

  static Offset offset(double u, double distance) {
    final v = 1 - u;
    final dy = -249 * v * v;
    final length = math.sqrt(272 * 272 + dy * dy);
    return center(u) + Offset(dy / length, -272 / length) * distance;
  }

  static final guide = List<Offset>.unmodifiable(
    List.generate(101, (i) => offset(i / 100, 12)),
  );

  static final marks = List.unmodifiable(
    List.generate(6, (i) {
      final u = i / 5;
      return (
        label: offset(u, 25),
        tickStart: offset(u, -8),
        tickEnd: offset(u, -16),
      );
    }),
  );

  static final segments = List.unmodifiable(
    List.generate(
      segmentCount,
      (i) => (center(i / segmentCount), center((i + .72) / segmentCount)),
    ),
  );
}

final _guide = Path()..addPolygon(BaseCampGaugeGeometry.guide, false);

final _lcdGrids = <Size, Path>{};

void _paintLcd(
  Canvas canvas,
  Rect rect,
  _Palette palette, {
  required Color border,
  required double strokeWidth,
}) {
  final shape = _rounded(rect, 2);
  canvas.drawRRect(shape, Paint()..color = palette.background);
  final path = _lcdGrids.putIfAbsent(rect.size, () {
    final path = Path();
    for (var x = 4.0; x < rect.width; x += 4) {
      path
        ..moveTo(x, 0)
        ..lineTo(x, rect.height);
    }
    for (var y = 4.0; y < rect.height; y += 4) {
      path
        ..moveTo(0, y)
        ..lineTo(rect.width, y);
    }
    return path;
  });
  canvas.save();
  canvas.clipRRect(shape);
  canvas.translate(rect.left, rect.top);
  canvas.drawPath(path, _stroke(palette.ink.withValues(alpha: .13), .35));
  canvas.restore();
  canvas.drawRRect(shape, _stroke(border, strokeWidth));
}

final _instrument = _recordInstrument();

ui.Picture _recordInstrument() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  _box(
    canvas,
    const Rect.fromLTWH(10, 57, 340, 568),
    12,
    const Color(0xff292f20),
    const Color(0xff858d68),
    2,
  );
  canvas.drawRRect(
    _rounded(const Rect.fromLTWH(15, 62, 330, 558), 9),
    _stroke(const Color(0xff626c4d), 1),
  );
  for (final point in const [
    Offset(21, 69),
    Offset(339, 69),
    Offset(21, 613),
    Offset(339, 613),
  ]) {
    canvas.drawCircle(point, 2, Paint()..color = const Color(0xff9ba482));
  }
  _text(
    canvas,
    'OPERATION PROGRESS',
    25,
    93,
    17,
    const Color(0xffe3e0c8),
    fit: 277,
  );
  _box(canvas, _panel, 5, const Color(0xff191f15), const Color(0xff48513c), 1);
  _box(
    canvas,
    const Rect.fromLTWH(152, 198, 174, 71),
    4,
    const Color(0xff0c120a),
    const Color(0xff657251),
    2,
  );
  _text(canvas, 'FORMAL RECORD STATE', 34, 128, 10, _sectionInk);
  _text(canvas, 'DAILY RECORD PROGRESS', 34, 282, 10, _sectionInk);
  _text(canvas, 'OPTIONAL RECORD', 34, 542, 9, _sectionInk);
  final divider = _stroke(const Color(0xff536047), 1);
  for (final y in const [294.0, 526.0]) {
    canvas.drawLine(Offset(34, y), Offset(326, y), divider);
  }
  for (var i = 0; i < 6; i++) {
    _box(
      canvas,
      Rect.fromLTWH(34, _rowY(i), 292, 35),
      3,
      const Color(0xff2b3424),
      const Color(0xff535f46),
      1,
    );
  }
  canvas.save();
  canvas.translate(BaseCampGaugeGeometry.horizontalClearance, 0);
  canvas.drawPath(_guide, _stroke(const Color(0xff788766), .8));
  final tick = _stroke(const Color(0xff899777), 1.2);
  for (var j = 0; j < BaseCampGaugeGeometry.marks.length; j++) {
    final mark = BaseCampGaugeGeometry.marks[j];
    canvas.drawLine(mark.tickStart, mark.tickEnd, tick);
    final text = '${j * 20}';
    // Measured ink bounds from Press Start 2P's glyf table: digits here span
    // y=125..1000 of 1000 units per em. A leading 1 has a 125-unit left
    // bearing; the last glyph ends 125 units before the advance. TextPainter
    // exposes line/selection metrics, not these ink bounds.
    final leftBearing = j == 5 ? 1.25 : 0.0;
    final right = text.length * 10 - 1.25;
    _text(
      canvas,
      text,
      mark.label.dx - (leftBearing + right) / 2,
      mark.label.dy + 5.625,
      10,
      const Color(0xffc1c9ae),
    );
  }
  canvas.restore();
  return recorder.endRecording();
}

class _TerminalPainter extends CustomPainter {
  const _TerminalPainter(this.p, this.states, this.count, this.scale);
  final _Palette p;
  final List<DailyCommandModuleState> states;
  final int count;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.translate(0, -_appBar);
    canvas.drawPicture(_instrument);
    _paintLcd(canvas, _percentageLcd, p, border: p.border, strokeWidth: .7);
    _text(canvas, 'PROGRESS', 165, 215, 8, p.muted);
    _text(canvas, '$count/5', 311, 215, 10, p.ink, align: TextAlign.right);
    _text(canvas, '%', 276, 254, 19, p.ink);
    final ledRim = _stroke(const Color(0xff687d51), 2);
    for (var i = 0; i < states.length; i++) {
      canvas.save();
      canvas.translate(34, _rowY(i));
      final complete = states[i] == DailyCommandModuleState.recorded;
      const led = Offset(14, 17.5);
      canvas.drawCircle(
        led,
        6,
        Paint()
          ..color = complete
              ? const Color(0xffa8d45a)
              : const Color(0xff192315),
      );
      canvas.drawCircle(led, 6, ledRim);
      if (complete) {
        canvas.drawCircle(led, 2.2, Paint()..color = const Color(0xffd6eba4));
      }
      for (final window in const [_nameLcd, _stateLcd]) {
        _paintLcd(
          canvas,
          window,
          p,
          border: const Color(0xff10160d),
          strokeWidth: 2,
        );
      }
      _text(
        canvas,
        i == 5 ? 'TRAINING' : _required[i],
        34,
        22,
        13,
        p.ink,
        fit: 114,
      );
      _text(
        canvas,
        _label(states[i]),
        224,
        22,
        12,
        p.ink,
        fit: 114,
        align: TextAlign.center,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TerminalPainter oldDelegate) =>
      p != oldDelegate.p ||
      scale != oldDelegate.scale ||
      count != oldDelegate.count ||
      !listEquals(states, oldDelegate.states);
}

final _digitSegments = [
  const Rect.fromLTWH(3, 0, 18, 4),
  const Rect.fromLTWH(20, 3, 4, 17),
  const Rect.fromLTWH(20, 23, 4, 17),
  const Rect.fromLTWH(3, 40, 18, 4),
  const Rect.fromLTWH(0, 23, 4, 17),
  const Rect.fromLTWH(0, 3, 4, 17),
  const Rect.fromLTWH(3, 20, 18, 4),
].map((rect) => _rounded(rect, .7)).toList(growable: false);

const _masks = [
  'abcdef',
  'bc',
  'abdeg',
  'abcdg',
  'bcfg',
  'acdfg',
  'acdefg',
  'abc',
  'abcdefg',
  'abcdfg',
];
final _digitShear = math.tan(-7 * math.pi / 180);
final _skew = Matrix4.identity()..setEntry(0, 1, _digitShear);

double _digitLeft(int length) {
  // The visible group includes lit and unlit segments. Measure the sheared
  // rounded rectangles so centering also accounts for glyph skew.
  final x1 = _digitSegments
      .map((segment) => segment.left + segment.bottom * _digitShear)
      .reduce(math.min);
  final x2 = _digitSegments
      .map((segment) => segment.right + segment.top * _digitShear)
      .reduce(math.max);
  // Rounding pulls the two sheared extrema inward by equal amounts.
  return (167 + 269) / 2 -
      (_digitScale * (x1 + x2) + (length - 1) * _digitAdvance) / 2;
}

final _digitOrigins = List.generate(3, (i) => _digitLeft(i + 1));

({int segments, int percentage}) baseCampMeterReading(double progress) => (
  segments: (progress.clamp(0, 1) * BaseCampGaugeGeometry.segmentCount + 1e-9)
      .floor(),
  percentage: (progress.clamp(0, 1) * 100 + 1e-9).floor(),
);

@visibleForTesting
class BaseCampMeterPainter extends CustomPainter {
  BaseCampMeterPainter._(
    this._palette,
    this.scale,
    this.clock,
    this.from,
    this.target,
  ) : super(repaint: clock);
  final _Palette _palette;
  final double scale;
  final Animation<double> clock;
  final double from, target;

  @visibleForTesting
  ({int segments, int percentage}) get reading => baseCampMeterReading(
    clock.isCompleted ? target : from + (target - from) * clock.value,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final value = reading;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    canvas.translate(-_meter.left, -_meter.top);
    canvas.save();
    canvas.translate(BaseCampGaugeGeometry.horizontalClearance, 0);
    final active = _stroke(const Color(0xffb6d578), 10)
      ..strokeCap = StrokeCap.butt;
    final inactive = _stroke(const Color(0xff35442c), 10)
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < BaseCampGaugeGeometry.segments.length; i++) {
      final (a, b) = BaseCampGaugeGeometry.segments[i];
      canvas.drawLine(a, b, i < value.segments ? active : inactive);
    }
    canvas.restore();
    final digits = value.percentage.toString();
    final base = _digitOrigins[digits.length - 1];
    final on = Paint()..color = _palette.ink;
    final off = Paint()..color = _palette.inactive;
    for (var i = 0; i < digits.length; i++) {
      final mask = _masks[int.parse(digits[i])];
      canvas.save();
      canvas.translate(base + i * _digitAdvance, 220);
      canvas.scale(_digitScale);
      canvas.transform(_skew.storage);
      for (var j = 0; j < _digitSegments.length; j++) {
        canvas.drawRRect(
          _digitSegments[j],
          mask.contains('abcdefg'[j]) ? on : off,
        );
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BaseCampMeterPainter oldDelegate) =>
      _palette != oldDelegate._palette ||
      scale != oldDelegate.scale ||
      from != oldDelegate.from ||
      target != oldDelegate.target;
}

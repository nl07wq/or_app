import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../command_center/models/daily_command_read_model.dart';
import 'base_camp_access_key.dart';
import 'base_camp_expanded_terminal.dart';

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
    this.lamps,
    required this.negative,
    required this.onShrink,
    required this.onRecord,
    required this.onCommand,
  }) : assert(requiredStates.length == 5);

  final List<DailyCommandModuleState> requiredStates;
  final DailyCommandModuleState trainingState;
  final List<({bool active, bool partial})>? lamps;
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
    final palette = widget.negative
        ? BaseCampInstrumentPalette.dark
        : BaseCampInstrumentPalette.light;
    final states = [...widget.requiredStates, widget.trainingState];
    return BaseCampExpandedViewport(
      scrollKey: const ValueKey('base-camp-expanded-progress-scroll'),
      builder: (scale) => Column(
        children: [
          SizedBox(
            height: _height * scale,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _TerminalPainter(palette, states, scale),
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
                        scale,
                        _meterClock,
                        _count,
                        _from,
                        _target,
                      ),
                    ),
                  ),
                ),
                BaseCampTerminalShrink(
                  scale: scale,
                  tooltip: 'Shrink operation progress',
                  label: 'base-camp-shrink-progress',
                  onPressed: widget.onShrink,
                ),
                for (var i = 0; i < states.length; i++)
                  Positioned(
                    left: 42 * scale,
                    top: (_rowY(i) + 11.5 - _appBar) * scale,
                    width: 12 * scale,
                    height: 12 * scale,
                    child: IgnorePointer(
                      child: FittedBox(
                        child: BaseCampInstrumentPilotLamp(
                          key: ValueKey('base-camp-expanded-lamp-$i'),
                          active:
                              widget.lamps?[i].active ??
                              (states[i] == DailyCommandModuleState.recorded),
                          partial: widget.lamps?[i].partial ?? false,
                        ),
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
            child: BaseCampAccessKey(
              label: 'COMMAND CENTER',
              width: 176,
              onPressed: widget.onCommand,
            ),
          ),
        ],
      ),
    );
  }
}

double _rowY(int index) => index == 5 ? 549 : 305 + 43.0 * index;

String _label(DailyCommandModuleState state) => DailyCommandCompletionItem(
  label: '',
  state: state,
  missingRequirements: const [],
).displayState;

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

final _instrument = _recordInstrument();

ui.Picture _recordInstrument() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  instrumentBox(
    canvas,
    const Rect.fromLTWH(10, 57, 340, 568),
    12,
    const Color(0xff292f20),
    const Color(0xff858d68),
    2,
  );
  canvas.drawRRect(
    instrumentRounded(const Rect.fromLTWH(15, 62, 330, 558), 9),
    instrumentStroke(const Color(0xff626c4d), 1),
  );
  for (final point in const [
    Offset(21, 69),
    Offset(339, 69),
    Offset(21, 613),
    Offset(339, 613),
  ]) {
    canvas.drawCircle(point, 2, Paint()..color = const Color(0xff9ba482));
  }
  _progressPixelText(
    canvas,
    'OPERATION PROGRESS',
    25,
    93,
    17,
    const Color(0xffe3e0c8),
    fit: 277,
  );
  instrumentBox(
    canvas,
    _panel,
    5,
    const Color(0xff191f15),
    const Color(0xff48513c),
    1,
  );
  instrumentBox(
    canvas,
    const Rect.fromLTWH(152, 198, 174, 71),
    4,
    const Color(0xff0c120a),
    const Color(0xff657251),
    2,
  );
  _progressPixelText(canvas, 'FORMAL RECORD STATE', 34, 128, 10, _sectionInk);
  _progressPixelText(canvas, 'DAILY RECORD PROGRESS', 34, 282, 10, _sectionInk);
  _progressPixelText(canvas, 'OPTIONAL RECORD', 34, 542, 9, _sectionInk);
  final divider = instrumentStroke(const Color(0xff536047), 1);
  for (final y in const [294.0, 526.0]) {
    canvas.drawLine(Offset(34, y), Offset(326, y), divider);
  }
  for (var i = 0; i < 6; i++) {
    instrumentBox(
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
  canvas.drawPath(_guide, instrumentStroke(const Color(0xff788766), .8));
  final tick = instrumentStroke(const Color(0xff899777), 1.2);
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
    _progressPixelText(
      canvas,
      text,
      mark.label.dx - (leftBearing + right) / 2,
      mark.label.dy + 5.625,
      10,
      const Color(0xffc1c9ae),
      display: true,
    );
  }
  canvas.restore();
  return recorder.endRecording();
}

class _TerminalPainter extends CustomPainter {
  const _TerminalPainter(this.p, this.states, this.scale);
  final BaseCampInstrumentPalette p;
  final List<DailyCommandModuleState> states;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.translate(0, -_appBar);
    canvas.drawPicture(_instrument);
    for (var i = 0; i < states.length; i++) {
      canvas.save();
      canvas.translate(34, _rowY(i));
      for (final window in const [_nameLcd, _stateLcd]) {
        paintInstrumentLcd(
          canvas,
          window,
          p,
          border: const Color(0xff10160d),
          strokeWidth: 2,
        );
      }
      _progressPixelText(
        canvas,
        i == 5 ? 'TRAINING' : _required[i],
        34,
        22,
        13,
        p.ink,
        fit: 114,
      );
      _progressPixelText(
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
      !listEquals(states, oldDelegate.states);
}

final _digitShear = math.tan(-7 * math.pi / 180);
final _skew = Matrix4.identity()..setEntry(0, 1, _digitShear);

double _digitLeft(int length) {
  // The visible group includes lit and unlit segments. Measure the sheared
  // rounded rectangles so centering also accounts for glyph skew.
  final x1 = instrumentDigitSegments
      .map((segment) => segment.left + segment.bottom * _digitShear)
      .reduce(math.min);
  final x2 = instrumentDigitSegments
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

const _progressStops = [
  Color(0xff7798c7),
  Color(0xff77c0f0),
  Color(0xff66d3d0),
  Color(0xff7be3aa),
  Color(0xff99ee82),
  Color(0xffb6ffa1),
];

@visibleForTesting
Color baseCampProgressColor(double percent) {
  final step = percent.clamp(0, 100) / 20;
  final index = math.min(step.floor(), _progressStops.length - 2);
  final a = _progressStops[index].toARGB32();
  final b = _progressStops[index + 1].toARGB32();
  final fraction = step - index;
  int channel(int shift) {
    final from = a >> shift & 255;
    final to = b >> shift & 255;
    return (from + (to - from) * fraction).round();
  }

  return Color.fromARGB(255, channel(16), channel(8), channel(0));
}

@visibleForTesting
final baseCampProgressSegmentColors = List<Color>.unmodifiable(
  List.generate(
    BaseCampGaugeGeometry.segmentCount,
    (i) => baseCampProgressColor(
      100 * i / (BaseCampGaugeGeometry.segmentCount - 1),
    ),
  ),
);

@visibleForTesting
class BaseCampMeterPainter extends CustomPainter {
  BaseCampMeterPainter._(
    this.scale,
    this.clock,
    this.count,
    this.from,
    this.target,
  ) : super(repaint: clock);
  final int count;
  final double scale;
  final Animation<double> clock;
  final double from, target;

  @visibleForTesting
  ({int segments, int percentage}) get reading => baseCampMeterReading(
    clock.isCompleted ? target : from + (target - from) * clock.value,
  );

  @visibleForTesting
  Color get displayColor =>
      baseCampProgressColor(reading.percentage.toDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final value = reading;
    final color = displayColor;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    canvas.translate(-_meter.left, -_meter.top);
    instrumentBox(
      canvas,
      _percentageLcd,
      2,
      const Color(0xff020c05),
      color,
      .7,
    );
    canvas.save();
    canvas.translate(BaseCampGaugeGeometry.horizontalClearance, 0);
    final active = instrumentStroke(baseCampProgressSegmentColors.first, 10)
      ..strokeCap = StrokeCap.butt;
    final inactive = instrumentStroke(const Color(0xff35442c), 10)
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < BaseCampGaugeGeometry.segments.length; i++) {
      final (a, b) = BaseCampGaugeGeometry.segments[i];
      canvas.drawLine(
        a,
        b,
        i < value.segments
            ? (active..color = baseCampProgressSegmentColors[i])
            : inactive,
      );
    }
    canvas.restore();
    canvas.save();
    canvas.clipRRect(instrumentRounded(_percentageLcd.deflate(.5), 2));
    _progressPixelText(
      canvas,
      'PROGRESS',
      165,
      215,
      8,
      color.withValues(alpha: .75),
    );
    _progressPixelText(
      canvas,
      '$count/5',
      311,
      215,
      10,
      color,
      align: TextAlign.right,
    );
    _progressPixelText(canvas, '%', 276, 254, 19, color, display: true);
    final digits = value.percentage.toString();
    final base = _digitOrigins[digits.length - 1];
    final glow = Paint()
      ..color = color.withValues(alpha: .18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2 / _digitScale);
    final on = Paint()..color = color;
    final off = Paint()..color = const Color(0xff143420);
    final blank = Paint()..color = Colors.transparent;
    for (var i = 0; i < digits.length; i++) {
      canvas.save();
      canvas.translate(base + i * _digitAdvance, 220);
      canvas.scale(_digitScale);
      canvas.transform(_skew.storage);
      paintInstrumentDigit(canvas, int.parse(digits[i]), off, off, radius: .7);
      paintInstrumentDigit(
        canvas,
        int.parse(digits[i]),
        glow,
        blank,
        radius: .7,
      );
      paintInstrumentDigit(canvas, int.parse(digits[i]), on, blank, radius: .7);
      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(BaseCampMeterPainter oldDelegate) =>
      count != oldDelegate.count ||
      scale != oldDelegate.scale ||
      from != oldDelegate.from ||
      target != oldDelegate.target;
}

void _progressPixelText(
  Canvas canvas,
  String text,
  double x,
  double baseline,
  double size,
  Color color, {
  TextAlign align = TextAlign.left,
  double? fit,
  double verticalScale = 1,
  bool display = false,
}) => instrumentText(
  canvas,
  text,
  x,
  baseline,
  size,
  color,
  align: align,
  fit: fit,
  verticalScale: verticalScale,
  fontFamily: display || consolePixelPageTitles.contains(text)
      ? 'PressStart2P'
      : 'MPlus1Code',
);

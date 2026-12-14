import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../command_center/models/daily_command_read_model.dart';
import '../base_camp_retro_theme.dart';

const _width = 360.0;
const _appBar = 47.0;
const _height = 588.0;
const _sweep = Duration(milliseconds: 400);
const _meter = Rect.fromLTWH(33, 145, 294, 124);
const _lcd = Rect.fromLTWH(23, 108, 314, 493);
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
    this.lcd,
    this.ink,
    this.muted,
    this.line,
    this.inactive,
    this.active,
    this.panel,
    this.digit,
    this.lamp,
    this.window,
  );

  final Color lcd,
      ink,
      muted,
      line,
      inactive,
      active,
      panel,
      digit,
      lamp,
      window;

  static const dark = _Palette(
    Color(0xff141d11),
    Color(0xffc3d2aa),
    Color(0xff889c73),
    Color(0xff516347),
    Color(0xff303f29),
    Color(0xffb6d578),
    Color(0xff202b19),
    Color(0xffc2de9a),
    Color(0xffb3df66),
    Color(0xff0d160c),
  );
  static const light = _Palette(
    Color(0xffbcc9a5),
    Color(0xff34452d),
    Color(0xff647653),
    Color(0xff8b9d78),
    Color(0xffa0b18f),
    Color(0xff496536),
    Color(0xffaebf99),
    Color(0xff30472a),
    Color(0xff91bc48),
    Color(0xffa8b995),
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

double _rise(double u) => 83 * (1 - math.pow(1 - u, 3).toDouble());
double _x(double u) => 44 + 272 * u;

final _guide = Path()
  ..moveTo(44, 236)
  ..quadraticBezierTo(100, 148, 224, 148)
  ..quadraticBezierTo(281, 148, 316, 165);
Path _lcdGrid() {
  final grid = Path();
  for (var x = 27.0; x < 337; x += 4) {
    grid
      ..moveTo(x, 108)
      ..lineTo(x, 601);
  }
  for (var y = 112.0; y < 601; y += 4) {
    grid
      ..moveTo(23, y)
      ..lineTo(337, y);
  }
  return grid;
}

final _gridPath = _lcdGrid();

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
    canvas.save();
    canvas.clipRRect(_rounded(_lcd, 5));
    canvas.drawRect(_lcd, Paint()..color = p.lcd);
    canvas.drawPath(_gridPath, _stroke(p.ink.withValues(alpha: .13), .35));
    _text(canvas, 'FORMAL RECORD STATE', 34, 128, 10, p.muted);
    canvas.drawPath(_guide, _stroke(p.line, .8));
    for (var j = 0; j <= 5; j++) {
      final u = j / 5;
      _text(
        canvas,
        '${j * 20}',
        _x(u),
        236 - _rise(u) - (j == 0 ? 15 : 12),
        9,
        p.ink,
        align: TextAlign.center,
      );
      final y = 255 - _rise(u);
      canvas.drawLine(
        Offset(_x(u), y),
        Offset(_x(u), y + 7),
        _stroke(p.muted, 1),
      );
    }
    _box(
      canvas,
      const Rect.fromLTWH(155, 201, 164, 65),
      2,
      p.window,
      p.line,
      1,
    );
    _text(canvas, 'PROGRESS', 164, 213, 7.5, p.muted);
    _text(canvas, '$count/5', 306, 214, 9, p.muted, align: TextAlign.right);
    _text(canvas, '%', 270, 259, 17, p.digit);
    _text(canvas, 'DAILY RECORD PROGRESS', 34, 282, 10, p.muted);
    canvas.drawLine(
      const Offset(34, 294),
      const Offset(326, 294),
      _stroke(p.line, 1),
    );
    canvas.drawLine(
      const Offset(34, 526),
      const Offset(326, 526),
      _stroke(p.line, 1),
    );
    _text(canvas, 'OPTIONAL RECORD', 34, 542, 9, p.muted);
    for (var i = 0; i < states.length; i++) {
      final y = _rowY(i);
      final complete = states[i] == DailyCommandModuleState.recorded;
      final lamp = Offset(48, y + 17.5);
      _box(canvas, Rect.fromLTWH(34, y, 292, 35), 3, p.panel, p.line, .7);
      canvas.drawCircle(
        lamp,
        6,
        Paint()..color = complete ? p.lamp : p.inactive,
      );
      canvas.drawCircle(lamp, 6, _stroke(p.line, 2));
      canvas.drawCircle(
        lamp,
        2.2,
        Paint()..color = complete ? const Color(0xffd6eba4) : p.inactive,
      );
      _text(canvas, i == 5 ? 'TRAINING' : _required[i], 63, y + 22, 13, p.ink);
      if (i != 5) {
        canvas.drawRRect(
          _rounded(Rect.fromLTWH(196, y + 6, 119, 23), 2),
          Paint()..color = p.inactive.withValues(alpha: .65),
        );
      }
      _text(
        canvas,
        _label(states[i]),
        i == 5 ? 310 : 255,
        y + 22,
        12,
        p.ink,
        fit: 114,
        align: i == 5 ? TextAlign.right : TextAlign.center,
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TerminalPainter oldDelegate) =>
      p != oldDelegate.p ||
      scale != oldDelegate.scale ||
      count != oldDelegate.count ||
      !listEquals(states, oldDelegate.states);
}

final _segments = List.generate(50, (i) {
  Offset at(double u) => Offset(_x(u), 248 - _rise(u));
  return (at(i / 50), at((i + .72) / 50));
}, growable: false);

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
final _skew = Matrix4.identity()..setEntry(0, 1, math.tan(-7 * math.pi / 180));

({int segments, int percentage}) baseCampMeterReading(double progress) => (
  segments: (progress.clamp(0, 1) * 50 + 1e-9).floor(),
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
    final active = _stroke(_palette.active, 10)..strokeCap = StrokeCap.butt;
    final inactive = _stroke(_palette.inactive, 10)..strokeCap = StrokeCap.butt;
    for (var i = 0; i < _segments.length; i++) {
      final (a, b) = _segments[i];
      canvas.drawLine(a, b, i < value.segments ? active : inactive);
    }
    final digits = value.percentage.toString();
    final base = 218 - (digits.length * 25 - 1) / 2;
    final on = Paint()..color = _palette.digit;
    final off = Paint()..color = _palette.inactive;
    for (var i = 0; i < digits.length; i++) {
      final mask = _masks[int.parse(digits[i])];
      canvas.save();
      canvas.translate(base + i * 25, 219);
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

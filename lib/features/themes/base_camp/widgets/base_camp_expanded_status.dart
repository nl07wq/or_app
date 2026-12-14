import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../dashboard/models/dynamic_daily_target.dart';
import 'base_camp_expanded_terminal.dart';

const _appBar = 47.0;
const _verticalTop = 233.0;
const _verticalHeight = 204.0;
const _legendExpansion = 10.0;
const _energyTop = 458 + _legendExpansion;
const _sweep = Duration(milliseconds: 400);
const _material = Color(0xff252e20);
const _secondaryMaterial = Color(0xff2b3424);
const _border = Color(0xff535f46);
const _label = Color(0xffb5c39b);
const _heading = Color(0xffa4af90);
const _secondary = Color(0xff9ca88b);
const _divider = Color(0xff536047);
const _gaugeBorder = Color(0xff657251);
const _inactive = Color(0xff35442c);
const _amber = Color(0xffd4b65d);
const _work = Color(0xffb6d578);
const _target = Color(0xff426b36);
const _weight = Color(0xff779455);
const _lcdRim = Color(0xff10160d);
const _energyNames = ['WEIGHT BASE', 'WORK', 'EXERCISE'];
const _energyColors = [_weight, _work, _amber];

/// Values here are in hours for time gauges and levels for the pain gauge.
@visibleForTesting
class BaseCampStatusScale {
  BaseCampStatusScale.time(int? minutes)
    : maximum = math.max(12, 4 * ((minutes ?? 0) / 240).ceil()),
      time = true;

  const BaseCampStatusScale.pain() : maximum = 10, time = false;

  final int maximum;
  final bool time;

  int get segmentCount => time ? 2 * maximum : 10;
  List<int> get ticks => [
    for (var i = 0; i <= (time ? 4 : 5); i++) i * (time ? maximum ~/ 4 : 2),
  ];

  double y(double value) => 141 - 106 * value / maximum;

  Rect segment(int index) {
    final pitch = 106 / segmentCount;
    final gap = math.min(1.5, pitch * .24);
    final step = time ? .5 : 1.0;
    return Rect.fromLTRB(
      17,
      y((index + 1) * step) + gap / 2,
      47,
      y(index * step) - gap / 2,
    );
  }

  static bool sleepTarget(int index) => index >= 14 && index < 18;
}

typedef _Energy = ({
  double? weight,
  double? work,
  double? exercise,
  double? total,
});

/// Intersect one component with the segment's visible normalized interval.
@visibleForTesting
({double left, double right})? baseCampEnergySlice({
  required int segment,
  required double start,
  required double end,
  required double reveal,
}) {
  final left = math.max(segment / 36, start);
  final right = math.min((segment + 1) / 36, math.min(end, reveal));
  if (right <= left) return null;
  return (
    left: (left * 36 - segment).clamp(0, 1),
    right: (right * 36 - segment).clamp(0, 1),
  );
}

class BaseCampExpandedStatus extends StatefulWidget {
  const BaseCampExpandedStatus({
    super.key,
    required this.targets,
    required this.negative,
    required this.onShrink,
    required this.onOpenStatus,
  });

  final DynamicDailyTargetResult? targets;
  final bool negative;
  final VoidCallback onShrink, onOpenStatus;

  @override
  State<BaseCampExpandedStatus> createState() => _BaseCampExpandedStatusState();
}

class _BaseCampExpandedStatusState extends State<BaseCampExpandedStatus>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _gauges = List.generate(
    3,
    (_) => _GaugeMotion(AnimationController(vsync: this, duration: _sweep)),
  );
  late final _energyClock = AnimationController(vsync: this, duration: _sweep);
  late final _gaugeTicks = Listenable.merge(_gauges.map((g) => g.clock));
  _Energy _energyFrom = (weight: null, work: null, exercise: null, total: null);
  _Energy _energyTo = (weight: null, work: null, exercise: null, total: null);
  bool _openingEnergy = false;
  bool _initialized = false;
  bool _foreground = true;

  double? get _sleepHours {
    final hours = widget.targets?.currentFormalStatus?.sleepHours;
    return hours != null && hours.isFinite && hours >= 0 ? hours : null;
  }

  int? get _pain {
    final pain = widget.targets?.currentFormalStatus?.footPain;
    return pain != null && pain >= 0 && pain <= 10 ? pain : null;
  }

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BaseCampExpandedStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (mounted) _sync();
  }

  void _sync() {
    final animate =
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.of(context).accessibleNavigation;
    final targets = widget.targets;
    final sleepHours = _sleepHours;
    final values = [
      sleepHours == null ? null : (sleepHours * 60).round(),
      targets?.recordedWorkMinutes,
      _pain,
    ];
    for (var i = 0; i < _gauges.length; i++) {
      _gauges[i].sync(values[i]?.toDouble(), animate: animate);
    }
    final next = (
      weight: targets?.weightBurnKcal,
      work: targets?.workBurnKcal,
      exercise: targets?.exerciseKcal,
      total: targets?.estimatedTotalBurnKcal,
    );
    if (!animate) {
      _energyFrom = _energyTo = next;
      _openingEnergy = false;
      _energyClock.value = 1;
    } else if (_energyTo != next || !_initialized) {
      final current = _readEnergy(
        _energyFrom,
        _energyTo,
        _energyClock.value,
        _openingEnergy,
      );
      _openingEnergy = next.total != null && current.total == null;
      _energyFrom = _openingEnergy ? next : current;
      _energyTo = next;
      if (next.total == null || (next == current && !_openingEnergy)) {
        _energyClock.value = 1;
      } else {
        _energyClock.forward(from: 0);
      }
    }
    _initialized = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final gauge in _gauges) {
      gauge.clock.dispose();
    }
    _energyClock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.negative
        ? BaseCampInstrumentPalette.dark
        : BaseCampInstrumentPalette.light;
    final targets = widget.targets;
    final measures = targets?.currentFormalStatus;
    final components = [_energyTo.weight, _energyTo.work, _energyTo.exercise];
    final shown = [
      for (var i = 0; i < components.length; i++)
        if (components[i] != 0) i,
    ];
    final secondLegendRow = shown.length > 2 ? 14.0 : 0.0;
    final extra = _legendExpansion + secondLegendRow + 8;
    final labels = [
      'WEIGHT ${_fixed(measures?.weight)} kg',
      'BODY FAT ${_fixed(measures?.bodyFat)} percent',
      'SLEEP ${_duration(_gauges[0].target)}',
      'WORK ${_duration(_gauges[1].target)}',
      'FOOT PAIN ${_level(_gauges[2].target)}',
      for (final i in shown) '${_energyNames[i]} ${_kcal(components[i])}',
      'BASE BURN ${_kcal(targets?.estimatedBaseBurnKcal)}',
      'EST. TOTAL BURN ${_kcal(_energyTo.total)}',
    ];
    return BaseCampExpandedViewport(
      scrollKey: const ValueKey('base-camp-expanded-status-scroll'),
      builder: (scale) => Column(
        children: [
          SizedBox(
            height: (608 + extra) * scale,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    label: labels.join(', '),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _StatusShell(
                          scale,
                          extra,
                          palette,
                          measures?.weight,
                          measures?.bodyFat,
                          components,
                          targets?.estimatedBaseBurnKcal,
                        ),
                      ),
                    ),
                  ),
                ),
                _instrumentRegion(
                  scale,
                  _verticalTop,
                  _verticalHeight,
                  _VerticalInstruments(palette, scale, _gauges, _gaugeTicks),
                  'base-camp-status-gauges',
                ),
                _instrumentRegion(
                  scale,
                  _energyTop,
                  83,
                  _EnergyInstrument(
                    palette,
                    scale,
                    _energyFrom,
                    _energyTo,
                    _openingEnergy,
                    _energyClock,
                  ),
                  'base-camp-status-energy',
                ),
                BaseCampTerminalShrink(
                  scale: scale,
                  label: 'base-camp-shrink-status',
                  tooltip: 'Shrink status data',
                  onPressed: widget.onShrink,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10 * scale, 0, 10 * scale, 10),
            child: OutlinedButton(
              onPressed: widget.onOpenStatus,
              child: const Text('OPEN STATUS'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _instrumentRegion(
    double scale,
    double top,
    double height,
    CustomPainter painter,
    String key,
  ) => Positioned(
    left: 35 * scale,
    width: 290 * scale,
    top: (top - _appBar) * scale,
    height: height * scale,
    child: RepaintBoundary(
      child: CustomPaint(key: ValueKey(key), painter: painter),
    ),
  );
}

class _GaugeMotion {
  _GaugeMotion(this.clock);

  final AnimationController clock;
  double? _from, target;

  double? get display {
    final to = target;
    if (to == null) return null;
    return clock.isCompleted ? to : _from! + (to - _from!) * clock.value;
  }

  void sync(double? next, {required bool animate}) {
    if (!animate || next == null) {
      if (target != next || clock.isAnimating) {
        _from = target = next;
        clock.value = 1;
      }
    } else if (target != next) {
      _from = display ?? 0;
      target = next;
      if (_from == next) {
        clock.value = 1;
      } else {
        clock.forward(from: 0);
      }
    }
  }
}

String _fixed(double? value) => value?.toStringAsFixed(1) ?? '--.-';
String _kcal(double? value) =>
    value == null ? 'NO DATA' : '${value.toStringAsFixed(0)} kcal';
String _duration(double? value) {
  if (value == null) return '--:--';
  final minutes = (value + 1e-9).floor();
  return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}

String _level(double? value) =>
    value == null ? 'LV.--' : 'LV.${(value + 1e-9).floor()}';

class _StatusShell extends CustomPainter {
  const _StatusShell(
    this.scale,
    this.extra,
    this.palette,
    this.weight,
    this.fat,
    this.components,
    this.baseBurn,
  );
  final double scale, extra;
  final BaseCampInstrumentPalette palette;
  final double? weight, fat, baseBurn;
  final List<double?> components;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.translate(0, -_appBar);
    instrumentBox(
      canvas,
      Rect.fromLTWH(10, 57, 340, 552 + extra),
      12,
      const Color(0xff292f20),
      const Color(0xff858d68),
      2,
    );
    canvas.drawRRect(
      instrumentRounded(Rect.fromLTWH(15, 62, 330, 542 + extra), 9),
      instrumentStroke(const Color(0xff626c4d), 1),
    );
    for (final x in [21.0, 339.0]) {
      for (final y in [69.0, 597 + extra]) {
        canvas.drawCircle(
          Offset(x, y),
          2,
          Paint()..color = const Color(0xff9ba482),
        );
      }
    }
    instrumentText(canvas, 'STATUS DATA', 25, 93, 18, const Color(0xffe3e0c8));
    instrumentBox(
      canvas,
      Rect.fromLTWH(23, 108, 314, 478 + extra),
      5,
      const Color(0xff191f15),
      const Color(0xff48513c),
      1,
    );
    instrumentText(canvas, 'BODY CONDITION', 35, 129, 11, _heading);
    for (var i = 0; i < 2; i++) {
      canvas.save();
      canvas.translate(35 + 148.0 * i, 141);
      instrumentBox(
        canvas,
        const Rect.fromLTWH(0, 0, 142, 78),
        4,
        _secondaryMaterial,
        _border,
        1,
      );
      instrumentText(canvas, i == 0 ? 'WEIGHT' : 'BODY FAT', 9, 16, 11, _label);
      paintInstrumentLcd(
        canvas,
        const Rect.fromLTWH(6, 23, 130, 47),
        palette,
        border: _lcdRim,
        strokeWidth: 3,
        radius: 3,
        gridInset: const Rect.fromLTWH(8, 25, 126, 43),
      );
      final value = i == 0 ? weight : fat;
      final unit = i == 0 ? 'kg' : '%';
      _reading(canvas, _fixed(value), unit, 15, 48, 25, palette.ink, 109);
      if (value == null) {
        instrumentText(canvas, 'NO DATA', 15, 61, 8, palette.muted);
      }
      canvas.restore();
    }
    instrumentText(
      canvas,
      'ENERGY OUTPUT',
      35,
      447 + _legendExpansion,
      11,
      _heading,
    );
    var slot = 0;
    for (var i = 0; i < components.length; i++) {
      final value = components[i];
      if (value == 0) continue;
      final x = slot.isEven ? 35.0 : 190.0;
      final y = 550 + _legendExpansion + 14.0 * (slot ~/ 2);
      canvas.drawRect(
        Rect.fromLTWH(x, y, 7, 7),
        Paint()..color = _energyColors[i],
      );
      final sign = i > 0 && value != null ? '+' : '';
      instrumentText(
        canvas,
        '${_energyNames[i]} $sign${_kcal(value)}',
        x + 12,
        y + 7,
        9,
        _label,
        fit: slot.isEven ? 138 : 123,
      );
      slot++;
    }
    final subtotalY = 568 + _legendExpansion + (slot > 2 ? 14 : 0);
    canvas.drawLine(
      Offset(35, subtotalY),
      Offset(325, subtotalY),
      instrumentStroke(_divider, 1),
    );
    instrumentText(canvas, 'BASE BURN', 35, subtotalY + 14, 9, _secondary);
    instrumentText(
      canvas,
      _kcal(baseBurn),
      325,
      subtotalY + 14,
      10,
      _label,
      align: TextAlign.right,
      fit: 160,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StatusShell oldDelegate) =>
      scale != oldDelegate.scale ||
      extra != oldDelegate.extra ||
      palette != oldDelegate.palette ||
      weight != oldDelegate.weight ||
      fat != oldDelegate.fat ||
      baseBurn != oldDelegate.baseBurn ||
      !listEquals(components, oldDelegate.components);
}

void _reading(
  Canvas canvas,
  String value,
  String unit,
  double x,
  double baseline,
  double size,
  Color color,
  double available, {
  bool right = false,
  double verticalScale = .84,
}) {
  // The bundled Press Start 2P digit, punctuation, and unit advances are
  // one em each. Limit the number's space while keeping the unit readable.
  final units = unit.length * 12.0;
  final numberWidth = math.min(value.length * size, available - units - 4);
  final left = right ? x - numberWidth - units - 4 : x;
  instrumentText(
    canvas,
    value,
    left,
    baseline,
    size,
    color,
    fit: numberWidth,
    verticalScale: verticalScale,
  );
  instrumentText(canvas, unit, left + numberWidth + 4, baseline, 12, color);
}

class _VerticalInstruments extends CustomPainter {
  _VerticalInstruments(this.palette, this.scale, this.motions, Listenable ticks)
    : targets = motions.map((gauge) => gauge.target).toList(growable: false),
      scales = [
        BaseCampStatusScale.time(motions[0].target?.round()),
        BaseCampStatusScale.time(motions[1].target?.round()),
        const BaseCampStatusScale.pain(),
      ],
      super(repaint: ticks) {
    bands = [
      for (final geometry in scales)
        List.generate(geometry.segmentCount, geometry.segment, growable: false),
    ];
  }

  final BaseCampInstrumentPalette palette;
  final double scale;
  final List<_GaugeMotion> motions;
  final List<BaseCampStatusScale> scales;
  final List<double?> targets;
  late final List<List<Rect>> bands;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    for (var i = 0; i < motions.length; i++) {
      final time = i < 2;
      final value = motions[i].display;
      final geometry = scales[i];
      canvas.save();
      canvas.translate(98.0 * i, 0);
      instrumentBox(
        canvas,
        const Rect.fromLTWH(0, 0, 94, _verticalHeight),
        4,
        _material,
        _border,
        1,
      );
      instrumentText(
        canvas,
        const ['SLEEP', 'WORK', 'FOOT PAIN'][i],
        47,
        19,
        time ? 12 : 11,
        _label,
        align: TextAlign.center,
        fit: 88,
      );
      instrumentBox(
        canvas,
        const Rect.fromLTWH(12, 31, 40, 114),
        2,
        const Color(0xff0e160c),
        _gaugeBorder,
        1,
      );
      final fill = Paint()..color = i == 1 ? _work : _amber;
      final gauge = Paint();
      for (var j = 0; j < geometry.segmentCount; j++) {
        final band = bands[i][j];
        canvas.drawRect(
          band,
          gauge
            ..color = i == 0 && BaseCampStatusScale.sleepTarget(j)
                ? _target
                : _inactive,
        );
        if (value == null) continue;
        final amount = time
            ? (value / 30 - j).clamp(0.0, 1.0)
            : (j < (value + 1e-9).floor() ? 1.0 : 0.0);
        if (amount > 0) {
          canvas.drawRect(
            Rect.fromLTRB(
              band.left,
              band.bottom - band.height * amount,
              band.right,
              band.bottom,
            ),
            fill,
          );
        }
      }
      // Bundled digit ink occupies 125..1000 of the 1000-unit em.
      final tick = instrumentStroke(const Color(0xff899777), 1);
      for (final mark in geometry.ticks) {
        final y = geometry.y(mark.toDouble());
        canvas.drawLine(Offset(56, y), Offset(62, y), tick);
        instrumentText(canvas, '$mark', 67, y + 9 * .5625, 9, _label, fit: 25);
      }
      paintInstrumentLcd(
        canvas,
        const Rect.fromLTWH(6, 152, 82, 24),
        palette,
        border: _lcdRim,
        strokeWidth: 2,
        gridInset: const Rect.fromLTWH(8, 154, 78, 20),
      );
      instrumentText(
        canvas,
        time ? _duration(value) : _level(value),
        47,
        169,
        17,
        palette.ink,
        align: TextAlign.center,
        fit: 74,
      );
      if (i == 0) {
        _legend(canvas, _amber, 'SLEEP', 8, 181);
        _legend(canvas, _target, 'TARGET 7–9H', 8, 191);
        if (value == null) {
          instrumentText(
            canvas,
            'NO DATA',
            47,
            201,
            8,
            _secondary,
            align: TextAlign.center,
          );
        }
      } else {
        instrumentText(
          canvas,
          value == null
              ? 'NO DATA'
              : i == 1
              ? 'NET HOURS'
              : 'PAIN LEVEL',
          47,
          187,
          8,
          _secondary,
          align: TextAlign.center,
        );
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _legend(Canvas canvas, Color color, String label, double x, double y) {
    canvas.drawRect(Rect.fromLTWH(x, y, 6, 6), Paint()..color = color);
    instrumentText(canvas, label, x + 9, y + 6, 8, _secondary, fit: 74);
  }

  @override
  bool shouldRepaint(_VerticalInstruments oldDelegate) =>
      palette != oldDelegate.palette ||
      scale != oldDelegate.scale ||
      !listEquals(targets, oldDelegate.targets);
}

_Energy _readEnergy(_Energy from, _Energy to, double t, bool opening) {
  if (t >= 1) return to;
  if (opening) {
    return (
      weight: to.weight == null ? null : to.weight! * t,
      work: to.work == null ? null : to.work! * t,
      exercise: to.exercise == null ? null : to.exercise! * t,
      total: to.total! * t,
    );
  }
  double? part(double? a, double? b) =>
      b == null || a == null ? b : a + (b - a) * t;
  return (
    weight: part(from.weight, to.weight),
    work: part(from.work, to.work),
    exercise: part(from.exercise, to.exercise),
    total: part(from.total, to.total),
  );
}

class _EnergyInstrument extends CustomPainter {
  _EnergyInstrument(
    this.palette,
    this.scale,
    this.from,
    this.to,
    this.opening,
    this.clock,
  ) : super(repaint: clock);

  final BaseCampInstrumentPalette palette;
  final double scale;
  final _Energy from, to;
  final bool opening;
  final Animation<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final now = _readEnergy(from, to, clock.value, opening);
    canvas.save();
    canvas.scale(scale);
    instrumentBox(
      canvas,
      const Rect.fromLTWH(0, 0, 290, 55),
      3,
      const Color(0xff0c120a),
      _gaugeBorder,
      1,
    );
    paintInstrumentLcd(
      canvas,
      const Rect.fromLTWH(5, 5, 280, 45),
      palette,
      border: palette.border,
      strokeWidth: .7,
    );
    instrumentText(canvas, 'EST. TOTAL BURN', 13, 18, 9, palette.muted);
    final total = now.total;
    if (total == null) {
      instrumentText(
        canvas,
        'NO DATA',
        275,
        42,
        19,
        palette.ink,
        align: TextAlign.right,
      );
    } else {
      _reading(
        canvas,
        total.toStringAsFixed(0),
        'kcal',
        275,
        42,
        30,
        palette.ink,
        254,
        right: true,
        verticalScale: .72,
      );
    }
    final compositionTotal = opening ? to.total : total;
    final a = opening ? to.weight : now.weight;
    final b = opening ? to.work : now.work;
    final c = opening ? to.exercise : now.exercise;
    final boundaries =
        compositionTotal != null &&
            compositionTotal > 0 &&
            a != null &&
            b != null &&
            c != null
        ? [0.0, a / compositionTotal, (a + b) / compositionTotal, 1.0]
        : null;
    final paint = Paint();
    for (var i = 0; i < 36; i++) {
      final x = 8.1 * i;
      canvas.drawRect(Rect.fromLTWH(x, 66, 6, 16), paint..color = _inactive);
      if (boundaries == null) continue;
      for (var j = 0; j < 3; j++) {
        final slice = baseCampEnergySlice(
          segment: i,
          start: boundaries[j],
          end: boundaries[j + 1],
          reveal: opening ? clock.value : 1,
        );
        if (slice != null) {
          canvas.drawRect(
            Rect.fromLTRB(x + 6 * slice.left, 66, x + 6 * slice.right, 82),
            paint..color = _energyColors[j],
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EnergyInstrument oldDelegate) =>
      scale != oldDelegate.scale ||
      palette != oldDelegate.palette ||
      from != oldDelegate.from ||
      to != oldDelegate.to ||
      opening != oldDelegate.opening;
}

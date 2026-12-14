import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/engine/activity_summary.dart';
import '../../../../core/engine/training_summary.dart';
import '../../../../core/services/device_settings_controller.dart';
import '../../../dashboard/models/dynamic_daily_target.dart';
import '../../../food/models/food_nutrition_aggregate.dart';
import '../../../food/models/food_unified_read_model.dart';
import 'base_camp_expanded_terminal.dart';

const _duration = Duration(milliseconds: 400);
const _lcdRim = Color(0xff10160d);
const _bezel = Color(0xff0c120a);
const _bezelBorder = Color(0xff657251);
const _material = Color(0xff252e20);
const _border = Color(0xff535f46);
const _ink = Color(0xffb5c39b);
const _heading = Color(0xffa4af90);
const _divider = Color(0xff536047);
const _inactive = Color(0xff35442c);
const _green = Color(0xffb6d578);
const _amber = Color(0xffd4b65d);
const _mint = Color(0xff8cbaa8);
const _marker = Color(0xffd7d9b1);
const _pfcColors = [_green, _amber, _mint];
const _macroNames = ['PROTEIN', 'FAT', 'CARBOHYDRATE'];

/// Reads only while this terminal exists. The snapshot revision changes after
/// an authoritative save or an operation-date refresh.
class BaseCampSustainmentSource extends StatefulWidget {
  const BaseCampSustainmentSource({
    super.key,
    required this.date,
    required this.revision,
    required this.targets,
    required this.loadFood,
    required this.loadTraining,
    required this.loadActivity,
    required this.onShrink,
    required this.onQuickWater,
    required this.onModule,
  });

  final String date;
  final Object revision;
  final DynamicDailyTargetResult? targets;
  final Future<List<FoodUnifiedReadModel>> Function(String) loadFood;
  final Future<TrainingSummary?> Function(String) loadTraining;
  final Future<ActivitySummary> Function(String) loadActivity;
  final VoidCallback onShrink, onQuickWater;
  final ValueChanged<int> onModule;

  @override
  State<BaseCampSustainmentSource> createState() =>
      _BaseCampSustainmentSourceState();
}

class _BaseCampSustainmentSourceState extends State<BaseCampSustainmentSource> {
  late Future<BaseCampSustainmentValues> _future;

  @override
  void initState() {
    super.initState();
    _future = _read();
  }

  @override
  void didUpdateWidget(BaseCampSustainmentSource oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.date != oldWidget.date ||
        widget.revision != oldWidget.revision) {
      _future = _read();
    }
  }

  Future<BaseCampSustainmentValues> _read() async {
    final date = widget.date;
    if (date.isEmpty) return const BaseCampSustainmentValues();
    final food = widget.loadFood(date);
    final training = widget.loadTraining(date);
    final activity = widget.loadActivity(date);
    final targets = widget.targets;
    final results = await Future.wait<Object?>([food, training, activity]);
    return BaseCampSustainmentValues.fromRecords(
      results[0] as List<FoodUnifiedReadModel>,
      targets: targets,
      training: results[1] as TrainingSummary?,
      activity: results[2] as ActivitySummary,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _future,
    builder: (context, snapshot) => ValueListenableBuilder(
      valueListenable: DeviceSettingsController.instance,
      builder: (context, settings, _) => BaseCampExpandedSustainment(
        values: snapshot.hasError
            ? const BaseCampSustainmentValues()
            : snapshot.data ?? const BaseCampSustainmentValues(),
        negative: settings.baseCampLcdNegative,
        onShrink: widget.onShrink,
        onQuickWater: widget.onQuickWater,
        onModule: widget.onModule,
      ),
    ),
  );
}

@immutable
class BaseCampSustainmentValues {
  const BaseCampSustainmentValues({
    this.calories,
    this.calorieTarget,
    this.protein,
    this.fat,
    this.carbohydrate,
    this.proteinTarget,
    this.fatTarget,
    this.carbohydrateTarget,
    this.water,
    this.waterTarget,
    this.meals,
    this.trainingRecorded = false,
    this.distributionComplete = true,
    this.steps,
  });

  factory BaseCampSustainmentValues.fromRecords(
    List<FoodUnifiedReadModel> records, {
    required DynamicDailyTargetResult? targets,
    required TrainingSummary? training,
    required ActivitySummary activity,
  }) {
    final summary = FoodMixedDaySummary.fromRecords(records);
    final n = summary.nutrition;
    double? known(FoodNutritionValueAggregate value) =>
        value.knownItemCount == 0 ? null : value.knownTotal;
    // The same published DDT values used by the other Dashboard surfaces.
    return BaseCampSustainmentValues(
      calories: known(n.calories),
      calorieTarget: DynamicDailyTargetPresentation.caloriesTargetKcal(
        targets?.calories,
      ),
      protein: known(n.protein),
      fat: known(n.fat),
      carbohydrate: known(n.carbohydrate),
      proteinTarget: DynamicDailyTargetPresentation.proteinTargetG(
        targets?.protein,
      ),
      fatTarget: DynamicDailyTargetPresentation.fatTargetG(targets?.fat),
      carbohydrateTarget: DynamicDailyTargetPresentation.carbohydrateTargetG(
        targets?.carbohydrate,
      ),
      water: records.any((record) => record.waterMl != null)
          ? summary.hydrationMl
          : null,
      waterTarget: DynamicDailyTargetPresentation.waterTargetMl(targets?.water),
      meals: summary.mealCount,
      distributionComplete: [n.protein, n.fat, n.carbohydrate].every(
        (value) => value.completeness == FoodNutritionCompleteness.complete,
      ),
      trainingRecorded: training?.completed == true,
      steps: activity.isRecorded ? activity.steps : null,
    );
  }

  final double? calories, protein, fat, carbohydrate, water;
  final int? calorieTarget,
      proteinTarget,
      fatTarget,
      carbohydrateTarget,
      waterTarget,
      meals,
      steps;
  final bool trainingRecorded, distributionComplete;

  List<double>? get componentEnergy {
    final grams = [protein, fat, carbohydrate];
    if (!distributionComplete ||
        grams.any((value) => value == null || !value.isFinite || value < 0)) {
      return null;
    }
    return [protein! * 4, fat! * 9, carbohydrate! * 4];
  }
}

@visibleForTesting
double? sustainmentRatio(double? actual, int? target) =>
    actual == null || !actual.isFinite || target == null || target <= 0
    ? null
    : 100 * actual / target;

@visibleForTesting
int sustainmentMaximum(double? percent, int minimum) =>
    math.max(minimum, 100 * ((percent ?? 0) / 100).ceil());

@visibleForTesting
({double left, double right})? sustainmentSegment(
  int index,
  int count,
  double start,
  double end,
) {
  final left = math.max(index / count, start);
  final right = math.min((index + 1) / count, end);
  if (right <= left) return null;
  return (
    left: (left * count - index).clamp(0, 1),
    right: (right * count - index).clamp(0, 1),
  );
}

List<double>? _shares(List<double>? energies) {
  if (energies == null) return null;
  final total = energies.reduce((a, b) => a + b);
  if (total <= 0 || !total.isFinite) return null;
  return [for (final component in energies) component / total];
}

class BaseCampExpandedSustainment extends StatefulWidget {
  const BaseCampExpandedSustainment({
    super.key,
    required this.values,
    required this.negative,
    required this.onShrink,
    required this.onQuickWater,
    required this.onModule,
  });

  final BaseCampSustainmentValues values;
  final bool negative;
  final VoidCallback onShrink, onQuickWater;
  final ValueChanged<int> onModule;

  @override
  State<BaseCampExpandedSustainment> createState() =>
      _BaseCampExpandedSustainmentState();
}

typedef _Reading = ({double? amount, int? target});

class _Sweep<T> {
  _Sweep(this.to, this.lerp);
  T to;
  T? from;
  double started = -400;
  final T Function(T a, T b, double t) lerp;

  double progress(double now) => ((now - started) / 400).clamp(0, 1);

  T value(double now) => from == null || progress(now) == 1
      ? to
      : lerp(from as T, to, progress(now));

  bool update(T next, double now, {required bool snap}) {
    if (snap) {
      to = next;
      from = null;
      started = now - 400;
      return false;
    }
    if (next == to) return false;
    from = value(now);
    to = next;
    started = now;
    return true;
  }
}

double? _lerpNullable(double? from, double? to, double t) =>
    to == null ? null : (from ?? 0) + (to - (from ?? 0)) * t;

_Reading _lerpReading(_Reading a, _Reading b, double t) =>
    (amount: _lerpNullable(a.amount, b.amount, t), target: b.target);

typedef _Composition = ({double p, double f, double c});
_Composition? _composition(List<double>? components) => components == null
    ? null
    : (p: components[0], f: components[1], c: components[2]);
List<double>? _components(_Composition? entry) =>
    entry == null ? null : [entry.p, entry.f, entry.c];

_Composition? _lerpComposition(_Composition? a, _Composition? b, double t) {
  if (a == null || b == null) return b;
  return (
    p: a.p + (b.p - a.p) * t,
    f: a.f + (b.f - a.f) * t,
    c: a.c + (b.c - a.c) * t,
  );
}

class _BaseCampExpandedSustainmentState
    extends State<BaseCampExpandedSustainment>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _clock = AnimationController(vsync: this, duration: _duration);
  final _calories = _Sweep<_Reading>((
    amount: null,
    target: null,
  ), _lerpReading);
  final _water = _Sweep<_Reading>((amount: null, target: null), _lerpReading);
  final _pfc = _Sweep<_Composition?>(null, _lerpComposition);
  double _epoch = 0;
  bool _visibleApp = true;
  double _pfcRevealFrom = 1;
  double get _elapsed => _epoch + 400 * _clock.value;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _visibleApp = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BaseCampExpandedSustainment oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visibleApp = state == AppLifecycleState.resumed;
    if (mounted) _sync();
  }

  void _sync() {
    final visible =
        _visibleApp &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final snap =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.of(context).accessibleNavigation;
    if (!visible) {
      // Finish existing trajectories without presenting hidden frames. Any
      // save while a sheet is open is retargeted when the terminal is current.
      _clock.value = 1;
      return;
    }
    final now = _elapsed;
    final v = widget.values;
    final calories = _calories.update(
      (amount: v.calories, target: v.calorieTarget),
      now,
      snap: snap,
    );
    final water = _water.update(
      (amount: v.water, target: v.waterTarget),
      now,
      snap: snap,
    );
    final nextComposition = _composition(v.componentEnergy);
    final oldComposition = _pfc.value(now);
    final oldReveal =
        _pfcRevealFrom + (1 - _pfcRevealFrom) * _pfc.progress(now);
    final pfc = _pfc.update(nextComposition, now, snap: snap);
    if (snap || pfc) {
      _pfcRevealFrom = snap || _shares(v.componentEnergy) == null
          ? 1
          : _shares(_components(oldComposition)) == null
          ? 0
          : oldReveal;
    }
    if (snap) {
      _clock.value = 1;
    } else if (calories || water || pfc) {
      // Reset only the shared time origin. Unchanged instruments keep their
      // original start time, even during rapid or cross-instrument updates.
      _epoch = now;
      _clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.negative
        ? BaseCampInstrumentPalette.dark
        : BaseCampInstrumentPalette.light;
    final v = widget.values;
    final waterMaximum = sustainmentMaximum(
      sustainmentRatio(v.water, v.waterTarget),
      100,
    );
    return BaseCampExpandedViewport(
      scrollKey: const ValueKey('base-camp-expanded-sustainment-scroll'),
      builder: (scale) {
        // The visual button is 36 reference px. Reserve enough clear space
        // below it for its 44 logical px tap target at narrow widths.
        final hydrationShift = math.max(0.0, (44 / scale - 36) / 2 - 4);
        final footerShift = hydrationShift + (waterMaximum > 100 ? 14 : 0);
        return Column(
          children: [
            SizedBox(
              height: (665 + footerShift) * scale,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Semantics(
                      label: _description(v),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _SustainmentHousing(
                            v,
                            palette,
                            scale,
                            footerShift,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _region(
                    scale,
                    141,
                    132,
                    'base-camp-sustain-calories',
                    _CalorieGauge(
                      palette,
                      scale,
                      v,
                      _calories,
                      () => _elapsed,
                      _clock,
                    ),
                  ),
                  _region(
                    scale,
                    309,
                    23,
                    'base-camp-sustain-pfc',
                    _PfcGauge(
                      scale,
                      _pfc,
                      _pfcRevealFrom,
                      () => _elapsed,
                      _clock,
                    ),
                  ),
                  _region(
                    scale,
                    506,
                    75 + footerShift,
                    'base-camp-sustain-water',
                    _WaterGauge(
                      palette,
                      scale,
                      v,
                      waterMaximum,
                      hydrationShift,
                      _water,
                      () => _elapsed,
                      _clock,
                    ),
                  ),
                  for (var i = 0; i < 2; i++)
                    Positioned(
                      left: (41 + 149 * i) * scale,
                      top: (650 - 47 + footerShift) * scale,
                      width: 12 * scale,
                      height: 12 * scale,
                      child: FittedBox(
                        child: BaseCampInstrumentPilotLamp(
                          key: ValueKey('base-camp-sustainment-lamp-$i'),
                          active: i == 0 ? v.trainingRecorded : v.steps != null,
                          partial: false,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 241 * scale,
                    top: (526 - 47) * scale - 22,
                    width: 84 * scale,
                    height: 44,
                    child: Semantics(
                      button: true,
                      label: 'QUICK WATER',
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: const ValueKey(
                            'base-camp-sustainment-quick-water',
                          ),
                          onTap: widget.onQuickWater,
                          borderRadius: BorderRadius.circular(3),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  BaseCampTerminalShrink(
                    scale: scale,
                    label: 'base-camp-shrink-sustainment',
                    tooltip: 'Shrink sustainment',
                    onPressed: widget.onShrink,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(12 * scale, 0, 12 * scale, 10),
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) SizedBox(width: 9 * scale),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => widget.onModule(i),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            const ['FOOD', 'TRAINING', 'ACTIVITY'][i],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _region(
    double scale,
    double top,
    double height,
    String key,
    CustomPainter painter,
  ) => Positioned(
    left: 0,
    top: (top - 47) * scale,
    width: 360 * scale,
    height: height * scale,
    child: RepaintBoundary(
      child: CustomPaint(key: ValueKey(key), painter: painter),
    ),
  );

  String _description(BaseCampSustainmentValues v) =>
      'CALORIES ${_number(v.calories)} / ${_goal(v.calorieTarget)} kcal, '
      'TARGET RATIO ${_percent(sustainmentRatio(v.calories, v.calorieTarget))}, '
      'PROTEIN ${_number(v.protein)} / ${_goal(v.proteinTarget)} g, '
      'FAT ${_number(v.fat)} / ${_goal(v.fatTarget)} g, '
      'CARBOHYDRATE ${_number(v.carbohydrate)} / ${_goal(v.carbohydrateTarget)} g, '
      'WATER ${_number(v.water)} / ${_goal(v.waterTarget)} ml, '
      'MEALS ${_goal(v.meals)} / 3, '
      'TRAINING ${v.trainingRecorded ? 'COMPLETE' : 'NO DATA'}, '
      'ACTIVITY ${v.steps == null ? 'NO DATA' : '${v.steps} steps'}';
}

String _number(double? value) => value == null
    ? 'NO DATA'
    : value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
String _goal(int? value) => value?.toString() ?? '--';
String _percent(double? value) =>
    value == null ? '--' : '${value.toStringAsFixed(1)}%';

void _line(Canvas canvas, double y) => canvas.drawLine(
  Offset(35, y),
  Offset(325, y),
  instrumentStroke(_divider, 1),
);
void _section(Canvas canvas, String title, double y) =>
    instrumentText(canvas, title, 35, y, 10, _heading);

class _SustainmentHousing extends CustomPainter {
  const _SustainmentHousing(this.v, this.palette, this.scale, this.shift);
  final BaseCampSustainmentValues v;
  final BaseCampInstrumentPalette palette;
  final double scale, shift;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.translate(0, -47);
    const extension = 60.0;
    instrumentBox(
      canvas,
      Rect.fromLTWH(10, 57, 340, 589 + extension + shift),
      12,
      const Color(0xff292f20),
      const Color(0xff858d68),
      2,
    );
    canvas.drawRRect(
      instrumentRounded(Rect.fromLTWH(15, 62, 330, 579 + extension + shift), 9),
      instrumentStroke(const Color(0xff626c4d), 1),
    );
    for (final x in [21.0, 339.0]) {
      for (final y in [69.0, 634 + extension + shift]) {
        canvas.drawCircle(
          Offset(x, y),
          2,
          Paint()..color = const Color(0xff9ba482),
        );
      }
    }
    instrumentText(canvas, 'SUSTAINMENT', 25, 93, 18, const Color(0xffe3e0c8));
    instrumentBox(
      canvas,
      Rect.fromLTWH(23, 108, 314, 520 + extension + shift),
      5,
      const Color(0xff191f15),
      const Color(0xff48513c),
      1,
    );
    _section(canvas, 'ENERGY INPUT', 129);
    _line(canvas, 282);
    _section(canvas, 'PFC ENERGY DISTRIBUTION', 298);
    final shares = _shares(v.componentEnergy);
    for (var i = 0; i < 3; i++) {
      final x = 35 + 98.0 * i;
      canvas.drawRect(
        Rect.fromLTWH(x, 341, 7, 7),
        Paint()..color = _pfcColors[i],
      );
      instrumentText(
        canvas,
        '${'PFC'[i]} ${_percent(shares == null ? null : 100 * shares[i])}',
        x + 12,
        348,
        10,
        _ink,
        fit: 83,
      );
    }
    final actual = [v.protein, v.fat, v.carbohydrate];
    final targets = [v.proteinTarget, v.fatTarget, v.carbohydrateTarget];
    for (var i = 0; i < 3; i++) {
      final y = 361 + 39.0 * i;
      instrumentText(canvas, _macroNames[i], 35, y + 20, 10, _ink, fit: 121);
      paintInstrumentLcd(
        canvas,
        Rect.fromLTWH(160, y, 165, 31),
        palette,
        border: _lcdRim,
        strokeWidth: 2,
        gridInset: Rect.fromLTWH(162, y + 2, 161, 27),
      );
      instrumentText(
        canvas,
        '${_number(actual[i])} / ${_goal(targets[i])} g',
        315,
        y + 20,
        14,
        palette.ink,
        align: TextAlign.right,
        fit: 145,
      );
    }
    _line(canvas, 482);
    _section(canvas, 'HYDRATION', 497);
    instrumentBox(
      canvas,
      const Rect.fromLTWH(241, 508, 84, 36),
      3,
      const Color(0xff303d28),
      const Color(0xff788961),
      1,
    );
    instrumentText(
      canvas,
      '+ ADD',
      283,
      530,
      12,
      const Color(0xffc3d2aa),
      align: TextAlign.center,
    );
    instrumentBox(
      canvas,
      Rect.fromLTWH(35, 582 + shift, 290, 32),
      3,
      _material,
      _border,
      1,
    );
    instrumentText(canvas, 'MEALS', 45, 603 + shift, 11, _ink);
    paintInstrumentLcd(
      canvas,
      Rect.fromLTWH(230, 587 + shift, 87, 22),
      palette,
      border: _lcdRim,
      strokeWidth: 1,
    );
    instrumentText(
      canvas,
      '${_goal(v.meals)} / 3',
      273,
      602 + shift,
      14,
      palette.ink,
      align: TextAlign.center,
      fit: 77,
    );
    for (var i = 0; i < 2; i++) {
      final x = 35 + 149.0 * i;
      final y = 624 + shift;
      instrumentBox(
        canvas,
        Rect.fromLTWH(x, y, 141, 49),
        3,
        _material,
        _border,
        1,
      );
      instrumentText(
        canvas,
        i == 0 ? 'TRAINING' : 'ACTIVITY',
        x + 9,
        y + 14,
        10,
        _ink,
      );
      paintInstrumentLcd(
        canvas,
        Rect.fromLTWH(x + 24, y + 20, 110, 24),
        palette,
        border: _lcdRim,
        strokeWidth: 1,
      );
      final state = i == 0
          ? (v.trainingRecorded ? 'COMPLETE' : 'NO DATA')
          : (v.steps == null ? 'NO DATA' : '${v.steps} steps');
      instrumentText(
        canvas,
        state,
        x + 79,
        y + 36,
        10,
        palette.ink,
        align: TextAlign.center,
        fit: 100,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SustainmentHousing oldDelegate) =>
      v != oldDelegate.v ||
      palette != oldDelegate.palette ||
      scale != oldDelegate.scale ||
      shift != oldDelegate.shift;
}

void _segments(
  Canvas canvas,
  double y,
  double height,
  int count,
  double width,
  List<({double low, double high, Color color})> intervals, {
  double left = 35,
  double span = 290,
}) {
  final paint = Paint();
  final pitch = span / count;
  for (var i = 0; i < count; i++) {
    final x = left + i * pitch;
    canvas.drawRect(
      Rect.fromLTWH(x, y, width, height),
      paint..color = _inactive,
    );
    for (final range in intervals) {
      final slice = sustainmentSegment(i, count, range.low, range.high);
      if (slice != null) {
        canvas.drawRect(
          Rect.fromLTRB(
            x + width * slice.left,
            y,
            x + width * slice.right,
            y + height,
          ),
          paint..color = range.color,
        );
      }
    }
  }
}

class _CalorieGauge extends CustomPainter {
  _CalorieGauge(
    this.palette,
    this.scale,
    this.v,
    this.sweep,
    this.elapsed,
    Listenable clock,
  ) : maximum = sustainmentMaximum(
        sustainmentRatio(v.calories, v.calorieTarget),
        200,
      ),
      super(repaint: clock);
  final BaseCampInstrumentPalette palette;
  final double scale;
  final BaseCampSustainmentValues v;
  final _Sweep<_Reading> sweep;
  final double Function() elapsed;
  final int maximum;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = sweep.value(elapsed()).amount;
    final ratio = sustainmentRatio(shown, v.calorieTarget);
    canvas.save();
    canvas.scale(scale);
    instrumentBox(
      canvas,
      const Rect.fromLTWH(35, 0, 290, 83),
      4,
      _bezel,
      _bezelBorder,
      1,
    );
    paintInstrumentLcd(
      canvas,
      const Rect.fromLTWH(40, 5, 280, 73),
      palette,
      border: palette.border,
      strokeWidth: .7,
    );
    instrumentText(canvas, 'CALORIES', 49, 19, 9, palette.muted);
    final actual = shown == null ? 'NO DATA' : _number(shown);
    instrumentText(
      canvas,
      actual,
      49,
      53,
      shown == null ? 18 : 34,
      palette.ink,
      fit: 166,
      verticalScale: .81,
    );
    instrumentText(
      canvas,
      '/ ${_goal(v.calorieTarget)} kcal',
      309,
      52,
      11,
      palette.ink,
      align: TextAlign.right,
      fit: 91,
    );
    instrumentText(canvas, 'TARGET RATIO', 49, 70, 10, palette.muted);
    instrumentText(
      canvas,
      _percent(ratio),
      309,
      70,
      13,
      palette.ink,
      align: TextAlign.right,
      fit: 112,
    );
    final limit = 100 / maximum;
    final fill = (ratio ?? 0) / maximum;
    _segments(canvas, 95, 17, 40, 5.6, [
      (low: 0, high: math.min(fill, limit), color: _green),
      (low: limit, high: fill, color: _amber),
    ]);
    double x(num percent) => 35 + 290 * percent / maximum;
    canvas.drawLine(
      Offset(x(100), 91),
      Offset(x(100), 117),
      instrumentStroke(_marker, 1.5),
    );
    instrumentText(canvas, '0', 35, 129, 9, _ink);
    instrumentText(
      canvas,
      '$maximum%',
      325,
      129,
      9,
      _ink,
      align: TextAlign.right,
    );
    final targetX = x(100);
    // Preserve 0 and 100% even when the maximum makes their anchors close.
    final labelY = targetX < 73 ? 118.0 : 129.0;
    instrumentText(
      canvas,
      '100%',
      targetX,
      labelY,
      9,
      _ink,
      align: targetX < 53 ? TextAlign.left : TextAlign.center,
    );
    for (var mark = 200; mark < maximum; mark += 100) {
      final position = x(mark);
      if (position - targetX > 43 &&
          325 - position > 63 &&
          (mark == 200 || 29000 / maximum > 43)) {
        instrumentText(
          canvas,
          '$mark%',
          position,
          129,
          9,
          _ink,
          align: TextAlign.center,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CalorieGauge oldDelegate) =>
      palette != oldDelegate.palette ||
      v != oldDelegate.v ||
      scale != oldDelegate.scale;
}

class _PfcGauge extends CustomPainter {
  _PfcGauge(
    this.scale,
    this.sweep,
    this.revealFrom,
    this.elapsed,
    Listenable clock,
  ) : super(repaint: clock);
  final double scale;
  final _Sweep<_Composition?> sweep;
  final double revealFrom;
  final double Function() elapsed;

  @override
  void paint(Canvas canvas, Size size) {
    final now = elapsed();
    final ratios = _shares(_components(sweep.value(now)));
    final reveal = revealFrom + (1 - revealFrom) * sweep.progress(now);
    final intervals = <({double low, double high, Color color})>[];
    var bound = 0.0;
    if (ratios != null) {
      for (var i = 0; i < 3; i++) {
        final next = i == 2 ? 1.0 : bound + ratios[i];
        intervals.add((
          low: bound,
          high: math.min(next, reveal),
          color: _pfcColors[i],
        ));
        bound = next;
      }
    }
    canvas.save();
    canvas.scale(scale);
    _segments(canvas, 1, 20, 36, 6, intervals);
    if (ratios == null) {
      instrumentText(
        canvas,
        'NO DATA',
        180,
        16,
        8,
        _ink,
        align: TextAlign.center,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PfcGauge oldDelegate) =>
      scale != oldDelegate.scale || revealFrom != oldDelegate.revealFrom;
}

class _WaterGauge extends CustomPainter {
  _WaterGauge(
    this.palette,
    this.scale,
    this.v,
    this.maximum,
    this.shift,
    this.sweep,
    this.elapsed,
    Listenable clock,
  ) : super(repaint: clock);
  final BaseCampInstrumentPalette palette;
  final double scale, shift;
  final BaseCampSustainmentValues v;
  final int maximum;
  final _Sweep<_Reading> sweep;
  final double Function() elapsed;

  @override
  void paint(Canvas canvas, Size size) {
    final value = sweep.value(elapsed()).amount;
    final ratio = sustainmentRatio(value, v.waterTarget);
    canvas.save();
    canvas.scale(scale);
    paintInstrumentLcd(
      canvas,
      const Rect.fromLTWH(35, 2, 198, 36),
      palette,
      border: _lcdRim,
      strokeWidth: 2,
      radius: 3,
      gridInset: const Rect.fromLTWH(37, 4, 194, 32),
    );
    instrumentText(
      canvas,
      '${_number(value)} / ${_goal(v.waterTarget)}',
      44,
      26,
      17,
      palette.ink,
      fit: 158,
    );
    instrumentText(
      canvas,
      'ml',
      225,
      26,
      9,
      palette.ink,
      align: TextAlign.right,
    );
    _segments(canvas, 47 + shift, 13, 30, 7.5, [
      (low: 0, high: (ratio ?? 0) / maximum, color: _mint),
    ]);
    if (maximum > 100) {
      final x = 35 + 290 * 100 / maximum;
      canvas.drawLine(
        Offset(x, 44 + shift),
        Offset(x, 62 + shift),
        instrumentStroke(_marker, 1),
      );
      instrumentText(canvas, '0', 35, 74 + shift, 8, _ink);
      instrumentText(
        canvas,
        '100%',
        x,
        74 + shift,
        8,
        _ink,
        align: x < 57 ? TextAlign.left : TextAlign.center,
      );
      instrumentText(
        canvas,
        '$maximum%',
        325,
        74 + shift,
        8,
        _ink,
        align: TextAlign.right,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WaterGauge oldDelegate) =>
      palette != oldDelegate.palette ||
      v != oldDelegate.v ||
      scale != oldDelegate.scale ||
      shift != oldDelegate.shift;
}

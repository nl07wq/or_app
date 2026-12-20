import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable, setEquals;

import '../../../../core/services/device_settings_controller.dart';
import '../../../operation_date/services/japanese_holiday_reference_service.dart';
import '../../../reminders/repository/reminder_repository.dart';
import '../../../schedule/models/schedule_plan_revision.dart';
import '../../../schedule/repository/schedule_repository.dart';
import 'base_camp_command_events.dart';
import 'base_camp_access_key.dart';
import '../base_camp_retro_theme.dart';
import 'base_camp_expanded_terminal.dart';

const _panel = Color(0xff191f15);
const _panelBorder = Color(0xff48513c);
const _mount = Color(0xff252e20);
const _mountBorder = Color(0xff535f46);
const _bezel = Color(0xff0c120a);
const _rim = Color(0xff657251);
const _label = Color(0xffb5c39b);
const _section = Color(0xffa4af90);
const _secondary = Color(0xff9ca88b);
const _tick = Color(0xff899777);
const _nowColor = Color(0xffd7d9b1);
const _colors = [Color(0xff779455), Color(0xffb6d578), Color(0xffd4b65d)];
const _sweep = Duration(milliseconds: 400);

DateTime commandTokyoNow(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 9));

int commandLitSeconds(int second, double progress) =>
    (second * progress.clamp(0, 1)).floor();

Color commandWeekdayColor(
  DateTime date,
  JapaneseHolidayMatch holiday,
  BaseCampInstrumentPalette palette,
) {
  final dark = palette == BaseCampInstrumentPalette.dark;
  if (holiday == JapaneseHolidayMatch.holiday ||
      date.weekday == DateTime.sunday) {
    return dark ? const Color(0xfff07878) : const Color(0xffa52d32);
  }
  if (date.weekday == DateTime.saturday) {
    return dark ? const Color(0xff78acf0) : const Color(0xff315d9c);
  }
  return palette.ink;
}

class BaseCampCommandSource extends StatefulWidget {
  const BaseCampCommandSource({
    super.key,
    required this.operationDate,
    required this.intent,
    required this.schedules,
    required this.reminders,
    required this.onShrink,
    required this.onCalendar,
    required this.onCommand,
  });
  final String operationDate;
  final String? intent;
  final ScheduleRepository schedules;
  final ReminderRepository reminders;
  final VoidCallback onShrink, onCalendar, onCommand;

  @override
  State<BaseCampCommandSource> createState() => _BaseCampCommandSourceState();
}

class _BaseCampCommandSourceState extends State<BaseCampCommandSource> {
  late Future<({String date, List<CommandEvent> events})> _events;
  late Future<JapaneseHolidayDataStatus> _holidays;

  @override
  void initState() {
    super.initState();
    _events = _read();
    _holidays = JapaneseHolidayReferenceService.instance.load();
    schedulePlanRevisionNotifier.addListener(_refreshEvents);
    JapaneseHolidayReferenceService.cacheRevision.addListener(_refreshHolidays);
  }

  @override
  void didUpdateWidget(BaseCampCommandSource oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.operationDate != oldWidget.operationDate) _events = _read();
  }

  Future<({String date, List<CommandEvent> events})> _read() async {
    final date = widget.operationDate;
    return (
      date: date,
      events: await loadCommandEvents(date, widget.schedules, widget.reminders),
    );
  }

  void _refreshEvents() {
    final next = _read();
    setState(() {
      _events = next;
    });
  }

  void _refreshHolidays() {
    final next = JapaneseHolidayReferenceService.instance.load();
    setState(() {
      _holidays = next;
    });
  }

  @override
  void dispose() {
    schedulePlanRevisionNotifier.removeListener(_refreshEvents);
    JapaneseHolidayReferenceService.cacheRevision.removeListener(
      _refreshHolidays,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _events,
    builder: (context, data) => FutureBuilder(
      future: _holidays,
      builder: (context, holiday) => ValueListenableBuilder(
        valueListenable: DeviceSettingsController.instance,
        builder: (context, settings, _) => BaseCampExpandedCommand(
          date: widget.operationDate,
          intent: widget.intent,
          events: data.data?.date == widget.operationDate
              ? data.data!.events
              : const [],
          scheduleUnavailable: data.hasError,
          holiday:
              holiday.data?.snapshot?.classify(widget.operationDate) ??
              JapaneseHolidayMatch.unavailable,
          negative: settings.baseCampLcdNegative,
          onShrink: widget.onShrink,
          onCalendar: widget.onCalendar,
          onCommand: widget.onCommand,
        ),
      ),
    ),
  );
}

class BaseCampExpandedCommand extends StatefulWidget {
  const BaseCampExpandedCommand({
    super.key,
    required this.date,
    required this.events,
    required this.intent,
    required this.holiday,
    required this.negative,
    required this.onShrink,
    required this.onCalendar,
    required this.onCommand,
    this.clock = DateTime.now,
    this.scheduleUnavailable = false,
  });
  final String date;
  final List<CommandEvent> events;
  final String? intent;
  final JapaneseHolidayMatch holiday;
  final bool negative, scheduleUnavailable;
  final VoidCallback onShrink, onCalendar, onCommand;
  final DateTime Function() clock;

  @override
  State<BaseCampExpandedCommand> createState() =>
      _BaseCampExpandedCommandState();
}

class _BaseCampExpandedCommandState extends State<BaseCampExpandedCommand>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _time = ValueNotifier(commandTokyoNow(widget.clock()));
  late final _opening = AnimationController(vsync: this, duration: _sweep);
  late final _eventSweep = AnimationController(vsync: this, duration: _sweep);
  late final _intentSweep = AnimationController(vsync: this, duration: _sweep);
  late final _clockFrames = Listenable.merge([_time, _opening]);
  late final _gridFrames = Listenable.merge([_time, _eventSweep]);
  late CommandGrid _grid = CommandGrid(widget.events);
  late Set<String> _newEvents = {
    for (final event in widget.events) event.visualKey,
  };
  Timer? _timer;
  bool _visible = false, _opened = false, _reduced = false;
  bool _foreground = true;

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
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _syncVisibility();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (mounted) _syncVisibility();
  }

  void _syncVisibility() {
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.of(context).accessibleNavigation;
    final visible =
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (!visible || _reduced) {
      _opening.value = _eventSweep.value = _intentSweep.value = 1;
    }
    if (!visible) {
      _visible = false;
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (!_visible) {
      _visible = true;
      _sample();
    }
    if (!_opened) {
      _opened = true;
      if (!_reduced) {
        _opening.forward(from: 0);
        _eventSweep.forward(from: 0);
        _intentSweep.forward(from: 0);
      }
    }
  }

  void _sample() {
    final sampled = widget.clock();
    _time.value = commandTokyoNow(sampled);
    final elapsed = sampled.millisecond * 1000 + sampled.microsecond;
    _timer = Timer(Duration(microseconds: 1000000 - elapsed), _sample);
  }

  @override
  void didUpdateWidget(BaseCampExpandedCommand oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = {for (final event in oldWidget.events) event.visualKey};
    final after = {for (final event in widget.events) event.visualKey};
    if (!setEquals(before, after) || oldWidget.date != widget.date) {
      _grid = CommandGrid(widget.events);
      _newEvents = after.difference(before);
      if (_visible && !_reduced && _newEvents.isNotEmpty) {
        _eventSweep.forward(from: 0);
      } else {
        _eventSweep.value = 1;
      }
    }
    if (oldWidget.intent != widget.intent) {
      if (_visible && !_reduced) {
        _intentSweep.forward(from: 0);
      } else {
        _intentSweep.value = 1;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _time.dispose();
    _opening.dispose();
    _eventSweep.dispose();
    _intentSweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.negative
        ? BaseCampInstrumentPalette.dark
        : BaseCampInstrumentPalette.light;
    final date = DateTime.tryParse(widget.date);
    final ordered = List<CommandEvent>.of(widget.events)
      ..sort(compareCommandEvents);
    return BaseCampExpandedViewport(
      scrollKey: const ValueKey('base-camp-expanded-command-scroll'),
      builder: (scale) => Column(
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _CommandFrame(scale)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  35 * scale,
                  73 * scale,
                  35 * scale,
                  32 * scale,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 178 * 290 / 340 * scale,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const ValueKey('base-camp-command-clock'),
                          painter: CommandClockPainter(
                            palette,
                            date,
                            widget.holiday,
                            _time,
                            _opening,
                            _clockFrames,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 14 * scale),
                    _printed('DAILY OPERATION GRID', scale),
                    SizedBox(height: 7 * scale),
                    if (widget.events.any((event) => event.allDay))
                      Padding(
                        padding: EdgeInsets.only(bottom: 6 * scale),
                        child: _printed('ALL DAY', scale),
                      ),
                    for (final event in ordered.where((event) => event.allDay))
                      Padding(
                        padding: EdgeInsets.only(bottom: 4 * scale),
                        child: _EventRow(event, palette, scale),
                      ),
                    SizedBox(
                      height: (139 + 35 * (_grid.laneCount - 3)) * scale,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const ValueKey('base-camp-command-grid'),
                          painter: _TimelinePainter(
                            scale,
                            _grid,
                            widget.date,
                            _time,
                            _eventSweep,
                            _newEvents,
                            _gridFrames,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 8 * scale),
                    ValueListenableBuilder(
                      valueListenable: _time,
                      builder: (context, now, _) {
                        final today = commandDateKey(now) == widget.date;
                        final current =
                            now.hour * 60 + now.minute + now.second / 60;
                        final next = ordered
                            .where(
                              (event) =>
                                  event.timed &&
                                  !event.completed &&
                                  event.start! >= 0 &&
                                  (!today || event.start! >= current),
                            )
                            .firstOrNull;
                        final minutes = _grid.workMinutes;
                        final work = minutes % 60 == 0
                            ? '${minutes ~/ 60}H'
                            : '${minutes ~/ 60}H ${commandTwo(minutes % 60)}M';
                        return Row(
                          children: [
                            Expanded(
                              child: _printed('WORK $work', scale, size: 9),
                            ),
                            _printed(
                              '${today ? 'NEXT' : 'FIRST'} ${next?.shortTime ?? '--:--'}',
                              scale,
                              size: 9,
                            ),
                          ],
                        );
                      },
                    ),
                    SizedBox(height: 12 * scale),
                    if (widget.events.isEmpty)
                      _printed(
                        widget.scheduleUnavailable
                            ? 'SCHEDULE UNAVAILABLE'
                            : 'NO SCHEDULE',
                        scale,
                      ),
                    for (final event in ordered.where((event) => !event.allDay))
                      Padding(
                        padding: EdgeInsets.only(bottom: 4 * scale),
                        child: _EventRow(event, palette, scale),
                      ),
                    SizedBox(height: 13 * scale),
                    _printed('COMMANDER INTENT', scale),
                    SizedBox(height: 6 * scale),
                    _Intent(
                      text: widget.intent ?? 'NO COMMAND DATA',
                      palette: palette,
                      scale: scale,
                      animation: _intentSweep,
                    ),
                  ],
                ),
              ),
              BaseCampTerminalShrink(
                scale: scale,
                label: 'base-camp-shrink-command',
                tooltip: 'Shrink command schedule',
                onPressed: widget.onShrink,
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(12 * scale, 4 * scale, 12 * scale, 10),
            child: Row(
              children: [
                Expanded(
                  child: BaseCampAccessKey(
                    label: 'CALENDAR',
                    onPressed: widget.onCalendar,
                  ),
                ),
                SizedBox(width: 8 * scale),
                Expanded(
                  child: BaseCampAccessKey(
                    label: 'COMMAND CENTER',
                    onPressed: widget.onCommand,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _textStyle(
  double scale,
  double size,
  Color color, {
  double? height,
}) => TextStyle(
  fontFamily: baseCampPixelFontFamily,
  fontFamilyFallback: const [baseCampJapaneseFontFallback, 'sans-serif'],
  fontSize: size * scale,
  color: color,
  height: height,
);

Widget _printed(String label, double scale, {double size = 10}) =>
    Text(label, style: _textStyle(scale, size, _section, height: 1.25));

class _CommandFrame extends CustomPainter {
  const _CommandFrame(this.scale);
  final double scale;
  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height / scale + 47;
    canvas.save();
    canvas.scale(scale);
    canvas.translate(0, -47);
    instrumentBox(
      canvas,
      Rect.fromLTRB(10, 57, 350, bottom - 2),
      12,
      const Color(0xff292f20),
      const Color(0xff858d68),
      2,
    );
    canvas.drawRRect(
      instrumentRounded(Rect.fromLTRB(15, 62, 345, bottom - 7), 9),
      instrumentStroke(const Color(0xff626c4d), 1),
    );
    for (final x in [21.0, 339.0]) {
      for (final y in [69.0, bottom - 14]) {
        canvas.drawCircle(
          Offset(x, y),
          2,
          Paint()..color = const Color(0xff9ba482),
        );
      }
    }
    instrumentBox(
      canvas,
      Rect.fromLTRB(23, 108, 337, bottom - 22),
      5,
      _panel,
      _panelBorder,
      1,
    );
    consoleInstrumentText(
      canvas,
      'COMMAND / SCHEDULE',
      25,
      93,
      17,
      const Color(0xffe3e0c8),
      fit: 277,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CommandFrame oldDelegate) => oldDelegate.scale != scale;
}

const _dateLcd = Rect.fromLTWH(17, 34, 120, 60);
const _timeLcd = Rect.fromLTWH(156, 34, 167, 60);
final _secondsSegments = List.generate(
  60,
  (i) => Rect.fromLTWH(17 + i * 5.1, 128, 3.6, 13),
);

@visibleForTesting
class CommandClockPainter extends CustomPainter {
  CommandClockPainter(
    this.palette,
    this.date,
    this.holiday,
    this.time,
    this.opening,
    Listenable frames,
  ) : super(repaint: frames);
  final BaseCampInstrumentPalette palette;
  final DateTime? date;
  final JapaneseHolidayMatch holiday;
  final ValueListenable<DateTime> time;
  final Animation<double> opening;

  int get lit => commandLitSeconds(time.value.second, opening.value);

  @override
  void paint(Canvas canvas, Size size) {
    final now = time.value;
    canvas.save();
    canvas.scale(size.width / 340);
    instrumentBox(
      canvas,
      const Rect.fromLTWH(1, 1, 338, 176),
      5,
      _panel,
      _panelBorder,
      1,
    );
    consoleInstrumentText(
      canvas,
      'OPERATION DATE',
      12,
      20,
      10,
      _label,
      fit: 130,
    );
    consoleInstrumentText(canvas, 'LOCAL TIME', 153, 20, 10, _label);
    consoleInstrumentText(
      canvas,
      'JST',
      327,
      20,
      9,
      _label,
      align: TextAlign.right,
    );
    instrumentBox(
      canvas,
      const Rect.fromLTWH(12, 29, 130, 70),
      4,
      _bezel,
      _rim,
      2,
    );
    instrumentBox(
      canvas,
      const Rect.fromLTWH(151, 29, 177, 70),
      4,
      _bezel,
      _rim,
      2,
    );
    for (final box in [_dateLcd, _timeLcd]) {
      paintInstrumentLcd(
        canvas,
        box,
        palette,
        border: palette.border,
        strokeWidth: .7,
      );
    }
    final fill = Paint()..color = palette.ink;
    final off = Paint()..color = palette.inactive;
    void digits(String raw, List<double> xs, double y, double scale) {
      for (var i = 0; i < raw.length; i++) {
        canvas.save();
        canvas.translate(xs[i], y);
        canvas.scale(scale);
        paintInstrumentDigit(canvas, int.parse(raw[i]), fill, off);
        canvas.restore();
      }
    }

    if (date case final selected?) {
      consoleInstrumentText(
        canvas,
        selected.year.toString().padLeft(4, '0'),
        25,
        48,
        11,
        palette.ink,
      );
      final weekday = const [
        'MON',
        'TUE',
        'WED',
        'THU',
        'FRI',
        'SAT',
        'SUN',
      ][selected.weekday - 1];
      consoleInstrumentText(
        canvas,
        weekday,
        128,
        48,
        11,
        commandWeekdayColor(selected, holiday, palette),
        align: TextAlign.right,
      );
      digits(
        '${commandTwo(selected.month)}${commandTwo(selected.day)}',
        [24, 49, 81, 106],
        53,
        .79,
      );
      canvas.drawRRect(
        instrumentRounded(const Rect.fromLTWH(74, 83, 4, 4), .5),
        fill,
      );
    } else {
      consoleInstrumentText(
        canvas,
        'NO DATA',
        77,
        70,
        10,
        palette.muted,
        align: TextAlign.center,
      );
    }
    digits(
      '${commandTwo(now.hour)}${commandTwo(now.minute)}',
      [164, 191, 227, 254],
      41,
      .96,
    );
    for (final y in [53.0, 70.0]) {
      canvas.drawCircle(Offset(218, y), 2.3, fill);
    }
    digits(commandTwo(now.second), [290, 305], 57, .55);
    consoleInstrumentText(
      canvas,
      'SEC',
      305,
      89,
      7,
      palette.muted,
      align: TextAlign.center,
    );
    consoleInstrumentText(canvas, 'SECOND PROGRESS', 12, 116, 9, _secondary);
    instrumentBox(
      canvas,
      const Rect.fromLTWH(12, 123, 316, 23),
      3,
      const Color(0xff0e160c),
      _rim,
      1,
    );
    final bar = Paint();
    final count = commandLitSeconds(now.second, opening.value);
    for (var i = 0; i < _secondsSegments.length; i++) {
      canvas.drawRect(
        _secondsSegments[i],
        bar
          ..color = i < count
              ? const Color(0xffb6d578)
              : const Color(0xff35442c),
      );
    }
    for (var second = 0; second <= 60; second += 15) {
      final x = 17 + 306 * second / 60;
      canvas.drawLine(
        Offset(x, 149),
        Offset(x, 154),
        instrumentStroke(_tick, 1),
      );
      consoleInstrumentText(
        canvas,
        commandTwo(second),
        x,
        166,
        9,
        _label,
        align: second == 0
            ? TextAlign.left
            : second == 60
            ? TextAlign.right
            : TextAlign.center,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CommandClockPainter oldDelegate) =>
      date != oldDelegate.date ||
      palette != oldDelegate.palette ||
      holiday != oldDelegate.holiday;
}

final _hours = List.generate(25, (i) => commandTimeX(i * 60) - 35);

class _TimelinePainter extends CustomPainter {
  _TimelinePainter(
    this.scale,
    this.grid,
    this.date,
    this.time,
    this.sweep,
    this.newEvents,
    Listenable frames,
  ) : super(repaint: frames);
  final double scale;
  final CommandGrid grid;
  final String date;
  final ValueListenable<DateTime> time;
  final Animation<double> sweep;
  final Set<String> newEvents;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final height = size.height / scale;
    instrumentBox(
      canvas,
      Rect.fromLTWH(0, 0, 290, height),
      3,
      const Color(0xff10170e),
      _rim,
      1,
    );
    final minor = instrumentStroke(const Color(0xff283c24), .5);
    final major = instrumentStroke(const Color(0xff526647), 1);
    for (var hour = 0; hour <= 24; hour++) {
      final x = _hours[hour];
      canvas.drawLine(
        Offset(x, 21),
        Offset(x, height - 6),
        hour % 6 == 0 ? major : minor,
      );
      if (hour % 6 == 0) {
        consoleInstrumentText(
          canvas,
          commandTwo(hour),
          x,
          15,
          9,
          _label,
          align: hour == 0
              ? TextAlign.left
              : hour == 24
              ? TextAlign.right
              : TextAlign.center,
        );
      }
    }
    for (final placement in grid.placements) {
      final e = placement.event;
      final x = commandTimeX(e.start!.clamp(0, 1440)) - 35;
      final y = 26 + 35.0 * placement.lane;
      final color = _colors[e.kind.index];
      final t = newEvents.contains(e.visualKey) ? sweep.value : 1.0;
      if (e.interval) {
        final end = commandTimeX(e.end!.clamp(0, 1440)) - 35;
        final width = (end - x) * t;
        if (width <= 0) continue;
        canvas.drawRRect(
          instrumentRounded(Rect.fromLTWH(x, y, width, 20), 2),
          Paint()..color = color,
        );
        final title = e.kind == CommandEventKind.work ? 'WORK' : e.title;
        if (width >= title.characters.length * 8 + 8) {
          consoleInstrumentText(
            canvas,
            title,
            x + 4,
            y + 13,
            8,
            _bezel,
            fit: width - 8,
          );
        }
        if (e.start! < 0) _arrow(canvas, x, y + 10, false, color);
        if (e.end! > 1440 && t == 1) _arrow(canvas, end, y + 10, true, color);
      } else {
        final ink = color.withValues(alpha: t);
        canvas.drawLine(
          Offset(x, y + 3),
          Offset(x, y + 21),
          instrumentStroke(ink, 2),
        );
        canvas.drawRect(Rect.fromLTWH(x - 3, y, 6, 6), Paint()..color = ink);
      }
    }
    final now = time.value;
    if (commandDateKey(now) == date) {
      final x = commandTimeX(now.hour * 60 + now.minute + now.second / 60) - 35;
      final line = instrumentStroke(_nowColor, 1.5);
      for (var y = 21.0; y < height - 6; y += 5) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 3, height - 6)),
          line,
        );
      }
    }
    canvas.restore();
  }

  void _arrow(Canvas canvas, double x, double y, bool right, Color color) {
    final dx = right ? 1 : -1;
    final path = Path()
      ..moveTo(x + dx * 4, y)
      ..lineTo(x, y - 4)
      ..lineTo(x, y + 4)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) =>
      scale != oldDelegate.scale ||
      grid != oldDelegate.grid ||
      date != oldDelegate.date ||
      newEvents != oldDelegate.newEvents;
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event, this.palette, this.scale);
  final CommandEvent event;
  final BaseCampInstrumentPalette palette;
  final double scale;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _mount,
      border: Border.all(color: _mountBorder),
      borderRadius: BorderRadius.circular(2 * scale),
    ),
    constraints: BoxConstraints(minHeight: 25 * scale),
    padding: EdgeInsets.fromLTRB(6 * scale, 4 * scale, 5 * scale, 4 * scale),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 5.5 * scale, right: 6 * scale),
          child: Container(
            height: 6 * scale,
            width: 6 * scale,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _colors[event.kind.index],
            ),
          ),
        ),
        SizedBox(
          width: 50 * scale,
          height: 17 * scale,
          child: _LcdBox(
            palette,
            scale,
            1,
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  event.shortTime,
                  style: _textStyle(scale, 10, palette.ink),
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: 7 * scale),
        Expanded(
          child: _LcdBox(
            palette,
            scale,
            1,
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 8 * scale,
                vertical: 2 * scale,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: _textStyle(scale, 10, palette.ink, height: 1.3),
                  ),
                  if (event.fullInterval case final details?)
                    Text(
                      details,
                      style: _textStyle(scale, 8, palette.muted, height: 1.4),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _LcdBox extends StatelessWidget {
  const _LcdBox(this.palette, this.scale, this.radius, this.child);
  final BaseCampInstrumentPalette palette;
  final double scale, radius;
  final Widget child;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _LcdBackground(palette, scale, radius),
    child: child,
  );
}

class _LcdBackground extends CustomPainter {
  const _LcdBackground(this.palette, this.scale, this.radius);
  final BaseCampInstrumentPalette palette;
  final double scale, radius;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    paintInstrumentLcd(
      canvas,
      Rect.fromLTWH(0, 0, size.width / scale, size.height / scale),
      palette,
      border: palette.border,
      strokeWidth: .6,
      radius: radius,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LcdBackground oldDelegate) =>
      palette != oldDelegate.palette ||
      scale != oldDelegate.scale ||
      radius != oldDelegate.radius;
}

class _Intent extends StatelessWidget {
  const _Intent({
    required this.text,
    required this.palette,
    required this.scale,
    required this.animation,
  });
  final String text;
  final BaseCampInstrumentPalette palette;
  final double scale;
  final Animation<double> animation;

  static final _japanese = RegExp(
    r'[々〆〇\u3040-\u30ff\u31f0-\u31ff\u3400-\u4dbf\u4e00-\u9fff'
    r'\uf900-\ufaff\uff66-\uff9f\u{20000}-\u{323af}]+',
    unicode: true,
  );

  TextSpan _body(Color color) {
    const japanese = TextStyle(
      fontFamily: 'MPlus1Code',
      fontFamilyFallback: [baseCampJapaneseFontFallback, 'sans-serif'],
      fontWeight: FontWeight.w700,
      fontVariations: [FontVariation('wght', 700)],

      locale: Locale('ja'),
    );
    final runs = <TextSpan>[];
    var start = 0;
    for (final match in _japanese.allMatches(text)) {
      if (start < match.start) {
        runs.add(TextSpan(text: text.substring(start, match.start)));
      }
      runs.add(TextSpan(text: match.group(0), style: japanese));
      start = match.end;
    }
    if (start < text.length) runs.add(TextSpan(text: text.substring(start)));
    return TextSpan(
      style: _textStyle(scale, 11, color, height: 19 / 11),
      children: runs,
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(palette.ink);
    final textScaler = MediaQuery.textScalerOf(context);
    return Container(
      decoration: BoxDecoration(
        color: _bezel,
        border: Border.all(color: _rim),
        borderRadius: BorderRadius.circular(4 * scale),
      ),
      padding: EdgeInsets.all(5 * scale),
      child: _LcdBox(
        palette,
        scale,
        2,
        Padding(
          padding: EdgeInsets.all(10 * scale),
          child: Semantics(
            label: text,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _IntentReveal(text, body, textScaler, animation),
                child: ExcludeSemantics(
                  child: RichText(
                    key: const ValueKey('base-camp-commander-intent-body'),
                    text: TextSpan(
                      style: body.style!.copyWith(color: Colors.transparent),
                      children: body.children,
                    ),
                    textScaler: textScaler,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IntentReveal extends CustomPainter {
  _IntentReveal(this.text, this.body, this.textScaler, this.animation)
    : super(repaint: animation);
  final String text;
  final TextSpan body;
  final TextScaler textScaler;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final total = text.characters.length;
    final visible = text.characters
        .take((total * animation.value).floor())
        .toString()
        .length;
    if (visible == 0) return;
    final painter = TextPainter(
      text: body,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: size.width);
    if (visible == text.length) {
      painter.paint(canvas, Offset.zero);
    } else {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: visible),
      );
      final mask = Path();
      for (final box in boxes) {
        mask.addRect(box.toRect());
      }
      canvas.save();
      canvas.clipPath(mask);
      painter.paint(canvas, Offset.zero);
      canvas.restore();
    }
    painter.dispose();
  }

  @override
  bool shouldRepaint(_IntentReveal oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.body != body ||
      oldDelegate.textScaler != textScaler ||
      oldDelegate.animation != animation;
}

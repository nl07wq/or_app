import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/models/operation_civil_time.dart';
import '../../../core/widgets/operation_card.dart';

export '../../../core/models/operation_civil_time.dart';

/// The single time-selection surface shared by Schedule and Reminder editors.
Future<TimeOfDay?> showSharedTimePicker(
  BuildContext context, {
  required TimeOfDay initialTime,
}) => showDialog<TimeOfDay>(
  context: context,
  builder: (_) => OperationOrbitalTimePickerDialog(initialTime: initialTime),
);

/// The same orbital language used for a time-of-day, with period controls
/// removed for elapsed time. The returned [Duration] deliberately retains
/// duration semantics instead of ever becoming a wall-clock timestamp.
Future<Duration?> showSharedDurationPicker(
  BuildContext context, {
  required Duration initialDuration,
}) => showDialog<Duration>(
  context: context,
  builder: (_) => OperationOrbitalTimePickerDialog(
    initialTime: const TimeOfDay(hour: 0, minute: 0),
    durationMode: true,
    initialDuration: initialDuration,
  ),
);

/// A clock field with explicit next-day support.
Future<OperationCivilTime?> showSharedExtendedTimePicker(
  BuildContext context, {
  required OperationCivilTime initialTime,
  bool endOfDayOnly = false,
  int maxExtendedHour = 47,
}) => showDialog<OperationCivilTime>(
  context: context,
  builder: (_) => OperationOrbitalTimePickerDialog(
    initialTime: const TimeOfDay(hour: 0, minute: 0),
    civilInitialTime: initialTime,
    endOfDayOnly: endOfDayOnly,
    maxExtendedHour: maxExtendedHour,
  ),
);

/// Clock-face conversion kept separate from the dialog so 24:00 can never
/// leak into persisted [TimeOfDay] values.
class OperationOrbitalTimeMapping {
  const OperationOrbitalTimeMapping._();

  /// Positions are clockwise from the conventional 12 o'clock origin.
  /// Keeping the conversion shared by hit-testing and painting prevents the
  /// duration dial from ever showing a label at a different position than the
  /// value it selects.
  static int durationHourForDialPosition(int position) {
    assert(position >= 0 && position < 12);
    return position == 0 ? 12 : position;
  }

  static int durationDialPositionForHour(int hour) {
    assert(hour >= 0);
    return hour % 12;
  }
}

enum _OrbitalMode { hour, minute }

class OperationOrbitalTimePickerDialog extends StatefulWidget {
  const OperationOrbitalTimePickerDialog({
    super.key,
    required this.initialTime,
    this.durationMode = false,
    this.initialDuration,
    this.civilInitialTime,
    this.endOfDayOnly = false,
    this.maxExtendedHour = 47,
  });

  final TimeOfDay initialTime;
  final bool durationMode;
  final Duration? initialDuration;
  final OperationCivilTime? civilInitialTime;
  final bool endOfDayOnly;
  final int maxExtendedHour;

  @override
  State<OperationOrbitalTimePickerDialog> createState() =>
      _OperationOrbitalTimePickerDialogState();
}

class _OperationOrbitalTimePickerDialogState
    extends State<OperationOrbitalTimePickerDialog> {
  late int _hour24;
  int _dayOffset = 0;
  late int _minute;
  var _mode = _OrbitalMode.hour;
  var _keyboard = false;
  int? _activeDialPointer;
  var _hourGestureStartedOnValue = false;
  late final TextEditingController _hourController;
  late final TextEditingController _minuteController;

  bool get _isCivilMode => widget.civilInitialTime != null;
  bool get _pm => _hour24 >= 12;
  int get _dialHour => widget.durationMode ? _hour24 : _hour24 % 12;
  int get _maxClockHour => _isCivilMode ? widget.maxExtendedHour : 23;

  String _displayHourText() => (_hour24 + _dayOffset * 24).toString();

  int get _maxDayOffsetForHour => (_maxClockHour - _hour24) ~/ 24;

  OperationCivilTime? get _keyboardValue {
    final value = OperationCivilTime.tryParse(
      '${_hourController.text}:${_minuteController.text}',
      maxHour: widget.durationMode ? 9007199254740991 ~/ 60 : _maxClockHour,
    );
    if (widget.endOfDayOnly && value?.dayOffset == 1 && value?.minute != 0) {
      return null;
    }
    return value;
  }

  bool get _validKeyboard => _keyboardValue != null;

  @override
  void initState() {
    super.initState();
    _hour24 =
        widget.initialDuration?.inHours ??
        widget.civilInitialTime?.hourOfDay ??
        widget.initialTime.hour;
    _minute =
        widget.initialDuration?.inMinutes.remainder(60) ??
        widget.civilInitialTime?.minute ??
        widget.initialTime.minute;
    _dayOffset = widget.civilInitialTime?.dayOffset ?? 0;
    _hourController = TextEditingController(text: _displayHourText());
    _minuteController = TextEditingController(
      text: _minute.toString().padLeft(2, '0'),
    );
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  void _syncInputs() {
    _hourController.text = _displayHourText();
    _minuteController.text = _minute.toString().padLeft(2, '0');
  }

  void _applyKeyboardValue(OperationCivilTime value) {
    _hour24 = widget.durationMode ? value.hour : value.hourOfDay;
    _minute = value.minute;
    _dayOffset = widget.durationMode ? 0 : value.dayOffset;
  }

  void _setPeriod(bool pm) {
    if (_keyboard && !_validKeyboard) return;
    setState(() {
      if (_keyboard) _applyKeyboardValue(_keyboardValue!);
      _hour24 = OperationCivilTime.hourForDialPosition(_dialHour, pm: pm);
      if (_dayOffset > _maxDayOffsetForHour) _dayOffset = 0;
      _syncInputs();
    });
  }

  void _toggleNextDay() {
    if (_keyboard && !_validKeyboard) return;
    setState(() {
      if (_keyboard) _applyKeyboardValue(_keyboardValue!);
      _dayOffset = _dayOffset == 0 ? 1 : 0;
      if (widget.endOfDayOnly && _dayOffset == 1) {
        _hour24 = 0;
        _minute = 0;
      }
      _syncInputs();
    });
  }

  bool _updateDialValue(Offset local, Size size, _OrbitalMode mode) {
    final delta = local - Offset(size.width / 2, size.height / 2);
    if (delta.distance < size.width * .24) return false;
    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    setState(() {
      if (mode == _OrbitalMode.hour) {
        if (widget.durationMode) {
          final position = (angle / (math.pi * 2) * 12).round() % 12;
          _hour24 = OperationOrbitalTimeMapping.durationHourForDialPosition(
            position,
          );
        } else {
          final position = (angle / (math.pi * 2) * 12).round() % 12;
          _hour24 = OperationCivilTime.hourForDialPosition(position, pm: _pm);
        }
      } else {
        _minute = (angle / (math.pi * 2) * 60).round() % 60;
      }
      if (_dayOffset > _maxDayOffsetForHour ||
          (widget.endOfDayOnly && _minute != 0)) {
        _dayOffset = 0;
      }
      _syncInputs();
    });
    return true;
  }

  void _beginDialInteraction(PointerDownEvent event, Size size) {
    if (_activeDialPointer != null) return;
    _activeDialPointer = event.pointer;
    final modeAtStart = _mode;
    final selected = _updateDialValue(event.localPosition, size, modeAtStart);
    _hourGestureStartedOnValue = modeAtStart == _OrbitalMode.hour && selected;
  }

  void _moveDialInteraction(PointerMoveEvent event, Size size) {
    if (event.pointer != _activeDialPointer ||
        (!_hourGestureStartedOnValue && _mode == _OrbitalMode.hour)) {
      return;
    }
    _updateDialValue(event.localPosition, size, _mode);
  }

  void _completeDialInteraction(PointerUpEvent event) {
    if (event.pointer != _activeDialPointer) return;
    final enterMinute =
        _mode == _OrbitalMode.hour && _hourGestureStartedOnValue;
    _activeDialPointer = null;
    _hourGestureStartedOnValue = false;
    if (enterMinute) setState(() => _mode = _OrbitalMode.minute);
  }

  void _cancelDialInteraction(PointerCancelEvent event) {
    if (event.pointer != _activeDialPointer) return;
    _activeDialPointer = null;
    _hourGestureStartedOnValue = false;
  }

  void _toggleKeyboard() => setState(() {
    if (_keyboard && _validKeyboard) _applyKeyboardValue(_keyboardValue!);
    _keyboard = !_keyboard;
    _syncInputs();
  });

  void _confirm() {
    if (_keyboard) {
      final value = _keyboardValue;
      if (value == null) return;
      _applyKeyboardValue(value);
    }
    final Object result = widget.durationMode
        ? Duration(hours: _hour24, minutes: _minute)
        : _isCivilMode
        ? OperationCivilTime(hour: _hour24 + _dayOffset * 24, minute: _minute)
        : TimeOfDay(hour: _hour24, minute: _minute);
    Navigator.of(context).pop(result);
  }

  bool get _classicTerminal =>
      Theme.of(
        context,
      ).extension<OperationSurfaceTheme>()?.useClassicTerminal ??
      false;

  ColorScheme get _scheme => Theme.of(context).colorScheme;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scheme = _scheme;
    final classicTerminal = _classicTerminal;
    final width = math.min(media.size.width - 32, 360.0);
    final maxHeight = math.min(
      media.size.height - media.padding.vertical - 24,
      555.0,
    );
    return SafeArea(
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        backgroundColor: classicTerminal ? scheme.surface : Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: BoxConstraints.tightFor(
            width: width,
          ).copyWith(maxHeight: maxHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: classicTerminal
                  ? scheme.surface
                  : const Color(0xff071521).withValues(alpha: .96),
              borderRadius: BorderRadius.circular(classicTerminal ? 4 : 24),
              border: Border.all(
                color: classicTerminal
                    ? scheme.outline
                    : const Color(0xff36c5e5).withValues(alpha: .65),
              ),
              boxShadow: classicTerminal
                  ? null
                  : const [BoxShadow(color: Color(0x33000000), blurRadius: 18)],
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(classicTerminal ? 3 : 23),
                border: Border.all(
                  color: classicTerminal
                      ? scheme.outlineVariant
                      : const Color(0xff2c7295).withValues(alpha: .22),
                  width: .65,
                ),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _header(),
                    const SizedBox(height: 4),
                    _readout(),
                    const SizedBox(height: 8),
                    if (!widget.durationMode) ...[
                      _periodSegment(),
                      const SizedBox(height: 8),
                    ],
                    _modeCaption(),
                    const SizedBox(height: 5),
                    _keyboard ? _keyboardInput() : _dial(width),
                    const SizedBox(height: 7),
                    _footer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final scheme = _scheme;
    final classicTerminal = _classicTerminal;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Text(
            'SELECT TIME',
            style: TextStyle(
              color: classicTerminal
                  ? scheme.onSurface
                  : const Color(0xff7dddf3),
              fontSize: 15,
              letterSpacing: 1.4,
              fontFamily: 'ShareTechMono',
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Close',
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(
              Icons.close_rounded,
              color: classicTerminal
                  ? scheme.onSurface
                  : const Color(0xffb8eafa),
            ),
          ),
        ],
      ),
    );
  }

  Widget _readout() => SizedBox(
    height: 82,
    child: Row(
      children: [
        Expanded(
          child: _ReadoutModule(
            key: const ValueKey('orbital-time-picker-hour'),
            value: _displayHourText().padLeft(2, '0'),
            active: _mode == _OrbitalMode.hour,
            onTap: () => setState(() => _mode = _OrbitalMode.hour),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            ':',
            style: TextStyle(
              color: _classicTerminal
                  ? _scheme.onSurface
                  : const Color(0xffc6f5ff),
              fontSize: 38,
              fontWeight: FontWeight.w300,
            ),
          ),
        ),
        Expanded(
          child: _ReadoutModule(
            key: const ValueKey('orbital-time-picker-minute'),
            value: _minute.toString().padLeft(2, '0'),
            active: _mode == _OrbitalMode.minute,
            onTap: () => setState(() => _mode = _OrbitalMode.minute),
          ),
        ),
      ],
    ),
  );

  Widget _periodSegment() => SizedBox(
    height: 46,
    child: Row(
      children: [
        Expanded(
          child: _PeriodCell(
            key: const ValueKey('orbital-time-picker-am'),
            label: 'AM  /  0–11',
            active: !_pm,
            pm: false,
            onTap: () => _setPeriod(false),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: _PeriodCell(
            key: const ValueKey('orbital-time-picker-pm'),
            label: 'PM  /  12–23',
            active: _pm,
            pm: true,
            onTap: () => _setPeriod(true),
          ),
        ),
      ],
    ),
  );

  Widget _modeCaption() => Row(
    children: [
      Expanded(
        child: Container(
          height: 1,
          color: _classicTerminal
              ? _scheme.outlineVariant
              : const Color(0xff55cfe9).withValues(alpha: .28),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Text(
          _mode == _OrbitalMode.hour
              ? (widget.durationMode ? 'DURATION HOUR' : 'HOUR SELECT')
              : 'MINUTE SELECT',
          style: TextStyle(
            color: _classicTerminal
                ? _scheme.onSurface
                : const Color(0xff74def4),
            fontSize: 12,
            letterSpacing: 1.2,
            fontFamily: 'ShareTechMono',
          ),
        ),
      ),
      Expanded(
        child: Container(
          height: 1,
          color: _classicTerminal
              ? _scheme.outlineVariant
              : const Color(0xff55cfe9).withValues(alpha: .28),
        ),
      ),
    ],
  );

  Widget _dial(double dialogWidth) {
    final diameter = math.min(254.0, dialogWidth - 34);
    return SizedBox(
      key: const ValueKey('orbital-time-picker-dial'),
      width: diameter,
      height: diameter,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) =>
            _beginDialInteraction(event, Size.square(diameter)),
        onPointerMove: (event) =>
            _moveDialInteraction(event, Size.square(diameter)),
        onPointerUp: _completeDialInteraction,
        onPointerCancel: _cancelDialInteraction,
        child: CustomPaint(
          painter: _OrbitalClockPainter(
            pm: _pm,
            mode: _mode,
            hour: _dialHour,
            minute: _minute,
            durationMode: widget.durationMode,
            classicTerminal: _classicTerminal,
            terminalScheme: _scheme,
          ),
        ),
      ),
    );
  }

  Widget _keyboardInput() => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 14),
    child: Row(
      children: [
        Expanded(
          child: _NumericInput(
            label: widget.durationMode
                ? 'DURATION HOUR (0+)'
                : _isCivilMode
                ? 'HOUR (00–$_maxClockHour)'
                : 'HOUR (00–23)',
            controller: _hourController,
            valid: _validKeyboard,
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _NumericInput(
            label: 'MINUTE (00–59)',
            controller: _minuteController,
            valid: _validKeyboard,
            onChanged: (_) => setState(() {}),
          ),
        ),
      ],
    ),
  );

  Widget _footer() => SizedBox(
    height: 54,
    child: Row(
      children: [
        IconButton(
          key: const ValueKey('orbital-time-picker-keyboard'),
          tooltip: 'Keyboard input',
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          onPressed: _toggleKeyboard,
          icon: Icon(
            _keyboard ? Icons.schedule_rounded : Icons.keyboard_rounded,
            color: _classicTerminal
                ? _scheme.onSurface
                : const Color(0xff9cdff2),
          ),
        ),
        if (_isCivilMode)
          Flexible(
            child: TextButton(
              key: const ValueKey('orbital-time-picker-next-day'),
              onPressed: _keyboard && !_validKeyboard ? null : _toggleNextDay,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_dayOffset == 0 ? 'NEXT DAY' : 'DAY +$_dayOffset'),
              ),
            ),
          )
        else
          const Spacer(),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCEL'),
        ),
        const SizedBox(width: 6),
        FilledButton(
          key: const ValueKey('orbital-time-picker-ok'),
          onPressed: _keyboard && !_validKeyboard ? null : _confirm,
          style: FilledButton.styleFrom(
            minimumSize: const Size(54, 44),
            backgroundColor: _classicTerminal
                ? _scheme.primary
                : const Color(0xff17617b),
            foregroundColor: _classicTerminal
                ? _scheme.onPrimary
                : const Color(0xffe2f8ff),
          ),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class _ReadoutModule extends StatelessWidget {
  const _ReadoutModule({
    super.key,
    required this.value,
    required this.active,
    required this.onTap,
  });
  final String value;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal =
        Theme.of(
          context,
        ).extension<OperationSurfaceTheme>()?.useClassicTerminal ??
        false;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(classicTerminal ? 3 : 12),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: classicTerminal
              ? scheme.surfaceContainerHighest
              : const Color(0xff0e283b).withValues(alpha: .70),
          borderRadius: BorderRadius.circular(classicTerminal ? 3 : 12),
          border: Border.all(
            color: classicTerminal
                ? (active ? scheme.primary : scheme.outlineVariant)
                : const Color(0xff48ccec).withValues(alpha: active ? .95 : .28),
            width: active ? 1.2 : 1,
          ),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            value,
            key: ValueKey(value),
            style: TextStyle(
              color: classicTerminal
                  ? scheme.onSurface
                  : const Color(0xffe2f8ff),
              fontSize: 40,
              height: 1,
              fontFamily: 'ShareTechMono',
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodCell extends StatelessWidget {
  const _PeriodCell({
    super.key,
    required this.label,
    required this.active,
    required this.pm,
    required this.onTap,
  });
  final String label;
  final bool active;
  final bool pm;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final classicTerminal =
        Theme.of(
          context,
        ).extension<OperationSurfaceTheme>()?.useClassicTerminal ??
        false;
    final tint = classicTerminal
        ? scheme.onSurface
        : pm
        ? const Color(0xffbe82f1)
        : const Color(0xff4de7ee);
    final fill = classicTerminal
        ? scheme.primary
        : pm
        ? const Color(0xff3e2453)
        : const Color(0xff103e4b);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(classicTerminal ? 3 : 10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? fill
              : classicTerminal
              ? scheme.surfaceContainerHighest
              : const Color(0xff10202d),
          borderRadius: BorderRadius.circular(classicTerminal ? 3 : 10),
          border: Border.all(
            color: tint.withValues(alpha: active ? .92 : .25),
            width: active ? 1.2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                color: active
                    ? (classicTerminal ? scheme.onPrimary : tint)
                    : (classicTerminal
                          ? scheme.onSurfaceVariant
                          : const Color(0xff88a9b7)),
                fontSize: 11,
                letterSpacing: .5,
                fontFamily: 'ShareTechMono',
              ),
            ),
            const SizedBox(height: 3),
            Container(
              height: 1.5,
              width: active ? 32 : 16,
              color: (classicTerminal && active ? scheme.onPrimary : tint)
                  .withValues(alpha: active ? .9 : .15),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumericInput extends StatelessWidget {
  const _NumericInput({
    required this.label,
    required this.controller,
    required this.valid,
    required this.onChanged,
  });
  final String label;
  final TextEditingController controller;
  final bool valid;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final classicTerminal =
        Theme.of(
          context,
        ).extension<OperationSurfaceTheme>()?.useClassicTerminal ??
        false;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: TextInputType.number,
      style: TextStyle(
        color: classicTerminal
            ? Theme.of(context).colorScheme.onSurface
            : const Color(0xffe2f8ff),
        fontFamily: 'ShareTechMono',
      ),
      decoration: InputDecoration(
        labelText: label,
        errorText: valid ? null : 'Invalid',
        errorStyle: TextStyle(
          color: classicTerminal
              ? Theme.of(context).colorScheme.error
              : const Color(0xffff9cb3),
        ),
      ),
    );
  }
}

class _OrbitalClockPainter extends CustomPainter {
  const _OrbitalClockPainter({
    required this.pm,
    required this.mode,
    required this.hour,
    required this.minute,
    required this.durationMode,
    required this.classicTerminal,
    required this.terminalScheme,
  });
  final bool pm;
  final _OrbitalMode mode;
  final int hour;
  final int minute;
  final bool durationMode;
  final bool classicTerminal;
  final ColorScheme terminalScheme;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final scale = r / 127;
    final primary = terminalScheme.onSurface;
    final strong = terminalScheme.primary;
    final faint = terminalScheme.outline;
    final field = classicTerminal
        ? terminalScheme.surfaceContainerHighest
        : const Color(0xff0b2538);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(
      c,
      r * .98,
      paint
        ..color = (classicTerminal ? faint : const Color(0xff2ac8f0))
            .withValues(alpha: classicTerminal ? .35 : .18)
        ..strokeWidth = .8 * scale,
    );
    canvas.drawCircle(
      c,
      r * .88,
      paint
        ..color = (classicTerminal ? primary : const Color(0xff66d9f2))
            .withValues(alpha: .47)
        ..strokeWidth = scale,
    );
    for (final degrees in [20.0, 155.0, 265.0]) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * .88),
        (degrees - 90) * math.pi / 180,
        35 * math.pi / 180,
        false,
        paint
          ..color = (classicTerminal ? strong : const Color(0xffa1f5ff))
              .withValues(alpha: .82)
          ..strokeWidth = 1.65 * scale,
      );
    }
    canvas.drawCircle(
      c,
      r * .70,
      paint
        ..color = (classicTerminal ? faint : const Color(0xff60b3d1))
            .withValues(alpha: classicTerminal ? .35 : .22)
        ..strokeWidth = .7 * scale,
    );
    canvas.drawCircle(
      c,
      r * .55,
      Paint()..color = field.withValues(alpha: classicTerminal ? 1 : .22),
    );
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi * 2 / 60 - math.pi / 2;
      final major = i % 5 == 0;
      final outer = c + Offset(math.cos(angle), math.sin(angle)) * r * .79;
      final inner =
          c +
          Offset(math.cos(angle), math.sin(angle)) *
              (r * .79 - (major ? 7 : 3) * scale);
      canvas.drawLine(
        outer,
        inner,
        paint
          ..color = (classicTerminal ? primary : const Color(0xff89dff4))
              .withValues(alpha: major ? .56 : .28)
          ..strokeWidth = major ? 1 : .65,
      );
    }
    final hourDivisions = 12;
    final selectedPosition = mode == _OrbitalMode.hour
        ? (durationMode && hour == 0
              ? null
              : durationMode
              ? OperationOrbitalTimeMapping.durationDialPositionForHour(hour)
              : hour % hourDivisions)
        : minute;
    final labelRadius = r * .73;
    final nodeR = (size.width <= 320 ? 17 : 19) * scale;
    if (selectedPosition != null) {
      final selectedAngle =
          selectedPosition *
              math.pi *
              2 /
              (mode == _OrbitalMode.hour ? hourDivisions : 60) -
          math.pi / 2;
      final node =
          c +
          Offset(math.cos(selectedAngle), math.sin(selectedAngle)) *
              labelRadius;
      final guideEnd =
          c + (node - c) / (node - c).distance * (labelRadius - nodeR);
      canvas.drawLine(
        c,
        guideEnd,
        paint
          ..color = (classicTerminal ? strong : const Color(0xff5cd9fa))
              .withValues(alpha: .10)
          ..strokeWidth = 3.2 * scale,
      );
      canvas.drawLine(
        c,
        guideEnd,
        paint
          ..color = (classicTerminal ? strong : const Color(0xff80dffb))
              .withValues(alpha: .80)
          ..strokeWidth = 1.5 * scale,
      );
      canvas.drawCircle(
        node,
        nodeR,
        Paint()
          ..color =
              (classicTerminal
                      ? terminalScheme.primary
                      : const Color(0xff185f83))
                  .withValues(alpha: .82),
      );
      canvas.drawCircle(
        node,
        nodeR,
        paint
          ..color = classicTerminal ? strong : const Color(0xff8defff)
          ..strokeWidth = 1.5 * scale,
      );
    }
    canvas.drawCircle(
      c,
      18 * scale,
      paint
        ..color = (classicTerminal ? primary : const Color(0xff72dff8))
            .withValues(alpha: .32)
        ..strokeWidth = .8 * scale,
    );
    canvas.drawCircle(
      c,
      10 * scale,
      paint
        ..color = (classicTerminal ? strong : const Color(0xff8ceafa))
            .withValues(alpha: .48)
        ..strokeWidth = .8 * scale,
    );
    canvas.drawCircle(
      c,
      3.5 * scale,
      Paint()..color = classicTerminal ? strong : const Color(0xffbefcff),
    );
    for (var i = 0; i < 6; i++) {
      final angle = (i * 59 + 10) * math.pi / 180;
      final start = c + Offset(math.cos(angle), math.sin(angle)) * r * .91;
      final end =
          c + Offset(math.cos(angle + .08), math.sin(angle + .08)) * r * .99;
      canvas.drawLine(
        start,
        end,
        paint
          ..color = (classicTerminal ? primary : const Color(0xff66d9f2))
              .withValues(alpha: .35)
          ..strokeWidth = .75 * scale,
      );
      canvas.drawCircle(
        end,
        1.1 * scale,
        Paint()
          ..color = (classicTerminal ? strong : const Color(0xff9cf4ff))
              .withValues(alpha: .55),
      );
    }
    final labels = mode == _OrbitalMode.hour
        ? (durationMode
              ? List<int>.generate(
                  12,
                  OperationOrbitalTimeMapping.durationHourForDialPosition,
                )
              : List<int>.generate(
                  12,
                  (position) =>
                      OperationCivilTime.hourForDialPosition(position, pm: pm),
                ))
        : List<int>.generate(12, (i) => i * 5);
    for (var i = 0; i < labels.length; i++) {
      final pos = mode == _OrbitalMode.hour ? i : i * 5;
      final angle =
          pos * math.pi * 2 / (mode == _OrbitalMode.hour ? hourDivisions : 60) -
          math.pi / 2;
      final point = c + Offset(math.cos(angle), math.sin(angle)) * labelRadius;
      final text = mode == _OrbitalMode.minute || !durationMode
          ? labels[i].toString().padLeft(2, '0')
          : labels[i].toString();
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: pos == selectedPosition
                ? (classicTerminal ? strong : const Color(0xffe8fdff))
                : (classicTerminal ? primary : const Color(0xff9cdced)),
            fontSize: (mode == _OrbitalMode.hour ? 13 : 10.5) * scale,
            fontFamily: 'ShareTechMono',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, point - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitalClockPainter old) =>
      old.pm != pm ||
      old.mode != mode ||
      old.hour != hour ||
      old.minute != minute ||
      old.durationMode != durationMode ||
      old.classicTerminal != classicTerminal ||
      old.terminalScheme != terminalScheme;
}

TimeOfDay? parseTimeOfDay(String value) {
  final clock = OperationCivilTime.tryParse(value);
  return clock == null
      ? null
      : TimeOfDay(hour: clock.hourOfDay, minute: clock.minute);
}

String clockFromTimeOfDay(TimeOfDay value) =>
    OperationCivilTime.formatClock(value.hour, value.minute);

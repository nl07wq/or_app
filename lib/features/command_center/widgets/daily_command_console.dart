import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/navigation/app_routes.dart';
import '../../../core/services/device_settings_controller.dart';
import '../../dashboard/models/dynamic_daily_target.dart';
import '../../dashboard/widgets/daily_log_card.dart';
import '../../operation_date/models/operation_state.dart';
import '../../themes/base_camp/widgets/base_camp_crt.dart';
import '../../themes/base_camp/widgets/base_camp_expanded_terminal.dart';
import '../models/daily_assessment.dart';
import '../models/daily_command_read_model.dart';
import 'brief_debrief_page.dart';
import 'daily_assessment_label_mapper.dart';

const dailyCommandHousing = Color(0xff6c8059);
const _edge = Color(0xff858d68);
const _black = Color(0xff020c04);
const _panel = Color(0xff07150b);
const _green = Color(0xff80ef70);
const _peak = Color(0xffb6ffa1);
const _muted = Color(0xff648963);
const _inactive = Color(0xff193a20);
const _divider = Color(0xff357230);
const _blue = Color(0xff539dff);
const _red = Color(0xffff554d);
const _amber = Color(0xffd4b65d);
const _frame = Color(0xff657251);

TextStyle _pixel(double size, [Color color = _green]) => TextStyle(
  fontFamily: 'PressStart2P',
  fontFamilyFallback: const ['MPlus1Code'],
  fontSize: size,
  color: color,
  height: 1.35,
);

TextStyle _prose(double size, [Color color = _peak]) => TextStyle(
  fontFamily: 'MPlus1Code',
  fontWeight: FontWeight.w700,
  fontVariations: const [FontVariation('wght', 700)],
  fontSize: size,
  color: color,
  height: 1.5,
);

Color dailyCommandCycleColor(DailyCommandCycleState? state) => switch (state) {
  DailyCommandCycleState.standby ||
  DailyCommandCycleState.awaitingDebrief => _blue,
  DailyCommandCycleState.active ||
  DailyCommandCycleState.reviewReady ||
  DailyCommandCycleState.finalizeReady ||
  DailyCommandCycleState.finalizing => _green,
  DailyCommandCycleState.recoveryRequired => _red,
  null => _inactive,
};

class DailyCommandIndexTab extends StatelessWidget {
  const DailyCommandIndexTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final border = const BorderSide(color: _edge, width: 1.2);
    final minimumHeight = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(10) * 1.35 + 16,
    );
    final ink = selected ? const Color(0xff172215) : const Color(0xffb5c39b);
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? dailyCommandHousing : const Color(0xff292f20),
          border: Border(
            top: border,
            left: border,
            right: border,
            bottom: selected ? BorderSide.none : border,
          ),
        ),
        child: SizedBox(
          height: minimumHeight + (selected ? 10 : 0),
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: ink,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: const RoundedRectangleBorder(),
            ),
            child: Text(label, style: _pixel(10, ink)),
          ),
        ),
      ),
    );
  }
}

class DailyCommandConsole extends StatefulWidget {
  const DailyCommandConsole({
    super.key,
    required this.model,
    required this.assessment,
    required this.targets,
    required this.debriefRecorded,
    required this.savedFinalization,
    required this.selected,
    required this.scrollController,
    required this.cycleLabel,
    required this.cycleHelp,
    required this.onOpenReport,
    required this.buildLog,
  });

  final DailyCommandReadModel model;
  final DailyAssessment assessment;
  final DynamicDailyTargetResult? targets;
  final bool debriefRecorded;
  final bool savedFinalization;
  final bool selected;
  final ScrollController scrollController;
  final String cycleLabel;
  final String cycleHelp;
  final ValueChanged<BriefDebriefTab> onOpenReport;
  final Widget Function(DailyLogPresentationBuilder) buildLog;

  @override
  State<DailyCommandConsole> createState() => _DailyCommandConsoleState();
}

class _DailyCommandConsoleState extends State<DailyCommandConsole>
    with SingleTickerProviderStateMixin {
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncEntry();
  }

  @override
  void didUpdateWidget(DailyCommandConsole oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncEntry();
  }

  void _syncEntry() {
    if (!widget.selected || !TickerMode.valuesOf(context).enabled) {
      _entry.stop();
      return;
    }
    if (DeviceSettingsController.instance.value.resolvesReducedMotion(
      MediaQuery.disableAnimationsOf(context),
    )) {
      _entry.value = 1;
      _started = true;
    } else if (!_started || _entry.value < 1 && !_entry.isAnimating) {
      _started = true;
      _entry.forward();
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final date = DateTime.parse(model.operationDate);
    return Container(
      key: const ValueKey('daily-command-console'),
      margin: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: dailyCommandHousing,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
        border: const Border(
          left: BorderSide(color: Color(0xff303e2a), width: 2.5),
          right: BorderSide(color: Color(0xff303e2a), width: 2.5),
          bottom: BorderSide(color: Color(0xff303e2a), width: 2.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8.5, 6, 8.5, 4),
      child: Column(
        children: [
          _HousingPlate(
            left: 'OR-APP // COMMAND',
            right: 'CT-02',
            foreground: const Color(0xffcfdab5),
            background: const Color(0xff283623),
            height: 27,
          ),
          const SizedBox(height: 5),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xff34432a), width: 3),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        colors: [Color(0xff163d1c), _black],
                        radius: 1,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ListView(
                          key: const PageStorageKey('daily-command-list'),
                          controller: widget.scrollController,
                          padding: const EdgeInsets.all(8),
                          children: [
                            RepaintBoundary(
                              child: _CurrentOperation(
                                date: date,
                                entry: _entry,
                                color: dailyCommandCycleColor(model.cycleState),
                                label: widget.cycleLabel,
                                help: widget.cycleHelp,
                              ),
                            ),
                            const SizedBox(height: 16),
                            widget.buildLog(_buildLog),
                            const SizedBox(height: 16),
                            _Assessment(
                              assessment: widget.assessment,
                              targets: widget.targets,
                              entry: _entry,
                            ),
                          ],
                        ),
                        const IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(painter: BaseCampCrtScanlines()),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const _HousingPlate(
            left: 'PWR',
            right: 'OR-BC / CT-02',
            lamp: true,
            foreground: Color(0xff212f1b),
            height: 21,
          ),
        ],
      ),
    );
  }

  Widget _buildLog(
    BuildContext context,
    OperationPhase? phase,
    bool finalizeReady,
    bool processing,
    bool readOnly,
    VoidCallback? onFinalize,
  ) {
    final model = widget.model;
    final locked =
        readOnly ||
        (phase != OperationPhase.open &&
            phase != OperationPhase.awaitingDebrief);
    final rows = [
      (model.statusCompletion, AppRoutes.morning),
      (model.foodCompletion, AppRoutes.food),
      (model.trainingCompletion, AppRoutes.training),
      (model.activityCompletion, AppRoutes.activity),
    ];
    final required = [
      model.statusCompletion,
      model.foodCompletion,
      model.activityCompletion,
    ];
    final ready =
        model.validation.canFinalize &&
        finalizeReady &&
        phase == OperationPhase.awaitingDebrief;
    final finalized =
        widget.savedFinalization ||
        phase == OperationPhase.finalizedPendingBackup ||
        phase == OperationPhase.advancing;
    final busy = processing || phase == OperationPhase.finalizing;
    final color = finalized
        ? _blue
        : ready || busy
        ? _green
        : const Color(0xffff6655);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('DAILY LOG', size: 16),
        for (var i = 0; i < rows.length; i++)
          _LogRow(
            item: rows[i].$1,
            entry: _entry,
            index: i,
            onTap: locked
                ? null
                : () => Navigator.pushNamed(context, rows[i].$2),
          ),
        _LogRow(
          item: _reportItem(
            'BRIEF',
            model.operationStatus != null,
            required: false,
          ),
          entry: _entry,
          index: 4,
          onTap: () => widget.onOpenReport(BriefDebriefTab.dailyBrief),
        ),
        _LogRow(
          item: _reportItem('DEBRIEF', widget.debriefRecorded, required: true),
          entry: _entry,
          index: 5,
          onTap: () => widget.onOpenReport(BriefDebriefTab.dailyDebrief),
        ),
        Text('FORMAL RECORD VERIFICATION', style: _pixel(8, _muted)),
        const SizedBox(height: 16),
        const _Heading('FINALIZE CONTROL'),
        FadeTransition(
          opacity: _entry,
          child: _Instrument(
            key: const ValueKey('daily-log-finalize-readiness'),
            color: ready || finalized || busy
                ? const Color(0xff07160d)
                : const Color(0xff200d08),
            border: color,
            stroke: 1.5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      finalized || ready
                          ? Symbols.task_alt
                          : busy
                          ? Symbols.sync
                          : Symbols.warning,
                      color: color,
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        finalized
                            ? 'DAY FINALIZED'
                            : busy
                            ? 'DAILY CLOSE IN PROGRESS'
                            : ready
                            ? 'READY TO FINALIZE'
                            : 'FINALIZE BLOCKED',
                        style: _pixel(10, color),
                      ),
                    ),
                    CustomPaint(
                      size: const Size(30, 9),
                      painter: _CautionMarks(color),
                    ),
                  ],
                ),
                Divider(color: color, height: 16),
                if (finalized)
                  Text(model.operationDate, style: _prose(12, color))
                else if (ready)
                  Text('DAILY DEBRIEF VERIFIED', style: _pixel(8, color))
                else if (!busy && phase != null) ...[
                  Text('MISSING REQUIRED DATA:', style: _pixel(8, color)),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final two =
                          width >= 230 &&
                          MediaQuery.textScalerOf(context).scale(10) <= 13;
                      return Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          for (final item in required)
                            if (!item.isComplete)
                              SizedBox(
                                key: ValueKey(
                                  'daily-log-blocker-${item.label}',
                                ),
                                width: two ? (width - 16) / 2 : width,
                                child: Text(
                                  [
                                    item.label,
                                    ...item.missingRequirements.where(
                                      (r) => r != item.label,
                                    ),
                                  ].join('\n'),
                                  style: _prose(11, color),
                                ),
                              ),
                          if (!finalizeReady)
                            SizedBox(
                              key: const ValueKey(
                                'daily-log-blocker-DAILY DEBRIEF',
                              ),
                              width: two ? (width - 16) / 2 : width,
                              child: Text(
                                'DAILY DEBRIEF',
                                style: _prose(11, color),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: ready ? onFinalize : null,
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
            shape: const WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(3)),
              ),
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? const Color(0xff111c13)
                  : const Color(0xff173b19),
            ),
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.disabled)
                    ? const Color(0xff354a34)
                    : _green,
              ),
            ),
          ),
          child: Text(
            busy ? 'DAILY CLOSE IN PROGRESS' : 'FINALIZE DAY',
            textAlign: TextAlign.center,
            style: _pixel(
              11,
              ready && onFinalize != null ? _peak : const Color(0xff607957),
            ),
          ),
        ),
      ],
    );
  }
}

DailyCommandCompletionItem _reportItem(
  String label,
  bool recorded, {
  required bool required,
}) => DailyCommandCompletionItem(
  label: label,
  state: recorded
      ? DailyCommandModuleState.recorded
      : required
      ? DailyCommandModuleState.missing
      : DailyCommandModuleState.optionalMissing,
  missingRequirements: const [],
);

class _HousingPlate extends StatelessWidget {
  const _HousingPlate({
    required this.left,
    required this.right,
    required this.foreground,
    required this.height,
    this.background,
    this.lamp = false,
  });
  final String left, right;
  final Color foreground;
  final Color? background;
  final double height;
  final bool lamp;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(3),
    ),
    child: Row(
      children: [
        if (lamp) ...[const _Lamp(_peak), const SizedBox(width: 5)],
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(left, style: _pixel(9, foreground)),
          ),
        ),
        const SizedBox(width: 8),
        Text(right, style: _pixel(8, foreground)),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.label, {this.size = 13, this.color = _green});
  final String label;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('> $label', style: _pixel(size, color)),
      const Divider(color: _divider, height: 10),
    ],
  );
}

class _Lamp extends StatelessWidget {
  const _Lamp(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: .15), blurRadius: 2),
      ],
    ),
    child: const SizedBox.square(dimension: 7),
  );
}

class _LogRow extends StatelessWidget {
  const _LogRow({
    required this.item,
    required this.entry,
    required this.index,
    this.onTap,
  });
  final DailyCommandCompletionItem item;
  final Animation<double> entry;
  final int index;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final color = switch (item.state) {
      DailyCommandModuleState.recorded => _green,
      DailyCommandModuleState.optionalMissing => const Color(0xff849b70),
      _ => _red,
    };
    return FadeTransition(
      opacity: entry.drive(
        CurveTween(curve: Interval(index * .0875, index * .0875 + .45)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackResult =
                    constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(285);
                final result = Text(
                  '[ ${item.displayState} ]',
                  style: _pixel(12, color),
                  textAlign: TextAlign.end,
                );
                return Row(
                  children: [
                    _Lamp(color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: stackResult
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(item.label, style: _pixel(13)),
                                result,
                              ],
                            )
                          : Row(
                              children: [
                                Text(item.label, style: _pixel(13)),
                                const Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: CustomPaint(
                                      painter: _DottedLeader(),
                                      size: Size(0, 2),
                                    ),
                                  ),
                                ),
                                result,
                              ],
                            ),
                    ),
                    if (onTap != null)
                      const CustomPaint(
                        size: Size(16, 12),
                        painter: _LogChevron(),
                      )
                    else
                      const SizedBox(width: 16),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LogChevron extends CustomPainter {
  const _LogChevron();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _muted
      ..strokeWidth = 1.4;
    canvas.drawLine(const Offset(7, 3), const Offset(10, 6), paint);
    canvas.drawLine(const Offset(10, 6), const Offset(7, 9), paint);
  }

  @override
  bool shouldRepaint(_LogChevron oldDelegate) => false;
}

class _DottedLeader extends CustomPainter {
  const _DottedLeader();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _muted;
    for (var x = 2.0; x < size.width; x += 4) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_DottedLeader oldDelegate) => false;
}

class _CautionMarks extends CustomPainter {
  const _CautionMarks(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var i = 0; i < 5; i++) {
      canvas.drawLine(Offset(i * 6, 9), Offset(i * 6 + 4, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_CautionMarks oldDelegate) => color != oldDelegate.color;
}

class _Instrument extends StatelessWidget {
  const _Instrument({
    super.key,
    required this.child,
    this.height = 0,
    this.radius = 3,
    this.color = _panel,
    this.border = _divider,
    this.stroke = 1,
  });
  final Widget child;
  final double height, radius, stroke;
  final Color color, border;
  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: height),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border, width: stroke),
    ),
    child: child,
  );
}

class _CurrentOperation extends StatelessWidget {
  const _CurrentOperation({
    required this.date,
    required this.entry,
    required this.color,
    required this.label,
    required this.help,
  });
  final DateTime date;
  final Animation<double> entry;
  final Color color;
  final String label, help;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'CURRENT OPERATION. OPERATION DATE ${date.toIso8601String().split('T').first}. CYCLE STATE $label',
    child: Tooltip(
      message: help,
      excludeFromSemantics: false,
      child: AspectRatio(
        aspectRatio: 340 / 218,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: color),
          duration:
              DeviceSettingsController.instance.value.resolvesReducedMotion(
                MediaQuery.disableAnimationsOf(context),
              )
              ? Duration.zero
              : const Duration(milliseconds: 200),
          builder: (context, color, child) =>
              CustomPaint(painter: _CyclePainter(date, entry, color!, label)),
        ),
      ),
    ),
  );
}

class _CyclePainter extends CustomPainter {
  _CyclePainter(this.date, this.entry, this.color, this.label)
    : super(repaint: entry);
  final DateTime date;
  final Animation<double> entry;
  final Color color;
  final String label;
  static const _center = Offset(170, 108);
  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];
  static const _weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
  static final _ticks = List.generate(48, (i) {
    final angle = (-135 + i * 270 / 47) * math.pi / 180;
    final direction = Offset(math.sin(angle), -math.cos(angle));
    return (
      _center + direction * (i % 6 == 0 ? 45 : 52),
      _center + direction * 59,
    );
  });
  static final _sideLines = Path()
    ..moveTo(15, 69)
    ..lineTo(87, 69)
    ..lineTo(99, 81)
    ..moveTo(15, 145)
    ..lineTo(87, 145)
    ..lineTo(99, 133)
    ..moveTo(325, 69)
    ..lineTo(253, 69)
    ..lineTo(241, 81)
    ..moveTo(325, 145)
    ..lineTo(253, 145)
    ..lineTo(241, 133);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 340);
    final paint = Paint();
    void box(Rect r, double radius, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(radius)),
        paint..color = color,
      );
    }

    void circle(double r, Color color) {
      canvas.drawCircle(
        _center,
        r,
        paint
          ..color = color
          ..style = PaintingStyle.fill,
      );
    }

    void ring(
      double r,
      double width,
      Color color, [
      double sweep = 2 * math.pi,
    ]) {
      canvas.drawArc(
        Rect.fromCircle(center: _center, radius: r),
        -math.pi / 2,
        sweep,
        false,
        paint
          ..color = color
          ..strokeWidth = width
          ..style = PaintingStyle.stroke,
      );
    }

    box(const Rect.fromLTWH(1, 1, 338, 216), 6, _frame);
    box(const Rect.fromLTWH(2, 2, 336, 214), 5, const Color(0xff191f15));
    const screen = Rect.fromLTWH(9, 9, 322, 200);
    canvas.drawRRect(
      RRect.fromRectAndRadius(screen, const Radius.circular(4)),
      paint
        ..shader = const RadialGradient(
          colors: [Color(0xff14281b), Color(0xff030906)],
        ).createShader(screen),
    );
    paint.shader = null;
    circle(71.25, _frame);
    circle(68.75, const Color(0xff101c12));
    circle(65, const Color(0xff050c08));
    ring(62, 5, color.withValues(alpha: .08));
    ring(62, 1, color.withValues(alpha: .55));
    for (var i = 0; i < _ticks.length; i++) {
      final active = i / 48 < entry.value;
      canvas.drawLine(
        _ticks[i].$1,
        _ticks[i].$2,
        paint
          ..color = active
              ? color.withValues(alpha: i % 6 == 0 ? .95 : .5)
              : _inactive
          ..strokeWidth = i % 6 == 0 ? 2.6 : 1.2,
      );
    }
    circle(42, const Color(0xff040b07));
    final sweep = 2 * math.pi * entry.value;
    for (final (width, opacity) in [(12.0, .04), (8.0, .08), (5.0, .18)]) {
      ring(42, width, color.withValues(alpha: opacity), sweep);
    }
    ring(42, 2.4, color, sweep);
    ring(39, .6, color.withValues(alpha: .50 * entry.value), sweep);
    canvas.drawCircle(
      const Offset(170, 133),
      2.5,
      paint
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: entry.value),
    );
    canvas.drawPath(
      _sideLines,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = _green.withValues(alpha: .08),
    );
    canvas.drawPath(
      _sideLines,
      paint
        ..strokeWidth = 1.3
        ..color = _green,
    );
    _centerText(canvas, 'CURRENT OPERATION', 170, 29, 11, _green, 320);
    _centerText(canvas, 'CYCLE STATE', 170, 94, 8, color, 76);
    _centerText(
      canvas,
      label,
      170,
      118,
      21,
      color.withValues(alpha: entry.value),
      72,
    );
    _centerText(canvas, _months[date.month - 1], 51, 91, 12, _green, 72);
    _paintDigital(
      canvas,
      date.day.toString().padLeft(2, '0'),
      const Offset(51, 94),
      .76,
      _peak,
    );
    _centerText(canvas, _weekdays[date.weekday - 1], 289, 96, 16, _peak, 72);
    _centerText(canvas, '${date.year}', 289, 121, 14, _green, 72);
    _centerText(canvas, 'OPERATION CYCLE MONITOR', 170, 194, 9, _muted, 318);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CyclePainter oldDelegate) =>
      date != oldDelegate.date ||
      color != oldDelegate.color ||
      label != oldDelegate.label ||
      entry != oldDelegate.entry;
}

void _centerText(
  Canvas canvas,
  String text,
  double x,
  double baseline,
  double size,
  Color color,
  double width,
) {
  final textPainter = TextPainter(
    text: TextSpan(text: text, style: _pixel(size, color)),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout();
  final scale = math.min(1.0, width / textPainter.width);
  final ascent = textPainter.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  canvas.save();
  canvas.translate(
    x - textPainter.width * scale / 2,
    baseline - ascent * scale,
  );
  canvas.scale(scale);
  textPainter.paint(canvas, Offset.zero);
  canvas.restore();
  textPainter.dispose();
}

const _digitShear = -.12;
const _digitAdvance = 27.0;

void _paintDigital(
  Canvas canvas,
  String text,
  Offset top,
  double scale,
  Color color,
) {
  final width = text.length * _digitAdvance - 3 + 44 * _digitShear.abs();
  canvas.save();
  canvas.translate(top.dx - width * scale / 2, top.dy);
  canvas.scale(scale);
  canvas.translate(44 * _digitShear.abs(), 0);
  final matrix = Matrix4.identity();
  matrix.setEntry(0, 1, _digitShear);
  canvas.transform(matrix.storage);
  final on = Paint()..color = color;
  final off = Paint()..color = _inactive;
  for (var i = 0; i < text.length; i++) {
    final digit = int.tryParse(text[i]);
    if (digit != null) {
      paintInstrumentDigit(canvas, digit, on, off);
    } else if (text[i] == '.') {
      canvas.drawRect(const Rect.fromLTWH(10, 39, 5, 5), on);
    } else {
      canvas.drawRect(const Rect.fromLTWH(3, 20, 18, 4), on);
      if (text[i] == '+') {
        canvas.drawRect(const Rect.fromLTWH(10, 13, 4, 18), on);
      }
    }
    canvas.translate(_digitAdvance, 0);
  }
  canvas.restore();
}

class _NumberPainter extends CustomPainter {
  const _NumberPainter(this.number, this.color);
  final String number;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => _paintDigital(
    canvas,
    number,
    Offset(size.width / 2, 1),
    math.min(
      (size.height - 2) / 44,
      size.width / (number.length * _digitAdvance + 3),
    ),
    color,
  );
  @override
  bool shouldRepaint(_NumberPainter oldDelegate) =>
      number != oldDelegate.number || color != oldDelegate.color;
}

class _DigitalValue extends StatelessWidget {
  const _DigitalValue(
    this.number, {
    this.unit = '',
    required this.height,
    this.color = _peak,
  });
  final String? number;
  final String unit;
  final double height;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final value = number;
    return value == null
        ? Text('NOT AVAILABLE', style: _pixel(8, _muted))
        : Semantics(
            label: '$value $unit',
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: CustomPaint(
                      key: ValueKey('command-digital-$value'),
                      size: Size(value.length * height * .62 + 3, height),
                      painter: _NumberPainter(value, color),
                    ),
                  ),
                  if (unit.isNotEmpty) ...[
                    const SizedBox(width: 3),
                    Flexible(child: Text(unit, style: _prose(10, color))),
                  ],
                ],
              ),
            ),
          );
  }
}

Color _severity(DailyAssessmentLevel? level) => switch (level) {
  DailyAssessmentLevel.support => _green,
  DailyAssessmentLevel.stable => _blue,
  DailyAssessmentLevel.watch || DailyAssessmentLevel.adjust => _amber,
  DailyAssessmentLevel.limit => _red,
  null => _peak,
};

class _Assessment extends StatelessWidget {
  const _Assessment({
    required this.assessment,
    required this.targets,
    required this.entry,
  });
  final DailyAssessment assessment;
  final DynamicDailyTargetResult? targets;
  final Animation<double> entry;

  @override
  Widget build(BuildContext context) {
    final items = {
      for (final item in assessment.assessments) item.metric: item,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('DAILY ASSESSMENT', size: 14),
        _Instrument(
          height: 100,
          radius: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('BODY CONDITION', style: _pixel(10)),
              const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _body(
                        weight: true,
                        item: items[DailyAssessmentMetric.weightTrend],
                      ),
                    ),
                    const VerticalDivider(color: _divider, width: 13),
                    Expanded(child: _body(weight: false)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final metric in [
          DailyAssessmentMetric.sleepTime,
          DailyAssessmentMetric.sleepScore,
          DailyAssessmentMetric.plantarFasciitis,
          DailyAssessmentMetric.work,
        ])
          if (items[metric] case final item?) ...[
            _DiagnosticRow(
              title: switch (metric) {
                DailyAssessmentMetric.plantarFasciitis => 'FOOT PAIN',
                DailyAssessmentMetric.work => 'WORK LOAD',
                _ => metric.label,
              },
              value: _assessmentValue(item, assessment),
              item: item,
            ),
            const SizedBox(height: 4),
          ],
        if (items[DailyAssessmentMetric.calorieBalance] case final item?)
          _Instrument(
            height: 62,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('CALORIE BALANCE', style: _pixel(10)),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: _DigitalValue(
                    _signed(item.rawValue as num?, 0),
                    unit: 'kcal',
                    height: 27,
                    color: _severity(item.level),
                  ),
                ),
                Text(dailyAssessmentSpecificLabel(item), style: _prose(10)),
              ],
            ),
          ),
        for (final (metric, target, unit) in [
          (
            DailyAssessmentMetric.protein,
            DynamicDailyTargetPresentation.proteinTargetG(targets?.protein),
            'g',
          ),
          (
            DailyAssessmentMetric.hydration,
            DynamicDailyTargetPresentation.waterTargetMl(targets?.water),
            'mL',
          ),
        ])
          if (items[metric] case final item?) ...[
            const SizedBox(height: 8),
            _NutrientGauge(
              item: item,
              target: target,
              unit: unit,
              entry: entry,
            ),
          ],
        if (items[DailyAssessmentMetric.steps] case final item?) ...[
          const SizedBox(height: 8),
          _DiagnosticRow(
            title: 'RECENT LOAD / STEPS',
            value: _assessmentValue(item, assessment),
            item: item,
            valueSize: 17,
          ),
        ],
        const SizedBox(height: 14),
        _Training(
          item: items[DailyAssessmentMetric.trainingReadiness],
          entry: entry,
        ),
        const SizedBox(height: 14),
        _Output(
          title: 'PRIMARY CONSTRAINT',
          color: _amber,
          fill: const Color(0xff15160a),
          border: const Color(0xff766333),
          height: 43,
          size: 13,
          entry: entry,
          values: assessment.primaryConstraints.map(
            dailyAssessmentConstraintLabel,
          ),
        ),
        const SizedBox(height: 14),
        _Output(
          title: 'AVAILABLE RESOURCE',
          color: _green,
          fill: const Color(0xff0b2210),
          border: _divider,
          height: 55,
          size: 11,
          entry: entry,
          values: assessment.availableResources.map(
            dailyAssessmentResourceLabel,
          ),
        ),
      ],
    );
  }

  Widget _body({required bool weight, DailyAssessmentItem? item}) {
    final bodyFat = assessment.currentBodyFatReference;
    final weightReference = assessment.currentWeightReference;
    final value = weight
        ? weightReference.source == DailyWeightReferenceSource.measuredToday
              ? weightReference.valueKg
              : null
        : assessment.currentBodyFatPercent;
    final valid = value != null && value.isFinite && value > 0;
    final previous = bodyFat.previousFormalBodyFatPercent;
    final fatAverage =
        bodyFat.source == DailyBodyFatReferenceSource.sevenDayMean;
    final fatTrend = fatAverage
        ? bodyFat.weeklyTrendPt
        : valid && previous != null && previous > 0
        ? value - previous
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(weight ? 'WEIGHT' : 'BODY FAT', style: _pixel(9)),
        const SizedBox(height: 5),
        _DigitalValue(
          valid ? value.toStringAsFixed(1) : null,
          unit: weight ? 'kg' : '%',
          height: 29,
        ),
        if (weight && weightReference.valueKg != null && !valid)
          Text(
            '${weightReference.source == DailyWeightReferenceSource.sevenDayMean ? 'WEEK AVERAGE' : '14-DAY AVERAGE'} ${weightReference.valueKg!.toStringAsFixed(1)} kg',
            style: _prose(10),
          ),
        if (weight && item != null) ...[
          Text(_assessmentValue(item, assessment), style: _prose(10)),
          Text(dailyAssessmentSpecificLabel(item), style: _prose(10)),
        ],
        if (!weight) ...[
          if (fatAverage && bodyFat.valuePercent != null)
            Text(
              'WEEK AVERAGE ${bodyFat.valuePercent!.toStringAsFixed(1)} %',
              style: _prose(10),
            ),
          if (fatTrend != null)
            Text(
              '${_signed(fatTrend, 1)} pt${fatAverage ? '/week' : ''}',
              style: _prose(10),
            ),
          if (fatTrend == null)
            Text('NOT AVAILABLE', style: _prose(10, _muted)),
          if (bodyFat.statusExists)
            Text(
              fatTrend == null
                  ? fatAverage
                        ? '直近平均を表示しています。'
                        : '前回計測値を確認できません。'
                  : fatAverage
                  ? fatTrend < -.1
                        ? '体脂肪率の直近傾向は低下しています。'
                        : fatTrend > .1
                        ? '体脂肪率の直近傾向は上昇しています。'
                        : '体脂肪率の直近傾向は概ね安定しています。'
                  : fatTrend < 0
                  ? '前回計測値から減少しています。'
                  : fatTrend > 0
                  ? '前回計測値から増加しています。'
                  : '前回計測値から変化はありません。',
              style: _prose(10),
            ),
        ],
      ],
    );
  }
}

String? _signed(num? value, int decimals) => value == null
    ? null
    : '${value > 0 ? '+' : ''}${value.toStringAsFixed(decimals)}';

String _assessmentValue(DailyAssessmentItem item, DailyAssessment assessment) {
  final value = item.rawValue;
  if (value == null) return '—';
  return switch (item.metric) {
    DailyAssessmentMetric.sleepTime =>
      '${(value as int) ~/ 60}h ${value.remainder(60).toString().padLeft(2, '0')}m',
    DailyAssessmentMetric.weightTrend =>
      assessment.currentWeightReference.source ==
              DailyWeightReferenceSource.measuredToday
          ? '${_signed(value as num, 1)} kg'
          : '${_signed(value as num, 2)} kg/week',
    DailyAssessmentMetric.work =>
      assessment.workDisplayValue ??
          (value is num ? '${value.toStringAsFixed(1)} h' : '$value'),
    DailyAssessmentMetric.plantarFasciitis => 'LV.$value',
    _ => '$value',
  };
}

class _DiagnosticRow extends StatelessWidget {
  const _DiagnosticRow({
    required this.title,
    required this.value,
    required this.item,
    this.valueSize = 14,
  });
  final String title, value;
  final DailyAssessmentItem item;
  final double valueSize;
  @override
  Widget build(BuildContext context) => _Instrument(
    height: 26,
    radius: 2,
    color: const Color(0xff08180c),
    border: const Color(0xff244b28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _Lamp(item.isAvailable ? _severity(item.level) : _muted),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: _pixel(10))),
            Flexible(
              child: Text(
                value,
                style: _prose(valueSize),
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
        Text(
          dailyAssessmentSpecificLabel(item),
          style: _prose(9),
          textAlign: TextAlign.end,
        ),
      ],
    ),
  );
}

class _NutrientGauge extends StatelessWidget {
  const _NutrientGauge({
    required this.item,
    required this.target,
    required this.unit,
    required this.entry,
  });
  final DailyAssessmentItem item;
  final int? target;
  final String unit;
  final Animation<double> entry;
  @override
  Widget build(BuildContext context) {
    final actual = item.rawValue as num?;
    final decimals = item.metric == DailyAssessmentMetric.protein ? 1 : 0;
    final ratio =
        actual != null &&
            actual.isFinite &&
            actual >= 0 &&
            target != null &&
            target! > 0
        ? actual / target!
        : null;
    final maximum = ratio == null ? 1.0 : math.max(1.0, ratio.ceilToDouble());
    final fraction = ratio == null ? 0.0 : ratio / maximum;
    final color = _severity(item.level);
    return _Instrument(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(item.metric.label, style: _pixel(10))),
              Flexible(
                child: Text(
                  '${actual?.toStringAsFixed(decimals) ?? '—'} / ${target ?? '—'} $unit',
                  textAlign: TextAlign.end,
                  style: _prose(12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: fraction),
              duration:
                  DeviceSettingsController.instance.value.resolvesReducedMotion(
                    MediaQuery.disableAnimationsOf(context),
                  )
                  ? Duration.zero
                  : const Duration(milliseconds: 400),
              builder: (context, value, _) => SizedBox(
                height: 14,
                child: CustomPaint(
                  painter: _GaugePainter(
                    fraction: value,
                    target: target != null && target! > 0 ? 1 / maximum : null,
                    color: color,
                    entry: entry,
                  ),
                ),
              ),
            ),
          ),
          if (maximum > 1)
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '100% TARGET / ${(maximum * 100).toStringAsFixed(0)}% SCALE',
                style: _prose(9, _muted),
              ),
            ),
          Text(dailyAssessmentSpecificLabel(item), style: _prose(10)),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.target,
    required this.color,
    required this.entry,
  }) : super(repaint: entry);
  final double fraction;
  final double? target;
  final Color color;
  final Animation<double> entry;
  @override
  void paint(Canvas canvas, Size size) {
    final pitch = size.width / 40;
    final width = pitch * (1 - 1.85 / (314 / 40));
    final available = fraction * entry.value * 40;
    final paint = Paint();
    for (var i = 0; i < 40; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * pitch, 0, width, size.height),
        paint..color = _inactive,
      );
      final fill = (available - i).clamp(0.0, 1.0);
      if (fill > 0) {
        canvas.drawRect(
          Rect.fromLTWH(i * pitch, 0, width * fill, size.height),
          paint..color = color,
        );
      }
    }
    if (target case final marker?) {
      final x = math.min(size.width - .5, size.width * marker);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        paint
          ..color = _peak
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_GaugePainter oldDelegate) =>
      fraction != oldDelegate.fraction ||
      target != oldDelegate.target ||
      color != oldDelegate.color ||
      entry != oldDelegate.entry;
}

class _Training extends StatelessWidget {
  const _Training({required this.item, required this.entry});
  final DailyAssessmentItem? item;
  final Animation<double> entry;
  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final raw = item?.rawValue;
    final facts = raw is TrainingReadinessFacts ? raw : null;
    final level = item?.level;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('> TRAINING READINESS', style: _pixel(12))),
            if (level != null)
              Container(
                constraints: const BoxConstraints(minWidth: 76, minHeight: 21),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: _severity(level)),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(level.label, style: _pixel(8, _severity(level))),
              ),
          ],
        ),
        const Divider(color: _divider, height: 10),
        if (facts == null)
          Text('NOT AVAILABLE', style: _pixel(9, _muted))
        else ...[
          FadeTransition(
            opacity: entry,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _trainingValue(
                      'LAST TRAINING',
                      facts.lastTraining.value,
                      facts.lastTraining.basis ==
                              TrainingReadinessIntervalBasis.hours
                          ? 'h ago'
                          : 'd ago',
                    ),
                  ),
                  const VerticalDivider(color: _divider, width: 13),
                  Expanded(
                    child: _trainingValue(
                      'LAST 7 DAYS',
                      facts.last7DaysSessionCount,
                      'sessions',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text('TRAINING INTERVALS', style: _pixel(10)),
          const SizedBox(height: 4),
          if (facts.recentIntervals.isEmpty)
            Text('NOT AVAILABLE', style: _pixel(8, _muted))
          else
            FadeTransition(
              opacity: entry,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = math.min(
                    3,
                    math.max(1, (constraints.maxWidth / 70).floor()),
                  );
                  final width =
                      (constraints.maxWidth - (columns - 1) * 4) / columns;
                  return Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final interval in facts.recentIntervals)
                        SizedBox(
                          width: width,
                          child: _Instrument(
                            height: 45,
                            radius: 2,
                            color: const Color(0xff06170b),
                            child: Center(
                              child: _DigitalValue(
                                '${interval.value}',
                                height: 22,
                                unit:
                                    interval.basis ==
                                        TrainingReadinessIntervalBasis.hours
                                    ? 'h'
                                    : 'd',
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
        const SizedBox(height: 10),
        const _Heading('ASSESSMENT RESULT', size: 10),
        if (item != null)
          Text(dailyAssessmentSpecificLabel(item), style: _prose(12))
        else
          Text('NOT AVAILABLE', style: _pixel(8, _muted)),
      ],
    );
  }

  Widget _trainingValue(String title, int value, String unit) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: _pixel(9)),
      const SizedBox(height: 5),
      _DigitalValue('$value', height: 34, unit: unit),
    ],
  );
}

class _Output extends StatelessWidget {
  const _Output({
    required this.title,
    required this.color,
    required this.fill,
    required this.border,
    required this.height,
    required this.size,
    required this.entry,
    required this.values,
  });
  final String title;
  final Color color, fill, border;
  final double height, size;
  final Animation<double> entry;
  final Iterable<String> values;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Heading(title, color: color),
      _Instrument(
        height: height,
        color: fill,
        border: border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (values.isEmpty)
              Text('NOT AVAILABLE', style: _prose(size, color))
            else
              for (final value in values)
                _TypeReveal(
                  text: value,
                  style: _prose(
                    size,
                    title == 'AVAILABLE RESOURCE' ? _peak : color,
                  ),
                  entry: entry,
                ),
          ],
        ),
      ),
    ],
  );
}

class _TypeReveal extends StatelessWidget {
  const _TypeReveal({
    required this.text,
    required this.style,
    required this.entry,
  });
  final String text;
  final TextStyle style;
  final Animation<double> entry;
  @override
  Widget build(BuildContext context) {
    final graphemes = text.characters;
    final count = graphemes.length;
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: entry,
          builder: (context, _) {
            if (entry.value == 1) return Text(text, style: style);
            final prefix = graphemes
                .take((count * entry.value).floor())
                .toString();
            return Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: prefix),
                  TextSpan(
                    text: text.substring(prefix.length),
                    style: const TextStyle(color: Colors.transparent),
                  ),
                ],
              ),
              style: style,
            );
          },
        ),
      ),
    );
  }
}

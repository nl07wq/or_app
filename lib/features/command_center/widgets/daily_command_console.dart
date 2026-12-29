import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/command_console_typography.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/navigation/app_routes.dart';
import '../../../core/services/device_settings_controller.dart';
import '../../dashboard/models/dynamic_daily_target.dart';
import '../../dashboard/widgets/daily_log_card.dart';
import '../../operation_date/models/operation_state.dart';
import '../../themes/base_camp/widgets/base_camp_crt.dart';
import '../../themes/base_camp/widgets/base_camp_console.dart';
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
const _finalizeDividerThickness = 1.0;
const _finalizeIndicatorThickness = _finalizeDividerThickness * 1.25;

TextStyle _pixel(double size, [Color color = _green]) => TextStyle(
  fontFamily: CommandConsoleTypography.family,
  fontFamilyFallback: CommandConsoleTypography.fallback,
  fontWeight: FontWeight.w600,
  fontSize: size,
  color: color,
  height: 1.35,
);

TextStyle _prose(double size, [Color color = _peak]) => TextStyle(
  fontFamily: CommandConsoleTypography.family,
  fontFamilyFallback: CommandConsoleTypography.fallback,
  fontWeight: FontWeight.w600,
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
          height: minimumHeight + (selected ? 2 : 0),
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
                              selected: widget.selected,
                            ),
                          ],
                        ),
                        IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _ConsoleScanlines(
                                widget.scrollController,
                              ),
                            ),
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
    final ready = finalizeReady && phase == OperationPhase.awaitingDebrief;
    final debriefIsCurrent = phase == OperationPhase.awaitingDebrief
        ? finalizeReady
        : widget.debriefRecorded;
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
          item: _reportItem('BRIEF', model.operationStatus != null),
          entry: _entry,
          index: 4,
          onTap: () => widget.onOpenReport(BriefDebriefTab.dailyBrief),
        ),
        _LogRow(
          item: _reportItem(
            'DEBRIEF',
            debriefIsCurrent,
            incomplete: widget.debriefRecorded && !debriefIsCurrent,
          ),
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
                Divider(
                  color: color,
                  height: 16,
                  thickness: _finalizeDividerThickness,
                ),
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
                                widget.debriefRecorded
                                    ? 'DAILY DEBRIEF\n更新または検証が必要'
                                    : 'DAILY DEBRIEF',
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
        _FinalizeDayButton(
          ready: ready,
          busy: busy,
          finalized: finalized,
          selected: widget.selected,
          onPressed: onFinalize,
        ),
      ],
    );
  }
}

class _FinalizeDayButton extends StatefulWidget {
  const _FinalizeDayButton({
    required this.ready,
    required this.busy,
    required this.finalized,
    required this.selected,
    required this.onPressed,
  });

  final bool ready;
  final bool busy;
  final bool finalized;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  State<_FinalizeDayButton> createState() => _FinalizeDayButtonState();
}

class _FinalizeDayButtonState extends State<_FinalizeDayButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cycle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    DeviceSettingsController.instance.addListener(_syncCycle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncCycle();
  }

  @override
  void didUpdateWidget(_FinalizeDayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((!oldWidget.ready && widget.ready) ||
        (oldWidget.busy && !widget.busy && !widget.finalized)) {
      _pressed = false;
    }
    _syncCycle();
  }

  void _syncCycle([bool? reducedMotion]) {
    final reduced =
        reducedMotion ??
        DeviceSettingsController.instance.value.resolvesReducedMotion(
          MediaQuery.disableAnimationsOf(context),
        );
    final active =
        widget.ready &&
        widget.onPressed != null &&
        !widget.busy &&
        !widget.finalized &&
        widget.selected &&
        !_pressed &&
        !reduced &&
        TickerMode.valuesOf(context).enabled;
    if (active) {
      if (!_cycle.isAnimating) _cycle.repeat();
    } else if (_cycle.isAnimating || _cycle.value != 0) {
      _cycle.stop();
      _cycle.value = 0;
    }
  }

  @override
  void dispose() {
    DeviceSettingsController.instance.removeListener(_syncCycle);
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: DeviceSettingsController.instance,
    builder: (context, settings, _) {
      final reduced = settings.resolvesReducedMotion(
        MediaQuery.disableAnimationsOf(context),
      );
      return AnimatedBuilder(
        animation: _cycle,
        builder: (context, _) {
          final indicatorProgress =
              !widget.ready ||
                  widget.onPressed == null ||
                  widget.finalized ||
                  widget.busy
              ? 0.0
              : reduced
              ? .32
              : _pressed
              ? 0.0
              : (_cycle.value / (1500 / 4000)).clamp(0.0, 1.0).toDouble();
          final borderActive =
              widget.ready &&
              widget.onPressed != null &&
              !widget.busy &&
              !widget.finalized &&
              widget.selected &&
              !_pressed &&
              !reduced;
          return CustomPaint(
            key: const ValueKey('daily-command-finalize-frame'),
            foregroundPainter: _FinalizeBorderGlintPainter(
              phase: _cycle.value,
              active: borderActive,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    key: const ValueKey('daily-command-finalize-button'),
                    onPressed:
                        widget.ready &&
                            widget.onPressed != null &&
                            !widget.busy &&
                            !widget.finalized &&
                            !_pressed
                        ? () {
                            if (!_pressed) {
                              setState(() => _pressed = true);
                              _syncCycle();
                            }
                            widget.onPressed?.call();
                          }
                        : null,
                    style: ButtonStyle(
                      minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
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
                    child: Padding(
                      // Leave a separate line of air below the centered title
                      // before the indicator at the bottom of the button.
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        widget.busy || _pressed
                            ? 'DAILY CLOSE IN PROGRESS'
                            : 'FINALIZE DAY',
                        textAlign: TextAlign.center,
                        style: _pixel(
                          11,
                          widget.ready && widget.onPressed != null
                              ? _peak
                              : const Color(0xff607957),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.ready &&
                    widget.onPressed != null &&
                    !widget.busy &&
                    !widget.finalized &&
                    !_pressed)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    height: _finalizeIndicatorThickness,
                    child: LayoutBuilder(
                      builder: (context, constraints) => IgnorePointer(
                        child: SizedBox.expand(
                          key: const ValueKey(
                            'daily-command-finalize-indicator-track',
                          ),
                          child: CustomPaint(
                            painter: _FinalizeIndicatorPainter(
                              progress: indicatorProgress,
                              glow: !reduced,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                key: const ValueKey(
                                  'daily-command-finalize-indicator',
                                ),
                                width: constraints.maxWidth * indicatorProgress,
                                height: _finalizeIndicatorThickness,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _FinalizeIndicatorPainter extends CustomPainter {
  const _FinalizeIndicatorPainter({
    required this.progress,
    required this.glow,
  });

  final double progress;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const segments = 24;
    const gap = 0.6;
    final segmentWidth = (size.width - gap * (segments - 1)) / segments;
    if (segmentWidth <= 0) return;
    final dim = Paint()..color = _peak.withValues(alpha: .22);
    final lit = Paint()..color = _peak;
    final halo = Paint()
      ..color = _peak.withValues(alpha: .35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6);

    for (var i = 0; i < segments; i++) {
      final left = i * (segmentWidth + gap);
      final rect = Rect.fromLTWH(left, 0, segmentWidth, size.height);
      canvas.drawRect(rect, dim);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
    for (var i = 0; i < segments; i++) {
      final left = i * (segmentWidth + gap);
      final rect = Rect.fromLTWH(left, 0, segmentWidth, size.height);
      if (glow) canvas.drawRect(rect, halo);
      canvas.drawRect(rect, lit);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FinalizeIndicatorPainter oldDelegate) =>
      progress != oldDelegate.progress || glow != oldDelegate.glow;
}

class _FinalizeBorderGlintPainter extends CustomPainter {
  const _FinalizeBorderGlintPainter({
    required this.phase,
    required this.active,
  });

  final double phase;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    if (!active || size.isEmpty) return;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1.2),
          const Radius.circular(3),
        ),
      );
    final metric = path.computeMetrics().first;
    final length = metric.length;
    final start = phase * length;
    final end = start + length * .13;
    final segments = <Path>[
      metric.extractPath(start, math.min(end, length)),
      if (end > length) metric.extractPath(0, end - length),
    ];
    final glow = Paint()
      ..color = _peak.withValues(alpha: .78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.8);
    final core = Paint()
      ..color = _peak
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final segment in segments) {
      canvas.drawPath(segment, glow);
      canvas.drawPath(segment, core);
    }
  }

  @override
  bool shouldRepaint(covariant _FinalizeBorderGlintPainter oldDelegate) =>
      phase != oldDelegate.phase || active != oldDelegate.active;
}

DailyCommandCompletionItem _reportItem(
  String label,
  bool recorded, {
  bool incomplete = false,
}) => DailyCommandCompletionItem(
  label: label,
  state: recorded
      ? DailyCommandModuleState.recorded
      : incomplete
      ? DailyCommandModuleState.invalid
      : DailyCommandModuleState.missing,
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

class _CurrentOperation extends StatefulWidget {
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
  State<_CurrentOperation> createState() => _CurrentOperationState();
}

class _CurrentOperationState extends State<_CurrentOperation> {
  final _text = _CycleTextCache();

  @override
  void didUpdateWidget(_CurrentOperation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date || oldWidget.label != widget.label) {
      _text.dispose();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'CURRENT OPERATION. OPERATION DATE ${widget.date.toIso8601String().split('T').first}. CYCLE STATE ${widget.label}',
    child: Tooltip(
      message: widget.help,
      excludeFromSemantics: false,
      child: AspectRatio(
        aspectRatio: 340 / 218,
        child: TweenAnimationBuilder<_CycleLights>(
          tween: _CycleLightTween(_cycleLights(widget.color)),
          duration:
              DeviceSettingsController.instance.value.resolvesReducedMotion(
                MediaQuery.disableAnimationsOf(context),
              )
              ? Duration.zero
              : const Duration(milliseconds: 200),
          builder: (context, lights, child) => CustomPaint(
            painter: _CyclePainter(
              widget.date,
              widget.entry,
              lights,
              widget.label,
              _text,
            ),
          ),
        ),
      ),
    ),
  );
}

class _CycleLightTween extends Tween<_CycleLights> {
  _CycleLightTween(_CycleLights end) : super(end: end);
  @override
  _CycleLights lerp(double t) => (
    ambient: Color.lerp(begin!.ambient, end!.ambient, t)!,
    highlight: Color.lerp(begin!.highlight, end!.highlight, t)!,
  );
}

// The scroll content keeps its original 340 × 218 slot. The 320 × 218
// cluster is centered at the same uniform scale, so the next section stays put.
const _clusterCenter = Offset(160, 102);
final _auxiliaryHousing = RRect.fromRectAndRadius(
  const Rect.fromLTWH(3, 42, 314, 121),
  const Radius.circular(8),
);
final _physicalCluster = Path.combine(
  PathOperation.union,
  Path()..addRRect(_auxiliaryHousing),
  Path()..addOval(Rect.fromCircle(center: _clusterCenter, radius: 81)),
);

class _ConsoleScanlines extends CustomPainter {
  _ConsoleScanlines(this.scroll) : super(repaint: scroll);
  final ScrollController scroll;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width - 16) / 340;
    final offset = Offset(
      8 + 10 * scale,
      8 - (scroll.hasClients ? scroll.offset : 0),
    );
    final exclusion = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setTranslationRaw(offset.dx, offset.dy, 0);
    canvas.save();
    final bounds = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(_physicalCluster.transform(exclusion.storage), Offset.zero);
    canvas.clipRect(Offset.zero & size);
    canvas.clipPath(bounds);
    BaseCampCrt.scanlines(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ConsoleScanlines oldDelegate) =>
      scroll != oldDelegate.scroll;
}

typedef _CycleLights = ({Color ambient, Color highlight});

_CycleLights _cycleLights(Color stateColor) => switch (stateColor) {
  _blue => (
    ambient: const Color(0xff246bff),
    highlight: const Color(0xff78c8ff),
  ),
  _green => (
    ambient: const Color(0xff42d849),
    highlight: const Color(0xffa6ff9a),
  ),
  _red => (
    ambient: const Color(0xffff3737),
    highlight: const Color(0xffff9a83),
  ),
  _ => (ambient: _inactive, highlight: _muted),
};

class _CyclePainter extends CustomPainter {
  _CyclePainter(this.date, this.entry, this.lights, this.label, this.text)
    : super(repaint: entry);
  final DateTime date;
  final Animation<double> entry;
  final _CycleLights lights;
  final String label;
  final _CycleTextCache text;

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
  static final _face = Rect.fromCircle(center: _clusterCenter, radius: 70);
  static final _ring = Rect.fromCircle(center: _clusterCenter, radius: 43);

  static final _ticks = List.generate(48, (i) {
    final angle = (-135 + i * 270 / 47) * math.pi / 180;
    final direction = Offset(math.sin(angle), -math.cos(angle));
    return (
      _clusterCenter + direction * (i % 6 == 0 ? 53 : 59),
      _clusterCenter + direction * 65,
    );
  });
  static final _sideLines = Path()
    ..moveTo(17, 63)
    ..lineTo(81, 63)
    ..lineTo(98, 77)
    ..moveTo(17, 142)
    ..lineTo(81, 142)
    ..lineTo(98, 127)
    ..moveTo(303, 63)
    ..lineTo(239, 63)
    ..lineTo(222, 77)
    ..moveTo(303, 142)
    ..lineTo(239, 142)
    ..lineTo(222, 127);

  static final _material = _recordMaterial();

  static final _haloProfile = [
    for (var i = 0; i <= 112; i++)
      (29 + i / 4, _haloOpacity((29 + i / 4 - 43).abs())),
  ];

  static double _haloOpacity(double distance) {
    var transmission = 1.0;
    for (final (width, opacity) in [
      (28.0, .025),
      (23.0, .035),
      (18.0, .050),
      (13.0, .080),
      (9.0, .140),
      (5.0, .250),
    ]) {
      final edge = ((width / 2 + 1.0 - distance) / 2).clamp(0.0, 1.0);
      transmission *= 1 - opacity * edge * edge * (3 - 2 * edge);
    }
    return 1 - transmission;
  }

  static final _haloStops = [
    0.0,
    for (final (radius, _) in _haloProfile) radius / 57,
  ];

  static ui.Picture _recordMaterial() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();
    canvas.drawRRect(
      _auxiliaryHousing.shift(const Offset(0, 5)),
      paint..color = const Color(0x99000000),
    );
    canvas.drawRRect(
      _auxiliaryHousing,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff626d57),
            Color(0xff354031),
            Color(0xff222b21),
            Color(0xff10170f),
          ],
          stops: [0, .18, .75, 1],
        ).createShader(_auxiliaryHousing.outerRect),
    );
    paint.shader = null;
    canvas.drawRRect(
      _auxiliaryHousing,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = const Color(0xff89947a),
    );
    final display = RRect.fromLTRBR(10, 50, 310, 154, const Radius.circular(4));
    canvas.drawRRect(
      display,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xff040a07),
    );
    canvas.drawRRect(
      display,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff10170f),
    );
    for (final (width, opacity) in [(6.0, .05), (3.0, .16), (1.3, .95)]) {
      canvas.drawPath(
        _sideLines,
        paint
          ..strokeWidth = width
          ..color = _green.withValues(alpha: opacity),
      );
    }
    canvas.drawCircle(
      _clusterCenter + const Offset(0, 5),
      81,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0x80000000),
    );
    canvas.drawCircle(
      _clusterCenter,
      81,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xffa5ae94),
            Color(0xff505b49),
            Color(0xff1a2118),
            Color(0xff747f66),
          ],
          stops: [0, .25, .65, 1],
        ).createShader(Rect.fromCircle(center: _clusterCenter, radius: 81)),
    );
    paint.shader = null;
    canvas.drawCircle(
      _clusterCenter,
      81,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xffa0a990),
    );
    canvas.drawCircle(
      _clusterCenter,
      75,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xff101711),
    );
    canvas.drawCircle(
      _clusterCenter,
      75,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xff080d09),
    );
    canvas.drawCircle(
      _clusterCenter,
      70,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xff040908),
    );
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = size.width / 340;
    canvas.scale(scale);
    canvas.translate(10, 0);
    canvas.drawPicture(_material);
    final t = entry.value;
    final intensity = t * t * (3 - 2 * t);
    final paint = Paint();
    final ambient = lights.ambient;
    final highlight = lights.highlight;
    canvas.drawCircle(
      _clusterCenter,
      70,
      paint
        ..shader = RadialGradient(
          colors: [
            for (final alpha in [.04, .18, .70, .30, .08])
              ambient.withValues(alpha: alpha * intensity),
          ],
          stops: const [0, .48, .73, .90, 1],
        ).createShader(_face),
    );
    paint.shader = null;

    for (var i = 0; i < _ticks.length; i++) {
      final (start, end) = _ticks[i];
      final major = i % 6 == 0;
      final lit = i / 48 < t;
      if (lit) {
        canvas.drawLine(
          start,
          end,
          paint
            ..strokeWidth = major ? 5 : 3
            ..color = ambient.withValues(alpha: .18 * intensity),
        );
      }
      canvas.drawLine(
        start,
        end,
        paint
          ..strokeWidth = major ? 2.3 : 1
          ..color = lit
              ? highlight.withValues(alpha: major ? .95 : .60)
              : _inactive,
      );
    }
    canvas.drawCircle(
      _clusterCenter,
      43,
      paint..color = const Color(0xff030706),
    );
    if (t > 0) {
      final sweep = 2 * math.pi * t;
      // Interpolate the specified concentric halo layers into a single smooth
      // falloff. Clip only the angular extent while the core is sweeping.
      canvas.save();
      if (t < 1) {
        canvas.clipPath(
          Path()
            ..moveTo(_clusterCenter.dx, _clusterCenter.dy)
            ..arcTo(_face, -math.pi / 2, sweep, false)
            ..close(),
        );
      }
      canvas.drawCircle(
        _clusterCenter,
        57,
        paint
          ..shader = ui.Gradient.radial(_clusterCenter, 57, [
            ambient.withValues(alpha: 0),
            for (final (_, opacity) in _haloProfile)
              ambient.withValues(alpha: opacity * intensity),
          ], _haloStops),
      );
      canvas.restore();
      paint.shader = null;
      paint.style = PaintingStyle.stroke;
      canvas.drawArc(
        _ring,
        -math.pi / 2,
        sweep,
        false,
        paint
          ..strokeWidth = 3
          ..color = ambient,
      );
      canvas.drawArc(
        _ring,
        -math.pi / 2,
        sweep,
        false,
        paint
          ..strokeWidth = .9
          ..color = highlight,
      );
    }
    canvas.drawCircle(
      const Offset(160, 129),
      2.5,
      paint
        ..style = PaintingStyle.fill
        ..color = highlight.withValues(alpha: t),
    );

    text.circular('CYCLE STATE', nominal: 7.8, y: 84).paint(canvas, highlight);
    text
        .circular(label, nominal: 19, y: 107)
        .paint(canvas, highlight.withValues(alpha: t));
    text.baseline('CURRENT OPERATION', 160, 15, 11, 320).paint(canvas, _green);
    text
        .baseline(_months[date.month - 1], 45, 86, 12, 63)
        .paint(canvas, _green);
    final day = date.day.toString().padLeft(2, '0');
    text.baseline(day, 43, 132, 38, 64).paint(canvas, _peak);
    text
        .baseline(_weekdays[date.weekday - 1], 273, 95, 19, 68)
        .paint(canvas, _peak);
    text.baseline('${date.year}', 273, 122, 15, 68).paint(canvas, _green);
    text
        .baseline('OPERATION CYCLE MONITOR', 160, 207, 9, 320)
        .paint(canvas, _muted);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CyclePainter oldDelegate) =>
      date != oldDelegate.date ||
      lights != oldDelegate.lights ||
      label != oldDelegate.label ||
      entry != oldDelegate.entry ||
      text != oldDelegate.text;
}

/// Use the laid-out font metrics for the console's centered instrument text.
Rect _cycleInkBounds(TextPainter painter, String text, double size) {
  final boxes = painter.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  );
  var bounds = Rect.zero;
  for (final box in boxes) {
    final rect = box.toRect();
    bounds = bounds.isEmpty ? rect : bounds.expandToInclude(rect);
  }
  return bounds;
}

class _CycleTextCache {
  final _labels =
      <(String, double, double, double, double, bool), _CycleText>{};

  _CycleText circular(
    String value, {
    required double nominal,
    required double y,
  }) {
    final one = _layout(value, 160, y, nominal, 74, circular: true);
    if (nominal < 10 || one.size >= 8) return one;
    final words = value.split(' ');
    var split = -1;
    var smallest = value.length;
    for (var i = 1; i < words.length; i++) {
      final width = math.max(
        words.take(i).join(' ').length,
        words.skip(i).join(' ').length,
      );
      if (width < smallest) {
        smallest = width;
        split = i;
      }
    }
    if (split < 0) return one;
    final adapted = _layout(
      '${words.take(split).join(' ')}\n${words.skip(split).join(' ')}',
      160,
      y,
      nominal,
      74,
      circular: true,
    );
    return adapted.size > one.size ? adapted : one;
  }

  _CycleText baseline(
    String value,
    double x,
    double y,
    double nominal,
    double width,
  ) => _layout(value, x, y, nominal, width);

  _CycleText _layout(
    String value,
    double x,
    double y,
    double nominal,
    double width, {
    bool circular = false,
  }) {
    return _labels.putIfAbsent((value, x, y, nominal, width, circular), () {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      Rect measure(double size) {
        painter.text = TextSpan(text: value, style: _pixel(size, Colors.white));
        painter.layout();
        return _cycleInkBounds(painter, value, size);
      }

      bool fits(Rect ink) {
        if (!circular) return ink.width <= width;
        final dy = (y - 102).abs() + ink.height / 2;
        final available = 2 * math.sqrt(math.max(0.0, 37 * 37 - dy * dy));
        return dy <= 37 &&
            ink.width <= available &&
            (nominal < 10 || y + ink.height / 2 <= 125);
      }

      var fontSize = nominal;
      var ink = measure(fontSize);
      if (!fits(ink)) {
        var lower = 0.0;
        var upper = nominal;
        for (var i = 0; i < 18; i++) {
          final middle = (lower + upper) / 2;
          if (fits(measure(middle))) {
            lower = middle;
          } else {
            upper = middle;
          }
        }
        fontSize = lower;
        ink = measure(fontSize);
      }
      final origin = Offset(
        x - ink.center.dx,
        y -
            (circular
                ? ink.center.dy
                : painter.computeDistanceToActualBaseline(
                    TextBaseline.alphabetic,
                  )),
      );
      return _CycleText(painter, value, origin, ink.shift(origin), fontSize);
    });
  }

  void dispose() {
    for (final text in _labels.values) {
      text.painter.dispose();
    }
    _labels.clear();
  }
}

class _CycleText {
  _CycleText(this.painter, this.value, this.origin, this.bounds, this.size);
  final TextPainter painter;
  final String value;
  final Offset origin;
  final Rect bounds;
  final double size;
  Color? _color;

  void paint(Canvas canvas, Color color) {
    if (color != _color) {
      painter.text = TextSpan(text: value, style: _pixel(size, color));
      _color = color;
    }
    painter.layout();
    painter.paint(canvas, origin);
  }
}

@visibleForTesting
({Rect bounds, double fontSize}) dailyCommandCycleTextFit(
  String value, {
  bool heading = false,
}) {
  final cache = _CycleTextCache();
  final text = cache.circular(
    value,
    nominal: heading ? 7.8 : 19,
    y: heading ? 84 : 107,
  );
  final result = (bounds: text.bounds, fontSize: text.size);
  cache.dispose();
  return result;
}

const _digitAdvance = 27.0;

void _paintDigital(
  Canvas canvas,
  String text,
  Offset top,
  double scale,
  Color color,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: CommandConsoleTypography.family,
        fontFamilyFallback: CommandConsoleTypography.fallback,
        fontWeight: FontWeight.w600,
        fontSize: 44,
        height: 1,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  canvas.save();
  canvas.translate(top.dx - painter.width * scale / 2, top.dy);
  canvas.scale(scale);
  painter.paint(canvas, Offset.zero);
  canvas.restore();
  painter.dispose();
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

Widget _numericReveal({
  Key? key,
  required bool selected,
  required bool available,
  required Widget child,
}) => available
    ? BaseCampVisibleReveal(
        key: key,
        selected: selected,
        builder: (entry) => FadeTransition(opacity: entry, child: child),
      )
    : child;

class _Assessment extends StatelessWidget {
  const _Assessment({
    required this.assessment,
    required this.targets,
    required this.selected,
  });
  final DailyAssessment assessment;
  final DynamicDailyTargetResult? targets;
  final bool selected;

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
              selected: selected,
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
                  child: _numericReveal(
                    selected: selected,
                    available: item.rawValue != null,
                    key: const ValueKey('daily-command-calorie-reveal'),
                    child: _DigitalValue(
                      _signed(item.rawValue as num?, 0),
                      unit: 'kcal',
                      height: 27,
                      color: _severity(item.level),
                    ),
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
              selected: selected,
            ),
          ],
        if (items[DailyAssessmentMetric.steps] case final item?) ...[
          const SizedBox(height: 8),
          _DiagnosticRow(
            title: 'RECENT LOAD / STEPS',
            selected: selected,
            value: _assessmentValue(item, assessment),
            item: item,
            valueSize: 17,
          ),
        ],
        const SizedBox(height: 14),
        _Training(
          item: items[DailyAssessmentMetric.trainingReadiness],
          selected: selected,
        ),
        const SizedBox(height: 14),
        _Output(
          title: 'PRIMARY CONSTRAINT',
          color: _amber,
          fill: const Color(0xff15160a),
          border: const Color(0xff766333),
          height: 43,
          size: 13,
          selected: selected,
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
          selected: selected,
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
        _numericReveal(
          selected: selected,
          available: valid,
          child: _DigitalValue(
            valid ? value.toStringAsFixed(1) : null,
            unit: weight ? 'kg' : '%',
            height: 29,
          ),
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
    required this.selected,
    this.valueSize = 14,
  });
  final String title, value;
  final DailyAssessmentItem item;
  final double valueSize;
  final bool selected;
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
              child: _numericReveal(
                selected: selected,
                available: item.isAvailable,
                key: ValueKey('daily-command-metric-${item.metric.name}'),
                child: Text(
                  value,
                  style: _prose(valueSize),
                  textAlign: TextAlign.end,
                ),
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
    required this.selected,
  });
  final DailyAssessmentItem item;
  final int? target;
  final String unit;
  final bool selected;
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
          BaseCampVisibleReveal(
            key: ValueKey('daily-command-gauge-${item.metric.name}'),
            selected: selected,
            builder: (entry) => RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: fraction, end: fraction),
                duration:
                    DeviceSettingsController.instance.value
                        .resolvesReducedMotion(
                          MediaQuery.disableAnimationsOf(context),
                        )
                    ? Duration.zero
                    : const Duration(milliseconds: 400),
                builder: (context, value, _) => SizedBox(
                  height: 14,
                  child: CustomPaint(
                    painter: _GaugePainter(
                      fraction: value,
                      target: target != null && target! > 0
                          ? 1 / maximum
                          : null,
                      color: color,
                      entry: entry,
                    ),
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
  const _Training({required this.item, required this.selected});
  final DailyAssessmentItem? item;
  final bool selected;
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
          _numericReveal(
            key: const ValueKey('daily-command-training-reveal'),
            selected: selected,
            available: true,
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
            LayoutBuilder(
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
                        child: _numericReveal(
                          selected: selected,
                          available: true,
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
                      ),
                  ],
                );
              },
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
    required this.selected,
    required this.values,
  });
  final String title;
  final Color color, fill, border;
  final double height, size;
  final bool selected;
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
                BaseCampVisibleReveal(
                  selected: selected,
                  builder: (entry) => _TypeReveal(
                    text: value,
                    style: _prose(
                      size,
                      title == 'AVAILABLE RESOURCE' ? _peak : color,
                    ),
                    entry: entry,
                  ),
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

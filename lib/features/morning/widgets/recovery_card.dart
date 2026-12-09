import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/morning_data.dart';
import '../../../core/widgets/global_touch_ripple.dart';
import '../../../core/widgets/dashboard_glass_card.dart';
import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../schedule/widgets/shared_time_picker.dart';
import '../../themes/base_camp/base_camp_retro_theme.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import 'base_camp_status_style.dart';
import 'sleep_score_gauge.dart';

class RecoveryCard extends StatelessWidget {
  final TextEditingController sleepController;
  final TextEditingController sleepScoreController;
  final SleepType sleepType;
  final ValueChanged<SleepType> onSleepTypeChanged;
  final bool sleepTimeUnmeasured;
  final VoidCallback onSleepTimeUnmeasured;
  final VoidCallback onSleepTimeMeasured;
  final bool initiallyExpanded;

  const RecoveryCard({
    super.key,
    required this.sleepController,
    required this.sleepScoreController,
    required this.sleepType,
    required this.onSleepTypeChanged,
    required this.sleepTimeUnmeasured,
    required this.onSleepTimeUnmeasured,
    required this.onSleepTimeMeasured,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return DashboardGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: SectionHeader(icon: Icons.hotel, title: "RECOVERY"),
              ),
              _UnmeasuredToggle(
                key: const ValueKey('Sleep Time-unmeasured-toggle'),
                selected: sleepTimeUnmeasured,
                onPressed: sleepTimeUnmeasured
                    ? onSleepTimeMeasured
                    : onSleepTimeUnmeasured,
              ),
            ],
          ),

          const SizedBox(height: 20),

          Builder(
            builder: (context) {
              final baseCamp = BaseCampRetroTheme.isApplied(Theme.of(context));
              return Text(
                '睡眠タイプ',
                style: baseCamp
                    ? BaseCampRetroTheme.japaneseControl(
                        Theme.of(context).textTheme.bodyMedium,
                      )
                    : const TextStyle(fontWeight: FontWeight.bold),
              );
            },
          ),

          const SizedBox(height: 12),

          Builder(
            builder: (context) {
              final baseCamp = isBaseCampStatus(context);
              final controls = SleepType.values
                  .map(
                    (value) => Builder(
                      builder: (context) {
                        final selected = sleepType == value;
                        final controlColors = isBaseCampStatus(context)
                            ? BaseCampStatusControlColors.resolve(
                                context,
                                selected: selected,
                              )
                            : null;
                        final label = Builder(
                          builder: (context) => Text(
                            value.displayLabel,
                            style:
                                BaseCampRetroTheme.isApplied(Theme.of(context))
                                ? BaseCampRetroTheme.japaneseControl(
                                    Theme.of(context).textTheme.labelLarge,
                                  ).copyWith(color: controlColors?.foreground)
                                : null,
                          ),
                        );
                        final chip = isBaseCampStatus(context)
                            ? baseCampStatusChoiceChip(
                                context: context,
                                label: label,
                                selected: selected,
                                onSelected: (next) {
                                  if (next) onSleepTypeChanged(value);
                                },
                                height: 40,
                                labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                              )
                            : ChoiceChip(
                                label: label,
                                selected: selected,
                                onSelected: (next) {
                                  if (next) onSleepTypeChanged(value);
                                },
                              );
                        return chip.actionableFeedback(
                          role: ActionableFeedbackRole.cursor,
                        );
                      },
                    ),
                  )
                  .toList();
              if (!baseCamp) {
                return Wrap(spacing: 8, runSpacing: 8, children: controls);
              }
              return SizedBox(
                height: 40,
                child: Row(
                  key: const ValueKey('status-sleep-type-row'),
                  children: <Widget>[
                    Expanded(child: controls[0]),
                    const SizedBox(width: 8),
                    Expanded(child: controls[1]),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 20),

          if (sleepTimeUnmeasured)
            const _UnmeasuredValue(title: 'Sleep Time')
          else ...[
            _SleepDurationOrbitalInput(
              title: "Sleep Time",
              controller: sleepController,
              initiallyExpanded: initiallyExpanded,
            ),
          ],

          const SizedBox(height: 20),

          if (sleepTimeUnmeasured)
            const _UnmeasuredValue(title: 'Sleep Score')
          else if (sleepType == SleepType.sleep)
            _SleepScoreGauge(
              key: ValueKey('status-sleep-score-hud-${sleepType.name}'),
              title: "Sleep Score",
              controller: sleepScoreController,
              initiallyExpanded: initiallyExpanded,
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Sleep Score',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Builder(
                  builder: (context) {
                    final classicTerminal =
                        Theme.of(context)
                            .extension<OperationSurfaceTheme>()
                            ?.useClassicTerminal ??
                        false;
                    return TextButton(
                      onPressed: null,
                      child: Text(
                        '仮眠',
                        style: classicTerminal
                            ? BaseCampRetroTheme.japaneseControl(
                                Theme.of(context).textTheme.labelLarge,
                              )
                            : const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: Colors.lightBlueAccent,
                              ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SleepDurationOrbitalInput extends StatefulWidget {
  const _SleepDurationOrbitalInput({
    required this.title,
    required this.controller,
    required this.initiallyExpanded,
  });

  final String title;
  final TextEditingController controller;
  final bool initiallyExpanded;

  @override
  State<_SleepDurationOrbitalInput> createState() =>
      _SleepDurationOrbitalInputState();
}

class _SleepDurationOrbitalInputState
    extends State<_SleepDurationOrbitalInput> {
  late bool _collapsed;
  Duration get _duration {
    final parts = widget.controller.text.split(':');
    final hour = int.tryParse(parts.first) ?? 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return Duration(
      hours: hour < 0 ? 0 : hour,
      minutes: minute.clamp(0, 59).toInt(),
    );
  }

  @override
  void initState() {
    super.initState();
    _collapsed = !widget.initiallyExpanded && widget.controller.text.isNotEmpty;
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _selectDuration() async {
    final result = await showSharedDurationPicker(
      context,
      initialDuration: _duration,
    );
    if (!mounted || result == null) return;
    widget.controller.text =
        '${result.inHours}:${result.inMinutes.remainder(60).toString().padLeft(2, '0')}';
    setState(() => _collapsed = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_collapsed && widget.controller.text.isNotEmpty) {
      return _CollapsedRecoveryValue(
        key: const ValueKey('status-sleep-duration-picker'),
        label: widget.title,
        value: widget.controller.text,
        onTap: () => _selectDuration(),
      );
    }
    return Semantics(
      button: true,
      label: 'Sleep duration ${widget.controller.text}',
      child: InkWell(
        key: const ValueKey('status-sleep-duration-picker'),
        onTap: _selectDuration,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 68,
          decoration: BoxDecoration(
            color: colors.surfaceContainer.withValues(alpha: .28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.primary.withValues(alpha: .38)),
          ),
          child: Row(
            children: [
              const SizedBox(width: 14),
              const Icon(Icons.bedtime_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Text('時間・分', style: Theme.of(context).textTheme.labelSmall),
                  ],
                ),
              ),
              if (isBaseCampStatus(context))
                SizedBox(
                  width: 104,
                  child: BaseCampStatusLcdWindow(
                    key: const ValueKey('status-sleep-duration-lcd-window'),
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: BaseCampStatusFittedReadout(
                      text: widget.controller.text,
                      style: baseCampStatusReadoutStyle(
                        context,
                        Theme.of(context).textTheme.headlineSmall,
                        fontSize: 20,
                      ),
                    ),
                  ),
                )
              else
                Text(
                  widget.controller.text,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFamily: 'ShareTechMono',
                  ),
                ),
              const SizedBox(width: 10),
              Icon(Icons.chevron_right, color: colors.primary),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ).actionableFeedback(role: ActionableFeedbackRole.cursor),
    );
  }
}

class _SleepScoreGauge extends StatefulWidget {
  const _SleepScoreGauge({
    super.key,
    required this.title,
    required this.controller,
    required this.initiallyExpanded,
  });
  final String title;
  final TextEditingController controller;
  final bool initiallyExpanded;
  @override
  State<_SleepScoreGauge> createState() => _SleepScoreGaugeState();
}

class _SleepScoreGaugeState extends State<_SleepScoreGauge> {
  static const _preferenceKey = 'status_sleep_score_gauge_v1';
  SleepScoreGaugeDesign _design = SleepScoreGaugeDesign.a;
  bool _gaugeChosen = false;
  late bool _editing;

  @override
  void initState() {
    super.initState();
    _editing =
        widget.initiallyExpanded ||
        int.tryParse(widget.controller.text) == null;
    _loadGauge();
  }

  Future<void> _loadGauge() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted || _gaugeChosen) return;
    final stored = preferences.getString(_preferenceKey);
    final design = SleepScoreGaugeDesign.values.firstWhere(
      (design) => design.name == stored,
      orElse: () => SleepScoreGaugeDesign.a,
    );
    if (_design != design) setState(() => _design = design);
  }

  Future<void> _selectGauge(SleepScoreGaugeDesign design) async {
    setState(() {
      _gaugeChosen = true;
      _design = design;
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_preferenceKey, design.name);
  }

  void _set(double value) =>
      widget.controller.text = value.round().clamp(0, 100).toString();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final score = (int.tryParse(value.text) ?? 80).clamp(0, 100);
        if (!_editing && value.text.isNotEmpty) {
          return _CollapsedRecoveryValue(
            key: const ValueKey('status-sleep-score-collapsed'),
            label: widget.title,
            value: '$score',
            onTap: () => setState(() => _editing = true),
          );
        }

        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final baseCamp = isBaseCampStatus(context);
        final numericStyle = baseCamp
            ? baseCampStatusReadoutStyle(context, theme.textTheme.headlineLarge)
            : (theme.textTheme.headlineLarge ?? const TextStyle()).copyWith(
                fontFamily: 'ShareTechMono',
              );
        final numericReadout = Text.rich(
          key: const ValueKey('status-sleep-score-lcd-readout'),
          TextSpan(
            text: '$score',
            children: const [
              TextSpan(text: '/100', style: TextStyle(fontSize: 12)),
            ],
          ),
          style: numericStyle.copyWith(
            fontSize: 36,
            height: 1,
            fontWeight: FontWeight.bold,
            textBaseline: TextBaseline.alphabetic,
          ),
          maxLines: 1,
          softWrap: false,
        );
        final readout = baseCamp
            ? BaseCampStatusLcdWindow(
                key: const ValueKey('status-sleep-score-lcd-window'),
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final measure = TextPainter(
                      text: TextSpan(
                        style: numericReadout.style,
                        children: [numericReadout.textSpan!],
                      ),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 1,
                    )..layout();
                    final scaleX = (constraints.maxWidth / measure.width).clamp(
                      0.0,
                      1.0,
                    );
                    measure.dispose();
                    return OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      child: Transform.scale(
                        scaleX: scaleX,
                        alignment: Alignment.centerLeft,
                        child: numericReadout,
                      ),
                    );
                  },
                ),
              )
            : numericReadout;
        void complete() => setState(() => _editing = false);
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final design in SleepScoreGaugeDesign.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Tooltip(
                      message: design.label,
                      child: baseCamp
                          ? BaseCampMechanicalButton(
                              key: ValueKey(
                                'status-sleep-score-gauge-${design.name}',
                              ),
                              selected: _design == design,
                              onPressed: () => _selectGauge(design),
                              width: 44,
                              height: 40,
                              child: Text(design.name.toUpperCase()),
                            )
                          : ChoiceChip(
                              key: ValueKey(
                                'status-sleep-score-gauge-${design.name}',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              label: Text(design.name.toUpperCase()),
                              selected: _design == design,
                              showCheckmark: false,
                              onSelected: (_) => _selectGauge(design),
                            ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (baseCamp)
                  Expanded(child: readout)
                else
                  Flexible(child: readout),
                const SizedBox(width: 8),
                _stepButton(
                  context,
                  'minus',
                  'Decrease sleep score',
                  Icons.remove,
                  score > 0 ? () => _set(score - 1.0) : null,
                ),
                const SizedBox(width: 8),
                _stepButton(
                  context,
                  'plus',
                  'Increase sleep score',
                  Icons.add,
                  score < 100 ? () => _set(score + 1.0) : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: SleepScoreGauge(
                  key: const ValueKey('status-sleep-score-display-gauge'),
                  design: _design,
                  score: score,
                  palette: baseCamp
                      ? BaseCampTerminalPaletteScope.of(context)
                      : null,
                ),
              ),
            ),
            if (baseCamp)
              BaseCampInstrumentGauge(
                key: const ValueKey('status-sleep-score-ruler'),
                position: score / 100,
                semanticLabel: 'Sleep score $score',
                onChanged: (value) => _set(value * 100),
                markerKey: const ValueKey('status-sleep-score-marker'),
              )
            else
              Slider(
                key: const ValueKey('status-sleep-score-ruler'),
                value: score.toDouble(),
                max: 100,
                divisions: 100,
                semanticFormatterCallback: (value) =>
                    'Sleep score ${value.round()}',
                onChanged: _set,
              ),
            Align(
              alignment: Alignment.centerRight,
              child: baseCamp
                  ? BaseCampStatusCompletionButton(
                      key: const ValueKey('status-sleep-score-done'),
                      width: 100,
                      onPressed: complete,
                    )
                  : TextButton(
                      key: const ValueKey('status-sleep-score-done'),
                      onPressed: complete,
                      child: const Text('完了'),
                    ).actionableFeedback(role: ActionableFeedbackRole.cursor),
            ),
          ],
        );
        return baseCamp
            ? Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                decoration: BoxDecoration(
                  color: colors.surfaceContainer,
                  border: Border.all(color: colors.outline),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: controls,
              )
            : controls;
      },
    );
  }

  Widget _stepButton(
    BuildContext context,
    String key,
    String tooltip,
    IconData icon,
    VoidCallback? onPressed,
  ) {
    final buttonKey = ValueKey('status-sleep-score-$key');
    if (isBaseCampStatus(context)) {
      return Tooltip(
        message: tooltip,
        child: BaseCampMechanicalButton(
          key: buttonKey,
          width: 44,
          height: 44,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          child: Icon(icon),
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(10);
    return Tooltip(
      key: buttonKey,
      message: tooltip,
      child: SizedBox.square(
        dimension: 44,
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: colors.primary.withValues(alpha: enabled ? .52 : .16),
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: radius,
            child: Icon(
              icon,
              size: 19,
              color: enabled
                  ? colors.primary
                  : colors.onSurface.withValues(alpha: .30),
            ),
          ),
        ),
      ),
    ).actionableFeedback(enabled: enabled, role: ActionableFeedbackRole.cursor);
  }
}

class _CollapsedRecoveryValue extends StatelessWidget {
  const _CollapsedRecoveryValue({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label, value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final baseCamp = isBaseCampStatus(context);
    return Semantics(
      button: true,
      label: '$label $value 再編集',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.surfaceContainer.withValues(alpha: .22),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: .35)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (baseCamp)
                BaseCampStatusLcdWindow(
                  finishedValue: true,
                  child: BaseCampStatusFittedReadout(
                    text: value,
                    style: baseCampStatusReadoutStyle(
                      context,
                      Theme.of(context).textTheme.titleLarge,
                      fontSize: 16,
                      color: color,
                    ),
                  ),
                )
              else
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'ShareTechMono',
                  ),
                ),
              Icon(Icons.edit_outlined, size: 18, color: color),
            ],
          ),
        ),
      ).actionableFeedback(role: ActionableFeedbackRole.cursor),
    );
  }
}

class _UnmeasuredToggle extends StatelessWidget {
  const _UnmeasuredToggle({
    super.key,
    required this.selected,
    required this.onPressed,
  });

  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final baseCamp = BaseCampRetroTheme.isApplied(Theme.of(context));
    final controlColors = isBaseCampStatus(context)
        ? BaseCampStatusControlColors.resolve(context, selected: selected)
        : null;
    final label = Text(
      '未計測',
      style: baseCamp
          ? BaseCampRetroTheme.japaneseControl(
              Theme.of(context).textTheme.labelLarge,
            ).copyWith(color: controlColors?.foreground)
          : null,
    );
    final chip = isBaseCampStatus(context)
        ? baseCampStatusChoiceChip(
            context: context,
            label: label,
            selected: selected,
            onSelected: (_) => onPressed(),
          )
        : ChoiceChip(
            label: label,
            selected: selected,
            onSelected: (_) => onPressed(),
          );
    return chip.actionableFeedback(role: ActionableFeedbackRole.cursor);
  }
}

class _UnmeasuredValue extends StatelessWidget {
  const _UnmeasuredValue({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final classicTerminal =
        Theme.of(
          context,
        ).extension<OperationSurfaceTheme>()?.useClassicTerminal ??
        false;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            '未計測',
            style: classicTerminal
                ? BaseCampRetroTheme.japaneseControl(
                    Theme.of(context).textTheme.titleMedium,
                  ).copyWith(color: Theme.of(context).colorScheme.primary)
                : const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.lightBlueAccent,
                  ),
          ),
        ),
      ],
    );
  }
}

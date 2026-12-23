import 'dart:async';

import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../../core/models/operation_civil_time.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/operation_flip_tile.dart';
import '../../../core/widgets/section_header.dart';
import '../models/training_v2_form_controller.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';
import 'training_plan_chalkboard.dart';

Color trainingSessionStateColor(TrainingPresentationState state) =>
    switch (state) {
      TrainingPresentationState.active => const Color(0xff79d0a1),
      TrainingPresentationState.paused => const Color(0xffefc276),
      _ => const Color(0xffb0b8aa),
    };

class TrainingSessionV2Form extends StatelessWidget {
  final TrainingV2FormController controller;
  final bool active;
  final VoidCallback onChanged;
  final DateTime Function() now;
  final Future<void> Function()? onStartTraining;
  final Future<void> Function()? onEndTraining;
  final Future<void> Function()? onUndoEnd;
  final Future<void> Function(TimeOfDay value)? onEditStartTime;
  final Future<void> Function(TimeOfDay value)? onEditEndTime;

  const TrainingSessionV2Form({
    super.key,
    required this.controller,
    this.active = false,
    required this.onChanged,
    DateTime Function()? now,
    this.onStartTraining,
    this.onEndTraining,
    this.onUndoEnd,
    this.onEditStartTime,
    this.onEditEndTime,
  }) : now = now ?? DateTime.now;

  @override
  Widget build(BuildContext context) {
    final classicTerminal =
        Theme.of(
          context,
        ).extension<OperationSurfaceTheme>()?.useClassicTerminal ??
        false;
    final colorScheme = Theme.of(context).colorScheme;
    final state = trainingPresentationState(
      startTime: controller.startTime,
      endTime: controller.endTime,
      isPaused: controller.isPaused,
      isEditing: !active,
    );
    final board = TrainingEntryBoardScope.active(context);
    return TrainingEntryBoard(
      key: const ValueKey('training-session-card'),
      title: 'SESSION',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!board)
                const Expanded(
                  child: SectionHeader(
                    icon: Icons.event_note,
                    title: 'SESSION',
                  ),
                ),
              if (board) const Spacer(),
              if (state == TrainingPresentationState.active ||
                  state == TrainingPresentationState.paused)
                Container(
                  key: const ValueKey('training-active-state'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: board
                          ? trainingSessionStateColor(state)
                          : classicTerminal
                          ? colorScheme.outline
                          : state == TrainingPresentationState.active
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                    borderRadius: BorderRadius.circular(
                      classicTerminal ? 4 : 999,
                    ),
                    color: board
                        ? trainingSessionStateColor(
                            state,
                          ).withValues(alpha: .12)
                        : classicTerminal
                        ? colorScheme.surfaceContainerHighest
                        : (state == TrainingPresentationState.active
                                  ? AppColors.success
                                  : AppColors.warning)
                              .withValues(alpha: 0.12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (board) ...[
                        Icon(
                          Icons.circle,
                          size: 7,
                          color: trainingSessionStateColor(state),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        state == TrainingPresentationState.active
                            ? 'ACTIVE'
                            : 'PAUSED',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: board
                                  ? trainingSessionStateColor(state)
                                  : classicTerminal
                                  ? colorScheme.onSurface
                                  : state == TrainingPresentationState.active
                                  ? AppColors.success
                                  : AppColors.warning,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          AppSpacing.gapSM,
          _TrainingTimeActions(
            controller: controller,
            onChanged: onChanged,
            now: now,
            onStartTraining: onStartTraining,
            onEndTraining: onEndTraining,
            onUndoEnd: onUndoEnd,
            onEditStartTime: onEditStartTime,
            onEditEndTime: onEditEndTime,
          ),
          AppSpacing.gapSM,
          TextField(
            controller: controller.sessionName,
            decoration: const InputDecoration(labelText: 'SESSION NAME'),
            onChanged: (_) => onChanged(),
          ).inputFeedback(),
          AppSpacing.gapSM,
          TextField(
            controller: controller.sessionMemo,
            decoration: const InputDecoration(labelText: 'SESSION MEMO'),
            minLines: 2,
            maxLines: 3,
            onChanged: (_) => onChanged(),
          ).inputFeedback(),
          AppSpacing.gapSM,
          LayoutBuilder(
            builder: (context, constraints) {
              final dynamicStretch = _TriStateField(
                label: 'DYNAMIC STRETCH',
                value: controller.dynamicStretchCompleted,
                onChanged: (value) {
                  controller.dynamicStretchCompleted = value;
                  onChanged();
                },
              );
              final cooldownStretch = _TriStateField(
                label: 'COOLDOWN STRETCH',
                value: controller.cooldownStretchCompleted,
                onChanged: (value) {
                  controller.cooldownStretchCompleted = value;
                  onChanged();
                },
              );
              if (constraints.maxWidth < 300) {
                return Column(
                  children: [dynamicStretch, AppSpacing.gapSM, cooldownStretch],
                );
              }
              return Row(
                children: [
                  Expanded(child: dynamicStretch),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: cooldownStretch),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TrainingTimeActions extends StatefulWidget {
  final TrainingV2FormController controller;
  final VoidCallback onChanged;
  final DateTime Function() now;
  final Future<void> Function()? onStartTraining;
  final Future<void> Function()? onEndTraining;
  final Future<void> Function()? onUndoEnd;
  final Future<void> Function(TimeOfDay value)? onEditStartTime;
  final Future<void> Function(TimeOfDay value)? onEditEndTime;

  const _TrainingTimeActions({
    required this.controller,
    required this.onChanged,
    required this.now,
    required this.onStartTraining,
    required this.onEndTraining,
    required this.onUndoEnd,
    required this.onEditStartTime,
    required this.onEditEndTime,
  });

  @override
  State<_TrainingTimeActions> createState() => _TrainingTimeActionsState();
}

class _TrainingTimeActionsState extends State<_TrainingTimeActions> {
  Timer? _timer;
  late DateTime _currentTime;

  @override
  void initState() {
    super.initState();
    _currentTime = widget.now();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _TrainingTimeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.controller.isPaused || _timer != null) {
      _currentTime = widget.now();
    }
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    final active =
        widget.controller.startTime != null &&
        widget.controller.endTime == null &&
        !widget.controller.isPaused;
    if (active && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _currentTime = widget.now());
      });
    } else if (!active && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.controller.startTime;
    final end = widget.controller.endTime;
    final board = TrainingEntryBoardScope.active(context);
    if (board) {
      final elapsed = start == null
          ? '00:00:00'
          : end != null
          ? _duration(start, end)
          : _elapsed(start, _currentTime);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TrainingSessionLedTimer(
            label: end == null ? 'ELAPSED' : 'DURATION',
            value: elapsed,
            status: start == null
                ? 'READY'
                : end != null
                ? 'ENDED'
                : widget.controller.isPaused
                ? 'PAUSED'
                : 'ACTIVE',
          ),
          AppSpacing.gapSM,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _TimeField(
                  label: 'START',
                  value: start == null ? '—' : _displayTime(start),
                  onEdit: start == null
                      ? null
                      : () => _editStart(context, start),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _TimeField(
                  label: 'END',
                  value: end == null
                      ? '—'
                      : _displayTime(end, startTime: start),
                  onEdit: end == null ? null : () => _editEnd(context, end),
                ),
              ),
            ],
          ),
          AppSpacing.gapSM,
          if (start == null)
            _startButton()
          else if (end == null && !widget.controller.isPaused)
            _pauseButton()
          else if (end == null && widget.controller.isPaused)
            _resumeButton(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TimeField(
          label: 'START TIME',
          value: _displayTime(start),
          onEdit: start == null ? null : () => _editStart(context, start),
        ),
        AppSpacing.gapSM,
        if (start == null)
          _startButton()
        else
          OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.play_arrow),
            label: const Text('START TRAINING'),
          ).actionableFeedback(),
        AppSpacing.gapSM,
        _TimeField(
          label: 'END TIME',
          value: _displayTime(end, startTime: start),
          onEdit: end == null ? null : () => _editEnd(context, end),
        ),
        AppSpacing.gapSM,
        if (start != null && end != null) ...[
          _DurationField(label: 'DURATION', value: _duration(start, end)),
        ] else if (start != null && !widget.controller.isPaused) ...[
          _DurationField(
            label: 'ELAPSED',
            value: _elapsed(start, _currentTime),
          ),
          AppSpacing.gapSM,
          _pauseButton(),
        ] else if (start != null &&
            end == null &&
            widget.controller.isPaused) ...[
          AppSpacing.gapSM,
          _resumeButton(),
        ],
      ],
    );
  }

  Widget _startButton() => OutlinedButton.icon(
    style: _stateButtonStyle(TrainingPresentationState.active),
    onPressed: () async {
      final action = widget.onStartTraining;
      if (action != null) {
        await action();
      } else {
        widget.controller.startTraining(widget.now());
        widget.onChanged();
      }
    },
    icon: const Icon(Icons.play_arrow),
    label: const Text('START TRAINING'),
  ).actionableFeedback();

  Widget _pauseButton() => OutlinedButton.icon(
    style: _stateButtonStyle(TrainingPresentationState.active),
    onPressed: () async {
      final action = widget.onEndTraining;
      if (action != null) {
        await action();
      } else {
        widget.controller.endTraining(widget.now());
        widget.onChanged();
      }
    },
    icon: const Icon(Icons.pause),
    label: const Text('PAUSE TRAINING'),
  ).actionableFeedback();

  Widget _resumeButton() => OutlinedButton.icon(
    style: _stateButtonStyle(TrainingPresentationState.paused),
    onPressed: () async {
      final action = widget.onUndoEnd;
      if (action != null) {
        await action();
      } else {
        widget.controller.undoEnd();
        widget.onChanged();
      }
    },
    icon: const Icon(Icons.undo),
    label: const Text('RESUME TRAINING'),
  ).actionableFeedback();

  ButtonStyle? _stateButtonStyle(TrainingPresentationState state) {
    if (!TrainingEntryBoardScope.active(context)) return null;
    final color = trainingSessionStateColor(state);
    return OutlinedButton.styleFrom(
      foregroundColor: color,
      side: BorderSide(color: color),
    );
  }

  Future<void> _editStart(BuildContext context, String source) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _timeOfDay(source),
    );
    if (selected == null || !context.mounted) return;
    try {
      final action = widget.onEditStartTime;
      if (action != null) {
        await action(selected);
      } else {
        widget.controller.editStartTime(selected, now: widget.now());
        widget.onChanged();
      }
    } on TrainingTimeValidationException catch (error) {
      if (!context.mounted) return;
      _showError(context, error.message);
    }
  }

  Future<void> _editEnd(BuildContext context, String source) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _timeOfDay(source),
    );
    if (selected == null || !context.mounted) return;
    try {
      final action = widget.onEditEndTime;
      if (action != null) {
        await action(selected);
      } else {
        widget.controller.editEndTime(selected);
        widget.onChanged();
      }
    } on TrainingTimeValidationException catch (error) {
      if (!context.mounted) return;
      _showError(context, error.message);
    }
  }

  void _showError(BuildContext context, String message) {
    showBaseCampOperationNotice(
      context,
      title: 'TRAINING TIME',
      message: message,
      result: BaseCampOperationNoticeResult.failure,
    );
  }
}

/// A self-contained wall instrument. All geometry, including the separators,
/// scales together so the readout stays centered at every viewport width.
class TrainingSessionLedTimer extends StatelessWidget {
  const TrainingSessionLedTimer({
    super.key,
    required this.label,
    required this.value,
    required this.status,
  });

  final String label;
  final String value;
  final String status;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${label == 'DURATION' ? '所要時間' : '経過時間'} $value',
    child: ExcludeSemantics(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 310),
          child: AspectRatio(
            aspectRatio: 310 / 152,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SessionLedPainter(label, value, status),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SessionLedPainter extends CustomPainter {
  const _SessionLedPainter(this.label, this.value, this.status);

  final String label;
  final String value;
  final String status;

  static const _segments = <int>[
    0x3f,
    0x06,
    0x5b,
    0x4f,
    0x66,
    0x6d,
    0x7d,
    0x07,
    0x7f,
    0x6f,
  ];
  static const _off = Color(0xff290d10);
  static const _red = Color(0xffff4545);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 310, size.height / 152);
    final paint = Paint();
    RRect rounded(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    void fill(RRect rect, Color color) {
      paint
        ..shader = null
        ..color = color;
      canvas.drawRRect(rect, paint);
    }

    void gradient(RRect rect, List<Color> colors) {
      paint
        ..color = Colors.white
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, paint);
      paint.shader = null;
    }

    fill(rounded(2, 8, 306, 143, 11), const Color(0xff080b09));
    for (final x in [25.0, 263.0]) {
      fill(rounded(x, 1, 22, 13, 3), const Color(0xff202522));
      fill(rounded(x + 3, 2, 16, 2, 1), const Color(0xff626760));
    }
    gradient(rounded(2, 5, 306, 140, 10), const [
      Color(0xff535951),
      Color(0xff252a26),
      Color(0xff111512),
      Color(0xff080b09),
    ]);
    fill(rounded(10, 7, 290, 1.5, 1), const Color(0xff747970));
    fill(rounded(5, 20, 4, 111, 2), const Color(0xff333a33));
    fill(rounded(301, 20, 4, 111, 2), const Color(0xff090c0a));
    fill(rounded(10, 138, 290, 5, 2), const Color(0xff080b09));
    fill(rounded(15, 137, 280, 1, 1), const Color(0xff41473f));
    fill(rounded(15, 12, 280, 130, 7), const Color(0xff090c0a));
    fill(rounded(17, 14, 276, 126, 5), const Color(0xff3b423b));
    final window = rounded(18, 15, 274, 124, 5);
    gradient(window, const [Color(0xff111714), Color(0xff050807)]);
    canvas.save();
    canvas.clipRRect(window);
    paint
      ..color = const Color(0x0cffffff)
      ..shader = null;
    canvas.drawPath(
      Path()
        ..moveTo(18, 15)
        ..lineTo(150, 15)
        ..lineTo(18, 49)
        ..close(),
      paint,
    );
    canvas.restore();

    void caption(String text, double x, double y, bool right, Color color) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'IBMPlexMono',
            fontSize: 9,
            color: color,
            letterSpacing: 0.8,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      painter.paint(canvas, Offset(right ? x - painter.width : x, y));
    }

    caption(label, 28, 24, false, const Color(0xffb0b8aa));
    caption(
      status,
      282,
      24,
      true,
      status == 'ACTIVE'
          ? const Color(0xff79d0a1)
          : status == 'PAUSED'
          ? const Color(0xffefc276)
          : const Color(0xffb0b8aa),
    );

    final chars = value.split('');
    const digitWidth = 32.0, colonWidth = 10.0, gap = 4.0;
    final width =
        chars.fold<double>(
          0,
          (sum, char) => sum + (char == ':' ? colonWidth : digitWidth),
        ) +
        (chars.length - 1) * gap;
    final scale = width > 240 ? 240 / width : 1.0;
    canvas.save();
    canvas.translate((310 - width * scale) / 2, 51);
    canvas.scale(scale);
    var x = 0.0;
    for (final char in chars) {
      canvas.save();
      canvas.translate(x, 0);
      if (char == ':') {
        for (final y in [19.0, 39.0]) {
          _light(
            canvas,
            Path()..addOval(Rect.fromCircle(center: Offset(5, y), radius: 2.8)),
            true,
          );
        }
        x += colonWidth + gap;
      } else {
        final digit = int.tryParse(char);
        final mask = digit == null ? 0 : _segments[digit];
        Path horizontal(double y) => Path()
          ..moveTo(4, y)
          ..lineTo(7, y - 3)
          ..lineTo(25, y - 3)
          ..lineTo(28, y)
          ..lineTo(25, y + 3)
          ..lineTo(7, y + 3)
          ..close();
        Path vertical(double vx, double y) => Path()
          ..moveTo(vx, y)
          ..lineTo(vx + 3, y + 3)
          ..lineTo(vx + 3, y + 19)
          ..lineTo(vx, y + 22)
          ..lineTo(vx - 3, y + 19)
          ..lineTo(vx - 3, y + 3)
          ..close();
        final paths = [
          horizontal(3),
          vertical(28, 6),
          vertical(28, 30),
          horizontal(55),
          vertical(4, 30),
          vertical(4, 6),
          horizontal(29),
        ];
        for (var i = 0; i < paths.length; i++) {
          _light(canvas, paths[i], (mask & (1 << i)) != 0);
        }
        x += digitWidth + gap;
      }
      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
  }

  void _light(Canvas canvas, Path path, bool on) {
    if (on) {
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0x48ff2929)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xccff302b)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
    canvas.drawPath(path, Paint()..color = on ? _red : _off);
  }

  @override
  bool shouldRepaint(covariant _SessionLedPainter oldDelegate) =>
      label != oldDelegate.label ||
      value != oldDelegate.value ||
      status != oldDelegate.status;
}

class _TimeField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onEdit;

  const _TimeField({
    required this.label,
    required this.value,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (TrainingEntryBoardScope.active(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          if (onEdit != null)
            TextButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('EDIT'),
            ).inputFeedback(),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: Text(label)),
        Text(value, style: TextStyle(color: Theme.of(context).primaryColor)),
        if (onEdit != null) ...[
          AppSpacing.gapSM,
          TextButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('EDIT'),
          ).inputFeedback(),
        ],
      ],
    );
  }
}

class _DurationField extends StatelessWidget {
  final String label;
  final String value;

  const _DurationField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        AppSpacing.gapSM,
        _FlipTimer(label: label, value: value),
      ],
    );
  }
}

class _FlipTimer extends StatelessWidget {
  static const _digitGap = 4.0;
  static const _separatorWidth = 14.0;

  final String label;
  final String value;

  const _FlipTimer({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    if (!RegExp(r'^\d{2}:\d{2}:\d{2}$').hasMatch(value)) {
      return Semantics(
        key: ValueKey('flip-timer-$label'),
        label: '$label $value',
        child: ExcludeSemantics(
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }
    final digits = value.replaceAll(':', '').split('');
    return Semantics(
      key: ValueKey('flip-timer-$label'),
      label: '$label $value',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 280.0;
            final fixedWidth = _digitGap * 3 + _separatorWidth * 2;
            final cellWidth = ((availableWidth - fixedWidth) / 6).clamp(
              28.0,
              38.0,
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _FlipCell(index: 0, digit: digits[0], width: cellWidth),
                const SizedBox(width: _digitGap),
                _FlipCell(index: 1, digit: digits[1], width: cellWidth),
                const _FlipSeparator(),
                _FlipCell(index: 2, digit: digits[2], width: cellWidth),
                const SizedBox(width: _digitGap),
                _FlipCell(index: 3, digit: digits[3], width: cellWidth),
                const _FlipSeparator(),
                _FlipCell(index: 4, digit: digits[4], width: cellWidth),
                const SizedBox(width: _digitGap),
                _FlipCell(index: 5, digit: digits[5], width: cellWidth),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FlipCell extends StatelessWidget {
  final int index;
  final String digit;
  final double width;

  const _FlipCell({
    required this.index,
    required this.digit,
    required this.width,
  });

  @override
  Widget build(BuildContext context) {
    return OperationFlipTile(
      key: ValueKey('flip-cell-$index'),
      value: digit,
      valueKey: ValueKey('flip-digit-$index-$digit'),
      width: width,
      height: (width * 1.35).clamp(42.0, 52.0),
      textStyle: Theme.of(context).textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1,
      ),
    );
  }
}

class _FlipSeparator extends StatelessWidget {
  const _FlipSeparator();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: _FlipTimer._separatorWidth,
    child: Center(
      child: Text(
        ':',
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

TimeOfDay _timeOfDay(String source) {
  final clock = OperationCivilTime.tryParse(source.substring(11, 16));
  if (clock == null) {
    throw const FormatException('Invalid training clock time.');
  }
  return TimeOfDay(hour: clock.hourOfDay, minute: clock.minute);
}

String _displayTime(String? value, {String? startTime}) {
  if (value == null) return 'NO DATA';
  final time = value.substring(11, 16);
  if (startTime == null ||
      value.substring(0, 10) == startTime.substring(0, 10)) {
    return time;
  }
  final startDate = DateTime.parse(startTime.substring(0, 10));
  final valueDate = DateTime.parse(value.substring(0, 10));
  if (valueDate.difference(startDate).inDays == 1) return '翌 $time';
  return '${value.substring(5, 10).replaceFirst('-', '/')} $time';
}

String _elapsed(String start, DateTime now) {
  final duration = now.difference(DateTime.parse(start));
  return duration.isNegative ? 'NOT AVAILABLE' : _formatDuration(duration);
}

String _duration(String start, String end) =>
    _formatDuration(DateTime.parse(end).difference(DateTime.parse(start)));

String _formatDuration(Duration value) {
  final hours = value.inHours.toString().padLeft(2, '0');
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}

class _TriStateField extends StatelessWidget {
  final String label;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  const _TriStateField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: switch (value) {
        true => 'completed',
        false => 'notCompleted',
        null => 'notRecorded',
      },
      decoration: InputDecoration(labelText: label),
      items: const [
        DropdownMenuItem(
          value: 'notRecorded',
          child: Text('NO DATA', overflow: TextOverflow.ellipsis),
        ),
        DropdownMenuItem(
          value: 'completed',
          child: Text('COMPLETED', overflow: TextOverflow.ellipsis),
        ),
        DropdownMenuItem(
          value: 'notCompleted',
          child: Text('NOT COMPLETED', overflow: TextOverflow.ellipsis),
        ),
      ],
      onChanged: (value) => onChanged(switch (value) {
        'completed' => true,
        'notCompleted' => false,
        _ => null,
      }),
    ).inputFeedback();
  }
}

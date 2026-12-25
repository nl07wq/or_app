import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../../core/models/cardio_entry.dart';
import '../../../core/models/cardio_entry_v2.dart';
import '../../../core/theme/app_spacing.dart';
import '../models/training_v2_form_controller.dart';
import '../services/training_cardio_calorie_calculator.dart';
import '../services/training_v2_form_mapper.dart';
import 'training_collapsible_card.dart';
import 'training_plan_chalkboard.dart';

class TrainingCardioV2Editor extends StatelessWidget {
  final int index;
  final TrainingV2CardioFormController controller;
  final bool expanded;
  final TrainingCardioCalorieResult calorieResult;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  const TrainingCardioV2Editor({
    super.key,
    required this.index,
    required this.controller,
    required this.expanded,
    required this.calorieResult,
    required this.onToggle,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final title = controller.type == null
        ? 'CARDIO ${index + 1}'
        : _typeLabel(controller.type!);
    final useTwoColumns = MediaQuery.sizeOf(context).width >= 360;
    return TrainingCollapsibleCard(
      boardTitle: 'CARDIO',
      cardKey: ValueKey('training-cardio-card-$index'),
      icon: Icons.directions_run,
      title: title,
      summary: _summary(),
      isExpanded: expanded,
      onToggle: onToggle,
      headerKey: ValueKey('v2-cardio-header-${identityHashCode(controller)}'),
      contentKey: ValueKey('v2-cardio-content-${identityHashCode(controller)}'),
      semanticsLabel: '$title, ${expanded ? 'expanded' : 'collapsed'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<CardioType?>(
                  key: Key('v2-cardio-$index-type'),
                  initialValue: controller.type,
                  isExpanded: true,
                  style: Theme.of(context).textTheme.bodyLarge,
                  decoration: const InputDecoration(),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('SELECT CARDIO'),
                    ),
                    for (final type in CardioType.values)
                      DropdownMenuItem(
                        value: type,
                        child: Text(_typeLabel(type)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == controller.type) return;
                    GlobalTouchRipple.previewFeedback(
                      TouchFeedbackSound.cursor,
                    );
                    controller.type = value;
                    onChanged();
                  },
                ).inputFeedback(),
              ),
              const SizedBox(width: AppSpacing.xs),
              IconButton(
                key: ValueKey('training-cardio-delete-$index'),
                icon: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                tooltip: 'Delete cardio',
                onPressed: onDelete,
              ).actionableFeedback(),
            ],
          ),
          AppSpacing.gapXS,
          Container(
            key: ValueKey(
              useTwoColumns
                  ? 'training-cardio-two-column'
                  : 'training-cardio-one-column',
            ),
            child: Column(
              children: [
                _pair(
                  useTwoColumns,
                  _purposeField(context),
                  _durationField(context),
                ),
                AppSpacing.gapXS,
                _pair(
                  useTwoColumns,
                  _numberField(
                    controller.distance,
                    '距離',
                    suffix: 'km',
                    decimal: true,
                  ),
                  _numberField(controller.mets, 'METs', decimal: true),
                ),
                AppSpacing.gapXS,
                _pair(
                  useTwoColumns,
                  _numberField(
                    controller.averageHeartRate,
                    '平均心拍',
                    suffix: 'bpm',
                  ),
                  _numberField(
                    controller.maximumHeartRate,
                    '最大心拍',
                    suffix: 'bpm',
                  ),
                ),
                AppSpacing.gapXS,
                _pair(
                  useTwoColumns,
                  TextField(
                    controller: controller.averageSpeed,
                    decoration: const InputDecoration(
                      labelText: '平均速度',
                      suffixText: 'km/h',
                    ),
                    keyboardType: TextInputType.text,
                    onChanged: (_) => onChanged(),
                  ).inputFeedback(),
                  InputDecorator(
                    key: ValueKey('v2-cardio-$index-estimated-calories'),
                    decoration: const InputDecoration(labelText: '推定消費カロリー'),
                    child: Text(
                      calorieResult.isComputed
                          ? '${calorieResult.estimatedCaloriesKcal!.round()} kcal'
                          : 'NOT CALCULATED',
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapXS,
          Text(
            calorieResult.isComputed
                ? 'Calculated from METs, duration, and STATUS weight'
                : _calculationHelp(calorieResult.failureReason),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          AppSpacing.gapXS,
          TextField(
            controller: controller.notes,
            decoration: const InputDecoration(labelText: 'メモ'),
            minLines: 1,
            maxLines: 2,
            onChanged: (_) => onChanged(),
          ).inputFeedback(),
        ],
      ),
    );
  }

  Widget _pair(bool useTwoColumns, Widget first, Widget second) {
    if (!useTwoColumns) {
      return Column(children: [first, AppSpacing.gapXS, second]);
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: second),
      ],
    );
  }

  Widget _purposeField(BuildContext context) =>
      DropdownButtonFormField<CardioPurpose?>(
        key: Key('v2-cardio-$index-purpose'),
        initialValue: controller.purpose,
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: const InputDecoration(),
        items: const [
          DropdownMenuItem(value: null, child: Text('SELECT PURPOSE')),
          DropdownMenuItem(value: CardioPurpose.warmUp, child: Text('WARM-UP')),
          DropdownMenuItem(value: CardioPurpose.main, child: Text('MAIN')),
          DropdownMenuItem(
            value: CardioPurpose.cooldown,
            child: Text('COOL-DOWN'),
          ),
        ],
        onChanged: (value) {
          if (value == controller.purpose) return;
          GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
          controller.purpose = value;
          onChanged();
        },
      ).inputFeedback();

  Widget _durationField(BuildContext context) => TextField(
    key: Key('v2-cardio-$index-duration'),
    controller: controller.duration,
    readOnly: true,
    canRequestFocus: !TrainingEntryBoardScope.active(context),
    decoration: const InputDecoration(
      labelText: '時間',
      hintText: 'mm:ss',
      suffixIcon: Icon(Icons.timer_outlined),
    ),
    onTap: () => _pickDuration(
      context,
      isBaseCamp: TrainingEntryBoardScope.active(context),
    ),
  ).inputFeedback();

  Future<void> _pickDuration(
    BuildContext context, {
    required bool isBaseCamp,
  }) async {
    final initialSeconds =
        TrainingV2FormMapper.tryParseDurationSeconds(
          controller.duration.text,
        ) ??
        0;
    final duration = await showDialog<Duration>(
      context: context,
      builder: (_) {
        final picker = _CardioDurationPicker(
          initialSeconds: initialSeconds,
          isBaseCamp: isBaseCamp,
        );
        return isBaseCamp
            ? RepaintBoundary(
                key: const ValueKey('cardio-duration-full-dialog-evidence'),
                child: picker,
              )
            : picker;
      },
    );
    if (duration == null) return;
    controller.duration.text = _formatDuration(duration);
    onChanged();
  }

  Widget _numberField(
    TextEditingController value,
    String label, {
    String? suffix,
    bool decimal = false,
  }) {
    return TextField(
      controller: value,
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      onChanged: (_) => onChanged(),
    ).inputFeedback();
  }

  String? _summary() {
    final duration = controller.duration.text.trim();
    if (duration.isEmpty) return 'NOT CONFIGURED';
    return '$duration'
        '${controller.distance.text.trim().isEmpty ? '' : '   ${controller.distance.text.trim()} km'}';
  }
}

class _CardioDurationPicker extends StatefulWidget {
  const _CardioDurationPicker({
    required this.initialSeconds,
    required this.isBaseCamp,
  });

  final int initialSeconds;
  final bool isBaseCamp;

  @override
  State<_CardioDurationPicker> createState() => _CardioDurationPickerState();
}

class _CardioDurationPickerState extends State<_CardioDurationPicker> {
  static const _maximumHours = 99;
  static const _wheelHeight = 210.0;
  static const _wheelItemExtent = 46.0;

  late var _hours = widget.initialSeconds ~/ 3600;
  late var _minutes = (widget.initialSeconds % 3600) ~/ 60;
  late var _seconds = widget.initialSeconds % 60;
  late final _hoursController = FixedExtentScrollController(
    initialItem: _hours,
  );
  late final _minutesController = FixedExtentScrollController(
    initialItem: _minutes,
  );
  late final _secondsController = FixedExtentScrollController(
    initialItem: _seconds,
  );

  Duration get _duration =>
      Duration(hours: _hours, minutes: _minutes, seconds: _seconds);

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: widget.isBaseCamp
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 24)
          : null,
      backgroundColor: widget.isBaseCamp ? const Color(0xff263128) : null,
      shape: widget.isBaseCamp
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xff828b7c)),
            )
          : null,
      title: const Text('CARDIO DURATION'),
      content: _selectorContent(context),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCEL'),
        ).actionableFeedback(),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_duration),
          child: const Text('APPLY'),
        ).actionableFeedback(),
      ],
    );
  }

  Widget _selectorContent(BuildContext context) => widget.isBaseCamp
      ? _wheelSelectorContent()
      : _dropdownSelectorContent(context);

  Widget _dropdownSelectorContent(BuildContext context) {
    const minimumSelectorWidth = 76.0;
    const selectorGap = AppSpacing.sm;
    final useTwoRows = MediaQuery.sizeOf(context).width < 360;
    final hours = _dropdownUnitPicker(
      label: 'HOURS',
      value: _hours,
      maximum: _hours > _maximumHours ? _hours : _maximumHours,
      onChanged: (value) => setState(() => _hours = value),
    );
    final minutes = _dropdownUnitPicker(
      label: 'MINUTES',
      value: _minutes,
      maximum: 59,
      onChanged: (value) => setState(() => _minutes = value),
    );
    final seconds = _dropdownUnitPicker(
      label: 'SECONDS',
      value: _seconds,
      maximum: 59,
      onChanged: (value) => setState(() => _seconds = value),
    );
    if (useTwoRows) {
      return SizedBox(
        width: (minimumSelectorWidth * 2) + selectorGap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                hours,
                const SizedBox(width: selectorGap),
                minutes,
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            seconds,
          ],
        ),
      );
    }
    return SizedBox(
      width: (minimumSelectorWidth * 3) + (selectorGap * 2),
      child: Row(
        children: [
          hours,
          const SizedBox(width: selectorGap),
          minutes,
          const SizedBox(width: selectorGap),
          seconds,
        ],
      ),
    );
  }

  Widget _dropdownUnitPicker({
    required String label,
    required int value,
    required int maximum,
    required ValueChanged<int> onChanged,
  }) {
    const minimumSelectorWidth = 76.0;
    final fieldKey = 'cardio-duration-${label.toLowerCase()}';
    return SizedBox(
      key: ValueKey(fieldKey),
      width: minimumSelectorWidth,
      child: DropdownButtonFormField<int>(
        key: ValueKey('$fieldKey-value-$value'),
        initialValue: value,
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 10),
          floatingLabelStyle: const TextStyle(fontSize: 10),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 10,
          ),
        ),
        items: [
          for (var unit = 0; unit <= maximum; unit++)
            DropdownMenuItem(
              value: unit,
              child: Text(unit.toString().padLeft(2, '0')),
            ),
        ],
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
      ).inputFeedback(),
    );
  }

  Widget _wheelSelectorContent() {
    final hours = _unitPicker(
      label: 'HOURS',
      value: _hours,
      maximum: _hours > _maximumHours ? _hours : _maximumHours,
      controller: _hoursController,
      onChanged: (value) => setState(() => _hours = value),
    );
    final minutes = _unitPicker(
      label: 'MINUTES',
      value: _minutes,
      maximum: 59,
      controller: _minutesController,
      onChanged: (value) => setState(() => _minutes = value),
    );
    final seconds = _unitPicker(
      label: 'SECONDS',
      value: _seconds,
      maximum: 59,
      controller: _secondsController,
      onChanged: (value) => setState(() => _seconds = value),
    );
    return SizedBox(
      height: _wheelHeight + 26,
      child: RepaintBoundary(
        key: const ValueKey('cardio-duration-dialog-evidence'),
        child: Row(
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: hours,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: minutes,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: seconds,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unitPicker({
    required String label,
    required int value,
    required int maximum,
    required FixedExtentScrollController controller,
    required ValueChanged<int> onChanged,
  }) {
    return Column(
      key: ValueKey('cardio-duration-${label.toLowerCase()}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 18,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'IBMPlexMono',
                fontFamilyFallback: ['MPlus1Code'],
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: Color(0xffc7d0b5),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: _wheelHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: const _CardioDialTrackPainter()),
              ),
              Positioned(
                left: 11,
                right: 11,
                top: 5,
                bottom: 5,
                child: ClipRect(
                  child: ListWheelScrollView.useDelegate(
                    key: ValueKey(
                      'cardio-duration-${label.toLowerCase()}-drum',
                    ),
                    controller: controller,
                    itemExtent: _wheelItemExtent,
                    diameterRatio: 1.16,
                    perspective: 0.0025,
                    physics: const FixedExtentScrollPhysics(),
                    onSelectedItemChanged: onChanged,
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: maximum + 1,
                      builder: (context, index) {
                        final distance = (index - value).abs();
                        final opacity = distance == 0
                            ? 1.0
                            : distance == 1
                            ? .5
                            : .20;
                        return Center(
                          child: Text(
                            index.toString().padLeft(2, '0'),
                            key: ValueKey(
                              'cardio-duration-${label.toLowerCase()}-value-${index.toString().padLeft(2, '0')}',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontSize: 30,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: const Color(
                                0xfff3edda,
                              ).withValues(alpha: opacity),
                              shadows: distance == 0
                                  ? const [
                                      Shadow(
                                        color: Color(0x80d8d7bf),
                                        blurRadius: 6,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: const _CardioDialGuidePainter(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CardioDialTrackPainter extends CustomPainter {
  const _CardioDialTrackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(8),
    );
    canvas.drawRRect(
      outer.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0x9c050705)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xff9ba28a),
            Color(0xff515a49),
            Color(0xff30382e),
            Color(0xff747d68),
          ],
          stops: [0, .16, .72, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.drawRRect(
      outer.deflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xffbbc0aa),
    );
    final groove = RRect.fromRectAndRadius(
      Rect.fromLTRB(9, 6, size.width - 9, size.height - 6),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      groove,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff060806), Color(0xff151a14), Color(0xff060806)],
        ).createShader(groove.outerRect),
    );
    canvas.drawRRect(
      groove,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xff161d15),
    );

    _drawGearRail(canvas, Rect.fromLTWH(1, 7, 10, size.height - 14));
    _drawGearRail(
      canvas,
      Rect.fromLTWH(size.width - 11, 7, 10, size.height - 14),
      reversed: true,
    );
    final screw = Paint()..style = PaintingStyle.fill;
    for (final point in [
      const Offset(5, 5),
      Offset(size.width - 5, 5),
      Offset(5, size.height - 5),
      Offset(size.width - 5, size.height - 5),
    ]) {
      screw.color = const Color(0xff22291f);
      canvas.drawCircle(point, 2.2, screw);
      screw
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65
        ..color = const Color(0xffb0b69e);
      canvas.drawCircle(point, 2.2, screw);
      canvas.drawLine(
        point + const Offset(-1.1, 0),
        point + const Offset(1.1, 0),
        screw..color = const Color(0xff121710),
      );
      screw.style = PaintingStyle.fill;
    }
  }

  void _drawGearRail(Canvas canvas, Rect bounds, {bool reversed = false}) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xff30382d), Color(0xff151a14), Color(0xff555e4c)],
        ).createShader(bounds),
    );
    for (var y = bounds.top; y < bounds.bottom; y += 10) {
      final h = math.min(7.0, bounds.bottom - y);
      final tooth = Path()
        ..moveTo(bounds.left, y + 1)
        ..lineTo(bounds.right, y + (reversed ? 0 : 1))
        ..lineTo(bounds.right, y + h - 1)
        ..lineTo(bounds.left + (reversed ? 0 : 2), y + h)
        ..close();
      canvas.drawPath(tooth, Paint()..color = const Color(0xff737d65));
      canvas.drawLine(
        Offset(bounds.left + 1, y + 1),
        Offset(bounds.right - 1, y + 1),
        Paint()
          ..color = const Color(0xffc0c49e).withValues(alpha: .72)
          ..strokeWidth = .65,
      );
      canvas.drawLine(
        Offset(bounds.left + 1, y + h - .5),
        Offset(bounds.right - 1, y + h - .5),
        Paint()
          ..color = const Color(0xff080b08)
          ..strokeWidth = 1,
      );
    }
    canvas.drawLine(
      Offset(bounds.left + 1, bounds.top),
      Offset(bounds.left + 1, bounds.bottom),
      Paint()
        ..color = const Color(0xffd2d0b2).withValues(alpha: .42)
        ..strokeWidth = .6,
    );
  }

  @override
  bool shouldRepaint(covariant _CardioDialTrackPainter oldDelegate) => false;
}

class _CardioDialGuidePainter extends CustomPainter {
  const _CardioDialGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final guide = Paint()
      ..color = const Color(0xffc5c6a8).withValues(alpha: .55)
      ..strokeWidth = .65;
    canvas.drawLine(
      Offset(10, centerY),
      Offset(size.width - 10, centerY),
      guide,
    );
    final indicator = Paint()..color = const Color(0xffd2d1b6);
    final left = Path()
      ..moveTo(10, centerY - 5)
      ..lineTo(15, centerY)
      ..lineTo(10, centerY + 5)
      ..close();
    final right = Path()
      ..moveTo(size.width - 10, centerY - 5)
      ..lineTo(size.width - 15, centerY)
      ..lineTo(size.width - 10, centerY + 5)
      ..close();
    canvas.drawPath(left, indicator);
    canvas.drawPath(right, indicator);
  }

  @override
  bool shouldRepaint(covariant _CardioDialGuidePainter oldDelegate) => false;
}

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return duration.inHours > 0
      ? '${duration.inHours}:$minutes:$seconds'
      : '${duration.inMinutes}:$seconds';
}

String _calculationHelp(TrainingCardioCalculationFailure? reason) {
  return switch (reason) {
    TrainingCardioCalculationFailure.missingMets ||
    TrainingCardioCalculationFailure.invalidMets => 'METs is required',
    TrainingCardioCalculationFailure.missingDuration ||
    TrainingCardioCalculationFailure.invalidDuration => 'Duration is required',
    TrainingCardioCalculationFailure.missingStatusWeight ||
    TrainingCardioCalculationFailure.invalidWeight =>
      'STATUS Weight is required',
    null => 'NOT CALCULATED',
  };
}

String _typeLabel(CardioType type) => switch (type) {
  CardioType.walking => 'ウォーキング',
  CardioType.running => 'ランニング',
  CardioType.exerciseBike => 'エアロバイク',
  CardioType.elliptical => 'エリプティカル／クロストレーナー',
  CardioType.treadmillWalking => 'トレッドミル・ウォーキング',
  CardioType.treadmillRunning => 'トレッドミル・ランニング',
};

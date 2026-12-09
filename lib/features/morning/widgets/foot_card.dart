import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/dashboard_glass_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../themes/base_camp/base_camp_presentation.dart';
import '../../themes/base_camp/base_camp_retro_terminal.dart';
import 'base_camp_status_style.dart';

class FootCard extends StatefulWidget {
  final TextEditingController controller;
  final bool initiallyExpanded;

  const FootCard({
    super.key,
    required this.controller,
    this.initiallyExpanded = false,
  });

  @override
  State<FootCard> createState() => _FootCardState();
}

class _FootCardState extends State<FootCard> {
  late bool _editing;

  int? get _selectedValue => int.tryParse(widget.controller.text);
  bool get _hasSelectedValue {
    final value = _selectedValue;
    return value != null && value >= 1 && value <= 10;
  }

  @override
  void initState() {
    super.initState();
    _editing = widget.initiallyExpanded || !_hasSelectedValue;
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(FootCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;

    oldWidget.controller.removeListener(_handleControllerChanged);
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  void _handleControllerChanged() {
    if (!mounted) return;

    setState(() {});
  }

  void _selectPainLevel(int value) {
    widget.controller.text = value.toString();
  }

  String _painExplanation(int value) => switch (value) {
    <= 2 => '軽度',
    <= 4 => '監視',
    <= 6 => '保護検討',
    _ => '強保護候補',
  };

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final baseCamp = BaseCampPresentation.isActive(context);
    if (isBaseCampStatus(context)) return _buildBaseCamp(context);
    return DashboardGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(icon: Symbols.barefoot, title: "FOOT HEALTH"),

          const SizedBox(height: 20),

          if (!_editing)
            Semantics(
              button: true,
              label:
                  'PAIN LEVEL ${_hasSelectedValue ? 'LV.$_selectedValue /10' : '未選択'} 再編集',
              child: InkWell(
                key: const Key('foot-pain-current-value-button'),
                onTap: () => setState(() => _editing = true),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(baseCamp ? 4 : 12),
                    border: Border.all(
                      color: baseCamp
                          ? Theme.of(context).colorScheme.outline
                          : color.withValues(alpha: .35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'PAIN LEVEL',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      _painReadout(
                        color,
                        baseCamp: baseCamp,
                        weight: FontWeight.w700,
                      ),
                      Icon(Icons.edit_outlined, size: 18, color: color),
                    ],
                  ),
                ),
              ).actionableFeedback(role: ActionableFeedbackRole.cursor),
            )
          else ...[
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'PAIN LEVEL',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  _painReadout(
                    color,
                    baseCamp: baseCamp,
                    weight: FontWeight.w600,
                  ),
                ],
              ),
            ),

            AppSpacing.gapMD,

            _FootPainScale(
              key: const Key('foot-pain-scale'),
              value: _hasSelectedValue ? _selectedValue : null,
              onChanged: _selectPainLevel,
              segmented: !baseCamp,
            ),

            AppSpacing.gapMD,

            Text(
              '0–2 軽度   3–4 監視   5–6 保護検討   7以上 強保護候補',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('foot-pain-done'),
                onPressed: () => setState(() => _editing = false),
                child: const Text('完了'),
              ).actionableFeedback(role: ActionableFeedbackRole.cursor),
            ),
          ],
        ],
      ),
    );
  }

  Widget _painReadout(
    Color color, {
    required bool baseCamp,
    required FontWeight weight,
  }) {
    final style = TextStyle(
      fontSize: 20,
      fontWeight: weight,
      color: color,
      fontFamily: 'ShareTechMono',
    );
    const key = Key('foot-pain-current-value');
    if (baseCamp || !_hasSelectedValue) {
      return Text(
        _hasSelectedValue ? 'LV.$_selectedValue /10' : '未選択',
        key: key,
        style: style,
      );
    }
    return Text.rich(
      key: key,
      TextSpan(
        text: 'LV.$_selectedValue',
        children: const [
          TextSpan(text: ' /10', style: TextStyle(fontSize: 12)),
        ],
      ),
      style: style.copyWith(
        fontSize: 36,
        height: 1,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildBaseCamp(BuildContext context) {
    final palette = BaseCampTerminalPaletteScope.of(context);
    final value = (_selectedValue ?? 0).clamp(0, 10);
    return DashboardGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(icon: Symbols.barefoot, title: 'FOOT HEALTH'),
          const SizedBox(height: 20),
          if (!_editing)
            Semantics(
              button: true,
              label: 'PAIN LEVEL LV.$value /10 再編集',
              child: InkWell(
                key: const Key('foot-pain-current-value-button'),
                onTap: () => setState(() => _editing = true),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: palette.field,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: palette.auxiliaryText),
                  ),
                  child: Row(
                    children: [
                      const Expanded(child: Text('PAIN LEVEL')),
                      BaseCampStatusLcdWindow(
                        key: const ValueKey('foot-pain-lcd-window-collapsed'),
                        finishedValue: true,
                        child: BaseCampStatusFittedReadout(
                          key: const Key('foot-pain-current-value'),
                          text: 'LV.$value /10',
                          style: baseCampStatusReadoutStyle(
                            context,
                            Theme.of(context).textTheme.titleLarge,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.edit_outlined,
                        size: 17,
                        color: palette.primaryText,
                      ),
                    ],
                  ),
                ),
              ).actionableFeedback(role: ActionableFeedbackRole.cursor),
            )
          else
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.field,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: palette.auxiliaryText),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                child: Column(
                  children: [
                    BaseCampStatusLcdWindow(
                      key: const ValueKey('foot-pain-lcd-window'),
                      height: 48,
                      child: BaseCampStatusFittedReadout(
                        key: const Key('foot-pain-current-value'),
                        text: 'LV.$value /10',
                        style: baseCampStatusReadoutStyle(
                          context,
                          Theme.of(context).textTheme.headlineMedium,
                          fontSize: 24,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    BaseCampInstrumentGauge(
                      key: const ValueKey('foot-pain-ten-segments'),
                      position: value / 10,
                      semanticLabel: 'Pain level $value',
                      divisions: 10,
                      selectionKeyPrefix: 'foot-pain-segment',
                      markerKey: const ValueKey('foot-pain-marker'),
                      onChanged: (normalized) =>
                          _selectPainLevel((normalized * 10).round()),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'LEVEL 0–10 / STEP 1',
                      style: baseCampStatusReadoutStyle(
                        context,
                        Theme.of(context).textTheme.labelSmall,
                        fontSize: 7,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _painExplanation(value),
                      key: const ValueKey('foot-pain-explanation'),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: baseCampStatusReadoutStyle(
                        context,
                        Theme.of(context).textTheme.bodySmall,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    BaseCampStatusInstrumentControlRow(
                      decreaseKey: const ValueKey('foot-pain-minus'),
                      increaseKey: const ValueKey('foot-pain-plus'),
                      completeKey: const Key('foot-pain-done'),
                      decreaseTooltip: 'Decrease pain level',
                      increaseTooltip: 'Increase pain level',
                      onDecrease: value <= 0
                          ? null
                          : () => _selectPainLevel(value - 1),
                      onIncrease: value >= 10
                          ? null
                          : () => _selectPainLevel(value + 1),
                      onComplete: () => setState(() => _editing = false),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A presentation-only 1..10 rail.  It deliberately leaves null unmeasured
/// rather than treating the left edge as a hidden zero value.
class _FootPainScale extends StatelessWidget {
  const _FootPainScale({
    super.key,
    required this.value,
    required this.onChanged,
    required this.segmented,
  });

  final int? value;
  final ValueChanged<int> onChanged;
  final bool segmented;

  int _valueFor(Offset position, double width) {
    const inset = 18.0;
    final fraction = ((position.dx - inset) / (width - inset * 2)).clamp(
      0.0,
      1.0,
    );
    return (1 + (fraction * 9).round()).clamp(1, 10).toInt();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      void select(Offset position) =>
          onChanged(_valueFor(position, constraints.maxWidth));
      return Semantics(
        slider: true,
        label: 'Pain level',
        value: value == null ? '未選択' : 'LV.$value /10',
        increasedValue: value == null || value! >= 10
            ? null
            : 'LV.${value! + 1} /10',
        decreasedValue: value == null || value! <= 1
            ? null
            : 'LV.${value! - 1} /10',
        onIncrease: value == null || value! >= 10
            ? null
            : () => onChanged(value! + 1),
        onDecrease: value == null || value! <= 1
            ? null
            : () => onChanged(value! - 1),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => select(details.localPosition),
          onHorizontalDragUpdate: (details) => select(details.localPosition),
          child: SizedBox(
            height: 58,
            width: double.infinity,
            child: CustomPaint(
              painter: _FootPainScalePainter(
                value: value,
                colors: Theme.of(context).colorScheme,
                segmented: segmented,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _FootPainScalePainter extends CustomPainter {
  const _FootPainScalePainter({
    required this.value,
    required this.colors,
    required this.segmented,
  });

  final int? value;
  final ColorScheme colors;
  final bool segmented;

  @override
  void paint(Canvas canvas, Size size) {
    if (segmented) {
      _paintSegments(canvas, size);
      return;
    }
    const inset = 18.0;
    final y = 22.0;
    final start = Offset(inset, y);
    final end = Offset(size.width - inset, y);
    final track = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7
      ..color = colors.outlineVariant.withValues(alpha: .28);
    canvas.drawLine(start, end, track);
    final selectedFraction = value == null ? 0.0 : (value! - 1) / 9;
    final selected = Offset.lerp(start, end, selectedFraction)!;
    if (value != null) {
      track.color = colors.primary.withValues(alpha: .78);
      canvas.drawLine(start, selected, track);
    }
    final tick = Paint()
      ..strokeWidth = 1
      ..color = colors.onSurfaceVariant.withValues(alpha: .58);
    final textStyle = TextStyle(
      color: colors.onSurfaceVariant.withValues(alpha: .76),
      fontSize: 11,
      fontFamily: 'ShareTechMono',
    );
    for (var index = 0; index < 10; index++) {
      final position = Offset.lerp(start, end, index / 9)!;
      final selectedTick = value == index + 1;
      tick
        ..strokeWidth = selectedTick ? 2 : 1
        ..color = (selectedTick ? colors.primary : colors.onSurfaceVariant)
            .withValues(alpha: selectedTick ? 1 : .58);
      canvas.drawLine(
        Offset(position.dx, y - (selectedTick ? 10 : 7)),
        Offset(position.dx, y + (selectedTick ? 10 : 7)),
        tick,
      );
      if (selectedTick) {
        canvas.drawCircle(position, 5, Paint()..color = colors.primary);
      }
      final label = TextPainter(
        text: TextSpan(text: '${index + 1}', style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(position.dx - label.width / 2, 40));
    }
  }

  void _paintSegments(Canvas canvas, Size size) {
    const inset = 18.0;
    final step = (size.width - 2 * inset) / 9;
    final height = (size.width * 30 / 320).clamp(0.0, 30.0);
    final paint = Paint();
    for (var index = 0; index < 10; index++) {
      final x = inset + index * step;
      final active = index < (value ?? 0);
      paint.color = active ? const Color(0xff91bcdf) : const Color(0xff29323c);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, 8 + height / 2),
            width: step * .74,
            height: height,
          ),
          const Radius.circular(1),
        ),
        paint,
      );
      final label = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: const TextStyle(
            color: Color(0xffa4c9e6),
            fontSize: 11,
            fontFamily: 'ShareTechMono',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(x - label.width / 2, 40));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _FootPainScalePainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.colors != colors ||
      oldDelegate.segmented != segmented;
}

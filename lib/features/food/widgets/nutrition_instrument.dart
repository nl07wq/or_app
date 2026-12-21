import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../food_nutrition_formatter.dart';
import '../models/food_nutrition_aggregate.dart';

abstract final class NutritionInstrumentColors {
  static const background = Color(0xffb7ab8d),
      card = Color(0xffe4dcc1),
      ink = Color(0xff3e4834),
      muted = Color(0xff746b53),
      border = Color(0xff94876c),
      protein = Color(0xffc27d99),
      fat = Color(0xffd5a065),
      carbs = Color(0xff70a9bd);
  static const macros = [protein, fat, carbs];
  static ThemeData theme(ThemeData base) => base.copyWith(
    scaffoldBackgroundColor: background,
    cardColor: card,
    colorScheme: base.colorScheme.copyWith(
      surface: card,
      onSurface: ink,
      primary: ink,
      secondary: muted,
      outline: border,
      onSurfaceVariant: muted,
      onPrimary: card,
      surfaceContainer: const Color(0xffcec5a8),
      surfaceContainerHighest: const Color(0xffded3b7),
    ),
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
  );
}

class NutritionInstrumentCard extends StatelessWidget {
  const NutritionInstrumentCard({
    super.key,
    required this.title,
    required this.child,
  });
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: NutritionInstrumentColors.card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: NutritionInstrumentColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: NutritionInstrumentColors.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: .8,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class NutritionGauge extends StatelessWidget {
  const NutritionGauge({
    super.key,
    required this.label,
    required this.actual,
    required this.target,
    required this.unit,
    required this.color,
    this.semicircle = false,
  });
  final String label, unit;
  final double? actual, target;
  final Color color;
  final bool semicircle;
  @override
  Widget build(BuildContext context) {
    final ratio = actual != null && target != null && target! > 0
        ? actual! / target!
        : null;
    String format(double? n) =>
        FoodNutritionFormatter.nutrient(n, energy: unit == 'kcal');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        SizedBox(
          height: semicircle ? 100 : 70,
          width: double.infinity,
          child: CustomPaint(painter: _GaugePainter(ratio, color, semicircle)),
        ),
        Text(
          '${format(actual)} $unit',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(
          target == null ? '目標なし' : '/ ${format(target)} $unit',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            color: NutritionInstrumentColors.muted,
          ),
        ),
        Text(
          ratio == null
              ? '—'
              : '${(ratio * 100).round()}%${ratio > 1 ? ' · OVER' : ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

double nutritionGaugeProgress(double ratio) => ratio.clamp(0.0, 1.0);

class _GaugePainter extends CustomPainter {
  const _GaugePainter(this.ratio, this.color, this.semicircle);
  final double? ratio;
  final Color color;
  final bool semicircle;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = semicircle
        ? math.min(size.width / 2 - 8, size.height - 8)
        : math.min(size.width, size.height) / 2 - 5;
    if (radius <= 0) return;
    final center = Offset(
      size.width / 2,
      semicircle ? size.height - 4 : size.height / 2,
    );
    final rect = Rect.fromCircle(center: center, radius: radius);
    final start = semicircle ? math.pi : -math.pi / 2;
    final sweep = semicircle ? math.pi : math.pi * 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = NutritionInstrumentColors.background;
    canvas.drawArc(rect, start, sweep, false, paint);
    if (ratio != null && ratio! >= 0) {
      paint.color = color;
      final progress = nutritionGaugeProgress(ratio!);
      canvas.drawArc(rect, start, sweep * progress, false, paint);
      if (semicircle) {
        final angle = start + sweep * progress;
        final direction = Offset(math.cos(angle), math.sin(angle));
        final pointer = Paint()
          ..color = color
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          center + direction * (radius - 12),
          center + direction * (radius + 4),
          pointer,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GaugePainter oldDelegate) =>
      ratio != oldDelegate.ratio ||
      color != oldDelegate.color ||
      semicircle != oldDelegate.semicircle;
}

class NutritionComposition extends StatelessWidget {
  const NutritionComposition({super.key, required this.nutrition});
  final FoodNutritionAggregate nutrition;
  @override
  Widget build(BuildContext context) {
    final values = [nutrition.protein, nutrition.fat, nutrition.carbohydrate];
    final complete = values.every(
      (v) => v.completeness == FoodNutritionCompleteness.complete,
    );
    final energy = [
      values[0].knownTotal * 4,
      values[1].knownTotal * 9,
      values[2].knownTotal * 4,
    ];
    final total = energy.fold(0.0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 12,
          child: complete && total > 0
              ? Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      if (energy[i] > 0)
                        Expanded(
                          flex: (energy[i] / total * 10000).round().clamp(
                            1,
                            10000,
                          ),
                          child: ColoredBox(
                            color: NutritionInstrumentColors.macros[i],
                          ),
                        ),
                  ],
                )
              : const ColoredBox(color: NutritionInstrumentColors.background),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            for (var i = 0; i < 3; i++)
              Text(
                '${['P', 'F', 'C'][i]} ${FoodNutritionFormatter.nutrient(values[i].completeness == FoodNutritionCompleteness.unknown ? null : values[i].knownTotal, energy: false)} g${values[i].completeness == FoodNutritionCompleteness.partial ? ' +' : ''}',
                style: TextStyle(
                  color: NutritionInstrumentColors.ink,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                  backgroundColor: NutritionInstrumentColors.macros[i]
                      .withValues(alpha: .22),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class NutritionAnalysisSurface extends StatelessWidget {
  const NutritionAnalysisSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(
    data: NutritionInstrumentColors.theme(Theme.of(context)),
    child: ColoredBox(
      color: NutritionInstrumentColors.background,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: NutritionInstrumentColors.ink),
        child: child,
      ),
    ),
  );
}

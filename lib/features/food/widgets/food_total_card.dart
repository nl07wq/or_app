import 'package:flutter/material.dart';

import '../food_nutrition_formatter.dart';
import '../../../core/models/food_item.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/section_header.dart';
import 'food_supply_v13.dart';

class FoodTotalCard extends StatelessWidget {
  final List<FoodItem> items;

  const FoodTotalCard({super.key, required this.items, this.supply = false});
  final bool supply;

  double get totalCalories =>
      items.fold(0.0, (sum, item) => sum + item.totalCalories);

  double get totalProtein =>
      items.fold(0.0, (sum, item) => sum + item.totalProtein);

  double get totalFat => items.fold(0.0, (sum, item) => sum + item.totalFat);

  double get totalCarbohydrate =>
      items.fold(0.0, (sum, item) => sum + item.totalCarbohydrate);

  @override
  Widget build(BuildContext context) {
    if (supply) return _supplyPanel(context);
    return OperationCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            icon: Icons.calculate_outlined,
            title: "Meal Total",
          ),

          AppSpacing.gapMD,

          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.local_fire_department_outlined),
            title: const Text("Calories"),
            trailing: Text(
              "${FoodNutritionFormatter.calories(totalCalories)} kcal",
            ),
          ),

          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.fitness_center),
            title: const Text("Protein"),
            trailing: Text("${FoodNutritionFormatter.macro(totalProtein)} g"),
          ),

          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.opacity),
            title: const Text("Fat"),
            trailing: Text("${FoodNutritionFormatter.macro(totalFat)} g"),
          ),

          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.rice_bowl_outlined),
            title: const Text("Carbohydrate"),
            trailing: Text(
              "${FoodNutritionFormatter.macro(totalCarbohydrate)} g",
            ),
          ),
        ],
      ),
    );
  }

  Widget _supplyPanel(BuildContext context) {
    final macros = [totalProtein, totalFat, totalCarbohydrate];
    final energy = [totalProtein * 4, totalFat * 9, totalCarbohydrate * 4];
    final sum = energy.reduce((a, b) => a + b);
    final hasRatio =
        sum.isFinite && sum > 0 && energy.every((value) => value >= 0);
    const names = ['PROTEIN', 'FAT', 'CARBS'];
    const caption = TextStyle(fontSize: 10, color: supplyMuted);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: supplyPanel,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: supplyBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: CustomPaint(
          painter: const _NutritionDashBorder(),
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'MEAL NUTRITION REPORT',
                        style: TextStyle(
                          fontSize: 11,
                          color: supplyMuted,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    Text(
                      '${items.length.toString().padLeft(2, '0')} ITEMS',
                      style: caption,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: FoodNutritionFormatter.calories(
                                    totalCalories,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 40,
                                    height: 1,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const TextSpan(
                                  text: ' kcal',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: supplyMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text('TOTAL ENERGY', style: caption),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: Column(
                        children: [
                          for (var i = 0; i < macros.length; i++) ...[
                            if (i > 0) const SizedBox(height: 4),
                            Container(
                              constraints: const BoxConstraints(minHeight: 21),
                              decoration: BoxDecoration(
                                color: const Color(0xffcec5a8),
                                border: Border(
                                  left: BorderSide(
                                    width: 5,
                                    color: supplyPfc[i],
                                  ),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(names[i], style: caption),
                                  ),
                                  Expanded(
                                    child: Text(
                                      '${FoodNutritionFormatter.macro(macros[i])} g',
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: ColoredBox(
                    color: const Color(0xffcec5a8),
                    child: SizedBox(
                      height: 8,
                      child: Row(
                        children: [
                          if (hasRatio)
                            for (var i = 0; i < energy.length; i++)
                              if (energy[i] > 0)
                                Expanded(
                                  flex: (10000 * energy[i] / sum).round().clamp(
                                    1,
                                    10000,
                                  ),
                                  child: ColoredBox(color: supplyPfc[i]),
                                ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    const Text('PFC ENERGY RATIO', style: caption),
                    Text(
                      hasRatio
                          ? List.generate(
                              3,
                              (i) =>
                                  '${'PFC'[i]} ${(100 * energy[i] / sum).round()}%',
                            ).join(' / ')
                          : '—',
                      style: caption,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NutritionDashBorder extends CustomPainter {
  const _NutritionDashBorder();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xffa89d80)
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(2),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 6) {
        canvas.drawPath(
          metric.extractPath(at, (at + 3).clamp(0, metric.length).toDouble()),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_NutritionDashBorder oldDelegate) => false;
}

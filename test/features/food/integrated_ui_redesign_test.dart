import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/food_nutrition_formatter.dart';
import 'package:or_app/features/food/widgets/nutrition_instrument.dart';
import 'package:or_app/features/schedule/widgets/monthly_command_day.dart';
import 'package:or_app/features/schedule/widgets/weather_condition_glyph.dart';

void main() {
  test('nutrient formatting is display-only and handles boundary values', () {
    expect(FoodNutritionFormatter.nutrient(null, energy: true), '—');
    expect(FoodNutritionFormatter.nutrient(1234.5, energy: true), '1,235');
    expect(FoodNutritionFormatter.nutrient(-1.5, energy: true), '-2');
    expect(FoodNutritionFormatter.nutrient(0, energy: false), '0.0');
    expect(FoodNutritionFormatter.nutrient(-0.01, energy: false), '0.0');
    expect(FoodNutritionFormatter.nutrient(1234.56, energy: false), '1,234.6');
    expect(FoodNutritionFormatter.amount(1.234), '1.234');
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('selected today reserves space below its date at $width', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width / 7,
                height: 58,
                child: MonthlyCommandDay(
                  date: DateTime(2026, 12, 21),
                  selected: true,
                  today: true,
                  holiday: false,
                  scheduleCount: 2,
                  onTap: () => tapped = true,
                ),
              ),
            ),
          ),
        ),
      );
      final date = tester.getRect(find.text('21'));
      final dot = tester.getRect(
        find.byKey(const ValueKey('monthly-today-2026-12-21')),
      );
      expect(date.bottom, lessThanOrEqualTo(dot.top));
      await tester.tap(find.text('21'));
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('weather conditions share a bounded vector slot', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final code in [0, 2, 3, 45, 61, 71, 95, -1])
                WeatherConditionGlyph(code: code, size: 36),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.byType(WeatherConditionGlyph), findsNWidgets(8));
    expect(tester.takeException(), isNull);
  });

  test('energy pointer clamps its position without changing the ratio', () {
    expect(nutritionGaugeProgress(.5), .5);
    expect(nutritionGaugeProgress(1), 1);
    expect(nutritionGaugeProgress(1.62), 1);
    expect(nutritionGaugeProgress(0), 0);
  });

  testWidgets('gauge shows true over-target percentage and unknown target', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NutritionGauge(
                label: 'ENERGY',
                actual: 150,
                target: 100,
                unit: 'kcal',
                color: NutritionInstrumentColors.ink,
                semicircle: true,
              ),
              NutritionGauge(
                label: 'P',
                actual: 10,
                target: 0,
                unit: 'g',
                color: NutritionInstrumentColors.protein,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('150% · OVER'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

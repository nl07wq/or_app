import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/meal_type.dart';
import 'package:or_app/features/food/widgets/food_meal_type_icon.dart';

void main() {
  testWidgets('all approved meal illustrations load at compact size', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              for (final type in MealType.values) FoodMealTypeIcon(type: type),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsNWidgets(5));
    expect(tester.takeException(), isNull);
    for (final icon in tester.widgetList<FoodMealTypeIcon>(
      find.byType(FoodMealTypeIcon),
    )) {
      expect(icon.size, 32);
    }
  });
}

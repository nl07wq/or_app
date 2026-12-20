import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/models/meal_type.dart';

/// The five illustrations are extracted from the approved SVG master.
class FoodMealTypeIcon extends StatelessWidget {
  const FoodMealTypeIcon({super.key, required this.type, this.size = 32});

  final MealType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = switch (type) {
      MealType.breakfast => 'breakfast',
      MealType.lunch => 'lunch',
      MealType.dinner => 'dinner',
      MealType.training => 'extra',
      MealType.snack => 'snack',
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: SvgPicture.asset(
          'assets/images/food_meal_icons/$asset.svg',
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/food_item.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/features/food/models/daily_meal_v2_models.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/services/food_history_catalog_reflection.dart';

void main() {
  test(
    'V2 review aligns nutrition basis and ignores display-only rounding',
    () {
      final meal = _v2Meal(
        _v2Item(
          id: '11111111-1111-4111-8111-111111111111',
          name: 'Rice',
          amount: 100,
          basis: 100,
          calories: 200,
          protein: 10,
          fat: 2,
          carbs: 40,
        ),
      );
      final saved = _catalog(
        baseAmount: 200,
        calories: 400,
        protein: 20,
        fat: 4,
        carbs: 80,
        visualKey: FoodVisualKey.grain,
      );

      final review = FoodHistoryCatalogReflection.reviewV2(
        meal: meal,
        item: meal.items.single,
        saved: saved,
        originalVisualKey: null,
        timestamp: DateTime.utc(2026, 12, 26),
      );

      expect(review.changedFields, contains('基準量／単位'));
      expect(review.changedFields, contains('サムネイル'));
      expect(review.changedFields, isNot(contains('栄養／共通基準')));
      expect(review.beforeValues['栄養／共通基準'], review.afterValues['栄養／共通基準']);
      expect(
        review.updatedV2Meal!.items.single.nutritionConsumed.calories,
        200,
      );
    },
  );

  test(
    'V2 update changes only selected item and recomputes meal nutrition',
    () {
      final first = _v2Item(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Old Food',
        amount: 50,
        basis: 100,
        calories: 100,
        protein: 10,
        fat: 5,
        carbs: 20,
      );
      final second = _v2Item(
        id: '22222222-2222-4222-8222-222222222222',
        name: 'Keep Food',
        amount: 25,
        basis: 100,
        calories: 80,
        protein: 4,
        fat: 2,
        carbs: 12,
        order: 1,
      );
      final meal = _v2Meal(first, extra: second);
      final saved = _catalog(
        name: 'New Food',
        baseAmount: 100,
        calories: 300,
        protein: 20,
        fat: 10,
        carbs: 30,
        visualKey: FoodVisualKey.vegetable,
      );

      final review = FoodHistoryCatalogReflection.reviewV2(
        meal: meal,
        item: first,
        saved: saved,
        originalVisualKey: null,
        timestamp: DateTime.utc(2026, 12, 26),
      );

      final updated = review.updatedV2Meal!;
      expect(updated.mealId, meal.mealId);
      expect(updated.items[0].mealItemId, first.mealItemId);
      expect(updated.items[0].foodReferenceId, saved.foodId);
      expect(updated.items[0].nameSnapshot, 'New Food');
      expect(updated.items[0].nutritionConsumed.calories, 150);
      expect(updated.items[0].nutritionConsumed.protein, 10);
      expect(updated.items[1].toJson(), second.toJson());
      expect(review.mealImpact, contains('170 kcal'));
    },
  );

  test(
    'V2 incompatible unit and recipe snapshots block record replacement',
    () {
      final base = _v2Item(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Rice',
        amount: 100,
        basis: 100,
        calories: 200,
        protein: 10,
        fat: 2,
        carbs: 40,
      );
      final saved = _catalog(
        baseUnit: FoodQuantityUnit.milliliter,
        visualKey: FoodVisualKey.grain,
      );
      final review = FoodHistoryCatalogReflection.reviewV2(
        meal: _v2Meal(base),
        item: base,
        saved: saved,
        originalVisualKey: null,
        timestamp: DateTime.utc(2026, 12, 26),
      );
      expect(review.canUpdateRecord, isFalse);
      expect(review.recordUpdateDisabledReason, contains('基準単位'));
      expect(review.updatedV2Meal, isNull);
    },
  );

  test('legacy update preserves measured amount and other food items', () {
    final meal = MealData(
      id: 'legacy-meal',
      date: '2026-12-25',
      mealType: 'Dinner',
      memo: 'keep',
      items: const [
        FoodItem(
          name: 'Old Food',
          calories: 100,
          protein: 10,
          fat: 5,
          carbohydrate: 20,
          amount: 150,
          baseAmount: 100,
          baseUnit: FoodBaseUnit.g,
        ),
        FoodItem(
          name: 'Other Food',
          calories: 40,
          protein: 2,
          fat: 1,
          carbohydrate: 7,
        ),
      ],
    );
    final saved = _catalog(
      name: 'New Food',
      baseAmount: 50,
      calories: 50,
      protein: 5,
      fat: 2.5,
      carbs: 10,
      visualKey: FoodVisualKey.vegetable,
    );

    final review = FoodHistoryCatalogReflection.reviewLegacy(
      meal: meal,
      itemIndex: 0,
      saved: saved,
      originalVisualKey: null,
    );

    final updated = review.updatedLegacyMeal!;
    expect(updated.id, meal.id);
    expect(updated.items[0].name, 'New Food');
    expect(updated.items[0].amount, 150);
    expect(updated.items[0].baseAmount, 50);
    expect(updated.items[0].totalCalories, 150);
    expect(updated.items[1], meal.items[1]);
    expect(updated.memo, meal.memo);
  });

  test('legacy record update blocks metadata absent from its formal model', () {
    final meal = MealData(
      id: 'legacy-meal',
      date: '2026-12-25',
      mealType: 'Dinner',
      memo: '',
      items: const [
        FoodItem(
          name: 'Old Food',
          calories: 100,
          protein: 10,
          fat: 5,
          carbohydrate: 20,
        ),
      ],
    );
    final review = FoodHistoryCatalogReflection.reviewLegacy(
      meal: meal,
      itemIndex: 0,
      saved: _catalog(brand: 'Brand', baseUnit: FoodQuantityUnit.serving),
      originalVisualKey: null,
    );
    expect(review.canUpdateRecord, isFalse);
    expect(review.recordUpdateDisabledReason, contains('ブランド／カテゴリ'));
  });
}

DailyMealV2 _v2Meal(
  DailyMealItemSnapshot first, {
  DailyMealItemSnapshot? extra,
}) {
  final stamp = DateTime.utc(2026, 12, 25);
  return DailyMealV2(
    mealId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    localDate: '2026-12-25',
    mealType: DailyMealTypeV2.dinner,
    items: [first, ?extra],
    createdAt: stamp,
    updatedAt: stamp,
  );
}

DailyMealItemSnapshot _v2Item({
  required String id,
  required String name,
  required double amount,
  required double basis,
  required double calories,
  required double protein,
  required double fat,
  required double carbs,
  int order = 0,
}) {
  final stamp = DateTime.utc(2026, 12, 25);
  return DailyMealItemSnapshot(
    mealItemId: id,
    nameSnapshot: name,
    quantity: FoodQuantityDefinition(
      value: amount,
      unit: FoodQuantityUnit.gram,
    ),
    nutritionBasisQuantity: FoodQuantityDefinition(
      value: basis,
      unit: FoodQuantityUnit.gram,
    ),
    nutritionPerBase: NutritionSnapshot(
      calories: calories,
      protein: protein,
      fat: fat,
      carbohydrate: carbs,
    ),
    nutritionConsumed: NutritionSnapshot(
      calories: calories * amount / basis,
      protein: protein * amount / basis,
      fat: fat * amount / basis,
      carbohydrate: carbs * amount / basis,
    ),
    provenanceSnapshot: FoodDataProvenance(
      sourceType: FoodProvenanceSourceType.userInput,
      capturedAt: stamp,
    ),
    nutritionStatusSnapshot: NutritionStatus.declared,
    sortOrder: order,
  );
}

FoodCatalogEntry _catalog({
  String name = 'Registered Food',
  String? brand,
  FoodCatalogCategory category = FoodCatalogCategory.preparedFood,
  FoodQuantityUnit baseUnit = FoodQuantityUnit.gram,
  double baseAmount = 100,
  double calories = 200,
  double protein = 10,
  double fat = 5,
  double carbs = 20,
  FoodVisualKey? visualKey,
}) {
  final stamp = DateTime.utc(2026, 12, 26);
  return FoodCatalogEntry(
    foodId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    name: name,
    brand: brand,
    category: category,
    baseQuantity: FoodQuantityDefinition(value: baseAmount, unit: baseUnit),
    nutrition: NutritionSnapshot(
      calories: calories,
      protein: protein,
      fat: fat,
      carbohydrate: carbs,
    ),
    nutritionStatus: NutritionStatus.declared,
    provenance: FoodDataProvenance(
      sourceType: FoodProvenanceSourceType.userInput,
      capturedAt: stamp,
    ),
    isArchived: false,
    visualKey: visualKey,
    createdAt: stamp,
    updatedAt: stamp,
  );
}

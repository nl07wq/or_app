import '../../../core/models/food_item.dart';
import '../../../core/models/meal_data.dart';
import '../../../core/models/meal_type.dart';
import '../models/daily_meal_v2_models.dart';
import '../models/food_entry_sources.dart';
import '../models/food_provenance_models.dart';
import '../models/food_quantity_models.dart';
import '../models/nutrition_models.dart';
import '../repository/food_meal_id_generator.dart';

/// Projects a formal v2 Meal into the existing Food Entry editor and rebuilds
/// the same Meal identity from that editor's snapshot. Catalog masters are
/// deliberately only referenced, never updated here.
class DailyMealV2Editor {
  const DailyMealV2Editor._();

  /// The existing Food Entry form requires an explicit value for each P/F/C
  /// field. Never turn a formally unavailable snapshot into a numeric zero.
  static bool canEdit(DailyMealV2 meal) => meal.items.every(
    (item) =>
        item.nutritionPerBase.calories != null &&
        item.nutritionPerBase.protein != null &&
        item.nutritionPerBase.fat != null &&
        item.nutritionPerBase.carbohydrate != null,
  );

  static MealData mealData(DailyMealV2 meal) => MealData(
    id: meal.mealId,
    date: meal.localDate,
    mealType: _mealTypeLabel(meal.mealType),
    memo: meal.memo ?? '',
    waterMl: meal.waterMl,
    items: [for (final item in meal.items) _foodItem(item)],
  );

  static FoodEntrySources sources(DailyMealV2 meal) => FoodEntrySources(
    catalogSources: List.filled(meal.items.length, null),
    recipeSources: List.filled(meal.items.length, null),
    recipeInstanceSnapshots: meal.items
        .map((item) => item.recipeInstanceSnapshot)
        .toList(),
    quantityUnits: meal.items.map((item) => item.quantity.unit).toList(),
    foodReferenceIds: meal.items.map((item) => item.foodReferenceId).toList(),
    recipeReferenceIds: meal.items
        .map((item) => item.recipeReferenceId)
        .toList(),
    mealItemIds: meal.items.map((item) => item.mealItemId).toList(),
    provenanceSnapshots: meal.items
        .map((item) => item.provenanceSnapshot)
        .toList(),
    nutritionStatuses: meal.items
        .map((item) => item.nutritionStatusSnapshot)
        .toList(),
    brandSnapshots: meal.items.map((item) => item.brandSnapshot).toList(),
    categories: meal.items.map((item) => item.category).toList(),
    memos: meal.items.map((item) => item.memo).toList(),
    usageSetAmounts: meal.items.map((item) => item.usageSetAmount).toList(),
    usageSetQuantities: meal.items
        .map((item) => item.usageSetQuantity)
        .toList(),
    usageSetUnits: meal.items.map((item) => item.usageSetUnit).toList(),
    usageSetUsesPackage: meal.items
        .map((item) => item.usageSetUsesPackage)
        .toList(),
    packageBaseQuantities: meal.items
        .map((item) => item.packageBaseQuantitySnapshot)
        .toList(),
    quantitySemantics: meal.items
        .map((item) => item.quantitySemantics)
        .toList(),
  );

  static DailyMealV2 update({
    required DailyMealV2 original,
    required MealData data,
    required FoodEntrySources sources,
    required DateTime timestamp,
    FoodMealIdGenerator? idGenerator,
  }) {
    if (data.isWaterEntry) {
      return DailyMealV2(
        mealId: original.mealId,
        recordVersion: original.recordVersion,
        localDate: data.date,
        mealType: DailyMealTypeV2.water,
        items: const [],
        waterMl: data.waterMl,
        memo: data.memo.trim().isEmpty ? null : data.memo.trim(),
        createdAt: original.createdAt,
        updatedAt: timestamp.toUtc(),
      );
    }
    if (data.items.length != sources.quantityUnits.length) {
      throw ArgumentError('FOOD editor sources must match Meal items.');
    }
    final generator = idGenerator ?? FoodMealIdGenerator();
    final items = <DailyMealItemSnapshot>[];
    for (var index = 0; index < data.items.length; index++) {
      final entry = data.items[index];
      final foodId = sources.foodReferenceIds[index];
      final recipeId = sources.recipeReferenceIds[index];
      if (foodId != null && recipeId != null) {
        throw ArgumentError('FOOD item references are mutually exclusive.');
      }
      final existingId = sources.mealItemIds[index];
      final previous = original.items
          .where((item) => item.mealItemId == existingId)
          .firstOrNull;
      if (previous != null &&
          previous.nutritionPerBase.calories != null &&
          previous.nutritionPerBase.protein != null &&
          previous.nutritionPerBase.fat != null &&
          previous.nutritionPerBase.carbohydrate != null &&
          _foodItem(previous).toJson().toString() ==
              entry.toJson().toString() &&
          previous.quantity.unit == sources.quantityUnits[index] &&
          previous.usageSetAmount == sources.usageSetAmounts[index] &&
          previous.usageSetQuantity == sources.usageSetQuantities[index] &&
          previous.usageSetUnit == sources.usageSetUnits[index] &&
          previous.usageSetUsesPackage == sources.usageSetUsesPackage[index] &&
          previous.packageBaseQuantitySnapshot ==
              sources.packageBaseQuantities[index] &&
          previous.quantitySemantics == sources.quantitySemantics[index]) {
        items.add(
          DailyMealItemSnapshot.fromJson({
            ...previous.toJson(),
            'sortOrder': index,
          }),
        );
        continue;
      }
      final consumed = NutritionSnapshot(
        calories: entry.totalCalories,
        protein: entry.totalProtein,
        fat: entry.totalFat,
        carbohydrate: entry.totalCarbohydrate,
      );
      items.add(
        DailyMealItemSnapshot(
          mealItemId: existingId ?? _id(generator),
          foodReferenceId: foodId,
          recipeReferenceId: recipeId,
          recipeInstanceSnapshot: sources.recipeInstanceSnapshots[index],
          nameSnapshot: entry.name,
          brandSnapshot: sources.brandSnapshots[index],
          category: sources.categories[index],
          quantity: FoodQuantityDefinition(
            value: entry.physicalAmount ?? entry.quantity.toDouble(),
            unit: sources.quantityUnits[index],
          ),
          nutritionBasisQuantity: FoodQuantityDefinition(
            value: entry.baseAmount ?? entry.physicalAmount ?? 1,
            unit: sources.quantityUnits[index],
          ),
          usageSetAmount: sources.usageSetAmounts[index],
          usageSetQuantity: sources.usageSetQuantities[index],
          usageSetUnit: sources.usageSetUnits[index],
          usageSetUsesPackage: sources.usageSetUsesPackage[index],
          packageBaseQuantitySnapshot: sources.packageBaseQuantities[index],
          quantitySemantics: sources.quantitySemantics[index],
          nutritionPerBase: NutritionSnapshot(
            calories: entry.calories.toDouble(),
            protein: entry.protein,
            fat: entry.fat,
            carbohydrate: entry.carbohydrate,
          ),
          nutritionConsumed: consumed,
          provenanceSnapshot:
              sources.provenanceSnapshots[index] ??
              FoodDataProvenance(
                sourceType: FoodProvenanceSourceType.userInput,
                capturedAt: timestamp.toUtc(),
              ),
          nutritionStatusSnapshot:
              sources.nutritionStatuses[index] ?? NutritionStatus.declared,
          memo: sources.memos[index],
          sortOrder: index,
        ),
      );
    }
    return DailyMealV2(
      mealId: original.mealId,
      localDate: data.date,
      mealType: DailyMealTypeV2.values.byName(
        MealType.fromLabel(data.mealType).name,
      ),
      items: items,
      memo: data.memo.trim().isEmpty ? null : data.memo.trim(),
      createdAt: original.createdAt,
      updatedAt: timestamp.toUtc(),
    );
  }

  static FoodItem _foodItem(DailyMealItemSnapshot item) {
    if (item.nutritionPerBase.calories == null ||
        item.nutritionPerBase.protein == null ||
        item.nutritionPerBase.fat == null ||
        item.nutritionPerBase.carbohydrate == null) {
      throw StateError('Incomplete FOOD nutrition snapshot is not editable.');
    }
    final quantity = item.quantity;
    final basis = item.nutritionBasisQuantity ?? quantity;
    final baseUnit = quantity.unit == FoodQuantityUnit.milliliter
        ? FoodBaseUnit.ml
        : FoodBaseUnit.g;
    return FoodItem(
      name: item.nameSnapshot,
      calories: item.nutritionPerBase.calories!,
      protein: item.nutritionPerBase.protein!,
      fat: item.nutritionPerBase.fat!,
      carbohydrate: item.nutritionPerBase.carbohydrate!,
      amount: quantity.value,
      baseAmount: basis.value,
      baseUnit: baseUnit,
      amountMode: FoodAmountMode.physicalAmount,
    );
  }

  static String _mealTypeLabel(DailyMealTypeV2 type) => switch (type) {
    DailyMealTypeV2.breakfast => MealType.breakfast.label,
    DailyMealTypeV2.lunch => MealType.lunch.label,
    DailyMealTypeV2.dinner => MealType.dinner.label,
    DailyMealTypeV2.snack => MealType.snack.label,
    DailyMealTypeV2.training => MealType.training.label,
    DailyMealTypeV2.water => 'Water',
  };

  static String _id(FoodMealIdGenerator generator) {
    final value = generator.generate();
    return value.startsWith('food:') ? value.substring(5) : value;
  }
}

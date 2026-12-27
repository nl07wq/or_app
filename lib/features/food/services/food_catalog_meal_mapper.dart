import '../../../core/models/meal_data.dart';
import '../../../core/models/meal_type.dart';
import '../models/daily_meal_v2_models.dart';
import '../models/food_catalog_models.dart';
import '../models/food_provenance_models.dart';
import '../models/food_quantity_models.dart';
import '../models/nutrition_models.dart';
import '../models/recipe_models_v2.dart';
import '../repository/food_meal_id_generator.dart';
import 'food_recipe_nutrition.dart';

class FoodCatalogMealMapper {
  const FoodCatalogMealMapper._();

  static DailyMealV2 map({
    required MealData meal,
    required List<FoodCatalogEntry?> catalogSources,
    List<FoodRecipeDefinition?>? recipeSources,
    List<FoodRecipeDefinition?>? recipeInstanceSnapshots,
    List<FoodQuantityUnit>? quantityUnits,
    List<double?>? usageSetAmounts,
    List<double?>? usageSetQuantities,
    List<FoodQuantityUnit?>? usageSetUnits,
    List<bool?>? usageSetUsesPackage,
    List<FoodQuantityDefinition?>? packageBaseQuantities,
    List<FoodMealQuantitySemantics?>? quantitySemantics,
    required String localDate,
    required DateTime timestamp,
    required FoodMealIdGenerator idGenerator,
  }) {
    final recipes = recipeSources ?? List.filled(meal.items.length, null);
    final recipeInstances =
        recipeInstanceSnapshots ?? List.filled(meal.items.length, null);
    final units =
        quantityUnits ??
        meal.items
            .map(
              (item) => item.baseUnit == null
                  ? FoodQuantityUnit.serving
                  : item.baseUnit!.label == 'mL'
                  ? FoodQuantityUnit.milliliter
                  : FoodQuantityUnit.gram,
            )
            .toList(growable: false);
    if (catalogSources.length != meal.items.length ||
        recipes.length != meal.items.length ||
        recipeInstances.length != meal.items.length ||
        units.length != meal.items.length ||
        (usageSetAmounts != null &&
            usageSetAmounts.length != meal.items.length) ||
        (usageSetQuantities != null &&
            usageSetQuantities.length != meal.items.length) ||
        (usageSetUnits != null && usageSetUnits.length != meal.items.length) ||
        (usageSetUsesPackage != null &&
            usageSetUsesPackage.length != meal.items.length) ||
        (packageBaseQuantities != null &&
            packageBaseQuantities.length != meal.items.length) ||
        (quantitySemantics != null &&
            quantitySemantics.length != meal.items.length)) {
      throw ArgumentError('FOOD sources must match FOOD items.');
    }
    final items = <DailyMealItemSnapshot>[];
    final usageAmounts =
        usageSetAmounts ?? List.filled(meal.items.length, null);
    final usageQuantities =
        usageSetQuantities ?? List.filled(meal.items.length, null);
    final selectedUnits = usageSetUnits ?? List.filled(meal.items.length, null);
    final usePackages =
        usageSetUsesPackage ?? List<bool?>.filled(meal.items.length, null);
    final packageBases =
        packageBaseQuantities ??
        catalogSources.map((entry) => entry?.packageBaseQuantity).toList();
    final semantics = quantitySemantics ?? List.filled(meal.items.length, null);
    for (var index = 0; index < meal.items.length; index++) {
      final item = meal.items[index];
      final catalog = catalogSources[index];
      final recipe = recipes[index];
      final recipeInstance = recipeInstances[index];
      final inputUnit = units[index];
      if (catalog != null && recipe != null) {
        throw ArgumentError('A FOOD item cannot reference food and recipe.');
      }
      if (semantics[index] == FoodMealQuantitySemantics.multiplicativeV22) {
        final amount = usageAmounts[index];
        final count = usageQuantities[index];
        final selectedUnit = selectedUnits[index];
        final usePackage = usePackages[index];
        if (amount == null ||
            count == null ||
            selectedUnit == null ||
            usePackage == null) {
          throw ArgumentError('V2.2 FOOD usage must retain its selected unit.');
        }
        final baseUnit = catalog?.baseQuantity.unit ?? inputUnit;
        final total = FoodMealUsage.physicalTotal(
          amount: amount,
          quantity: count,
          selectedUnit: selectedUnit,
          baseUnit: baseUnit,
          usePackage: usePackage,
          packageBaseQuantity: packageBases[index],
        );
        final recordedTotal = item.physicalAmount;
        if (recordedTotal == null || (total - recordedTotal).abs() > 0.000001) {
          throw ArgumentError('AMOUNT × QUANTITY must equal TOTAL.');
        }
      }
      if (recipe != null) {
        final instance = recipeInstance ?? recipe;
        final perServing = FoodRecipeNutrition.perServing(instance);
        items.add(
          DailyMealItemSnapshot(
            mealItemId: _id(idGenerator),
            recipeReferenceId: recipe.recipeId,
            recipeInstanceSnapshot: instance,
            nameSnapshot: recipe.name,
            quantity: FoodRecipeNutrition.consumptionQuantity(
              instance,
              item.multiplier,
            ),
            nutritionBasisQuantity: FoodQuantityDefinition(
              value: 1,
              unit: FoodQuantityUnit.serving,
            ),
            nutritionPerBase: perServing,
            nutritionConsumed: FoodRecipeNutrition.scale(
              perServing,
              item.multiplier,
            ),
            provenanceSnapshot: recipe.provenance,
            nutritionStatusSnapshot: recipe.nutritionStatus,
            sortOrder: index,
          ),
        );
        continue;
      }
      final quantity = catalog == null
          ? FoodQuantityDefinition(
              value: item.physicalAmount ?? item.quantity.toDouble(),
              unit: inputUnit,
            )
          : FoodQuantityDefinition(
              value: item.hasMeasuredAmount
                  ? item.physicalAmount!
                  : catalog.baseQuantity.value * item.quantity,
              unit: catalog.baseQuantity.unit,
            );
      final perBase = NutritionSnapshot(
        calories: item.calories.toDouble(),
        protein: item.protein,
        fat: item.fat,
        carbohydrate: item.carbohydrate,
      );
      items.add(
        DailyMealItemSnapshot(
          mealItemId: _id(idGenerator),
          foodReferenceId: catalog?.foodId,
          nameSnapshot: item.name,
          brandSnapshot: catalog?.brand,
          category: catalog?.category,
          quantity: quantity,
          nutritionBasisQuantity: FoodQuantityDefinition(
            value: item.baseAmount ?? quantity.value,
            unit: catalog?.baseQuantity.unit ?? inputUnit,
          ),
          usageSetAmount: usageAmounts[index],
          usageSetQuantity: usageQuantities[index],
          usageSetUnit: selectedUnits[index],
          usageSetUsesPackage: usePackages[index],
          packageBaseQuantitySnapshot: packageBases[index],
          quantitySemantics: semantics[index],
          nutritionPerBase: perBase,
          nutritionConsumed: NutritionSnapshot(
            calories: item.totalCalories,
            protein: item.totalProtein,
            fat: item.totalFat,
            carbohydrate: item.totalCarbohydrate,
          ),
          provenanceSnapshot:
              catalog?.provenance ??
              FoodDataProvenance(
                sourceType: FoodProvenanceSourceType.userInput,
                capturedAt: timestamp,
              ),
          nutritionStatusSnapshot:
              catalog?.nutritionStatus ?? NutritionStatus.declared,
          sortOrder: index,
        ),
      );
    }
    return DailyMealV2(
      mealId: _id(idGenerator),
      localDate: localDate,
      mealType: DailyMealTypeV2.values.byName(
        MealType.fromLabel(meal.mealType).name,
      ),
      items: items,
      memo: meal.memo.trim().isEmpty ? null : meal.memo.trim(),
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  static String _id(FoodMealIdGenerator generator) {
    final value = generator.generate();
    return value.startsWith('food:') ? value.substring(5) : value;
  }
}

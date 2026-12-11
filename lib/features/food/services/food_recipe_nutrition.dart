import '../models/food_catalog_models.dart';
import '../models/nutrition_models.dart';
import '../models/food_quantity_models.dart';
import '../models/recipe_models_v2.dart';

abstract final class FoodRecipeNutrition {
  static NutritionSnapshot total(Iterable<RecipeIngredientV2> ingredients) {
    final values = ingredients
        .map((ingredient) => ingredient.nutritionSnapshot)
        .toList(growable: false);
    return NutritionSnapshot(
      calories: _sum(values.map((value) => value.calories)),
      protein: _sum(values.map((value) => value.protein)),
      fat: _sum(values.map((value) => value.fat)),
      carbohydrate: _sum(values.map((value) => value.carbohydrate)),
    );
  }

  static NutritionSnapshot scale(NutritionSnapshot source, double factor) {
    if (!factor.isFinite || factor <= 0) {
      throw ArgumentError.value(factor, 'factor');
    }
    double? scaled(double? value) => value == null ? null : value * factor;
    return NutritionSnapshot(
      calories: scaled(source.calories),
      protein: scaled(source.protein),
      fat: scaled(source.fat),
      carbohydrate: scaled(source.carbohydrate),
    );
  }

  static RecipeIngredientV2 withIngredientQuantity(
    RecipeIngredientV2 ingredient,
    double value,
  ) {
    final quantity = ingredient.quantity;
    if (value == quantity.value) return ingredient;
    return RecipeIngredientV2(
      ingredientId: ingredient.ingredientId,
      foodReferenceId: ingredient.foodReferenceId,
      nameSnapshot: ingredient.nameSnapshot,
      quantity: FoodQuantityDefinition(
        value: value,
        unit: quantity.unit,
        basisValue: quantity.basisValue,
        basisUnit: quantity.basisUnit,
      ),
      nutritionSnapshot: scale(
        ingredient.nutritionSnapshot,
        value / quantity.value,
      ),
      nutritionStatus: ingredient.nutritionStatus,
      provenanceSnapshot: ingredient.provenanceSnapshot,
      sortOrder: ingredient.sortOrder,
    );
  }

  static RecipeIngredientV2 ingredientFromFood(
    FoodCatalogEntry food, {
    required String ingredientId,
    required int sortOrder,
  }) => RecipeIngredientV2(
    ingredientId: ingredientId,
    foodReferenceId: food.foodId,
    nameSnapshot: food.name,
    quantity: food.baseQuantity,
    nutritionSnapshot: food.nutrition,
    nutritionStatus: food.nutritionStatus,
    provenanceSnapshot: food.provenance,
    sortOrder: sortOrder,
  );

  static bool isComplete(NutritionSnapshot value) =>
      value.calories != null &&
      value.protein != null &&
      value.fat != null &&
      value.carbohydrate != null;

  /// New recipes store a complete composition as one selected recipe unit.
  /// Older records retain their historical serving split so reopening a formal
  /// entry never changes recorded nutrition.
  static NutritionSnapshot perServing(FoodRecipeDefinition recipe) =>
      scale(recipe.nutrition, 1 / (recipe.servingCount ?? 1));

  static bool isCanonicalRecipeUnit(FoodRecipeDefinition recipe) =>
      recipe.yieldQuantity.value == 1 && recipe.servingCount == null;

  static FoodQuantityDefinition consumptionQuantity(
    FoodRecipeDefinition recipe,
    double servingMultiplier,
  ) {
    if (!servingMultiplier.isFinite || servingMultiplier <= 0) {
      throw ArgumentError.value(servingMultiplier, 'servingMultiplier');
    }
    final yield = recipe.yieldQuantity;
    if (isCanonicalRecipeUnit(recipe) ||
        yield.unit == FoodQuantityUnit.serving) {
      return FoodQuantityDefinition(value: servingMultiplier, unit: yield.unit);
    }
    return FoodQuantityDefinition(
      value: yield.value / (recipe.servingCount ?? 1) * servingMultiplier,
      unit: yield.unit,
    );
  }

  static double? _sum(Iterable<double?> values) {
    var found = false;
    var total = 0.0;
    for (final value in values) {
      if (value == null) continue;
      found = true;
      total += value;
    }
    return found ? total : null;
  }
}

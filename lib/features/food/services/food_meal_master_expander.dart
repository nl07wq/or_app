import '../../../core/models/food_item.dart';
import '../models/food_catalog_models.dart';
import '../models/food_meal_master_models.dart';
import '../models/food_quantity_models.dart';
import '../models/nutrition_models.dart';
import '../models/recipe_models_v2.dart';
import '../repository/food_catalog_repository.dart';
import '../repository/food_recipe_repository.dart';
import 'food_recipe_nutrition.dart';

class FoodMealMasterExpansion {
  const FoodMealMasterExpansion({
    required this.items,
    required this.foodSources,
    required this.recipeSources,
    required this.recipeInstanceSnapshots,
    required this.quantityUnits,
  });

  final List<FoodItem> items;
  final List<FoodCatalogEntry?> foodSources;
  final List<FoodRecipeDefinition?> recipeSources;
  final List<FoodRecipeDefinition?> recipeInstanceSnapshots;
  final List<FoodQuantityUnit> quantityUnits;
}

class FoodMealMasterExpansionException implements Exception {
  const FoodMealMasterExpansionException(this.componentLabel);

  final String componentLabel;

  @override
  String toString() => 'UNAVAILABLE MEAL ITEM: $componentLabel';
}

class FoodMealMasterExpander {
  const FoodMealMasterExpander({required this.foods, required this.recipes});

  final FoodCatalogRepository foods;
  final FoodRecipeRepository recipes;

  Future<FoodMealMasterExpansion> expand(FoodMealMaster meal) async {
    final components = meal.components.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final items = <FoodItem>[];
    final foodSources = <FoodCatalogEntry?>[];
    final recipeSources = <FoodRecipeDefinition?>[];
    final instances = <FoodRecipeDefinition?>[];
    final units = <FoodQuantityUnit>[];
    for (var index = 0; index < components.length; index++) {
      final component = components[index];
      final food = component.foodReferenceId == null
          ? null
          : await foods.readById(component.foodReferenceId!);
      final recipe =
          component.recipeContents ??
          (component.recipeReferenceId == null
              ? null
              : await recipes.readById(component.recipeReferenceId!));
      items.add(
        expandComponent(component, food: food, recipe: recipe, index: index),
      );
      foodSources.add(food);
      recipeSources.add(recipe);
      instances.add(component.recipeContents);
      units.add(component.quantity.unit);
    }
    return FoodMealMasterExpansion(
      items: List.unmodifiable(items),
      foodSources: List.unmodifiable(foodSources),
      recipeSources: List.unmodifiable(recipeSources),
      recipeInstanceSnapshots: List.unmodifiable(instances),
      quantityUnits: List.unmodifiable(units),
    );
  }

  static void validateComponent(
    FoodMealMasterComponent component, {
    required FoodCatalogEntry? food,
    required FoodRecipeDefinition? recipe,
    required int index,
  }) {
    final unit = component.quantity.unit;
    recipe = component.recipeContents ?? recipe;
    switch (component.componentType) {
      case FoodMealMasterComponentType.food:
        if (food == null || food.isArchived) {
          throw FoodMealMasterExpansionException(
            '${index + 1} FOOD ${component.foodReferenceId}',
          );
        }
        if (food.baseQuantity.unit != unit) {
          throw FoodMealMasterExpansionException(
            '${index + 1} ${food.name} UNIT MISMATCH',
          );
        }
      case FoodMealMasterComponentType.recipe:
        if (recipe == null || recipe.isArchived) {
          throw FoodMealMasterExpansionException(
            '${index + 1} RECIPE ${component.recipeReferenceId}',
          );
        }
        if (unit != FoodQuantityUnit.serving &&
            unit != recipe.yieldQuantity.unit) {
          throw FoodMealMasterExpansionException(
            '${index + 1} ${recipe.name} UNIT MISMATCH',
          );
        }
    }
  }

  static FoodItem expandComponent(
    FoodMealMasterComponent component, {
    required FoodCatalogEntry? food,
    required FoodRecipeDefinition? recipe,
    required int index,
  }) {
    validateComponent(component, food: food, recipe: recipe, index: index);
    final item = switch (component.componentType) {
      FoodMealMasterComponentType.food => _foodItem(food!, component.quantity),
      FoodMealMasterComponentType.recipe => _recipeItem(
        (component.recipeContents ?? recipe)!,
        component.quantity,
        customized: component.recipeContents != null,
      ),
    };
    if (![
      item.totalCalories,
      item.totalProtein,
      item.totalFat,
      item.totalCarbohydrate,
    ].every((value) => value.isFinite)) {
      throw FoodMealMasterExpansionException('${item.name} NUTRITION');
    }
    return item;
  }

  static FoodItem _foodItem(
    FoodCatalogEntry food,
    FoodQuantityDefinition quantity,
  ) {
    final nutrition = food.nutrition;
    final values = [
      nutrition.calories,
      nutrition.protein,
      nutrition.fat,
      nutrition.carbohydrate,
    ];
    if (values.any((value) => value == null)) {
      throw FoodMealMasterExpansionException('${food.name} NUTRITION');
    }
    return FoodItem(
      name: food.name,
      calories: nutrition.calories!,
      protein: nutrition.protein!,
      fat: nutrition.fat!,
      carbohydrate: nutrition.carbohydrate!,
      amount: quantity.value,
      baseAmount: food.baseQuantity.value,
      baseUnit: food.baseQuantity.unit == FoodQuantityUnit.milliliter
          ? FoodBaseUnit.ml
          : FoodBaseUnit.g,
      amountMode: FoodAmountMode.physicalAmount,
    );
  }

  static FoodItem _recipeItem(
    FoodRecipeDefinition recipe,
    FoodQuantityDefinition quantity, {
    required bool customized,
  }) {
    if (customized &&
        recipe.ingredients.any(
          (ingredient) =>
              !FoodRecipeNutrition.isComplete(ingredient.nutritionSnapshot),
        )) {
      throw FoodMealMasterExpansionException(
        '${recipe.name} INGREDIENT NUTRITION',
      );
    }
    if (customized) {
      final total = FoodRecipeNutrition.total(recipe.ingredients);
      if (total.calories != recipe.nutrition.calories ||
          total.protein != recipe.nutrition.protein ||
          total.fat != recipe.nutrition.fat ||
          total.carbohydrate != recipe.nutrition.carbohydrate) {
        throw FoodMealMasterExpansionException(
          '${recipe.name} NUTRITION MISMATCH',
        );
      }
    }
    final perServing = FoodRecipeNutrition.perServing(recipe);
    final values = [
      perServing.calories,
      perServing.protein,
      perServing.fat,
      perServing.carbohydrate,
    ];
    if (values.any((value) => value == null)) {
      throw FoodMealMasterExpansionException('${recipe.name} NUTRITION');
    }
    final multiplier = recipeMultiplier(recipe, quantity);
    return FoodItem(
      name: recipe.name,
      calories: perServing.calories!,
      protein: perServing.protein!,
      fat: perServing.fat!,
      carbohydrate: perServing.carbohydrate!,
      amount: multiplier,
      baseAmount: 1,
      baseUnit: FoodBaseUnit.g,
      amountMode: FoodAmountMode.baseMultiplier,
    );
  }

  static List<RecipeIngredientV2> effectiveIngredients(
    FoodRecipeDefinition recipe,
    FoodQuantityDefinition quantity,
  ) {
    final factor =
        recipeMultiplier(recipe, quantity) / (recipe.servingCount ?? 1);
    final ordered = recipe.ingredients.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return [
      for (final ingredient in ordered)
        FoodRecipeNutrition.withIngredientQuantity(
          ingredient,
          ingredient.quantity.value * factor,
        ),
    ];
  }

  static FoodRecipeDefinition recipeContents(
    FoodRecipeDefinition source,
    FoodQuantityDefinition quantity,
    List<RecipeIngredientV2> ingredients,
  ) => FoodRecipeDefinition(
    recipeId: source.recipeId,
    name: source.name,
    ingredients: ingredients,
    yieldQuantity: quantity,
    // The existing formal snapshot mapper stores nutrition per recipe unit.
    // Splitting by the component quantity lets it consume the full total once.
    servingCount: quantity.value,
    nutrition: FoodRecipeNutrition.total(ingredients),
    nutritionStatus: NutritionStatus.calculated,
    provenance: source.provenance,
    memo: source.memo,
    isArchived: false,
    createdAt: source.createdAt,
    updatedAt: source.updatedAt,
  );

  static double recipeMultiplier(
    FoodRecipeDefinition recipe,
    FoodQuantityDefinition quantity,
  ) {
    if (quantity.unit == FoodQuantityUnit.serving) return quantity.value;
    final perServing = recipe.yieldQuantity.value / (recipe.servingCount ?? 1);
    return quantity.value / perServing;
  }
}

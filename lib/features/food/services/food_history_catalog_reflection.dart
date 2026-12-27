import '../../../core/models/food_item.dart';
import '../../../core/models/meal_data.dart';
import '../food_nutrition_formatter.dart';
import '../models/daily_meal_v2_models.dart';
import '../models/food_catalog_models.dart';
import '../models/food_quantity_models.dart';
import '../models/nutrition_models.dart';

class FoodHistoryCatalogRecordReview {
  const FoodHistoryCatalogRecordReview({
    required this.beforeValues,
    required this.afterValues,
    required this.changedFields,
    required this.mealImpact,
    required this.recordUpdateDisabledReason,
    this.updatedLegacyMeal,
    this.updatedV2Meal,
  });

  final Map<String, String> beforeValues;
  final Map<String, String> afterValues;
  final Set<String> changedFields;
  final String mealImpact;
  final String? recordUpdateDisabledReason;
  final MealData? updatedLegacyMeal;
  final DailyMealV2? updatedV2Meal;

  bool get canUpdateRecord => recordUpdateDisabledReason == null;

  bool get hasContentChanges => changedFields.any((field) => field != 'サムネイル');

  bool get onlyThumbnailChanged =>
      changedFields.length == 1 && changedFields.single == 'サムネイル';
}

/// Builds the comparison and candidate update from immutable history plus the
/// food entry the user just saved. It never writes a record itself.
abstract final class FoodHistoryCatalogReflection {
  static FoodHistoryCatalogRecordReview reviewLegacy({
    required MealData meal,
    required int itemIndex,
    required FoodCatalogEntry saved,
    required FoodVisualKey? originalVisualKey,
  }) {
    final item = meal.items[itemIndex];
    final oldUnit = _legacyUnit(item);
    final oldBasis = item.baseAmount ?? 1;
    final oldNutrition = NutritionSnapshot(
      calories: item.calories.toDouble(),
      protein: item.protein,
      fat: item.fat,
      carbohydrate: item.carbohydrate,
    );
    final before = _values(
      name: item.name,
      brand: '—（旧形式では未保存）',
      category: '調理済み食品（旧形式では未保存）',
      basis: FoodQuantityDefinition(value: oldBasis, unit: oldUnit),
      nutrition: oldNutrition,
      visualKey: originalVisualKey,
    );
    final after = _values(
      name: saved.name,
      brand: _optional(saved.brand),
      category: FoodNutritionFormatter.category(saved.category),
      basis: saved.baseQuantity,
      nutrition: saved.nutrition,
      visualKey: saved.visualKey,
    );
    final changed = _changedFields(
      before: before,
      after: after,
      basisChanged: !_quantityMatches(
        FoodQuantityDefinition(value: oldBasis, unit: oldUnit),
        saved.baseQuantity,
      ),
      nutritionChanged: !_nutritionMatches(
        oldNutrition,
        FoodQuantityDefinition(value: oldBasis, unit: oldUnit),
        saved.nutrition,
        saved.baseQuantity,
      ),
      ignoreBrand: saved.brand == null || saved.brand!.trim().isEmpty,
      ignoreCategory: saved.category == FoodCatalogCategory.preparedFood,
      ignoreThumbnail: saved.visualKey == originalVisualKey,
    );

    String? disabledReason;
    if (oldUnit != saved.baseQuantity.unit) {
      disabledReason = '記録とDBの基準単位が異なるため、数量を安全に換算できません。';
    } else if (saved.brand?.trim().isNotEmpty == true ||
        saved.category != FoodCatalogCategory.preparedFood) {
      disabledReason = '旧形式はブランド／カテゴリを保持できないため、記録全体の更新はできません。';
    } else if ([
      saved.nutrition.calories,
      saved.nutrition.protein,
      saved.nutrition.fat,
      saved.nutrition.carbohydrate,
    ].any((value) => value == null)) {
      disabledReason = '旧形式は未設定の栄養値を保存できないため、記録を更新できません。';
    }

    MealData? updatedMeal;
    var impact = '記録も更新を選択すると表示します';
    if (disabledReason == null) {
      final updatedItem = _updatedLegacyItem(item, saved);
      final items = List<FoodItem>.from(meal.items)..[itemIndex] = updatedItem;
      updatedMeal = MealData(
        id: meal.id,
        date: meal.date,
        mealType: meal.mealType,
        items: items,
        memo: meal.memo,
        waterMl: meal.waterMl,
      );
      impact =
          '${_legacyMealSummary(meal)} → ${_legacyMealSummary(updatedMeal)}';
    } else {
      impact = '記録更新不可（$disabledReason）';
    }
    return FoodHistoryCatalogRecordReview(
      beforeValues: before,
      afterValues: after,
      changedFields: changed,
      mealImpact: impact,
      recordUpdateDisabledReason: disabledReason,
      updatedLegacyMeal: updatedMeal,
    );
  }

  static FoodHistoryCatalogRecordReview reviewV2({
    required DailyMealV2 meal,
    required DailyMealItemSnapshot item,
    required FoodCatalogEntry saved,
    required FoodVisualKey? originalVisualKey,
    required DateTime timestamp,
  }) {
    final before = _values(
      name: item.nameSnapshot,
      brand: _optional(item.brandSnapshot),
      category: item.category == null
          ? '—'
          : FoodNutritionFormatter.category(item.category!),
      basis: item.nutritionBasisQuantity ?? item.quantity,
      nutrition: item.nutritionPerBase,
      visualKey: originalVisualKey,
    );
    final after = _values(
      name: saved.name,
      brand: _optional(saved.brand),
      category: FoodNutritionFormatter.category(saved.category),
      basis: saved.baseQuantity,
      nutrition: saved.nutrition,
      visualKey: saved.visualKey,
    );
    final oldBasis = item.nutritionBasisQuantity ?? item.quantity;
    final changed = _changedFields(
      before: before,
      after: after,
      basisChanged: !_quantityMatches(oldBasis, saved.baseQuantity),
      nutritionChanged: !_nutritionMatches(
        item.nutritionPerBase,
        oldBasis,
        saved.nutrition,
        saved.baseQuantity,
      ),
      ignoreBrand: _optional(item.brandSnapshot) == _optional(saved.brand),
      ignoreCategory: item.category == saved.category,
      ignoreThumbnail: originalVisualKey == saved.visualKey,
    );
    String? disabledReason;
    if (item.recipeReferenceId != null) {
      disabledReason = 'レシピ由来の明細は、食品DBの単品記録へ安全に置き換えられません。';
    } else if (!_compatibleUnits(item.quantity, saved.baseQuantity)) {
      disabledReason = '記録とDBの基準単位が異なるため、数量を安全に換算できません。';
    }

    DailyMealV2? updatedMeal;
    var impact = '記録も更新を選択すると表示します';
    if (disabledReason == null) {
      final updatedItem = _updatedV2Item(item, saved);
      final items = [
        for (final current in meal.items)
          if (current.mealItemId == item.mealItemId) updatedItem else current,
      ];
      updatedMeal = DailyMealV2(
        mealId: meal.mealId,
        recordVersion: meal.recordVersion,
        localDate: meal.localDate,
        mealType: meal.mealType,
        items: items,
        memo: meal.memo,
        waterMl: meal.waterMl,
        createdAt: meal.createdAt,
        updatedAt: timestamp.toUtc(),
      );
      impact = '${_v2MealSummary(meal)} → ${_v2MealSummary(updatedMeal)}';
    } else {
      impact = '記録更新不可（$disabledReason）';
    }
    return FoodHistoryCatalogRecordReview(
      beforeValues: before,
      afterValues: after,
      changedFields: changed,
      mealImpact: impact,
      recordUpdateDisabledReason: disabledReason,
      updatedV2Meal: updatedMeal,
    );
  }

  static FoodItem _updatedLegacyItem(FoodItem item, FoodCatalogEntry saved) {
    final basis = saved.baseQuantity.value;
    double perOriginalServing(double? value) =>
        value == null ? 0 : value / basis;
    if (item.hasMeasuredAmount) {
      return item.copyWith(
        name: saved.name,
        calories: saved.nutrition.calories!,
        protein: saved.nutrition.protein!,
        fat: saved.nutrition.fat!,
        carbohydrate: saved.nutrition.carbohydrate!,
        baseAmount: basis,
        baseUnit: saved.baseQuantity.unit == FoodQuantityUnit.milliliter
            ? FoodBaseUnit.ml
            : FoodBaseUnit.g,
        amountMode: item.effectiveAmountMode,
      );
    }
    return item.copyWith(
      name: saved.name,
      calories: perOriginalServing(saved.nutrition.calories),
      protein: perOriginalServing(saved.nutrition.protein),
      fat: perOriginalServing(saved.nutrition.fat),
      carbohydrate: perOriginalServing(saved.nutrition.carbohydrate),
    );
  }

  static DailyMealItemSnapshot _updatedV2Item(
    DailyMealItemSnapshot item,
    FoodCatalogEntry saved,
  ) {
    final packageBaseQuantity =
        saved.packageBaseQuantity ?? item.packageBaseQuantitySnapshot;
    final multiplier = item.usageSetAmount != null
        ? FoodMealUsage.physicalTotal(
                amount: item.usageSetAmount!,
                quantity: item.usageSetQuantity!,
                selectedUnit: item.usageSetUnit ?? item.quantity.unit,
                baseUnit: saved.baseQuantity.unit,
                usePackage: item.usageSetUsesPackage ?? false,
                packageBaseQuantity: packageBaseQuantity,
              ) /
              saved.baseQuantity.value
        : item.quantity.value / saved.baseQuantity.value;
    double? scale(double? value) => value == null ? null : value * multiplier;
    return DailyMealItemSnapshot(
      mealItemId: item.mealItemId,
      foodReferenceId: saved.foodId,
      nameSnapshot: saved.name,
      brandSnapshot: saved.brand,
      category: saved.category,
      quantity: item.quantity,
      nutritionBasisQuantity: saved.baseQuantity,
      usageSetAmount: item.usageSetAmount,
      usageSetQuantity: item.usageSetQuantity,
      usageSetUnit: item.usageSetUnit,
      usageSetUsesPackage: item.usageSetUsesPackage,
      packageBaseQuantitySnapshot: packageBaseQuantity,
      quantitySemantics: item.quantitySemantics,
      nutritionPerBase: saved.nutrition,
      nutritionConsumed: NutritionSnapshot(
        calories: scale(saved.nutrition.calories),
        protein: scale(saved.nutrition.protein),
        fat: scale(saved.nutrition.fat),
        carbohydrate: scale(saved.nutrition.carbohydrate),
      ),
      provenanceSnapshot: saved.provenance,
      nutritionStatusSnapshot: saved.nutritionStatus,
      memo: saved.memo,
      sortOrder: item.sortOrder,
    );
  }

  static bool _compatibleUnits(
    FoodQuantityDefinition used,
    FoodQuantityDefinition basis,
  ) =>
      used.unit == basis.unit &&
      used.basisUnit == basis.basisUnit &&
      _quantityValueMatches(used.basisValue, basis.basisValue);

  static bool _quantityValueMatches(double? first, double? second) {
    if (first == null || second == null) return first == second;
    final tolerance = 1e-9 * (first.abs() + second.abs() + 1);
    return (first - second).abs() <= tolerance;
  }

  static FoodQuantityUnit _legacyUnit(FoodItem item) =>
      item.baseUnit == FoodBaseUnit.ml
      ? FoodQuantityUnit.milliliter
      : item.baseUnit == FoodBaseUnit.g
      ? FoodQuantityUnit.gram
      : FoodQuantityUnit.serving;

  static Map<String, String> _values({
    required String name,
    required String brand,
    required String category,
    required FoodQuantityDefinition basis,
    required NutritionSnapshot nutrition,
    required FoodVisualKey? visualKey,
  }) {
    final commonBasis = basis.basisUnit != null
        ? basis.value
        : switch (basis.unit) {
            FoodQuantityUnit.gram || FoodQuantityUnit.milliliter => 100.0,
            _ => 1.0,
          };
    final multiplier = commonBasis / basis.value;
    double? normalize(double? value) =>
        value == null ? null : value * multiplier;
    final normalizedNutrition = NutritionSnapshot(
      calories: normalize(nutrition.calories),
      protein: normalize(nutrition.protein),
      fat: normalize(nutrition.fat),
      carbohydrate: normalize(nutrition.carbohydrate),
    );
    final displayBasis = FoodQuantityDefinition(
      value: commonBasis,
      unit: basis.unit,
      basisValue: basis.basisValue,
      basisUnit: basis.basisUnit,
    );
    return {
      '名称': name,
      'ブランド': brand,
      'カテゴリ': category,
      '基準量／単位': _basisSummary(basis),
      '栄養／共通基準': _nutritionSummary(normalizedNutrition, displayBasis),
      'サムネイル': visualKey?.stableId ?? '未設定',
    };
  }

  static Set<String> _changedFields({
    required Map<String, String> before,
    required Map<String, String> after,
    required bool basisChanged,
    required bool nutritionChanged,
    required bool ignoreBrand,
    required bool ignoreCategory,
    required bool ignoreThumbnail,
  }) {
    final changed = <String>{};
    for (final field in before.keys) {
      if (field == '栄養／共通基準') {
        if (nutritionChanged) changed.add(field);
      } else if (field == '基準量／単位') {
        if (basisChanged) changed.add(field);
      } else if (field == 'ブランド' && ignoreBrand ||
          field == 'カテゴリ' && ignoreCategory ||
          field == 'サムネイル' && ignoreThumbnail) {
        continue;
      } else if (before[field] != after[field]) {
        changed.add(field);
      }
    }
    return changed;
  }

  static bool _quantityMatches(
    FoodQuantityDefinition a,
    FoodQuantityDefinition b,
  ) {
    bool equal(double? first, double? second) {
      if (first == null || second == null) return first == second;
      final tolerance = 1e-9 * (first.abs() + second.abs() + 1);
      return (first - second).abs() <= tolerance;
    }

    return a.unit == b.unit &&
        a.basisUnit == b.basisUnit &&
        equal(a.value, b.value) &&
        equal(a.basisValue, b.basisValue);
  }

  static bool _nutritionMatches(
    NutritionSnapshot current,
    FoodQuantityDefinition currentBasis,
    NutritionSnapshot saved,
    FoodQuantityDefinition savedBasis,
  ) {
    // A changed basis amount can still represent the same density. A changed
    // unit or basis-unit metadata has no safe conversion in this record path.
    if (currentBasis.unit != savedBasis.unit ||
        currentBasis.basisUnit != savedBasis.basisUnit ||
        !_quantityValueMatches(
          currentBasis.basisValue,
          savedBasis.basisValue,
        )) {
      return false;
    }
    bool equal(double? a, double? b) {
      if (a == null || b == null) return a == b;
      final normalizedA = a / currentBasis.value;
      final normalizedB = b / savedBasis.value;
      final tolerance = 1e-9 * (normalizedA.abs() + normalizedB.abs() + 1);
      return (normalizedA - normalizedB).abs() <= tolerance;
    }

    return equal(current.calories, saved.calories) &&
        equal(current.protein, saved.protein) &&
        equal(current.fat, saved.fat) &&
        equal(current.carbohydrate, saved.carbohydrate);
  }

  static String _nutritionSummary(
    NutritionSnapshot nutrition,
    FoodQuantityDefinition basis,
  ) =>
      'kcal ${_number(nutrition.calories)} · P ${_number(nutrition.protein)}'
      ' · F ${_number(nutrition.fat)} · C ${_number(nutrition.carbohydrate)}'
      ' / ${_number(basis.value)} ${basis.unit.stableId}';

  static String _basisSummary(FoodQuantityDefinition basis) =>
      '${_number(basis.value)} ${basis.unit.stableId}'
      '${basis.basisValue == null ? '' : ' (${_number(basis.basisValue)} ${basis.basisUnit!.stableId})'}';

  static String _legacyMealSummary(MealData meal) =>
      '${FoodNutritionFormatter.nutrient(meal.calories, energy: true)} kcal · '
      'P ${FoodNutritionFormatter.nutrient(meal.protein, energy: false)} · '
      'F ${FoodNutritionFormatter.nutrient(meal.fat, energy: false)} · '
      'C ${FoodNutritionFormatter.nutrient(meal.carbohydrate, energy: false)}';

  static String _v2MealSummary(DailyMealV2 meal) {
    final values = [for (final item in meal.items) item.nutritionConsumed];
    double? sum(double? Function(NutritionSnapshot) read) {
      final items = values.map(read).toList();
      if (items.any((value) => value == null)) return null;
      return items.fold<double>(0, (total, value) => total + value!);
    }

    return '${FoodNutritionFormatter.nutrient(sum((value) => value.calories), energy: true)} kcal · '
        'P ${FoodNutritionFormatter.nutrient(sum((value) => value.protein), energy: false)} · '
        'F ${FoodNutritionFormatter.nutrient(sum((value) => value.fat), energy: false)} · '
        'C ${FoodNutritionFormatter.nutrient(sum((value) => value.carbohydrate), energy: false)}';
  }

  static String _optional(String? value) =>
      value == null || value.trim().isEmpty ? '—' : value.trim();

  static String _number(double? value) {
    if (value == null) return '—';
    return value.toString();
  }
}

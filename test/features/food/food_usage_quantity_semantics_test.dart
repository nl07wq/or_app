import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/food_item.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/features/food/models/daily_meal_v2_models.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/services/daily_meal_v2_editor.dart';
import 'package:or_app/features/food/repository/food_meal_id_generator.dart';
import 'package:or_app/features/food/services/food_catalog_meal_mapper.dart';

void main() {
  double calories({
    required double used,
    required double quantity,
    required double basis,
    required double registeredCalories,
  }) =>
      registeredCalories *
      FoodMealUsage.nutritionMultiplier(
        usedAmount: used,
        quantity: quantity,
        registeredBasisAmount: basis,
      );

  test('multiplicative one-piece and eight-piece fixtures scale nutrition', () {
    expect(
      calories(used: 1, quantity: 1, basis: 1, registeredCalories: 113),
      113,
    );
    expect(
      calories(used: 3, quantity: 1, basis: 1, registeredCalories: 113),
      339,
    );
    expect(
      calories(used: 1, quantity: 3, basis: 1, registeredCalories: 113),
      339,
    );
    expect(
      calories(used: 3, quantity: 2, basis: 1, registeredCalories: 113),
      678,
    );

    expect(
      calories(used: 8, quantity: 1, basis: 8, registeredCalories: 280),
      280,
    );
    expect(
      calories(used: 1, quantity: 1, basis: 8, registeredCalories: 280),
      35,
    );
    expect(
      calories(used: 1, quantity: 4, basis: 8, registeredCalories: 280),
      140,
    );
    expect(
      calories(used: 2, quantity: 3, basis: 8, registeredCalories: 280),
      210,
    );
  });

  test('equivalence and monotonicity are derived from total used units', () {
    final equivalent = [
      FoodMealUsage.totalUsedUnits(usedAmount: 1, quantity: 4),
      FoodMealUsage.totalUsedUnits(usedAmount: 2, quantity: 2),
      FoodMealUsage.totalUsedUnits(usedAmount: 4, quantity: 1),
    ];
    expect(equivalent.toSet(), {4.0});
    final quantities = [1.0, 2, 3, 4]
        .map(
          (value) => calories(
            used: 1,
            quantity: value.toDouble(),
            basis: 1,
            registeredCalories: 113,
          ),
        )
        .toList();
    expect(quantities, orderedEquals([113, 226, 339, 452]));
    expect(
      () => FoodMealUsage.totalUsedUnits(usedAmount: 0, quantity: 1),
      throwsArgumentError,
    );
    expect(
      () => FoodMealUsage.nutritionMultiplier(
        usedAmount: 1,
        quantity: 1,
        registeredBasisAmount: 0,
      ),
      throwsArgumentError,
    );
  });

  test('PACKAGE QTY converts only when its unit matches NUTRITION BASIS', () {
    final package = FoodMealUsage.packageQuantityInBase(
      packageQuantity: 500,
      packageUnit: FoodQuantityUnit.gram,
      baseUnit: FoodQuantityUnit.gram,
    );
    expect(package?.value, 500);
    expect(
      FoodMealUsage.physicalTotal(
        amount: 1,
        quantity: 1,
        selectedUnit: FoodQuantityUnit.pack,
        baseUnit: FoodQuantityUnit.gram,
        usePackage: true,
        packageBaseQuantity: package,
      ),
      500,
    );
    expect(
      FoodMealUsage.packageQuantityInBase(
        packageQuantity: 500,
        packageUnit: FoodQuantityUnit.milliliter,
        baseUnit: FoodQuantityUnit.gram,
      ),
      isNull,
    );
    final pieces = FoodMealUsage.packageQuantityInBase(
      packageQuantity: 8,
      packageUnit: FoodQuantityUnit.piece,
      baseUnit: FoodQuantityUnit.piece,
    );
    expect(pieces?.value, 8);
    expect(
      FoodMealUsage.physicalTotal(
        amount: 1,
        quantity: 1,
        selectedUnit: FoodQuantityUnit.pack,
        baseUnit: FoodQuantityUnit.piece,
        usePackage: true,
        packageBaseQuantity: pieces,
      ),
      8,
    );
  });

  test(
    '500g PACKAGE QTY snapshot drives totals and ignores legacy 80g data',
    () {
      final timestamp = DateTime.utc(2026, 12, 28);
      final provenance = FoodDataProvenance(
        sourceType: FoodProvenanceSourceType.userInput,
        capturedAt: timestamp,
      );
      final catalog = FoodCatalogEntry(
        foodId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
        name: 'Soy sauce',
        category: FoodCatalogCategory.packagedFood,
        baseQuantity: FoodQuantityDefinition(
          value: 100,
          unit: FoodQuantityUnit.gram,
        ),
        packageQuantity: 500,
        packageUnit: FoodQuantityUnit.gram,
        packageBaseQuantity: FoodQuantityDefinition(
          value: 80,
          unit: FoodQuantityUnit.gram,
        ),
        nutrition: NutritionSnapshot(
          calories: 50,
          protein: 5,
          fat: 5,
          carbohydrate: 10,
        ),
        nutritionStatus: NutritionStatus.declared,
        provenance: provenance,
        isArchived: false,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
      final packageSnapshot = FoodMealUsage.packageQuantityInBase(
        packageQuantity: catalog.packageQuantity,
        packageUnit: catalog.packageUnit,
        baseUnit: catalog.baseQuantity.unit,
      );
      final mapped = FoodCatalogMealMapper.map(
        meal: MealData(
          date: '2026-12-28',
          mealType: '昼食',
          memo: '',
          id: '',
          items: [
            const FoodItem(
              name: 'Soy sauce',
              calories: 50,
              protein: 5,
              fat: 5,
              carbohydrate: 10,
              amount: 500,
              baseAmount: 100,
              baseUnit: FoodBaseUnit.g,
              amountMode: FoodAmountMode.physicalAmount,
            ),
          ],
        ),
        catalogSources: [catalog],
        usageSetAmounts: [1],
        usageSetQuantities: [1],
        usageSetUnits: [FoodQuantityUnit.pack],
        usageSetUsesPackage: [true],
        packageBaseQuantities: [packageSnapshot],
        quantitySemantics: [FoodMealQuantitySemantics.multiplicativeV22],
        localDate: '2026-12-28',
        timestamp: timestamp,
        idGenerator: FoodMealIdGenerator(nextInt: (_) => 1),
      );
      final item = DailyMealV2.fromJson(mapped.toJson()).items.single;
      expect(item.quantity.value, 500);
      expect(item.packageBaseQuantitySnapshot?.value, 500);
      expect(item.nutritionConsumed.calories, 250);
      expect(item.nutritionConsumed.protein, 25);
      expect(item.nutritionConsumed.fat, 25);
      expect(item.nutritionConsumed.carbohydrate, 50);
    },
  );

  test('BASE and explicit PACKAGE conversions preserve physical nutrition', () {
    final base = FoodMealUsage.physicalTotal(
      amount: 10,
      quantity: 8,
      selectedUnit: FoodQuantityUnit.gram,
      baseUnit: FoodQuantityUnit.gram,
    );
    final package = FoodMealUsage.physicalTotal(
      amount: 1,
      quantity: 1,
      selectedUnit: FoodQuantityUnit.pack,
      baseUnit: FoodQuantityUnit.gram,
      packageBaseQuantity: FoodQuantityDefinition(
        value: 80,
        unit: FoodQuantityUnit.gram,
      ),
    );
    expect(base, 80);
    expect(package, base);
    expect(
      calories(used: base, quantity: 1, basis: 10, registeredCalories: 51),
      408,
    );
    expect(
      () => FoodMealUsage.physicalTotal(
        amount: 1,
        quantity: 1,
        selectedUnit: FoodQuantityUnit.pack,
        baseUnit: FoodQuantityUnit.gram,
      ),
      throwsArgumentError,
    );
    expect(
      calories(used: 50, quantity: 2, basis: 50, registeredCalories: 174),
      348,
    );
    expect(
      calories(used: 125, quantity: 1, basis: 50, registeredCalories: 174),
      435,
    );
    expect(
      FoodMealUsage.physicalTotal(
        amount: 1,
        quantity: 82,
        selectedUnit: FoodQuantityUnit.gram,
        baseUnit: FoodQuantityUnit.gram,
      ),
      FoodMealUsage.physicalTotal(
        amount: 82,
        quantity: 1,
        selectedUnit: FoodQuantityUnit.gram,
        baseUnit: FoodQuantityUnit.gram,
      ),
    );
    expect(
      calories(used: 82, quantity: 1, basis: 10, registeredCalories: 51),
      calories(used: 1, quantity: 82, basis: 10, registeredCalories: 51),
    );
  });

  test('manual BASE examples retain AMOUNT, QUANTITY, TOTAL, and calories', () {
    final timestamp = DateTime.utc(2026, 12, 28);
    final nutrition = NutritionSnapshot(
      calories: 174,
      protein: 7.25,
      fat: 0.75,
      carbohydrate: 45.5,
    );
    final catalog = FoodCatalogEntry(
      foodId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      name: 'Measured Food',
      category: FoodCatalogCategory.preparedFood,
      baseQuantity: FoodQuantityDefinition(
        value: 50,
        unit: FoodQuantityUnit.gram,
      ),
      nutrition: nutrition,
      nutritionStatus: NutritionStatus.declared,
      provenance: FoodDataProvenance(
        sourceType: FoodProvenanceSourceType.userInput,
        capturedAt: timestamp,
      ),
      isArchived: false,
      createdAt: timestamp,
      updatedAt: timestamp,
    );
    final examples = [
      (amount: 50.0, quantity: 2.0, total: 100.0, calories: 348.0),
      (amount: 125.0, quantity: 1.0, total: 125.0, calories: 435.0),
      (amount: 1.0, quantity: 82.0, total: 82.0, calories: 285.36),
    ];
    var idByte = 0;
    for (final example in examples) {
      final meal = FoodCatalogMealMapper.map(
        meal: MealData(
          id: '',
          date: '2026-12-28',
          mealType: 'Lunch',
          memo: '',
          items: [
            FoodItem(
              name: catalog.name,
              calories: nutrition.calories!,
              protein: nutrition.protein!,
              fat: nutrition.fat!,
              carbohydrate: nutrition.carbohydrate!,
              amount: example.total,
              baseAmount: 50,
              baseUnit: FoodBaseUnit.g,
              amountMode: FoodAmountMode.physicalAmount,
            ),
          ],
        ),
        catalogSources: [catalog],
        usageSetAmounts: [example.amount],
        usageSetQuantities: [example.quantity],
        usageSetUnits: [FoodQuantityUnit.gram],
        usageSetUsesPackage: [false],
        quantitySemantics: [FoodMealQuantitySemantics.multiplicativeV22],
        localDate: '2026-12-28',
        timestamp: timestamp,
        idGenerator: FoodMealIdGenerator(nextInt: (_) => idByte++ % 256),
      );
      final savedItem = DailyMealV2.fromJson(meal.toJson()).items.single;
      expect(savedItem.usageSetAmount, example.amount);
      expect(savedItem.usageSetQuantity, example.quantity);
      expect(savedItem.quantity.value, example.total);
      expect(savedItem.usageSetUnit, FoodQuantityUnit.gram);
      expect(
        savedItem.nutritionConsumed.calories,
        closeTo(example.calories, 1e-10),
      );
    }
  });

  test('BASE can be pack without an ambiguous package conversion snapshot', () {
    final timestamp = DateTime.utc(2026, 12, 28);
    final item = DailyMealItemSnapshot(
      mealItemId: '22222222-2222-4222-8222-222222222222',
      nameSnapshot: 'Legacy package BASE',
      quantity: FoodQuantityDefinition(value: 2, unit: FoodQuantityUnit.pack),
      nutritionBasisQuantity: FoodQuantityDefinition(
        value: 1,
        unit: FoodQuantityUnit.pack,
      ),
      usageSetAmount: 1,
      usageSetQuantity: 2,
      usageSetUnit: FoodQuantityUnit.pack,
      usageSetUsesPackage: false,
      quantitySemantics: FoodMealQuantitySemantics.multiplicativeV22,
      nutritionPerBase: NutritionSnapshot(calories: 100),
      nutritionConsumed: NutritionSnapshot(calories: 200),
      provenanceSnapshot: FoodDataProvenance(
        sourceType: FoodProvenanceSourceType.userInput,
        capturedAt: timestamp,
      ),
      nutritionStatusSnapshot: NutritionStatus.declared,
      sortOrder: 0,
    );
    expect(
      DailyMealItemSnapshot.fromJson(item.toJson()).quantitySemantics,
      FoodMealQuantitySemantics.multiplicativeV22,
    );
    expect(
      FoodMealUsage.physicalTotal(
        amount: 1,
        quantity: 1,
        selectedUnit: FoodQuantityUnit.pack,
        baseUnit: FoodQuantityUnit.pack,
        usePackage: true,
        packageBaseQuantity: FoodQuantityDefinition(
          value: 2,
          unit: FoodQuantityUnit.pack,
        ),
      ),
      2,
    );
  });

  test(
    'meal snapshot round-trips BASE amount and explicit PACKAGE conversion',
    () {
      final timestamp = DateTime.utc(2026, 12, 28);
      final provenance = FoodDataProvenance(
        sourceType: FoodProvenanceSourceType.userInput,
        capturedAt: timestamp,
      );
      final catalog = FoodCatalogEntry(
        foodId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        name: 'Food',
        category: FoodCatalogCategory.packagedFood,
        baseQuantity: FoodQuantityDefinition(
          value: 10,
          unit: FoodQuantityUnit.gram,
        ),
        packageQuantity: 1,
        packageUnit: FoodQuantityUnit.pack,
        packageBaseQuantity: FoodQuantityDefinition(
          value: 80,
          unit: FoodQuantityUnit.gram,
        ),
        nutrition: NutritionSnapshot(
          calories: 51,
          protein: .6,
          fat: 3,
          carbohydrate: 5.5,
        ),
        nutritionStatus: NutritionStatus.declared,
        provenance: provenance,
        isArchived: false,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
      var randomByte = 0;
      final mapperId = FoodMealIdGenerator(nextInt: (_) => randomByte++ % 256);
      final mapped = FoodCatalogMealMapper.map(
        meal: MealData(
          date: '2026-12-28',
          mealType: '朝食',
          memo: '',
          id: '',
          items: [
            const FoodItem(
              name: 'Food',
              calories: 51,
              protein: .6,
              fat: 3,
              carbohydrate: 5.5,
              amount: 80,
              baseAmount: 10,
              baseUnit: FoodBaseUnit.g,
              amountMode: FoodAmountMode.physicalAmount,
            ),
          ],
        ),
        catalogSources: [catalog],
        usageSetAmounts: [1],
        usageSetQuantities: [1],
        usageSetUnits: [FoodQuantityUnit.pack],
        usageSetUsesPackage: [true],
        packageBaseQuantities: [catalog.packageBaseQuantity],
        quantitySemantics: [FoodMealQuantitySemantics.multiplicativeV22],
        localDate: '2026-12-28',
        timestamp: timestamp,
        idGenerator: mapperId,
      );
      final restored = DailyMealV2.fromJson(mapped.toJson());
      final item = restored.items.single;
      expect(item.quantity.value, 80);
      expect(item.nutritionBasisQuantity?.value, 10);
      expect(item.usageSetUnit, FoodQuantityUnit.pack);
      expect(item.usageSetAmount, 1);
      expect(item.usageSetQuantity, 1);
      expect(item.packageBaseQuantitySnapshot?.value, 80);
      expect(item.nutritionConsumed.calories, 408);
      expect(item.nutritionConsumed.protein, closeTo(4.8, 0.000001));
      expect(item.nutritionConsumed.fat, 24);
      expect(item.nutritionConsumed.carbohydrate, 44);

      final editSources = DailyMealV2Editor.sources(restored);
      expect(editSources.usageSetUnits.single, FoodQuantityUnit.pack);
      expect(editSources.packageBaseQuantities.single?.value, 80);

      final baseMapped = FoodCatalogMealMapper.map(
        meal: MealData(
          date: '2026-12-28',
          mealType: '朝食',
          memo: '',
          id: '',
          items: [
            const FoodItem(
              name: 'Food',
              calories: 51,
              protein: .6,
              fat: 3,
              carbohydrate: 5.5,
              amount: 80,
              baseAmount: 10,
              baseUnit: FoodBaseUnit.g,
              amountMode: FoodAmountMode.physicalAmount,
            ),
          ],
        ),
        catalogSources: [catalog],
        usageSetAmounts: [10],
        usageSetQuantities: [8],
        usageSetUnits: [FoodQuantityUnit.gram],
        usageSetUsesPackage: [false],
        packageBaseQuantities: [catalog.packageBaseQuantity],
        quantitySemantics: [FoodMealQuantitySemantics.multiplicativeV22],
        localDate: '2026-12-28',
        timestamp: timestamp,
        idGenerator: mapperId,
      );
      final baseItem = DailyMealV2.fromJson(baseMapped.toJson()).items.single;
      expect(baseItem.quantity.value, 80);
      expect(baseItem.usageSetAmount, 10);
      expect(baseItem.usageSetQuantity, 8);
      expect(baseItem.usageSetUnit, FoodQuantityUnit.gram);
      expect(baseItem.nutritionConsumed.calories, 408);
      expect(baseItem.nutritionConsumed.protein, closeTo(4.8, 0.000001));
      expect(baseItem.nutritionConsumed.fat, 24);
      expect(baseItem.nutritionConsumed.carbohydrate, 44);
    },
  );

  test(
    'V2.2 usage components persist while legacy snapshots remain unmarked',
    () {
      final timestamp = DateTime.utc(2026, 9, 26);
      final current = DailyMealItemSnapshot(
        mealItemId: '11111111-1111-4111-8111-111111111111',
        nameSnapshot: 'Donut',
        quantity: FoodQuantityDefinition(
          value: 4,
          unit: FoodQuantityUnit.piece,
        ),
        nutritionBasisQuantity: FoodQuantityDefinition(
          value: 8,
          unit: FoodQuantityUnit.piece,
        ),
        usageSetAmount: 1,
        usageSetQuantity: 4,
        usageSetUnit: FoodQuantityUnit.piece,
        usageSetUsesPackage: false,
        quantitySemantics: FoodMealQuantitySemantics.multiplicativeV22,
        nutritionPerBase: NutritionSnapshot(
          calories: 280,
          protein: 23.2,
          fat: 7.2,
          carbohydrate: 31.2,
        ),
        nutritionConsumed: NutritionSnapshot(
          calories: 140,
          protein: 11.6,
          fat: 3.6,
          carbohydrate: 15.6,
        ),
        provenanceSnapshot: FoodDataProvenance(
          sourceType: FoodProvenanceSourceType.userInput,
          capturedAt: timestamp,
        ),
        nutritionStatusSnapshot: NutritionStatus.declared,
        sortOrder: 0,
      );
      final decoded = DailyMealItemSnapshot.fromJson(current.toJson());
      expect(decoded.usageSetAmount, 1);
      expect(decoded.usageSetQuantity, 4);
      expect(decoded.usageSetUnit, FoodQuantityUnit.piece);
      expect(
        decoded.quantitySemantics,
        FoodMealQuantitySemantics.multiplicativeV22,
      );

      final legacyJson = current.toJson()
        ..remove('usageSetAmount')
        ..remove('usageSetQuantity')
        ..remove('usageSetUnit')
        ..remove('usageSetUsesPackage')
        ..remove('quantitySemantics');
      final legacy = DailyMealItemSnapshot.fromJson(legacyJson);
      expect(legacy.quantitySemantics, isNull);
      expect(legacy.nutritionConsumed.calories, 140);
    },
  );

  test('V2.2 edit round trip retains components and calculated nutrition', () {
    final timestamp = DateTime.utc(2026, 9, 26);
    final original = DailyMealV2(
      mealId: '11111111-1111-4111-8111-111111111111',
      localDate: '2026-09-26',
      mealType: DailyMealTypeV2.snack,
      items: [
        DailyMealItemSnapshot(
          mealItemId: '22222222-2222-4222-8222-222222222222',
          nameSnapshot: 'Donut',
          quantity: FoodQuantityDefinition(
            value: 4,
            unit: FoodQuantityUnit.piece,
          ),
          nutritionBasisQuantity: FoodQuantityDefinition(
            value: 8,
            unit: FoodQuantityUnit.piece,
          ),
          usageSetAmount: 1,
          usageSetQuantity: 4,
          usageSetUnit: FoodQuantityUnit.piece,
          usageSetUsesPackage: false,
          quantitySemantics: FoodMealQuantitySemantics.multiplicativeV22,
          nutritionPerBase: NutritionSnapshot(
            calories: 280,
            protein: 23.2,
            fat: 7.2,
            carbohydrate: 31.2,
          ),
          nutritionConsumed: NutritionSnapshot(
            calories: 140,
            protein: 11.6,
            fat: 3.6,
            carbohydrate: 15.6,
          ),
          provenanceSnapshot: FoodDataProvenance(
            sourceType: FoodProvenanceSourceType.userInput,
            capturedAt: timestamp,
          ),
          nutritionStatusSnapshot: NutritionStatus.declared,
          sortOrder: 0,
        ),
      ],
      createdAt: timestamp,
      updatedAt: timestamp,
    );
    final data = DailyMealV2Editor.mealData(original);
    final sources = DailyMealV2Editor.sources(original);
    expect(data.items.single.totalCalories, 140);
    expect(sources.usageSetAmounts.single, 1);
    expect(sources.usageSetQuantities.single, 4);
    expect(sources.usageSetUnits.single, FoodQuantityUnit.piece);

    final saved = DailyMealV2Editor.update(
      original: original,
      data: MealData(
        id: data.id,
        date: data.date,
        mealType: data.mealType,
        memo: data.memo,
        items: [
          const FoodItem(
            name: 'Donut',
            calories: 280,
            protein: 23.2,
            fat: 7.2,
            carbohydrate: 31.2,
            amount: 4,
            baseAmount: 8,
            baseUnit: FoodBaseUnit.g,
            amountMode: FoodAmountMode.physicalAmount,
          ),
        ],
      ),
      sources: sources,
      timestamp: timestamp.add(const Duration(minutes: 1)),
    );
    final item = saved.items.single;
    expect(item.usageSetAmount, 1);
    expect(item.usageSetQuantity, 4);
    expect(item.quantitySemantics, FoodMealQuantitySemantics.multiplicativeV22);
    expect(item.usageSetUnit, FoodQuantityUnit.piece);
    expect(item.usageSetUsesPackage, false);
    expect(item.quantity.value, 4);
    expect(item.nutritionConsumed.calories, 140);
  });
}

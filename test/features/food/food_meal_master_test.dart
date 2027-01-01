import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/daily_meal_v2_models.dart';
import 'package:or_app/features/food/models/food_meal_master_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/models/recipe_models_v2.dart';
import 'package:or_app/features/food/food_catalog_page.dart';
import 'package:or_app/features/food/food_meal_master_page.dart';
import 'package:or_app/features/food/repository/indexed_db_food_catalog_repository.dart';
import 'package:or_app/features/food/repository/indexed_db_food_meal_master_repository.dart';
import 'package:or_app/features/food/repository/indexed_db_food_recipe_repository.dart';
import 'package:or_app/features/food/services/food_meal_master_expander.dart';
import 'package:or_app/features/food/services/food_catalog_meal_mapper.dart';
import 'package:or_app/features/food/repository/food_meal_id_generator.dart';
import 'package:or_app/features/food/widgets/food_input_form.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  final timestamp = DateTime.utc(2026, 9, 1);

  tearDown(AppRepositoryRegistry.resetForTesting);

  test(
    'Meal Master repository preserves identity, order, edits, and archive',
    () async {
      final database = FakeIndexedDbDatabase();
      final repository = IndexedDbFoodMealMasterRepository(
        database,
        now: () => timestamp.add(const Duration(hours: 1)),
      );
      final meal = _meal(timestamp);
      await repository.create(meal);

      final stored = await repository.readById(_mealId);
      expect(stored!.components.map((value) => value.sortOrder), [0, 1]);
      expect(stored.components.first.foodReferenceId, _foodId);
      expect(stored.components.last.recipeReferenceId, _recipeId);

      await repository.update(
        FoodMealMaster.fromJson({...meal.toJson(), 'name': '朝食定番 EDIT'}),
      );
      expect((await repository.readById(_mealId))!.name, '朝食定番 EDIT');

      await repository.archive(_mealId);
      expect((await repository.readById(_mealId))!.isArchived, isTrue);
      expect(
        await database.findAll(IndexedDbStoreNames.foodMealMasterRecords),
        hasLength(1),
      );
    },
  );

  test(
    'mixed Meal expands in order with stable references and native units',
    () async {
      final database = FakeIndexedDbDatabase();
      final foods = IndexedDbFoodCatalogRepository(database);
      final recipes = IndexedDbFoodRecipeRepository(
        database,
        now: () => timestamp.add(const Duration(hours: 1)),
      );
      await foods.create(_food(timestamp));
      await recipes.create(_recipe(timestamp));

      final result = await FoodMealMasterExpander(
        foods: foods,
        recipes: recipes,
      ).expand(_meal(timestamp));

      expect(result.items.map((value) => value.name), ['ゆで卵', '朝食レシピ']);
      expect(result.foodSources.first!.foodId, _foodId);
      expect(result.recipeSources.last!.recipeId, _recipeId);
      expect(result.quantityUnits, [
        FoodQuantityUnit.piece,
        FoodQuantityUnit.serving,
      ]);
      expect(result.items.first.multiplier, 2);
      expect(result.items.last.multiplier, 0.5);

      var nextByte = 0;
      final formal = FoodCatalogMealMapper.map(
        meal: MealData(
          id: 'draft',
          date: '2026-09-01',
          mealType: 'Breakfast',
          items: result.items,
          memo: '',
        ),
        catalogSources: result.foodSources,
        recipeSources: result.recipeSources,
        quantityUnits: result.quantityUnits,
        localDate: '2026-09-01',
        timestamp: timestamp,
        idGenerator: FoodMealIdGenerator(nextInt: (_) => nextByte++ % 256),
      );
      expect(formal.items, hasLength(2));
      expect(formal.items.first.foodReferenceId, _foodId);
      expect(formal.items.first.recipeReferenceId, isNull);
      expect(formal.items.first.quantity.toJson(), {
        'value': 2.0,
        'unit': 'piece',
        'basisValue': null,
        'basisUnit': null,
      });
      expect(formal.items.last.recipeReferenceId, _recipeId);
      expect(formal.items.last.foodReferenceId, isNull);
      expect(formal.items.last.quantity.unit, FoodQuantityUnit.serving);
      expect(formal.items.last.quantity.value, 0.5);
    },
  );

  test('broken or archived component blocks the entire expansion', () async {
    final database = FakeIndexedDbDatabase();
    final foods = IndexedDbFoodCatalogRepository(database);
    final recipes = IndexedDbFoodRecipeRepository(
      database,
      now: () => timestamp.add(const Duration(hours: 1)),
    );
    await foods.create(_food(timestamp));
    await recipes.create(_recipe(timestamp));
    await recipes.archive(_recipeId);

    expect(
      () => FoodMealMasterExpander(
        foods: foods,
        recipes: recipes,
      ).expand(_meal(timestamp)),
      throwsA(
        isA<FoodMealMasterExpansionException>().having(
          (error) => error.componentLabel,
          'component',
          contains('RECIPE $_recipeId'),
        ),
      ),
    );
  });

  test('legacy recipe yield and customized physical units scale once', () {
    final source = FoodRecipeDefinition.fromJson({
      ..._recipe(timestamp).toJson(),
      'yieldQuantity': FoodQuantityDefinition(
        value: 400,
        unit: FoodQuantityUnit.gram,
      ).toJson(),
      'servingCount': 4,
    });
    final quantity = FoodQuantityDefinition(
      value: 200,
      unit: FoodQuantityUnit.gram,
    );
    final effective = FoodMealMasterExpander.effectiveIngredients(
      source,
      quantity,
    );
    expect(effective.single.quantity.value, 0.5);
    final contents = FoodMealMasterExpander.recipeContents(
      source,
      quantity,
      effective,
    );
    final component = FoodMealMasterComponent(
      componentId: _component2Id,
      componentType: FoodMealMasterComponentType.recipe,
      recipeReferenceId: _recipeId,
      quantity: quantity,
      sortOrder: 0,
      recipeContents: contents,
    );
    final item = FoodMealMasterExpander.expandComponent(
      component,
      food: null,
      recipe: null,
      index: 0,
    );
    expect(item.totalCalories, 40);
    expect(
      FoodMealMasterExpander.effectiveIngredients(contents, quantity).single,
      same(effective.single),
    );
    expect(
      FoodMealMasterComponent.fromJson(component.toJson()).toJson(),
      component.toJson(),
    );

    final incomplete = RecipeIngredientV2.fromJson({
      ...effective.single.toJson(),
      'nutritionSnapshot': NutritionSnapshot(calories: 40).toJson(),
    });
    expect(
      () => FoodMealMasterExpander.expandComponent(
        FoodMealMasterComponent.fromJson({
          ...component.toJson(),
          'recipeContentsV1': FoodMealMasterExpander.recipeContents(
            source,
            quantity,
            [incomplete],
          ).toJson(),
        }),
        food: null,
        recipe: null,
        index: 0,
      ),
      throwsA(isA<FoodMealMasterExpansionException>()),
    );
  });

  testWidgets('Food Entry MEAL selection expands every component', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    database.seed(
      IndexedDbStoreNames.foodCatalogRecords,
      _foodId,
      _food(timestamp).toJson(),
    );
    database.seed(
      IndexedDbStoreNames.foodRecipeRecords,
      _recipeId,
      _recipe(timestamp).toJson(),
    );
    database.seed(
      IndexedDbStoreNames.foodMealMasterRecords,
      _mealId,
      _meal(timestamp).toJson(),
    );
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FoodInputForm(onSave: (_) async => true),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('food-entry-tab-databaseMeal')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('food-entry-inline-meal-$_mealId')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('food-db-quantity-confirmation')),
      findsNothing,
    );
    expect(find.text('ゆで卵'), findsOneWidget);
    expect(find.text('朝食レシピ'), findsOneWidget);
  });

  testWidgets('Meal with a packaged piece food saves its expanded items', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    final egg = FoodCatalogEntry.fromJson({
      ..._food(timestamp).toJson(),
      'packageQuantity': 10,
      'packageUnit': 'piece',
    });
    database.seed(
      IndexedDbStoreNames.foodCatalogRecords,
      _foodId,
      egg.toJson(),
    );
    database.seed(
      IndexedDbStoreNames.foodRecipeRecords,
      _recipeId,
      _recipe(timestamp).toJson(),
    );
    database.seed(
      IndexedDbStoreNames.foodMealMasterRecords,
      _mealId,
      _meal(timestamp).toJson(),
    );
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    tester.view.physicalSize = const Size(390, 1350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    DailyMealV2? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FoodInputForm(
              onSave: (_) async => false,
              onSaveWithSources: (meal, sources) async {
                final formal = FoodCatalogMealMapper.map(
                  meal: meal,
                  catalogSources: sources.catalogSources,
                  recipeSources: sources.recipeSources,
                  recipeInstanceSnapshots: sources.recipeInstanceSnapshots,
                  quantityUnits: sources.quantityUnits,
                  usageSetAmounts: sources.usageSetAmounts,
                  usageSetQuantities: sources.usageSetQuantities,
                  usageSetUnits: sources.usageSetUnits,
                  usageSetUsesPackage: sources.usageSetUsesPackage,
                  packageBaseQuantities: sources.packageBaseQuantities,
                  quantitySemantics: sources.quantitySemantics,
                  localDate: meal.date,
                  timestamp: timestamp,
                  idGenerator: FoodMealIdGenerator(),
                );
                await AppRepositoryRegistry.container.dailyMealsV2.create(
                  formal,
                );
                saved = await AppRepositoryRegistry.container.dailyMealsV2
                    .readById(formal.mealId);
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('food-entry-tab-databaseMeal')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('food-entry-inline-meal-$_mealId')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE MEAL'));
    await tester.tap(find.text('SAVE MEAL'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(saved?.items.map((item) => item.nameSnapshot), [
      'ゆで卵',
      '朝食レシピ',
    ]);
    expect(saved!.items.first.quantity.value, 2);
    expect(saved!.items.first.packageBaseQuantitySnapshot, isNull);
  });

  testWidgets('manage a meal through the database and preserve its identity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = FakeIndexedDbDatabase();
    final foods = IndexedDbFoodCatalogRepository(database);
    final recipes = IndexedDbFoodRecipeRepository(database);
    final meals = IndexedDbFoodMealMasterRepository(database);
    await foods.create(_food(timestamp));
    await recipes.create(_recipe(timestamp));

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> quantity(String value) async {
      await tester.enterText(key('meal-master-component-quantity'), value);
      await tap(find.text('APPLY'));
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogPage(
          repository: foods,
          recipeRepository: recipes,
          mealRepository: meals,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(find.text('MEAL'));
    await tap(key('food-catalog-add'));
    await tester.enterText(key('meal-master-name'), 'Fixture Meal');

    await tap(key('meal-master-add-component'));
    expect(find.text('MEAL'), findsNothing);
    await tap(find.text(_food(timestamp).name));
    await quantity('2.5');

    await tap(key('meal-master-add-component'));
    await tap(find.text('RECIPE'));
    await tap(find.text(_recipe(timestamp).name));
    await quantity('0.5');

    expect(find.text('MEAL ITEMS (2)'), findsOneWidget);
    expect(find.text('240 kcal  P 22.8 g  F 18.6 g  C 0.6 g'), findsOneWidget);
    await tap(key('meal-master-save'));
    final initial = (await meals.list()).single;
    expect(initial.components.map((item) => item.quantity.value), [2.5, 0.5]);

    await tap(key('food-meal-master-${initial.mealMasterId}'));
    await tester.enterText(key('meal-master-name'), 'Updated Fixture Meal');
    await tap(key('meal-master-component-0'));
    await quantity('3.25');
    await tap(
      find.descendant(
        of: find.byKey(ValueKey(initial.components.first.componentId)),
        matching: find.byTooltip('MOVE DOWN'),
      ),
    );
    await tap(key('meal-master-save'));

    final updated = (await meals.list()).single;
    expect(updated.mealMasterId, initial.mealMasterId);
    expect(updated.createdAt, initial.createdAt);
    expect(updated.name, 'Updated Fixture Meal');
    expect(
      updated.components.map((item) => item.componentId),
      initial.components.reversed.map((item) => item.componentId),
    );
    expect(updated.components.map((item) => item.quantity.value), [0.5, 3.25]);

    await tap(key('food-meal-master-${initial.mealMasterId}'));
    await tap(key('meal-master-archive'));
    await tap(find.text('CANCEL'));
    expect((await meals.readById(initial.mealMasterId))!.isArchived, isFalse);
    await tap(key('meal-master-archive'));
    await tap(find.text('DELETE'));
    expect((await meals.readById(initial.mealMasterId))!.isArchived, isTrue);
    expect(find.text('MEAL NOT FOUND'), findsOneWidget);
    expect(
      (await foods.readById(_foodId))!.toJson(),
      _food(timestamp).toJson(),
    );
    expect(
      (await recipes.readById(_recipeId))!.toJson(),
      _recipe(timestamp).toJson(),
    );
  });

  testWidgets('customize a grouped recipe during create and reopen it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = FakeIndexedDbDatabase();
    final foods = IndexedDbFoodCatalogRepository(database);
    final recipes = IndexedDbFoodRecipeRepository(database);
    final meals = IndexedDbFoodMealMasterRepository(database);
    await foods.create(_food(timestamp));
    await recipes.create(_recipe(timestamp));
    final originalRecipe = (await recipes.readById(_recipeId))!.toJson();

    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> amount(String value) async {
      await tester.enterText(key('meal-master-component-quantity'), value);
      await tap(find.text('APPLY').last);
    }

    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => PresentationCapabilities(
          decorativeEffects: false,
          staticAppBar: true,
          child: child!,
        ),
        home: FoodCatalogPage(
          repository: foods,
          recipeRepository: recipes,
          mealRepository: meals,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(find.text('MEAL'));
    await tap(key('food-catalog-add'));
    await tester.enterText(key('meal-master-name'), 'Custom fixture');
    await tap(key('meal-master-add-component'));
    await tap(find.text('RECIPE'));
    await tap(find.text(_recipe(timestamp).name));
    await amount('2');
    await tap(key('meal-master-component-0'));
    expect(find.text('2 piece'), findsOneWidget);
    await tap(find.text('RECIPE QUANTITY / 2 serving'));
    await amount('0');
    expect(key('meal-master-component-quantity'), findsOneWidget);
    await tap(find.text('CANCEL').last);
    await tap(find.byTooltip('REMOVE ゆで卵'));
    await tap(find.text('APPLY'));
    expect(find.text('ADD AT LEAST ONE INGREDIENT'), findsOneWidget);
    await tap(find.text('CANCEL'));

    await tap(key('meal-master-component-0'));
    expect(find.text('2 piece'), findsOneWidget);
    await tap(find.byTooltip('EDIT ゆで卵 QUANTITY'));
    await amount('2.5');
    await tap(find.text('ADD INGREDIENT'));
    await tap(find.text(_food(timestamp).name).last);
    await amount('0.5');
    await tap(find.text('RECIPE QUANTITY / 2 serving'));
    await amount('4');
    expect(find.text('5 piece'), findsOneWidget);
    expect(find.text('1 piece'), findsOneWidget);
    await tap(find.text('APPLY'));
    expect(await meals.list(), isEmpty);
    database.failNextPutForStore = IndexedDbStoreNames.foodMealMasterRecords;
    await tap(key('meal-master-save'));
    expect(find.text('MEAL SAVE FAILED'), findsOneWidget);
    expect(await meals.list(), isEmpty);
    expect(find.textContaining('CUSTOMIZED'), findsOneWidget);
    await tap(key('meal-master-save'));

    final meal = (await meals.list()).single;
    final component = meal.components.single;
    final contents = component.recipeContents!;
    expect(component.recipeReferenceId, _recipeId);
    expect(contents.ingredients.first.ingredientId, _ingredientId);
    expect(contents.ingredients.map((i) => i.quantity.value), [5, 1]);
    expect(contents.nutrition.calories, 480);
    expect(contents.nutrition.protein, closeTo(45.6, 1e-9));
    expect((await recipes.readById(_recipeId))!.toJson(), originalRecipe);
    expect(
      (await foods.readById(_foodId))!.toJson(),
      _food(timestamp).toJson(),
    );

    final roundTrip = FoodMealMaster.fromJson(meal.toJson());
    expect(roundTrip.toJson(), meal.toJson());
    final expanded = await FoodMealMasterExpander(
      foods: foods,
      recipes: recipes,
    ).expand(roundTrip);
    expect(expanded.items.single.totalCalories, 480);
    final formal = FoodCatalogMealMapper.map(
      meal: MealData(
        id: 'draft',
        date: '2026-09-01',
        mealType: 'Breakfast',
        items: expanded.items,
        memo: '',
      ),
      catalogSources: expanded.foodSources,
      recipeSources: expanded.recipeSources,
      recipeInstanceSnapshots: expanded.recipeInstanceSnapshots,
      quantityUnits: expanded.quantityUnits,
      localDate: '2026-09-01',
      timestamp: timestamp,
      idGenerator: FoodMealIdGenerator(),
    );
    expect(
      formal.items.single.recipeInstanceSnapshot!.toJson(),
      contents.toJson(),
    );
    expect(formal.items.single.nutritionConsumed.calories, 480);
    expect(formal.items.single.quantity.value, 4);
    await tap(key('food-meal-master-${meal.mealMasterId}'));
    await tap(key('meal-master-component-0'));
    expect(find.text('5 piece'), findsOneWidget);
    expect(find.text('1 piece'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 375.0, 390.0, 430.0, 900.0, 1280.0]) {
    testWidgets('MEAL list and editor have no overflow at ${width.toInt()}px', (
      tester,
    ) async {
      final database = FakeIndexedDbDatabase();
      database.seed(
        IndexedDbStoreNames.foodCatalogRecords,
        _foodId,
        _food(timestamp).toJson(),
      );
      database.seed(
        IndexedDbStoreNames.foodRecipeRecords,
        _recipeId,
        _recipe(timestamp).toJson(),
      );
      database.seed(
        IndexedDbStoreNames.foodMealMasterRecords,
        _mealId,
        _meal(timestamp).toJson(),
      );
      final foods = IndexedDbFoodCatalogRepository(database);
      final recipes = IndexedDbFoodRecipeRepository(database);
      final meals = IndexedDbFoodMealMasterRepository(database);
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogPage(
            repository: foods,
            recipeRepository: recipes,
            mealRepository: meals,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (width == 320) {
        expect(tester.getSize(find.text('RECIPE')).height, lessThan(30));
      }
      await tester.tap(find.text('MEAL'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('朝食定番'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: FoodMealMasterEditorPage(
            repository: meals,
            catalogRepository: foods,
            recipeRepository: recipes,
            initialMeal: _meal(timestamp),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      if (width <= 390) {
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => PresentationCapabilities(
              decorativeEffects: false,
              staticAppBar: true,
              child: child!,
            ),
            home: FoodCatalogPage(
              repository: foods,
              recipeRepository: recipes,
              mealRepository: meals,
              selectionMode: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('SELECT MASTER'), findsOneWidget);
        expect(tester.getSize(find.text('RECIPE')).height, lessThan(30));
        expect(tester.takeException(), isNull);
      }
    });
  }
}

FoodMealMaster _meal(DateTime timestamp) => FoodMealMaster(
  mealMasterId: _mealId,
  name: '朝食定番',
  components: [
    FoodMealMasterComponent(
      componentId: _component1Id,
      componentType: FoodMealMasterComponentType.food,
      foodReferenceId: _foodId,
      quantity: FoodQuantityDefinition(value: 2, unit: FoodQuantityUnit.piece),
      sortOrder: 0,
    ),
    FoodMealMasterComponent(
      componentId: _component2Id,
      componentType: FoodMealMasterComponentType.recipe,
      recipeReferenceId: _recipeId,
      quantity: FoodQuantityDefinition(
        value: 0.5,
        unit: FoodQuantityUnit.serving,
      ),
      sortOrder: 1,
    ),
  ],
  isArchived: false,
  createdAt: timestamp,
  updatedAt: timestamp,
);

FoodCatalogEntry _food(DateTime timestamp) => FoodCatalogEntry(
  foodId: _foodId,
  name: 'ゆで卵',
  category: FoodCatalogCategory.ingredient,
  baseQuantity: FoodQuantityDefinition(value: 1, unit: FoodQuantityUnit.piece),
  nutrition: NutritionSnapshot(
    calories: 80,
    protein: 7.6,
    fat: 6.2,
    carbohydrate: 0.2,
  ),
  nutritionStatus: NutritionStatus.declared,
  provenance: FoodDataProvenance(
    sourceType: FoodProvenanceSourceType.userInput,
    capturedAt: timestamp,
  ),
  isArchived: false,
  createdAt: timestamp,
  updatedAt: timestamp,
);

FoodRecipeDefinition _recipe(DateTime timestamp) => FoodRecipeDefinition(
  recipeId: _recipeId,
  name: '朝食レシピ',
  ingredients: [
    RecipeIngredientV2(
      ingredientId: _ingredientId,
      foodReferenceId: _foodId,
      nameSnapshot: 'ゆで卵',
      quantity: FoodQuantityDefinition(value: 1, unit: FoodQuantityUnit.piece),
      nutritionSnapshot: _food(timestamp).nutrition,
      nutritionStatus: NutritionStatus.declared,
      provenanceSnapshot: _food(timestamp).provenance,
      sortOrder: 0,
    ),
  ],
  yieldQuantity: FoodQuantityDefinition(
    value: 1,
    unit: FoodQuantityUnit.serving,
  ),
  servingCount: 1,
  nutrition: _food(timestamp).nutrition,
  nutritionStatus: NutritionStatus.calculated,
  provenance: FoodDataProvenance(
    sourceType: FoodProvenanceSourceType.recipeCalculation,
    capturedAt: timestamp,
  ),
  isArchived: false,
  createdAt: timestamp,
  updatedAt: timestamp,
);

const _mealId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _component1Id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _component2Id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _foodId = '11111111-1111-4111-8111-111111111111';
const _recipeId = '22222222-2222-4222-8222-222222222222';
const _ingredientId = '33333333-3333-4333-8333-333333333333';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/models/food_item.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/food/data/beta_meal_templates.dart';
import 'package:or_app/features/food/food_edit_page.dart';
import 'package:or_app/features/food/food_entry_page.dart';
import 'package:or_app/features/food/food_catalog_page.dart';
import 'package:or_app/features/food/food_history_page.dart';
import 'package:or_app/features/food/food_page.dart';
import 'package:or_app/features/food/models/persisted_food_record.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/services/beta_meal_template_resolver.dart';
import 'package:or_app/features/food/services/food_input_capture_gateway.dart';
import 'package:or_app/features/food/widgets/food_input_form.dart';
import 'package:or_app/features/operation_date/models/operation_state.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  group('Food base unit and amount calculation', () {
    test(
      'calculates gram and milliliter quantities without early rounding',
      () {
        final chicken = _measuredItem(
          baseAmount: 100,
          amount: 250,
          calories: 165,
          protein: 31,
          fat: 3.6,
          carbohydrate: 0,
        );
        expect(chicken.multiplier, 2.5);
        expect(chicken.totalCalories, 412.5);
        expect(chicken.totalProtein, 77.5);
        expect(chicken.totalFat, 9);
        expect(chicken.totalCarbohydrate, 0);

        expect(_measuredItem(baseAmount: 100, amount: 100).multiplier, 1);
        expect(_measuredItem(baseAmount: 100, amount: 90).multiplier, 0.9);
        expect(_measuredItem(baseAmount: 1, amount: 250).multiplier, 250);
        expect(
          _measuredItem(
            baseAmount: 100,
            amount: 750,
            unit: FoodBaseUnit.ml,
          ).multiplier,
          7.5,
        );
        expect(
          _measuredItem(
            baseAmount: 1,
            amount: 750,
            unit: FoodBaseUnit.ml,
          ).multiplier,
          750,
        );
        expect(
          _measuredItem(baseAmount: 2.5, amount: 7.25).multiplier,
          closeTo(2.9, 1e-12),
        );
      },
    );

    test('keeps legacy serving quantity semantics', () {
      final legacy = FoodItem(
        name: 'Legacy',
        calories: 100,
        protein: 10,
        fat: 2,
        carbohydrate: 20,
        quantity: 3,
      );

      expect(legacy.hasMeasuredAmount, isFalse);
      expect(legacy.multiplier, 3);
      expect(legacy.totalCalories, 300);
      expect(legacy.totalProtein, 30);
      expect(legacy.toJson().containsKey('amount'), isFalse);
    });

    test('uses explicit base multiplier without dividing by base amount', () {
      final one = _multiplierItem(baseAmount: 100, amount: 1);
      final twoPointFive = _multiplierItem(
        baseAmount: 100,
        amount: 2.5,
        calories: 165,
        protein: 31,
        fat: 3.6,
        carbohydrate: 0,
      );
      final pointOne = _multiplierItem(baseAmount: 100, amount: 0.1);
      final thousand = _multiplierItem(baseAmount: 1, amount: 1000);
      final milliliters = _multiplierItem(
        baseAmount: 100,
        amount: 7.5,
        unit: FoodBaseUnit.ml,
      );

      expect(one.multiplier, 1);
      expect(one.totalCalories, 100);
      expect(twoPointFive.multiplier, 2.5);
      expect(twoPointFive.totalCalories, 412.5);
      expect(twoPointFive.totalProtein, 77.5);
      expect(twoPointFive.totalFat, 9);
      expect(twoPointFive.physicalAmount, 250);
      expect(pointOne.totalCalories, 10);
      expect(pointOne.physicalAmount, 10);
      expect(thousand.totalCalories, 100000);
      expect(thousand.physicalAmount, 1000);
      expect(milliliters.totalCalories, 750);
      expect(milliliters.physicalAmount, 750);
    });

    test('missing amountMode keeps deployed physical amount behavior', () {
      final deployed = FoodItem.fromJson({
        'name': 'Deployed',
        'calories': 165,
        'protein': 31,
        'fat': 3.6,
        'carbohydrate': 0,
        'quantity': 1,
        'amount': 250,
        'baseAmount': 100,
        'baseUnit': 'g',
        'calculatedCalories': 412.5,
        'calculatedProtein': 77.5,
        'calculatedFat': 9,
        'calculatedCarbohydrate': 0,
      });

      expect(deployed.amountMode, isNull);
      expect(deployed.effectiveAmountMode, FoodAmountMode.physicalAmount);
      expect(deployed.multiplier, 2.5);
      expect(deployed.physicalAmount, 250);
      expect(deployed.toJson().containsKey('amountMode'), isFalse);
    });

    test('rejects invalid measurement and nutrition values', () {
      FoodItem create({
        double amount = 100,
        double baseAmount = 100,
        double calories = 100,
      }) {
        return FoodItem.fromJson({
          'name': 'Food',
          'calories': calories,
          'protein': 1,
          'fat': 1,
          'carbohydrate': 1,
          'quantity': 1,
          'amount': amount,
          'baseAmount': baseAmount,
          'baseUnit': 'g',
        });
      }

      expect(() => create(amount: 0), throwsFormatException);
      expect(() => create(amount: -1), throwsFormatException);
      expect(() => create(amount: double.nan), throwsFormatException);
      expect(() => create(amount: double.infinity), throwsFormatException);
      expect(() => create(baseAmount: 0), throwsFormatException);
      expect(() => create(baseAmount: -1), throwsFormatException);
      expect(() => create(baseAmount: double.nan), throwsFormatException);
      expect(() => create(baseAmount: double.infinity), throwsFormatException);
      expect(() => create(calories: -1), throwsFormatException);
      expect(() => create(calories: double.infinity), throwsFormatException);
      expect(
        () => FoodItem.fromJson({
          'name': 'Partial',
          'calories': 1,
          'protein': 1,
          'fat': 1,
          'carbohydrate': 1,
          'quantity': 1,
          'amount': 100,
        }),
        throwsFormatException,
      );
    });

    test('round trips amount mode and decodes old JSON unchanged', () {
      final measured = _measuredItem(baseAmount: 100, amount: 250);
      final measuredJson = measured.toJson();
      expect(measuredJson['calculatedCalories'], 250);
      expect(measuredJson['calculatedProtein'], 25);
      expect(FoodItem.fromJson(measuredJson), measured);
      expect(
        () => FoodItem.fromJson({...measuredJson, 'calculatedCalories': 999}),
        throwsFormatException,
      );

      final multiplier = _multiplierItem(baseAmount: 100, amount: 2.5);
      final multiplierJson = multiplier.toJson();
      expect(multiplierJson['amountMode'], 'baseMultiplier');
      expect(multiplierJson['calculatedCalories'], 250);
      expect(FoodItem.fromJson(multiplierJson), multiplier);

      final oldJson = <String, dynamic>{
        'name': 'Legacy',
        'calories': 123,
        'protein': 4,
        'fat': 5,
        'carbohydrate': 6,
        'quantity': 2,
      };
      final old = FoodItem.fromJson(oldJson);
      expect(old.hasMeasuredAmount, isFalse);
      expect(old.totalCalories, 246);
      expect(old.toJson(), oldJson);
    });

    test('Meal totals combine independent measured and legacy items', () {
      final meal = MealData(
        date: '2026-07-27',
        mealType: 'Lunch',
        items: [
          _measuredItem(baseAmount: 100, amount: 250, calories: 165),
          FoodItem(
            name: 'Legacy',
            calories: 50,
            protein: 2,
            fat: 1,
            carbohydrate: 5,
            quantity: 2,
          ),
        ],
        memo: '',
        id: 'mixed',
      );

      expect(meal.calories, 512.5);
    });

    test('Meal totals combine multiplier, physical, and legacy items', () {
      final meal = MealData(
        date: '2026-07-27',
        mealType: 'Lunch',
        items: [
          _multiplierItem(baseAmount: 100, amount: 2.5, calories: 100),
          _measuredItem(baseAmount: 100, amount: 50, calories: 100),
          const FoodItem(
            name: 'Legacy',
            calories: 100,
            protein: 0,
            fat: 0,
            carbohydrate: 0,
            quantity: 2,
          ),
        ],
        memo: '',
        id: 'all-contracts',
      );

      expect(meal.calories, 500);
    });

    test('g beta templates retain base and amount snapshot fields', () {
      final dinner = betaMealTemplates.singleWhere(
        (template) => template.id == 'beta-dinner',
      );
      final resolution = BetaMealTemplateResolver.resolve(dinner);
      final rice = resolution.items.singleWhere((item) => item.name == '白米');

      expect(rice.baseAmount, 100);
      expect(rice.amount, 1.6);
      expect(rice.baseUnit, FoodBaseUnit.g);
      expect(rice.amountMode, FoodAmountMode.baseMultiplier);
      expect(rice.physicalAmount, 160);
      expect(rice.totalCalories, closeTo(249.6, 1e-12));
      expect(rice.name, isNot(contains('160')));
    });

    test('normalizes measured beta template nutrition to 100 units', () {
      final lunch = betaMealTemplates.singleWhere(
        (template) => template.id == 'beta-lunch',
      );
      final resolution = BetaMealTemplateResolver.resolve(lunch);
      final tenGramItem = resolution.items.singleWhere(
        (item) => item.amount == 0.1 && item.baseUnit == FoodBaseUnit.g,
      );
      final dinner = betaMealTemplates.singleWhere(
        (template) => template.id == 'beta-dinner',
      );
      final twoHundredGramItem = BetaMealTemplateResolver.resolve(dinner).items
          .singleWhere(
            (item) => item.amount == 2 && item.baseUnit == FoodBaseUnit.g,
          );

      expect(tenGramItem.baseAmount, 100);
      expect(tenGramItem.amount, 0.1);
      expect(tenGramItem.amountMode, FoodAmountMode.baseMultiplier);
      expect(tenGramItem.physicalAmount, 10);
      expect(tenGramItem.calories, closeTo(258, 1e-12));
      expect(tenGramItem.protein, closeTo(14, 1e-12));
      expect(tenGramItem.fat, closeTo(11, 1e-12));
      expect(tenGramItem.carbohydrate, closeTo(27, 1e-12));
      expect(tenGramItem.totalCalories, closeTo(25.8, 1e-12));
      expect(tenGramItem.totalProtein, closeTo(1.4, 1e-12));
      expect(tenGramItem.totalFat, closeTo(1.1, 1e-12));
      expect(tenGramItem.totalCarbohydrate, closeTo(2.7, 1e-12));
      expect(tenGramItem.quantity, 1);
      expect(twoHundredGramItem.physicalAmount, 200);
      expect(twoHundredGramItem.amountMode, FoodAmountMode.baseMultiplier);
    });
  });

  group('Food quantity entry UI', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('blocks repeated save submissions while save is pending', (
      tester,
    ) async {
      final completion = Completer<bool>();
      var saveCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                onSave: (_) {
                  saveCount++;
                  return completion.future;
                },
              ),
            ),
          ),
        ),
      );

      await tester.enterText(_field('Food Name'), 'Pending Meal');
      await tester.enterText(_field('Calories'), '100');
      await tester.enterText(_field('Protein'), '10');
      await tester.enterText(_field('Fat'), '5');
      await tester.enterText(_field('Carbohydrate'), '20');
      await tester.pump();

      final button = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.text('SAVE MEAL'),
          matching: find.byType(ElevatedButton),
        ),
      );
      button.onPressed!();
      button.onPressed!();
      await tester.pump();
      expect(saveCount, 1);

      completion.complete(true);
      await tester.pump();
    });

    testWidgets('food entry exposes aligned master fields and OCR apply flow', (
      tester,
    ) async {
      var saveCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                captureGateway: _NutritionGateway(),
                onSave: (_) async {
                  saveCount++;
                  return true;
                },
              ),
            ),
          ),
        ),
      );

      for (final label in [
        'NAME',
        'BRAND',
        'CATEGORY',
        'BARCODE / JAN',
        'PACKAGE QUANTITY',
        'PACKAGE UNIT',
        'NUTRITION BASIS',
        'UNIT',
        'CALORIES',
        'PROTEIN',
        'FAT',
        'CARBOHYDRATE',
        'MEMO',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byKey(const ValueKey('food-entry-ocr')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('food-entry-ocr')));
      await tester.tap(find.byKey(const ValueKey('food-entry-ocr')));
      await tester.pumpAndSettle();
      expect(find.text('OCR PREVIEW'), findsOneWidget);
      expect(_controllerText(tester, 'Calories'), isEmpty);
      expect(saveCount, 0);

      await tester.tap(find.text('APPLY'));
      await tester.pumpAndSettle();
      expect(_controllerText(tester, 'NUTRITION BASIS'), '100');
      expect(_controllerText(tester, 'Calories'), '154');
      expect(_controllerText(tester, 'Protein'), '1.9');
      expect(_controllerText(tester, 'Fat'), '5.5');
      expect(_controllerText(tester, 'Carbohydrate'), '24.2');
      expect(saveCount, 0);
    });

    testWidgets('package unit syncs only the untouched nutrition basis', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      await tester.enterText(_field('PACKAGE QUANTITY'), '500');
      final packageUnit = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageUnit);
      await tester.tap(packageUnit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pump();
      expect(_controllerText(tester, 'NUTRITION BASIS'), '500');

      await tester.enterText(_field('NUTRITION BASIS'), '100');
      await tester.enterText(_field('PACKAGE QUANTITY'), '600');
      await tester.pump();
      expect(_controllerText(tester, 'NUTRITION BASIS'), '100');
    });

    testWidgets('catalog selection prefills aligned master fields', (
      tester,
    ) async {
      final database = FakeIndexedDbDatabase();
      final controller = AppInitializationController()..markReady();
      AppRepositoryRegistry.beginStartup(controller: controller);
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      addTearDown(AppRepositoryRegistry.resetForTesting);
      final entry = _catalogEntry();
      await AppRepositoryRegistry.container.foodCatalog.create(entry);
      var dailySaveCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                onSave: (_) async {
                  dailySaveCount++;
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      final catalogSelect = find.byKey(const ValueKey('food-catalog-select'));
      await tester.ensureVisible(catalogSelect.last);
      await tester.tap(catalogSelect.last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry.name));
      await tester.pumpAndSettle();

      expect(_controllerText(tester, 'Food Name'), entry.name);
      expect(_controllerText(tester, 'BRAND'), entry.brand);
      expect(_controllerText(tester, 'BARCODE / JAN'), entry.barcodeValue);
      expect(_controllerText(tester, 'PACKAGE QUANTITY'), '500');
      expect(_controllerText(tester, 'NUTRITION BASIS'), '100');
      expect(_controllerText(tester, 'Calories'), '154');
      expect(_controllerText(tester, 'Protein'), '1.9');
      expect(_controllerText(tester, 'MEMO'), entry.memo);

      expect(find.byKey(const ValueKey('food-save-to-catalog')), findsNothing);
      expect(dailySaveCount, 0);
    });

    testWidgets('shows base controls and saves calculated snapshot', (
      tester,
    ) async {
      MealData? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                onSave: (meal) async {
                  saved = meal;
                  return true;
                },
              ),
            ),
          ),
        ),
      );

      expect(_controllerText(tester, 'NUTRITION BASIS'), '100');
      expect(
        tester.widget<TextField>(_field('AMOUNT')).controller!.text,
        '100',
      );
      expect(_controllerText(tester, 'QUANTITY'), '1');

      await tester.enterText(_field('Food Name'), 'Chicken Breast');
      await tester.enterText(_field('NUTRITION BASIS'), '50');
      await tester.enterText(_field('Calories'), '174');
      await tester.enterText(_field('Protein'), '7.25');
      await tester.enterText(_field('Fat'), '0.75');
      await tester.enterText(_field('Carbohydrate'), '45.5');
      await tester.enterText(_field('AMOUNT'), '50');
      await tester.enterText(_field('QUANTITY'), '2');
      await tester.pump();

      expect(find.text('TOTAL  100g'), findsOneWidget);
      expect(find.textContaining('348kcal'), findsOneWidget);
      expect(find.text('ADD FOOD'), findsOneWidget);
      expect(find.text('Add Another Food'), findsNothing);
      expect(find.text('+ ADD FOOD'), findsNothing);
      expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);

      await tester.ensureVisible(find.text('SAVE MEAL'));
      await tester.tap(find.text('SAVE MEAL'));
      await tester.pump();

      expect(saved, isNotNull);
      final item = saved!.items.single;
      expect(item.amount, 100);
      expect(item.baseAmount, 50);
      expect(item.baseUnit, FoodBaseUnit.g);
      expect(item.amountMode, FoodAmountMode.physicalAmount);
      expect(item.physicalAmount, 100);
      expect(item.totalCalories, 348);
    });

    testWidgets(
      'basis changes follow untouched amount without recalculating nutrition',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: FoodInputForm(onSave: (_) async => true),
              ),
            ),
          ),
        );

        await tester.enterText(_field('Food Name'), 'Base Food');
        await tester.enterText(_field('Calories'), '258');
        await tester.enterText(_field('Protein'), '14');
        await tester.enterText(_field('Fat'), '11');
        await tester.enterText(_field('Carbohydrate'), '27');

        await tester.enterText(_field('NUTRITION BASIS'), '10');
        await tester.pump();
        expect(_controllerText(tester, 'Calories'), '258');
        expect(_controllerText(tester, 'Protein'), '14');
        expect(_controllerText(tester, 'Fat'), '11');
        expect(_controllerText(tester, 'Carbohydrate'), '27');
        expect(_controllerText(tester, 'AMOUNT'), '10');
        expect(find.text('NUTRITION DATA · 10g'), findsOneWidget);

        await tester.enterText(_field('NUTRITION BASIS'), '100');
        await tester.pump();
        expect(
          double.parse(_controllerText(tester, 'Calories')),
          closeTo(258, 1e-9),
        );
        expect(
          double.parse(_controllerText(tester, 'Protein')),
          closeTo(14, 1e-9),
        );
        expect(_controllerText(tester, 'AMOUNT'), '100');

        await tester.enterText(_field('NUTRITION BASIS'), '1');
        await tester.pump();
        expect(_controllerText(tester, 'Calories'), '258');
        expect(_controllerText(tester, 'Protein'), '14');
        expect(_controllerText(tester, 'AMOUNT'), '1');

        await tester.enterText(_field('NUTRITION BASIS'), '100');
        await tester.pump();
        expect(
          double.parse(_controllerText(tester, 'Calories')),
          closeTo(258, 1e-9),
        );
        expect(
          double.parse(_controllerText(tester, 'Protein')),
          closeTo(14, 1e-9),
        );
        expect(double.parse(_controllerText(tester, 'Fat')), closeTo(11, 1e-9));
        expect(
          double.parse(_controllerText(tester, 'Carbohydrate')),
          closeTo(27, 1e-9),
        );
        expect(_controllerText(tester, 'AMOUNT'), '100');
      },
    );

    testWidgets(
      'nutrition fields round for humans while save keeps raw precision',
      (tester) async {
        final rawItem = FoodItem(
          name: 'Raw Basis',
          calories: 264.5,
          protein: 4.3,
          fat: 0.5,
          carbohydrate: 60.5,
          amount: 1,
          baseAmount: 170,
          baseUnit: FoodBaseUnit.g,
          amountMode: FoodAmountMode.baseMultiplier,
        );
        MealData? saved;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: FoodInputForm(
                  initialMeal: MealData(
                    id: 'raw-precision',
                    date: '2026-08-30',
                    mealType: 'Dinner',
                    items: [rawItem],
                    memo: '',
                  ),
                  onSave: (meal) async {
                    saved = meal;
                    return true;
                  },
                ),
              ),
            ),
          ),
        );

        await tester.ensureVisible(find.text('Raw Basis'));
        await tester.tap(find.text('Raw Basis'));
        await tester.pump();
        await tester.enterText(_field('NUTRITION BASIS'), '100');
        await tester.pump();

        expect(_controllerText(tester, 'Calories'), '156');
        expect(_controllerText(tester, 'Protein'), '2.5');
        expect(_controllerText(tester, 'Fat'), '0.3');
        expect(_controllerText(tester, 'Carbohydrate'), '35.6');
        expect(find.textContaining('2.529411'), findsNothing);

        await tester.enterText(_field('Protein'), '2.7');
        await tester.ensureVisible(find.text('Update Food'));
        await tester.tap(find.text('Update Food'));
        await tester.ensureVisible(find.text('UPDATE MEAL'));
        await tester.tap(find.text('UPDATE MEAL'));
        await tester.pump();

        final savedItem = saved!.items.single;
        expect(savedItem.calories, closeTo(264.5 * 100 / 170, 1e-12));
        expect(savedItem.protein, 2.7);
        expect(savedItem.fat, closeTo(0.5 * 100 / 170, 1e-12));
        expect(savedItem.carbohydrate, closeTo(60.5 * 100 / 170, 1e-12));
      },
    );

    testWidgets('rejects zero quantity and supports mL', (tester) async {
      MealData? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                onSave: (meal) async {
                  saved = meal;
                  return true;
                },
              ),
            ),
          ),
        ),
      );

      await tester.enterText(_field('Food Name'), 'Tea');
      await tester.enterText(_field('NUTRITION BASIS'), '100');
      final unitDropdown = find.byKey(
        const ValueKey('food-entry-base-unit-gram'),
      );
      await tester.ensureVisible(unitDropdown);
      await tester.tap(unitDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('mL').last);
      await tester.pump();
      expect(_controllerText(tester, 'NUTRITION BASIS'), '100');
      expect(_controllerText(tester, 'AMOUNT'), '100');
      await tester.enterText(_field('Calories'), '0');
      await tester.enterText(_field('Protein'), '0');
      await tester.enterText(_field('Fat'), '0');
      await tester.enterText(_field('Carbohydrate'), '0');
      await tester.enterText(_field('AMOUNT'), '0');
      await tester.pump();

      expect(find.text('TOTAL  —'), findsOneWidget);
      expect(saved, isNull);

      await tester.enterText(_field('AMOUNT'), '7.5');
      await tester.enterText(_field('QUANTITY'), '2');
      await tester.pump();
      expect(find.text('TOTAL  15mL'), findsOneWidget);
      await tester.ensureVisible(find.text('SAVE MEAL'));
      await tester.tap(find.text('SAVE MEAL'));
      await tester.pump();

      expect(saved!.items.single.amount, 15);
      expect(saved!.items.single.baseAmount, 100);
      expect(saved!.items.single.baseUnit, FoodBaseUnit.ml);
      expect(saved!.items.single.amountMode, FoodAmountMode.physicalAmount);
      expect(saved!.items.single.physicalAmount, 15);
      expect(saved!.items.single.toJson()['baseUnit'], 'mL');
    });

    testWidgets('legacy item edit does not invent missing amount semantics', (
      tester,
    ) async {
      final legacyMeal = MealData(
        date: '2026-07-27',
        mealType: 'Dinner',
        items: [
          FoodItem(
            name: 'Legacy',
            calories: 100,
            protein: 1,
            fat: 2,
            carbohydrate: 3,
            quantity: 2,
          ),
        ],
        memo: '',
        id: 'legacy',
      );
      MealData? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                initialMeal: legacyMeal,
                onSave: (meal) async {
                  saved = meal;
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Legacy'));
      await tester.tap(find.text('Legacy'));
      await tester.pump();
      expect(
        find.text('THIS LEGACY ITEM DOES NOT RETAIN A SAFE EDITABLE AMOUNT.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('meal-item-edit-cancel')));
      await tester.ensureVisible(find.text('UPDATE MEAL'));
      await tester.tap(find.text('UPDATE MEAL'));
      await tester.pump();

      expect(saved!.items.single.hasMeasuredAmount, isFalse);
      expect(saved!.items.single.quantity, 2);
      expect(saved!.items.single.totalCalories, 200);
    });

    testWidgets('editing a deployed measured item preserves physical mode', (
      tester,
    ) async {
      final physicalMeal = MealData(
        date: '2026-07-27',
        mealType: 'Dinner',
        items: [_measuredItem(baseAmount: 100, amount: 10, calories: 258)],
        memo: '',
        id: 'physical',
      );
      MealData? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(
                initialMeal: physicalMeal,
                onSave: (meal) async {
                  saved = meal;
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Measured'));
      await tester.tap(find.text('Measured'));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('meal-item-used-amount-input')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '10',
      );
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('meal-item-quantity-input')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '1',
      );
      expect(find.text('BASE 100g'), findsOneWidget);
      expect(find.textContaining('CURRENT TOTAL 10g'), findsOneWidget);
      expect(find.textContaining('USED AMOUNT'), findsNothing);
      expect(find.textContaining('LEGACY QUANTITY'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('meal-item-edit-save')));
      await tester.ensureVisible(find.text('UPDATE MEAL'));
      await tester.tap(find.text('UPDATE MEAL'));
      await tester.pump();

      final item = saved!.items.single;
      expect(item.amountMode, isNull);
      expect(item.effectiveAmountMode, FoodAmountMode.physicalAmount);
      expect(item.amount, 10);
      expect(item.totalCalories, 25.8);
      expect(item.toJson().containsKey('amountMode'), isFalse);
    });

    testWidgets('nutrition basis offers Formal discrete units', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      final dropdown = find.byKey(const ValueKey('food-entry-base-unit-gram'));
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      expect(find.text('piece'), findsOneWidget);
      expect(find.text('pack'), findsOneWidget);
      expect(find.text('serving'), findsOneWidget);
      await tester.tap(find.text('piece'));
      await tester.pump();
      expect(find.text('NUTRITION DATA · 100piece'), findsOneWidget);
    });

    testWidgets('discrete package unit synchronizes an untouched basis unit', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      final packageDropdown = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageDropdown);
      await tester.tap(packageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('pack').last);
      await tester.pump();

      expect(_controllerText(tester, 'NUTRITION BASIS'), '100');
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-pack')),
        findsOneWidget,
      );
      expect(find.text('NUTRITION DATA · 100pack'), findsOneWidget);
    });

    testWidgets('amount follows the basis until the user edits it', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      await tester.enterText(_field('NUTRITION BASIS'), '105');
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '105');

      await tester.enterText(_field('PACKAGE QUANTITY'), '500');
      final packageUnitDropdown = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageUnitDropdown);
      await tester.tap(packageUnitDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pump();

      final baseUsageDropdown = find.byKey(
        const ValueKey('food-entry-usage-unit-gram'),
      );
      await tester.ensureVisible(baseUsageDropdown);
      await tester.tap(baseUsageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PACKAGE').last);
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '1');

      final packageUsageDropdown = find.byKey(
        const ValueKey('food-entry-usage-unit-package'),
      );
      await tester.tap(packageUsageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('BASE · g').last);
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '105');

      await tester.ensureVisible(
        find.byKey(const ValueKey('food-amount-increment')),
      );
      await tester.tap(find.byKey(const ValueKey('food-amount-increment')));
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '106');
      await tester.enterText(_field('NUTRITION BASIS'), '120');
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '106');
    });

    testWidgets('package unit syncs only an untouched basis unit', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      final packageDropdown = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageDropdown);
      await tester.tap(packageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('serving').last);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-serving')),
        findsOneWidget,
      );

      final baseDropdown = find.byKey(
        const ValueKey('food-entry-base-unit-serving'),
      );
      await tester.ensureVisible(baseDropdown);
      await tester.tap(baseDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-gram')),
        findsOneWidget,
      );

      final selectedPackageUnit = find.byKey(
        const ValueKey('food-entry-package-unit-serving'),
      );
      await tester.ensureVisible(selectedPackageUnit);
      await tester.tap(selectedPackageUnit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('serving').last);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-gram')),
        findsOneWidget,
      );
    });

    testWidgets('package quantity synchronizes the untouched basis amount', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      await tester.enterText(_field('PACKAGE QUANTITY'), '180');
      final packageDropdown = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageDropdown);
      await tester.tap(packageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pump();

      expect(_controllerText(tester, 'NUTRITION BASIS'), '180');
      expect(_controllerText(tester, 'AMOUNT'), '180');
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-gram')),
        findsOneWidget,
      );
    });

    testWidgets('explicit basis edit blocks package unit and amount sync', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );

      await tester.enterText(_field('PACKAGE QUANTITY'), '180');
      final packageDropdown = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageDropdown);
      await tester.tap(packageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pump();
      await tester.enterText(_field('NUTRITION BASIS'), '75');
      await tester.pump();

      final selectedPackageUnit = find.byKey(
        const ValueKey('food-entry-package-unit-gram'),
      );
      await tester.ensureVisible(selectedPackageUnit);
      await tester.tap(selectedPackageUnit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('serving').last);
      await tester.pump();

      expect(_controllerText(tester, 'NUTRITION BASIS'), '75');
      expect(_controllerText(tester, 'AMOUNT'), '75');
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-gram')),
        findsOneWidget,
      );
    });

    testWidgets(
      'entry recalculation matches database unit-mismatch validation',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: FoodInputForm(onSave: (_) async => true),
              ),
            ),
          ),
        );

        await tester.enterText(_field('PACKAGE QUANTITY'), '240');
        final packageDropdown = find.byType(
          DropdownButtonFormField<FoodQuantityUnit?>,
        );
        await tester.ensureVisible(packageDropdown);
        await tester.tap(packageDropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('g').last);
        await tester.pump();

        final basisDropdown = find.byKey(
          const ValueKey('food-entry-base-unit-gram'),
        );
        await tester.ensureVisible(basisDropdown);
        await tester.tap(basisDropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('mL').last);
        await tester.pump();

        final action = find.byKey(
          const ValueKey('food-entry-recalculate-nutrition'),
        );
        expect(tester.widget<OperationButton>(action).onPressed, isNull);
        expect(
          tester.widget<OperationButton>(action).reportUnavailableTap,
          isTrue,
        );
        expect(
          find.text('PACKAGE AND NUTRITION BASIS UNITS MUST MATCH'),
          findsOneWidget,
        );

        final mismatchedCalories = _controllerText(tester, 'Calories');
        final mismatchedBasis = _controllerText(tester, 'NUTRITION BASIS');
        final correctedBasisDropdown = find.byKey(
          const ValueKey('food-entry-base-unit-milliliter'),
        );
        await tester.tap(correctedBasisDropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('g').last);
        await tester.pump();
        await tester.enterText(_field('Calories'), '240');
        await tester.pump();

        expect(_controllerText(tester, 'Calories'), '240');
        expect(_controllerText(tester, 'NUTRITION BASIS'), mismatchedBasis);
        expect(mismatchedCalories, isEmpty);
        expect(tester.widget<OperationButton>(action).onPressed, isNotNull);
        expect(
          tester.widget<OperationButton>(action).reportUnavailableTap,
          isFalse,
        );
      },
    );

    testWidgets('amount stepper shares direct-input recalculation path', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );
      await tester.enterText(_field('Food Name'), 'Stepper Food');
      await tester.enterText(_field('Calories'), '80');
      await tester.enterText(_field('Protein'), '7.6');
      await tester.enterText(_field('Fat'), '6.2');
      await tester.enterText(_field('Carbohydrate'), '0.2');
      await tester.pump();

      await tester.ensureVisible(
        find.byKey(const ValueKey('food-amount-increment')),
      );
      final amountField = tester.getRect(_field('AMOUNT'));
      final increment = tester.getRect(
        find.byKey(const ValueKey('food-amount-increment')),
      );
      expect(increment.left, greaterThan(amountField.right));
      expect(increment.center.dy, lessThan(amountField.center.dy));
      await tester.enterText(_field('AMOUNT'), '1');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('food-amount-increment')));
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '2');
      expect(find.textContaining('160kcal'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('food-amount-decrement')));
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '1');
      expect(find.textContaining('80kcal'), findsOneWidget);

      await tester.enterText(_field('AMOUNT'), '0.5');
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '0.5');
      expect(find.textContaining('40kcal'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.descendant(
                of: find.byKey(const ValueKey('food-amount-decrement')),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets(
      '390px Food Entry nesting keeps Entry and Meal Type in two columns',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      FoodInputForm(
                        initialMeal: const MealData(
                          date: '2026-08-31',
                          mealType: 'Breakfast',
                          items: [],
                          memo: '',
                          id: 'responsive-water',
                          waterMl: 250,
                        ),
                        onSave: (_) async => true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final twoColumn = find.byKey(
          const ValueKey('food-entry-type-two-column'),
        );
        expect(twoColumn, findsNothing);
        expect(find.text('Meal Template'), findsNothing);
        expect(find.text('Breakfast'), findsNothing);
        expect(find.text('Lunch'), findsNothing);
        expect(find.text('Dinner'), findsNothing);

        final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
        expect(chips.skip(2).every((chip) => chip.onSelected == null), isTrue);
      },
    );

    testWidgets('food entry has no overflow at target widths', (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final width in [320.0, 390.0, 900.0, 1280.0]) {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: FoodInputForm(
                  key: ValueKey(width),
                  onSave: (_) async => true,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('food-entry-type-two-column')),
          findsNothing,
          reason:
              'the padded V1.2 form stacks selectors when the local '
              'constraint cannot sustain two practical dropdown widths',
        );
        final amountField = tester.getRect(_field('AMOUNT'));
        final increment = tester.getRect(
          find.byKey(const ValueKey('food-amount-increment')),
        );
        final decrement = tester.getRect(
          find.byKey(const ValueKey('food-amount-decrement')),
        );
        expect(increment.left, greaterThan(amountField.right));
        expect(decrement.left, greaterThan(amountField.right));
        expect(increment.bottom, lessThanOrEqualTo(decrement.top));
        expect(tester.takeException(), isNull, reason: 'width $width');
      }
    });
  });

  group('Food history amount contracts', () {
    late FakeIndexedDbDatabase database;

    setUp(() {
      database = FakeIndexedDbDatabase();
      final controller = AppInitializationController()..markReady();
      AppRepositoryRegistry.beginStartup(controller: controller);
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    });

    tearDown(AppRepositoryRegistry.resetForTesting);

    testWidgets('distinguishes physical and multiplier records', (
      tester,
    ) async {
      final timestamp = DateTime.utc(2026, 7, 27);
      final meal = MealData(
        date: '2026-07-27',
        mealType: 'Lunch',
        items: [
          _measuredItem(baseAmount: 100, amount: 10),
          _multiplierItem(baseAmount: 100, amount: 0.1),
        ],
        memo: '',
        id: 'history-contracts',
      );
      final envelope = PersistedFoodRecord(
        id: 'food:history-contracts',
        localDate: '2026-07-27',
        createdAt: timestamp,
        updatedAt: timestamp,
        data: meal,
      ).toRecord();
      database.seed(
        IndexedDbStoreNames.foodRecords,
        envelope['id']! as String,
        envelope,
      );

      await tester.pumpWidget(const MaterialApp(home: FoodHistoryPage()));
      await tester.pumpAndSettle();

      expect(find.text('Measured  10g'), findsOneWidget);
      expect(find.text('Measured  AMOUNT 0.1 (10g)'), findsOneWidget);
    });
  });

  group('Food post-save navigation', () {
    late FakeIndexedDbDatabase database;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appInitializationController.markReady();
      database = FakeIndexedDbDatabase();
      final now = DateTime.now();
      final localDate =
          '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      seedOperationState(database, localDate);
      AppRepositoryRegistry.beginStartup(
        controller: appInitializationController,
      );
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    });

    tearDown(AppRepositoryRegistry.resetForTesting);

    testWidgets(
      'manual basis amount survives catalog registration and meal add',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: FoodEntryPage()));
        await tester.pumpAndSettle();

        await tester.enterText(_field('Food Name'), 'Manual 105g Food');
        await tester.enterText(_field('NUTRITION BASIS'), '105');
        await tester.enterText(_field('Calories'), '473');
        await tester.enterText(_field('Protein'), '12.2');
        await tester.enterText(_field('Fat'), '18.8');
        await tester.enterText(_field('Carbohydrate'), '63.8');
        await tester.pump();
        expect(_controllerText(tester, 'AMOUNT'), '105');

        final saveToCatalog = find.byKey(
          const ValueKey('food-save-to-catalog'),
        );
        await tester.ensureVisible(saveToCatalog);
        await tester.tap(saveToCatalog);
        await tester.pumpAndSettle();
        expect(find.byType(FoodCatalogEditorPage), findsOneWidget);
        await tester.ensureVisible(find.text('SAVE'));
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();

        expect(_controllerText(tester, 'AMOUNT'), '105');
        await tester.ensureVisible(find.text('ADD FOOD'));
        await tester.tap(find.text('ADD FOOD'));
        await tester.pump();
        await tester.ensureVisible(find.text('SAVE MEAL'));
        await tester.tap(find.text('SAVE MEAL'));
        await tester.pumpAndSettle();
        final savedMeals = await AppRepositoryRegistry.container.dailyMealsV2
            .findAll();
        expect(savedMeals, hasLength(1));
        final savedItem = savedMeals.single.items.single;
        expect(savedItem.usageSetAmount, 105);
        expect(savedItem.usageSetQuantity, 1);
        expect(savedItem.nutritionConsumed.calories, 473);
      },
    );

    testWidgets('explicit one gram amount survives catalog return and save', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: FoodEntryPage()));
      await tester.pumpAndSettle();

      await tester.enterText(_field('Food Name'), 'Manual One Gram Food');
      await tester.enterText(_field('NUTRITION BASIS'), '105');
      await tester.enterText(_field('Calories'), '473');
      await tester.enterText(_field('Protein'), '12.2');
      await tester.enterText(_field('Fat'), '18.8');
      await tester.enterText(_field('Carbohydrate'), '63.8');
      await tester.enterText(_field('AMOUNT'), '1');
      await tester.pump();

      final saveToCatalog = find.byKey(const ValueKey('food-save-to-catalog'));
      await tester.ensureVisible(saveToCatalog);
      await tester.tap(saveToCatalog);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('SAVE'));
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();

      expect(_controllerText(tester, 'AMOUNT'), '1');
      await tester.tap(find.text('ADD FOOD'));
      await tester.pump();
      await tester.ensureVisible(find.text('SAVE MEAL'));
      await tester.tap(find.text('SAVE MEAL'));
      await tester.pumpAndSettle();

      final savedMeals = await AppRepositoryRegistry.container.dailyMealsV2
          .findAll();
      final savedItem = savedMeals.single.items.single;
      expect(savedItem.usageSetAmount, 1);
      expect(savedItem.nutritionConsumed.calories, closeTo(473 / 105, 1e-9));
    });

    testWidgets('untouched amount follows basis edited in catalog round trip', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: FoodEntryPage()));
      await tester.pumpAndSettle();

      await tester.enterText(_field('Food Name'), 'Catalog Basis Food');
      await tester.enterText(_field('NUTRITION BASIS'), '100');
      await tester.enterText(_field('Calories'), '360');
      await tester.enterText(_field('Protein'), '10');
      await tester.enterText(_field('Fat'), '12');
      await tester.enterText(_field('Carbohydrate'), '48');
      await tester.pump();
      expect(_controllerText(tester, 'AMOUNT'), '100');

      final saveToCatalog = find.byKey(const ValueKey('food-save-to-catalog'));
      await tester.ensureVisible(saveToCatalog);
      await tester.tap(saveToCatalog);
      await tester.pumpAndSettle();
      final catalogBasis = find.byKey(
        const ValueKey('food-catalog-base-quantity'),
      );
      await tester.ensureVisible(catalogBasis);
      await tester.enterText(catalogBasis, '180');
      await tester.pump();
      await tester.ensureVisible(find.text('SAVE'));
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();

      expect(_controllerText(tester, 'NUTRITION BASIS'), '180');
      expect(_controllerText(tester, 'AMOUNT'), '180');
      expect(_controllerText(tester, 'QUANTITY'), '1');

      await tester.enterText(_field('PACKAGE QUANTITY'), '1');
      final packageUnitDropdown = find.byKey(
        const ValueKey('food-entry-package-unit-none'),
      );
      await tester.ensureVisible(packageUnitDropdown);
      await tester.tap(packageUnitDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('serving').last);
      await tester.pump();
      expect(_controllerText(tester, 'NUTRITION BASIS'), '180');
      expect(_controllerText(tester, 'AMOUNT'), '180');
      expect(
        find.byKey(const ValueKey('food-entry-base-unit-gram')),
        findsOneWidget,
      );
    });

    testWidgets('Operation Date gate hides FOOD form until resolved', (
      tester,
    ) async {
      final operationState = Completer<OperationState>();
      await tester.pumpWidget(
        MaterialApp(
          home: FoodEntryPage(
            operationDateService: operationDateServiceFromFuture(
              operationState.future,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(FoodInputForm), findsNothing);

      operationState.complete(operationStateForTest('2026-07-31'));
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(FoodInputForm), findsOneWidget);
    });

    testWidgets('Operation Date failure shows only FOOD error', (tester) async {
      final operationState = Completer<OperationState>();
      await tester.pumpWidget(
        MaterialApp(
          home: FoodEntryPage(
            operationDateService: operationDateServiceFromFuture(
              operationState.future,
            ),
          ),
        ),
      );
      await tester.pump();
      operationState.completeError(StateError('missing operation state'));
      await tester.pumpAndSettle();

      expect(find.text('Operation Dateを取得できませんでした。'), findsOneWidget);
      expect(find.byType(FoodInputForm), findsNothing);
      expect(find.text('SAVE MEAL'), findsNothing);
    });

    testWidgets('SAVE MEAL returns once to the FOOD module after success', (
      tester,
    ) async {
      final observer = _CountingNavigatorObserver();
      await _pumpFoodModule(tester, observer: observer);
      await tester.tap(find.text('FOOD ENTRY'));
      await tester.pumpAndSettle();

      await _enterNavigationMeal(tester);
      await tester.ensureVisible(find.text('SAVE MEAL'));
      await tester.tap(find.text('SAVE MEAL'));
      await tester.pumpAndSettle();

      _expectFoodModule();
      expect(find.text('MEALを保存しました'), findsOneWidget);
      expect(find.byType(FoodEntryPage), findsNothing);
      expect(observer.popCount, 1);
    });

    testWidgets(
      'database registration clears focused input before returning to FOOD',
      (tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        tester.view.physicalSize = const Size(900, 900);
        tester.view.devicePixelRatio = 1;
        for (final registrationCycle in [1, 2]) {
          await _pumpFoodModule(tester);
          final foodEntryButton = find.widgetWithText(
            OperationButton,
            'FOOD ENTRY',
          );
          final before = tester.getRect(foodEntryButton);
          final textScaleBefore = MediaQuery.textScalerOf(
            tester.element(find.byType(FoodPage)),
          ).scale(16);

          await tester.tap(find.text('FOOD ENTRY'));
          await tester.pumpAndSettle();
          await _enterNavigationMeal(tester);
          await tester.ensureVisible(
            find.byKey(const ValueKey('food-save-to-catalog')),
          );
          await tester.tap(find.byKey(const ValueKey('food-save-to-catalog')));
          await tester.pumpAndSettle();
          expect(find.byType(FoodCatalogEditorPage), findsOneWidget);

          final nameField = find.widgetWithText(TextField, 'NAME');
          await tester.enterText(nameField, 'Food $registrationCycle');
          expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
          await tester.ensureVisible(find.text('SAVE'));
          await tester.tap(find.text('SAVE'));
          await tester.pumpAndSettle();

          expect(find.byType(FoodEntryPage), findsOneWidget);
          expect(
            find
                .byType(EditableText)
                .evaluate()
                .map((element) => element.widget as EditableText)
                .any((field) => field.focusNode.hasFocus),
            isFalse,
          );
          await tester.ensureVisible(find.text('SAVE MEAL'));
          await tester.tap(find.text('SAVE MEAL'));
          await tester.pumpAndSettle();

          _expectFoodModule();
          final after = tester.getRect(
            find.widgetWithText(OperationButton, 'FOOD ENTRY'),
          );
          final textScaleAfter = MediaQuery.textScalerOf(
            tester.element(find.byType(FoodPage)),
          ).scale(16);
          expect(after.size, before.size);
          expect(after.topLeft, before.topLeft);
          expect(textScaleAfter, textScaleBefore);
          expect(
            await AppRepositoryRegistry.container.foodCatalog.list(),
            hasLength(registrationCycle),
          );
          expect(
            await AppRepositoryRegistry.container.dailyMealsV2.findAll(),
            hasLength(registrationCycle),
          );
        }
      },
    );

    testWidgets(
      'catalog save, manual add, database add, and meal save recover controls',
      (tester) async {
        final secondaryCatalogFood = _catalogEntry();
        await AppRepositoryRegistry.container.foodCatalog.create(
          secondaryCatalogFood,
        );

        await _pumpFoodModule(tester);
        await tester.tap(find.text('FOOD ENTRY'));
        await tester.pumpAndSettle();
        await _enterNavigationMeal(tester);

        await tester.ensureVisible(
          find.byKey(const ValueKey('food-save-to-catalog')),
        );
        await tester.tap(find.byKey(const ValueKey('food-save-to-catalog')));
        await tester.pumpAndSettle();
        expect(find.byType(FoodCatalogEditorPage), findsOneWidget);
        await tester.ensureVisible(find.text('SAVE'));
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('food-meal-item-action')),
        );
        await tester.tap(find.byKey(const ValueKey('food-meal-item-action')));
        await tester.pumpAndSettle();

        final databaseFoodTab = find.byKey(
          const ValueKey('food-entry-tab-databaseFood'),
        );
        await tester.ensureVisible(databaseFoodTab);
        await tester.tap(databaseFoodTab);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            ValueKey('food-entry-inline-food-${secondaryCatalogFood.foodId}'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('food-db-add')));
        await tester.pumpAndSettle();

        final operationState = database.rawRecord(
          'operation_state',
          'current',
        )!;
        final lockedOperationState = {
          ...operationState,
          'phase': OperationPhase.finalizing.name,
          'activeAttempt': {
            'idempotencyKey': 'food-entry-lock-recovery',
            'targetLocalDate': operationState['operationDate'],
            'startedAt': DateTime.now().toUtc().toIso8601String(),
            'confirmationId': null,
            'confirmationDigest': null,
            'backupPackageDigest': null,
            'backupGeneratedAt': null,
            'failureCode': null,
          },
        };
        database.seed('operation_state', 'current', lockedOperationState);

        final saveMeal = find.widgetWithText(OperationButton, 'SAVE MEAL');
        await tester.ensureVisible(saveMeal);
        await tester.tap(saveMeal);
        await tester.pumpAndSettle();

        expect(find.byType(FoodEntryPage), findsOneWidget);
        expect(tester.widget<OperationButton>(saveMeal).onPressed, isNotNull);
        for (final mode in ['databaseFood', 'databaseRecipe', 'databaseMeal']) {
          final tab = find.byKey(ValueKey('food-entry-tab-$mode'));
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pumpAndSettle();
        }

        database.seed('operation_state', 'current', operationState);
        await tester.ensureVisible(saveMeal);
        await tester.tap(saveMeal);
        await tester.pumpAndSettle();

        _expectFoodModule();
        expect(
          await AppRepositoryRegistry.container.dailyMealsV2.findAll(),
          hasLength(1),
        );
      },
    );

    testWidgets('SAVE WATER returns once to the FOOD module after success', (
      tester,
    ) async {
      final observer = _CountingNavigatorObserver();
      await _pumpFoodModule(tester, observer: observer);
      await tester.tap(find.text('FOOD ENTRY'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Water'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Water Volume (ml)'),
        '500',
      );
      await tester.ensureVisible(find.text('Save Water'));
      await tester.tap(find.text('Save Water'));
      await tester.pumpAndSettle();

      _expectFoodModule();
      expect(find.text('Water saved'), findsOneWidget);
      expect(find.byType(FoodEntryPage), findsNothing);
      expect(observer.popCount, 1);
      final records = await AppRepositoryRegistry.container.food.findAll();
      expect(records, hasLength(1));
      expect(records.single.waterMl, 500);
    });

    testWidgets('failed Water save keeps the entry and amount', (tester) async {
      await _pumpFoodModule(tester);
      await tester.tap(find.text('FOOD ENTRY'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Water'));
      await tester.pump();
      final waterField = find.widgetWithText(TextField, 'Water Volume (ml)');
      await tester.enterText(waterField, '500');

      final state = database.rawRecord('operation_state', 'current')!;
      final localDate = state['operationDate']! as String;
      database.seed('operation_state', 'current', {
        ...state,
        'phase': OperationPhase.finalizing.name,
        'activeAttempt': {
          'idempotencyKey': 'water-save-lock-test',
          'targetLocalDate': localDate,
          'startedAt': DateTime.now().toUtc().toIso8601String(),
          'confirmationId': null,
          'confirmationDigest': null,
          'backupPackageDigest': null,
          'backupGeneratedAt': null,
          'failureCode': null,
        },
      });
      await tester.ensureVisible(find.text('Save Water'));
      await tester.tap(find.text('Save Water'));
      await tester.pumpAndSettle();

      expect(find.byType(FoodEntryPage), findsOneWidget);
      expect(tester.widget<TextField>(waterField).controller?.text, '500');
      expect(find.textContaining('この日のログは確定済みです'), findsOneWidget);
    });

    testWidgets('UPDATE MEAL returns once to the FOOD module after success', (
      tester,
    ) async {
      final observer = _CountingNavigatorObserver();
      final navigatorKey = GlobalKey<NavigatorState>();
      final meal = _existingNavigationMeal();
      await AppRepositoryRegistry.container.food.save(meal);
      await _pumpFoodModule(
        tester,
        observer: observer,
        navigatorKey: navigatorKey,
      );

      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => FoodEditPage(meal: meal)),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('UPDATE MEAL'));
      await tester.tap(find.text('UPDATE MEAL'));
      await tester.pumpAndSettle();

      _expectFoodModule();
      expect(find.text('MEAL UPDATED'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('food-saved-floating-hud')),
        findsOneWidget,
      );
      expect(find.byType(FoodEditPage), findsNothing);
      expect(observer.popCount, 1);
    });

    testWidgets('validation failure keeps the FOOD input page', (tester) async {
      await _pumpFoodModule(tester);
      await tester.tap(find.text('FOOD ENTRY'));
      await tester.pumpAndSettle();

      expect(find.text('SAVE MEAL'), findsNothing);
      expect(find.byType(FoodEntryPage), findsOneWidget);
      expect(find.text('REPORT SYNC'), findsNothing);
    });

    testWidgets('save failure keeps the FOOD input and its values', (
      tester,
    ) async {
      await _pumpFoodModule(tester);
      await tester.tap(find.text('FOOD ENTRY'));
      await tester.pumpAndSettle();

      await _enterNavigationMeal(tester);
      final state = database.rawRecord('operation_state', 'current')!;
      final localDate = state['operationDate']! as String;
      database.seed('operation_state', 'current', {
        ...state,
        'phase': OperationPhase.finalizing.name,
        'activeAttempt': {
          'idempotencyKey': 'food-save-lock-test',
          'targetLocalDate': localDate,
          'startedAt': DateTime.now().toUtc().toIso8601String(),
          'confirmationId': null,
          'confirmationDigest': null,
          'backupPackageDigest': null,
          'backupGeneratedAt': null,
          'failureCode': null,
        },
      });
      await tester.ensureVisible(find.text('SAVE MEAL'));
      await tester.tap(find.text('SAVE MEAL'));
      await tester.pumpAndSettle();

      expect(find.byType(FoodEntryPage), findsOneWidget);
      expect(find.text('REPORT SYNC'), findsNothing);
      expect(find.textContaining('この日のログは確定済みです'), findsOneWidget);
      expect(
        tester.widget<TextField>(_field('Food Name')).controller?.text,
        'Navigation Meal',
      );
    });
  });
}

Future<void> _pumpFoodModule(
  WidgetTester tester, {
  NavigatorObserver? observer,
  GlobalKey<NavigatorState>? navigatorKey,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigatorKey,
      initialRoute: AppRoutes.food,
      routes: {AppRoutes.food: (_) => const FoodPage()},
      navigatorObservers: [?observer],
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _enterNavigationMeal(WidgetTester tester) async {
  await tester.enterText(_field('Food Name'), 'Navigation Meal');
  await tester.enterText(_field('Calories'), '100');
  await tester.enterText(_field('Protein'), '10');
  await tester.enterText(_field('Fat'), '5');
  await tester.enterText(_field('Carbohydrate'), '20');
  await tester.pump();
}

void _expectFoodModule() {
  expect(find.text('REPORT SYNC'), findsOneWidget);
  expect(find.text('MANUAL ENTRY'), findsOneWidget);
  expect(find.text('RECORD'), findsWidgets);
}

MealData _existingNavigationMeal() {
  final now = DateTime.now();
  final date =
      '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  return MealData(
    id: 'food-navigation-edit',
    date: date,
    mealType: 'Dinner',
    items: [
      FoodItem(
        name: 'Existing Meal',
        calories: 100,
        protein: 10,
        fat: 5,
        carbohydrate: 20,
      ),
    ],
    memo: '',
  );
}

class _CountingNavigatorObserver extends NavigatorObserver {
  int popCount = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCount++;
    super.didPop(route, previousRoute);
  }
}

class _NutritionGateway implements FoodInputCaptureGateway {
  @override
  Future<String> recognizeJapaneseText(
    FoodCapturedImage image, {
    FoodTextOcrMode mode = FoodTextOcrMode.package,
    FoodOcrEngine engine = FoodOcrEngine.tesseract,
    FoodOcrScanMode scanMode = FoodOcrScanMode.nutritionLabelReader,
  }) async => '100gあたり\nエネルギー 154kcal\nたんぱく質 1.9g\n脂質 5.5g\n炭水化物 24.2g';

  @override
  Future<String?> scanBarcode(FoodCapturedImage image) async => null;

  @override
  Future<FoodCapturedImage?> selectImage(FoodImageSource source) async =>
      const FoodCapturedImage('data:image/png;base64,AA==');
}

FoodItem _measuredItem({
  double baseAmount = 100,
  double amount = 100,
  FoodBaseUnit unit = FoodBaseUnit.g,
  double calories = 100,
  double protein = 10,
  double fat = 2,
  double carbohydrate = 20,
}) {
  return FoodItem(
    name: 'Measured',
    calories: calories,
    protein: protein,
    fat: fat,
    carbohydrate: carbohydrate,
    amount: amount,
    baseAmount: baseAmount,
    baseUnit: unit,
  );
}

FoodCatalogEntry _catalogEntry() {
  final timestamp = DateTime.utc(2026, 8, 1);
  return FoodCatalogEntry(
    foodId: '11111111-1111-4111-8111-111111111111',
    name: 'Catalog Aligned Food',
    category: FoodCatalogCategory.packagedFood,
    brand: 'OR FOODS',
    barcodeValue: '4901234567894',
    barcodeFormat: FoodBarcodeFormat.ean13,
    packageQuantity: 500,
    packageUnit: FoodQuantityUnit.gram,
    baseQuantity: FoodQuantityDefinition(
      value: 100,
      unit: FoodQuantityUnit.gram,
    ),
    nutrition: NutritionSnapshot(
      calories: 154,
      protein: 1.9,
      fat: 5.5,
      carbohydrate: 24.2,
    ),
    nutritionStatus: NutritionStatus.declared,
    provenance: FoodDataProvenance(
      sourceType: FoodProvenanceSourceType.userInput,
      capturedAt: timestamp,
    ),
    isArchived: false,
    memo: 'Catalog memo',
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

FoodItem _multiplierItem({
  double baseAmount = 100,
  double amount = 1,
  FoodBaseUnit unit = FoodBaseUnit.g,
  double calories = 100,
  double protein = 10,
  double fat = 2,
  double carbohydrate = 20,
}) {
  return FoodItem(
    name: 'Measured',
    calories: calories,
    protein: protein,
    fat: fat,
    carbohydrate: carbohydrate,
    amount: amount,
    baseAmount: baseAmount,
    baseUnit: unit,
    amountMode: FoodAmountMode.baseMultiplier,
  );
}

Finder _field(String label) {
  final quantityKey = switch (label) {
    'PACKAGE QUANTITY' => const ValueKey('food-entry-package-quantity'),
    'NUTRITION BASIS' => const ValueKey('food-entry-base-quantity'),
    _ => null,
  };
  if (quantityKey != null) return find.byKey(quantityKey);
  if (label == 'AMOUNT') {
    return find.descendant(
      of: find.byKey(const ValueKey('food-amount-input')),
      matching: find.byType(TextField),
    );
  }
  if (label == 'QUANTITY') {
    return find.descendant(
      of: find.byKey(const ValueKey('food-quantity-input')),
      matching: find.byType(TextField),
    );
  }
  final alignedLabel = switch (label) {
    'Food Name' => 'NAME',
    'Calories' => 'CALORIES',
    'Protein' => 'PROTEIN',
    'Fat' => 'FAT',
    'Carbohydrate' => 'CARBOHYDRATE',
    _ => label,
  };
  return find.byWidgetPredicate(
    (widget) =>
        widget is TextField && widget.decoration?.labelText == alignedLabel,
    description: 'TextField with label $alignedLabel',
  );
}

String _controllerText(WidgetTester tester, String label) {
  return tester.widget<TextField>(_field(label)).controller!.text;
}

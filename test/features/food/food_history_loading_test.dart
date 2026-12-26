import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/features/food/food_catalog_page.dart';
import 'package:or_app/features/food/services/food_history_catalog_registration_store.dart';
import 'package:or_app/features/food/widgets/food_thumbnail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/food_item.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/core/repositories/food_repository.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/food/food_history_page.dart';
import 'package:or_app/features/food/widgets/food_pfc_balance_card.dart';
import 'package:or_app/features/food/widgets/nutrition_analysis_visuals.dart';
import 'package:or_app/features/food/models/daily_meal_v2_models.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/models/persisted_daily_meal_v2_record.dart';
import 'package:or_app/features/food/models/persisted_food_record.dart';
import 'package:or_app/features/food/models/recipe_models_v2.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  late FakeIndexedDbDatabase database;
  late AppInitializationController controller;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = FakeIndexedDbDatabase();
    controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    seedOperationState(database, '2026-07-26');
  });

  tearDown(AppRepositoryRegistry.resetForTesting);

  test('normalizes imported meal labels for analysis display', () {
    expect(analysisMealTypeLabel('朝食'), 'BREAKFAST');
    expect(analysisMealTypeLabel('夕食'), 'DINNER');
    expect(analysisMealTypeLabel('Dinner'), 'DINNER');
    expect(analysisMealTypeLabel('昼食'), 'LUNCH');
    expect(analysisMealTypeLabel('間食'), 'SNACK');
    expect(analysisMealTypeLabel('補食'), 'TRAINING');
    expect(analysisMealTypeLabel('legacy meal'), 'LEGACY MEAL');
  });

  testWidgets('ON TRACK nutrition badge remains a single line', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 68,
            child: Center(child: NutritionStatusBadge(status: 'ON TRACK')),
          ),
        ),
      ),
    );

    final label = tester.widget<Text>(find.text('ON TRACK'));
    expect(label.maxLines, 1);
    expect(label.softWrap, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('immutable empty result stops loading and shows empty state', (
    tester,
  ) async {
    await _pumpPage(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('No meal records.'), findsOneWidget);
  });

  testWidgets('immutable one-record result stops loading', (tester) async {
    _seed(database, _meal(id: 'meal-1', date: '2026-07-25'));

    await _pumpPage(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('BREAKFAST'), findsOneWidget);
  });

  testWidgets('multiple records are displayed in descending date order', (
    tester,
  ) async {
    _seed(database, _meal(id: 'older', date: '2026-07-24'));
    _seed(database, _meal(id: 'newer', date: '2026-07-26'));

    await _pumpPage(tester);

    final newerTop = tester.getTopLeft(find.text('2026-07-26').first).dy;
    final olderTop = tester.getTopLeft(find.text('2026-07-24').first).dy;
    expect(newerTop, lessThan(olderTop));
  });

  testWidgets('Quick Water and normal meal both render', (tester) async {
    _seed(database, _meal(id: 'water', date: '2026-07-26', waterMl: 500));
    _seed(database, _meal(id: 'meal', date: '2026-07-26'));

    await _pumpPage(tester);

    expect(find.text('Water'), findsOneWidget);
    expect(find.text('500 ml'), findsOneWidget);
    expect(find.text('BREAKFAST'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets('mixed v1 and v2 history is grouped by operation date', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    _seed(
      database,
      _meal(id: 'current-water', date: '2026-09-01', waterMl: 500),
    );
    _seed(database, _meal(id: 'previous-food', date: '2026-08-31'));
    _seedV2(
      database,
      mealId: '66666666-6666-4666-8666-666666666666',
      foodReferenceId: null,
      name: 'Current Food',
      localDate: '2026-09-01',
    );
    _seedV2(
      database,
      mealId: '77777777-7777-4777-8777-777777777777',
      foodReferenceId: null,
      name: 'Previous Food',
      localDate: '2026-08-31',
    );

    await _pumpPage(tester);

    final currentGroup = find.byKey(
      const ValueKey('food-history-date-2026-09-01'),
    );
    final previousGroup = find.byKey(
      const ValueKey('food-history-date-2026-08-31'),
    );
    expect(currentGroup, findsOneWidget);
    expect(previousGroup, findsOneWidget);
    expect(
      tester.getTopLeft(currentGroup).dy,
      lessThan(tester.getTopLeft(previousGroup).dy),
    );
    expect(
      find.descendant(of: currentGroup, matching: find.text('500 ml')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: currentGroup, matching: find.text('Current Food')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: previousGroup, matching: find.text('Rice')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: previousGroup, matching: find.text('Previous Food')),
      findsOneWidget,
    );
  });

  testWidgets('date header opens daily nutrition analysis for that date', (
    tester,
  ) async {
    _seed(database, _meal(id: 'meal', date: '2026-07-26'));

    await _pumpPage(tester);
    await tester.tap(
      find.byKey(const ValueKey('open-daily-nutrition-analysis-2026-07-26')),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('DAILY ENERGY'), findsOneWidget);
    expect(find.text('NUTRIENT MONITOR'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('MEAL DISTRIBUTION'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('ADJUSTMENT / REVIEW'), findsOneWidget);
  });

  testWidgets('measured food shows amount and calculated nutrition', (
    tester,
  ) async {
    _seed(
      database,
      MealData(
        id: 'measured',
        date: '2026-07-26',
        mealType: 'Lunch',
        items: const [
          FoodItem(
            name: 'Chicken',
            calories: 165,
            protein: 31,
            fat: 3.6,
            carbohydrate: 0,
            amount: 250,
            baseAmount: 100,
            baseUnit: FoodBaseUnit.g,
          ),
        ],
        memo: '',
      ),
    );

    await _pumpPage(tester);

    expect(find.text('Chicken  250g'), findsOneWidget);
    expect(find.textContaining('413 kcal'), findsOneWidget);
    expect(find.textContaining('P 77.5'), findsOneWidget);
  });

  testWidgets('v2 history resolves thumbnail only through Food Master ID', (
    tester,
  ) async {
    final entry = _catalog(FoodVisualKey.meat);
    database.seed(
      IndexedDbStoreNames.foodCatalogRecords,
      entry.foodId,
      entry.toJson(),
    );
    _seedV2(database, foodReferenceId: entry.foodId, name: 'Linked Food');

    await _pumpPage(tester);

    expect(find.text('Linked Food'), findsOneWidget);
    expect(find.byKey(const ValueKey('food-thumbnail-meat')), findsOneWidget);
    expect(find.text('ADD TO FOOD DATABASE'), findsNothing);
  });

  testWidgets('legacy and unlinked v2 history use generic fallback', (
    tester,
  ) async {
    _seed(database, _meal(id: 'legacy', date: '2026-07-25'));
    _seedV2(database, foodReferenceId: null, name: 'Unlinked Food');

    await _pumpPage(tester);

    expect(find.text('Unlinked Food'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('food-thumbnail-fallback')),
      findsNWidgets(2),
    );
    expect(find.text('ADD TO FOOD DATABASE'), findsNWidgets(2));
  });

  testWidgets('v2 delete removes only the selected Formal meal', (
    tester,
  ) async {
    _seedV2(database, foodReferenceId: null, name: 'Delete Target');
    _seedV2(
      database,
      mealId: '66666666-6666-4666-8666-666666666666',
      foodReferenceId: null,
      name: 'Keep Target',
    );
    await _pumpPage(tester);

    await tester.tap(
      find.byKey(
        const ValueKey('delete-v2-meal-44444444-4444-4444-8444-444444444444'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Target'), findsNothing);
    expect(find.text('Keep Target'), findsOneWidget);
    expect(
      await AppRepositoryRegistry.container.dailyMealsV2.readById(
        '44444444-4444-4444-8444-444444444444',
      ),
      isNull,
    );
  });

  testWidgets('v2 delete failure keeps record visible', (tester) async {
    _seedV2(database, foodReferenceId: null, name: 'Retry Target');
    await _pumpPage(tester);
    database.failNextTransactionWith = StateError('delete failed');

    await tester.tap(
      find.byKey(
        const ValueKey('delete-v2-meal-44444444-4444-4444-8444-444444444444'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除'));
    await tester.pumpAndSettle();

    expect(find.text('Retry Target'), findsOneWidget);
    expect(find.text('MEAL DELETE FAILED'), findsOneWidget);
    expect(
      await AppRepositoryRegistry.container.dailyMealsV2.readById(
        '44444444-4444-4444-8444-444444444444',
      ),
      isNotNull,
    );
  });

  testWidgets('v2 delete respects the finalized operation-date lock', (
    tester,
  ) async {
    _seedV2(database, foodReferenceId: null, name: 'Locked Target');
    final state = database.rawRecord('operation_state', 'current')!;
    database.seed('operation_state', 'current', {
      ...state,
      'phase': 'finalizing',
      'activeAttempt': {
        'idempotencyKey': 'delete-lock-test',
        'targetLocalDate': '2026-07-26',
        'startedAt': '2026-07-26T12:00:00.000Z',
        'confirmationId': null,
        'confirmationDigest': null,
        'backupPackageDigest': null,
        'backupGeneratedAt': null,
        'failureCode': null,
      },
    });
    await _pumpPage(tester);

    await tester.tap(
      find.byKey(
        const ValueKey('delete-v2-meal-44444444-4444-4444-8444-444444444444'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除'));
    await tester.pumpAndSettle();

    expect(find.text('Locked Target'), findsOneWidget);
    expect(find.textContaining('この日のログは確定済みです'), findsOneWidget);
    expect(
      await AppRepositoryRegistry.container.dailyMealsV2.readById(
        '44444444-4444-4444-8444-444444444444',
      ),
      isNotNull,
    );
  });

  testWidgets(
    'BASE CAMP catalog CTA registers once and shows a disabled result',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = DeviceSettingsController.instance;
      final old = settings.value;
      addTearDown(() => settings.update(old));
      final linked = _catalog(FoodVisualKey.meat);
      database.seed(
        IndexedDbStoreNames.foodCatalogRecords,
        linked.foodId,
        linked.toJson(),
      );
      _seedV2(
        database,
        foodReferenceId: linked.foodId,
        name: 'Already registered',
      );
      _seed(database, _meal(id: 'legacy-cta', date: '2026-07-26'));
      await tester.pumpWidget(
        MaterialApp(
          theme: BaseCampRetroTheme.apply(ThemeData.dark()),
          home: const FoodHistoryPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      final action = find.widgetWithText(
        OutlinedButton,
        'ADD TO FOOD DATABASE',
      );
      await tester.ensureVisible(action);
      expect(action, findsOneWidget);
      final original = tester.getSize(action);
      expect(original.height, greaterThanOrEqualTo(44));
      settings.update(
        old.copyWith(baseCampLcdNegative: !old.baseCampLcdNegative),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(action), original);
      final pressed = tester.widget<OutlinedButton>(action).onPressed!;
      pressed();
      pressed();
      await tester.pumpAndSettle();
      expect(find.byType(FoodCatalogEditorPage), findsOneWidget);
      expect(
        tester
            .widget<FoodCatalogEditorPage>(find.byType(FoodCatalogEditorPage))
            .supply,
        isTrue,
      );
      await tester.tap(
        find.byKey(const ValueKey('food-catalog-thumbnail-change')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('food-thumbnail-choice-grain')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('DONE'));
      await tester.pumpAndSettle();
      final save = find.text('SAVE');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(FoodCatalogEditorPage), findsNothing);
      expect(find.text('食品DB登録後の反映'), findsNothing);
      expect(find.text('ADD TO FOOD DATABASE'), findsNothing);
      final registered = find.widgetWithText(OutlinedButton, 'REGISTERED');
      expect(registered, findsOneWidget);
      expect(tester.widget<OutlinedButton>(registered).onPressed, isNull);
      expect(
        await AppRepositoryRegistry.container.foodCatalog.list(),
        hasLength(2),
      );
      final registrationKey = FoodHistoryCatalogRegistrationStore.legacyItemKey(
        'legacy-cta',
        0,
      );
      expect(
        (await FoodHistoryCatalogRegistrationStore.readReflections())[registrationKey],
        FoodHistoryReflectionChoice.thumbnailOnly,
      );
      expect(
        tester
            .widgetList<FoodThumbnail>(find.byType(FoodThumbnail))
            .any((thumbnail) => thumbnail.visualKey == FoodVisualKey.grain),
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: BaseCampRetroTheme.apply(ThemeData.dark()),
          home: const FoodHistoryPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      expect(find.text('ADD TO FOOD DATABASE'), findsNothing);
      expect(find.text('REGISTERED'), findsOneWidget);
      expect(
        tester
            .widgetList<FoodThumbnail>(find.byType(FoodThumbnail))
            .any((thumbnail) => thumbnail.visualKey == FoodVisualKey.grain),
        isTrue,
      );
    },
  );

  testWidgets('archived Food Master linkage exposes add action', (
    tester,
  ) async {
    final entry = FoodCatalogEntry.fromJson({
      ..._catalog(FoodVisualKey.meat).toJson(),
      'isArchived': true,
    });
    database.seed(
      IndexedDbStoreNames.foodCatalogRecords,
      entry.foodId,
      entry.toJson(),
    );
    _seedV2(database, foodReferenceId: entry.foodId, name: 'Archived Link');

    await _pumpPage(tester);

    expect(find.text('ADD TO FOOD DATABASE'), findsOneWidget);
  });

  testWidgets(
    'canceling catalog reflection keeps record unchanged and can be reopened',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _seed(database, _meal(id: 'legacy-cancel', date: '2026-07-26'));
      await tester.pumpWidget(
        MaterialApp(
          theme: BaseCampRetroTheme.apply(ThemeData.dark()),
          home: const FoodHistoryPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      final action = find.widgetWithText(
        OutlinedButton,
        'ADD TO FOOD DATABASE',
      );
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Different Rice');
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(find.text('食品DB登録後の反映'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('food-reflection-cancel')),
      );
      await tester.tap(find.byKey(const ValueKey('food-reflection-cancel')));
      await tester.pumpAndSettle();

      final key = FoodHistoryCatalogRegistrationStore.legacyItemKey(
        'legacy-cancel',
        0,
      );
      expect(
        await FoodHistoryCatalogRegistrationStore.readReflections(),
        isNot(contains(key)),
      );
      expect(await FoodRepository.getAll(), hasLength(1));
      final savedMeal = (await FoodRepository.getAll()).single;
      expect(savedMeal.id, 'legacy-cancel');
      expect(savedMeal.items.single.name, 'Rice');
      expect(
        await FoodHistoryCatalogRegistrationStore.readAll(),
        containsPair(key, isNotEmpty),
      );
      final chooseAgain = find.text('反映方法を選択');
      expect(chooseAgain, findsOneWidget);
      await tester.ensureVisible(chooseAgain);
      await tester.tap(chooseAgain);
      await tester.pumpAndSettle();
      expect(find.text('食品DB登録後の反映'), findsOneWidget);
      final databaseOnly = find.byKey(
        const ValueKey('food-reflection-database-only'),
      );
      await tester.ensureVisible(databaseOnly);
      await tester.tap(databaseOnly);
      await tester.pumpAndSettle();
      expect(find.text('REGISTERED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('BASE CAMP V2 history registration opens the supply editor', (
    tester,
  ) async {
    _seedV2(database, foodReferenceId: null, name: 'V2 history item');
    final mealId = '44444444-4444-4444-8444-444444444444';
    final original = await AppRepositoryRegistry.container.dailyMealsV2
        .readById(mealId);
    await tester.pumpWidget(
      MaterialApp(
        theme: BaseCampRetroTheme.apply(ThemeData.dark()),
        home: const FoodHistoryPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('V2 history item'));
    await tester.pumpAndSettle();
    final action = find.widgetWithText(OutlinedButton, 'ADD TO FOOD DATABASE');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(FoodCatalogEditorPage), findsOneWidget);
    expect(
      tester
          .widget<FoodCatalogEditorPage>(find.byType(FoodCatalogEditorPage))
          .supply,
      isTrue,
    );
    final save = find.text('SAVE');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('食品DB登録後の反映'), findsOneWidget);
    final databaseOnly = find.byKey(
      const ValueKey('food-reflection-database-only'),
    );
    await tester.ensureVisible(databaseOnly);
    await tester.tap(databaseOnly);
    await tester.pumpAndSettle();
    final updated = await AppRepositoryRegistry.container.dailyMealsV2.readById(
      mealId,
    );
    expect(updated?.toJson(), original?.toJson());
    final registrationKey = FoodHistoryCatalogRegistrationStore.v2ItemKey(
      mealId,
      '55555555-5555-4555-8555-555555555555',
    );
    expect(
      (await FoodHistoryCatalogRegistrationStore.readReflections())[registrationKey],
      FoodHistoryReflectionChoice.databaseOnly,
    );
    expect(find.text('REGISTERED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('V2 substantive reflection updates only the selected item', (
    tester,
  ) async {
    _seedV2(database, foodReferenceId: null, name: 'V2 history item');
    const mealId = '44444444-4444-4444-8444-444444444444';
    const itemId = '55555555-5555-4555-8555-555555555555';
    final original = await AppRepositoryRegistry.container.dailyMealsV2
        .readById(mealId);
    await tester.pumpWidget(
      MaterialApp(
        theme: BaseCampRetroTheme.apply(ThemeData.dark()),
        home: const FoodHistoryPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('V2 history item'));
    await tester.pumpAndSettle();
    final action = find.widgetWithText(OutlinedButton, 'ADD TO FOOD DATABASE');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Updated V2 food');
    final save = find.text('SAVE');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('食品DB登録後の反映'), findsOneWidget);
    expect(find.text('名称'), findsOneWidget);
    expect(find.text('カテゴリ'), findsOneWidget);
    expect(find.text('ブランド'), findsNothing);
    final recordUpdate = find.byKey(
      const ValueKey('food-reflection-record-update'),
    );
    await tester.ensureVisible(recordUpdate);
    await tester.tap(recordUpdate);
    await tester.pumpAndSettle();

    final updated = await AppRepositoryRegistry.container.dailyMealsV2.readById(
      mealId,
    );
    expect(updated?.mealId, original?.mealId);
    expect(updated?.items, hasLength(1));
    expect(updated?.items.single.mealItemId, itemId);
    expect(updated?.items.single.nameSnapshot, 'Updated V2 food');
    expect(updated?.items.single.foodReferenceId, isNotNull);
    expect(updated?.items.single.nutritionConsumed.calories, 200);
    final key = FoodHistoryCatalogRegistrationStore.v2ItemKey(mealId, itemId);
    expect(
      (await FoodHistoryCatalogRegistrationStore.readReflections())[key],
      FoodHistoryReflectionChoice.recordUpdated,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('active Recipe Master linkage hides add action', (tester) async {
    final recipe = _recipe();
    database.seed(
      IndexedDbStoreNames.foodRecipeRecords,
      recipe.recipeId,
      recipe.toJson(),
    );
    _seedV2(
      database,
      foodReferenceId: null,
      recipeReferenceId: recipe.recipeId,
      name: recipe.name,
    );

    await _pumpPage(tester);

    expect(find.text('ADD TO FOOD DATABASE'), findsNothing);
  });

  testWidgets('archived Recipe Master linkage exposes add action', (
    tester,
  ) async {
    final recipe = FoodRecipeDefinition.fromJson({
      ..._recipe().toJson(),
      'isArchived': true,
    });
    database.seed(
      IndexedDbStoreNames.foodRecipeRecords,
      recipe.recipeId,
      recipe.toJson(),
    );
    _seedV2(
      database,
      foodReferenceId: null,
      recipeReferenceId: recipe.recipeId,
      name: recipe.name,
    );

    await _pumpPage(tester);

    expect(find.text('ADD TO FOOD DATABASE'), findsOneWidget);
  });

  testWidgets('same Food name without stable linkage remains unregistered', (
    tester,
  ) async {
    final entry = _catalog(FoodVisualKey.meat);
    database.seed(
      IndexedDbStoreNames.foodCatalogRecords,
      entry.foodId,
      entry.toJson(),
    );
    _seedV2(database, foodReferenceId: null, name: entry.name);

    await _pumpPage(tester);

    expect(find.text('ADD TO FOOD DATABASE'), findsOneWidget);
  });

  testWidgets('repository error replaces spinner with error and Retry', (
    tester,
  ) async {
    database.seed(IndexedDbStoreNames.foodRecords, 'food:bad', {
      'id': 'food:bad',
      'recordVersion': 999,
    });

    await _pumpPage(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Unable to load food records.'), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);
    expect(find.text('No meal records.'), findsNothing);
  });

  testWidgets('Retry uses the same loader and can recover', (tester) async {
    database.seed(IndexedDbStoreNames.foodRecords, 'food:bad', {
      'id': 'food:bad',
      'recordVersion': 999,
    });
    await _pumpPage(tester);
    await database.deleteById(IndexedDbStoreNames.foodRecords, 'food:bad');
    _seed(database, _meal(id: 'recovered', date: '2026-07-26'));

    await tester.tap(find.text('RETRY'));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load food records.'), findsNothing);
    expect(find.text('BREAKFAST'), findsOneWidget);
  });

  testWidgets('disposing before read completion does not call setState', (
    tester,
  ) async {
    final delayedDatabase = _DelayedFoodDatabase();
    AppRepositoryRegistry.install(
      AppRepositoryContainer.indexedDb(delayedDatabase),
    );
    await tester.pumpWidget(const MaterialApp(home: FoodHistoryPage()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    delayedDatabase.complete(const []);
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Food Record uses the canonical meal label without mutation', (
    tester,
  ) async {
    final meal = _meal(
      id: 'imported-dinner',
      date: '2026-07-26',
      mealType: '夕食',
    );
    _seed(database, meal);

    await _pumpPage(tester);

    expect(find.text('DINNER'), findsOneWidget);
    expect(meal.mealType, '夕食');
  });

  testWidgets('contributor food names wrap to two lines with ellipsis', (
    tester,
  ) async {
    const foodName = 'ほっともっと にんにく香る特製醤油だれ 牛キャベ丼（目玉焼き）ごはん並盛';
    await tester.pumpWidget(
      MaterialApp(
        home: const Scaffold(
          body: SizedBox(
            width: 180,
            child: NutritionContributorCard(
              metric: NutritionVisualMetric.calories,
              foodName: foodName,
              value: 738,
              unit: 'kcal',
              sharePercent: 25,
            ),
          ),
        ),
      ),
    );

    final name = tester.widget<Text>(find.text(foodName));
    expect(name.maxLines, 2);
    expect(name.overflow, TextOverflow.ellipsis);
    expect(name.style?.fontSize, 14);
    expect(name.style?.height, 1.25);
    expect(find.text('25% of CALORIES'), findsOneWidget);
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('nutrition-contributor-name-calories')),
          )
          .height,
      58,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('contributor name box keeps short names naturally centered', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 180,
            child: NutritionContributorCard(
              metric: NutritionVisualMetric.protein,
              foodName: 'ゆで卵（L）',
              value: 12,
              unit: 'g',
            ),
          ),
        ),
      ),
    );

    final name = tester.widget<Text>(find.text('ゆで卵（L）'));
    expect(name.maxLines, 2);
    expect(name.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('daily PFC rows use dot label gram percent ordering', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: FoodPfcBalanceCard(
              keyPrefix: 'daily-analysis-pfc',
              nutrition: NutritionSnapshot(
                calories: 170,
                protein: 10,
                fat: 10,
                carbohydrate: 10,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('daily-analysis-pfc-donut')),
      findsOneWidget,
    );
    for (final label in ['PROTEIN', 'FAT', 'CARBOHYDRATE']) {
      expect(
        find.byKey(ValueKey('daily-analysis-pfc-$label-dot')),
        findsOneWidget,
      );
    }
    expect(find.text('10 g'), findsNWidgets(3));
    expect(find.text('24%'), findsNWidgets(2));
    expect(find.text('53%'), findsOneWidget);
    final dot = tester.getRect(
      find.byKey(const ValueKey('daily-analysis-pfc-PROTEIN-dot')),
    );
    final label = tester.getRect(find.text('PROTEIN'));
    final grams = tester.getRect(find.text('10 g').first);
    final percent = tester.getRect(find.text('24%').first);
    expect(dot.right, lessThanOrEqualTo(label.left));
    expect(label.right, lessThanOrEqualTo(grams.left));
    expect(grams.right, lessThanOrEqualTo(percent.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('carbohydrate contributor shortens its share label to CARB', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 180,
            child: NutritionContributorCard(
              metric: NutritionVisualMetric.carbohydrate,
              foodName: 'Rice',
              value: 45,
              unit: 'g',
              sharePercent: 25,
            ),
          ),
        ),
      ),
    );

    expect(find.text('25% of CARB'), findsOneWidget);
    expect(find.text('25% of CARBOHYDRATE'), findsNothing);
  });
}

Future<void> _pumpPage(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: FoodHistoryPage()));
  await tester.pumpAndSettle();
}

MealData _meal({
  required String id,
  required String date,
  double? waterMl,
  String? mealType,
}) {
  return MealData(
    id: id,
    date: date,
    mealType: waterMl == null ? mealType ?? 'Breakfast' : 'Water',
    items: waterMl == null
        ? const [
            FoodItem(
              name: 'Rice',
              calories: 200,
              protein: 4,
              fat: 1,
              carbohydrate: 45,
            ),
          ]
        : const [],
    memo: '',
    waterMl: waterMl,
  );
}

void _seed(FakeIndexedDbDatabase database, MealData meal) {
  final timestamp = DateTime.utc(2026, 7, 26);
  final record = PersistedFoodRecord(
    id: PersistedFoodRecord.envelopeId(meal.id),
    localDate: PersistedFoodRecord.localDateFromMealDate(meal.date),
    createdAt: timestamp,
    updatedAt: timestamp,
    data: meal,
  ).toRecord();
  database.seed(
    IndexedDbStoreNames.foodRecords,
    record['id']! as String,
    record,
  );
}

void _seedV2(
  FakeIndexedDbDatabase database, {
  String mealId = '44444444-4444-4444-8444-444444444444',
  required String? foodReferenceId,
  String? recipeReferenceId,
  required String name,
  String localDate = '2026-07-26',
}) {
  final timestamp = DateTime.parse('${localDate}T10:00:00.000Z');
  final meal = DailyMealV2(
    mealId: mealId,
    localDate: localDate,
    mealType: DailyMealTypeV2.lunch,
    items: [
      DailyMealItemSnapshot(
        mealItemId: '55555555-5555-4555-8555-555555555555',
        foodReferenceId: foodReferenceId,
        recipeReferenceId: recipeReferenceId,
        nameSnapshot: name,
        quantity: FoodQuantityDefinition(
          value: 1,
          unit: FoodQuantityUnit.serving,
        ),
        nutritionPerBase: NutritionSnapshot(
          calories: 200,
          protein: 4,
          fat: 1,
          carbohydrate: 45,
        ),
        nutritionConsumed: NutritionSnapshot(
          calories: 200,
          protein: 4,
          fat: 1,
          carbohydrate: 45,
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
  final record = PersistedDailyMealV2Record.fromMeal(meal).toRecord();
  database.seed(
    IndexedDbStoreNames.foodRecords,
    record['id']! as String,
    record,
  );
}

FoodCatalogEntry _catalog(FoodVisualKey visualKey) {
  final timestamp = DateTime.utc(2026, 7, 26);
  return FoodCatalogEntry(
    foodId: '11111111-1111-4111-8111-111111111111',
    name: 'Linked Food',
    category: FoodCatalogCategory.ingredient,
    visualKey: visualKey,
    baseQuantity: FoodQuantityDefinition(
      value: 100,
      unit: FoodQuantityUnit.gram,
    ),
    nutrition: NutritionSnapshot(calories: 200),
    nutritionStatus: NutritionStatus.declared,
    provenance: FoodDataProvenance(
      sourceType: FoodProvenanceSourceType.userInput,
      capturedAt: timestamp,
    ),
    isArchived: false,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

FoodRecipeDefinition _recipe() {
  final timestamp = DateTime.utc(2026, 7, 26);
  return FoodRecipeDefinition(
    recipeId: '77777777-7777-4777-8777-777777777777',
    name: 'Linked Recipe',
    ingredients: [
      RecipeIngredientV2(
        ingredientId: '88888888-8888-4888-8888-888888888888',
        nameSnapshot: 'Ingredient',
        quantity: FoodQuantityDefinition(
          value: 100,
          unit: FoodQuantityUnit.gram,
        ),
        nutritionSnapshot: NutritionSnapshot(calories: 200),
        nutritionStatus: NutritionStatus.declared,
        provenanceSnapshot: FoodDataProvenance(
          sourceType: FoodProvenanceSourceType.userInput,
          capturedAt: timestamp,
        ),
        sortOrder: 0,
      ),
    ],
    yieldQuantity: FoodQuantityDefinition(
      value: 1,
      unit: FoodQuantityUnit.serving,
    ),
    servingCount: 1,
    nutrition: NutritionSnapshot(calories: 200),
    nutritionStatus: NutritionStatus.calculated,
    provenance: FoodDataProvenance(
      sourceType: FoodProvenanceSourceType.recipeCalculation,
      capturedAt: timestamp,
    ),
    isArchived: false,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

class _DelayedFoodDatabase extends FakeIndexedDbDatabase {
  final _completer = Completer<List<Map<String, Object?>>>();

  @override
  Future<List<Map<String, Object?>>> findAll(String storeName) {
    if (storeName == IndexedDbStoreNames.foodRecords) {
      return _completer.future;
    }
    return super.findAll(storeName);
  }

  void complete(List<Map<String, Object?>> records) {
    _completer.complete(records);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/features/food/food_catalog_page.dart';
import 'package:or_app/features/food/food_page.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/repository/food_catalog_repository.dart';
import 'package:or_app/features/food/widgets/food_pfc_balance_card.dart';
import 'package:or_app/features/food/widgets/food_thumbnail.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  testWidgets('food database segmented tabs emit CURSOR once per change', (
    tester,
  ) async {
    AppRepositoryRegistry.install(
      AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase()),
    );
    addTearDown(AppRepositoryRegistry.resetForTesting);
    final audio = _RecordingTouchRippleAudio();
    var rippleEvents = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          onRippleEventCreated: (_) => rippleEvents++,
          child: const FoodCatalogPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('food-database-type')), findsOneWidget);
    await tester.tap(find.text('RECIPE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MEAL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FOOD'));
    await tester.pumpAndSettle();

    expect(
      audio.played,
      orderedEquals(List.filled(3, TouchFeedbackSound.cursor)),
    );
    expect(rippleEvents, 0);
  });

  testWidgets('FOOD keeps Continuous Circulation fixed without selector UI', (
    tester,
  ) async {
    final audio = _RecordingTouchRippleAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(audio: audio, child: const FoodPage()),
      ),
    );

    expect(find.text('CONTINUOUS CIRCULATION'), findsNothing);
    expect(find.text('METABOLIC CELLS'), findsNothing);
    expect(find.text('THERMAL CURRENT'), findsNothing);
    expect(audio.played, isEmpty);
  });

  testWidgets('category filters emit CURSOR only for a changed selection', (
    tester,
  ) async {
    final audio = _RecordingTouchRippleAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          child: FoodCatalogPage(
            repository: _MemoryCatalogRepository(const []),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final all = find.byKey(const ValueKey('food-category-filter-all'));
    final ingredient = find.byKey(
      const ValueKey('food-category-filter-ingredient'),
    );
    final scroll = find.byKey(const ValueKey('food-category-filter-scroll'));

    await tester.tap(all);
    await tester.pump();
    await tester.drag(scroll, const Offset(-80, 0));
    await tester.pump();
    expect(audio.played, isEmpty);

    await tester.tap(ingredient);
    await tester.pump();
    await tester.tap(ingredient);
    await tester.pump();
    expect(audio.played, [TouchFeedbackSound.cursor]);

    final databaseType = find.byKey(const ValueKey('food-database-type'));
    await tester.tap(
      find.descendant(of: databaseType, matching: find.text('RECIPE')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: databaseType, matching: find.text('FOOD')),
    );
    await tester.pumpAndSettle();
    expect(
      audio.played.where((sound) => sound == TouchFeedbackSound.cursor),
      hasLength(3),
      reason: 'Only the changed category and two tab transitions emit CURSOR.',
    );
  });
  testWidgets('food database uses Japanese human-facing description', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: FoodPage()));

    expect(find.text('食品・商品情報と栄養データを登録し、\n食事記録で再利用できます。'), findsOneWidget);
    expect(
      find.text('Reusable food, package, and nutrition reference data.'),
      findsNothing,
    );
  });

  testWidgets(
    'database controls and result cards use separate glass surfaces',
    (tester) async {
      final repository = _MemoryCatalogRepository([
        _entry(id: '11111111-1111-4111-8111-111111111111', name: 'Glass Food'),
      ]);
      await tester.pumpWidget(
        MaterialApp(home: FoodCatalogPage(repository: repository)),
      );
      await tester.pumpAndSettle();

      final controls = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('food-database-controls-glass')),
      );
      final controlsDecoration = controls.decoration as BoxDecoration;
      expect(controlsDecoration.color, const Color(0x66141B24));

      final cards = tester.widgetList<Material>(find.byType(Material));
      final card = cards.singleWhere(
        (material) => material.color == const Color(0xA8141B24),
      );
      expect(card.shape, isA<RoundedRectangleBorder>());
      expect(
        find.byKey(const ValueKey('food-category-filter-scroll')),
        findsOneWidget,
      );
      expect(find.text('Glass Food'), findsOneWidget);
    },
  );

  testWidgets('database glass leaves the food ambient visible at 390dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _MemoryCatalogRepository([
      _entry(
        id: '11111111-1111-4111-8111-111111111111',
        name: '長い名前でもカード情報が読み取れる食品データベース項目',
        category: FoodCatalogCategory.packagedFood,
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(FoodCatalogPage),
      matchesGoldenFile('goldens/food_catalog_glass_v11.png'),
    );
  });

  testWidgets('catalog category is presented in Japanese without enum names', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );

    expect(find.text('市販・包装食品'), findsOneWidget);
    expect(find.text('PACKAGEDFOOD'), findsNothing);
    expect(find.text('BARCODE FORMAT'), findsNothing);

    await tester.tap(find.text('市販・包装食品'));
    await tester.pumpAndSettle();
    for (final label in ['食材', '調理済み食品', '市販・包装食品', '飲料']) {
      expect(find.text(label), findsWidgets);
    }
  });

  testWidgets('catalog nutrition toolbar moves touch focus without saving', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );

    final calories = find.widgetWithText(TextField, 'CALORIES');
    final protein = find.widgetWithText(TextField, 'PROTEIN');
    await tester.ensureVisible(calories);
    await tester.tap(calories);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('food-nutrition-focus-toolbar')),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('food-nutrition-focus-toolbar')),
    );
    await tester.enterText(calories, '123');
    await tester.tap(find.byKey(const ValueKey('food-nutrition-focus-next')));
    await tester.pump();
    expect(tester.widget<TextField>(protein).focusNode?.hasFocus, isTrue);
    await tester.tap(find.byKey(const ValueKey('food-nutrition-focus-done')));
    await tester.pump();
    expect(tester.widget<TextField>(calories).controller?.text, '123');
    expect((await repository.list()), isEmpty);
  });

  testWidgets('searches name brand and barcode and excludes archived entries', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository([
      _entry(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Rice',
        brand: 'OR Foods',
        barcode: '04901234567890',
      ),
      _entry(
        id: '22222222-2222-4222-8222-222222222222',
        name: 'Archived',
        archived: true,
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Archived'), findsNothing);
    for (final query in ['rice', 'or foods', '0490123']) {
      await tester.enterText(
        find.byKey(const ValueKey('food-catalog-search')),
        query,
      );
      await tester.pump();
      expect(find.text('Rice'), findsOneWidget);
    }
    await tester.enterText(
      find.byKey(const ValueKey('food-catalog-search')),
      'missing',
    );
    await tester.pump();
    expect(find.text('食品が見つかりません'), findsOneWidget);
  });

  testWidgets('database controls use the normal item gap before first card', (
    tester,
  ) async {
    const id = '11111111-1111-4111-8111-111111111111';
    final repository = _MemoryCatalogRepository([_entry(id: id, name: 'Rice')]);
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    final controls = tester.getRect(
      find.byKey(const ValueKey('food-database-controls-glass')),
    );
    final firstCard = tester.getRect(
      find.byKey(const ValueKey('food-catalog-card-$id')),
    );
    expect(firstCard.top - controls.bottom, closeTo(10, .01));

    await tester.enterText(
      find.byKey(const ValueKey('food-catalog-search')),
      'missing',
    );
    await tester.pump();
    expect(find.text('食品が見つかりません'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'food category filters combine with catalog search and reset on view change',
    (tester) async {
      AppRepositoryRegistry.install(
        AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase()),
      );
      addTearDown(AppRepositoryRegistry.resetForTesting);
      final repository = _MemoryCatalogRepository([
        _entry(
          id: '11111111-1111-4111-8111-111111111111',
          name: 'Shared Soup',
          category: FoodCatalogCategory.ingredient,
          brand: 'Fresh Farm',
        ),
        _entry(
          id: '22222222-2222-4222-8222-222222222222',
          name: 'Shared Soup',
          category: FoodCatalogCategory.preparedFood,
        ),
        _entry(
          id: '33333333-3333-4333-8333-333333333333',
          name: 'Package Meal',
          category: FoodCatalogCategory.packagedFood,
          barcode: '04901234567890',
        ),
        _entry(
          id: '44444444-4444-4444-8444-444444444444',
          name: 'Tea',
          category: FoodCatalogCategory.beverage,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(home: FoodCatalogPage(repository: repository)),
      );
      await tester.pumpAndSettle();

      for (final key in [
        'all',
        'ingredient',
        'preparedFood',
        'packagedFood',
        'beverage',
      ]) {
        expect(
          find.byKey(ValueKey('food-category-filter-$key')),
          findsOneWidget,
        );
      }
      expect(find.text('Shared Soup'), findsNWidgets(2));

      for (final category in [
        (key: 'ingredient', name: 'Shared Soup'),
        (key: 'preparedFood', name: 'Shared Soup'),
        (key: 'packagedFood', name: 'Package Meal'),
        (key: 'beverage', name: 'Tea'),
      ]) {
        await tester.tap(
          find.byKey(ValueKey('food-category-filter-${category.key}')),
        );
        await tester.pump();
        expect(find.text(category.name), findsOneWidget);
      }

      await tester.tap(
        find.byKey(const ValueKey('food-category-filter-ingredient')),
      );
      await tester.pump();
      expect(find.text('Shared Soup'), findsOneWidget);
      expect(find.text('Tea'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('food-catalog-search')),
        'fresh farm',
      );
      await tester.pump();
      expect(find.text('Shared Soup'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('food-category-filter-preparedFood')),
      );
      await tester.pump();
      expect(find.text('食品が見つかりません'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('food-catalog-search')),
        '0490123',
      );
      await tester.tap(
        find.byKey(const ValueKey('food-category-filter-packagedFood')),
      );
      await tester.pump();
      expect(find.text('Package Meal'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('food-category-filter-all')));
      await tester.pump();
      expect(find.text('Package Meal'), findsOneWidget);

      await tester.tap(find.text('RECIPE'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('food-category-filter-all')),
        findsNothing,
      );
      await tester.tap(find.text('FOOD'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('food-category-filter-all')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'SEARCH NAME / BRAND / BARCODE'),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(
        (await repository.list()).map((entry) => entry.category),
        orderedEquals([
          FoodCatalogCategory.ingredient,
          FoodCatalogCategory.preparedFood,
          FoodCatalogCategory.packagedFood,
          FoodCatalogCategory.beverage,
        ]),
      );
    },
  );

  for (final width in [320.0, 375.0, 390.0, 430.0]) {
    testWidgets(
      'food category filters scroll without overflow at ${width.toInt()}px',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = _MemoryCatalogRepository([
          _entry(
            id: '11111111-1111-4111-8111-111111111111',
            name: 'Food',
            category: FoodCatalogCategory.packagedFood,
          ),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: FoodCatalogPage(repository: repository),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final packaged = find.byKey(
          const ValueKey('food-category-filter-packagedFood'),
        );
        await tester.ensureVisible(packaged);
        await tester.tap(packaged);
        await tester.pump();
        expect(find.text('Food'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('catalog list uses selected thumbnail and null fallback', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository([
      _entry(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Meat Food',
        category: FoodCatalogCategory.ingredient,
        visualKey: FoodVisualKey.meat,
        nutrition: NutritionSnapshot(
          calories: 33,
          protein: 1,
          fat: 0.1,
          carbohydrate: 8.4,
        ),
      ),
      _entry(id: '22222222-2222-4222-8222-222222222222', name: 'Unset Food'),
    ]);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('food-thumbnail-meat')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('food-thumbnail-fallback')),
      findsOneWidget,
    );
    expect(find.text('食材  100g'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey(
          'food-catalog-nutrition-11111111-1111-4111-8111-111111111111',
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('33 kcal'), findsOneWidget);
    expect(find.text('8.4 g'), findsOneWidget);
    expect(find.text('286 kcal'), findsOneWidget);
    expect(find.text('16.2 g'), findsOneWidget);
    expect(find.text('市販・包装食品  100g'), findsOneWidget);
    final primaryName = tester.widget<Text>(find.text('Meat Food'));
    final metadata = tester.widget<Text>(find.text('食材  100g'));
    expect(primaryName.style?.fontWeight, FontWeight.w700);
    expect(primaryName.style?.fontSize, greaterThan(metadata.style!.fontSize!));
    expect(metadata.style?.fontSize, 14);
    final calories = tester.widget<Text>(find.text('33 kcal'));
    final calorieSpans = (calories.textSpan! as TextSpan).children!
        .cast<TextSpan>()
        .toList();
    expect(calorieSpans.first.style?.fontSize, 15);
    expect(calorieSpans.first.style?.fontWeight, FontWeight.w600);
    expect(calorieSpans.first.style?.color, const Color(0xFFF1F7FF));
    expect(calorieSpans.last.style?.fontSize, 11);
    expect(calorieSpans.last.style?.fontWeight, FontWeight.w400);
    final carbohydrate = tester.widget<Text>(find.text('8.4 g'));
    final carbohydrateSpans = (carbohydrate.textSpan! as TextSpan).children!
        .cast<TextSpan>()
        .toList();
    expect(carbohydrateSpans.first.style?.fontSize, 13);
    expect(carbohydrateSpans.first.style?.color, const Color(0xFF9B8CFF));
    expect(carbohydrateSpans.last.style?.fontSize, 11);
    expect(carbohydrateSpans.first.style?.fontWeight, FontWeight.w600);
    final proteinSpans =
        (tester.widget<Text>(find.text('1 g')).textSpan! as TextSpan).children!
            .cast<TextSpan>()
            .toList();
    expect(proteinSpans.first.style?.fontSize, 13);
    expect(proteinSpans.first.style?.fontWeight, FontWeight.w600);
    expect(proteinSpans.first.style?.color, const Color(0xFF63D8FF));
    final fatSpans =
        (tester.widget<Text>(find.text('0.1 g')).textSpan! as TextSpan)
            .children!
            .cast<TextSpan>()
            .toList();
    expect(fatSpans.first.style?.fontSize, 13);
    expect(fatSpans.first.style?.fontWeight, FontWeight.w600);
    expect(fatSpans.first.style?.color, const Color(0xFF7EA8FF));
  });

  for (final width in [320.0, 375.0, 390.0, 430.0]) {
    testWidgets(
      'food nutrition metadata wraps without overflow at ${width.toInt()}px',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = _MemoryCatalogRepository([
          _entry(
            id: '11111111-1111-4111-8111-111111111111',
            name: '非常に長い市販・包装食品名でも読めるテスト食品',
            visualKey: FoodVisualKey.protein,
          ),
        ]);

        await tester.pumpWidget(
          MaterialApp(home: FoodCatalogPage(repository: repository)),
        );
        await tester.pumpAndSettle();

        final metadata = find.text('市販・包装食品  100g');
        expect(metadata, findsOneWidget);
        expect(
          find.byKey(
            const ValueKey(
              'food-catalog-nutrition-11111111-1111-4111-8111-111111111111',
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('286 kcal'), findsOneWidget);
        expect(find.text('12.2 g'), findsOneWidget);
        expect(find.text('19.3 g'), findsOneWidget);
        expect(find.text('16.2 g'), findsOneWidget);
        if (width == 390) {
          expect(tester.getSize(metadata).height, lessThan(20));
        }
        expect(
          find.byKey(const ValueKey('food-thumbnail-protein')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('BASE CAMP V13 fried thumbnail survives save and reopen', (
    tester,
  ) async {
    final original = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Long food name for thumbnail verification',
    );
    final repository = _MemoryCatalogRepository([original]);
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<void> open(FoodCatalogEntry entry) async {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('fuel-editor-app-${entry.visualKey?.stableId}'),
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BaseCampScreenEntry(
                      screen: BaseCampScreen.food,
                      child: FoodCatalogEditorPage(
                        repository: repository,
                        initialEntry: entry,
                        supply: true,
                      ),
                    ),
                  ),
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
    }

    await open(original);
    final change = find.byKey(const ValueKey('food-catalog-thumbnail-change'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await _tapThumbnailChoice(tester, 'friedFood');
    await tester.pumpAndSettle();
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    final saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.friedFood);
    await open(saved);
    expect(
      find.byKey(const ValueKey('food-thumbnail-friedFood')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('thumbnail selector exposes exact options and persists edits', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final original = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Visual Food',
    );
    final repository = _MemoryCatalogRepository([original]);

    Future<void> pumpEditor(FoodCatalogEntry entry) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open-food-editor'),
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => FoodCatalogEditorPage(
                    repository: repository,
                    initialEntry: entry,
                  ),
                ),
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-food-editor')));
      await tester.pumpAndSettle();
    }

    await pumpEditor(original);
    expect(find.text('NOT SET'), findsOneWidget);
    final change = find.byKey(const ValueKey('food-catalog-thumbnail-change'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(find.text('SELECT THUMBNAIL'), findsOneWidget);
    expect(
      tester
          .widget<GridView>(find.byType(GridView))
          .childrenDelegate
          .estimatedChildCount,
      19,
    );
    final expectedChoiceKeys = {
      'food-thumbnail-choice-not-set',
      for (final key in FoodVisualKey.values)
        if (key != FoodVisualKey.friedFood)
          'food-thumbnail-choice-${key.stableId}',
    };
    final seenChoiceKeys = <String>{};
    for (var page = 0; page < 8; page++) {
      for (final inkWell in tester.widgetList<InkWell>(find.byType(InkWell))) {
        final value = switch (inkWell.key) {
          ValueKey<String>(value: final value) => value,
          _ => null,
        };
        if (value != null && value.startsWith('food-thumbnail-choice-')) {
          seenChoiceKeys.add(value);
        }
      }
      if (seenChoiceKeys.containsAll(expectedChoiceKeys)) break;
      await tester.drag(find.byType(GridView), const Offset(0, -250));
      await tester.pumpAndSettle();
    }
    expect(seenChoiceKeys, containsAll(expectedChoiceKeys));
    await tester.drag(find.byType(GridView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-thumbnail-choice-meat')));
    await tester.pumpAndSettle();
    expect(find.text('MEAT'), findsOneWidget);
    expect(find.text('市販・包装食品'), findsOneWidget);
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    var saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.meat);
    expect(saved.category, FoodCatalogCategory.packagedFood);

    await pumpEditor(saved);
    final category = find.byType(DropdownButtonFormField<FoodCatalogCategory>);
    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.tap(find.text('飲料').last);
    await tester.pump();
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-thumbnail-choice-fish')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.fish);
    expect(saved.category, FoodCatalogCategory.beverage);

    await pumpEditor(saved);
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await _tapThumbnailChoice(tester, 'soup');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.soup);

    await pumpEditor(saved);
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await _tapThumbnailChoice(tester, 'surimi');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.surimi);

    await pumpEditor(saved);
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await _tapThumbnailChoice(tester, 'riceBall');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.riceBall);

    await pumpEditor(saved);
    expect(find.text('RICE BALL'), findsOneWidget);
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('food-thumbnail-choice-not-set')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    saved = (await repository.list()).single;
    expect(saved.visualKey, isNull);
    expect(saved.category, FoodCatalogCategory.beverage);
  });

  testWidgets('FUEL thumbnail can be selected, saved and reopened', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final original = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Fuel item',
    );
    final repository = _MemoryCatalogRepository([original]);

    Future<void> openEditor(FoodCatalogEntry entry) async {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('fuel-editor-app-${entry.visualKey?.stableId}'),
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  body: TextButton(
                    key: const ValueKey('open-fuel-editor'),
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FoodCatalogEditorPage(
                          repository: repository,
                          initialEntry: entry,
                        ),
                      ),
                    ),
                    child: const Text('OPEN'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-fuel-editor')));
      await tester.pumpAndSettle();
    }

    await openEditor(original);
    final change = find.byKey(const ValueKey('food-catalog-thumbnail-change'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('food-thumbnail-choice-protein')),
    );
    await tester.pump();
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    final proteinSaved = (await repository.list()).single;
    expect(proteinSaved.visualKey, FoodVisualKey.protein);

    await openEditor(proteinSaved);
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-thumbnail-choice-fuel')));
    await tester.pump();
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    final saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.fuel);

    await openEditor(saved);
    await tester.ensureVisible(
      find.byKey(const ValueKey('food-catalog-thumbnail-field')),
    );
    expect(find.text('FUEL'), findsOneWidget);
    expect(find.byKey(const ValueKey('food-thumbnail-fuel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FUEL thumbnail persists and renders in Standard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final original = _entry(
      id: '22222222-2222-4222-8222-222222222222',
      name: 'Standard fuel item',
    );
    final repository = _MemoryCatalogRepository([original]);

    Future<void> openEditor(FoodCatalogEntry entry) async {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('standard-fuel-editor-${entry.visualKey?.stableId}'),
          home: FoodCatalogEditorPage(
            repository: repository,
            initialEntry: entry,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await openEditor(original);
    final change = find.byKey(const ValueKey('food-catalog-thumbnail-change'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await _tapThumbnailChoice(tester, 'fuel');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    final saved = (await repository.list()).single;
    expect(saved.visualKey, FoodVisualKey.fuel);

    await openEditor(saved);
    expect(find.text('FUEL'), findsOneWidget);
    expect(find.byKey(const ValueKey('food-thumbnail-fuel')), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('thumbnail selector remains usable at 320px', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: _MemoryCatalogRepository(const []),
        ),
      ),
    );
    final change = find.byKey(const ValueKey('food-catalog-thumbnail-change'));
    await tester.ensureVisible(change);
    expect(
      find.byKey(const ValueKey('food-catalog-thumbnail-layout-compact')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('food-catalog-attributes-stacked')),
      findsOneWidget,
    );
    final heading = tester.widget<Text>(
      find.byKey(const ValueKey('food-catalog-thumbnail-label')),
    );
    expect(heading.maxLines, 1);
    expect(heading.softWrap, isFalse);
    expect(heading.overflow, isNot(TextOverflow.ellipsis));
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('food-catalog-thumbnail-value')),
          )
          .data,
      'NOT SET',
    );
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(find.text('SELECT THUMBNAIL'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('food-thumbnail-choice-meat')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('food-thumbnail-choice-meat')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('food-thumbnail-meat')), findsOneWidget);
    expect(find.text('MEAT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('thumbnail selector uses its established three-column layout at '
      '390px', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: _MemoryCatalogRepository(const []),
        ),
      ),
    );
    final change = find.byKey(const ValueKey('food-catalog-thumbnail-change'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(grid.gridDelegate, isA<SliverGridDelegateWithFixedCrossAxisCount>());
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
    expect(delegate.childAspectRatio, 1.18);
    expect(tester.takeException(), isNull);
  });

  for (final visualKey in <FoodVisualKey?>[
    null,
    FoodVisualKey.meat,
    FoodVisualKey.condiment,
    FoodVisualKey.protein,
    FoodVisualKey.soup,
    FoodVisualKey.surimi,
  ]) {
    testWidgets('selected thumbnail preview stays readable at 320px for '
        '${visualKey?.stableId ?? 'not-set'}', (tester) async {
      tester.view.physicalSize = const Size(320, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogEditorPage(
            repository: _MemoryCatalogRepository(const []),
            initialEntry: _entry(
              id: '11111111-1111-4111-8111-111111111111',
              name: 'Responsive Food With A Very Long Neighboring Name',
              brand: 'Responsive Brand With Long Neighboring Content',
              visualKey: visualKey,
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('food-catalog-thumbnail-field'));
      await tester.ensureVisible(field);
      await tester.pump();

      expect(
        find.byKey(const ValueKey('food-catalog-thumbnail-layout-compact')),
        findsOneWidget,
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('food-catalog-thumbnail-label')))
            .height,
        lessThan(30),
      );
      expect(
        find.byKey(
          ValueKey(
            visualKey == null
                ? 'food-thumbnail-fallback'
                : 'food-thumbnail-${visualKey.stableId}',
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('food-catalog-thumbnail-value')),
            )
            .data,
        visualKey == null ? 'NOT SET' : foodVisualKeyLabel(visualKey),
      );
      final change = find.byKey(
        const ValueKey('food-catalog-thumbnail-change'),
      );
      expect(tester.getSize(change).width, greaterThanOrEqualTo(64));
      await tester.tap(change);
      await tester.pumpAndSettle();
      expect(find.text('SELECT THUMBNAIL'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0]) {
    testWidgets('food attributes stack below the V1.2 content-width breakpoint '
        'at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogEditorPage(
            repository: _MemoryCatalogRepository(const []),
            initialEntry: _entry(
              id: '11111111-1111-4111-8111-111111111111',
              name: 'Responsive Food',
              visualKey: FoodVisualKey.meat,
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('food-catalog-thumbnail-field'));
      await tester.ensureVisible(field);
      await tester.pump();

      expect(
        find.byKey(const ValueKey('food-catalog-attributes-stacked')),
        findsOneWidget,
      );
      expect(find.text('市販・包装食品'), findsOneWidget);
      expect(find.text('THUMBNAIL'), findsOneWidget);
      expect(find.byKey(const ValueKey('food-thumbnail-meat')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [375.0, 390.0, 430.0, 900.0, 1280.0]) {
    testWidgets('food attributes pair above the V1.2 content-width breakpoint '
        'at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogEditorPage(
            repository: _MemoryCatalogRepository(const []),
            initialEntry: _entry(
              id: '11111111-1111-4111-8111-111111111111',
              name: 'Responsive Food',
              visualKey: FoodVisualKey.meat,
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('food-catalog-thumbnail-field'));
      await tester.ensureVisible(field);
      await tester.pump();

      expect(
        find.byKey(const ValueKey('food-catalog-attributes-paired')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('food-catalog-thumbnail-layout-horizontal')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('food-catalog-attributes-stacked')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('food-thumbnail-meat')), findsOneWidget);
      expect(find.text('市販・包装食品'), findsOneWidget);
      expect(find.text('THUMBNAIL'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('detail separates package and basis and renders PFC ring', (
    tester,
  ) async {
    final entry = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Protein Food',
      brand: 'Test Brand',
      barcode: '04901234567890',
      memo: 'Test memo',
      nutrition: NutritionSnapshot(
        calories: 285.6,
        protein: 12.2,
        fat: 19.3,
        carbohydrate: 16.2,
      ),
    );
    final repository = _MemoryCatalogRepository([entry]);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogDetailPage(entry: entry, repository: repository),
      ),
    );

    expect(find.text('BASE · NUTRITION BASIS'), findsOneWidget);
    expect(find.text('PACKAGE'), findsOneWidget);
    expect(find.text('市販・包装食品'), findsOneWidget);
    for (final label in [
      'CATEGORY',
      'BASE · NUTRITION BASIS',
      'PACKAGE',
      'BRAND',
      'BARCODE / JAN',
      'MEMO',
    ]) {
      expect(tester.widget<Text>(find.text(label)).style?.color, isNotNull);
    }
    expect(
      tester.widget<Text>(find.text('市販・包装食品')).style?.fontWeight,
      FontWeight.w600,
    );
    expect(find.text('PFC BALANCE'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.text('286'), findsOneWidget);
    expect(find.text('kcal'), findsOneWidget);
    expect(find.text('PROTEIN'), findsOneWidget);
    expect(find.text('FAT'), findsOneWidget);
    expect(find.text('CARBOHYDRATE'), findsOneWidget);
    expect(find.text('12.2 g'), findsOneWidget);
    expect(find.text('19.3 g'), findsOneWidget);
    expect(find.text('16.2 g'), findsOneWidget);
    expect(find.text('17%'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('23%'), findsOneWidget);
    expect(foodDetailPfcRingWidth, 18);
    expect(
      tester.getSize(find.byKey(const ValueKey('food-detail-pfc-donut'))),
      const Size(112, 112),
    );
    final centerCalories = tester.widget<Text>(find.text('286'));
    expect(centerCalories.style?.fontSize, 24);
    expect(centerCalories.style?.color, const Color(0xFFF1F7FF));
    final proteinGrams = tester.widget<Text>(find.text('12.2 g'));
    final proteinGramSpans = (proteinGrams.textSpan! as TextSpan).children!
        .cast<TextSpan>()
        .toList();
    expect(proteinGramSpans.first.style?.fontSize, 15);
    expect(proteinGramSpans.first.style?.fontWeight, FontWeight.w700);
    expect(proteinGramSpans.first.style?.color, const Color(0xFF63D8FF));
    expect(proteinGramSpans.last.style?.fontSize, 12);
    expect(proteinGramSpans.last.style?.fontWeight, FontWeight.w400);
    final proteinPercent = tester.widget<Text>(find.text('17%'));
    expect(proteinPercent.style?.fontSize, 14);
    expect(proteinPercent.style?.fontWeight, FontWeight.w600);
    expect(proteinPercent.style?.color, const Color(0xFFF1F7FF));
    expect(
      (tester
                  .widget<Container>(
                    find.byKey(const ValueKey('food-detail-pfc-PROTEIN-dot')),
                  )
                  .decoration
              as BoxDecoration)
          .color,
      foodDetailProteinColor,
    );
    expect(
      (tester
                  .widget<Container>(
                    find.byKey(const ValueKey('food-detail-pfc-FAT-dot')),
                  )
                  .decoration
              as BoxDecoration)
          .color,
      foodDetailFatColor,
    );
    expect(
      (tester
                  .widget<Container>(
                    find.byKey(
                      const ValueKey('food-detail-pfc-CARBOHYDRATE-dot'),
                    ),
                  )
                  .decoration
              as BoxDecoration)
          .color,
      foodDetailCarbohydrateColor,
    );
    final proteinDot = tester.getRect(
      find.byKey(const ValueKey('food-detail-pfc-PROTEIN-dot')),
    );
    final proteinLabel = tester.getRect(find.text('PROTEIN'));
    expect(proteinDot.right, lessThanOrEqualTo(proteinLabel.left));
    final carbohydrate = tester.getRect(find.text('CARBOHYDRATE'));
    final carbohydrateGrams = tester.getRect(find.text('16.2 g'));
    final carbohydratePercent = tester.getRect(find.text('23%'));
    expect(carbohydrate.right, lessThanOrEqualTo(carbohydrateGrams.left));
    expect(
      carbohydrateGrams.right,
      lessThanOrEqualTo(carbohydratePercent.left),
    );
    final donut = tester.getRect(
      find.byKey(const ValueKey('food-detail-pfc-donut')),
    );
    final protein = tester.getRect(
      find.byKey(const ValueKey('food-detail-pfc-PROTEIN')),
    );
    expect(protein.left, greaterThan(donut.right));
    expect(entry.nutrition.calories, 285.6);
    final informationCard = find.byKey(
      const ValueKey('food-detail-information-card'),
    );
    for (final label in ['CALORIES', 'PROTEIN', 'FAT', 'CARBOHYDRATE']) {
      expect(
        find.descendant(of: informationCard, matching: find.text(label)),
        findsNothing,
      );
    }
  });

  testWidgets('PFC detail stays horizontal without overflow at target widths', (
    tester,
  ) async {
    final entry = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Responsive Food',
    );
    for (final width in [320.0, 375.0, 390.0, 430.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogDetailPage(
            entry: entry,
            repository: _MemoryCatalogRepository([entry]),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('food-detail-pfc-horizontal')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: 'width $width');
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('PFC detail preserves enlarged extreme gram values', (
    tester,
  ) async {
    for (final nutrition in [
      NutritionSnapshot(calories: 162, protein: 0, fat: 0, carbohydrate: 999.9),
      NutritionSnapshot(calories: 162, protein: 100, fat: 0, carbohydrate: 0),
    ]) {
      for (final width in [320.0, 375.0, 390.0, 430.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FoodPfcBalanceCard(
                nutrition: nutrition,
                style: FoodPfcBalanceStyle.foodDetail,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('0 g'), findsWidgets);
        expect(
          find.text(nutrition.carbohydrate == 999.9 ? '999.9 g' : '100 g'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: 'width $width');
      }
    }
    expect(find.text('100%'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'detail keeps a long Japanese name and a fallback thumbnail legible',
    (tester) async {
      final entry = _entry(
        id: '11111111-1111-4111-8111-111111111111',
        name: '国産大豆を使用した栄養バランス調整用プロテイン食品ロングネーム',
        visualKey: null,
      );
      for (final width in [320.0, 375.0, 390.0, 430.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          MaterialApp(
            home: FoodCatalogDetailPage(
              entry: entry,
              repository: _MemoryCatalogRepository([entry]),
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('food-detail-name')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('food-thumbnail-fallback')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: 'width $width');
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('missing or zero PFC does not render a chart', (tester) async {
    for (final nutrition in [
      NutritionSnapshot(calories: 100),
      NutritionSnapshot(calories: 0, protein: 0, fat: 0, carbohydrate: 0),
    ]) {
      final entry = _entry(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'No Chart Food',
        nutrition: nutrition,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogDetailPage(
            entry: entry,
            repository: _MemoryCatalogRepository([entry]),
          ),
        ),
      );
      expect(find.text('PFC BALANCE'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('delete removes only the catalog entry after confirmation', (
    tester,
  ) async {
    final entry = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Delete Food',
    );
    final repository = _MemoryCatalogRepository([entry]);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogDetailPage(entry: entry, repository: repository),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('DELETE'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();
    expect(find.text('この食品を削除しますか？'), findsOneWidget);
    expect(find.textContaining('過去に保存済みの食事記録は変更されません'), findsOneWidget);
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(await repository.readById(entry.foodId), isNotNull);

    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除'));
    await tester.pumpAndSettle();
    expect(await repository.readById(entry.foodId), isNull);
    expect(await repository.list(), isEmpty);
  });

  testWidgets('delete confirmation has no overflow at target widths', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [320.0, 390.0, 900.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      final entry = _entry(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Delete Food',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogDetailPage(
            entry: entry,
            repository: _MemoryCatalogRepository([entry]),
          ),
        ),
      );
      await tester.tap(find.text('DELETE'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'width $width');
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('direct entry saves v3 with userInput provenance', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );
    await tester.enterText(find.widgetWithText(TextField, 'NAME'), 'New Food');
    await tester.enterText(
      find.widgetWithText(TextField, 'BARCODE / JAN'),
      '0012345678905',
    );
    await tester.enterText(find.widgetWithText(TextField, 'CALORIES'), '154');
    await tester.enterText(find.widgetWithText(TextField, 'PROTEIN'), '1.9');
    await tester.enterText(find.widgetWithText(TextField, 'FAT'), '5.5');
    await tester.enterText(
      find.widgetWithText(TextField, 'CARBOHYDRATE'),
      '24.2',
    );
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    final saved = (await repository.list()).single;
    expect(saved.recordVersion, FoodCatalogEntry.recordVersion3);
    expect(saved.barcodeValue, '0012345678905');
    expect(saved.barcodeFormat, FoodBarcodeFormat.ean13);
    expect(saved.provenance.sourceType, FoodProvenanceSourceType.userInput);
    expect(saved.nutrition.calories, 154);
  });

  testWidgets('catalog save confirmation survives editor navigation', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FoodCatalogEditorPage(repository: repository),
                ),
              ),
              child: const Text('OPEN EDITOR'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OPEN EDITOR'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'NAME'), 'New Food');
    for (final label in ['CALORIES', 'PROTEIN', 'FAT', 'CARBOHYDRATE']) {
      await tester.enterText(find.widgetWithText(TextField, label), '1');
    }
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('OPEN EDITOR'), findsOneWidget);
    expect(find.text('FOOD SAVED'), findsOneWidget);
    expect(find.text('CONFIRMED'), findsOneWidget);
  });

  testWidgets(
    'catalog save requires each nutrition field and preserves input',
    (tester) async {
      const labels = ['CALORIES', 'PROTEIN', 'FAT', 'CARBOHYDRATE'];
      for (final missing in labels) {
        final repository = _MemoryCatalogRepository(const []);
        await tester.pumpWidget(
          MaterialApp(
            home: FoodCatalogEditorPage(
              key: ValueKey('catalog-editor-missing-$missing'),
              repository: repository,
            ),
          ),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'NAME'),
          'New Food',
        );
        for (final label in labels.where((label) => label != missing)) {
          await tester.enterText(find.widgetWithText(TextField, label), '0');
        }
        await tester.ensureVisible(find.text('SAVE'));
        await tester.tap(find.text('SAVE'));
        await tester.pump();

        expect(find.textContaining('$missing IS REQUIRED'), findsOneWidget);
        expect(find.text('FOOD SAVE FAILED'), findsOneWidget);
        expect(find.text('REJECTED'), findsOneWidget);
        expect(await repository.list(), isEmpty);
      }

      final repository = _MemoryCatalogRepository(const []);
      await tester.pumpWidget(
        MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'NAME'),
        'New Food',
      );
      for (final label in labels) {
        await tester.enterText(find.widgetWithText(TextField, label), '0');
      }
      await tester.ensureVisible(find.text('SAVE'));
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      final saved = (await repository.list()).single;
      expect(saved.nutrition.toJson(), {
        'calories': 0.0,
        'protein': 0.0,
        'fat': 0.0,
        'carbohydrate': 0.0,
      });
    },
  );

  testWidgets('catalog save rejects invalid nutrition input without mutation', (
    tester,
  ) async {
    for (final invalid in ['-1', 'NaN', 'Infinity', 'not-a-number']) {
      final repository = _MemoryCatalogRepository(const []);
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogEditorPage(
            key: ValueKey('catalog-editor-invalid-$invalid'),
            repository: repository,
          ),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'NAME'),
        'Invalid Food',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'CALORIES'),
        invalid,
      );
      for (final label in ['PROTEIN', 'FAT', 'CARBOHYDRATE']) {
        await tester.enterText(find.widgetWithText(TextField, label), '1');
      }
      await tester.ensureVisible(find.text('SAVE'));
      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(
        find.textContaining('CALORIES MUST BE A VALID NUMBER ZERO OR GREATER'),
        findsOneWidget,
      );
      expect(_fieldText(tester, 'CALORIES'), invalid);
      expect(await repository.list(), isEmpty);
    }
  });

  testWidgets('editing a legacy incomplete record requires correction', (
    tester,
  ) async {
    final entry = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Legacy Food',
      nutrition: NutritionSnapshot(calories: 120, protein: 4),
    );
    final repository = _MemoryCatalogRepository([entry]);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          initialEntry: entry,
        ),
      ),
    );
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pump();

    expect(find.textContaining('FAT IS REQUIRED'), findsOneWidget);
    expect(find.textContaining('CARBOHYDRATE IS REQUIRED'), findsOneWidget);
    expect((await repository.readById(entry.foodId))!.nutrition.fat, isNull);
  });

  testWidgets('catalog editor rounds presentation and preserves raw values', (
    tester,
  ) async {
    final entry = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Raw Food',
      nutrition: NutritionSnapshot(
        calories: 155.5882352941,
        protein: 2.5294117647,
        fat: 0.2941176471,
        carbohydrate: 35.5882352941,
      ),
    );
    final repository = _MemoryCatalogRepository([entry]);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          initialEntry: entry,
        ),
      ),
    );

    expect(_fieldText(tester, 'CALORIES'), '156');
    expect(_fieldText(tester, 'PROTEIN'), '2.5');
    expect(_fieldText(tester, 'FAT'), '0.3');
    expect(_fieldText(tester, 'CARBOHYDRATE'), '35.6');
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    final saved = await repository.readById(entry.foodId);
    expect(saved!.nutrition.calories, entry.nutrition.calories);
    expect(saved.nutrition.protein, entry.nutrition.protein);
    expect(saved.nutrition.fat, entry.nutrition.fat);
    expect(saved.nutrition.carbohydrate, entry.nutrition.carbohydrate);
  });

  testWidgets('catalog review updates selected identity from aligned draft', (
    tester,
  ) async {
    final original = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Original Food',
      barcode: '04901234567890',
      visualKey: FoodVisualKey.protein,
    );
    final repository = _MemoryCatalogRepository([original]);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          initialEntry: original,
          draft: FoodCatalogDraft(
            name: 'Reviewed Food',
            brand: 'Reviewed Brand',
            category: FoodCatalogCategory.preparedFood,
            barcodeValue: '04901234567890',
            packageQuantity: 500,
            packageUnit: FoodQuantityUnit.gram,
            baseQuantity: FoodQuantityDefinition(
              value: 100,
              unit: FoodQuantityUnit.gram,
            ),
            nutrition: NutritionSnapshot(
              calories: 200,
              protein: 10,
              fat: 5,
              carbohydrate: 20,
            ),
            memo: 'Reviewed memo',
          ),
        ),
      ),
    );

    expect(_fieldText(tester, 'NAME'), 'Reviewed Food');
    expect(_fieldText(tester, 'BRAND'), 'Reviewed Brand');
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    final entries = await repository.list();
    expect(entries, hasLength(1));
    expect(entries.single.foodId, original.foodId);
    expect(entries.single.name, 'Reviewed Food');
    expect(entries.single.brand, 'Reviewed Brand');
    expect(entries.single.visualKey, FoodVisualKey.protein);
  });

  for (final testCase in [
    (barcode: '4006381333931', format: FoodBarcodeFormat.ean13),
    (barcode: '96385074', format: FoodBarcodeFormat.ean8),
    (barcode: '036000291452', format: FoodBarcodeFormat.upc),
    (barcode: '4006381333932', format: FoodBarcodeFormat.unknown),
    (barcode: 'not-a-barcode', format: FoodBarcodeFormat.unknown),
  ]) {
    testWidgets(
      'barcode ${testCase.barcode} is saved as ${testCase.format.name}',
      (tester) async {
        final repository = _MemoryCatalogRepository(const []);
        await tester.pumpWidget(
          MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'NAME'),
          'Barcode Food',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'BARCODE / JAN'),
          testCase.barcode,
        );
        for (final label in ['CALORIES', 'PROTEIN', 'FAT', 'CARBOHYDRATE']) {
          await tester.enterText(find.widgetWithText(TextField, label), '0');
        }
        await tester.ensureVisible(find.text('SAVE'));
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();

        final saved = (await repository.list()).single;
        expect(saved.barcodeValue, testCase.barcode);
        expect(saved.barcodeFormat, testCase.format);
      },
    );
  }

  testWidgets('catalog draft preserves master metadata until user saves', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    final draft = FoodCatalogDraft(
      name: 'Draft Food',
      category: FoodCatalogCategory.beverage,
      brand: 'Draft Brand',
      barcodeValue: '4006381333931',
      barcodeFormat: FoodBarcodeFormat.ean13,
      packageQuantity: 500,
      packageUnit: FoodQuantityUnit.milliliter,
      baseQuantity: FoodQuantityDefinition(
        value: 100,
        unit: FoodQuantityUnit.milliliter,
      ),
      nutrition: NutritionSnapshot(
        calories: 42,
        protein: 1.2,
        fat: 0.3,
        carbohydrate: 9.4,
      ),
      memo: 'Draft memo',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(repository: repository, draft: draft),
      ),
    );

    expect(await repository.list(), isEmpty);
    expect(_fieldText(tester, 'NAME'), 'Draft Food');
    expect(_fieldText(tester, 'BRAND'), 'Draft Brand');
    expect(_fieldText(tester, 'BARCODE / JAN'), '4006381333931');
    expect(_fieldText(tester, 'PACKAGE QUANTITY'), '500');
    expect(find.text('飲料'), findsOneWidget);

    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    final saved = (await repository.list()).single;
    expect(saved.brand, 'Draft Brand');
    expect(saved.category, FoodCatalogCategory.beverage);
    expect(saved.barcodeValue, '4006381333931');
    expect(saved.barcodeFormat, FoodBarcodeFormat.ean13);
    expect(saved.packageQuantity, 500);
    expect(saved.packageUnit, FoodQuantityUnit.milliliter);
  });

  testWidgets('cancel and invalid name do not create a catalog record', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pump();
    expect(find.text('ENTER VALID FOOD AND QUANTITY VALUES'), findsOneWidget);
    expect(await repository.list(), isEmpty);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();
    expect(await repository.list(), isEmpty);
  });

  testWidgets('editor back clears a focused field before route return', (
    tester,
  ) async {
    final repository = _MemoryCatalogRepository(const []);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        FoodCatalogEditorPage(repository: repository),
                  ),
                ),
                child: const Text('OPEN EDITOR'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN EDITOR'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'NAME'), 'Food');
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('OPEN EDITOR'), findsOneWidget);
    expect(
      find
          .byType(EditableText)
          .evaluate()
          .map((element) => element.widget as EditableText)
          .any((field) => field.focusNode.hasFocus),
      isFalse,
    );
    expect(await repository.list(), isEmpty);
  });

  testWidgets('duplicate barcode reports existing food without overwrite', (
    tester,
  ) async {
    final original = _entry(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Original',
      barcode: '04901234567890',
    );
    final repository = _MemoryCatalogRepository([original]);
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );
    await tester.enterText(find.widgetWithText(TextField, 'NAME'), 'Duplicate');
    await tester.enterText(
      find.widgetWithText(TextField, 'BARCODE / JAN'),
      '04901234567890',
    );
    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pump();

    expect(find.textContaining('EXISTING FOOD FOUND'), findsOneWidget);
    expect(await repository.list(), hasLength(1));
    expect((await repository.list()).single.name, 'Original');
  });

  for (final width in [320.0, 390.0, 900.0, 1280.0]) {
    testWidgets('food page has no overflow at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: FoodPage()));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('catalog has no overflow at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _MemoryCatalogRepository([
        _entry(
          id: '11111111-1111-4111-8111-111111111111',
          name: 'Responsive Food With A Long Display Name',
          visualKey: FoodVisualKey.fruit,
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(home: FoodCatalogPage(repository: repository)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('catalog editor has no overflow at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: FoodCatalogEditorPage(
            repository: _MemoryCatalogRepository(const []),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}

String _fieldText(WidgetTester tester, String label) {
  final key = switch (label) {
    'PACKAGE QUANTITY' => const ValueKey('food-catalog-package-quantity'),
    'NUTRITION BASIS' => const ValueKey('food-catalog-base-quantity'),
    'PACKAGE EDIBLE CONTENT' => const ValueKey(
      'food-catalog-package-edible-quantity',
    ),
    _ => null,
  };
  final field = key == null
      ? find.widgetWithText(TextField, label)
      : find.byKey(key);
  return tester.widget<TextField>(field).controller!.text;
}

Future<void> _tapThumbnailChoice(WidgetTester tester, String stableId) async {
  final choice = find.byKey(ValueKey('food-thumbnail-choice-$stableId'));
  final scrollable = find.descendant(
    of: find.byType(GridView),
    matching: find.byType(Scrollable),
  );
  await tester.scrollUntilVisible(
    choice,
    120,
    scrollable: scrollable.first,
    maxScrolls: 8,
  );
  for (var attempt = 0; attempt < 8; attempt++) {
    final rect = tester.getRect(choice);
    final viewportHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    if (rect.top >= 0 && rect.bottom <= viewportHeight) break;
    await tester.drag(find.byType(GridView), const Offset(0, -120));
    await tester.pumpAndSettle();
  }
  await tester.tap(choice);
}

FoodCatalogEntry _entry({
  required String id,
  required String name,
  String? brand,
  String? barcode,
  String? memo,
  bool archived = false,
  NutritionSnapshot? nutrition,
  FoodVisualKey? visualKey,
  FoodCatalogCategory category = FoodCatalogCategory.packagedFood,
}) {
  final timestamp = DateTime.utc(2026, 8, 29);
  return FoodCatalogEntry(
    foodId: id,
    name: name,
    category: category,
    visualKey: visualKey,
    brand: brand,
    baseQuantity: FoodQuantityDefinition(
      value: 100,
      unit: FoodQuantityUnit.gram,
    ),
    nutrition:
        nutrition ??
        NutritionSnapshot(
          calories: 286,
          protein: 12.2,
          fat: 19.3,
          carbohydrate: 16.2,
        ),
    nutritionStatus: NutritionStatus.declared,
    provenance: FoodDataProvenance(
      sourceType: FoodProvenanceSourceType.userInput,
      capturedAt: timestamp,
    ),
    isArchived: archived,
    barcodeValue: barcode,
    barcodeFormat: barcode == null ? null : FoodBarcodeFormat.ean13,
    memo: memo,
    packageQuantity: 500,
    packageUnit: FoodQuantityUnit.gram,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

class _MemoryCatalogRepository implements FoodCatalogRepository {
  _MemoryCatalogRepository(Iterable<FoodCatalogEntry> entries)
    : _entries = {for (final entry in entries) entry.foodId: entry};

  final Map<String, FoodCatalogEntry> _entries;

  @override
  Future<void> archive(String foodId) async {
    final entry = _entries[foodId]!;
    _entries[foodId] = FoodCatalogEntry.fromJson({
      ...entry.toJson(),
      'isArchived': true,
    });
  }

  @override
  Future<void> create(FoodCatalogEntry entry) async =>
      _entries[entry.foodId] = entry;

  @override
  Future<void> delete(String foodId) async => _entries.remove(foodId);

  @override
  Future<List<FoodCatalogEntry>> list() async => _entries.values
      .where((entry) => !entry.isArchived)
      .toList(growable: false);

  @override
  Future<FoodCatalogEntry?> readById(String foodId) async => _entries[foodId];

  @override
  Future<void> update(FoodCatalogEntry entry) async =>
      _entries[entry.foodId] = entry;
}

class _RecordingTouchRippleAudio implements TouchRippleAudio {
  final played = <TouchFeedbackSound>[];

  @override
  void dispose() {}

  @override
  void prepare() {}

  @override
  void playFromUserGesture(TouchFeedbackSound sound) => played.add(sound);
}

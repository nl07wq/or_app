import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/food_catalog_page.dart';
import 'package:or_app/features/food/widgets/food_input_form.dart';
import 'package:or_app/features/food/widgets/food_supply_v13.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('supply form retains its draft when switching tabs at $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      AppRepositoryRegistry.install(
        AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase()),
      );
      addTearDown(AppRepositoryRegistry.resetForTesting);

      await tester.pumpWidget(
        MaterialApp(
          theme: foodSupplyTheme(ThemeData.light()),
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodInputForm(onSave: (_) async => true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('MEAL NUTRITION REPORT'), findsOneWidget);
      expect(find.text('SCAN NUTRITION LABEL'), findsNothing);
      expect(
        find.byKey(const ValueKey('food-entry-barcode-scan')),
        findsOneWidget,
      );
      final entry = find.byKey(const ValueKey('food-entry-type-selector'));
      final type = find.byKey(const ValueKey('food-meal-type-selector'));
      expect(tester.getTopLeft(entry).dy, tester.getTopLeft(type).dy);
      expect(tester.getSize(entry).width, tester.getSize(type).width);
      final name = find.widgetWithText(TextField, 'NAME');
      await tester.ensureVisible(name);
      await tester.enterText(name, '検証用の食品');
      for (final mode in [
        'databaseFood',
        'databaseRecipe',
        'databaseMeal',
        'manual',
      ]) {
        final tab = find.byKey(ValueKey('food-entry-tab-$mode'));
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(tester.widget<TextField>(name).controller?.text, '検証用の食品');
    });
  }

  testWidgets('database editor hides OCR only for the opted-in supply route', (
    tester,
  ) async {
    final repositories = AppRepositoryContainer.indexedDb(
      FakeIndexedDbDatabase(),
    );
    Widget editor({required bool supply}) => MaterialApp(
      home: BaseCampScreenEntry(
        screen: BaseCampScreen.food,
        child: FoodCatalogEditorPage(
          repository: repositories.foodCatalog,
          supply: supply,
        ),
      ),
    );
    await tester.pumpWidget(editor(supply: false));
    expect(find.byKey(const ValueKey('food-catalog-ocr')), findsOneWidget);
    await tester.pumpWidget(editor(supply: true));
    await tester.pumpAndSettle();
    expect(find.text('SUPPLY CATALOG'), findsOneWidget);
    expect(find.byKey(const ValueKey('food-catalog-ocr')), findsNothing);
    expect(
      find.byKey(const ValueKey('food-catalog-barcode-scan')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a supply registration is saved and available in FOOD lookup', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repositories = AppRepositoryContainer.indexedDb(
      FakeIndexedDbDatabase(),
    );
    AppRepositoryRegistry.install(repositories);
    addTearDown(AppRepositoryRegistry.resetForTesting);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => BaseCampScreenEntry(
                    screen: BaseCampScreen.food,
                    child: FoodCatalogEditorPage(
                      repository: repositories.foodCatalog,
                      supply: true,
                    ),
                  ),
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
    await tester.enterText(find.widgetWithText(TextField, 'NAME'), '検証用おむすび');
    final nutrients = find.byType(FoodSupplyNutrientField);
    expect(nutrients, findsNWidgets(4));
    for (final (index, value) in ['150', '7', '4', '22'].indexed) {
      final input = find.descendant(
        of: nutrients.at(index),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(input);
      await tester.enterText(input, value);
    }
    final save = find.widgetWithText(ElevatedButton, 'SAVE');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final records = await repositories.foodCatalog.list();
    expect(records.single.name, '検証用おむすび');
    expect(records.single.nutrition.calories, 150);
    await tester.pumpWidget(
      MaterialApp(
        theme: foodSupplyTheme(ThemeData.light()),
        home: Scaffold(
          body: SingleChildScrollView(
            child: FoodInputForm(onSave: (_) async => true),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('food-entry-tab-databaseFood')));
    await tester.pumpAndSettle();
    final row = find.text('検証用おむすび');
    expect(row, findsOneWidget);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    final add = find.byKey(const ValueKey('food-db-add'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('meal-item-name-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

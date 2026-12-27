import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/services/open_food_facts_client.dart';
import 'package:or_app/features/food/services/open_food_facts_lookup.dart';
import 'package:or_app/features/food/widgets/food_input_form.dart';
import 'package:or_app/features/food/widgets/open_food_facts_candidate_page.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';

void main() {
  testWidgets(
    'search cancel preserves draft; apply only fills form without saving',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var saved = false;
      final lookup = OpenFoodFactsLookup(client: _Client(_response()));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(1.5),
          ),
          child: MaterialApp(
            home: BaseCampPresentation(
              screen: BaseCampScreen.food,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: FoodInputForm(
                    openFoodFactsLookup: lookup,
                    onSave: (_) async {
                      saved = true;
                      return true;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fields = tester.widgetList<TextField>(find.byType(TextField));
      final jan = fields.firstWhere(
        (field) => field.decoration?.labelText == 'BARCODE / JAN',
      );
      jan.controller!.text = '4902888711114';
      final name = fields.firstWhere(
        (field) => field.decoration?.labelText == 'NAME',
      );
      name.controller!.text = 'manual draft';
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('food-entry-barcode-search')),
      );
      await tester.tap(find.byKey(const ValueKey('food-entry-barcode-search')));
      await tester.pumpAndSettle();
      expect(find.text('ENERGY inゼリー エネルギーマスカット味'), findsOneWidget);
      expect(find.textContaining('180gあたり'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(
        find.byKey(const ValueKey('off-candidate-cancel')),
      );
      await tester.tap(find.byKey(const ValueKey('off-candidate-cancel')));
      await tester.pumpAndSettle();
      final returnedFields = tester.widgetList<TextField>(
        find.byType(TextField),
      );
      expect(
        returnedFields
            .firstWhere((field) => field.decoration?.labelText == 'NAME')
            .controller!
            .text,
        'manual draft',
      );
      expect(saved, isFalse);

      await tester.tap(find.byKey(const ValueKey('food-entry-barcode-search')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('off-candidate-apply')),
      );
      await tester.tap(find.byKey(const ValueKey('off-candidate-apply')));
      await tester.pumpAndSettle();
      final appliedFields = tester.widgetList<TextField>(
        find.byType(TextField),
      );
      expect(
        appliedFields
            .firstWhere((field) => field.decoration?.labelText == 'NAME')
            .controller!
            .text,
        'ENERGY inゼリー エネルギーマスカット味',
      );
      expect(
        appliedFields
            .firstWhere((field) => field.decoration?.labelText == 'BRAND')
            .controller!
            .text,
        'Morinaga',
      );
      expect(
        appliedFields.any((field) => field.controller?.text == '180'),
        isTrue,
      );
      expect(
        appliedFields.any((field) => field.controller?.text == '45'),
        isTrue,
      );
      expect(
        find.byKey(const ValueKey('food-save-to-catalog')),
        findsOneWidget,
      );
      expect(saved, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'candidate page fits Base Camp and Standard at narrow and wide widths',
    (tester) async {
      final candidate = OpenFoodFactsCandidate(
        code: '4902888711114',
        name: 'ENERGY inゼリー エネルギーマスカット味',
        brand: 'Morinaga',
        quantityText: '180 g',
        servingText: '180 g',
        imageUrl: null,
        basis: FoodQuantityDefinition(value: 180, unit: FoodQuantityUnit.gram),
        nutrition: NutritionSnapshot(
          calories: 180,
          protein: 0,
          fat: 0,
          carbohydrate: 45,
        ),
      );
      for (final config in [
        (width: 320.0, scale: 1.5, supply: true),
        (width: 390.0, scale: 1.0, supply: true),
        (width: 320.0, scale: 1.5, supply: false),
        (width: 390.0, scale: 1.0, supply: false),
      ]) {
        tester.view.physicalSize = Size(config.width, 568);
        tester.view.devicePixelRatio = 1;
        final page = OpenFoodFactsCandidatePage(
          candidate: candidate,
          supply: config.supply,
        );
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: Size(config.width, 568),
              textScaler: TextScaler.linear(config.scale),
            ),
            child: MaterialApp(
              home: config.supply
                  ? BaseCampPresentation(
                      screen: BaseCampScreen.food,
                      child: page,
                    )
                  : page,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('出典：Open Food Facts'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('off-candidate-apply')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );
}

class _Client implements OpenFoodFactsHttpClient {
  _Client(this.body);
  final String body;
  int calls = 0;
  @override
  Future<String> getProduct(String code) async {
    calls++;
    return body;
  }
}

String _response() => '''
{"status":"success","result":{"id":"product_found"},"product":{"code":"4902888711114","product_name":"ENERGY inゼリー エネルギーマスカット味","brands":"Morinaga","quantity":"180 g","serving_size":"180 g","nutrition_data_per":"100g","nutriments":{"energy-kcal_100g":100,"proteins_100g":0,"fat_100g":0,"carbohydrates_100g":25,"energy-kcal_serving":180,"proteins_serving":0,"fat_serving":0,"carbohydrates_serving":45}}}
''';

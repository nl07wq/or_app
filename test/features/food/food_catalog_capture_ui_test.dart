import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/features/food/food_catalog_page.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/repository/food_catalog_repository.dart';
import 'package:or_app/features/food/services/food_input_capture_gateway.dart';
import 'package:or_app/features/food/services/open_food_facts_client.dart';
import 'package:or_app/features/food/services/open_food_facts_lookup.dart';
import 'package:or_app/features/food/widgets/food_supply_v13.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';

void main() {
  testWidgets('catalog barcode search reuses candidate review before applying', (
    tester,
  ) async {
    final client = _BarcodeLookupClient();
    final repository = _Repository();
    await tester.pumpWidget(MaterialApp(
      home: FoodCatalogEditorPage(
        repository: repository,
        openFoodFactsLookup: OpenFoodFactsLookup(client: client),
      ),
    ));
    await tester.enterText(_field('NAME'), 'draft');
    await tester.enterText(_field('BARCODE / JAN'), '4902888711114');
    final search = find.byKey(const ValueKey('food-catalog-barcode-search'));
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('ENERGY inゼリー エネルギーマスカット味'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('off-candidate-cancel')));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'NAME'), 'draft');
    expect(repository.entries, isEmpty);

    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('off-candidate-apply')));
    await tester.tap(find.byKey(const ValueKey('off-candidate-apply')));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'NAME'), 'ENERGY inゼリー エネルギーマスカット味');
    expect(_fieldText(tester, 'NUTRITION BASIS'), '180');
    expect(repository.entries, isEmpty);
    expect(client.calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocked catalog recalculation retains unavailable feedback', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: _Repository())),
    );

    final action = find.byKey(
      const ValueKey('food-catalog-recalculate-nutrition'),
    );
    await tester.ensureVisible(action);
    final button = tester.widget<OperationButton>(action);
    expect(button.onPressed, isNull);
    expect(button.reportUnavailableTap, isTrue);
  });

  testWidgets('package unit suggests basis without linking package quantity', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );

    await tester.enterText(_field('PACKAGE QUANTITY'), '500');
    final packageUnit = find
        .byType(DropdownButtonFormField<FoodQuantityUnit?>)
        .first;
    await tester.ensureVisible(packageUnit);
    await tester.tap(packageUnit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('g').last);
    await tester.pump();
    expect(
      tester.widget<TextField>(_field('NUTRITION BASIS')).controller!.text,
      '100',
    );
    await tester.enterText(_field('PACKAGE QUANTITY'), '600');
    expect(
      tester.widget<TextField>(_field('NUTRITION BASIS')).controller!.text,
      '100',
    );
  });

  testWidgets('package unit defaults follow unit type until manual override', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: _Repository())),
    );
    final dropdowns = find.byType(DropdownButtonFormField<FoodQuantityUnit?>);

    await tester.ensureVisible(dropdowns.first);
    await tester.tap(dropdowns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('mL').last);
    await tester.pump();
    expect(
      tester.widget<TextField>(_field('NUTRITION BASIS')).controller!.text,
      '100',
    );
    expect(
      tester
          .widget<DropdownButtonFormField<FoodQuantityUnit?>>(dropdowns.at(1))
          .initialValue,
      FoodQuantityUnit.milliliter,
    );

    await tester.ensureVisible(dropdowns.at(1));
    await tester.tap(dropdowns.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text(' serving').last);
    await tester.pump();
    await tester.ensureVisible(dropdowns.first);
    await tester.tap(dropdowns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('g').last);
    await tester.pump();
    expect(
      tester
          .widget<DropdownButtonFormField<FoodQuantityUnit?>>(dropdowns.at(1))
          .initialValue,
      FoodQuantityUnit.serving,
    );
  });

  testWidgets('explicit nutrition recalculation previews cancels and applies', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(home: FoodCatalogEditorPage(repository: repository)),
    );
    await tester.enterText(_field('NAME'), 'Historical chicken');
    await tester.enterText(_field('PACKAGE QUANTITY'), '240');
    final packageUnit = find
        .byType(DropdownButtonFormField<FoodQuantityUnit?>)
        .first;
    await tester.ensureVisible(packageUnit);
    await tester.tap(packageUnit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('g').last);
    await tester.pump();
    await tester.enterText(_field('CALORIES'), '271');
    await tester.enterText(_field('PROTEIN'), '45.7');
    await tester.enterText(_field('FAT'), '7.9');
    await tester.enterText(_field('CARBOHYDRATE'), '0');

    final action = find.byKey(
      const ValueKey('food-catalog-recalculate-nutrition'),
    );
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('FROM  240g'), findsOneWidget);
    expect(find.text('TO  100g'), findsOneWidget);
    expect(_fieldText(tester, 'CALORIES'), '271');
    await tester.tap(
      find.byKey(const ValueKey('nutrition-recalculation-cancel')),
    );
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'CALORIES'), '271');

    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('nutrition-recalculation-apply')),
    );
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'CALORIES'), '113');
    expect(_fieldText(tester, 'PROTEIN'), '19.0');
    expect(_fieldText(tester, 'FAT'), '3.3');
    expect(_fieldText(tester, 'CARBOHYDRATE'), '0');

    await tester.ensureVisible(find.text('SAVE'));
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    final saved = repository.entries.single;
    expect(saved.baseQuantity.value, 100);
    expect(saved.packageQuantity, 240);
    expect(saved.nutrition.calories, closeTo(112.9166667, 0.000001));
    expect(saved.nutrition.carbohydrate, 0);
  });

  testWidgets(
    'BASE CAMP recalculation uses paper palette and keeps edits pending',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _Repository();
      final draft = FoodCatalogDraft(
        name: 'Soy sauce',
        category: FoodCatalogCategory.packagedFood,
        packageQuantity: 500,
        packageUnit: FoodQuantityUnit.gram,
        baseQuantity: FoodQuantityDefinition(
          value: 100,
          unit: FoodQuantityUnit.gram,
        ),
        nutrition: NutritionSnapshot(
          calories: 250,
          protein: 25,
          fat: 25,
          carbohydrate: 50,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: FoodCatalogEditorPage(
              repository: repository,
              supply: true,
              draft: draft,
            ),
          ),
        ),
      );
      final action = find.byKey(
        const ValueKey('food-catalog-recalculate-nutrition'),
      );
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('RECALCULATE NUTRITION'), findsWidgets);
      expect(find.textContaining('500g'), findsWidgets);
      expect(find.textContaining('100g'), findsWidgets);
      expect(
        tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
        supplyBackground,
      );
      expect(
        find.byKey(const ValueKey('nutrition-recalculation-cancel')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('nutrition-recalculation-apply')),
        findsOneWidget,
      );
      expect(repository.entries, isEmpty);
      await tester.tap(
        find.byKey(const ValueKey('nutrition-recalculation-cancel')),
      );
      await tester.pumpAndSettle();
      expect(repository.entries, isEmpty);

      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('nutrition-recalculation-apply')),
      );
      await tester.pumpAndSettle();
      final calories = tester.widgetList<TextField>(find.byType(TextField));
      expect(calories.any((field) => field.controller?.text == '50'), isTrue);
      expect(repository.entries, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('BASE CAMP recalculation fits 390px at 1.5x text scale', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.5),
          ),
          child: BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: FoodCatalogEditorPage(
              repository: _Repository(),
              supply: true,
              draft: FoodCatalogDraft(
                name: 'Soy sauce',
                category: FoodCatalogCategory.packagedFood,
                packageQuantity: 500,
                packageUnit: FoodQuantityUnit.gram,
                baseQuantity: FoodQuantityDefinition(
                  value: 100,
                  unit: FoodQuantityUnit.gram,
                ),
                nutrition: NutritionSnapshot(calories: 250),
              ),
            ),
          ),
        ),
      ),
    );
    final action = find.byKey(
      const ValueKey('food-catalog-recalculate-nutrition'),
    );
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    final dialog = tester.getRect(find.byType(Dialog));
    for (final key in [
      'nutrition-recalculation-cancel',
      'nutrition-recalculation-apply',
    ]) {
      final button = find.byKey(ValueKey(key));
      expect(dialog.contains(tester.getRect(button).topLeft), isTrue);
      expect(dialog.contains(tester.getRect(button).bottomRight), isTrue);
    }
    await tester.tap(
      find.byKey(const ValueKey('nutrition-recalculation-cancel')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('OCR previews before applying and never saves before SAVE', (
    tester,
  ) async {
    final repository = _Repository();
    final gateway = _Gateway(
      text: '100g当たり\nエネルギー 154kcal\nたんぱく質 1.9g\n脂質 5.5g\n炭水化物 24.2g\n内容量 35g',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          captureGateway: gateway,
        ),
      ),
    );

    expect(find.text('SCAN NUTRITION LABEL'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('food-catalog-ocr')));
    await tester.pumpAndSettle();
    expect(find.text('OCR PREVIEW'), findsOneWidget);
    expect(repository.entries, isEmpty);
    await tester.tap(find.text('APPLY'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(_field('CALORIES')).controller!.text,
      '154',
    );
    expect(repository.entries, isEmpty);
  });

  testWidgets('OCR cancel leaves the form unchanged', (tester) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          captureGateway: _Gateway(text: '100g当たり\n熱量 42kcal'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('food-catalog-ocr')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_field('CALORIES')).controller!.text, '');
  });

  testWidgets('Food Database exposes only the nutrition label scanner', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          captureGateway: _Gateway(text: '商品名：テスト食品\nブランド：OR FOODS\n内容量 170g'),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('food-catalog-ocr')));
    await tester.pumpAndSettle();
    expect(find.text('PACKAGE'), findsNothing);
    expect(find.text('NUTRITION'), findsNothing);
    expect(find.text('SELECT SCAN MODE'), findsNothing);
    expect(find.text('STANDARD OCR'), findsNothing);
    expect(find.text('NUTRITION LABEL READER'), findsNothing);
    expect(find.text('CAMERA'), findsNothing);
    expect(find.text('PHOTO LIBRARY'), findsNothing);
    expect(find.text('OCR PREVIEW'), findsOneWidget);
    expect(find.text('PADDLE PoC'), findsNothing);
    expect(find.text('LIVE SCAN'), findsNothing);
    expect(repository.entries, isEmpty);
  });

  testWidgets('nutrition label scanner keeps its fixed scan mode', (
    tester,
  ) async {
    final gateway = _Gateway(
      text:
          '100g当たり\nエネルギー 154kcal\nたんぱく質 1.9g\n'
          '脂質 5.5g\n炭水化物 24.2g',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: _Repository(),
          captureGateway: gateway,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('food-catalog-ocr')));
    await tester.pumpAndSettle();

    expect(gateway.lastScanMode, FoodOcrScanMode.nutritionLabelReader);
    expect(gateway.selectedSources, [FoodImageSource.gallery]);
    expect(find.text('OCR PREVIEW'), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
  });

  testWidgets('barcode scan updates draft only', (tester) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          captureGateway: _Gateway(barcode: '4006381333931'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('food-catalog-barcode-scan')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CAMERA'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(_field('BARCODE / JAN')).controller!.text,
      '4006381333931',
    );
    expect(find.text('FORMAT  EAN13'), findsOneWidget);
    expect(repository.entries, isEmpty);
  });

  testWidgets('live barcode selection updates draft only after scanner use', (
    tester,
  ) async {
    final repository = _Repository();
    final gateway = _LiveGateway(
      barcode: const FoodBarcodeCandidate(
        value: '4901234567894',
        format: 'EAN-13',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          captureGateway: gateway,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('food-catalog-barcode-scan')));
    await tester.pumpAndSettle();

    expect(gateway.liveBarcodeCalls, 1);
    expect(
      tester.widget<TextField>(_field('BARCODE / JAN')).controller!.text,
      '4901234567894',
    );
    expect(repository.entries, isEmpty);
  });

  testWidgets('closing live barcode scanner preserves the draft', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: repository,
          captureGateway: _LiveGateway(),
        ),
      ),
    );
    await tester.enterText(_field('BARCODE / JAN'), '4006381333931');
    await tester.tap(find.byKey(const ValueKey('food-catalog-barcode-scan')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(_field('BARCODE / JAN')).controller!.text,
      '4006381333931',
    );
    expect(repository.entries, isEmpty);
  });

  testWidgets('Food Database uses the aligned master capture order', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCatalogEditorPage(
          repository: _Repository(),
          captureGateway: _LiveGateway(),
        ),
      ),
    );

    final ordered = [
      find.byKey(const ValueKey('food-catalog-ocr')),
      _field('NAME'),
      _field('BRAND'),
      _field('BARCODE / JAN'),
      _field('PACKAGE QUANTITY'),
      _field('NUTRITION BASIS'),
      _field('CALORIES'),
      _field('FAT'),
      _field('MEMO'),
    ];
    for (var index = 1; index < ordered.length; index += 1) {
      expect(
        tester.getTopLeft(ordered[index]).dy,
        greaterThan(tester.getTopLeft(ordered[index - 1]).dy),
      );
    }
    expect(_field('PROTEIN'), findsOneWidget);
    expect(_field('CARBOHYDRATE'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('food-catalog-barcode-scan')),
      findsOneWidget,
    );
  });
}

Finder _field(String label) => switch (label) {
  'PACKAGE QUANTITY' => find.byKey(
    const ValueKey('food-catalog-package-quantity'),
  ),
  'NUTRITION BASIS' => find.byKey(const ValueKey('food-catalog-base-quantity')),
  _ => find.widgetWithText(TextField, label),
};

String _fieldText(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

class _Gateway implements FoodInputCaptureGateway {
  _Gateway({this.text = '', this.barcode});
  final String text;
  final String? barcode;
  FoodOcrScanMode? lastScanMode;
  final selectedSources = <FoodImageSource>[];

  @override
  Future<String> recognizeJapaneseText(
    FoodCapturedImage image, {
    FoodTextOcrMode mode = FoodTextOcrMode.package,
    FoodOcrEngine engine = FoodOcrEngine.tesseract,
    FoodOcrScanMode scanMode = FoodOcrScanMode.nutritionLabelReader,
  }) async {
    lastScanMode = scanMode;
    return text;
  }

  @override
  Future<String?> scanBarcode(FoodCapturedImage image) async => barcode;

  @override
  Future<FoodCapturedImage?> selectImage(FoodImageSource source) async {
    selectedSources.add(source);
    return const FoodCapturedImage('data:image/png;base64,AA==');
  }
}

class _LiveGateway implements FoodLiveCaptureGateway {
  _LiveGateway({this.barcode});

  final FoodBarcodeCandidate? barcode;
  int liveBarcodeCalls = 0;

  @override
  Future<FoodBarcodeCandidate?> scanBarcodeLive() async {
    liveBarcodeCalls += 1;
    return barcode;
  }

  @override
  Future<String?> recognizeTextLive({
    required String title,
    required String instruction,
    required FoodOcrLiveCandidate Function(String rawText) describeCandidate,
    FoodOcrEngine engine = FoodOcrEngine.tesseract,
    FoodOcrScanMode scanMode = FoodOcrScanMode.nutritionLabelReader,
  }) async => null;

  @override
  Future<String> recognizeJapaneseText(
    FoodCapturedImage image, {
    FoodTextOcrMode mode = FoodTextOcrMode.package,
    FoodOcrEngine engine = FoodOcrEngine.tesseract,
    FoodOcrScanMode scanMode = FoodOcrScanMode.nutritionLabelReader,
  }) async => '';

  @override
  Future<String?> scanBarcode(FoodCapturedImage image) async => null;

  @override
  Future<FoodCapturedImage?> selectImage(FoodImageSource source) async => null;
}

class _Repository implements FoodCatalogRepository {
  final List<FoodCatalogEntry> entries = [];

  @override
  Future<void> archive(String foodId) async {}

  @override
  Future<void> create(FoodCatalogEntry entry) async => entries.add(entry);

  @override
  Future<void> delete(String foodId) async {
    entries.removeWhere((entry) => entry.foodId == foodId);
  }

  @override
  Future<List<FoodCatalogEntry>> list() async => List.unmodifiable(entries);

  @override
  Future<FoodCatalogEntry?> readById(String foodId) async => null;

  @override
  Future<void> update(FoodCatalogEntry entry) async {}
}

class _BarcodeLookupClient implements OpenFoodFactsHttpClient {
  int calls = 0;

  @override
  Future<String> getProduct(String code) async {
    calls++;
    return '''{"status":"success","result":{"id":"product_found"},"product":{"code":"4902888711114","product_name":"ENERGY inゼリー エネルギーマスカット味","brands":"Morinaga","quantity":"180 g","serving_size":"180 g","nutrition_data_per":"100g","nutriments":{"energy-kcal_100g":100,"proteins_100g":0,"fat_100g":0,"carbohydrates_100g":25,"energy-kcal_serving":180,"proteins_serving":0,"fat_serving":0,"carbohydrates_serving":45}}}''';
  }
}

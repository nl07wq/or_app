import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_provenance_models.dart';
import 'package:or_app/features/food/models/nutrition_models.dart';
import 'package:or_app/features/food/services/open_food_facts_client.dart';
import 'package:or_app/features/food/services/open_food_facts_exceptions.dart';
import 'package:or_app/features/food/services/open_food_facts_lookup.dart';

void main() {
  group('OpenFoodFactsLookup', () {
    test(
      'acceptance JAN uses one 180 g serving values, not per-100g values',
      () async {
        final result = await OpenFoodFactsLookup(
          client: _Client(_response()),
        ).lookup('4902888711114');

        expect(result.state, OpenFoodFactsLookupState.found);
        final candidate = result.candidate!;
        expect(candidate.code, '4902888711114');
        expect(candidate.name, 'ENERGY inゼリー エネルギーマスカット味');
        expect(candidate.brand, 'Morinaga');
        expect(candidate.basis?.value, 180);
        expect(candidate.basis?.unit, FoodQuantityUnit.gram);
        expect(candidate.nutrition.calories, 180);
        expect(candidate.nutrition.protein, 0);
        expect(candidate.nutrition.fat, 0);
        expect(candidate.nutrition.carbohydrate, 45);
        expect(candidate.basisLabel, '180gあたり');
        expect(parseOpenFoodFactsQuantityText('180 g')?.value, 180);
      },
    );

    test('uses declared 100 ml basis without borrowing 100 g values', () async {
      final result = await OpenFoodFactsLookup(
        client: _Client(
          _jsonProduct(
            code: '123',
            nutritionPer: '100ml',
            nutrients: {
              'energy-kcal_100ml': 12,
              'proteins_100ml': 0,
              'fat_100ml': 0,
              'carbohydrates_100ml': 3,
              'energy-kcal_100g': 999,
            },
          ),
        ),
      ).lookup('123');
      expect(result.state, OpenFoodFactsLookupState.found);
      expect(result.candidate!.basis?.unit, FoodQuantityUnit.milliliter);
      expect(result.candidate!.nutrition.calories, 12);
      expect(result.candidate!.nutrition.carbohydrate, 3);
    });

    test(
      'accepts spaced declared basis and uses the primary image_url',
      () async {
        final result = await OpenFoodFactsLookup(
          client: _Client(
            _jsonProduct(
              code: '123',
              nutritionPer: '100 g',
              nutrients: {
                'energy-kcal_100g': 100,
                'proteins_100g': 2,
                'fat_100g': 3,
                'carbohydrates_100g': 4,
              },
              imageUrl: 'https://example.test/front.jpg',
            ),
          ),
        ).lookup('123');
        expect(result.state, OpenFoodFactsLookupState.found);
        expect(result.candidate!.basis?.unit, FoodQuantityUnit.gram);
        expect(result.candidate!.imageUrl, 'https://example.test/front.jpg');
      },
    );

    test(
      'missing values remain null while numeric zero is preserved',
      () async {
        final result = await OpenFoodFactsLookup(
          client: _Client(
            _jsonProduct(
              code: '123',
              nutritionPer: '100g',
              nutrients: {
                'energy-kcal_100g': 0,
                'proteins_100g': 0,
                'fat_100g': 0,
              },
            ),
          ),
        ).lookup('123');
        expect(result.state, OpenFoodFactsLookupState.insufficientNutrition);
        expect(result.candidate!.nutrition.calories, 0);
        expect(result.candidate!.nutrition.protein, 0);
        expect(result.candidate!.nutrition.carbohydrate, isNull);
      },
    );

    test(
      'rejects a code mismatch and separates not found from transport failure',
      () async {
        final mismatch = await OpenFoodFactsLookup(
          client: _Client(_v3Product(code: '999')),
        ).lookup('123');
        expect(mismatch.state, OpenFoodFactsLookupState.invalidResponse);

        final missing = await OpenFoodFactsLookup(
          client: _Client(
            '{"status":"failure","result":{"id":"product_not_found"}}',
          ),
        ).lookup('123');
        expect(missing.state, OpenFoodFactsLookupState.notFound);

        final legacyV2 = await OpenFoodFactsLookup(
          client: _Client('{"status":1,"product":{"code":"123"}}'),
        ).lookup('123');
        expect(legacyV2.state, OpenFoodFactsLookupState.invalidResponse);

        final malformed = await OpenFoodFactsLookup(
          client: _Client('{"status":"success","result":[]}'),
        ).lookup('123');
        expect(malformed.state, OpenFoodFactsLookupState.invalidResponse);

        final failed = await OpenFoodFactsLookup(
          client: _FailingClient(),
        ).lookup('123');
        expect(failed.state, OpenFoodFactsLookupState.failed);
        expect(failed.message, contains('通信'));

        final httpNotFound = await OpenFoodFactsLookup(
          client: _NotFoundClient(),
        ).lookup('123');
        expect(httpNotFound.state, OpenFoodFactsLookupState.notFound);
      },
    );

    test('rejects malformed JAN before making a request', () async {
      final client = _Client(_response());
      final result = await OpenFoodFactsLookup(
        client: client,
      ).lookup('not-a-code');
      expect(result.state, OpenFoodFactsLookupState.failed);
      expect(client.calls, 0);
    });

    test('duplicate catalog detection requires an exact barcode match', () {
      final entry = FoodCatalogEntry(
        foodId: '00000000-0000-0000-0000-000000000123',
        name: 'Existing',
        category: FoodCatalogCategory.packagedFood,
        barcodeValue: '4902888711114',
        baseQuantity: FoodQuantityDefinition(
          value: 100,
          unit: FoodQuantityUnit.gram,
        ),
        nutrition: NutritionSnapshot(
          calories: 1,
          protein: 0,
          fat: 0,
          carbohydrate: 0,
        ),
        nutritionStatus: NutritionStatus.declared,
        provenance: FoodDataProvenance(
          sourceType: FoodProvenanceSourceType.userInput,
          capturedAt: DateTime.utc(2026, 12, 27),
        ),
        isArchived: false,
        createdAt: DateTime.utc(2026, 12, 27),
        updatedAt: DateTime.utc(2026, 12, 27),
      );
      expect(
        findExactOpenFoodFactsCatalogMatch([entry], '4902888711114'),
        same(entry),
      );
      expect(
        findExactOpenFoodFactsCatalogMatch([entry], '490288871111'),
        isNull,
      );
    });
  });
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

class _FailingClient implements OpenFoodFactsHttpClient {
  @override
  Future<String> getProduct(String code) => Future.error(StateError('offline'));
}

class _NotFoundClient implements OpenFoodFactsHttpClient {
  @override
  Future<String> getProduct(String code) =>
      Future.error(const OpenFoodFactsProductNotFoundException());
}

String _response() => '''
{
  "status": "success",
  "result": {"id": "product_found"},
  "product": {
    "code": "4902888711114",
    "product_name": "ENERGY inゼリー エネルギーマスカット味",
    "brands": "Morinaga",
    "quantity": "180 g",
    "serving_size": "180 g",
    "nutrition_data_per": "100g",
    "nutriments": {
      "energy-kcal_100g": 100,
      "proteins_100g": 0,
      "fat_100g": 0,
      "carbohydrates_100g": 25,
      "energy-kcal_serving": 180,
      "proteins_serving": 0,
      "fat_serving": 0,
      "carbohydrates_serving": 45
    }
  }
}
''';

String _jsonProduct({
  required String code,
  required String nutritionPer,
  required Map<String, Object?> nutrients,
  String? name = 'Food',
  String? brand,
  String? quantity,
  String? servingSize,
  String? imageUrl,
}) =>
    '{"status":"success","result":{"id":"product_found"},'
    '"product":{"code":"$code",'
    '"product_name":${name == null ? 'null' : '"$name"'},'
    '"brands":${brand == null ? 'null' : '"$brand"'},'
    '"quantity":${quantity == null ? 'null' : '"$quantity"'},'
    '"serving_size":${servingSize == null ? 'null' : '"$servingSize"'},'
    '${imageUrl == null ? '' : '"image_url":"$imageUrl",'}'
    '"nutrition_data_per":"$nutritionPer",'
    '"nutriments":${_encodeMap(nutrients)}}}';

String _v3Product({required String code}) =>
    '''
{"status":"success","result":{"id":"product_found"},"product":{
"code":"$code","product_name":"Food","nutrition_data_per":"100g","nutriments":{}}}
''';

String _encodeMap(Map<String, Object?> values) =>
    '{${values.entries.map((entry) => '"${entry.key}":${entry.value}').join(',')}}';

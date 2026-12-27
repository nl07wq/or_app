import 'dart:convert';

import '../models/food_catalog_models.dart';
import '../models/food_quantity_models.dart';
import '../models/nutrition_models.dart';
import 'open_food_facts_client.dart';
import 'open_food_facts_exceptions.dart';

enum OpenFoodFactsLookupState {
  found,
  notFound,
  insufficientNutrition,
  invalidResponse,
  failed,
}

FoodCatalogEntry? findExactOpenFoodFactsCatalogMatch(
  Iterable<FoodCatalogEntry> entries,
  String code,
) {
  for (final entry in entries) {
    if (entry.barcodeValue == code) return entry;
  }
  return null;
}

class OpenFoodFactsCandidate {
  const OpenFoodFactsCandidate({
    required this.code,
    required this.name,
    required this.brand,
    required this.quantityText,
    required this.servingText,
    required this.imageUrl,
    required this.basis,
    required this.nutrition,
  });

  final String code;
  final String? name;
  final String? brand;
  final String? quantityText;
  final String? servingText;
  final String? imageUrl;
  final FoodQuantityDefinition? basis;
  final NutritionSnapshot nutrition;

  String get basisLabel => basis == null
      ? '栄養値の基準量を特定できません'
      : switch (basis!.unit) {
          FoodQuantityUnit.gram => '${_number(basis!.value)}gあたり',
          FoodQuantityUnit.milliliter => '${_number(basis!.value)}mlあたり',
          FoodQuantityUnit.serving => '${_number(basis!.value)}食分',
          _ => '${_number(basis!.value)} ${basis!.unit.stableId}あたり',
        };

  static OpenFoodFactsCandidate? fromProduct(Map<String, Object?> product) {
    final code = _string(product['code']);
    if (code == null) return null;
    final serving = _physicalQuantity(_string(product['serving_size']));
    final nutrients = _map(product['nutriments']);
    if (nutrients == null) return null;

    FoodQuantityDefinition? basis;
    NutritionSnapshot nutrition = NutritionSnapshot();

    // Serving values are used only as a complete, explicitly-sized serving.
    // This prevents a 100 g value from being presented as a whole package.
    if (serving != null && _hasAny(nutrients, '_serving')) {
      basis = serving;
      nutrition = _readNutrition(nutrients, '_serving');
    } else {
      final declaredBasis = _string(
        product['nutrition_data_per'],
      )?.toLowerCase().replaceAll(RegExp(r'\s+'), '');
      final suffix = switch (declaredBasis) {
        '100g' => '_100g',
        '100ml' => '_100ml',
        _ => null,
      };
      if (suffix != null) {
        basis = FoodQuantityDefinition(
          value: 100,
          unit: suffix == '_100ml'
              ? FoodQuantityUnit.milliliter
              : FoodQuantityUnit.gram,
        );
        nutrition = _readNutrition(nutrients, suffix);
      }
    }

    final productName = _string(product['product_name']);
    final brand = _string(product['brands']);
    final quantity = _string(product['quantity']);
    final image =
        _string(product['image_url']) ?? _string(product['image_front_url']);
    final hasNutrition = !nutrition.isEmpty;
    return OpenFoodFactsCandidate(
      code: code,
      name: productName,
      brand: brand,
      quantityText: quantity,
      servingText: _string(product['serving_size']),
      imageUrl: image,
      basis: basis,
      nutrition: nutrition,
    )._withUnavailableBasisIfNeeded(hasNutrition);
  }

  OpenFoodFactsCandidate _withUnavailableBasisIfNeeded(bool hasNutrition) {
    if (basis != null || !hasNutrition) return this;
    return OpenFoodFactsCandidate(
      code: code,
      name: name,
      brand: brand,
      quantityText: quantityText,
      servingText: servingText,
      imageUrl: imageUrl,
      basis: null,
      nutrition: NutritionSnapshot(),
    );
  }
}

class OpenFoodFactsLookupResult {
  const OpenFoodFactsLookupResult(this.state, {this.candidate, this.message});

  final OpenFoodFactsLookupState state;
  final OpenFoodFactsCandidate? candidate;
  final String? message;
}

class OpenFoodFactsLookup {
  OpenFoodFactsLookup({OpenFoodFactsHttpClient? client})
    : _client = client ?? PlatformOpenFoodFactsHttpClient();

  final OpenFoodFactsHttpClient _client;

  Future<OpenFoodFactsLookupResult> lookup(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty || !RegExp(r'^\d+$').hasMatch(code)) {
      return const OpenFoodFactsLookupResult(
        OpenFoodFactsLookupState.failed,
        message: 'JANコードを数字で入力してください。',
      );
    }
    try {
      final body = await _client.getProduct(code);
      final root = _map(jsonDecode(body));
      if (root == null) {
        return _invalidResponse();
      }
      final status = _string(root['status']);
      final resultId = _string(_map(root['result'])?['id']);
      if ((status == 'success' || status == 'failure') &&
          resultId == 'product_not_found') {
        return const OpenFoodFactsLookupResult(
          OpenFoodFactsLookupState.notFound,
          message: 'Open Food Factsに商品が登録されていません。',
        );
      }
      if (status != 'success' || resultId != 'product_found') {
        return _invalidResponse();
      }
      final product = _map(root['product']);
      if (product == null || _string(product['code']) != code) {
        return _invalidResponse();
      }
      final candidate = OpenFoodFactsCandidate.fromProduct(product);
      if (candidate == null) {
        return _invalidResponse();
      }
      if (candidate.basis == null ||
          candidate.nutrition.calories == null ||
          candidate.nutrition.protein == null ||
          candidate.nutrition.fat == null ||
          candidate.nutrition.carbohydrate == null) {
        return OpenFoodFactsLookupResult(
          OpenFoodFactsLookupState.insufficientNutrition,
          candidate: candidate,
          message: '栄養値または栄養値の基準量が不足しています。手入力できます。',
        );
      }
      return OpenFoodFactsLookupResult(
        OpenFoodFactsLookupState.found,
        candidate: candidate,
      );
    } on OpenFoodFactsProductNotFoundException {
      return const OpenFoodFactsLookupResult(
        OpenFoodFactsLookupState.notFound,
        message: 'Open Food Factsに商品が登録されていません。',
      );
    } catch (_) {
      return const OpenFoodFactsLookupResult(
        OpenFoodFactsLookupState.failed,
        message: '商品検索に失敗しました。通信状態を確認して再試行してください。',
      );
    }
  }
}

OpenFoodFactsLookupResult _invalidResponse() => const OpenFoodFactsLookupResult(
  OpenFoodFactsLookupState.invalidResponse,
  message: 'Open Food Factsから不正な商品応答が返されました。手入力できます。',
);

NutritionSnapshot _readNutrition(Map<String, Object?> values, String suffix) =>
    NutritionSnapshot(
      calories: _numberValue(values['energy-kcal$suffix']),
      protein: _numberValue(values['proteins$suffix']),
      fat: _numberValue(values['fat$suffix']),
      carbohydrate: _numberValue(values['carbohydrates$suffix']),
    );

bool _hasAny(Map<String, Object?> values, String suffix) => [
  'energy-kcal',
  'proteins',
  'fat',
  'carbohydrates',
].any((key) => values.containsKey('$key$suffix'));

FoodQuantityDefinition? _physicalQuantity(String? value) {
  if (value == null) return null;
  final match = RegExp(
    r'^\s*(\d+(?:[.,]\d+)?)\s*(g|gr|gram(?:s)?|ml|milliliter(?:s)?)\s*$',
    caseSensitive: false,
  ).firstMatch(value);
  if (match == null) return null;
  final amount = double.tryParse(match.group(1)!.replaceAll(',', '.'));
  if (amount == null || amount <= 0) return null;
  final unit = match.group(2)!.toLowerCase().startsWith('m')
      ? FoodQuantityUnit.milliliter
      : FoodQuantityUnit.gram;
  return FoodQuantityDefinition(value: amount, unit: unit);
}

FoodQuantityDefinition? parseOpenFoodFactsQuantityText(String? value) =>
    _physicalQuantity(value);

Map<String, Object?>? _map(Object? value) => value is Map
    ? value.map((key, value) => MapEntry(key.toString(), value))
    : null;

String? _string(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

double? _numberValue(Object? value) {
  if (value is num) return value.toDouble();
  return value is String ? double.tryParse(value) : null;
}

String _number(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

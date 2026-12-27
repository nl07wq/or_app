import 'food_v2_json.dart';

enum FoodQuantityUnit {
  gram,
  milliliter,
  piece,
  pack,
  serving;

  String get stableId => name;

  bool get isPhysical => this == gram || this == milliliter;

  static FoodQuantityUnit fromStableId(String value) {
    try {
      return values.byName(value);
    } on ArgumentError {
      throw FormatException('Unknown FOOD quantity unit: $value.');
    }
  }
}

/// Versioned Meal-entry interpretation for the two usage controls.  Older
/// formal records have no marker and retain their stored consumed nutrition.
enum FoodMealQuantitySemantics {
  legacyDivision,
  multiplicativeV21,
  multiplicativeV22;

  bool get isMultiplicative =>
      this == multiplicativeV21 || this == multiplicativeV22;

  String get stableId => name;

  static FoodMealQuantitySemantics fromStableId(String value) {
    try {
      return values.byName(value);
    } on ArgumentError {
      throw FormatException('Unknown FOOD quantity semantics: $value.');
    }
  }
}

/// Shared Meal usage calculation. Registered basis remains immutable; AMOUNT
/// and QUANTITY both contribute positively to consumed TOTAL.
abstract final class FoodMealUsage {
  static FoodQuantityDefinition? packageQuantityInBase({
    required double? packageQuantity,
    required FoodQuantityUnit? packageUnit,
    required FoodQuantityUnit baseUnit,
  }) {
    if (packageQuantity == null ||
        !packageQuantity.isFinite ||
        packageQuantity <= 0 ||
        packageUnit != baseUnit) {
      return null;
    }
    return FoodQuantityDefinition(value: packageQuantity, unit: packageUnit!);
  }

  static double physicalTotal({
    required double amount,
    required double quantity,
    required FoodQuantityUnit selectedUnit,
    required FoodQuantityUnit baseUnit,
    bool usePackage = false,
    FoodQuantityDefinition? packageBaseQuantity,
  }) {
    _validatePositive(amount, 'amount');
    _validatePositive(quantity, 'quantity');
    if (!usePackage && selectedUnit == baseUnit) {
      final total = amount * quantity;
      _validatePositive(total, 'total');
      return total;
    }
    if ((usePackage || selectedUnit == FoodQuantityUnit.pack) &&
        packageBaseQuantity != null &&
        packageBaseQuantity.unit == baseUnit) {
      final total = packageBaseQuantity.value * amount * quantity;
      _validatePositive(total, 'total');
      return total;
    }
    throw ArgumentError('Selected FOOD unit has no explicit base conversion.');
  }

  static double totalUsedUnits({
    required double usedAmount,
    required double quantity,
  }) {
    _validatePositive(usedAmount, 'usedAmount');
    _validatePositive(quantity, 'quantity');
    return usedAmount * quantity;
  }

  static double nutritionMultiplier({
    required double usedAmount,
    required double quantity,
    required double registeredBasisAmount,
  }) {
    _validatePositive(registeredBasisAmount, 'registeredBasisAmount');
    return totalUsedUnits(usedAmount: usedAmount, quantity: quantity) /
        registeredBasisAmount;
  }

  static void _validatePositive(double value, String name) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(value, name, 'Must be positive and finite.');
    }
  }
}

class FoodQuantityDefinition {
  static const _fields = {'value', 'unit', 'basisValue', 'basisUnit'};

  final double value;
  final FoodQuantityUnit unit;
  final double? basisValue;
  final FoodQuantityUnit? basisUnit;

  FoodQuantityDefinition({
    required this.value,
    required this.unit,
    this.basisValue,
    this.basisUnit,
  }) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(value, 'value', 'Quantity must be positive.');
    }
    if (unit.isPhysical && (basisValue != null || basisUnit != null)) {
      throw ArgumentError.value(unit, 'unit', 'Physical units have no basis.');
    }
    if ((basisValue == null) != (basisUnit == null)) {
      throw ArgumentError(
        'basisValue and basisUnit must be provided together.',
      );
    }
    if (basisValue != null && (!basisValue!.isFinite || basisValue! <= 0)) {
      throw ArgumentError.value(basisValue, 'basisValue');
    }
    if (basisUnit != null && !basisUnit!.isPhysical) {
      throw ArgumentError.value(basisUnit, 'basisUnit');
    }
  }

  Map<String, Object?> toJson() => {
    'value': value,
    'unit': unit.stableId,
    'basisValue': basisValue,
    'basisUnit': basisUnit?.stableId,
  };

  factory FoodQuantityDefinition.fromJson(Map<String, Object?> json) {
    rejectUnknownFields(json, _fields, 'FOOD quantity');
    final unit = requireString(json, 'unit', 'FOOD quantity');
    final basisUnit = requireNullableString(json, 'basisUnit', 'FOOD quantity');
    return FoodQuantityDefinition(
      value: requireNumber(json, 'value', 'FOOD quantity'),
      unit: FoodQuantityUnit.fromStableId(unit),
      basisValue: requireNullableNumber(json, 'basisValue', 'FOOD quantity'),
      basisUnit: basisUnit == null
          ? null
          : FoodQuantityUnit.fromStableId(basisUnit),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../../core/models/food_item.dart';
import '../../../core/models/meal_data.dart';
import '../../../core/models/meal_type.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/operation_button.dart';
import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/operation_description.dart';
import '../../../core/widgets/operation_text_field.dart';
import '../../../core/widgets/section_header.dart';

import '../data/water_quick_presets.dart';
import '../food_nutrition_formatter.dart';
import '../models/food_catalog_models.dart';
import '../models/food_entry_sources.dart';
import '../models/food_meal_master_models.dart';
import '../models/food_provenance_models.dart';
import '../models/food_quantity_models.dart';
import '../models/nutrition_models.dart';
import '../models/recipe_models_v2.dart';
import '../food_catalog_page.dart';
import '../../repositories/app_repository_container.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';
import '../services/food_input_capture_gateway.dart';
import 'food_meal_type_icon.dart';
import '../services/food_nutrition_recalculation.dart';
import '../services/food_recipe_nutrition.dart';
import '../services/open_food_facts_lookup.dart';
import '../services/food_meal_master_expander.dart';
import '../services/japanese_nutrition_ocr_parser.dart';
import '../services/japanese_package_ocr_parser.dart';
import 'food_input_fields.dart';
import 'food_item_list.dart';
import 'food_saved_floating_hud.dart';
import 'food_ocr_scanner.dart';
import 'food_thumbnail.dart';
import 'food_total_card.dart';
import 'food_supply_v13.dart';
import 'open_food_facts_candidate_page.dart';

class FoodInputForm extends StatefulWidget {
  final Future<bool> Function(MealData data) onSave;
  final Future<bool> Function(
    MealData data,
    List<FoodCatalogEntry?> catalogSources,
    List<FoodRecipeDefinition?> recipeSources,
    List<FoodQuantityUnit> quantityUnits,
  )?
  onSaveWithCatalog;
  final Future<bool> Function(MealData data, FoodEntrySources sources)?
  onSaveWithSources;
  final MealData? initialMeal;
  final String? initialDate;
  final FoodEntrySources? initialSources;
  final Map<String, FoodCatalogEntry> visualCatalogEntries;
  final FoodInputCaptureGateway? captureGateway;
  final OpenFoodFactsLookup? openFoodFactsLookup;
  final ScrollController? scrollController;

  const FoodInputForm({
    super.key,
    required this.onSave,
    this.onSaveWithCatalog,
    this.onSaveWithSources,
    this.initialMeal,
    this.initialDate,
    this.initialSources,
    this.visualCatalogEntries = const {},
    this.captureGateway,
    this.openFoodFactsLookup,
    this.scrollController,
  });

  @override
  State<FoodInputForm> createState() => _FoodInputFormState();
}

enum _FoodEntryInputMode { manual, databaseFood, databaseRecipe, databaseMeal }

enum _RecipeAdjustmentMode { recipeQuantity, ingredientAdjust }

class _SelectorOption extends StatelessWidget {
  const _SelectorOption({
    required this.icon,
    required this.label,
    this.mealType,
  });

  final IconData icon;
  final String label;
  final MealType? mealType;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (mealType != null)
        FoodMealTypeIcon(type: mealType!, size: 24)
      else
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 14)),
    ],
  );
}

class _DatabaseFoodSelection {
  const _DatabaseFoodSelection(this.value, this.mode);

  final Object value;
  final _FoodEntryInputMode mode;
}

class _RecipeIngredientDraft {
  const _RecipeIngredientDraft(this.source, this.quantity);

  final RecipeIngredientV2 source;
  final double quantity;
}

/// Numeric text has an editing phase that is distinct from a committed FOOD
/// value. In particular, Dart accepts `0.` as `0`, even though the user may
/// still be typing `0.5`. Never send anything except a positive, complete
/// value into the Meal calculation model.
enum _FoodNumericTextState { valid, transient, invalid }

class _FoodNumericTextValue {
  const _FoodNumericTextValue._(this.state, this.value);

  final _FoodNumericTextState state;
  final double? value;

  factory _FoodNumericTextValue.parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty || text == '.' || text.endsWith('.')) {
      return const _FoodNumericTextValue._(
        _FoodNumericTextState.transient,
        null,
      );
    }
    final value = double.tryParse(text);
    if (value == null || !value.isFinite || value <= 0) {
      return const _FoodNumericTextValue._(_FoodNumericTextState.invalid, null);
    }
    return _FoodNumericTextValue._(_FoodNumericTextState.valid, value);
  }
}

class _FoodInputFormState extends State<FoodInputForm> {
  static const double _defaultBaseAmount = 100;
  static const double _defaultAmount = 1;

  final foodNameController = TextEditingController();
  final brandController = TextEditingController();
  final barcodeController = TextEditingController();
  final packageQuantityController = TextEditingController();
  final calorieController = TextEditingController();
  final proteinController = TextEditingController();
  final fatController = TextEditingController();
  final carbohydrateController = TextEditingController();
  final baseAmountController = TextEditingController();
  final amountController = TextEditingController();
  final quantityController = TextEditingController(text: '1');
  final waterVolumeController = TextEditingController();
  final memoController = TextEditingController();
  final foodMemoController = TextEditingController();
  final _pendingQuantityController = TextEditingController();
  final _pendingUsedAmountController = TextEditingController();
  bool _pendingUsageIsPackage = false;
  final _recipeQuantityController = TextEditingController(text: '1');
  final _foodSearchController = TextEditingController();
  final _foodSearchFocusNode = FocusNode();
  final _calorieFocusNode = FocusNode();
  final _proteinFocusNode = FocusNode();
  final _fatFocusNode = FocusNode();
  final _carbohydrateFocusNode = FocusNode();
  final _recipeSearchController = TextEditingController();
  final _mealSearchController = TextEditingController();
  final _mealItemUsedAmountController = TextEditingController();
  final _mealItemQuantityController = TextEditingController();
  final List<TextEditingController> _recipeIngredientControllers = [];
  final List<TextEditingController> _mealItemRecipeIngredientControllers = [];

  MealType mealType = MealType.breakfast;

  final List<FoodItem> items = [];
  final List<FoodCatalogEntry?> _catalogSources = [];
  final List<FoodRecipeDefinition?> _recipeSources = [];
  final List<FoodRecipeDefinition?> _recipeInstanceSnapshots = [];
  final List<FoodQuantityUnit> _quantityUnits = [];
  final List<String?> _foodReferenceIds = [];
  final List<String?> _recipeReferenceIds = [];
  final List<String?> _mealItemIds = [];
  final List<FoodDataProvenance?> _provenanceSnapshots = [];
  final List<NutritionStatus?> _nutritionStatuses = [];
  final List<String?> _brandSnapshots = [];
  final List<FoodCatalogCategory?> _categories = [];
  final List<String?> _itemMemos = [];
  final List<double?> _usageSetAmounts = [];
  final List<double?> _usageSetQuantities = [];
  final List<FoodMealQuantitySemantics?> _quantitySemantics = [];
  final List<FoodQuantityUnit?> _usageSetUnits = [];
  final List<bool?> _usageSetUsesPackage = [];
  // Formal meal snapshots keep this legacy-named field for compatibility.
  // New values are derived only from PACKAGE QTY when its unit matches BASE.
  final List<FoodQuantityDefinition?> _packageBaseQuantities = [];
  FoodCatalogEntry? _currentCatalogSource;
  FoodRecipeDefinition? _currentRecipeSource;
  FoodCatalogCategory category = FoodCatalogCategory.preparedFood;
  FoodQuantityUnit? packageUnit;
  FoodQuantityUnit _currentUsageUnit = FoodQuantityUnit.gram;
  bool _currentUsageIsPackage = false;
  bool _amountWasManuallyEdited = false;
  bool _basisWasManuallyEdited = false;

  int? _mealItemEditingIndex;
  String? _mealItemEditError;
  List<_RecipeIngredientDraft> _mealItemRecipeIngredients = const [];
  bool isWaterEntry = false;
  String? inputError;
  FoodQuantityUnit baseUnit = FoodQuantityUnit.gram;
  double? _rawCalories;
  double? _rawProtein;
  double? _rawFat;
  double? _rawCarbohydrate;
  bool _isSaving = false;
  DateTime? _editDate;
  bool _capturingNutrition = false;
  bool _capturingBarcode = false;
  bool _searchingBarcode = false;
  _FoodEntryInputMode _inputMode = _FoodEntryInputMode.manual;
  _DatabaseFoodSelection? _pendingDatabaseSelection;
  FoodRecipeDefinition? _pendingRecipeSource;
  String? _expandedMealId;
  final _mealPreviews = <String, Future<FoodMealMasterExpansion>>{};
  List<_RecipeIngredientDraft> _pendingRecipeIngredients = const [];
  _RecipeAdjustmentMode _recipeAdjustmentMode =
      _RecipeAdjustmentMode.recipeQuantity;
  bool _pendingRecipeIngredientsCustomized = false;
  bool _addingDatabaseItem = false;
  bool _foodListExpanded = false;
  bool _recipeListExpanded = false;
  bool _mealListExpanded = false;
  Future<List<FoodCatalogEntry>>? _foodDiscoveryFuture;
  Future<List<FoodRecipeDefinition>>? _recipeDiscoveryFuture;
  Future<List<FoodMealMaster>>? _mealDiscoveryFuture;
  final _quantityConfirmationKey = GlobalKey();
  double? _databaseListScrollOffset;

  FoodInputCaptureGateway get _captureGateway =>
      widget.captureGateway ?? createFoodInputCaptureGateway();

  @override
  void initState() {
    super.initState();
    _setDefaultMeasurementInputs();

    final meal = widget.initialMeal;
    _editDate =
        DateTime.tryParse(meal?.date ?? widget.initialDate ?? '') ??
        DateTime.now();

    if (meal == null) {
      return;
    }

    mealType = MealType.values.firstWhere(
      (e) => e.label == meal.mealType,
      orElse: () => MealType.breakfast,
    );

    memoController.text = meal.memo;
    isWaterEntry = meal.isWaterEntry;
    waterVolumeController.text = meal.waterMl?.toString() ?? '';

    items.addAll(meal.items);
    final sources = widget.initialSources;
    if (sources != null && sources.quantityUnits.length != meal.items.length) {
      throw ArgumentError('FOOD editor sources must match initial meal items.');
    }
    _catalogSources.addAll(
      sources?.catalogSources ?? List.filled(meal.items.length, null),
    );
    _recipeSources.addAll(
      sources?.recipeSources ?? List.filled(meal.items.length, null),
    );
    _recipeInstanceSnapshots.addAll(
      sources?.recipeInstanceSnapshots ?? List.filled(meal.items.length, null),
    );
    _quantityUnits.addAll(
      sources?.quantityUnits ??
          meal.items.map(
            (item) => item.baseUnit == FoodBaseUnit.ml
                ? FoodQuantityUnit.milliliter
                : FoodQuantityUnit.gram,
          ),
    );
    _foodReferenceIds.addAll(
      sources?.foodReferenceIds ?? List.filled(meal.items.length, null),
    );
    _recipeReferenceIds.addAll(
      sources?.recipeReferenceIds ?? List.filled(meal.items.length, null),
    );
    _mealItemIds.addAll(
      sources?.mealItemIds ?? List.filled(meal.items.length, null),
    );
    _provenanceSnapshots.addAll(
      sources?.provenanceSnapshots ?? List.filled(meal.items.length, null),
    );
    _nutritionStatuses.addAll(
      sources?.nutritionStatuses ?? List.filled(meal.items.length, null),
    );
    _brandSnapshots.addAll(
      sources?.brandSnapshots ?? List.filled(meal.items.length, null),
    );
    _categories.addAll(
      sources?.categories ?? List.filled(meal.items.length, null),
    );
    _itemMemos.addAll(sources?.memos ?? List.filled(meal.items.length, null));
    _usageSetAmounts.addAll(
      sources?.usageSetAmounts ?? List.filled(meal.items.length, null),
    );
    _usageSetQuantities.addAll(
      sources?.usageSetQuantities ?? List.filled(meal.items.length, null),
    );
    _quantitySemantics.addAll(
      sources?.quantitySemantics ?? List.filled(meal.items.length, null),
    );
    _usageSetUnits.addAll(
      sources?.usageSetUnits ?? List.filled(meal.items.length, null),
    );
    _usageSetUsesPackage.addAll(
      sources?.usageSetUsesPackage ??
          List<bool?>.filled(meal.items.length, null),
    );
    _packageBaseQuantities.addAll(
      sources?.packageBaseQuantities ?? List.filled(meal.items.length, null),
    );
  }

  @override
  void dispose() {
    foodNameController.dispose();
    brandController.dispose();
    barcodeController.dispose();
    packageQuantityController.dispose();
    calorieController.dispose();
    proteinController.dispose();
    fatController.dispose();
    carbohydrateController.dispose();
    baseAmountController.dispose();
    amountController.dispose();
    quantityController.dispose();
    waterVolumeController.dispose();
    memoController.dispose();
    foodMemoController.dispose();
    _pendingQuantityController.dispose();
    _pendingUsedAmountController.dispose();
    _recipeQuantityController.dispose();
    _foodSearchController.dispose();
    _foodSearchFocusNode.dispose();
    _calorieFocusNode.dispose();
    _proteinFocusNode.dispose();
    _fatFocusNode.dispose();
    _carbohydrateFocusNode.dispose();
    _recipeSearchController.dispose();
    _mealSearchController.dispose();
    _mealItemUsedAmountController.dispose();
    _mealItemQuantityController.dispose();
    for (final controller in _recipeIngredientControllers) {
      controller.dispose();
    }
    for (final controller in _mealItemRecipeIngredientControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  FoodItem? _currentFoodItem({int quantity = 1}) {
    final name = foodNameController.text.trim();

    if (name.isEmpty) {
      return null;
    }

    final currentCatalog = _currentCatalogSource;
    if (currentCatalog != null && _currentRecipeSource == null) {
      final amount = double.tryParse(amountController.text.trim());
      final multiplier = double.tryParse(quantityController.text.trim());
      if (multiplier == null || !multiplier.isFinite || multiplier <= 0) {
        return null;
      }
      if (amount == null || !amount.isFinite || amount <= 0) return null;
      try {
        final usedAmount = FoodMealUsage.physicalTotal(
          amount: amount,
          quantity: multiplier,
          selectedUnit: _currentUsageUnit,
          baseUnit: currentCatalog.baseQuantity.unit,
          usePackage: _currentUsageIsPackage,
          packageBaseQuantity: _catalogPackageQuantityInBase(currentCatalog),
        );
        return _databaseFoodItem(
          currentCatalog,
          usedAmount: usedAmount,
          basisQuantity: _catalogSourceBaseAmount(currentCatalog),
        );
      } on ArgumentError {
        return null;
      }
    }

    final calories =
        _rawCalories ?? double.tryParse(calorieController.text.trim());
    final protein =
        _rawProtein ?? double.tryParse(proteinController.text.trim());
    final fat = _rawFat ?? double.tryParse(fatController.text.trim());
    final carbohydrate =
        _rawCarbohydrate ?? double.tryParse(carbohydrateController.text.trim());
    if ([
      calories,
      protein,
      fat,
      carbohydrate,
    ].any((value) => value == null || !value.isFinite || value < 0)) {
      return null;
    }

    if (_currentRecipeSource != null) {
      final servings = double.tryParse(amountController.text.trim());
      if (servings == null || !servings.isFinite || servings <= 0) return null;
      return FoodItem(
        name: name,
        calories: calories!,
        protein: protein!,
        fat: fat!,
        carbohydrate: carbohydrate!,
        quantity: quantity,
        amount: servings,
        baseAmount: 1,
        baseUnit: FoodBaseUnit.g,
        amountMode: FoodAmountMode.baseMultiplier,
      );
    }

    final baseAmount = double.tryParse(baseAmountController.text.trim());
    final amount = double.tryParse(amountController.text.trim());
    final multiplier = double.tryParse(quantityController.text.trim());
    if (baseAmount == null ||
        !baseAmount.isFinite ||
        baseAmount <= 0 ||
        amount == null ||
        !amount.isFinite ||
        amount <= 0 ||
        multiplier == null ||
        !multiplier.isFinite ||
        multiplier <= 0) {
      return null;
    }

    try {
      final physicalAmount = FoodMealUsage.physicalTotal(
        amount: amount,
        quantity: multiplier,
        selectedUnit: _currentUsageUnit,
        baseUnit: baseUnit,
        usePackage: _currentUsageIsPackage,
        packageBaseQuantity: _currentPackageQuantityInBase,
      );
      return FoodItem(
        name: name,
        calories: calories!,
        protein: protein!,
        fat: fat!,
        carbohydrate: carbohydrate!,
        quantity: quantity,
        amount: physicalAmount,
        baseAmount: baseAmount,
        baseUnit: baseUnit == FoodQuantityUnit.milliliter
            ? FoodBaseUnit.ml
            : FoodBaseUnit.g,
        amountMode: FoodAmountMode.physicalAmount,
      );
    } on ArgumentError {
      return null;
    }
  }

  List<FoodItem> get previewItems {
    final result = List<FoodItem>.from(items);

    final editingIndex = _mealItemEditingIndex;
    if (editingIndex != null && editingIndex < result.length) {
      final draft = _mealItemDraft();
      if (draft != null) result[editingIndex] = draft;
    }

    final current = _currentFoodItem();

    if (current != null) {
      result.add(current);
    }

    return result;
  }

  void _clearFoodInputs() {
    foodNameController.clear();
    brandController.clear();
    barcodeController.clear();
    packageQuantityController.clear();
    foodMemoController.clear();
    calorieController.clear();
    proteinController.clear();
    fatController.clear();
    carbohydrateController.clear();
    _clearRawNutrition();
    baseAmountController.clear();
    amountController.clear();
    quantityController.text = '1';
    baseUnit = FoodQuantityUnit.gram;
    category = FoodCatalogCategory.preparedFood;
    packageUnit = null;
    _currentUsageUnit = baseUnit;
    _currentUsageIsPackage = false;
    _amountWasManuallyEdited = false;
    _basisWasManuallyEdited = false;
    _setDefaultMeasurementInputs();
    inputError = null;
    _currentCatalogSource = null;
    _currentRecipeSource = null;
  }

  void _setDefaultMeasurementInputs() {
    baseAmountController.text = _formatAmount(_defaultBaseAmount);
    amountController.text = _formatAmount(_defaultBaseAmount);
    quantityController.text = '1';
  }

  void _onAmountChanged(String _) {
    setState(() {
      _amountWasManuallyEdited = true;
      inputError = null;
    });
  }

  void _syncUntouchedAmountToUsage() {
    if (_amountWasManuallyEdited) return;
    if (_currentUsageIsPackage) {
      amountController.text = '1';
      return;
    }
    final baseAmount = double.tryParse(baseAmountController.text.trim());
    if (baseAmount == null || !baseAmount.isFinite || baseAmount <= 0) return;
    amountController.text = _formatAmount(baseAmount);
  }

  void _onBaseAmountChanged(String source) {
    _basisWasManuallyEdited = true;
    _updateBaseAmount(source);
  }

  void _updateBaseAmount(String source) {
    final nextBaseAmount = double.tryParse(source.trim());
    setState(() {
      inputError = null;
      if (nextBaseAmount == null ||
          !nextBaseAmount.isFinite ||
          nextBaseAmount <= 0) {
        return;
      }
      _syncUntouchedAmountToUsage();
    });
  }

  void _recalculateNutrition() {
    final nutrition = _editableNutrition();
    final reason = _recalculationBlockReason;
    if (reason != null) {
      setState(() => inputError = foodManualNutritionValidationMessage(reason));
      return;
    }
    final result = FoodNutritionRecalculation.preview(
      packageQuantity: double.tryParse(packageQuantityController.text.trim()),
      packageUnit: packageUnit,
      basisQuantity: double.tryParse(baseAmountController.text.trim()),
      basisUnit: baseUnit,
      nutrition: nutrition,
    ).recalculated;
    setState(() {
      _rawCalories = result.calories;
      _rawProtein = result.protein;
      _rawFat = result.fat;
      _rawCarbohydrate = result.carbohydrate;
      calorieController.text = result.calories == null
          ? ''
          : FoodNutritionFormatter.calories(result.calories!);
      proteinController.text = result.protein == null
          ? ''
          : FoodNutritionFormatter.macro(result.protein!);
      fatController.text = result.fat == null
          ? ''
          : FoodNutritionFormatter.macro(result.fat!);
      carbohydrateController.text = result.carbohydrate == null
          ? ''
          : FoodNutritionFormatter.macro(result.carbohydrate!);
      inputError = null;
    });
  }

  NutritionSnapshot _editableNutrition() => NutritionSnapshot(
    calories: _rawCalories ?? double.tryParse(calorieController.text.trim()),
    protein: _rawProtein ?? double.tryParse(proteinController.text.trim()),
    fat: _rawFat ?? double.tryParse(fatController.text.trim()),
    carbohydrate:
        _rawCarbohydrate ?? double.tryParse(carbohydrateController.text.trim()),
  );

  String? get _recalculationBlockReason {
    final nutrition = _editableNutrition();
    final values = [
      nutrition.calories,
      nutrition.protein,
      nutrition.fat,
      nutrition.carbohydrate,
    ];
    if (values.any(
      (value) => value != null && (!value.isFinite || value < 0),
    )) {
      return 'NUTRITION VALUES MUST BE ZERO OR GREATER.';
    }
    return FoodNutritionRecalculation.blockedReason(
      packageQuantity: double.tryParse(packageQuantityController.text.trim()),
      packageUnit: packageUnit,
      basisQuantity: double.tryParse(baseAmountController.text.trim()),
      basisUnit: baseUnit,
      nutrition: nutrition,
    );
  }

  void _onPackageQuantityChanged(String source) {
    setState(() {
      if (_currentUsageIsPackage && _currentPackageQuantityInBase == null) {
        _currentUsageUnit = baseUnit;
        _currentUsageIsPackage = false;
      }
      inputError = null;
    });
  }

  void _onPackageUnitChanged(FoodQuantityUnit? unit) {
    setState(() {
      packageUnit = unit;
      if (unit != null && !_basisWasManuallyEdited) {
        baseUnit = unit;
        final packageAmount = double.tryParse(
          packageQuantityController.text.trim(),
        );
        if (packageAmount != null &&
            packageAmount.isFinite &&
            packageAmount > 0) {
          baseAmountController.text = _formatAmount(packageAmount);
        }
        if (_currentUsageIsPackage && _currentUsageUnit != unit) {
          _currentUsageIsPackage = false;
        }
        _currentUsageUnit = unit;
        _syncUntouchedAmountToUsage();
      }
      if (unit == null) {
        _currentUsageUnit = baseUnit;
        _currentUsageIsPackage = false;
      } else if (unit != baseUnit && _currentUsageIsPackage) {
        _currentUsageUnit = baseUnit;
        _currentUsageIsPackage = false;
      }
      inputError = null;
    });
  }

  void _clearForm() {
    setState(() {
      items.clear();
      _catalogSources.clear();
      _recipeSources.clear();
      _recipeInstanceSnapshots.clear();
      _quantityUnits.clear();
      _foodReferenceIds.clear();
      _recipeReferenceIds.clear();
      _mealItemIds.clear();
      _provenanceSnapshots.clear();
      _nutritionStatuses.clear();
      _brandSnapshots.clear();
      _categories.clear();
      _itemMemos.clear();
      _usageSetAmounts.clear();
      _usageSetQuantities.clear();
      _quantitySemantics.clear();
      _usageSetUnits.clear();
      _usageSetUsesPackage.clear();
      mealType = MealType.breakfast;
      memoController.clear();
      waterVolumeController.clear();
      isWaterEntry = false;
      _clearFoodInputs();
    });
  }

  void _addWaterAmount(int amountMl) {
    final input = waterVolumeController.text.trim();
    final currentAmount = input.isEmpty ? 0.0 : double.tryParse(input);
    if (currentAmount == null || !currentAmount.isFinite || currentAmount < 0) {
      return;
    }

    final nextAmount = currentAmount + amountMl;
    waterVolumeController.text = nextAmount == nextAmount.roundToDouble()
        ? nextAmount.toStringAsFixed(0)
        : nextAmount.toString();
  }

  void addFood() {
    final item = _currentFoodItem();

    if (item == null) {
      setState(() => inputError = null);
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.unavailable,
      );
      FoodSavedFloatingHud.showFor(
        context,
        label: 'FOOD',
        failed: true,
        detail:
            'Enter valid food, base amount, quantity, and nutrition values.',
      );
      return;
    }

    setState(() {
      final isRecipe = _currentRecipeSource != null;
      items.add(item);
      _catalogSources.add(_currentCatalogSource);
      _recipeSources.add(_currentRecipeSource);
      _recipeInstanceSnapshots.add(null);
      _quantityUnits.add(baseUnit);
      _foodReferenceIds.add(_currentCatalogSource?.foodId);
      _recipeReferenceIds.add(_currentRecipeSource?.recipeId);
      _mealItemIds.add(null);
      _provenanceSnapshots.add(null);
      _nutritionStatuses.add(null);
      _brandSnapshots.add(_currentCatalogSource?.brand);
      _categories.add(_currentCatalogSource?.category);
      _itemMemos.add(null);
      _usageSetAmounts.add(
        isRecipe ? null : double.tryParse(amountController.text.trim()),
      );
      _usageSetQuantities.add(
        isRecipe ? null : double.tryParse(quantityController.text.trim()) ?? 1,
      );
      _usageSetUnits.add(
        isRecipe
            ? null
            : _currentUsageIsPackage
            ? FoodQuantityUnit.pack
            : _currentUsageUnit,
      );
      _usageSetUsesPackage.add(isRecipe ? null : _currentUsageIsPackage);
      _packageBaseQuantities.add(isRecipe ? null : _currentPackageBaseQuantity);
      _quantitySemantics.add(
        isRecipe ? null : FoodMealQuantitySemantics.multiplicativeV22,
      );
      inputError = null;
      _clearFoodInputs();
    });
    ActionableFeedbackRegion.resolveDeferred(ActionableFeedbackResult.accepted);
  }

  void removeFood(int index) {
    setState(() {
      items.removeAt(index);
      _catalogSources.removeAt(index);
      _recipeSources.removeAt(index);
      _recipeInstanceSnapshots.removeAt(index);
      _quantityUnits.removeAt(index);
      _foodReferenceIds.removeAt(index);
      _recipeReferenceIds.removeAt(index);
      _mealItemIds.removeAt(index);
      _provenanceSnapshots.removeAt(index);
      _nutritionStatuses.removeAt(index);
      _brandSnapshots.removeAt(index);
      _categories.removeAt(index);
      _itemMemos.removeAt(index);
      _usageSetAmounts.removeAt(index);
      _usageSetQuantities.removeAt(index);
      _quantitySemantics.removeAt(index);
      _usageSetUnits.removeAt(index);
      _usageSetUsesPackage.removeAt(index);
      _packageBaseQuantities.removeAt(index);

      if (_mealItemEditingIndex == index) {
        _cancelMealItemEdit();
      } else if (_mealItemEditingIndex != null &&
          _mealItemEditingIndex! > index) {
        _mealItemEditingIndex = _mealItemEditingIndex! - 1;
      }
    });
  }

  FoodQuantityUnit _sourceUnit(int index) => _catalogSources[index] == null
      ? _quantityUnits[index]
      : _catalogSourceUnit(_catalogSources[index]!);

  FoodQuantityDefinition? get _currentPackageBaseQuantity {
    final value = double.tryParse(packageQuantityController.text.trim());
    if (value == null || !value.isFinite || value <= 0) return null;
    return FoodMealUsage.packageQuantityInBase(
      packageQuantity: value,
      packageUnit: packageUnit,
      baseUnit: baseUnit,
    );
  }

  FoodQuantityDefinition? get _currentPackageQuantityInBase =>
      _currentPackageBaseQuantity;

  FoodQuantityDefinition? _catalogPackageQuantityInBase(
    FoodCatalogEntry entry,
  ) => FoodMealUsage.packageQuantityInBase(
    packageQuantity: entry.packageQuantity,
    packageUnit: entry.packageUnit,
    baseUnit: entry.baseQuantity.unit,
  );

  void _setMealItemEditText(TextEditingController controller, double value) {
    final text = _formatAmount(value);
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _openMealItemEditor(int index) {
    if (_mealItemEditingIndex != null || index >= items.length) return;
    final item = items[index];
    final recipeInstance =
        _recipeInstanceSnapshots[index] ?? _recipeSources[index];
    final isRecipe = recipeInstance != null;
    final isLegacyRecipe = !isRecipe && _recipeReferenceIds[index] != null;
    if (isLegacyRecipe) {
      setState(() {
        _mealItemEditingIndex = index;
        _mealItemEditError =
            'THIS LEGACY RECIPE ITEM DOES NOT RETAIN A SAFE EDITABLE COMPOSITION.';
      });
      return;
    }
    if (!isRecipe && !item.hasMeasuredAmount) {
      setState(() {
        _mealItemEditingIndex = index;
        _mealItemEditError =
            'THIS LEGACY ITEM DOES NOT RETAIN A SAFE EDITABLE AMOUNT.';
      });
      return;
    }
    final isMultiplicative =
        !isRecipe && (_quantitySemantics[index]?.isMultiplicative ?? false);
    final usedAmount = isRecipe
        ? null
        : isMultiplicative
        ? _usageSetAmounts[index]!
        : item.physicalAmount!;
    final quantity = isRecipe
        ? item.multiplier
        : isMultiplicative
        ? _usageSetQuantities[index]!
        : 1.0;
    setState(() {
      _mealItemEditingIndex = index;
      _mealItemEditError = null;
      if (recipeInstance != null) {
        _setMealItemRecipeDraft(recipeInstance);
      }
      if (usedAmount != null) {
        _setMealItemEditText(_mealItemUsedAmountController, usedAmount);
      }
      _setMealItemEditText(_mealItemQuantityController, quantity);
      quantityController.text = '1';
    });
  }

  void _changeMealItemUsedAmount(String text) {
    final index = _mealItemEditingIndex;
    final value = _FoodNumericTextValue.parse(text);
    if (index == null || value.state == _FoodNumericTextState.invalid) {
      setState(() => _mealItemEditError = 'ENTER A VALID AMOUNT.');
      return;
    }
    setState(() => _mealItemEditError = null);
  }

  void _changeMealItemQuantity(String text) {
    final index = _mealItemEditingIndex;
    final value = _FoodNumericTextValue.parse(text);
    if (index == null || value.state == _FoodNumericTextState.invalid) {
      setState(() => _mealItemEditError = 'ENTER A VALID QUANTITY.');
      return;
    }
    setState(() => _mealItemEditError = null);
  }

  void _adjustMealItemValue({required bool usedAmount, required double delta}) {
    final controller = usedAmount
        ? _mealItemUsedAmountController
        : _mealItemQuantityController;
    final current = _FoodNumericTextValue.parse(controller.text).value;
    if (current == null || current + delta <= 0) return;
    final next = _formatAmount(current + delta);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    if (usedAmount) {
      _changeMealItemUsedAmount(next);
    } else {
      _changeMealItemQuantity(next);
    }
  }

  FoodItem? _editedMealItem() {
    final index = _mealItemEditingIndex;
    if (index == null) return null;
    final item = items[index];
    final quantity = _FoodNumericTextValue.parse(
      _mealItemQuantityController.text,
    ).value;
    if (quantity == null) return null;
    if (_recipeInstanceSnapshots[index] != null ||
        _recipeSources[index] != null) {
      return item.copyWith(
        amount: quantity,
        amountMode: FoodAmountMode.baseMultiplier,
      );
    }
    final usedAmount = _FoodNumericTextValue.parse(
      _mealItemUsedAmountController.text,
    ).value;
    if (usedAmount == null) return null;
    return FoodItem(
      name: item.name,
      calories: item.calories,
      protein: item.protein,
      fat: item.fat,
      carbohydrate: item.carbohydrate,
      quantity: item.quantity,
      amount: FoodMealUsage.physicalTotal(
        amount: usedAmount,
        quantity: quantity,
        selectedUnit: _usageSetUnits[index] ?? _sourceUnit(index),
        baseUnit: _sourceUnit(index),
        usePackage: _usageSetUsesPackage[index] ?? false,
        packageBaseQuantity: _packageBaseQuantities[index],
      ),
      baseAmount: item.baseAmount,
      baseUnit: _sourceUnit(index) == FoodQuantityUnit.milliliter
          ? FoodBaseUnit.ml
          : FoodBaseUnit.g,
      amountMode: _catalogSources[index] == null
          ? item.amountMode
          : FoodAmountMode.physicalAmount,
    );
  }

  FoodItem? _mealItemDraft() {
    final index = _mealItemEditingIndex;
    if (index == null) return null;
    final recipeSource =
        _recipeInstanceSnapshots[index] ?? _recipeSources[index];
    if (recipeSource == null) return _editedMealItem();
    try {
      final instance = _recipeInstanceFromDrafts(
        recipeSource,
        _mealItemRecipeIngredients,
      );
      return _databaseRecipeItem(instance, items[index].multiplier);
    } on FormatException {
      return null;
    }
  }

  bool _commitMealItemEdit() {
    final index = _mealItemEditingIndex;
    final recipeSource = index == null
        ? null
        : _recipeInstanceSnapshots[index] ?? _recipeSources[index];
    if (index != null && recipeSource != null) {
      try {
        final instance = _recipeInstanceFromDrafts(
          recipeSource,
          _mealItemRecipeIngredients,
        );
        final edited = _databaseRecipeItem(instance, items[index].multiplier);
        if (edited == null) {
          throw const FormatException('RECIPE NUTRITION IS INCOMPLETE');
        }
        setState(() {
          items[index] = edited;
          _recipeInstanceSnapshots[index] = instance;
          _clearMealItemRecipeDraft();
          _mealItemEditingIndex = null;
          _mealItemEditError = null;
          _mealItemUsedAmountController.clear();
          _mealItemQuantityController.clear();
        });
        return true;
      } on FormatException catch (error) {
        setState(() => _mealItemEditError = error.message);
        return false;
      }
    }
    final edited = _editedMealItem();
    if (index == null || edited == null) {
      setState(() => _mealItemEditError = 'ENTER A VALID POSITIVE VALUE.');
      return false;
    }
    setState(() {
      items[index] = edited;
      _usageSetAmounts[index] = _FoodNumericTextValue.parse(
        _mealItemUsedAmountController.text,
      ).value!;
      _usageSetQuantities[index] = _FoodNumericTextValue.parse(
        _mealItemQuantityController.text,
      ).value!;
      _usageSetUnits[index] ??= _sourceUnit(index);
      _usageSetUsesPackage[index] ??= false;
      _quantitySemantics[index] = FoodMealQuantitySemantics.multiplicativeV22;
      _mealItemEditingIndex = null;
      _mealItemEditError = null;
      _mealItemUsedAmountController.clear();
      _mealItemQuantityController.clear();
    });
    return true;
  }

  void _saveMealItemEdit() => _commitMealItemEdit();

  void _cancelMealItemEdit() {
    _clearMealItemRecipeDraft();
    _mealItemEditingIndex = null;
    _mealItemEditError = null;
    _mealItemUsedAmountController.clear();
    _mealItemQuantityController.clear();
  }

  void _setMealItemRecipeDraft(FoodRecipeDefinition instance) {
    _clearMealItemRecipeDraft();
    final drafts = instance.ingredients
        .map(
          (ingredient) =>
              _RecipeIngredientDraft(ingredient, ingredient.quantity.value),
        )
        .toList(growable: false);
    _mealItemRecipeIngredients = drafts;
    _mealItemRecipeIngredientControllers.addAll(
      drafts.map(
        (draft) => TextEditingController(text: _formatAmount(draft.quantity)),
      ),
    );
  }

  void _clearMealItemRecipeDraft() {
    for (final controller in _mealItemRecipeIngredientControllers) {
      controller.dispose();
    }
    _mealItemRecipeIngredientControllers.clear();
    _mealItemRecipeIngredients = const [];
  }

  void _changeMealItemRecipeIngredient(int index, String raw) {
    final value = double.tryParse(raw.trim());
    if (value == null || !value.isFinite || value <= 0) {
      setState(() => _mealItemEditError = 'ENTER A VALID INGREDIENT AMOUNT.');
      return;
    }
    setState(() {
      final next = List<_RecipeIngredientDraft>.from(
        _mealItemRecipeIngredients,
      );
      next[index] = _RecipeIngredientDraft(next[index].source, value);
      _mealItemRecipeIngredients = next;
      _mealItemEditError = null;
    });
  }

  void _adjustMealItemRecipeIngredient(int index, double delta) {
    final controller = _mealItemRecipeIngredientControllers[index];
    final current = double.tryParse(controller.text.trim()) ?? 0;
    final next = current + delta;
    if (next <= 0) return;
    controller.text = _formatAmount(next);
    _changeMealItemRecipeIngredient(index, controller.text);
  }

  void updateQuantity(int index, int change) {
    if (index >= items.length) return;

    final item = items[index];
    if (item.hasMeasuredAmount) return;
    final quantity = item.quantity + change;

    if (quantity < 1) return;

    setState(() {
      items[index] = item.copyWith(quantity: quantity);
    });
  }

  Future<void> _scanOcr() async {
    setState(() {
      inputError = null;
    });
    try {
      final result = await showNutritionLabelScanner(
        context: context,
        gateway: _captureGateway,
        onProcessingStart: () {
          if (mounted) setState(() => _capturingNutrition = true);
        },
        onProcessingComplete: () {
          if (mounted) setState(() => _capturingNutrition = false);
        },
      );
      if (!mounted || result == null) return;
      switch (result) {
        case FoodNutritionOcrResult(:final draft):
          _applyNutritionOcr(draft);
        case FoodPackageOcrResult(:final draft):
          _applyPackageOcr(draft);
      }
    } catch (_) {
      if (mounted) {
        setState(() => inputError = '栄養成分表示を読み取れませんでした');
      }
    } finally {
      if (mounted) setState(() => _capturingNutrition = false);
    }
  }

  Future<FoodImageSource?> _chooseBarcodeImageSource() =>
      showModalBottomSheet<FoodImageSource>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('CAMERA'),
                onTap: () => Navigator.pop(context, FoodImageSource.camera),
              ).actionableFeedback(enabled: true),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('PHOTO LIBRARY'),
                onTap: () => Navigator.pop(context, FoodImageSource.gallery),
              ).actionableFeedback(enabled: true),
            ],
          ),
        ),
      );

  Future<void> _scanBarcode() async {
    if (_capturingBarcode) return;
    setState(() {
      _capturingBarcode = true;
      inputError = null;
    });
    try {
      final String? value;
      if (_captureGateway case final FoodLiveCaptureGateway liveGateway) {
        final candidate = await liveGateway.scanBarcodeLive();
        if (candidate == null) return;
        value = candidate.value;
      } else {
        final source = await _chooseBarcodeImageSource();
        if (source == null || !mounted) return;
        final image = await _captureGateway.selectImage(source);
        if (image == null) return;
        value = await _captureGateway.scanBarcode(image);
      }
      if (!mounted) return;
      if (value == null || value.isEmpty) {
        setState(() => inputError = 'バーコードを読み取れませんでした');
        return;
      }
      setState(() {
        barcodeController.text = value!;
        inputError = null;
      });
    } catch (_) {
      if (mounted) setState(() => inputError = 'バーコードの読み取りに失敗しました');
    } finally {
      if (mounted) setState(() => _capturingBarcode = false);
    }
  }

  Future<void> _searchBarcode() async {
    if (_searchingBarcode || _isSaving) return;
    final code = barcodeController.text.trim();
    if (code.isEmpty) {
      setState(() => inputError = '検索するJANコードを入力してください');
      return;
    }
    setState(() {
      _searchingBarcode = true;
      inputError = null;
    });
    try {
      if (AppRepositoryRegistry.hasContainer) {
        final existing = findExactOpenFoodFactsCatalogMatch(
          await AppRepositoryRegistry.container.foodCatalog.list(),
          code,
        );
        if (existing != null) {
          if (!mounted) return;
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => FoodCatalogDetailPage(
                entry: existing,
                repository: AppRepositoryRegistry.container.foodCatalog,
                supply: isFoodSupply(context),
              ),
            ),
          );
          return;
        }
      }
      final result = await (widget.openFoodFactsLookup ?? OpenFoodFactsLookup())
          .lookup(code);
      if (!mounted) return;
      final candidate = result.candidate;
      if (candidate == null) {
        setState(
          () => inputError = result.message ?? '商品情報を取得できませんでした。手入力できます。',
        );
        return;
      }
      final applied = await Navigator.push<OpenFoodFactsCandidate>(
        context,
        MaterialPageRoute(
          builder: (_) => OpenFoodFactsCandidatePage(
            candidate: candidate,
            supply: isFoodSupply(context),
          ),
        ),
      );
      if (applied != null && mounted) _applyOpenFoodFactsCandidate(applied);
    } catch (_) {
      if (mounted) {
        setState(() => inputError = '商品検索に失敗しました。通信状態を確認して再試行してください。');
      }
    } finally {
      if (mounted) setState(() => _searchingBarcode = false);
    }
  }

  void _applyOpenFoodFactsCandidate(OpenFoodFactsCandidate candidate) {
    final basis = candidate.basis;
    if (basis == null) return;
    setState(() {
      foodNameController.text = candidate.name ?? '';
      brandController.text = candidate.brand ?? '';
      barcodeController.text = candidate.code;
      category = FoodCatalogCategory.packagedFood;
      baseUnit = basis.unit;
      baseAmountController.text = _formatAmount(basis.value);
      _syncUntouchedAmountToUsage();
      final package = parseOpenFoodFactsQuantityText(candidate.quantityText);
      packageQuantityController.text = package == null
          ? ''
          : _formatAmount(package.value);
      packageUnit = package?.unit;
      _currentUsageUnit = baseUnit;
      _currentUsageIsPackage = false;
      _rawCalories = candidate.nutrition.calories;
      _rawProtein = candidate.nutrition.protein;
      _rawFat = candidate.nutrition.fat;
      _rawCarbohydrate = candidate.nutrition.carbohydrate;
      calorieController.text = candidate.nutrition.calories == null
          ? ''
          : FoodNutritionFormatter.calories(candidate.nutrition.calories!);
      proteinController.text = candidate.nutrition.protein == null
          ? ''
          : FoodNutritionFormatter.macro(candidate.nutrition.protein!);
      fatController.text = candidate.nutrition.fat == null
          ? ''
          : FoodNutritionFormatter.macro(candidate.nutrition.fat!);
      carbohydrateController.text = candidate.nutrition.carbohydrate == null
          ? ''
          : FoodNutritionFormatter.macro(candidate.nutrition.carbohydrate!);
      inputError = null;
      _currentCatalogSource = null;
      _currentRecipeSource = null;
    });
  }

  void _applyNutritionOcr(NutritionOcrDraft draft) {
    setState(() {
      if (draft.packageQuantity != null && draft.packageUnit != null) {
        packageQuantityController.text = _formatAmount(draft.packageQuantity!);
        packageUnit = draft.packageUnit;
      }
      if (draft.basisQuantity != null && draft.basisUnit != null) {
        baseAmountController.text = _formatAmount(draft.basisQuantity!);
        if (!_basisWasManuallyEdited) baseUnit = draft.basisUnit!;
        _syncUntouchedAmountToUsage();
      }
      if (draft.calories != null) {
        _rawCalories = draft.calories;
        calorieController.text = FoodNutritionFormatter.calories(
          draft.calories!,
        );
      }
      if (draft.protein != null) {
        _rawProtein = draft.protein;
        proteinController.text = FoodNutritionFormatter.macro(draft.protein!);
      }
      if (draft.fat != null) {
        _rawFat = draft.fat;
        fatController.text = FoodNutritionFormatter.macro(draft.fat!);
      }
      if (draft.carbohydrate != null) {
        _rawCarbohydrate = draft.carbohydrate;
        carbohydrateController.text = FoodNutritionFormatter.macro(
          draft.carbohydrate!,
        );
      }
      inputError = null;
    });
  }

  void _applyPackageOcr(PackageOcrDraft draft) {
    setState(() {
      if (draft.name != null) foodNameController.text = draft.name!;
      if (draft.brand != null) brandController.text = draft.brand!;
      if (draft.packageQuantity != null && draft.packageUnit != null) {
        packageQuantityController.text = _formatAmount(draft.packageQuantity!);
        packageUnit = draft.packageUnit;
      }
      inputError = null;
    });
  }

  void _selectDatabaseFood(FoodCatalogEntry selection) {
    _rememberDatabaseListScrollOffset();
    setState(() {
      _pendingDatabaseSelection = _DatabaseFoodSelection(
        selection,
        _FoodEntryInputMode.databaseFood,
      );
      _pendingQuantityController.text = '1';
      _pendingUsageIsPackage = false;
      _pendingUsedAmountController.text = _formatAmount(
        _catalogSourceBaseAmount(selection),
      );
      inputError = null;
    });
    _showQuantityConfirmation();
  }

  void _rememberDatabaseListScrollOffset() {
    final controller = widget.scrollController;
    if (controller?.hasClients ?? false) {
      _databaseListScrollOffset = controller!.position.pixels;
    }
  }

  void _showQuantityConfirmation() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final confirmationContext = _quantityConfirmationKey.currentContext;
      if (confirmationContext == null) return;
      Scrollable.ensureVisible(
        confirmationContext,
        alignment: 0.08,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _restoreDatabaseListScrollOffset() {
    final offset = _databaseListScrollOffset;
    final controller = widget.scrollController;
    if (offset == null || !(controller?.hasClients ?? false)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !(controller?.hasClients ?? false)) return;
        final position = controller!.position;
        controller.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
      });
    });
  }

  FoodItem? _databaseFoodItem(
    FoodCatalogEntry entry, {
    required double usedAmount,
    required double basisQuantity,
  }) {
    final nutrition = entry.nutrition;
    if ([
      nutrition.calories,
      nutrition.protein,
      nutrition.fat,
      nutrition.carbohydrate,
    ].any((value) => value == null)) {
      return null;
    }
    return FoodItem(
      name: entry.name,
      calories: nutrition.calories!,
      protein: nutrition.protein!,
      fat: nutrition.fat!,
      carbohydrate: nutrition.carbohydrate!,
      amount: usedAmount,
      baseAmount: basisQuantity,
      baseUnit: entry.baseQuantity.unit == FoodQuantityUnit.milliliter
          ? FoodBaseUnit.ml
          : FoodBaseUnit.g,
      amountMode: FoodAmountMode.physicalAmount,
    );
  }

  // Nutrition is formally registered against baseQuantity.  Package metadata
  // describes the product package, not the immutable nutrition denominator.
  double _catalogSourceBaseAmount(FoodCatalogEntry entry) =>
      entry.baseQuantity.value;

  FoodQuantityUnit _catalogSourceUnit(FoodCatalogEntry entry) =>
      entry.baseQuantity.unit;

  FoodItem? _databaseRecipeItem(FoodRecipeDefinition recipe, double servings) {
    final nutrition = FoodRecipeNutrition.perServing(recipe);
    if ([
      nutrition.calories,
      nutrition.protein,
      nutrition.fat,
      nutrition.carbohydrate,
    ].any((value) => value == null)) {
      return null;
    }
    return FoodItem(
      name: recipe.name,
      calories: nutrition.calories!,
      protein: nutrition.protein!,
      fat: nutrition.fat!,
      carbohydrate: nutrition.carbohydrate!,
      amount: servings,
      baseAmount: 1,
      baseUnit: FoodBaseUnit.g,
      amountMode: FoodAmountMode.baseMultiplier,
    );
  }

  void _resetDatabaseDiscovery(_FoodEntryInputMode mode) {
    switch (mode) {
      case _FoodEntryInputMode.databaseFood:
        // FOOD search is a temporary Entry-session concern. It intentionally
        // survives a quantity confirmation so several matching catalog items
        // can be added without recreating the search.
        return;
      case _FoodEntryInputMode.databaseRecipe:
        _recipeSearchController.clear();
        _recipeListExpanded = false;
        return;
      case _FoodEntryInputMode.databaseMeal:
        _mealSearchController.clear();
        _mealListExpanded = false;
        return;
      case _FoodEntryInputMode.manual:
        return;
    }
  }

  void _selectDatabaseRecipe(FoodRecipeDefinition recipe) {
    _rememberDatabaseListScrollOffset();
    for (final controller in _recipeIngredientControllers) {
      controller.dispose();
    }
    final drafts = recipe.ingredients
        .map(
          (ingredient) =>
              _RecipeIngredientDraft(ingredient, ingredient.quantity.value),
        )
        .toList(growable: false);
    setState(() {
      _pendingRecipeSource = recipe;
      _pendingRecipeIngredients = drafts;
      _recipeQuantityController.text = '1';
      _recipeAdjustmentMode = _RecipeAdjustmentMode.recipeQuantity;
      _pendingRecipeIngredientsCustomized = false;
      _recipeIngredientControllers
        ..clear()
        ..addAll(
          drafts.map(
            (draft) =>
                TextEditingController(text: _formatAmount(draft.quantity)),
          ),
        );
      inputError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _quantityConfirmationKey.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.08,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  RecipeIngredientV2 _recipeIngredientInstance(_RecipeIngredientDraft draft) =>
      FoodRecipeNutrition.withIngredientQuantity(draft.source, draft.quantity);

  double? get _pendingRecipeQuantity =>
      _FoodNumericTextValue.parse(_recipeQuantityController.text).value;

  List<_RecipeIngredientDraft> _recipeDraftsForQuantity(
    FoodRecipeDefinition source,
    double quantity,
  ) => [
    for (final ingredient in source.ingredients)
      _RecipeIngredientDraft(ingredient, ingredient.quantity.value * quantity),
  ];

  FoodRecipeDefinition _recipeInstance(FoodRecipeDefinition source) {
    final quantity = _pendingRecipeQuantity;
    final drafts = _recipeAdjustmentMode == _RecipeAdjustmentMode.recipeQuantity
        ? quantity == null
              ? const <_RecipeIngredientDraft>[]
              : _recipeDraftsForQuantity(source, quantity)
        : _pendingRecipeIngredients;
    if (drafts.isEmpty) {
      throw const FormatException('ENTER A VALID RECIPE QUANTITY.');
    }
    return _recipeInstanceFromDrafts(source, drafts);
  }

  FoodRecipeDefinition _recipeInstanceFromDrafts(
    FoodRecipeDefinition source,
    List<_RecipeIngredientDraft> drafts,
  ) {
    final ingredients = drafts
        .map(_recipeIngredientInstance)
        .toList(growable: false);
    return FoodRecipeDefinition(
      recipeId: source.recipeId,
      name: source.name,
      ingredients: ingredients,
      yieldQuantity: source.yieldQuantity,
      servingCount: source.servingCount,
      nutrition: FoodRecipeNutrition.total(ingredients),
      nutritionStatus: source.nutritionStatus,
      provenance: source.provenance,
      memo: source.memo,
      isArchived: source.isArchived,
      createdAt: source.createdAt,
      updatedAt: source.updatedAt,
    );
  }

  void _changeRecipeIngredient(int index, String raw) {
    final value = double.tryParse(raw.trim());
    if (value == null || !value.isFinite || value <= 0) {
      setState(() => inputError = 'ENTER A VALID INGREDIENT AMOUNT.');
      return;
    }
    setState(() {
      final next = List<_RecipeIngredientDraft>.from(_pendingRecipeIngredients);
      next[index] = _RecipeIngredientDraft(next[index].source, value);
      _pendingRecipeIngredients = next;
      _pendingRecipeIngredientsCustomized = true;
      inputError = null;
    });
  }

  void _adjustRecipeIngredient(int index, double delta) {
    final controller = _recipeIngredientControllers[index];
    final current = double.tryParse(controller.text.trim()) ?? 0;
    final next = current + delta;
    if (next <= 0) return;
    controller.text = _formatAmount(next);
    _changeRecipeIngredient(index, controller.text);
  }

  void _adjustRecipeQuantity(double delta) {
    final current = _pendingRecipeQuantity ?? 0;
    final next = current + delta;
    if (next <= 0) return;
    _recipeQuantityController.text = _formatAmount(next);
    setState(() => inputError = null);
  }

  Future<void> _changeRecipeAdjustmentMode(_RecipeAdjustmentMode mode) async {
    if (mode == _recipeAdjustmentMode) return;
    final source = _pendingRecipeSource;
    if (source == null) return;
    if (mode == _RecipeAdjustmentMode.recipeQuantity &&
        _pendingRecipeIngredientsCustomized) {
      final discard = await showBaseCampOperationConfirmation(
        context,
        title: 'DISCARD INGREDIENT ADJUSTMENTS?',
        message:
            'Returning to RECIPE QUANTITY restores the scaled recipe ingredients.',
        confirmLabel: 'DISCARD',
        cancelLabel: 'KEEP ADJUSTMENTS',
      );
      if (!discard || !mounted) return;
    }
    final quantity = _pendingRecipeQuantity;
    if (mode == _RecipeAdjustmentMode.ingredientAdjust && quantity == null) {
      setState(() => inputError = 'ENTER A VALID RECIPE QUANTITY.');
      return;
    }
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() {
      if (mode == _RecipeAdjustmentMode.ingredientAdjust) {
        final drafts = _recipeDraftsForQuantity(source, quantity!);
        _pendingRecipeIngredients = drafts;
        _recipeIngredientControllers
          ..forEach((controller) => controller.dispose())
          ..clear()
          ..addAll(
            drafts.map(
              (draft) =>
                  TextEditingController(text: _formatAmount(draft.quantity)),
            ),
          );
      } else {
        _pendingRecipeIngredientsCustomized = false;
      }
      _recipeAdjustmentMode = mode;
      inputError = null;
    });
  }

  void _confirmRecipeInstance() {
    final source = _pendingRecipeSource;
    if (source == null || _addingDatabaseItem) return;
    try {
      final instance = _recipeInstance(source);
      final item = _databaseRecipeItem(instance, 1);
      if (item == null) {
        throw const FormatException('RECIPE NUTRITION IS INCOMPLETE');
      }
      setState(() {
        _appendItems(
          newItems: [item],
          foodSources: [null],
          recipeSources: [source],
          recipeInstanceSnapshots: [instance],
          units: [source.yieldQuantity.unit],
        );
        _clearRecipeInstanceDraft();
        inputError = null;
      });
    } on FormatException catch (error) {
      setState(() => inputError = error.message);
    }
  }

  void _clearRecipeInstanceDraft() {
    for (final controller in _recipeIngredientControllers) {
      controller.dispose();
    }
    _recipeIngredientControllers.clear();
    _pendingRecipeSource = null;
    _pendingRecipeIngredients = const [];
    _recipeQuantityController.text = '1';
    _recipeAdjustmentMode = _RecipeAdjustmentMode.recipeQuantity;
    _pendingRecipeIngredientsCustomized = false;
  }

  void _cancelRecipeInstance() {
    setState(() {
      _clearRecipeInstanceDraft();
      inputError = null;
    });
    _restoreDatabaseListScrollOffset();
  }

  Future<void> _addMealDirect(FoodMealMaster meal) async {
    if (_addingDatabaseItem) return;
    setState(() => _addingDatabaseItem = true);
    try {
      final repositories = AppRepositoryRegistry.container;
      final current = await repositories.foodMealMasters.readById(
        meal.mealMasterId,
      );
      if (!mounted) return;
      if (current == null || current.isArchived) {
        setState(() {
          _mealDiscoveryFuture = null;
          inputError = 'MEAL NOT AVAILABLE';
        });
        return;
      }
      final expansion = await FoodMealMasterExpander(
        foods: repositories.foodCatalog,
        recipes: repositories.foodRecipes,
      ).expand(current);
      if (!mounted) return;
      setState(() {
        _appendItems(
          newItems: expansion.items,
          foodSources: expansion.foodSources,
          recipeSources: expansion.recipeSources,
          recipeInstanceSnapshots: expansion.recipeInstanceSnapshots,
          units: expansion.quantityUnits,
        );
        _resetDatabaseDiscovery(_FoodEntryInputMode.databaseMeal);
        inputError = null;
      });
    } on FoodMealMasterExpansionException catch (error) {
      if (mounted) setState(() => inputError = error.toString());
    } catch (_) {
      if (mounted) setState(() => inputError = 'MEAL LOAD FAILED');
    } finally {
      if (mounted) setState(() => _addingDatabaseItem = false);
    }
  }

  void _appendItems({
    required List<FoodItem> newItems,
    required List<FoodCatalogEntry?> foodSources,
    required List<FoodRecipeDefinition?> recipeSources,
    List<FoodRecipeDefinition?>? recipeInstanceSnapshots,
    required List<FoodQuantityUnit> units,
    List<double?>? usageSetAmounts,
    List<double?>? usageSetQuantities,
    List<FoodQuantityUnit?>? usageSetUnits,
    List<bool?>? usageSetUsesPackage,
    List<FoodQuantityDefinition?>? packageBaseQuantities,
    List<FoodMealQuantitySemantics?>? quantitySemantics,
  }) {
    items.addAll(newItems);
    _catalogSources.addAll(foodSources);
    _recipeSources.addAll(recipeSources);
    _recipeInstanceSnapshots.addAll(
      recipeInstanceSnapshots ?? List.filled(newItems.length, null),
    );
    _quantityUnits.addAll(units);
    _foodReferenceIds.addAll(foodSources.map((value) => value?.foodId));
    _recipeReferenceIds.addAll(recipeSources.map((value) => value?.recipeId));
    _mealItemIds.addAll(List.filled(newItems.length, null));
    _provenanceSnapshots.addAll(List.filled(newItems.length, null));
    _nutritionStatuses.addAll(List.filled(newItems.length, null));
    _brandSnapshots.addAll(foodSources.map((value) => value?.brand));
    _categories.addAll(foodSources.map((value) => value?.category));
    _itemMemos.addAll(List.filled(newItems.length, null));
    _usageSetAmounts.addAll(
      usageSetAmounts ?? List<double?>.filled(newItems.length, null),
    );
    _usageSetQuantities.addAll(
      usageSetQuantities ?? List<double?>.filled(newItems.length, null),
    );
    _usageSetUnits.addAll(
      usageSetUnits ?? List<FoodQuantityUnit?>.filled(newItems.length, null),
    );
    _usageSetUsesPackage.addAll(
      usageSetUsesPackage ?? List<bool?>.filled(newItems.length, null),
    );
    _packageBaseQuantities.addAll(
      packageBaseQuantities ??
          foodSources.map(
            (entry) =>
                entry == null ? null : _catalogPackageQuantityInBase(entry),
          ),
    );
    _quantitySemantics.addAll(
      quantitySemantics ??
          List<FoodMealQuantitySemantics?>.filled(newItems.length, null),
    );
  }

  Future<void> _addPendingDatabaseSelection() async {
    final pending = _pendingDatabaseSelection;
    final quantity = _FoodNumericTextValue.parse(
      _pendingQuantityController.text,
    ).value;
    final usedAmount = _FoodNumericTextValue.parse(
      _pendingUsedAmountController.text,
    ).value;
    if (pending == null ||
        quantity == null ||
        (pending.value is FoodCatalogEntry && usedAmount == null)) {
      setState(() => inputError = 'ENTER A VALID QUANTITY.');
      return;
    }
    try {
      if (pending.value case final FoodCatalogEntry entry) {
        final usePackage = _pendingUsageIsPackage;
        final selectedUnit = usePackage
            ? FoodQuantityUnit.pack
            : _catalogSourceUnit(entry);
        final totalPhysical = FoodMealUsage.physicalTotal(
          amount: usedAmount!,
          quantity: quantity,
          selectedUnit: selectedUnit,
          baseUnit: _catalogSourceUnit(entry),
          usePackage: usePackage,
          packageBaseQuantity: _catalogPackageQuantityInBase(entry),
        );
        final item = _databaseFoodItem(
          entry,
          usedAmount: totalPhysical,
          basisQuantity: _catalogSourceBaseAmount(entry),
        );
        if (item == null) {
          throw const FormatException('FOOD NUTRITION IS INCOMPLETE');
        }
        setState(() {
          _appendItems(
            newItems: [item],
            foodSources: [entry],
            recipeSources: [null],
            units: [_catalogSourceUnit(entry)],
            usageSetAmounts: [usedAmount],
            usageSetQuantities: [quantity],
            usageSetUnits: [selectedUnit],
            usageSetUsesPackage: [usePackage],
            packageBaseQuantities: [_catalogPackageQuantityInBase(entry)],
            quantitySemantics: [FoodMealQuantitySemantics.multiplicativeV22],
          );
          _pendingDatabaseSelection = null;
          _pendingQuantityController.clear();
          _pendingUsedAmountController.clear();
          _pendingUsageIsPackage = false;
          _resetDatabaseDiscovery(_FoodEntryInputMode.databaseFood);
          inputError = null;
        });
      } else if (pending.value case final FoodRecipeDefinition recipe) {
        final item = _databaseRecipeItem(recipe, quantity);
        if (item == null) {
          throw const FormatException('RECIPE NUTRITION IS INCOMPLETE');
        }
        setState(() {
          _appendItems(
            newItems: [item],
            foodSources: [null],
            recipeSources: [recipe],
            units: [FoodQuantityUnit.serving],
          );
          _pendingDatabaseSelection = null;
          _pendingQuantityController.clear();
          _pendingUsedAmountController.clear();
          inputError = null;
        });
      } else if (pending.value case final FoodMealMaster meal) {
        final expansion = await FoodMealMasterExpander(
          foods: AppRepositoryRegistry.container.foodCatalog,
          recipes: AppRepositoryRegistry.container.foodRecipes,
        ).expand(meal);
        if (!mounted) return;
        final scaled = expansion.items
            .map((item) => item.copyWith(amount: (item.amount ?? 1) * quantity))
            .toList(growable: false);
        setState(() {
          _appendItems(
            newItems: scaled,
            foodSources: expansion.foodSources,
            recipeSources: expansion.recipeSources,
            units: expansion.quantityUnits,
          );
          _pendingDatabaseSelection = null;
          _pendingQuantityController.clear();
          _pendingUsedAmountController.clear();
          inputError = null;
        });
      }
    } on FoodMealMasterExpansionException catch (error) {
      if (mounted) setState(() => inputError = error.toString());
    } on FormatException catch (error) {
      if (mounted) setState(() => inputError = error.message);
    }
  }

  void _cancelPendingDatabaseSelection() {
    setState(() {
      _pendingDatabaseSelection = null;
      _pendingQuantityController.clear();
      _pendingUsedAmountController.clear();
      _pendingUsageIsPackage = false;
      inputError = null;
    });
    _restoreDatabaseListScrollOffset();
  }

  void _changePendingUsageUnit(bool? usePackage) {
    final pending = _pendingDatabaseSelection?.value;
    if (usePackage == null || pending is! FoodCatalogEntry) return;
    setState(() {
      _pendingUsageIsPackage = usePackage;
      _pendingUsedAmountController.text = _formatAmount(
        usePackage ? 1 : _catalogSourceBaseAmount(pending),
      );
      inputError = null;
    });
  }

  Future<void> _saveCurrentToCatalog() async {
    if (!AppRepositoryRegistry.hasContainer) {
      _showCatalogSaveFailure('食品データベースを利用できません');
      return;
    }
    final item = _currentFoodItem();
    if (item == null) {
      _showCatalogSaveFailure('Enter valid food and nutrition values.');
      return;
    }
    final packageText = packageQuantityController.text.trim();
    final packageQuantity = _optionalPositiveNumber(packageQuantityController);
    if ((packageText.isNotEmpty && packageQuantity == null) ||
        (packageQuantity == null) != (packageUnit == null)) {
      _showCatalogSaveFailure('ENTER VALID PACKAGE QUANTITY AND UNIT.');
      return;
    }
    final consumedAmount = item.physicalAmount;
    if (consumedAmount == null) {
      _showCatalogSaveFailure('ENTER A VALID USED AMOUNT.');
      return;
    }
    final enteredAmount = double.parse(amountController.text.trim());
    final enteredQuantity = double.parse(quantityController.text.trim());
    final enteredBasisAmount = double.parse(baseAmountController.text.trim());
    final enteredBasisUnit = baseUnit;
    final selectedUsageUnit = _currentUsageUnit;
    final selectedUsePackage = _currentUsageIsPackage;
    ActionableFeedbackRegion.dismissDeferred();
    final supply = isFoodSupply(context);
    final saved = await Navigator.push<FoodCatalogEntry>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodCatalogEditorPage(
          repository: AppRepositoryRegistry.container.foodCatalog,
          supply: supply,
          initialEntry: _currentCatalogSource,
          draft: FoodCatalogDraft(
            name: item.name,
            category: category,
            brand: _nullableText(brandController.text),
            barcodeValue: _nullableText(barcodeController.text),
            packageQuantity: packageQuantity,
            packageUnit: packageUnit,
            memo: _nullableText(foodMemoController.text),
            baseQuantity: FoodQuantityDefinition(
              value: item.baseAmount ?? 1,
              unit: baseUnit,
            ),
            nutrition: NutritionSnapshot(
              calories: item.calories.toDouble(),
              protein: item.protein,
              fat: item.fat,
              carbohydrate: item.carbohydrate,
            ),
          ),
        ),
      ),
    );
    // Navigator restores the previous route's focused field during its pop
    // completion. Clear it now and once after that restoration frame, so a
    // keyboard-adjusted browser viewport cannot survive the later FOOD ENTRY
    // -> FOOD return.
    _dismissRestoredInput();
    if (saved != null && mounted) {
      _bindCurrentItemToCatalog(
        saved,
        enteredAmount: enteredAmount,
        enteredQuantity: enteredQuantity,
        enteredBasisAmount: enteredBasisAmount,
        enteredBasisUnit: enteredBasisUnit,
        selectedUsageUnit: selectedUsageUnit,
        selectedUsePackage: selectedUsePackage,
      );
    }
  }

  void _showCatalogSaveFailure(String detail) {
    setState(() => inputError = null);
    ActionableFeedbackRegion.resolveDeferred(
      ActionableFeedbackResult.unavailable,
    );
    FoodSavedFloatingHud.showFor(
      context,
      label: 'FOOD',
      failed: true,
      detail: detail,
    );
  }

  void _dismissRestoredInput() {
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).unfocus();
    });
  }

  void _bindCurrentItemToCatalog(
    FoodCatalogEntry entry, {
    required double enteredAmount,
    required double enteredQuantity,
    required double enteredBasisAmount,
    required FoodQuantityUnit enteredBasisUnit,
    required FoodQuantityUnit selectedUsageUnit,
    required bool selectedUsePackage,
  }) {
    setState(() {
      _basisWasManuallyEdited =
          _basisWasManuallyEdited ||
          entry.baseQuantity.value != enteredBasisAmount ||
          entry.baseQuantity.unit != enteredBasisUnit;
      _currentCatalogSource = entry;
      _currentRecipeSource = null;
      foodNameController.text = entry.name;
      brandController.text = entry.brand ?? '';
      barcodeController.text = entry.barcodeValue ?? '';
      packageQuantityController.text = entry.packageQuantity == null
          ? ''
          : _formatAmount(entry.packageQuantity!);
      packageUnit = entry.packageUnit;
      baseAmountController.text = _formatAmount(entry.baseQuantity.value);
      baseUnit = entry.baseQuantity.unit;
      _currentUsageUnit = selectedUsePackage
          ? FoodQuantityUnit.pack
          : entry.baseQuantity.unit;
      _currentUsageIsPackage =
          selectedUsePackage && _catalogPackageQuantityInBase(entry) != null;
      if (_amountWasManuallyEdited) {
        amountController.text = _formatAmount(enteredAmount);
      } else {
        _syncUntouchedAmountToUsage();
      }
      quantityController.text = _formatAmount(enteredQuantity);
      foodMemoController.text = entry.memo ?? '';
      category = entry.category;
      _rawCalories = entry.nutrition.calories;
      _rawProtein = entry.nutrition.protein;
      _rawFat = entry.nutrition.fat;
      _rawCarbohydrate = entry.nutrition.carbohydrate;
      calorieController.text = entry.nutrition.calories == null
          ? ''
          : FoodNutritionFormatter.calories(entry.nutrition.calories!);
      proteinController.text = entry.nutrition.protein == null
          ? ''
          : FoodNutritionFormatter.macro(entry.nutrition.protein!);
      fatController.text = entry.nutrition.fat == null
          ? ''
          : FoodNutritionFormatter.macro(entry.nutrition.fat!);
      carbohydrateController.text = entry.nutrition.carbohydrate == null
          ? ''
          : FoodNutritionFormatter.macro(entry.nutrition.carbohydrate!);
      inputError = null;
    });
  }

  /// A catalog source carries the persisted FOOD master identity.  Do not use
  /// draft nutrition or text fields as an identity proxy: an active source is
  /// already a reusable database record, while an archived source is not.
  bool get _hasActiveCatalogReference {
    final source = _currentCatalogSource;
    return source != null && source.foodId.isNotEmpty && !source.isArchived;
  }

  Future<void> saveMeal() async {
    if (_isSaving) return;
    if (_mealItemEditingIndex != null && !_commitMealItemEdit()) return;
    final waterMl = double.tryParse(waterVolumeController.text.trim());

    if (isWaterEntry && (waterMl == null || waterMl <= 0)) {
      return;
    }

    if (!isWaterEntry && previewItems.isEmpty) {
      return;
    }
    if (!isWaterEntry &&
        foodNameController.text.trim().isNotEmpty &&
        _currentFoodItem() == null) {
      setState(() {
        inputError =
            'Enter valid food, base amount, quantity, and nutrition values.';
      });
      return;
    }

    // Finish the active text-input session before the successful save removes
    // FOOD ENTRY from the route stack. This keeps the browser viewport from
    // carrying a keyboard-adjusted layout back to FOOD.
    FocusScope.of(context).unfocus();

    final meal = MealData(
      id:
          widget.initialMeal?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      date:
          (_editDate == null
              ? null
              : '${_editDate!.year.toString().padLeft(4, '0')}-${_editDate!.month.toString().padLeft(2, '0')}-${_editDate!.day.toString().padLeft(2, '0')}') ??
          widget.initialMeal?.date ??
          DateTime.now().toIso8601String().split('T').first,
      mealType: isWaterEntry ? 'Water' : mealType.label,
      items: isWaterEntry ? const [] : previewItems,
      memo: memoController.text.trim(),
      waterMl: isWaterEntry ? waterMl : null,
    );

    var saved = false;
    setState(() => _isSaving = true);
    try {
      final sources = List<FoodCatalogEntry?>.from(_catalogSources);
      final recipeSources = List<FoodRecipeDefinition?>.from(_recipeSources);
      final recipeInstances = List<FoodRecipeDefinition?>.from(
        _recipeInstanceSnapshots,
      );
      final quantityUnits = List<FoodQuantityUnit>.from(_quantityUnits);
      final foodReferenceIds = List<String?>.from(_foodReferenceIds);
      final recipeReferenceIds = List<String?>.from(_recipeReferenceIds);
      final mealItemIds = List<String?>.from(_mealItemIds);
      final provenanceSnapshots = List<FoodDataProvenance?>.from(
        _provenanceSnapshots,
      );
      final nutritionStatuses = List<NutritionStatus?>.from(_nutritionStatuses);
      final brandSnapshots = List<String?>.from(_brandSnapshots);
      final categories = List<FoodCatalogCategory?>.from(_categories);
      final itemMemos = List<String?>.from(_itemMemos);
      final usageSetAmounts = List<double?>.from(_usageSetAmounts);
      final usageSetQuantities = List<double?>.from(_usageSetQuantities);
      final usageSetUnits = List<FoodQuantityUnit?>.from(_usageSetUnits);
      final usageSetUsesPackage = List<bool?>.from(_usageSetUsesPackage);
      final packageBaseQuantities = List<FoodQuantityDefinition?>.from(
        _packageBaseQuantities,
      );
      final quantitySemantics = List<FoodMealQuantitySemantics?>.from(
        _quantitySemantics,
      );
      if (_currentFoodItem() != null) {
        final isRecipe = _currentRecipeSource != null;
        sources.add(_currentCatalogSource);
        recipeSources.add(_currentRecipeSource);
        recipeInstances.add(null);
        quantityUnits.add(baseUnit);
        foodReferenceIds.add(_currentCatalogSource?.foodId);
        recipeReferenceIds.add(_currentRecipeSource?.recipeId);
        mealItemIds.add(null);
        provenanceSnapshots.add(null);
        nutritionStatuses.add(null);
        brandSnapshots.add(_currentCatalogSource?.brand);
        categories.add(_currentCatalogSource?.category);
        itemMemos.add(null);
        usageSetAmounts.add(
          isRecipe ? null : double.tryParse(amountController.text.trim()),
        );
        usageSetQuantities.add(
          isRecipe
              ? null
              : double.tryParse(quantityController.text.trim()) ?? 1,
        );
        usageSetUnits.add(
          isRecipe
              ? null
              : _currentUsageIsPackage
              ? FoodQuantityUnit.pack
              : _currentUsageUnit,
        );
        usageSetUsesPackage.add(isRecipe ? null : _currentUsageIsPackage);
        packageBaseQuantities.add(
          isRecipe ? null : _currentPackageBaseQuantity,
        );
        quantitySemantics.add(
          isRecipe ? null : FoodMealQuantitySemantics.multiplicativeV22,
        );
      }
      final entrySources = FoodEntrySources(
        catalogSources: sources,
        recipeSources: recipeSources,
        recipeInstanceSnapshots: recipeInstances,
        quantityUnits: quantityUnits,
        foodReferenceIds: foodReferenceIds,
        recipeReferenceIds: recipeReferenceIds,
        mealItemIds: mealItemIds,
        provenanceSnapshots: provenanceSnapshots,
        nutritionStatuses: nutritionStatuses,
        brandSnapshots: brandSnapshots,
        categories: categories,
        memos: itemMemos,
        usageSetAmounts: usageSetAmounts,
        usageSetQuantities: usageSetQuantities,
        usageSetUnits: usageSetUnits,
        usageSetUsesPackage: usageSetUsesPackage,
        packageBaseQuantities: packageBaseQuantities,
        quantitySemantics: quantitySemantics,
      );
      saved =
          isWaterEntry &&
              widget.initialSources != null &&
              widget.onSaveWithSources != null
          ? await widget.onSaveWithSources!(
              meal,
              FoodEntrySources(
                catalogSources: const [],
                recipeSources: const [],
                quantityUnits: const [],
              ),
            )
          : isWaterEntry
          ? await widget.onSave(meal)
          : widget.onSaveWithSources != null
          ? await widget.onSaveWithSources!(meal, entrySources)
          : (sources.any((entry) => entry != null) ||
                    recipeSources.any((entry) => entry != null) ||
                    quantityUnits.any((unit) => !unit.isPhysical)) &&
                widget.onSaveWithCatalog != null
          ? await widget.onSaveWithCatalog!(
              meal,
              sources,
              recipeSources,
              quantityUnits,
            )
          : await widget.onSave(meal);
    } catch (_) {
      if (mounted) {
        setState(() => inputError = 'MEAL SAVE FAILED');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }

    if (!mounted) return;
    if (!saved) {
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.unavailable,
      );
      return;
    }
    ActionableFeedbackRegion.resolveDeferred(ActionableFeedbackResult.accepted);
    _clearForm();
  }

  void _switchInputMode(_FoodEntryInputMode mode) {
    if (_inputMode == mode || !_canSwitchInputMode) return;
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() {
      _inputMode = mode;
      if (mode == _FoodEntryInputMode.databaseMeal) {
        _mealDiscoveryFuture = null;
        _mealPreviews.clear();
      }
      inputError = null;
    });
  }

  bool get _canSwitchInputMode =>
      !_isSaving &&
      _pendingDatabaseSelection == null &&
      _mealItemEditingIndex == null;

  Widget _entryTypeControls() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'ENTRY TYPE',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.bold,
          letterSpacing: .6,
        ),
      ),
      DropdownButtonFormField<bool>(
        key: const ValueKey('food-entry-type-selector'),
        initialValue: isWaterEntry,
        items: const [
          DropdownMenuItem(
            value: false,
            child: _SelectorOption(icon: Icons.restaurant, label: 'MEAL'),
          ),
          DropdownMenuItem(
            value: true,
            child: _SelectorOption(icon: Icons.water_drop, label: 'WATER'),
          ),
        ],
        selectedItemBuilder: (_) => const [
          _SelectorOption(icon: Icons.restaurant, label: 'MEAL'),
          _SelectorOption(icon: Icons.water_drop, label: 'WATER'),
        ],
        isDense: true,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        onChanged: _isSaving
            ? null
            : (value) {
                final next = value ?? false;
                if (next == isWaterEntry) return;
                GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
                setState(() {
                  isWaterEntry = next;
                  if (isWaterEntry) {
                    _pendingDatabaseSelection = null;
                    _pendingQuantityController.clear();
                  }
                });
              },
      ).inputFeedback(),
    ],
  );

  Widget _mealTypeControls() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'MEAL TYPE',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.bold,
          letterSpacing: .6,
          color: isWaterEntry
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : null,
        ),
      ),
      DropdownButtonFormField<MealType>(
        key: const ValueKey('food-meal-type-selector'),
        initialValue: isWaterEntry ? null : mealType,
        hint: const Text('—'),
        items: MealType.values
            .map(
              (type) => DropdownMenuItem(
                value: type,
                child: _SelectorOption(
                  icon: _mealTypeIcon(type),
                  label: type.label,
                  mealType: type,
                ),
              ),
            )
            .toList(growable: false),
        selectedItemBuilder: (_) => MealType.values
            .map(
              (type) => _SelectorOption(
                icon: _mealTypeIcon(type),
                label: type.label,
                mealType: type,
              ),
            )
            .toList(growable: false),
        isDense: true,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        onChanged: isWaterEntry || _isSaving
            ? null
            : (value) {
                final next = value ?? mealType;
                if (next == mealType) return;
                GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
                setState(() => mealType = next);
              },
      ).inputFeedback(),
    ],
  );

  Widget _entryAndMealTypeControls() => LayoutBuilder(
    builder: (context, constraints) {
      // The form may be embedded in a padded card, so the physical viewport
      // width is not a reliable indicator of the space available to either
      // selector. Keep the two-column convenience layout only when both
      // controls retain a practical field width.
      final supply = isFoodSupply(context);
      final useTwoColumns = supply || constraints.maxWidth >= 430;
      if (!useTwoColumns) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _entryTypeControls(),
            AppSpacing.gapMD,
            _mealTypeControls(),
          ],
        );
      }
      return Row(
        key: const ValueKey('food-entry-type-two-column'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: supply ? 1 : 4, child: _entryTypeControls()),
          if (supply) const SizedBox(width: 8) else AppSpacing.gapMD,
          Expanded(flex: supply ? 1 : 6, child: _mealTypeControls()),
        ],
      );
    },
  );

  IconData _mealTypeIcon(MealType type) => switch (type) {
    MealType.breakfast => Icons.breakfast_dining,
    MealType.lunch => Icons.lunch_dining,
    MealType.dinner => Icons.dinner_dining,
    MealType.snack => Icons.cookie,
    MealType.training => Icons.fitness_center,
  };

  Widget _inputModeTabs() => LayoutBuilder(
    builder: (context, constraints) {
      final textStyle =
          (constraints.maxWidth >= 300
                  ? Theme.of(context).textTheme.labelLarge
                  : Theme.of(context).textTheme.labelMedium)
              ?.copyWith(fontSize: constraints.maxWidth >= 300 ? 14 : 12);
      final colors = Theme.of(context).colorScheme;
      return Row(
        key: const ValueKey('food-entry-input-mode-tabs'),
        children: [
          for (final mode in _FoodEntryInputMode.values)
            Expanded(
              child: isFoodSupply(context)
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: OutlinedButton(
                        key: ValueKey('food-entry-tab-${mode.name}'),
                        onPressed: _canSwitchInputMode
                            ? () => _switchInputMode(mode)
                            : null,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _inputMode == mode
                              ? supplyActive
                              : supplySecondary,
                          foregroundColor: _inputMode == mode
                              ? supplyLight
                              : supplyInk,
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          textStyle: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(_inputModeLabel(mode)),
                      ).actionableFeedback(),
                    )
                  : InkWell(
                      key: ValueKey('food-entry-tab-${mode.name}'),
                      onTap: _canSwitchInputMode
                          ? () => _switchInputMode(mode)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _inputModeLabel(mode),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              style: textStyle?.copyWith(
                                color: _inputMode == mode
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                fontWeight: _inputMode == mode
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: 2,
                              color: _inputMode == mode
                                  ? colors.primary
                                  : Colors.transparent,
                            ),
                          ],
                        ),
                      ),
                    ).actionableFeedback(),
            ),
        ],
      );
    },
  );

  String _inputModeLabel(_FoodEntryInputMode mode) => switch (mode) {
    _FoodEntryInputMode.manual => 'MANUAL',
    _FoodEntryInputMode.databaseFood => 'FOOD',
    _FoodEntryInputMode.databaseRecipe => 'RECIPE',
    _FoodEntryInputMode.databaseMeal => 'MEAL',
  };

  String _pendingName(_DatabaseFoodSelection pending) =>
      switch (pending.value) {
        FoodCatalogEntry(:final name) => name,
        FoodRecipeDefinition(:final name) => name,
        FoodMealMaster(:final name) => name,
        _ => '',
      };

  String _pendingUnit(_DatabaseFoodSelection pending) =>
      switch (pending.value) {
        final FoodCatalogEntry entry =>
          '× ${_formatAmount(_catalogSourceBaseAmount(entry))} '
              '${_catalogSourceUnit(entry).stableId}',
        FoodRecipeDefinition() => 'serving',
        FoodMealMaster() => 'meal',
        _ => '',
      };

  void _adjustPendingQuantity(double delta) {
    final current =
        _FoodNumericTextValue.parse(_pendingQuantityController.text).value ??
        _defaultAmount;
    final next = current + delta;
    if (next <= 0) return;
    setState(() {
      _pendingQuantityController.text = _formatAmount(next);
      inputError = null;
    });
  }

  void _adjustPendingUsedAmount(double delta) {
    final current =
        _FoodNumericTextValue.parse(_pendingUsedAmountController.text).value ??
        _defaultAmount;
    final next = current + delta;
    if (next <= 0) return;
    setState(() {
      _pendingUsedAmountController.text = _formatAmount(next);
      inputError = null;
    });
  }

  void _swipeInputMode(double velocity) {
    if (!_canSwitchInputMode) return;
    final index = _inputMode.index + (velocity < 0 ? 1 : -1);
    if (velocity == 0 ||
        index < 0 ||
        index >= _FoodEntryInputMode.values.length) {
      return;
    }
    _switchInputMode(_FoodEntryInputMode.values[index]);
  }

  static const _compactMasterListLimit = 5;

  TextEditingController _searchControllerFor(_FoodEntryInputMode mode) =>
      switch (mode) {
        _FoodEntryInputMode.databaseFood => _foodSearchController,
        _FoodEntryInputMode.databaseRecipe => _recipeSearchController,
        _FoodEntryInputMode.databaseMeal => _mealSearchController,
        _FoodEntryInputMode.manual => _foodSearchController,
      };

  bool _isMasterListExpanded(_FoodEntryInputMode mode) => switch (mode) {
    _FoodEntryInputMode.databaseFood => _foodListExpanded,
    _FoodEntryInputMode.databaseRecipe => _recipeListExpanded,
    _FoodEntryInputMode.databaseMeal => _mealListExpanded,
    _FoodEntryInputMode.manual => false,
  };

  void _setMasterListExpanded(_FoodEntryInputMode mode, bool expanded) {
    if (_isMasterListExpanded(mode) == expanded) return;
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    setState(() {
      switch (mode) {
        case _FoodEntryInputMode.databaseFood:
          _foodListExpanded = expanded;
          break;
        case _FoodEntryInputMode.databaseRecipe:
          _recipeListExpanded = expanded;
          break;
        case _FoodEntryInputMode.databaseMeal:
          _mealListExpanded = expanded;
          break;
        case _FoodEntryInputMode.manual:
          break;
      }
    });
  }

  bool _matchesSearch(String query, Iterable<String?> values) {
    final normalizedQuery = query.trim().toLowerCase();
    return normalizedQuery.isEmpty ||
        values.any(
          (value) =>
              (value ?? '').trim().toLowerCase().contains(normalizedQuery),
        );
  }

  Widget _masterSearch({
    required _FoodEntryInputMode mode,
    required String hint,
    FocusNode? focusNode,
    VoidCallback? onClear,
  }) {
    final controller = _searchControllerFor(mode);
    return SizedBox(
      height: 40,
      child: TextField(
        key: ValueKey('food-entry-search-${mode.name}'),
        controller: controller,
        focusNode: focusNode,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  key: ValueKey('food-entry-clear-search-${mode.name}'),
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'CLEAR SEARCH',
                  onPressed: onClear ?? () => setState(controller.clear),
                ).actionableFeedback(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ).inputFeedback(),
    );
  }

  void _clearFoodSearchSession() {
    setState(() {
      _foodSearchController.clear();
      _foodListExpanded = false;
    });
    _foodSearchFocusNode.requestFocus();
  }

  Widget _masterListDisclosure({
    required _FoodEntryInputMode mode,
    required int total,
    required bool searching,
  }) {
    if (searching || total <= _compactMasterListLimit) {
      return const SizedBox.shrink();
    }
    final expanded = _isMasterListExpanded(mode);
    return Center(
      child: TextButton(
        key: ValueKey(
          'food-entry-${expanded ? 'collapse' : 'expand'}-${mode.name}',
        ),
        onPressed: () => _setMasterListExpanded(mode, !expanded),
        child: Text(expanded ? '折りたたむ' : 'さらに表示'),
      ).actionableFeedback(role: ActionableFeedbackRole.silent),
    );
  }

  List<T> _visibleMasterEntries<T>(
    List<T> entries,
    _FoodEntryInputMode mode,
    bool searching,
  ) => searching || _isMasterListExpanded(mode)
      ? entries
      : entries.take(_compactMasterListLimit).toList(growable: false);

  Widget _inlineFoodList() => FutureBuilder<List<FoodCatalogEntry>>(
    future: _foodDiscoveryFuture ??= AppRepositoryRegistry.container.foodCatalog
        .list(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final entries =
          snapshot.data
              ?.where((entry) => !entry.isArchived)
              .where(
                (entry) => _matchesSearch(_foodSearchController.text, [
                  entry.name,
                  entry.brand,
                ]),
              )
              .toList(growable: false) ??
          const <FoodCatalogEntry>[];
      final searching = _foodSearchController.text.trim().isNotEmpty;
      final visible = _visibleMasterEntries(
        entries,
        _FoodEntryInputMode.databaseFood,
        searching,
      );
      return Column(
        key: const ValueKey('food-entry-inline-food-list'),
        children: [
          _masterSearch(
            mode: _FoodEntryInputMode.databaseFood,
            hint: '食品を検索',
            focusNode: _foodSearchFocusNode,
            onClear: _clearFoodSearchSession,
          ),
          AppSpacing.gapSM,
          if (entries.isEmpty)
            const Text('食品が見つかりません')
          else
            for (final entry in visible)
              _catalogResult(
                context,
                secondary: true,
                tile: ListTile(
                  key: ValueKey('food-entry-inline-food-${entry.foodId}'),
                  leading: isFoodSupply(context)
                      ? FoodSupplyThumbnail(
                          visualKey: entry.visualKey,
                          width: 35,
                          height: 35,
                        )
                      : FoodThumbnail(visualKey: entry.visualKey, size: 40),
                  title: Text(entry.name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (entry.brand?.trim().isNotEmpty ?? false)
                        Text(
                          entry.brand!.trim(),
                          key: ValueKey('food-entry-brand-${entry.foodId}'),
                        ),
                      Text(
                        FoodNutritionFormatter.compactQuantity(
                          entry.baseQuantity,
                        ),
                      ),
                    ],
                  ),
                  trailing: isFoodSupply(context)
                      ? const CircleAvatar(
                          radius: 11,
                          backgroundColor: supplyActive,
                          foregroundColor: supplyLight,
                          child: Icon(Icons.add, size: 16),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _addingDatabaseItem
                      ? null
                      : () => _selectDatabaseFood(entry),
                ),
              ),
          _masterListDisclosure(
            mode: _FoodEntryInputMode.databaseFood,
            total: entries.length,
            searching: searching,
          ),
        ],
      );
    },
  );

  Widget _inlineRecipeList() => FutureBuilder<List<FoodRecipeDefinition>>(
    future: _recipeDiscoveryFuture ??= AppRepositoryRegistry
        .container
        .foodRecipes
        .list(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final recipes =
          snapshot.data
              ?.where((recipe) => !recipe.isArchived)
              .where(
                (recipe) =>
                    _matchesSearch(_recipeSearchController.text, [recipe.name]),
              )
              .toList(growable: false) ??
          const <FoodRecipeDefinition>[];
      final searching = _recipeSearchController.text.trim().isNotEmpty;
      final visible = _visibleMasterEntries(
        recipes,
        _FoodEntryInputMode.databaseRecipe,
        searching,
      );
      return Column(
        key: const ValueKey('food-entry-inline-recipe-list'),
        children: [
          _masterSearch(
            mode: _FoodEntryInputMode.databaseRecipe,
            hint: 'レシピを検索',
          ),
          AppSpacing.gapSM,
          if (isFoodSupply(context)) ...[
            const FoodSupplyStrip('RECIPE CATALOG'),
            AppSpacing.gapSM,
          ],
          if (recipes.isEmpty)
            const Text('RECIPE NOT FOUND')
          else
            for (final recipe in visible) ...[
              _catalogResult(
                context,
                tile: ListTile(
                  key: ValueKey('food-entry-inline-recipe-${recipe.recipeId}'),
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(recipe.name),
                  subtitle: isFoodSupply(context)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              FoodNutritionFormatter.compactQuantity(
                                recipe.yieldQuantity,
                              ),
                            ),
                            FoodSupplyNutritionLine(
                              nutrition: recipe.nutrition,
                            ),
                          ],
                        )
                      : null,
                  trailing: const Icon(Icons.add_circle_outline),
                  onTap: _addingDatabaseItem
                      ? null
                      : () => _selectDatabaseRecipe(recipe),
                ),
              ),
              if (isFoodSupply(context) &&
                  _pendingRecipeSource?.recipeId == recipe.recipeId)
                _recipeInstanceConfirmation(recipe),
            ],
          _masterListDisclosure(
            mode: _FoodEntryInputMode.databaseRecipe,
            total: recipes.length,
            searching: searching,
          ),
        ],
      );
    },
  );

  Widget _inlineMealList() => FutureBuilder<List<FoodMealMaster>>(
    future: _mealDiscoveryFuture ??= AppRepositoryRegistry
        .container
        .foodMealMasters
        .list(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final meals =
          snapshot.data
              ?.where((meal) => !meal.isArchived)
              .where(
                (meal) =>
                    _matchesSearch(_mealSearchController.text, [meal.name]),
              )
              .toList(growable: false) ??
          const <FoodMealMaster>[];
      final searching = _mealSearchController.text.trim().isNotEmpty;
      final visible = _visibleMasterEntries(
        meals,
        _FoodEntryInputMode.databaseMeal,
        searching,
      );
      return Column(
        key: const ValueKey('food-entry-inline-meal-list'),
        children: [
          _masterSearch(
            mode: _FoodEntryInputMode.databaseMeal,
            hint: '食事セットを検索',
          ),
          AppSpacing.gapSM,
          if (isFoodSupply(context)) ...[
            const FoodSupplyStrip('MEAL CATALOG'),
            AppSpacing.gapSM,
          ],
          if (meals.isEmpty)
            const Text('MEAL NOT FOUND')
          else
            for (final meal in visible) ...[
              if (isFoodSupply(context))
                _supplyMealCard(meal)
              else
                _catalogResult(
                  context,
                  tile: ListTile(
                    key: ValueKey(
                      'food-entry-inline-meal-${meal.mealMasterId}',
                    ),
                    leading: const Icon(Icons.view_list_outlined),
                    title: Text(meal.name),
                    subtitle: Text('${meal.components.length} ITEMS'),
                    trailing: const Icon(Icons.add_circle_outline),
                    onTap: _addingDatabaseItem
                        ? null
                        : () => _addMealDirect(meal),
                  ),
                ),
            ],
          _masterListDisclosure(
            mode: _FoodEntryInputMode.databaseMeal,
            total: meals.length,
            searching: searching,
          ),
        ],
      );
    },
  );

  Widget _catalogResult(
    BuildContext context, {
    required ListTile tile,
    bool secondary = false,
  }) {
    final action = tile.actionableFeedback(enabled: !_addingDatabaseItem);
    if (!isFoodSupply(context)) return action;
    return Card(
      color: secondary ? supplySecondary : supplyPanel,
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: action,
    );
  }

  Widget _supplyMealCard(FoodMealMaster meal) {
    final id = meal.mealMasterId;
    final expanded = _expandedMealId == id;
    final repositories = AppRepositoryRegistry.container;
    return FutureBuilder<FoodMealMasterExpansion>(
      key: ValueKey(id),
      future: _mealPreviews.putIfAbsent(
        id,
        () => FoodMealMasterExpander(
          foods: repositories.foodCatalog,
          recipes: repositories.foodRecipes,
        ).expand(meal),
      ),
      builder: (context, snapshot) {
        final items = snapshot.data?.items;
        final calories = items == null
            ? null
            : _completePreviewTotal(items.map((item) => item.totalCalories));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('food-entry-inline-meal-$id'),
                onTap: _addingDatabaseItem
                    ? null
                    : () => setState(() {
                        _expandedMealId = expanded ? null : id;
                      }),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 46),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 34,
                          child: Icon(
                            Icons.view_list_outlined,
                            color: supplyMuted,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                meal.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${meal.components.length.toString().padLeft(2, '0')} ITEMS',
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: supplyMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!expanded)
                          Expanded(
                            flex: 2,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Text(
                                calories == null
                                    ? '— kcal'
                                    : '${FoodNutritionFormatter.calories(calories)} kcal',
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: supplyInk,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Icon(
                          expanded ? Icons.expand_more : Icons.chevron_right,
                          size: 20,
                          color: supplyMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ).actionableFeedback(enabled: !_addingDatabaseItem),
            ),
            if (expanded) _mealPreview(meal, snapshot, calories),
          ],
        );
      },
    );
  }

  Widget _mealPreview(
    FoodMealMaster meal,
    AsyncSnapshot<FoodMealMasterExpansion> snapshot,
    double? calories,
  ) => OperationCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (snapshot.connectionState != ConnectionState.done)
          const LinearProgressIndicator()
        else if (snapshot.hasError)
          const Text('MEAL PREVIEW UNAVAILABLE')
        else if (snapshot.data case final expansion?) ...[
          FoodSupplyNutritionLine(
            nutrition: NutritionSnapshot(
              calories: calories,
              protein: _completePreviewTotal(
                expansion.items.map((item) => item.totalProtein),
              ),
              fat: _completePreviewTotal(
                expansion.items.map((item) => item.totalFat),
              ),
              carbohydrate: _completePreviewTotal(
                expansion.items.map((item) => item.totalCarbohydrate),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final (index, item) in expansion.items.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(item.name)),
                  const SizedBox(width: 8),
                  Text(
                    '${_formatAmount(item.amount ?? item.quantity.toDouble())} '
                    '${expansion.quantityUnits[index].stableId}',
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _addingDatabaseItem ? null : () => _addMealDirect(meal),
          child: const Text('＋ LOAD MEAL'),
        ),
      ],
    ),
  );

  double? _completePreviewTotal(Iterable<double?> values) {
    var total = 0.0;
    for (final value in values) {
      if (value == null) return null;
      total += value;
    }
    return total;
  }

  Widget _databaseInput() {
    final recipe = _pendingRecipeSource;
    if (recipe != null && !isFoodSupply(context)) {
      return _recipeInstanceConfirmation(recipe);
    }
    final pending = _pendingDatabaseSelection;
    if (pending != null) return _foodQuantityConfirmation(pending);
    if (!AppRepositoryRegistry.hasContainer) return const SizedBox.shrink();
    return switch (_inputMode) {
      _FoodEntryInputMode.databaseFood => _inlineFoodList(),
      _FoodEntryInputMode.databaseRecipe => _inlineRecipeList(),
      _FoodEntryInputMode.databaseMeal => _inlineMealList(),
      _FoodEntryInputMode.manual => const SizedBox.shrink(),
    };
  }

  Widget _recipeInstanceConfirmation(FoodRecipeDefinition recipe) {
    FoodRecipeDefinition? instance;
    try {
      instance = _recipeInstance(recipe);
    } on FormatException {
      // Keep the quantity input editable while an incomplete decimal is typed.
    }
    final nutrition = instance == null
        ? null
        : FoodRecipeNutrition.perServing(instance);
    return KeyedSubtree(
      key: _quantityConfirmationKey,
      child: OperationCard(
        key: const ValueKey('food-recipe-instance-confirmation'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isFoodSupply(context))
              const FoodSupplyStrip('RECIPE CONFIRM / ADJUST')
            else
              const SectionHeader(
                icon: Icons.tune_outlined,
                title: 'RECIPE CONFIRM / ADJUST',
              ),
            AppSpacing.gapSM,
            Text(recipe.name, style: Theme.of(context).textTheme.titleMedium),
            if (isFoodSupply(context) &&
                _recipeAdjustmentMode ==
                    _RecipeAdjustmentMode.recipeQuantity) ...[
              const SizedBox(height: 8),
              const FoodSupplyStrip('INGREDIENTS'),
              for (final ingredient in recipe.ingredients)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text(ingredient.nameSnapshot)),
                      const SizedBox(width: 8),
                      Text(
                        FoodNutritionFormatter.compactQuantity(
                          ingredient.quantity,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            AppSpacing.gapSM,
            SegmentedButton<_RecipeAdjustmentMode>(
              key: const ValueKey('food-recipe-adjustment-mode'),
              segments: const [
                ButtonSegment(
                  value: _RecipeAdjustmentMode.recipeQuantity,
                  label: Text('RECIPE QUANTITY'),
                ),
                ButtonSegment(
                  value: _RecipeAdjustmentMode.ingredientAdjust,
                  label: Text('INGREDIENT ADJUST'),
                ),
              ],
              selected: {_recipeAdjustmentMode},
              onSelectionChanged: (selection) {
                _changeRecipeAdjustmentMode(selection.single);
              },
            ),
            AppSpacing.gapSM,
            if (_recipeAdjustmentMode == _RecipeAdjustmentMode.recipeQuantity)
              FoodNumericStepperRow(
                key: const ValueKey('food-recipe-quantity-stepper-row'),
                inputKey: const ValueKey('food-recipe-quantity-input'),
                controller: _recipeQuantityController,
                label:
                    'RECIPE QUANTITY (${recipe.yieldQuantity.unit.stableId.toUpperCase()})',
                onChanged: (_) => setState(() => inputError = null),
                incrementKey: const ValueKey('food-recipe-quantity-increment'),
                incrementTooltip: 'Increase recipe quantity',
                onIncrement: () => _adjustRecipeQuantity(1),
                decrementKey: const ValueKey('food-recipe-quantity-decrement'),
                decrementTooltip: 'Decrease recipe quantity',
                onDecrement: () => _adjustRecipeQuantity(-1),
              )
            else
              _recipeIngredientAdjustmentList(
                ingredients: _pendingRecipeIngredients,
                controllers: _recipeIngredientControllers,
                keyPrefix: 'food-recipe',
                onChanged: _changeRecipeIngredient,
                onAdjust: _adjustRecipeIngredient,
              ),
            if (_recipeAdjustmentMode == _RecipeAdjustmentMode.recipeQuantity)
              Text(
                '${_recipeQuantityController.text.trim().isEmpty ? '—' : _recipeQuantityController.text.trim()} '
                '${recipe.yieldQuantity.unit.stableId.toUpperCase()}',
                key: const ValueKey('food-recipe-quantity-summary'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            Text(
              nutrition == null
                  ? '— kcal  P —  F —  C —'
                  : '${FoodNutritionFormatter.calories(nutrition.calories ?? 0)}kcal'
                        '  P ${FoodNutritionFormatter.macro(nutrition.protein ?? 0)}g'
                        '  F ${FoodNutritionFormatter.macro(nutrition.fat ?? 0)}g'
                        '  C ${FoodNutritionFormatter.macro(nutrition.carbohydrate ?? 0)}g',
              key: const ValueKey('food-recipe-instance-nutrition'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            AppSpacing.gapMD,
            Row(
              children: [
                Expanded(
                  child: OperationButton(
                    key: const ValueKey('food-recipe-instance-add'),
                    icon: Icons.add,
                    text: isFoodSupply(context) ? 'ADD RECIPE' : 'ADD',
                    onPressed: _isSaving ? null : _confirmRecipeInstance,
                  ),
                ),
                AppSpacing.gapSM,
                OutlinedButton(
                  key: const ValueKey('food-recipe-instance-cancel'),
                  onPressed: _isSaving ? null : _cancelRecipeInstance,
                  child: const Text('CANCEL'),
                ).actionableFeedback(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _foodQuantityConfirmation(
    _DatabaseFoodSelection pending,
  ) => KeyedSubtree(
    key: _quantityConfirmationKey,
    child: OperationCard(
      key: const ValueKey('food-db-quantity-confirmation'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isFoodSupply(context))
            const FoodSupplyStrip('CONFIRM QUANTITY')
          else
            const SectionHeader(
              icon: Icons.fact_check_outlined,
              title: 'CONFIRM QUANTITY',
            ),
          AppSpacing.gapSM,
          Text(
            _pendingName(pending),
            key: const ValueKey('food-db-pending-name'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(_pendingUnit(pending)),
          AppSpacing.gapMD,
          if (pending.value is FoodCatalogEntry) ...[
            Builder(
              builder: (context) {
                final entry = pending.value as FoodCatalogEntry;
                final baseUnit = _catalogSourceUnit(entry);
                return DropdownButtonFormField<bool>(
                  key: const ValueKey('food-db-selected-unit'),
                  initialValue: _pendingUsageIsPackage,
                  decoration: const InputDecoration(labelText: 'UNIT'),
                  items: [
                    DropdownMenuItem<bool>(
                      value: false,
                      child: Text(
                        'BASE · ${FoodNutritionFormatter.quantityUnit(baseUnit)}',
                      ),
                    ),
                    if (_catalogPackageQuantityInBase(entry) != null)
                      const DropdownMenuItem(
                        value: true,
                        child: Text('PACKAGE'),
                      ),
                  ],
                  onChanged: _isSaving ? null : _changePendingUsageUnit,
                );
              },
            ),
            FoodNumericStepperRow(
              key: const ValueKey('food-db-used-amount-stepper-row'),
              inputKey: const ValueKey('food-db-pending-used-amount'),
              controller: _pendingUsedAmountController,
              label:
                  'AMOUNT (${_pendingUsageIsPackage ? 'PACKAGE' : FoodNutritionFormatter.quantityUnit(_catalogSourceUnit(pending.value as FoodCatalogEntry))})',
              onChanged: (_) => setState(() => inputError = null),
              incrementKey: const ValueKey('food-db-used-amount-increment'),
              incrementTooltip: 'Increase used amount',
              onIncrement: () => _adjustPendingUsedAmount(1),
              decrementKey: const ValueKey('food-db-used-amount-decrement'),
              decrementTooltip: 'Decrease used amount',
              onDecrement: () => _adjustPendingUsedAmount(-1),
            ),
            AppSpacing.gapSM,
          ],
          FoodNumericStepperRow(
            key: const ValueKey('food-db-quantity-stepper-row'),
            inputKey: const ValueKey('food-db-pending-quantity'),
            controller: _pendingQuantityController,
            label: pending.value is FoodCatalogEntry ? 'QUANTITY' : 'Quantity',
            onChanged: (_) => setState(() => inputError = null),
            incrementKey: const ValueKey('food-db-quantity-increment'),
            incrementTooltip: 'Increase quantity',
            onIncrement: () => _adjustPendingQuantity(1),
            decrementKey: const ValueKey('food-db-quantity-decrement'),
            decrementTooltip: 'Decrease quantity',
            onDecrement: () => _adjustPendingQuantity(-1),
          ),
          if (pending.value is FoodCatalogEntry) ...[
            AppSpacing.gapXS,
            Builder(
              builder: (context) {
                final entry = pending.value as FoodCatalogEntry;
                final used = _FoodNumericTextValue.parse(
                  _pendingUsedAmountController.text,
                ).value;
                final quantity = _FoodNumericTextValue.parse(
                  _pendingQuantityController.text,
                ).value;
                final baseUnit = _catalogSourceUnit(entry);
                final selectedUnit = _pendingUsageIsPackage
                    ? FoodQuantityUnit.pack
                    : baseUnit;
                final total = used == null || quantity == null
                    ? null
                    : FoodMealUsage.physicalTotal(
                        amount: used,
                        quantity: quantity,
                        selectedUnit: selectedUnit,
                        baseUnit: baseUnit,
                        usePackage: _pendingUsageIsPackage,
                        packageBaseQuantity: _catalogPackageQuantityInBase(
                          entry,
                        ),
                      );
                final preview = total == null
                    ? null
                    : _databaseFoodItem(
                        entry,
                        usedAmount: total,
                        basisQuantity: _catalogSourceBaseAmount(entry),
                      );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BASE ${_formatAmount(_catalogSourceBaseAmount(entry))}${FoodNutritionFormatter.quantityUnit(baseUnit)}\n'
                      'AMOUNT ${used == null ? '—' : _formatAmount(used)}${_pendingUsageIsPackage ? ' PACKAGE' : FoodNutritionFormatter.quantityUnit(baseUnit)} × '
                      'QUANTITY ${quantity == null ? '—' : _formatAmount(quantity)}\n'
                      '= TOTAL ${total == null ? '—' : _formatAmount(total)}${FoodNutritionFormatter.quantityUnit(baseUnit)}',
                      key: const ValueKey('food-db-usage-summary'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      preview == null
                          ? '— kcal  P —  F —  C —'
                          : '${FoodNutritionFormatter.calories(preview.totalCalories)}kcal'
                                '  P ${FoodNutritionFormatter.macro(preview.totalProtein)}g'
                                '  F ${FoodNutritionFormatter.macro(preview.totalFat)}g'
                                '  C ${FoodNutritionFormatter.macro(preview.totalCarbohydrate)}g',
                      key: const ValueKey('food-db-usage-nutrition-preview'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                );
              },
            ),
          ],
          AppSpacing.gapMD,
          Row(
            children: [
              Expanded(
                child: OperationButton(
                  key: const ValueKey('food-db-add'),
                  icon: Icons.add,
                  text: 'ADD',
                  onPressed: _isSaving ? null : _addPendingDatabaseSelection,
                ),
              ),
              AppSpacing.gapSM,
              OutlinedButton(
                key: const ValueKey('food-db-cancel'),
                onPressed: _isSaving ? null : _cancelPendingDatabaseSelection,
                child: const Text('CANCEL'),
              ).actionableFeedback(),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _recipeIngredientAdjustmentList({
    required List<_RecipeIngredientDraft> ingredients,
    required List<TextEditingController> controllers,
    required String keyPrefix,
    required void Function(int index, String raw) onChanged,
    required void Function(int index, double delta) onAdjust,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var index = 0; index < ingredients.length; index++) ...[
        Text(ingredients[index].source.nameSnapshot),
        FoodNumericStepperRow(
          key: ValueKey('$keyPrefix-ingredient-$index'),
          inputKey: ValueKey('$keyPrefix-ingredient-input-$index'),
          controller: controllers[index],
          label: FoodNutritionFormatter.quantityUnit(
            ingredients[index].source.quantity.unit,
          ),
          onChanged: (value) => onChanged(index, value),
          incrementKey: ValueKey('$keyPrefix-ingredient-increment-$index'),
          incrementTooltip: 'Increase ingredient amount',
          onIncrement: () => onAdjust(index, 1),
          decrementKey: ValueKey('$keyPrefix-ingredient-decrement-$index'),
          decrementTooltip: 'Decrease ingredient amount',
          onDecrement: () => onAdjust(index, -1),
        ),
        AppSpacing.gapSM,
      ],
    ],
  );

  Widget _mealItemEditor() {
    final index = _mealItemEditingIndex!;
    final item = items[index];
    final recipe = _recipeInstanceSnapshots[index] ?? _recipeSources[index];
    final catalog = _catalogSources[index];
    final editable = recipe != null || item.hasMeasuredAmount;
    final isRecipe = recipe != null;
    final unit = isRecipe ? FoodQuantityUnit.serving : _sourceUnit(index);
    final usePackage = !isRecipe && (_usageSetUsesPackage[index] ?? false);
    final selectedUnit = isRecipe ? unit : _usageSetUnits[index] ?? unit;
    final amountUnitLabel = usePackage
        ? 'PACKAGE'
        : FoodNutritionFormatter.quantityUnit(unit);
    final usedAmount = _FoodNumericTextValue.parse(
      _mealItemUsedAmountController.text,
    ).value;
    final quantity = _FoodNumericTextValue.parse(
      _mealItemQuantityController.text,
    ).value;
    final candidate = !editable
        ? null
        : isRecipe
        ? _databaseRecipeItem(
            _recipeInstanceFromDrafts(recipe, _mealItemRecipeIngredients),
            item.multiplier,
          )
        : _editedMealItem();
    final amountControl = FoodNumericStepperRow(
      key: const ValueKey('meal-item-used-amount-stepper'),
      inputKey: const ValueKey('meal-item-used-amount-input'),
      controller: _mealItemUsedAmountController,
      label: 'AMOUNT ($amountUnitLabel)',
      onChanged: _changeMealItemUsedAmount,
      incrementKey: const ValueKey('meal-item-used-amount-increment'),
      incrementTooltip: 'Increase amount',
      onIncrement: () => _adjustMealItemValue(usedAmount: true, delta: 1),
      decrementKey: const ValueKey('meal-item-used-amount-decrement'),
      decrementTooltip: 'Decrease amount',
      onDecrement: () => _adjustMealItemValue(usedAmount: true, delta: -1),
    );
    final quantityControl = FoodNumericStepperRow(
      key: const ValueKey('meal-item-quantity-stepper'),
      inputKey: const ValueKey('meal-item-quantity-input'),
      controller: _mealItemQuantityController,
      label: 'QUANTITY',
      onChanged: _changeMealItemQuantity,
      incrementKey: const ValueKey('meal-item-quantity-increment'),
      incrementTooltip: 'Increase quantity',
      onIncrement: () => _adjustMealItemValue(usedAmount: false, delta: 1),
      decrementKey: const ValueKey('meal-item-quantity-decrement'),
      decrementTooltip: 'Decrease quantity',
      onDecrement: () => _adjustMealItemValue(usedAmount: false, delta: -1),
    );
    double? physicalTotal;
    if (usedAmount != null && quantity != null) {
      try {
        physicalTotal = FoodMealUsage.physicalTotal(
          amount: usedAmount,
          quantity: quantity,
          selectedUnit: selectedUnit,
          baseUnit: unit,
          usePackage: usePackage,
          packageBaseQuantity: _packageBaseQuantities[index],
        );
      } on ArgumentError {
        physicalTotal = null;
      }
    }
    return OperationCard(
      key: const ValueKey('food-meal-item-editor'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isFoodSupply(context))
            const FoodSupplyStrip('EDIT MEAL ITEM')
          else
            const SectionHeader(
              icon: Icons.edit_outlined,
              title: 'EDIT MEAL ITEM',
            ),
          AppSpacing.gapSM,
          Text(item.name, style: Theme.of(context).textTheme.titleMedium),
          Text(
            isRecipe
                ? 'RECIPE'
                : catalog == null
                ? 'MANUAL'
                : 'FOOD',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          AppSpacing.gapMD,
          if (!editable)
            Text(
              _mealItemEditError ??
                  'THIS ITEM DOES NOT RETAIN A SAFE EDITABLE AMOUNT.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else if (isRecipe) ...[
            if (isFoodSupply(context))
              const FoodSupplyStrip('RECIPE CONFIRM / ADJUST')
            else
              const SectionHeader(
                icon: Icons.tune_outlined,
                title: 'RECIPE CONFIRM / ADJUST',
              ),
            AppSpacing.gapSM,
            _recipeIngredientAdjustmentList(
              ingredients: _mealItemRecipeIngredients,
              controllers: _mealItemRecipeIngredientControllers,
              keyPrefix: 'meal-item-recipe',
              onChanged: _changeMealItemRecipeIngredient,
              onAdjust: _adjustMealItemRecipeIngredient,
            ),
          ] else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final canFitInline =
                    constraints.maxWidth >= 340 &&
                    MediaQuery.textScalerOf(context).scale(12) <= 14;
                if (canFitInline) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 5, child: amountControl),
                      const SizedBox(width: 3),
                      const Text('×'),
                      const SizedBox(width: 3),
                      Expanded(flex: 5, child: quantityControl),
                      const SizedBox(width: 3),
                      const Text('='),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 52,
                        child: Text(
                          '${physicalTotal == null ? '—' : _formatAmount(physicalTotal)}${FoodNutritionFormatter.quantityUnit(unit)}',
                          key: const ValueKey('meal-item-edit-total'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                          maxLines: 2,
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    amountControl,
                    AppSpacing.gapSM,
                    quantityControl,
                    AppSpacing.gapXS,
                    Text(
                      'TOTAL ${physicalTotal == null ? '—' : _formatAmount(physicalTotal)}${FoodNutritionFormatter.quantityUnit(unit)}',
                      key: const ValueKey('meal-item-edit-total'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                );
              },
            ),
            AppSpacing.gapXS,
            Text(
              'BASE ${_formatAmount(item.baseAmount ?? item.physicalAmount ?? 1)}${FoodNutritionFormatter.quantityUnit(unit)}',
              key: const ValueKey('meal-item-edit-basis'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (_mealItemEditError != null && editable) ...[
            AppSpacing.gapSM,
            Text(
              _mealItemEditError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (editable) ...[
            AppSpacing.gapSM,
            Text(
              'CURRENT TOTAL ${item.physicalAmount == null ? '—' : _formatAmount(item.physicalAmount!)}${FoodNutritionFormatter.quantityUnit(unit)} · ${FoodNutritionFormatter.calories(item.totalCalories)}kcal',
              key: const ValueKey('meal-item-edit-current-total'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              candidate == null
                  ? '— kcal  P —  F —  C —'
                  : 'NEW TOTAL ${candidate.physicalAmount == null ? '—' : _formatAmount(candidate.physicalAmount!)}${FoodNutritionFormatter.quantityUnit(unit)} · ${FoodNutritionFormatter.calories(candidate.totalCalories)}kcal'
                        '  P ${FoodNutritionFormatter.macro(candidate.totalProtein)}g'
                        '  F ${FoodNutritionFormatter.macro(candidate.totalFat)}g'
                        '  C ${FoodNutritionFormatter.macro(candidate.totalCarbohydrate)}g',
              key: const ValueKey('meal-item-edit-nutrition-preview'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          AppSpacing.gapMD,
          Row(
            children: [
              Expanded(
                child: OperationButton(
                  key: const ValueKey('meal-item-edit-save'),
                  icon: Icons.check,
                  text: 'SAVE',
                  onPressed: editable ? _saveMealItemEdit : null,
                ),
              ),
              AppSpacing.gapSM,
              OutlinedButton(
                key: const ValueKey('meal-item-edit-cancel'),
                onPressed: () => setState(_cancelMealItemEdit),
                child: const Text('CANCEL'),
              ).actionableFeedback(),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = previewItems;
    final supply = isFoodSupply(context);
    final previewCatalogSources = List<FoodCatalogEntry?>.from(_catalogSources);
    final previewRecipeSources = List<FoodRecipeDefinition?>.from(
      _recipeSources,
    );
    if (_currentFoodItem() != null) {
      previewCatalogSources.add(_currentCatalogSource);
      previewRecipeSources.add(_currentRecipeSource);
    }
    final previewDisplayVisualKeys = List<FoodVisualKey?>.generate(
      preview.length,
      (index) {
        final source = previewCatalogSources[index];
        if (source?.visualKey != null) return source!.visualKey;
        final referenceId = index < _foodReferenceIds.length
            ? _foodReferenceIds[index]
            : null;
        return referenceId == null
            ? null
            : widget.visualCatalogEntries[referenceId]?.visualKey;
      },
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (supply && !isWaterEntry) ...[
          FoodTotalCard(items: preview, supply: true),
          const SizedBox(height: 12),
        ],
        if (!supply) ...[
          SectionHeader(icon: Icons.restaurant, title: 'FOOD ENTRY'),
          AppSpacing.gapSM,

          const OperationDescription(text: '1食に複数の食品を追加して記録します。'),

          AppSpacing.gapXL,
        ],

        if (_editDate != null) ...[
          OutlinedButton.icon(
            onPressed: _isSaving
                ? null
                : () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _editDate!,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _editDate = picked);
                    }
                  },
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(
              '${_editDate!.year}-${_editDate!.month.toString().padLeft(2, '0')}-${_editDate!.day.toString().padLeft(2, '0')}',
            ),
          ),
          const SizedBox(height: 8),
        ],
        _entryAndMealTypeControls(),

        if (supply) const SizedBox(height: 10) else AppSpacing.gapXL,

        if (isWaterEntry) ...[
          if (supply)
            const FoodSupplyStrip('WATER ENTRY')
          else
            const SectionHeader(
              icon: Icons.water_drop_outlined,
              title: 'Water Entry',
            ),

          AppSpacing.gapMD,

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: WaterQuickPresets.valuesMl
                .map(
                  (amount) => OutlinedButton(
                    onPressed: _isSaving ? null : () => _addWaterAmount(amount),
                    child: Text('+$amount ml'),
                  ).actionableFeedback(),
                )
                .toList(),
          ),

          AppSpacing.gapMD,

          OperationTextField(
            controller: waterVolumeController,
            label: 'Water Volume (ml)',
            keyboardType: TextInputType.number,
          ),

          AppSpacing.gapMD,
          OperationTextField(
            controller: memoController,
            label: 'Meal Memo',
            maxLines: 3,
          ),
          AppSpacing.gapXL,

          OperationButton(
            icon: Icons.water_drop_outlined,
            text: widget.initialMeal == null ? 'Save Water' : 'Update Water',
            onPressed: _isSaving ? null : saveMeal,
          ),
        ] else ...[
          if (!supply) AppSpacing.gapMD,
          GestureDetector(
            key: const ValueKey('food-entry-input-mode-page-surface'),
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: _canSwitchInputMode
                ? (details) => _swipeInputMode(details.primaryVelocity ?? 0)
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _inputModeTabs(),
                AppSpacing.gapMD,
                if (_inputMode == _FoodEntryInputMode.manual) ...[
                  if (supply)
                    const FoodSupplyStrip('MANUAL INPUT')
                  else
                    const SectionHeader(
                      icon: Icons.restaurant_menu,
                      title: 'ADD FOOD ITEM',
                    ),
                  AppSpacing.gapMD,
                  FoodInputFields(
                    foodNameController: foodNameController,
                    brandController: brandController,
                    barcodeController: barcodeController,
                    packageQuantityController: packageQuantityController,
                    calorieController: calorieController,
                    proteinController: proteinController,
                    fatController: fatController,
                    carbohydrateController: carbohydrateController,
                    baseAmountController: baseAmountController,
                    amountController: amountController,
                    quantityController: quantityController,
                    foodMemoController: foodMemoController,
                    category: category,
                    packageUnit: packageUnit,
                    usageUnit: _currentUsageUnit,
                    packageUsageSelected: _currentUsageIsPackage,
                    baseUnit: baseUnit,
                    recipeSelected: _currentRecipeSource != null,
                    onBaseAmountChanged: _onBaseAmountChanged,
                    onCategoryChanged: (value) => setState(() {
                      category = value;
                      inputError = null;
                    }),
                    onPackageQuantityChanged: _onPackageQuantityChanged,
                    onPackageUnitChanged: _onPackageUnitChanged,
                    onPackageUsageChanged: (usePackage) => setState(() {
                      _currentUsageIsPackage = usePackage;
                      if (!usePackage) _currentUsageUnit = baseUnit;
                      _syncUntouchedAmountToUsage();
                      inputError = null;
                    }),
                    onCaloriesChanged: () => _rawCalories = null,
                    onProteinChanged: () => _rawProtein = null,
                    onFatChanged: () => _rawFat = null,
                    onCarbohydrateChanged: () => _rawCarbohydrate = null,
                    calorieFocusNode: _calorieFocusNode,
                    proteinFocusNode: _proteinFocusNode,
                    fatFocusNode: _fatFocusNode,
                    carbohydrateFocusNode: _carbohydrateFocusNode,
                    onScanBarcode: _isSaving || _capturingBarcode
                        ? null
                        : _scanBarcode,
                    onSearchBarcode:
                        _isSaving || _capturingBarcode || _searchingBarcode
                        ? null
                        : _searchBarcode,
                    barcodeScanInProgress: _capturingBarcode,
                    barcodeSearchInProgress: _searchingBarcode,
                    onReadNutrition: _isSaving || _capturingNutrition
                        ? null
                        : _scanOcr,
                    nutritionCaptureInProgress: _capturingNutrition,
                    onRecalculateNutrition: _recalculateNutrition,
                    recalculationBlockReason: _recalculationBlockReason,
                    onChanged: (_) {
                      setState(() {
                        inputError = null;
                      });
                    },
                    onAmountChanged: _onAmountChanged,
                    onBaseUnitChanged: (unit) {
                      setState(() {
                        _basisWasManuallyEdited = true;
                        baseUnit = unit;
                        if (!_currentUsageIsPackage || packageUnit != unit) {
                          _currentUsageIsPackage = false;
                          _currentUsageUnit = unit;
                        }
                        _syncUntouchedAmountToUsage();
                        inputError = null;
                      });
                    },
                  ),

                  if (_currentCatalogSource != null) ...[
                    AppSpacing.gapSM,
                    Text(
                      'CATALOG · ${_currentCatalogSource!.name} · '
                      '${_formatAmount(_currentCatalogSource!.baseQuantity.value)} '
                      '${_currentCatalogSource!.baseQuantity.unit.stableId}',
                      key: const ValueKey('food-catalog-selection'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],

                  if (_currentRecipeSource != null) ...[
                    AppSpacing.gapSM,
                    Text(
                      'RECIPE · ${_currentRecipeSource!.name}',
                      key: const ValueKey('food-recipe-selection'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],

                  AppSpacing.gapMD,

                  if (supply)
                    Row(
                      children: [
                        if (!_hasActiveCatalogReference) ...[
                          Expanded(
                            child: OutlinedButton(
                              key: const ValueKey('food-save-to-catalog'),
                              onPressed: _isSaving
                                  ? null
                                  : _saveCurrentToCatalog,
                              child: const Text(
                                'SAVE TO DATABASE',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ElevatedButton(
                            key: const ValueKey('food-meal-item-action'),
                            onPressed: _isSaving ? null : addFood,
                            child: const Text('ADD FOOD'),
                          ),
                        ),
                      ],
                    )
                  else if (!_hasActiveCatalogReference)
                    OperationButton(
                      key: const ValueKey('food-save-to-catalog'),
                      icon: Icons.add_business,
                      text: 'SAVE TO DATABASE',
                      deferFeedback: !_isSaving,
                      onPressed: _isSaving ? null : _saveCurrentToCatalog,
                    ),
                ] else
                  _databaseInput(),

                if (inputError != null) ...[
                  AppSpacing.gapMD,
                  Text(
                    inputError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],

                AppSpacing.gapXL,

                if (supply ||
                    _inputMode == _FoodEntryInputMode.manual ||
                    items.isNotEmpty)
                  FoodItemList(
                    items: preview,
                    catalogSources: previewCatalogSources,
                    displayVisualKeys: previewDisplayVisualKeys,
                    recipeSources: previewRecipeSources,
                    quantityUnits: [
                      ..._quantityUnits,
                      if (_currentFoodItem() != null) baseUnit,
                    ],
                    onDelete: (index) {
                      if (index < items.length) {
                        removeFood(index);
                      }
                    },
                    onTap: (index) {
                      if (index < items.length &&
                          _mealItemEditingIndex == null) {
                        _openMealItemEditor(index);
                      }
                    },
                    onQuantityChanged: updateQuantity,
                    editableItemCount: items.length,
                    actionIcon: Icons.add_circle_outline,
                    actionText: 'ADD FOOD',
                    deferFeedback: true,
                    onAction: addFood,
                    showPrimaryAction:
                        !supply && _inputMode == _FoodEntryInputMode.manual,
                  ),

                if (_mealItemEditingIndex != null) ...[
                  AppSpacing.gapMD,
                  _mealItemEditor(),
                ],

                if (preview.isNotEmpty) ...[
                  AppSpacing.gapXL,

                  if (!supply) FoodTotalCard(items: preview),

                  AppSpacing.gapLG,

                  OperationTextField(
                    controller: memoController,
                    label: 'Meal Memo',
                    maxLines: 3,
                  ),

                  AppSpacing.gapXL,

                  OperationButton(
                    icon: Icons.save,
                    text: widget.initialMeal == null
                        ? 'SAVE MEAL'
                        : 'UPDATE MEAL',
                    frostedGradient: true,
                    deferFeedback: true,
                    onPressed: _isSaving ? null : saveMeal,
                  ),
                ],
              ],
            ),
          ).actionableFeedback(),
        ],
      ],
    );
    return supply ? content : OperationCard(child: content);
  }

  static String _formatAmount(double value) {
    if (value == value.roundToDouble()) {
      return value.round().toString();
    }
    return value
        .toStringAsFixed(12)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _clearRawNutrition() {
    _rawCalories = null;
    _rawProtein = null;
    _rawFat = null;
    _rawCarbohydrate = null;
  }
}

String? _nullableText(String source) {
  final value = source.trim();
  return value.isEmpty ? null : value;
}

double? _optionalPositiveNumber(TextEditingController controller) {
  final source = controller.text.trim();
  if (source.isEmpty) return null;
  final value = double.tryParse(source);
  return value != null && value.isFinite && value > 0 ? value : null;
}

import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/models/food_item.dart';
import '../../core/models/meal_data.dart';
import '../../core/state/app_initialization_state.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/operation_text_field.dart';
import '../themes/base_camp/base_camp_presentation.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';
import 'food_catalog_page.dart';
import 'food_nutrition_formatter.dart';
import 'models/food_catalog_models.dart';
import 'models/food_meal_master_models.dart';
import 'models/food_quantity_models.dart';
import 'models/nutrition_models.dart';
import 'models/recipe_models_v2.dart';
import 'repository/food_catalog_repository.dart';
import 'repository/food_meal_id_generator.dart';
import 'repository/food_meal_master_repository.dart';
import 'repository/food_recipe_repository.dart';
import 'services/food_meal_master_expander.dart';
import 'services/food_recipe_nutrition.dart';
import 'widgets/food_feature_chrome.dart';

class FoodMealMasterEditorPage extends StatefulWidget {
  const FoodMealMasterEditorPage({
    super.key,
    required this.repository,
    required this.catalogRepository,
    required this.recipeRepository,
    this.initialMeal,
    this.now,
    this.idGenerator,
  });

  final FoodMealMasterRepository repository;
  final FoodCatalogRepository catalogRepository;
  final FoodRecipeRepository recipeRepository;
  final FoodMealMaster? initialMeal;
  final DateTime Function()? now;
  final FoodMealIdGenerator? idGenerator;

  @override
  State<FoodMealMasterEditorPage> createState() =>
      _FoodMealMasterEditorPageState();
}

class _FoodMealMasterEditorPageState extends State<FoodMealMasterEditorPage> {
  final _name = TextEditingController();
  final _memo = TextEditingController();
  final List<FoodMealMasterComponent> _components = [];
  Map<String, FoodCatalogEntry> _foods = const {};
  Map<String, FoodRecipeDefinition> _recipes = const {};
  bool _saving = false;
  bool _loadingSources = true;
  bool _sourcesFailed = false;
  String? _error;

  DateTime get _now => (widget.now ?? DateTime.now)().toUtc();
  FoodMealIdGenerator get _ids => widget.idGenerator ?? FoodMealIdGenerator();

  @override
  void initState() {
    super.initState();
    final meal = widget.initialMeal;
    if (meal != null) {
      _name.text = meal.name;
      _memo.text = meal.memo ?? '';
      _components.addAll(
        meal.components.toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );
    }
    _loadSources();
  }

  Future<void> _loadSources() async {
    try {
      final values = await Future.wait([
        widget.catalogRepository.list(),
        widget.recipeRepository.list(),
      ]);
      if (!mounted) return;
      setState(() {
        _foods = {
          for (final value in values[0] as List<FoodCatalogEntry>)
            if (!value.isArchived) value.foodId: value,
        };
        _recipes = {
          for (final value in values[1] as List<FoodRecipeDefinition>)
            if (!value.isArchived) value.recipeId: value,
        };
        _loadingSources = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingSources = false;
          _sourcesFailed = true;
          _foods = {};
          _recipes = {};
        });
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _memo.dispose();
    super.dispose();
  }

  Future<void> _addComponent() async {
    final source = await Navigator.push<Object>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodCatalogPage(
          repository: widget.catalogRepository,
          recipeRepository: widget.recipeRepository,
          mealRepository: widget.repository,
          selectionMode: true,
          mealsEnabled: false,
        ),
      ),
    );
    if (source == null || !mounted) return;
    final FoodQuantityDefinition initial;
    final FoodMealMasterComponentType type;
    final String? foodId;
    final String? recipeId;
    final String name;
    if (source case final FoodCatalogEntry food) {
      initial = food.baseQuantity;
      type = FoodMealMasterComponentType.food;
      foodId = food.foodId;
      recipeId = null;
      name = food.name;
    } else if (source case final FoodRecipeDefinition recipe) {
      final servings = recipe.servingCount ?? 1;
      initial = recipe.yieldQuantity.unit == FoodQuantityUnit.serving
          ? FoodQuantityDefinition(value: 1, unit: FoodQuantityUnit.serving)
          : FoodQuantityDefinition(
              value: recipe.yieldQuantity.value / servings,
              unit: recipe.yieldQuantity.unit,
            );
      type = FoodMealMasterComponentType.recipe;
      foodId = null;
      recipeId = recipe.recipeId;
      name = recipe.name;
    } else {
      return;
    }
    final quantity = await _chooseQuantity(context, name, initial);
    if (quantity == null || !mounted) return;
    setState(() {
      if (source is FoodCatalogEntry) _foods[source.foodId] = source;
      if (source is FoodRecipeDefinition) _recipes[source.recipeId] = source;
      _components.add(
        FoodMealMasterComponent(
          componentId: _id(),
          componentType: type,
          foodReferenceId: foodId,
          recipeReferenceId: recipeId,
          quantity: quantity,
          sortOrder: _components.length,
        ),
      );
      _error = null;
    });
  }

  Future<void> _editQuantity(int index) async {
    final component = _components[index];
    final recipe =
        component.recipeContents ?? _recipes[component.recipeReferenceId];
    if (component.componentType == FoodMealMasterComponentType.recipe &&
        !BaseCampPresentation.isActive(context)) {
      if (recipe == null) {
        setState(() => _error = 'RECIPE SOURCE UNAVAILABLE');
        return;
      }
      if (component.quantity.unit != FoodQuantityUnit.serving &&
          component.quantity.unit != recipe.yieldQuantity.unit) {
        setState(() => _error = 'RECIPE QUANTITY UNIT MISMATCH');
        return;
      }
      final List<RecipeIngredientV2> ingredients;
      try {
        ingredients = FoodMealMasterExpander.effectiveIngredients(
          recipe,
          component.quantity,
        );
      } on ArgumentError {
        setState(() => _error = 'RECIPE QUANTITY OUT OF RANGE');
        return;
      }
      final edited = await Navigator.push<FoodMealMasterComponent>(
        context,
        MaterialPageRoute(
          builder: (_) => _MealRecipeContentsEditor(
            component: component,
            recipe: recipe,
            ingredients: ingredients,
            catalogRepository: widget.catalogRepository,
            newIngredientId: _id,
          ),
        ),
      );
      if (edited != null && mounted) {
        setState(() {
          _components[index] = edited;
          _error = null;
        });
      }
      return;
    }
    final quantity = await _chooseQuantity(
      context,
      _componentName(component),
      component.quantity,
    );
    if (quantity == null || !mounted) return;
    if (component.recipeContents case final contents?) {
      try {
        final updated = FoodMealMasterExpander.recipeContents(
          contents,
          quantity,
          FoodMealMasterExpander.effectiveIngredients(contents, quantity),
        );
        setState(
          () => _components[index] = _withRecipeContents(
            component,
            quantity,
            updated,
          ),
        );
      } on ArgumentError {
        setState(() => _error = 'RECIPE QUANTITY OUT OF RANGE');
      }
      return;
    }
    setState(() {
      _components[index] = FoodMealMasterComponent.fromJson({
        ...component.toJson(),
        'quantity': quantity.toJson(),
      });
    });
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _components.length) return;
    setState(() {
      final value = _components.removeAt(index);
      _components.insert(target, value);
    });
  }

  Future<void> _save() async {
    if (_saving || appInitializationController.value.isReadOnly) return;
    final name = _name.text.trim();
    if (name.isEmpty || _components.isEmpty) {
      ActionableFeedbackRegion.resolveDeferred(
        ActionableFeedbackResult.unavailable,
      );
      setState(() => _error = 'ENTER A NAME AND AT LEAST ONE ITEM');
      return;
    }
    final timestamp = _now;
    final initial = widget.initialMeal;
    final meal = FoodMealMaster(
      mealMasterId: initial?.mealMasterId ?? _id(),
      name: name,
      memo: _nullable(_memo.text),
      components: [
        for (var index = 0; index < _components.length; index++)
          FoodMealMasterComponent.fromJson({
            ..._components[index].toJson(),
            'sortOrder': index,
          }),
      ],
      isArchived: initial?.isArchived ?? false,
      createdAt: initial?.createdAt ?? timestamp,
      updatedAt: timestamp,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      for (final (index, component) in meal.components.indexed) {
        final foodId = component.foodReferenceId;
        final recipeId = component.recipeReferenceId;
        FoodMealMasterExpander.validateComponent(
          component,
          food: foodId == null
              ? null
              : await widget.catalogRepository.readById(foodId),
          recipe: recipeId == null || component.recipeContents != null
              ? null
              : await widget.recipeRepository.readById(recipeId),
          index: index,
        );
        if (component.recipeContents != null) {
          FoodMealMasterExpander.expandComponent(
            component,
            food: null,
            recipe: null,
            index: index,
          );
        }
      }
      if (initial == null) {
        await widget.repository.create(meal);
      } else {
        await widget.repository.update(meal);
      }
      if (mounted) {
        ActionableFeedbackRegion.resolveDeferred(
          ActionableFeedbackResult.accepted,
        );
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        ActionableFeedbackRegion.resolveDeferred(
          ActionableFeedbackResult.unavailable,
        );
        setState(
          () => _error = error is FoodMealMasterExpansionException
              ? error.toString()
              : 'MEAL SAVE FAILED',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _archive() async {
    final meal = widget.initialMeal;
    if (meal == null ||
        _saving ||
        appInitializationController.value.isReadOnly) {
      return;
    }
    final confirmed = await showBaseCampOperationConfirmation(
      context,
      title: 'DELETE MEAL',
      message:
          'This removes the saved meal set. Past food records and source foods and recipes are kept.',
      confirmLabel: 'DELETE',
    );
    if (!mounted ||
        !confirmed ||
        _saving ||
        appInitializationController.value.isReadOnly) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.archive(meal.mealMasterId);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() => _error = 'MEAL DELETE FAILED');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _componentName(FoodMealMasterComponent component) =>
      switch (component.componentType) {
        FoodMealMasterComponentType.food =>
          _foods[component.foodReferenceId]?.name ?? 'UNAVAILABLE FOOD',
        FoodMealMasterComponentType.recipe =>
          component.recipeContents?.name ??
              _recipes[component.recipeReferenceId]?.name ??
              'UNAVAILABLE RECIPE',
      };

  @override
  Widget build(BuildContext context) {
    final readOnly = appInitializationController.value.isReadOnly;
    final baseCamp = BaseCampPresentation.isActive(context);
    final previews = [
      for (final (index, component) in _components.indexed)
        baseCamp || _loadingSources ? null : _preview(index, component),
    ];
    final total = previews.isEmpty || previews.any((item) => item == null)
        ? null
        : MealData(
            id: '',
            date: '',
            mealType: '',
            items: previews.cast<FoodItem>(),
            memo: '',
          );
    return FoodFeatureScaffold(
      appBar: foodFeatureAppBar(
        leading: const ActionableBackButton(),
        title: widget.initialMeal == null ? 'CREATE MEAL' : 'EDIT MEAL',
      ),
      body: ListView(
        padding: AppSpacing.cardPadding,
        children: [
          OperationTextField(
            key: const ValueKey('meal-master-name'),
            controller: _name,
            label: 'MEAL NAME',
          ),
          AppSpacing.gapMD,
          OperationTextField(
            key: const ValueKey('meal-master-memo'),
            controller: _memo,
            label: 'MEMO',
            maxLines: 3,
          ),
          AppSpacing.gapLG,
          Text(
            baseCamp ? 'ITEMS' : 'MEAL ITEMS (${_components.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          AppSpacing.gapSM,
          if (_sourcesFailed) const Text('MEAL SOURCES LOAD FAILED'),
          for (final (index, component) in _components.indexed) ...[
            _componentCard(
              index,
              component,
              previews[index],
              baseCamp,
              readOnly || _saving,
            ),
            AppSpacing.gapSM,
          ],
          OperationButton(
            key: const ValueKey('meal-master-add-component'),
            icon: Icons.add,
            text: 'ADD FOOD / RECIPE',
            onPressed: readOnly || _saving || _loadingSources
                ? null
                : _addComponent,
          ),
          if (!baseCamp) ...[
            AppSpacing.gapLG,
            OperationCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MEAL TOTAL',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  AppSpacing.gapSM,
                  Text(
                    _loadingSources
                        ? 'LOADING MEAL TOTAL'
                        : total == null
                        ? 'MEAL TOTAL UNAVAILABLE'
                        : _nutrition(
                            total.calories,
                            total.protein,
                            total.fat,
                            total.carbohydrate,
                          ),
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            AppSpacing.gapSM,
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          AppSpacing.gapLG,
          OperationButton(
            key: const ValueKey('meal-master-save'),
            icon: Icons.save_outlined,
            text: 'SAVE MEAL',
            role: OperationActionRole.primary,
            onPressed: readOnly || _saving ? null : _save,
            deferFeedback: true,
          ),
          if (widget.initialMeal != null) ...[
            AppSpacing.gapSM,
            OperationButton(
              key: const ValueKey('meal-master-archive'),
              icon: Icons.archive_outlined,
              text: baseCamp ? 'ARCHIVE MEAL' : 'DELETE MEAL',
              role: OperationActionRole.danger,
              onPressed: readOnly || _saving ? null : _archive,
            ),
          ],
        ],
      ),
    );
  }

  FoodItem? _preview(int index, FoodMealMasterComponent component) {
    try {
      return FoodMealMasterExpander.expandComponent(
        component,
        food: _foods[component.foodReferenceId],
        recipe: _recipes[component.recipeReferenceId],
        index: index,
      );
    } on FoodMealMasterExpansionException {
      return null;
    }
  }

  Widget _componentCard(
    int index,
    FoodMealMasterComponent component,
    FoodItem? preview,
    bool baseCamp,
    bool locked,
  ) {
    final quantity = FoodNutritionFormatter.compactQuantity(component.quantity);
    final controls = [
      IconButton(
        tooltip: 'MOVE UP',
        onPressed: locked || index == 0 ? null : () => _move(index, -1),
        icon: const Icon(Icons.arrow_upward),
      ).actionableFeedback(),
      IconButton(
        tooltip: 'MOVE DOWN',
        onPressed: locked || index == _components.length - 1
            ? null
            : () => _move(index, 1),
        icon: const Icon(Icons.arrow_downward),
      ).actionableFeedback(),
      IconButton(
        tooltip: 'REMOVE',
        onPressed: locked
            ? null
            : () => setState(() => _components.removeAt(index)),
        icon: const Icon(Icons.remove_circle_outline),
      ).actionableFeedback(),
    ];
    final tile = ListTile(
      key: ValueKey('meal-master-component-$index'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        component.componentType == FoodMealMasterComponentType.food
            ? Icons.restaurant_outlined
            : Icons.menu_book_outlined,
      ),
      title: Text(_componentName(component)),
      subtitle: Text(
        baseCamp
            ? quantity
            : '${component.componentType.name.toUpperCase()} / '
                  '${FoodNutritionFormatter.amount(component.quantity.value)} '
                  '${FoodNutritionFormatter.quantityUnit(component.quantity.unit)}'
                  '${component.recipeContents == null ? '' : '\nCUSTOMIZED'}',
      ),
      onTap: locked ? null : () => _editQuantity(index),
      trailing: baseCamp ? Wrap(children: controls) : null,
    ).actionableFeedback(enabled: !locked);
    return OperationCard(
      key: ValueKey(component.componentId),
      child: baseCamp
          ? tile
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tile,
                Text(
                  _loadingSources
                      ? 'LOADING NUTRITION'
                      : preview == null
                      ? 'NUTRITION UNAVAILABLE'
                      : _nutrition(
                          preview.totalCalories,
                          preview.totalProtein,
                          preview.totalFat,
                          preview.totalCarbohydrate,
                        ),
                ),
                Wrap(
                  children: [
                    IconButton(
                      tooltip: 'EDIT QUANTITY',
                      onPressed: locked ? null : () => _editQuantity(index),
                      icon: const Icon(Icons.edit_outlined),
                    ).actionableFeedback(),
                    ...controls,
                  ],
                ),
              ],
            ),
    );
  }

  String _id() {
    final value = _ids.generate();
    return value.startsWith('food:') ? value.substring(5) : value;
  }
}

String? _nullable(String source) {
  final value = source.trim();
  return value.isEmpty ? null : value;
}

Future<FoodQuantityDefinition?> _chooseQuantity(
  BuildContext context,
  String name,
  FoodQuantityDefinition initial,
) async {
  final controller = TextEditingController(
    text: FoodNutritionFormatter.amount(initial.value),
  );
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<FoodQuantityDefinition>(
    context: context,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    builder: (context) => AlertDialog(
      title: Text(name),
      content: OperationTextField(
        key: const ValueKey('meal-master-component-quantity'),
        controller: controller,
        label: 'AMOUNT (${FoodNutritionFormatter.quantityUnit(initial.unit)})',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ).actionableFeedback(role: ActionableFeedbackRole.exit),
        FilledButton(
          onPressed: () {
            final value = double.tryParse(controller.text.trim());
            if (value != null && value.isFinite && value > 0) {
              Navigator.pop(
                context,
                FoodQuantityDefinition(
                  value: value,
                  unit: initial.unit,
                  basisValue: initial.basisValue,
                  basisUnit: initial.basisUnit,
                ),
              );
            }
          },
          child: const Text('APPLY'),
        ).actionableFeedback(),
      ],
    ),
  );
  final result = await navigator.push(route);
  await route.completed;
  controller.dispose();
  return result;
}

String _nutrition(double calories, double protein, double fat, double carbs) =>
    [calories, protein, fat, carbs].every((value) => value.isFinite)
    ? '${FoodNutritionFormatter.calories(calories)} kcal'
          '  P ${FoodNutritionFormatter.macro(protein)} g'
          '  F ${FoodNutritionFormatter.macro(fat)} g'
          '  C ${FoodNutritionFormatter.macro(carbs)} g'
    : 'NUTRITION UNAVAILABLE';

FoodMealMasterComponent _withRecipeContents(
  FoodMealMasterComponent component,
  FoodQuantityDefinition quantity,
  FoodRecipeDefinition? contents,
) => FoodMealMasterComponent(
  componentId: component.componentId,
  componentType: component.componentType,
  recipeReferenceId: component.recipeReferenceId,
  quantity: quantity,
  sortOrder: component.sortOrder,
  recipeContents: contents,
);

class _MealRecipeContentsEditor extends StatefulWidget {
  const _MealRecipeContentsEditor({
    required this.component,
    required this.recipe,
    required this.ingredients,
    required this.catalogRepository,
    required this.newIngredientId,
  });

  final FoodMealMasterComponent component;
  final FoodRecipeDefinition recipe;
  final List<RecipeIngredientV2> ingredients;
  final FoodCatalogRepository catalogRepository;
  final String Function() newIngredientId;

  @override
  State<_MealRecipeContentsEditor> createState() =>
      _MealRecipeContentsEditorState();
}

class _MealRecipeContentsEditorState extends State<_MealRecipeContentsEditor> {
  late FoodQuantityDefinition _quantity = widget.component.quantity;
  late List<RecipeIngredientV2> _ingredients = widget.ingredients.toList();
  late bool _customized = widget.component.recipeContents != null;
  String? _error;

  Future<void> _changeRecipeQuantity() async {
    final quantity = await _chooseQuantity(
      context,
      'RECIPE QUANTITY',
      _quantity,
    );
    if (!mounted || quantity == null || quantity.value == _quantity.value) {
      return;
    }
    try {
      final factor = quantity.value / _quantity.value;
      final ingredients = [
        for (final ingredient in _ingredients)
          FoodRecipeNutrition.withIngredientQuantity(
            ingredient,
            ingredient.quantity.value * factor,
          ),
      ];
      setState(() {
        _ingredients = ingredients;
        _quantity = quantity;
        _error = null;
      });
    } on ArgumentError {
      setState(() => _error = 'RECIPE QUANTITY OUT OF RANGE');
    }
  }

  Future<void> _editIngredient(int index) async {
    final ingredient = _ingredients[index];
    final quantity = await _chooseQuantity(
      context,
      ingredient.nameSnapshot,
      ingredient.quantity,
    );
    if (!mounted ||
        quantity == null ||
        quantity.value == ingredient.quantity.value) {
      return;
    }
    try {
      final updated = FoodRecipeNutrition.withIngredientQuantity(
        ingredient,
        quantity.value,
      );
      setState(() {
        _ingredients[index] = updated;
        _customized = true;
        _error = null;
      });
    } on ArgumentError {
      setState(() => _error = 'INGREDIENT QUANTITY OUT OF RANGE');
    }
  }

  Future<void> _addIngredient() async {
    final food = await Navigator.push<FoodCatalogEntry>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodCatalogPage(
          repository: widget.catalogRepository,
          selectionMode: true,
          recipesEnabled: false,
        ),
      ),
    );
    if (!mounted || food == null) return;
    final quantity = await _chooseQuantity(
      context,
      food.name,
      food.baseQuantity,
    );
    if (!mounted || quantity == null) return;
    try {
      final ingredient = FoodRecipeNutrition.withIngredientQuantity(
        FoodRecipeNutrition.ingredientFromFood(
          food,
          ingredientId: widget.newIngredientId(),
          sortOrder: _ingredients.isEmpty ? 0 : _ingredients.last.sortOrder + 1,
        ),
        quantity.value,
      );
      setState(() {
        _ingredients.add(ingredient);
        _customized = true;
        _error = null;
      });
    } on ArgumentError {
      setState(() => _error = 'INGREDIENT QUANTITY OUT OF RANGE');
    }
  }

  void _apply() {
    if (appInitializationController.value.isReadOnly) return;
    if (_ingredients.isEmpty) {
      setState(() => _error = 'ADD AT LEAST ONE INGREDIENT');
      return;
    }
    try {
      final contents = _customized
          ? FoodMealMasterExpander.recipeContents(
              widget.recipe,
              _quantity,
              _ingredients,
            )
          : null;
      Navigator.pop(
        context,
        _withRecipeContents(widget.component, _quantity, contents),
      );
    } on ArgumentError {
      setState(() => _error = 'RECIPE TOTAL OUT OF RANGE');
    }
  }

  @override
  Widget build(BuildContext context) {
    final complete =
        _ingredients.isNotEmpty &&
        _ingredients.every(
          (ingredient) =>
              FoodRecipeNutrition.isComplete(ingredient.nutritionSnapshot),
        );
    String nutrition(NutritionSnapshot value) =>
        FoodRecipeNutrition.isComplete(value)
        ? _nutrition(
            value.calories!,
            value.protein!,
            value.fat!,
            value.carbohydrate!,
          )
        : 'NUTRITION UNAVAILABLE';
    String totalLabel() {
      if (!complete) return 'RECIPE TOTAL UNAVAILABLE';
      try {
        return nutrition(FoodRecipeNutrition.total(_ingredients));
      } on ArgumentError {
        return 'RECIPE TOTAL UNAVAILABLE';
      }
    }

    final readOnly = appInitializationController.value.isReadOnly;
    return FoodFeatureScaffold(
      appBar: foodFeatureAppBar(
        leading: const ActionableBackButton(),
        title: 'EDIT RECIPE CONTENTS',
      ),
      body: ListView(
        padding: AppSpacing.cardPadding,
        children: [
          Text('RECIPE NAME', style: Theme.of(context).textTheme.titleSmall),
          Text(widget.recipe.name),
          AppSpacing.gapMD,
          OperationButton(
            icon: Icons.edit_outlined,
            text: 'RECIPE QUANTITY / ${_exactQuantity(_quantity)}',
            onPressed: readOnly ? null : _changeRecipeQuantity,
          ),
          AppSpacing.gapLG,
          Text(
            'INGREDIENTS (${_ingredients.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          AppSpacing.gapSM,
          for (final (index, ingredient) in _ingredients.indexed) ...[
            OperationCard(
              key: ValueKey(ingredient.ingredientId),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ingredient.nameSnapshot,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(_exactQuantity(ingredient.quantity)),
                        Text(nutrition(ingredient.nutritionSnapshot)),
                      ],
                    ),
                  ),
                  Wrap(
                    children: [
                      IconButton(
                        tooltip: 'EDIT ${ingredient.nameSnapshot} QUANTITY',
                        onPressed: readOnly
                            ? null
                            : () => _editIngredient(index),
                        icon: const Icon(Icons.edit_outlined),
                      ).actionableFeedback(),
                      IconButton(
                        tooltip: 'REMOVE ${ingredient.nameSnapshot}',
                        onPressed: readOnly
                            ? null
                            : () => setState(() {
                                _ingredients.removeAt(index);
                                _customized = true;
                                _error = null;
                              }),
                        icon: const Icon(Icons.remove_circle_outline),
                      ).actionableFeedback(),
                    ],
                  ),
                ],
              ),
            ),
            AppSpacing.gapSM,
          ],
          OperationButton(
            icon: Icons.add,
            text: 'ADD INGREDIENT',
            onPressed: readOnly ? null : _addIngredient,
          ),
          AppSpacing.gapMD,
          OperationCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RECIPE TOTAL',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(totalLabel()),
              ],
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          AppSpacing.gapMD,
          Row(
            children: [
              Expanded(
                child: OperationButton(
                  icon: Icons.close,
                  text: 'CANCEL',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OperationButton(
                  icon: Icons.check,
                  text: 'APPLY',
                  onPressed: readOnly ? null : _apply,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _exactQuantity(FoodQuantityDefinition quantity) =>
    '${FoodNutritionFormatter.amount(quantity.value)} '
    '${FoodNutritionFormatter.quantityUnit(quantity.unit)}';

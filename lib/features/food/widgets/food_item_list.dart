import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../food_nutrition_formatter.dart';
import '../models/food_catalog_models.dart';
import '../models/nutrition_models.dart';
import '../models/food_quantity_models.dart';
import '../models/recipe_models_v2.dart';
import '../services/food_recipe_nutrition.dart';
import '../../../core/models/food_item.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/operation_button.dart';
import '../../../core/widgets/operation_card.dart';
import '../../../core/widgets/section_header.dart';
import 'food_thumbnail.dart';
import 'food_supply_v13.dart';

class FoodItemList extends StatelessWidget {
  final List<FoodItem> items;
  final List<FoodCatalogEntry?> catalogSources;
  final List<FoodRecipeDefinition?> recipeSources;
  final List<FoodQuantityUnit> quantityUnits;
  final Function(int) onDelete;
  final Function(int) onTap;
  final void Function(int index, int change) onQuantityChanged;
  final int editableItemCount;
  final IconData actionIcon;
  final String actionText;
  final VoidCallback onAction;
  final bool deferFeedback;
  final IconData? secondaryActionIcon;
  final String? secondaryActionText;
  final VoidCallback? onSecondaryAction;
  final bool showPrimaryAction;
  final List<FoodVisualKey?>? displayVisualKeys;

  const FoodItemList({
    super.key,
    required this.items,
    required this.catalogSources,
    required this.recipeSources,
    required this.quantityUnits,
    required this.onDelete,
    required this.onTap,
    required this.onQuantityChanged,
    required this.editableItemCount,
    required this.actionIcon,
    required this.actionText,
    required this.onAction,
    this.deferFeedback = false,
    this.secondaryActionIcon,
    this.secondaryActionText,
    this.onSecondaryAction,
    this.showPrimaryAction = true,
    this.displayVisualKeys,
  }) : assert(catalogSources.length == items.length),
       assert(recipeSources.length == items.length),
       assert(quantityUnits.length == items.length),
       assert(
         displayVisualKeys == null || displayVisualKeys.length == items.length,
       ),
       assert(
         (secondaryActionIcon == null && secondaryActionText == null) ||
             (secondaryActionIcon != null && secondaryActionText != null),
       );

  @override
  Widget build(BuildContext context) {
    final supply = isFoodSupply(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (supply)
          FoodSupplyStrip('MEAL ITEMS', count: editableItemCount)
        else
          SectionHeader(
            icon: Icons.restaurant_menu,
            title: 'MEAL ITEMS (${items.length})',
          ),
        AppSpacing.gapMD,
        if (secondaryActionText != null) ...[
          OperationButton(
            key: const ValueKey('food-catalog-select'),
            icon: secondaryActionIcon!,
            text: secondaryActionText!,
            onPressed: onSecondaryAction,
          ),
          AppSpacing.gapSM,
        ],
        if (showPrimaryAction) ...[
          OperationButton(
            key: const ValueKey('food-meal-item-action'),
            icon: actionIcon,
            text: actionText,
            deferFeedback: deferFeedback,
            onPressed: onAction,
          ),
          AppSpacing.gapMD,
        ],
        ...List.generate(items.length, (index) {
          final item = items[index];
          final catalog = catalogSources[index];
          final recipe = recipeSources[index];
          final quantityUnit = quantityUnits[index];
          final visualKey = displayVisualKeys?[index] ?? catalog?.visualKey;
          final canAdjustQuantity = index < editableItemCount;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onTap(index),
                child: Padding(
                  padding: EdgeInsets.all(supply ? 8 : 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (supply)
                        FoodSupplyThumbnail(
                          visualKey: visualKey,
                          width: 35,
                          height: 35,
                        )
                      else
                        FoodThumbnail(visualKey: visualKey),
                      AppSpacing.gapSM,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.name,
                                    key: ValueKey('meal-item-name-$index'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (item.hasMeasuredAmount)
                                  Flexible(
                                    fit: FlexFit.loose,
                                    child: Text(
                                      'AMOUNT ${FoodNutritionFormatter.amount(item.amount!)}',
                                      key: ValueKey('meal-item-amount-$index'),
                                      softWrap: true,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  )
                                else ...[
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.remove),
                                    tooltip: 'Decrease quantity',
                                    onPressed:
                                        canAdjustQuantity && item.quantity > 1
                                        ? () => onQuantityChanged(index, -1)
                                        : null,
                                  ).actionableFeedback(),
                                  Text('${item.quantity}'),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.add),
                                    tooltip: 'Increase quantity',
                                    onPressed: canAdjustQuantity
                                        ? () => onQuantityChanged(index, 1)
                                        : null,
                                  ).actionableFeedback(),
                                ],
                              ],
                            ),
                            Text(
                              _metadata(item, catalog, recipe, quantityUnit),
                              key: ValueKey('meal-item-metadata-$index'),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            if (supply) ...[
                              const Divider(
                                height: 9,
                                color: Color(0xffb4a88b),
                              ),
                              FoodSupplyNutritionLine(
                                nutrition: NutritionSnapshot(
                                  calories: item.totalCalories.toDouble(),
                                  protein: item.totalProtein,
                                  fat: item.totalFat,
                                  carbohydrate: item.totalCarbohydrate,
                                ),
                              ),
                            ] else
                              Text(
                                '${FoodNutritionFormatter.calories(item.totalCalories)}kcal'
                                '  P ${FoodNutritionFormatter.macro(item.totalProtein)}g'
                                '  F ${FoodNutritionFormatter.macro(item.totalFat)}g'
                                '  C ${FoodNutritionFormatter.macro(item.totalCarbohydrate)}g',
                                key: ValueKey('meal-item-nutrition-$index'),
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey('meal-item-delete-$index'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.delete_outline,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: () => onDelete(index),
                      ).actionableFeedback(),
                    ],
                  ),
                ),
              ).actionableFeedback(),
            ),
          );
        }),
      ],
    );
    return supply ? content : OperationCard(child: content);
  }

  static String _metadata(
    FoodItem item,
    FoodCatalogEntry? catalog,
    FoodRecipeDefinition? recipe,
    FoodQuantityUnit quantityUnit,
  ) {
    final prefix = catalog == null
        ? recipe == null
              ? null
              : 'RECIPE'
        : FoodNutritionFormatter.category(catalog.category);
    final quantity = recipe == null
        ? _foodQuantity(item, quantityUnit)
        : FoodNutritionFormatter.compactQuantity(
            FoodRecipeNutrition.consumptionQuantity(
              recipe,
              (item.amount ?? item.quantity).toDouble(),
            ),
          );
    return prefix == null ? quantity : '$prefix  $quantity';
  }

  static String _foodQuantity(FoodItem item, FoodQuantityUnit quantityUnit) {
    if (!item.hasMeasuredAmount) return 'AMOUNT ${item.quantity}';
    final unit = FoodNutritionFormatter.quantityUnit(quantityUnit);
    final base = '${FoodNutritionFormatter.amount(item.baseAmount!)}$unit';
    final used = '${FoodNutritionFormatter.amount(item.physicalAmount!)}$unit';
    if (!quantityUnit.isPhysical) return used;
    if ((item.baseAmount! - item.physicalAmount!).abs() < 0.000001) {
      return used;
    }
    return 'Base $base · Used $used';
  }
}

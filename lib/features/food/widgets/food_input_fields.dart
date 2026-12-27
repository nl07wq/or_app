import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'food_supply_v13.dart';
import 'package:flutter/services.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/operation_button.dart';
import '../../../core/widgets/operation_text_field.dart';
import 'food_form_theme.dart';
import 'food_quantity_unit_field.dart';
import '../food_catalog_page.dart';
import '../models/food_catalog_models.dart';
import '../models/food_quantity_models.dart';
import '../services/food_nutrition_recalculation.dart';
import '../../themes/base_camp/base_camp_retro_theme.dart';

class FoodInputFields extends StatelessWidget {
  static const _compactGap = FoodFormMetrics.gap;
  final TextEditingController foodNameController;
  final TextEditingController brandController;
  final TextEditingController barcodeController;
  final TextEditingController packageQuantityController;
  final TextEditingController packageBaseQuantityController;
  final TextEditingController calorieController;
  final TextEditingController proteinController;
  final TextEditingController fatController;
  final TextEditingController carbohydrateController;
  final TextEditingController baseAmountController;
  final TextEditingController amountController;
  final TextEditingController quantityController;
  final TextEditingController foodMemoController;
  final FoodCatalogCategory category;
  final FoodQuantityUnit? packageUnit;
  final FoodQuantityUnit packageBaseUnit;
  final FoodQuantityUnit usageUnit;
  final bool packageUsageSelected;
  final FoodQuantityUnit baseUnit;
  final bool recipeSelected;

  final ValueChanged<String> onChanged;
  final ValueChanged<String> onBaseAmountChanged;
  final ValueChanged<FoodQuantityUnit> onBaseUnitChanged;
  final ValueChanged<FoodCatalogCategory> onCategoryChanged;
  final ValueChanged<String> onPackageQuantityChanged;
  final ValueChanged<FoodQuantityUnit?> onPackageUnitChanged;
  final ValueChanged<String> onPackageBaseQuantityChanged;
  final ValueChanged<FoodQuantityUnit> onPackageBaseUnitChanged;
  final ValueChanged<bool> onPackageUsageChanged;
  final VoidCallback onCaloriesChanged;
  final VoidCallback onProteinChanged;
  final VoidCallback onFatChanged;
  final VoidCallback onCarbohydrateChanged;
  final VoidCallback? onScanBarcode;
  final VoidCallback? onSearchBarcode;
  final bool barcodeScanInProgress;
  final bool barcodeSearchInProgress;
  final VoidCallback? onReadNutrition;
  final bool nutritionCaptureInProgress;
  final VoidCallback? onRecalculateNutrition;
  final String? recalculationBlockReason;
  final FocusNode? calorieFocusNode;
  final FocusNode? proteinFocusNode;
  final FocusNode? fatFocusNode;
  final FocusNode? carbohydrateFocusNode;

  const FoodInputFields({
    super.key,
    required this.foodNameController,
    required this.brandController,
    required this.barcodeController,
    required this.packageQuantityController,
    required this.packageBaseQuantityController,
    required this.calorieController,
    required this.proteinController,
    required this.fatController,
    required this.carbohydrateController,
    required this.baseAmountController,
    required this.amountController,
    required this.quantityController,
    required this.foodMemoController,
    required this.category,
    required this.packageUnit,
    required this.packageBaseUnit,
    required this.usageUnit,
    required this.packageUsageSelected,
    required this.baseUnit,
    this.recipeSelected = false,
    required this.onChanged,
    required this.onBaseAmountChanged,
    required this.onBaseUnitChanged,
    required this.onCategoryChanged,
    required this.onPackageQuantityChanged,
    required this.onPackageUnitChanged,
    required this.onPackageBaseQuantityChanged,
    required this.onPackageBaseUnitChanged,
    required this.onPackageUsageChanged,
    required this.onCaloriesChanged,
    required this.onProteinChanged,
    required this.onFatChanged,
    required this.onCarbohydrateChanged,
    this.calorieFocusNode,
    this.proteinFocusNode,
    this.fatFocusNode,
    this.carbohydrateFocusNode,
    this.onScanBarcode,
    this.onSearchBarcode,
    this.barcodeScanInProgress = false,
    this.barcodeSearchInProgress = false,
    this.onReadNutrition,
    this.nutritionCaptureInProgress = false,
    this.onRecalculateNutrition,
    this.recalculationBlockReason,
  });

  @override
  Widget build(BuildContext context) {
    final baseAmount = _formatAmount(baseAmountController.text);
    final supply = isFoodSupply(context);
    final fields = Column(
      children: [
        if (!supply) ...[
          if (nutritionCaptureInProgress)
            const _NutritionOcrProcessing()
          else
            OperationButton(
              key: const ValueKey('food-entry-ocr'),
              icon: Icons.document_scanner,
              text: 'SCAN NUTRITION LABEL',
              onPressed: onReadNutrition,
            ),

          _compactGap,
        ],

        OperationTextField(
          controller: foodNameController,
          label: 'NAME',
          onChanged: onChanged,
        ),

        _compactGap,

        LayoutBuilder(
          builder: (context, constraints) {
            final brand = OperationTextField(
              controller: brandController,
              label: 'BRAND',
              onChanged: onChanged,
            );
            final categoryField = FoodCategoryDropdown<FoodCatalogCategory>(
              key: ValueKey('food-entry-category-${category.name}'),
              value: category,
              values: FoodCatalogCategory.values,
              labelFor: foodCatalogCategoryLabel,
              onChanged: (value) =>
                  value == null ? null : onCategoryChanged(value),
            );
            if (!supply && constraints.maxWidth < 300) {
              return Column(children: [brand, _compactGap, categoryField]);
            }
            return Row(
              children: [
                Expanded(child: brand),
                FoodFormMetrics.horizontalGap,
                Expanded(child: categoryField),
              ],
            );
          },
        ),

        _compactGap,

        Row(
          children: [
            Expanded(
              child: OperationTextField(
                controller: barcodeController,
                label: 'BARCODE / JAN',
                onChanged: onChanged,
              ),
            ),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              key: const ValueKey('food-entry-barcode-search'),
              onPressed: onSearchBarcode,
              icon: barcodeSearchInProgress
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search, size: 18),
              label: const Text('検索'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(62, 44),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                visualDensity: VisualDensity.compact,
              ),
            ).actionableFeedback(),
            const SizedBox(width: 4),
            if (supply)
              IconButton(
                key: const ValueKey('food-entry-barcode-scan'),
                tooltip: 'SCAN',
                onPressed: onScanBarcode,
                icon: barcodeScanInProgress
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.qr_code_scanner, size: 20),
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                padding: EdgeInsets.zero,
              ).actionableFeedback()
            else
              OutlinedButton.icon(
                key: const ValueKey('food-entry-barcode-scan'),
                onPressed: onScanBarcode,
                icon: const Icon(Icons.qr_code_scanner),
                label: Text(barcodeScanInProgress ? '...' : 'SCAN'),
                style: OutlinedButton.styleFrom(
                  minimumSize: FoodFormMetrics.barcodeButtonSize,
                  padding: FoodFormMetrics.barcodeButtonPadding,
                ),
              ).actionableFeedback(),
          ],
        ),

        _compactGap,

        LayoutBuilder(
          builder: (context, constraints) {
            final quantity = FoodQuantityUnitField<FoodQuantityUnit?>(
              key: const ValueKey('food-entry-package-compound'),
              controller: packageQuantityController,
              group: 'package',
              label: 'PACKAGE QUANTITY',
              quantityKey: const ValueKey('food-entry-package-quantity'),
              unitKey: ValueKey(
                'food-entry-package-unit-${packageUnit?.name ?? 'none'}',
              ),
              value: packageUnit,
              valueLabel: packageUnit == null
                  ? 'NOT SET'
                  : _quantityUnitLabel(packageUnit!),
              fitLabels: foodQuantityUnitDisplayLabels,
              items: [null, ...FoodQuantityUnit.values]
                  .map(
                    (unit) => DropdownMenuItem(
                      value: unit,
                      child: Text(
                        unit == null ? 'NOT SET' : _quantityUnitLabel(unit),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  )
                  .toList(growable: false),
              onUnitChanged: onPackageUnitChanged,
              onQuantityChanged: onPackageQuantityChanged,
            );
            if (recipeSelected) {
              if (constraints.maxWidth < 260) {
                return quantity;
              }
              return quantity;
            }
            final baseQuantity = FoodQuantityUnitField<FoodQuantityUnit>(
              key: const ValueKey('food-entry-base-compound'),
              controller: baseAmountController,
              group: 'base',
              label: 'NUTRITION BASIS',
              quantityKey: const ValueKey('food-entry-base-quantity'),
              unitKey: ValueKey('food-entry-base-unit-${baseUnit.name}'),
              value: baseUnit,
              valueLabel: _quantityUnitLabel(baseUnit),
              fitLabels: foodQuantityUnitDisplayLabels,
              items: FoodQuantityUnit.values
                  .map(
                    (unit) => DropdownMenuItem(
                      value: unit,
                      child: Text(
                        _quantityUnitLabel(unit),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  )
                  .toList(growable: false),
              onUnitChanged: (unit) {
                if (unit != null) onBaseUnitChanged(unit);
              },
              onQuantityChanged: onBaseAmountChanged,
            );
            if (supply &&
                constraints.maxWidth >= 325 &&
                MediaQuery.textScalerOf(context).scale(12) <= 14) {
              return Row(
                children: [
                  Expanded(child: quantity),
                  const SizedBox(width: 8),
                  Expanded(child: baseQuantity),
                ],
              );
            }
            return Column(children: [quantity, _compactGap, baseQuantity]);
          },
        ),

        if (packageUnit != null) ...[
          _compactGap,
          FoodQuantityUnitField<FoodQuantityUnit>(
            key: ValueKey('food-entry-package-edible-${packageBaseUnit.name}'),
            controller: packageBaseQuantityController,
            group: 'package-edible',
            label: 'PACKAGE EDIBLE CONTENT',
            quantityKey: const ValueKey('food-entry-package-edible-quantity'),
            unitKey: ValueKey(
              'food-entry-package-edible-unit-${packageBaseUnit.name}',
            ),
            value: packageBaseUnit,
            valueLabel: _quantityUnitLabel(packageBaseUnit),
            fitLabels: foodQuantityUnitDisplayLabels,
            items: FoodQuantityUnit.values
                .where(
                  (unit) =>
                      unit != FoodQuantityUnit.pack ||
                      baseUnit == FoodQuantityUnit.pack,
                )
                .map(
                  (unit) => DropdownMenuItem(
                    value: unit,
                    child: Text(_quantityUnitLabel(unit)),
                  ),
                )
                .toList(growable: false),
            onUnitChanged: (unit) {
              if (unit != null) onPackageBaseUnitChanged(unit);
            },
            onQuantityChanged: onPackageBaseQuantityChanged,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'ENTER THE EDIBLE BASE AMOUNT IN 1 PACKAGE',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],

        if (!recipeSelected) ...[
          _compactGap,
          DropdownButtonFormField<bool>(
            key: ValueKey(
              'food-entry-usage-unit-${packageUsageSelected ? 'package' : usageUnit.name}',
            ),
            initialValue: packageUsageSelected,
            decoration: const InputDecoration(labelText: 'SELECT UNIT'),
            items: [
              DropdownMenuItem(
                value: false,
                child: Text('BASE · ${_quantityUnitLabel(baseUnit)}'),
              ),
              if (packageUnit != null &&
                  packageBaseQuantityController.text.trim().isNotEmpty &&
                  packageBaseUnit == baseUnit)
                const DropdownMenuItem(value: true, child: Text('PACKAGE')),
            ],
            onChanged: (value) {
              if (value != null) onPackageUsageChanged(value);
            },
          ),
        ],

        _compactGap,

        OperationButton(
          key: const ValueKey('food-entry-recalculate-nutrition'),
          icon: Icons.calculate_outlined,
          text: _recalculationActionLabel(),
          onPressed: recalculationBlockReason == null
              ? onRecalculateNutrition
              : null,
          reportUnavailableTap: recalculationBlockReason != null,
        ),

        const SizedBox(height: AppSpacing.xs),

        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '栄養成分の基準量を設定',
            key: const ValueKey('food-entry-nutrition-basis-helper'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),

        if (_visibleRecalculationBlockReason case final reason?) ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              reason,
              key: const ValueKey('food-entry-recalculation-reason'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],

        _compactGap,

        _FoodNutritionPanel(
          basisLabel: recipeSelected
              ? 'NUTRITION PER SERVING'
              : baseAmount == '—'
              ? 'NUTRITION DATA'
              : 'NUTRITION DATA · $baseAmount${_quantityUnitLabel(baseUnit)}',
          calorieController: calorieController,
          proteinController: proteinController,
          fatController: fatController,
          carbohydrateController: carbohydrateController,
          onCaloriesChanged: (value) {
            onCaloriesChanged();
            onChanged(value);
          },
          onProteinChanged: (value) {
            onProteinChanged();
            onChanged(value);
          },
          onFatChanged: (value) {
            onFatChanged();
            onChanged(value);
          },
          onCarbohydrateChanged: (value) {
            onCarbohydrateChanged();
            onChanged(value);
          },
          calorieFocusNode: calorieFocusNode,
          proteinFocusNode: proteinFocusNode,
          fatFocusNode: fatFocusNode,
          carbohydrateFocusNode: carbohydrateFocusNode,
        ),

        _compactGap,

        LayoutBuilder(
          builder: (context, constraints) {
            final amount = OperationTextField(
              key: const ValueKey('food-amount-input'),
              controller: amountController,
              label: recipeSelected
                  ? 'QUANTITY'
                  : 'AMOUNT (${usageUnit == FoodQuantityUnit.pack ? 'pack' : _quantityUnitLabel(baseUnit)})',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: onChanged,
            );
            final stepper = FoodNumericStepper(
              key: const ValueKey('food-amount-stepper-column'),
              fillParent: true,
              incrementKey: const ValueKey('food-amount-increment'),
              incrementTooltip: 'Increase amount',
              onIncrement: () => _stepAmount(1),
              decrementKey: const ValueKey('food-amount-decrement'),
              decrementTooltip: 'Decrease amount',
              onDecrement: _canDecrement ? () => _stepAmount(-1) : null,
            );
            final memo = OperationTextField(
              controller: foodMemoController,
              label: 'MEMO',
              minLines: 1,
              maxLines: 2,
              onChanged: onChanged,
            );
            if (constraints.maxWidth < 300) {
              return Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: amount),
                        stepper,
                      ],
                    ),
                  ),
                  if (!recipeSelected) ...[
                    _compactGap,
                    OperationTextField(
                      key: const ValueKey('food-quantity-input'),
                      controller: quantityController,
                      label: 'QUANTITY',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: onChanged,
                    ),
                    _totalSummary(
                      amountController.text,
                      quantityController.text,
                      baseUnit,
                      usageUnit,
                      packageUsageSelected,
                      packageBaseQuantityController.text,
                      packageBaseUnit,
                    ),
                  ],
                  _compactGap,
                  memo,
                ],
              );
            }
            if (recipeSelected) {
              return Row(
                children: [
                  Expanded(child: amount),
                  stepper,
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(child: memo),
                ],
              );
            }
            final quantity = OperationTextField(
              key: const ValueKey('food-quantity-input'),
              controller: quantityController,
              label: 'QUANTITY',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: onChanged,
            );
            return Column(
              children: [
                SizedBox(
                  height: 56,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: amount),
                      stepper,
                    ],
                  ),
                ),
                _compactGap,
                quantity,
                _totalSummary(
                  amountController.text,
                  quantityController.text,
                  baseUnit,
                  usageUnit,
                  packageUsageSelected,
                  packageBaseQuantityController.text,
                  packageBaseUnit,
                ),
                _compactGap,
                memo,
              ],
            );
          },
        ),
      ],
    );
    return FoodFormTheme(
      child: supply
          ? Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: supplyPanel,
                border: Border.all(color: supplyBorder),
                borderRadius: BorderRadius.circular(5),
              ),
              child: fields,
            )
          : fields,
    );
  }

  String? get _visibleRecalculationBlockReason =>
      recalculationBlockReason == 'SET PACKAGE QUANTITY AND UNIT'
      ? null
      : recalculationBlockReason == null
      ? null
      : foodManualNutritionValidationMessage(recalculationBlockReason!);

  Widget _totalSummary(
    String amountText,
    String quantityText,
    FoodQuantityUnit baseUnit,
    FoodQuantityUnit selectedUnit,
    bool usePackage,
    String packageBaseText,
    FoodQuantityUnit packageBaseUnit,
  ) {
    final amount = double.tryParse(amountText.trim());
    final quantity = double.tryParse(quantityText.trim());
    final packageBase = double.tryParse(packageBaseText.trim());
    final amountInBase = !usePackage && selectedUnit == baseUnit
        ? amount
        : (usePackage || selectedUnit == FoodQuantityUnit.pack) &&
              packageBase != null &&
              packageBase.isFinite &&
              packageBase > 0 &&
              packageBaseUnit == baseUnit
        ? packageBase * (amount ?? 0)
        : null;
    final total =
        amountInBase == null ||
            quantity == null ||
            !amountInBase.isFinite ||
            !quantity.isFinite ||
            amountInBase <= 0 ||
            quantity <= 0
        ? '—'
        : '${_formatNumber(amountInBase * quantity)}${_quantityUnitLabel(baseUnit)}';
    return Align(
      alignment: Alignment.centerLeft,
      child: Text('TOTAL  $total', key: const ValueKey('food-quantity-total')),
    );
  }

  String _recalculationActionLabel() {
    final value = double.tryParse(baseAmountController.text.trim());
    if (value == null || !value.isFinite || value <= 0) return '栄養を換算';
    return '${_formatNumber(value)}${_quantityUnitLabel(baseUnit)}あたりに換算';
  }

  static String _formatAmount(String source) {
    final value = double.tryParse(source.trim());
    if (value == null || !value.isFinite || value <= 0) return '—';
    return _formatNumber(value);
  }

  static String _formatNumber(double value) {
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  bool get _canDecrement {
    final value = double.tryParse(amountController.text.trim());
    return value != null && value.isFinite && value - 1 > 0;
  }

  void _stepAmount(double delta) {
    final current = double.tryParse(amountController.text.trim());
    if (current == null || !current.isFinite) return;
    final next = current + delta;
    if (next <= 0) return;
    final value = _formatNumber(next);
    amountController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    onChanged(value);
  }
}

class _NutritionOcrProcessing extends StatefulWidget {
  const _NutritionOcrProcessing();

  @override
  State<_NutritionOcrProcessing> createState() =>
      _NutritionOcrProcessingState();
}

class _NutritionOcrProcessingState extends State<_NutritionOcrProcessing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 76,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (_, _) => CustomPaint(
            size: const Size.square(42),
            painter: _NutritionAnalysisPainter(
              progress: _controller.value,
              color: Theme.of(context).colorScheme.primary,
              mutedColor: Theme.of(context).colorScheme.outline,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        const Text('ANALYZING NUTRITION LABEL'),
      ],
    ),
  );
}

class _NutritionAnalysisPainter extends CustomPainter {
  const _NutritionAnalysisPainter({
    required this.progress,
    required this.color,
    required this.mutedColor,
  });

  final double progress;
  final Color color;
  final Color mutedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide * .42;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    paint.color = mutedColor.withValues(alpha: .35);
    canvas.drawCircle(center, outer, paint);
    paint.color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outer),
      progress * math.pi * 2,
      math.pi * .62,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _NutritionAnalysisPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.mutedColor != mutedColor;
}

/// Presentation-only nutrition editor used by FOOD ENTRY. Controllers and
/// validation callbacks remain owned by [FoodInputFields].
class _FoodNutritionPanel extends StatelessWidget {
  const _FoodNutritionPanel({
    required this.basisLabel,
    required this.calorieController,
    required this.proteinController,
    required this.fatController,
    required this.carbohydrateController,
    required this.onCaloriesChanged,
    required this.onProteinChanged,
    required this.onFatChanged,
    required this.onCarbohydrateChanged,
    this.calorieFocusNode,
    this.proteinFocusNode,
    this.fatFocusNode,
    this.carbohydrateFocusNode,
  });

  final String basisLabel;
  final TextEditingController calorieController;
  final TextEditingController proteinController;
  final TextEditingController fatController;
  final TextEditingController carbohydrateController;
  final ValueChanged<String> onCaloriesChanged;
  final ValueChanged<String> onProteinChanged;
  final ValueChanged<String> onFatChanged;
  final ValueChanged<String> onCarbohydrateChanged;
  final FocusNode? calorieFocusNode;
  final FocusNode? proteinFocusNode;
  final FocusNode? fatFocusNode;
  final FocusNode? carbohydrateFocusNode;

  @override
  Widget build(BuildContext context) {
    if (isFoodSupply(context)) {
      return FoodSupplyNutrientGrid(
        key: const ValueKey('food-entry-nutrition-panel'),
        basis: basisLabel,
        fields: [
          FoodSupplyNutrientField(
            label: 'ENERGY',
            unit: 'kcal',
            color: supplyInk,
            controller: calorieController,
            focusNode: calorieFocusNode,
            onChanged: onCaloriesChanged,
          ),
          FoodSupplyNutrientField(
            label: 'PROTEIN',
            unit: 'g',
            color: supplyPfc[0],
            controller: proteinController,
            focusNode: proteinFocusNode,
            onChanged: onProteinChanged,
          ),
          FoodSupplyNutrientField(
            label: 'FAT',
            unit: 'g',
            color: const Color(0xff987b42),
            controller: fatController,
            focusNode: fatFocusNode,
            onChanged: onFatChanged,
          ),
          FoodSupplyNutrientField(
            label: 'CARBS',
            unit: 'g',
            color: const Color(0xff527779),
            controller: carbohydrateController,
            focusNode: carbohydrateFocusNode,
            onChanged: onCarbohydrateChanged,
          ),
        ],
      );
    }
    final classicTerminal = BaseCampRetroTheme.isApplied(Theme.of(context));
    final scheme = Theme.of(context).colorScheme;
    final panelColor = classicTerminal
        ? scheme.surfaceContainer
        : FoodFormMetrics.nutritionSurface;
    final borderColor = classicTerminal
        ? scheme.outline
        : FoodFormMetrics.separator;
    final captionColor = classicTerminal
        ? scheme.onSurfaceVariant
        : FoodFormMetrics.caption;
    final macroColor = classicTerminal ? scheme.onSurface : null;
    return Container(
      key: const ValueKey('food-entry-nutrition-panel'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: panelColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(classicTerminal ? 4 : 14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            basisLabel,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: captionColor,
              letterSpacing: .6,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Theme(
                  // CALORIES deliberately uses the pre-existing PFC value size.
                  data: FoodFormMetrics.numericValueTheme(
                    Theme.of(context),
                    FoodFormMetrics.pfcNumericFontSize,
                  ),
                  child: _NutritionFocusField(
                    focusNode: calorieFocusNode,
                    nextFocusNode: proteinFocusNode,
                    child: OperationTextField(
                      controller: calorieController,
                      label: 'CALORIES',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: false,
                      ),
                      focusNode: calorieFocusNode,
                      onChanged: onCaloriesChanged,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('kcal', style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: borderColor),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = [
                _macroField(
                  context,
                  controller: proteinController,
                  label: 'PROTEIN',
                  color: macroColor ?? FoodFormMetrics.protein,
                  onChanged: onProteinChanged,
                  focusNode: proteinFocusNode,
                  previousFocusNode: calorieFocusNode,
                  nextFocusNode: fatFocusNode,
                ),
                _macroField(
                  context,
                  controller: fatController,
                  label: 'FAT',
                  color: macroColor ?? FoodFormMetrics.fat,
                  onChanged: onFatChanged,
                  focusNode: fatFocusNode,
                  previousFocusNode: proteinFocusNode,
                  nextFocusNode: carbohydrateFocusNode,
                ),
                _macroField(
                  context,
                  controller: carbohydrateController,
                  label: 'CARBOHYDRATE',
                  color: macroColor ?? FoodFormMetrics.carbohydrate,
                  onChanged: onCarbohydrateChanged,
                  focusNode: carbohydrateFocusNode,
                  previousFocusNode: fatFocusNode,
                ),
              ];
              if (constraints.maxWidth >= 250) {
                return Row(
                  children: [
                    for (var index = 0; index < fields.length; index++) ...[
                      Expanded(child: fields[index]),
                      if (index != fields.length - 1)
                        const SizedBox(width: AppSpacing.xs),
                    ],
                  ],
                );
              }
              final width = (constraints.maxWidth - AppSpacing.xs) / 2;
              return Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final field in fields)
                    SizedBox(width: width, child: field),
                ],
              );
            },
          ),
          if (calorieFocusNode != null &&
              proteinFocusNode != null &&
              fatFocusNode != null &&
              carbohydrateFocusNode != null)
            FoodNutritionFocusToolbar(
              nodes: [
                calorieFocusNode!,
                proteinFocusNode!,
                fatFocusNode!,
                carbohydrateFocusNode!,
              ],
            ),
        ],
      ),
    );
  }

  Widget _macroField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required Color color,
    required ValueChanged<String> onChanged,
    FocusNode? focusNode,
    FocusNode? previousFocusNode,
    FocusNode? nextFocusNode,
  }) {
    final theme = FoodFormMetrics.numericValueTheme(
      Theme.of(context),
      // PFC deliberately uses the pre-existing CALORIES value size.
      FoodFormMetrics.caloriesNumericFontSize,
    );
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          labelStyle: theme.inputDecorationTheme.labelStyle?.copyWith(
            color: color,
            fontSize: 9.5,
          ),
          floatingLabelStyle: theme.inputDecorationTheme.floatingLabelStyle
              ?.copyWith(color: color, fontSize: 9.5),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 8,
          ),
        ),
      ),
      child: _NutritionFocusField(
        focusNode: focusNode,
        previousFocusNode: previousFocusNode,
        nextFocusNode: nextFocusNode,
        child: OperationTextField(
          controller: controller,
          label: label,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: false,
          ),
          focusNode: focusNode,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _NutritionFocusField extends StatelessWidget {
  const _NutritionFocusField({
    required this.child,
    this.focusNode,
    this.previousFocusNode,
    this.nextFocusNode,
  });

  final Widget child;
  final FocusNode? focusNode;
  final FocusNode? previousFocusNode;
  final FocusNode? nextFocusNode;

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: (_, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
          nextFocusNode != null) {
        nextFocusNode!.requestFocus();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
          previousFocusNode != null) {
        previousFocusNode!.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}

/// Shared presentation-only numeric field plus a compact vertical stepper.
/// Callers keep ownership of parsing, minimum values, and domain calculations.
class FoodNumericStepperRow extends StatelessWidget {
  const FoodNumericStepperRow({
    super.key,
    required this.inputKey,
    required this.controller,
    required this.label,
    required this.onChanged,
    required this.incrementKey,
    required this.incrementTooltip,
    required this.onIncrement,
    required this.decrementKey,
    required this.decrementTooltip,
    required this.onDecrement,
    this.matchFieldHeight = false,
  });

  final Key inputKey;
  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;
  final Key incrementKey;
  final String incrementTooltip;
  final VoidCallback? onIncrement;
  final Key decrementKey;
  final String decrementTooltip;
  final VoidCallback? onDecrement;
  final bool matchFieldHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final field = OperationTextField(
        key: inputKey,
        controller: controller,
        label: label,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: onChanged,
      );
      final matchedField = matchFieldHeight && constraints.hasBoundedHeight
          ? SizedBox(height: constraints.maxHeight, child: field)
          : field;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: matchedField),
          const SizedBox(width: AppSpacing.xs),
          FoodNumericStepper(
            incrementKey: incrementKey,
            incrementTooltip: incrementTooltip,
            onIncrement: onIncrement,
            decrementKey: decrementKey,
            decrementTooltip: decrementTooltip,
            onDecrement: onDecrement,
          ),
        ],
      );
    },
  );
}

/// Fixed-width middle column shared by compact numeric controls. Its outer
/// height is supplied by the parent row, keeping the arrows visibly within
/// the same bounds as the neighboring field surfaces.
class FoodNumericStepper extends StatelessWidget {
  const FoodNumericStepper({
    super.key,
    this.fillParent = false,
    required this.incrementKey,
    required this.incrementTooltip,
    required this.onIncrement,
    required this.decrementKey,
    required this.decrementTooltip,
    required this.onDecrement,
  });

  static const width = 44.0;

  final bool fillParent;
  final Key incrementKey;
  final String incrementTooltip;
  final VoidCallback? onIncrement;
  final Key decrementKey;
  final String decrementTooltip;
  final VoidCallback? onDecrement;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (fillParent) ...[
          Expanded(
            child: FoodNumericStepButton(
              key: incrementKey,
              fillParent: true,
              icon: Icons.keyboard_arrow_up,
              tooltip: incrementTooltip,
              onPressed: onIncrement,
            ),
          ),
          Expanded(
            child: FoodNumericStepButton(
              key: decrementKey,
              fillParent: true,
              icon: Icons.keyboard_arrow_down,
              tooltip: decrementTooltip,
              onPressed: onDecrement,
            ),
          ),
        ] else ...[
          FoodNumericStepButton(
            key: incrementKey,
            icon: Icons.keyboard_arrow_up,
            tooltip: incrementTooltip,
            onPressed: onIncrement,
          ),
          FoodNumericStepButton(
            key: decrementKey,
            icon: Icons.keyboard_arrow_down,
            tooltip: decrementTooltip,
            onPressed: onDecrement,
          ),
        ],
      ],
    ),
  );
}

class FoodNumericStepButton extends StatelessWidget {
  const FoodNumericStepButton({
    super.key,
    this.fillParent = false,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final bool fillParent;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: FoodNumericStepper.width,
    height: fillParent ? null : 24,
    child: IconButton(
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
    ).actionableFeedback(),
  );
}

String _quantityUnitLabel(FoodQuantityUnit unit) => switch (unit) {
  FoodQuantityUnit.gram => 'g',
  FoodQuantityUnit.milliliter => 'mL',
  FoodQuantityUnit.piece => 'piece',
  FoodQuantityUnit.pack => 'pack',
  FoodQuantityUnit.serving => 'serving',
};

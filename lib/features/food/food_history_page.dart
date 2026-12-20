import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import 'food_nutrition_formatter.dart';
import 'daily_nutrition_analysis_page.dart';
import 'food_edit_page.dart';
import 'meal_analysis_page.dart';
import 'services/food_submit_service.dart';
import 'services/food_history_catalog_registration_store.dart';
import 'services/daily_meal_v2_editor.dart';

import '../../core/models/meal_data.dart';
import '../../core/models/food_item.dart';
import '../../core/repositories/food_repository.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/widgets/confirmed_log_message.dart';

import '../../core/theme/app_spacing.dart';

import '../../core/widgets/history/history_delete_dialog.dart';
import '../../core/widgets/mixed_script_text.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/state/app_initialization_state.dart';
import '../repositories/app_repository_container.dart';
import '../../core/services/device_settings_controller.dart';
import '../operation_date/models/operation_local_date.dart';
import '../operation_date/services/operation_date_service.dart';
import '../themes/base_camp/base_camp_presentation.dart';
import 'food_catalog_page.dart';
import 'models/daily_meal_v2_models.dart';
import 'models/food_catalog_models.dart';
import 'models/food_quantity_models.dart';
import 'models/food_unified_read_model.dart';
import 'models/food_nutrition_aggregate.dart';
import 'models/nutrition_models.dart';
import 'models/recipe_models_v2.dart';
import 'widgets/food_thumbnail.dart';
import 'widgets/food_unified_pickers.dart';
import 'widgets/food_saved_floating_hud.dart';
import 'widgets/food_vfd_back_button.dart';
import 'widgets/food_feature_chrome.dart';
import 'widgets/food_supply_v13.dart';
import 'widgets/nutrition_analysis_visuals.dart';

class FoodHistoryPage extends StatefulWidget {
  const FoodHistoryPage({super.key});

  @override
  State<FoodHistoryPage> createState() => _FoodHistoryPageState();
}

class _FoodHistoryPageState extends State<FoodHistoryPage> {
  String? _selectedDate;
  final Set<FoodRecordIdentity> _expanded = {};
  bool _isLoading = true;
  List<MealData> _records = const [];
  List<DailyMealV2> _v2Records = const [];
  List<FoodUnifiedReadModel> _historyOrder = const [];
  Map<String, FoodCatalogEntry> _catalogEntries = const {};
  Map<String, FoodRecipeDefinition> _recipeEntries = const {};
  Map<String, String> _catalogRegistrationByItem = const {};
  final Set<String> _registrationInProgress = <String>{};
  final Set<String> _registeredHere = <String>{};
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _loadRecords(showLoading: false);
  }

  bool _dateRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dateRequested && BaseCampPresentation.isActive(context)) {
      _dateRequested = true;
      _loadSelectedDate();
    }
  }

  Future<void> _loadSelectedDate() async {
    try {
      final date = await const OperationDateService().current();
      if (mounted && _selectedDate == null) {
        setState(() => _selectedDate = date.value);
      }
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  Future<void> _editWater(DailyMealV2 meal) async {
    final controller = TextEditingController(text: meal.waterMl.toString());
    var saving = false;
    String? error;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('水分記録を編集'),
            content: TextField(
              controller: controller,
              enabled: !saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '水分量 (ml)',
                errorText: error,
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('キャンセル'),
              ),
              TextButton(
                onPressed: saving
                    ? null
                    : () async {
                        final amount = double.tryParse(controller.text.trim());
                        if (amount == null || !amount.isFinite || amount <= 0) {
                          update(() => error = '正の水分量を入力してください。');
                          return;
                        }
                        update(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await FoodSubmitService.updateV2(
                            DailyMealV2(
                              mealId: meal.mealId,
                              recordVersion: meal.recordVersion,
                              localDate: meal.localDate,
                              mealType: meal.mealType,
                              items: meal.items,
                              memo: meal.memo,
                              waterMl: amount,
                              createdAt: meal.createdAt,
                              updatedAt: DateTime.now().toUtc(),
                            ),
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            update(() {
                              saving = false;
                              error = e.toString();
                            });
                          }
                        }
                      },
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    if (mounted) await _loadRecords();
  }

  Future<void> _selectDate() async {
    final current = _selectedDate;
    if (current == null) return;
    final initial = DateTime.parse(current);
    final picked = await (BaseCampPresentation.isActive(context)
        ? showDialog<DateTime>(
            context: context,
            builder: (_) => FoodRecordDatePicker(
              initial: initial,
              first: DateTime(1900),
              last: DateTime(2100),
            ),
          )
        : showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: DateTime(1900),
            lastDate: DateTime(2100),
          ));
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = OperationLocalDate.fromDateTime(picked).value;
        _expanded.clear();
      });
    }
  }

  Widget _fieldRecord(FoodUnifiedReadModel record) {
    final id = record.identity;
    final expanded = _expanded.contains(id);
    final legacy = id.recordKind == FoodRecordKind.legacyV1
        ? _records.where((e) => e.id == id.recordId).firstOrNull
        : null;
    final v2 = id.recordKind == FoodRecordKind.dailyMealV2
        ? _v2Records.where((e) => e.mealId == id.recordId).firstOrNull
        : null;
    final water = record.waterMl;
    String number(double? value) => value == null ? '—' : value.toString();
    final n = record.nutritionAggregate;
    String aggregateLabel(
      FoodNutritionValueAggregate value, {
      bool energy = false,
    }) =>
        '${FoodNutritionFormatter.nutrient(value.knownItemCount == 0 ? null : value.knownTotal, energy: energy)}${value.completeness == FoodNutritionCompleteness.partial ? ' (一部)' : ''}';
    final summary = water != null
        ? '${number(water)} ml'
        : '${aggregateLabel(n.calories, energy: true)} kcal · P ${aggregateLabel(n.protein)} · F ${aggregateLabel(n.fat)} · C ${aggregateLabel(n.carbohydrate)}';
    final readOnly = appInitializationController.value.isReadOnly;
    return Container(
      key: ValueKey(id),
      decoration: BoxDecoration(
        color: supplyPanel,
        border: Border.all(color: supplyBorder),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (expanded) {
                _expanded.remove(id);
              } else {
                _expanded.add(id);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Icon(
                    water != null
                        ? Icons.water_drop_outlined
                        : Icons.restaurant_outlined,
                    color: water != null
                        ? const Color(0xff78918b)
                        : supplyActive,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          water != null
                              ? 'WATER'
                              : analysisMealTypeLabel(record.mealType),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: supplyHeader,
                          ),
                        ),
                        Text(
                          record.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          summary,
                          style: const TextStyle(
                            fontSize: 12,
                            color: supplyMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: supplyHeader,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1, color: supplyBorder),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in record.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FoodThumbnail(
                            visualKey: _catalogEntries[item.catalogReferenceId]
                                ?.visualKey,
                            baseCampArtwork: true,
                            size: 35,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              [
                                item.displayName,
                                if (item.quantityLabel.isNotEmpty)
                                  item.quantityLabel,
                                FoodNutritionFormatter.nutrition(
                                  item.nutrition,
                                ),
                              ].join(' · '),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (legacy != null)
                    for (var i = 0; i < legacy.items.length; i++)
                      _catalogAction(
                        context,
                        FoodHistoryCatalogRegistrationStore.legacyItemKey(
                          legacy.id,
                          i,
                        ),
                        onPressed: () => _addLegacyItemToCatalog(
                          legacy.items[i],
                          FoodHistoryCatalogRegistrationStore.legacyItemKey(
                            legacy.id,
                            i,
                          ),
                        ),
                      ),
                  if (v2 != null)
                    for (final item in v2.items)
                      _catalogAction(
                        context,
                        FoodHistoryCatalogRegistrationStore.v2ItemKey(
                          v2.mealId,
                          item.mealItemId,
                        ),
                        hasMaster: _hasActiveMasterReference(item),
                        onPressed: () => _addV2ItemToCatalog(v2.mealId, item),
                      ),
                  if (record.memo case final memo?) Text(memo),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (water == null)
                        OutlinedButton.icon(
                          key: ValueKey(
                            'base-camp-meal-analysis-${id.recordId}',
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: supplyActive,
                            foregroundColor: supplyLight,
                            side: const BorderSide(color: supplyActive),
                          ),
                          onPressed: () => _openAnalysis(
                            record: record,
                            canEdit:
                                !readOnly &&
                                (legacy != null ||
                                    (v2 != null &&
                                        DailyMealV2Editor.canEdit(v2))),
                            onEdit: (context) async {
                              final updated = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => legacy != null
                                      ? FoodEditPage(
                                          meal: legacy,
                                          returnAfterSave: true,
                                        )
                                      : DailyMealV2EditPage(meal: v2!),
                                ),
                              );
                              return updated == true;
                            },
                            onDelete: (context) => legacy != null
                                ? _deleteRecord(legacy)
                                : _deleteV2Record(v2!),
                          ),
                          icon: const Icon(Icons.insights_outlined),
                          label: const Text('MEAL ANALYSIS'),
                        ),
                      OutlinedButton.icon(
                        onPressed:
                            readOnly ||
                                (legacy == null &&
                                    (v2 == null ||
                                        (water == null &&
                                            !DailyMealV2Editor.canEdit(v2))))
                            ? null
                            : () async {
                                if (v2 != null && water != null) {
                                  await _editWater(v2);
                                  return;
                                }
                                final updated = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => legacy != null
                                        ? FoodEditPage(
                                            meal: legacy,
                                            returnAfterSave: true,
                                          )
                                        : DailyMealV2EditPage(meal: v2!),
                                  ),
                                );
                                if (updated == true) await _loadRecords();
                              },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('編集'),
                      ),
                      OutlinedButton.icon(
                        onPressed: readOnly || (legacy == null && v2 == null)
                            ? null
                            : () => legacy != null
                                  ? _deleteRecord(legacy)
                                  : _deleteV2Record(v2!),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('削除'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFieldSupply() {
    final records = _historyOrder
        .where((e) => e.localDate == _selectedDate)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _selectDate,
          style: OutlinedButton.styleFrom(
            backgroundColor: supplyHeader,
            foregroundColor: supplyLight,
            side: const BorderSide(color: supplyHeader),
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(_selectedDate ?? '対象日'),
        ),
        if (!_isLoading && _loadError == null && records.isNotEmpty &&
            _selectedDate != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              key: const ValueKey('base-camp-daily-nutrition-analysis'),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xff355d54),
                foregroundColor: const Color(0xfff5f0df),
                side: const BorderSide(color: Color(0xff355d54)),
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => _openDailyNutritionAnalysis(_selectedDate!),
              icon: const Icon(Icons.insights_outlined),
              label: const Text('NUTRITION ANALYSIS'),
            ),
          ),
        const SizedBox(height: 12),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('記録を読み込めませんでした。'),
                      Text(_loadError.toString()),
                      TextButton(
                        onPressed: _loadRecords,
                        child: const Text('再試行'),
                      ),
                    ],
                  ),
                )
              : records.isEmpty
              ? const Center(child: Text('この日の記録はありません。'))
              : ListView.separated(
                  itemCount: records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) => _fieldRecord(records[index]),
                ),
        ),
      ],
    );
  }

  Future<void> _loadRecords({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    List<MealData>? loadedRecords;
    Object? loadError;
    try {
      loadedRecords = (await FoodRepository.getAll()).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      final v2Records = AppRepositoryRegistry.hasContainer
          ? await AppRepositoryRegistry.container.dailyMealsV2.findAll()
          : const <DailyMealV2>[];
      _v2Records = v2Records.reversed.toList(growable: false);
      if (AppRepositoryRegistry.hasContainer) {
        final registrations =
            await FoodHistoryCatalogRegistrationStore.readAll();
        _catalogRegistrationByItem = registrations;
        _historyOrder = await AppRepositoryRegistry.container.foodMixedRead
            .readHistory();
        final referenceIds =
            v2Records
                .expand((meal) => meal.items)
                .map((item) => item.foodReferenceId)
                .whereType<String>()
                .toSet()
              ..addAll(registrations.values);
        final catalog = await Future.wait(
          referenceIds.map(
            AppRepositoryRegistry.container.foodCatalog.readById,
          ),
        );
        _catalogEntries = {
          for (final entry in catalog.whereType<FoodCatalogEntry>())
            entry.foodId: entry,
        };
        final recipeReferenceIds = v2Records
            .expand((meal) => meal.items)
            .map((item) => item.recipeReferenceId)
            .whereType<String>()
            .toSet();
        final recipes = await Future.wait(
          recipeReferenceIds.map(
            AppRepositoryRegistry.container.foodRecipes.readById,
          ),
        );
        _recipeEntries = {
          for (final recipe in recipes.whereType<FoodRecipeDefinition>())
            recipe.recipeId: recipe,
        };
      } else {
        _historyOrder = const [];
        _catalogEntries = const {};
        _recipeEntries = const {};
        _catalogRegistrationByItem = const {};
      }
    } catch (error) {
      loadError = error;
    } finally {
      if (mounted) {
        setState(() {
          if (loadError == null) {
            _records = List.unmodifiable(loadedRecords!);
          }
          _loadError = loadError;
          _isLoading = false;
        });
      }
    }
  }

  Future<bool> _deleteRecord(MealData data) async {
    final result = await showHistoryDeleteDialog(
      context,
      title: data.isWaterEntry ? '水分記録' : '食事記録',
    );

    if (!result) return false;

    try {
      await FoodSubmitService.delete(data);
    } on ConfirmedDailyLogException catch (error) {
      if (mounted) showConfirmedLogMessage(context, error);
      return false;
    }

    await _loadRecords();
    return true;
  }

  Future<bool> _deleteV2Record(DailyMealV2 meal) async {
    final confirmed = await showHistoryDeleteDialog(context, title: '食事記録');
    if (!confirmed) return false;
    try {
      await FoodSubmitService.deleteV2(meal);
    } on ConfirmedDailyLogException catch (error) {
      if (mounted) showConfirmedLogMessage(context, error);
      return false;
    } catch (_) {
      if (mounted) {
        FoodSavedFloatingHud.showFor(
          context,
          label: 'MEAL DELETE',
          failed: true,
          detail: 'MEAL DELETE FAILED',
        );
      }
      return false;
    }
    await _loadRecords();
    return true;
  }

  FoodUnifiedReadModel? _analysisRecord(FoodRecordIdentity identity) {
    for (final value in _historyOrder) {
      if (value.identity == identity) return value;
    }
    return null;
  }

  Future<void> _openAnalysis({
    required FoodUnifiedReadModel record,
    required Future<bool> Function(BuildContext context) onEdit,
    required Future<bool> Function(BuildContext context) onDelete,
    bool canEdit = true,
  }) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MealAnalysisPage(
          record: record,
          onEdit: onEdit,
          onDelete: onDelete,
          canEdit: canEdit,
        ),
      ),
    );
    if (changed == true) await _loadRecords();
  }

  Future<void> _openDailyNutritionAnalysis(String operationDate) async {
    final records = _historyOrder
        .where((record) => record.localDate == operationDate)
        .toList(growable: false);
    if (records.isEmpty) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => DailyNutritionAnalysisPage(
          operationDate: operationDate,
          records: records,
        ),
      ),
    );
  }

  Widget _buildMealCard(BuildContext context, MealData meal) {
    final record = _analysisRecord(
      FoodRecordIdentity(FoodRecordKind.legacyV1, meal.id),
    );
    return InkWell(
      key: ValueKey('open-meal-analysis-v1-${meal.id}'),
      onTap: meal.isWaterEntry || record == null
          ? null
          : () => _openAnalysis(
              record: record,
              onEdit: (context) async =>
                  (await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          FoodEditPage(meal: meal, returnAfterSave: true),
                    ),
                  )) ==
                  true,
              onDelete: (context) => _deleteRecord(meal),
            ),
      child: OperationCard(
        key: ValueKey('food-history-v1-${meal.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    meal.date,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: ValueKey('edit-v1-meal-${meal.id}'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: appInitializationController.value.isReadOnly
                      ? null
                      : () async {
                          final updated = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FoodEditPage(meal: meal),
                            ),
                          );

                          if (updated == true) {
                            await _loadRecords();
                          }
                        },
                ).actionableFeedback(),
                IconButton(
                  key: ValueKey('delete-v1-meal-${meal.id}'),
                  icon: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: appInitializationController.value.isReadOnly
                      ? null
                      : () => _deleteRecord(meal),
                ).actionableFeedback(),
              ],
            ),
            SectionHeader(
              icon: meal.isWaterEntry
                  ? Icons.water_drop_outlined
                  : Icons.restaurant,
              title: meal.isWaterEntry
                  ? 'Water'
                  : analysisMealTypeLabel(meal.mealType),
            ),
            AppSpacing.gapMD,
            if (meal.isWaterEntry)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.water_drop_outlined),
                title: Text('${meal.waterMl!.toStringAsFixed(0)} ml'),
              )
            else
              ...meal.items.asMap().entries.map((entry) {
                final index = entry.key;
                final item = entry.value;
                final registrationKey =
                    FoodHistoryCatalogRegistrationStore.legacyItemKey(
                      meal.id,
                      index,
                    );
                return Column(
                  children: [
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const FoodThumbnail(visualKey: null),
                      title: MixedScriptText(
                        item.hasMeasuredAmount
                            ? item.amountMode == FoodAmountMode.baseMultiplier
                                  ? '${item.name}  AMOUNT '
                                        '${FoodNutritionFormatter.amount(item.amount!)}'
                                        ' (${FoodNutritionFormatter.amount(item.physicalAmount!)}'
                                        '${item.baseUnit!.label})'
                                  : '${item.name}  '
                                        '${FoodNutritionFormatter.amount(item.amount!)}'
                                        '${item.baseUnit!.label}'
                            : item.quantity > 1
                            ? '${item.name} ×${item.quantity}'
                            : item.name,
                      ),
                      subtitle: MixedScriptText(
                        "${FoodNutritionFormatter.nutrient(item.totalCalories, energy: true)} kcal"
                        "  P ${FoodNutritionFormatter.nutrient(item.totalProtein, energy: false)}"
                        "  F ${FoodNutritionFormatter.nutrient(item.totalFat, energy: false)}"
                        "  C ${FoodNutritionFormatter.nutrient(item.totalCarbohydrate, energy: false)}",
                      ),
                    ),
                    _catalogAction(
                      context,
                      registrationKey,
                      onPressed: () =>
                          _addLegacyItemToCatalog(item, registrationKey),
                    ),
                  ],
                );
              }),
            if (meal.memo.isNotEmpty) ...[
              AppSpacing.gapMD,
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.note_outlined),
                title: MixedScriptText(meal.memo),
              ),
            ],
          ],
        ),
      ),
    ).actionableFeedback();
  }

  Future<void> _addLegacyItemToCatalog(
    FoodItem item,
    String registrationKey,
  ) async {
    if (!AppRepositoryRegistry.hasContainer ||
        _hasActiveCatalogRegistration(registrationKey) ||
        !_registrationInProgress.add(registrationKey)) {
      return;
    }
    setState(() {});
    try {
      final saved = await Navigator.push<FoodCatalogEntry>(
        context,
        MaterialPageRoute(
          builder: (_) => FoodCatalogEditorPage(
            repository: AppRepositoryRegistry.container.foodCatalog,
            draft: FoodCatalogDraft(
              name: item.name,
              baseQuantity: FoodQuantityDefinition(
                value: item.baseAmount ?? 1,
                unit: item.baseUnit == FoodBaseUnit.ml
                    ? FoodQuantityUnit.milliliter
                    : item.baseUnit == FoodBaseUnit.g
                    ? FoodQuantityUnit.gram
                    : FoodQuantityUnit.serving,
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
      if (saved != null) {
        await FoodHistoryCatalogRegistrationStore.link(
          recordItemKey: registrationKey,
          catalogId: saved.foodId,
        );
        if (mounted) {
          _registeredHere.add(registrationKey);
          await _loadRecords(showLoading: false);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _registrationInProgress.remove(registrationKey));
      }
    }
  }

  Widget _buildV2MealCard(DailyMealV2 meal) {
    final record = _analysisRecord(
      FoodRecordIdentity(FoodRecordKind.dailyMealV2, meal.mealId),
    );
    final canEdit = DailyMealV2Editor.canEdit(meal);
    return InkWell(
      key: ValueKey('open-meal-analysis-v2-${meal.mealId}'),
      onTap: record == null
          ? null
          : () => _openAnalysis(
              record: record,
              onEdit: (context) async =>
                  (await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DailyMealV2EditPage(meal: meal),
                    ),
                  )) ==
                  true,
              onDelete: (context) => _deleteV2Record(meal),
              canEdit: canEdit,
            ),
      child: OperationCard(
        key: ValueKey('food-history-v2-${meal.mealId}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    meal.localDate,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: ValueKey('edit-v2-meal-${meal.mealId}'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed:
                      appInitializationController.value.isReadOnly || !canEdit
                      ? null
                      : () async {
                          final updated = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DailyMealV2EditPage(meal: meal),
                            ),
                          );
                          if (updated == true) await _loadRecords();
                        },
                ).actionableFeedback(),
                IconButton(
                  key: ValueKey('delete-v2-meal-${meal.mealId}'),
                  icon: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: appInitializationController.value.isReadOnly
                      ? null
                      : () => _deleteV2Record(meal),
                ).actionableFeedback(),
              ],
            ),
            AppSpacing.gapSM,
            SectionHeader(
              icon: Icons.restaurant,
              title: analysisMealTypeLabel(meal.mealType.stableId),
            ),
            AppSpacing.gapSM,
            for (final item in meal.items) ...[
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: FoodThumbnail(
                  visualKey: item.foodReferenceId == null
                      ? null
                      : _catalogEntries[item.foodReferenceId!]?.visualKey,
                ),
                title: MixedScriptText(item.nameSnapshot),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MixedScriptText(
                      [
                        if (item.category != null)
                          foodCatalogCategoryLabel(item.category!),
                        FoodNutritionFormatter.compactQuantity(item.quantity),
                      ].join('  '),
                    ),
                    MixedScriptText(
                      FoodNutritionFormatter.compactNutrition(
                        item.nutritionConsumed,
                      ),
                    ),
                  ],
                ),
                isThreeLine: true,
              ),
              _catalogAction(
                context,
                FoodHistoryCatalogRegistrationStore.v2ItemKey(
                  meal.mealId,
                  item.mealItemId,
                ),
                hasMaster: _hasActiveMasterReference(item),
                onPressed: () => _addV2ItemToCatalog(meal.mealId, item),
              ),
            ],
          ],
        ),
      ),
    ).actionableFeedback();
  }

  Widget _catalogAction(
    BuildContext context,
    String registrationKey, {
    bool hasMaster = false,
    required VoidCallback onPressed,
  }) {
    final baseCamp = BaseCampPresentation.isActive(context);
    final linked = _hasActiveCatalogRegistration(registrationKey);
    final justRegistered =
        baseCamp && linked && _registeredHere.contains(registrationKey);
    if (appInitializationController.value.isReadOnly ||
        hasMaster ||
        linked && !justRegistered) {
      return const SizedBox.shrink();
    }
    final pending = _registrationInProgress.contains(registrationKey);
    if (!baseCamp) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: pending ? null : onPressed,
          icon: const Icon(Icons.add_business),
          label: const Text('ADD TO FOOD DATABASE'),
        ).actionableFeedback(),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ValueListenableBuilder(
          valueListenable: DeviceSettingsController.instance,
          builder: (context, settings, _) {
            final inverted = settings.baseCampLcdNegative;
            final ink = inverted || justRegistered
                ? const Color(0xffd0e4ba)
                : const Color(0xfff0f4df);
            final background = justRegistered
                ? (inverted ? const Color(0xff35492b) : const Color(0xff425638))
                : (inverted
                      ? const Color(0xff202b1b)
                      : const Color(0xff5b6d4a));
            final border = inverted
                ? const Color(0xff80956c)
                : const Color(0xff344729);
            final label = justRegistered
                ? 'REGISTERED'
                : 'ADD TO FOOD DATABASE';
            return OutlinedButton.icon(
              key: ValueKey('food-catalog-registration-$registrationKey'),
              onPressed: pending || justRegistered ? null : onPressed,
              icon: Icon(justRegistered ? Icons.check : Icons.add, size: 16),
              label: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  height: 1.45,
                  color: ink,
                ),
              ),
              style: ButtonStyle(
                minimumSize: const WidgetStatePropertyAll(Size(208, 44)),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                foregroundColor: WidgetStatePropertyAll(ink),
                iconColor: WidgetStatePropertyAll(ink),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.pressed)
                      ? Color.lerp(background, Colors.black, .18)
                      : background,
                ),
                side: WidgetStatePropertyAll(
                  BorderSide(color: border, width: 1.5),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ).actionableFeedback();
          },
        ),
      ),
    );
  }

  bool _hasActiveMasterReference(DailyMealItemSnapshot item) {
    final foodReferenceId = item.foodReferenceId;
    if (foodReferenceId != null) {
      final entry = _catalogEntries[foodReferenceId];
      return entry != null && !entry.isArchived;
    }
    final recipeReferenceId = item.recipeReferenceId;
    if (recipeReferenceId != null) {
      final recipe = _recipeEntries[recipeReferenceId];
      return recipe != null && !recipe.isArchived;
    }
    return false;
  }

  bool _hasActiveCatalogRegistration(String recordItemKey) {
    final catalogId = _catalogRegistrationByItem[recordItemKey];
    if (catalogId == null) return false;
    final entry = _catalogEntries[catalogId];
    return entry != null && !entry.isArchived;
  }

  Future<void> _addV2ItemToCatalog(
    String mealId,
    DailyMealItemSnapshot item,
  ) async {
    if (!AppRepositoryRegistry.hasContainer) return;
    final registrationKey = FoodHistoryCatalogRegistrationStore.v2ItemKey(
      mealId,
      item.mealItemId,
    );
    if (_hasActiveCatalogRegistration(registrationKey) ||
        !_registrationInProgress.add(registrationKey)) {
      return;
    }
    setState(() {});
    try {
      final saved = await Navigator.push<FoodCatalogEntry>(
        context,
        MaterialPageRoute(
          builder: (_) => FoodCatalogEditorPage(
            repository: AppRepositoryRegistry.container.foodCatalog,
            draft: FoodCatalogDraft(
              name: item.nameSnapshot,
              category: item.category ?? FoodCatalogCategory.preparedFood,
              baseQuantity: item.quantity,
              nutrition: item.nutritionPerBase,
              memo: item.memo,
            ),
          ),
        ),
      );
      if (saved != null) {
        await FoodHistoryCatalogRegistrationStore.link(
          recordItemKey: registrationKey,
          catalogId: saved.foodId,
        );
        if (mounted) {
          _registeredHere.add(registrationKey);
          await _loadRecords(showLoading: false);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _registrationInProgress.remove(registrationKey));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (BaseCampPresentation.isActive(context)) {
      return Theme(
        data: foodSupplyTheme(Theme.of(context)),
        child: Scaffold(
          backgroundColor: supplyBackground,
          appBar: AppBar(
            backgroundColor: supplyHeader,
            foregroundColor: supplyLight,
            title: const Text('FOOD RECORD'),
            centerTitle: true,
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _buildFieldSupply(),
            ),
          ),
        ),
      );
    }
    return FoodFeatureScaffold(
      appBar: foodFeatureAppBar(
        title: 'FOOD RECORD',
        saveFeedback: true,
        leading: Navigator.canPop(context)
            ? (PresentationCapabilities.staticAppBarOf(context)
                  ? const ClassicBackButton()
                  : const FoodVfdBackButton())
            : null,
      ),
      body: Padding(padding: AppSpacing.cardPadding, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final loadError = _loadError;
    if (loadError != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Unable to load food records.',
                textAlign: TextAlign.center,
              ),
              AppSpacing.gapMD,
              Text(
                loadError.toString(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              AppSpacing.gapMD,
              OperationButton(
                icon: Icons.refresh,
                text: 'RETRY',
                onPressed: _loadRecords,
              ),
            ],
          ),
        ),
      );
    }
    if (_records.isEmpty && _v2Records.isEmpty) {
      return const Center(child: Text('No meal records.'));
    }

    final legacyById = {for (final meal in _records) meal.id: meal};
    final v2ById = {for (final meal in _v2Records) meal.mealId: meal};
    final groupedCards = <String, List<Widget>>{};
    for (final record in _historyOrder) {
      final card = switch (record.identity.recordKind) {
        FoodRecordKind.legacyV1 =>
          legacyById[record.identity.recordId] == null
              ? null
              : _buildMealCard(context, legacyById[record.identity.recordId]!),
        FoodRecordKind.dailyMealV2 =>
          v2ById[record.identity.recordId] == null
              ? null
              : _buildV2MealCard(v2ById[record.identity.recordId]!),
      };
      if (card != null) {
        groupedCards.putIfAbsent(record.localDate, () => []).add(card);
      }
    }
    if (groupedCards.isEmpty) {
      for (final meal in _records) {
        groupedCards
            .putIfAbsent(meal.date.substring(0, 10), () => [])
            .add(_buildMealCard(context, meal));
      }
    }
    final sections = [
      for (final group in groupedCards.entries)
        Column(
          key: ValueKey('food-history-date-${group.key}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              key: ValueKey('open-daily-nutrition-analysis-${group.key}'),
              onTap: () => _openDailyNutritionAnalysis(group.key),
              child: Row(
                children: [
                  Expanded(
                    child: SectionHeader(
                      icon: Icons.calendar_today,
                      title: group.key,
                    ),
                  ),
                  const Icon(Icons.insights_outlined),
                ],
              ),
            ).actionableFeedback(),
            AppSpacing.gapMD,
            for (var index = 0; index < group.value.length; index++) ...[
              group.value[index],
              if (index < group.value.length - 1) AppSpacing.gapMD,
            ],
          ],
        ),
    ];
    return ListView.separated(
      itemCount: sections.length,
      separatorBuilder: (_, _) => AppSpacing.gapXL,
      itemBuilder: (context, index) => sections[index],
    );
  }
}

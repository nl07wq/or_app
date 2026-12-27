import 'package:or_app/features/coffee/coffee_lab.dart';
import 'package:flutter/material.dart';

import '../themes/base_camp/widgets/base_camp_save_terminal.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/models/meal_data.dart';
import '../../core/navigation/app_routes.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/widgets/confirmed_log_message.dart';
import '../operation_date/services/operation_date_service.dart';
import '../themes/base_camp/base_camp_presentation.dart';

import 'services/food_submit_service.dart';
import '../repositories/app_repository_container.dart';
import 'models/food_catalog_models.dart';
import 'models/recipe_models_v2.dart';
import 'models/food_quantity_models.dart';
import 'models/food_entry_sources.dart';
import 'repository/food_meal_id_generator.dart';
import 'models/food_summary_state.dart';
import 'services/food_catalog_meal_mapper.dart';

import 'widgets/food_input_form.dart';
import 'widgets/food_saved_floating_hud.dart';
import 'widgets/food_summary_card.dart';
import 'widgets/food_vfd_back_button.dart';
import 'widgets/food_vfd_scale_display_title.dart';
import 'widgets/food_feature_chrome.dart';
import 'widgets/food_supply_v13.dart';

class FoodEntryPage extends StatefulWidget {
  final OperationDateService operationDateService;

  const FoodEntryPage({
    super.key,
    this.operationDateService = const OperationDateService(),
  });

  @override
  State<FoodEntryPage> createState() => _FoodEntryPageState();
}

class _FoodEntryPageState extends State<FoodEntryPage> {
  String? _localDate;
  Object? _dateLoadError;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    loadRecords();
  }

  Future<void> loadRecords() async {
    try {
      final localDate = (await widget.operationDateService.current()).value;
      _localDate = localDate;
      await refreshFoodSummary(localDate: localDate);
      _dateLoadError = null;
    } catch (error) {
      _dateLoadError = error;
    }

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<bool> save(MealData data) async {
    final localDate = _localDate == null ? null : data.date;
    if (localDate == null) return false;
    final save = BaseCampSaveOperation.begin(context, BaseCampSaveModule.food);
    try {
      await FoodSubmitService.save(data, operationLocalDate: localDate);
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (mounted) showConfirmedLogMessage(context, error);
      return false;
    } catch (_) {
      save?.fail();
      if (mounted) {
        FoodSavedFloatingHud.showFor(
          context,
          label: data.isWaterEntry ? 'WATER' : 'MEAL',
          failed: true,
          detail: data.isWaterEntry ? 'WATER SAVE FAILED' : 'MEALの保存に失敗しました',
        );
      }
      return false;
    }

    if (!mounted) return true;

    save?.complete();
    if (save == null) {
      FoodSavedFloatingHud.showFor(
        context,
        label: data.isWaterEntry ? 'WATER' : 'MEAL',
      );
    }

    _returnToFood();
    return true;
  }

  Future<bool> saveWithCatalog(
    MealData data,
    List<FoodCatalogEntry?> catalogSources,
    List<FoodRecipeDefinition?> recipeSources,
    List<FoodQuantityUnit> quantityUnits,
  ) async {
    final localDate = _localDate == null ? null : data.date;
    if (localDate == null || catalogSources.length != data.items.length) {
      return false;
    }
    final save = BaseCampSaveOperation.begin(context, BaseCampSaveModule.food);
    try {
      await DailyLogMutationGuard.assertDateMutable(DateTime.parse(localDate));
      final timestamp = DateTime.now().toUtc();
      final idGenerator = FoodMealIdGenerator();
      await AppRepositoryRegistry.container.dailyMealsV2.create(
        FoodCatalogMealMapper.map(
          meal: data,
          catalogSources: catalogSources,
          recipeSources: recipeSources,
          quantityUnits: quantityUnits,
          localDate: localDate,
          timestamp: timestamp,
          idGenerator: idGenerator,
        ),
      );
      await refreshFoodSummary(localDate: localDate);
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (mounted) showConfirmedLogMessage(context, error);
      return false;
    } catch (_) {
      save?.fail();
      if (mounted) {
        FoodSavedFloatingHud.showFor(context, label: 'MEAL', failed: true);
      }
      return false;
    }
    if (!mounted) return true;
    save?.complete();
    if (save == null) FoodSavedFloatingHud.show(context);
    _returnToFood();
    return true;
  }

  Future<bool> saveWithSources(MealData data, FoodEntrySources sources) async {
    final localDate = _localDate == null ? null : data.date;
    if (localDate == null ||
        sources.catalogSources.length != data.items.length) {
      return false;
    }
    final save = BaseCampSaveOperation.begin(context, BaseCampSaveModule.food);
    try {
      await DailyLogMutationGuard.assertDateMutable(DateTime.parse(localDate));
      final timestamp = DateTime.now().toUtc();
      await AppRepositoryRegistry.container.dailyMealsV2.create(
        FoodCatalogMealMapper.map(
          meal: data,
          catalogSources: sources.catalogSources,
          recipeSources: sources.recipeSources,
          recipeInstanceSnapshots: sources.recipeInstanceSnapshots,
          quantityUnits: sources.quantityUnits,
          usageSetAmounts: sources.usageSetAmounts,
          usageSetQuantities: sources.usageSetQuantities,
          usageSetUnits: sources.usageSetUnits,
          usageSetUsesPackage: sources.usageSetUsesPackage,
          packageBaseQuantities: sources.packageBaseQuantities,
          quantitySemantics: sources.quantitySemantics,
          localDate: localDate,
          timestamp: timestamp,
          idGenerator: FoodMealIdGenerator(),
        ),
      );
      await refreshFoodSummary(localDate: localDate);
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (mounted) showConfirmedLogMessage(context, error);
      return false;
    } catch (_) {
      save?.fail();
      if (mounted) {
        FoodSavedFloatingHud.showFor(context, label: 'MEAL', failed: true);
      }
      return false;
    }
    if (!mounted) return true;
    save?.complete();
    if (save == null) FoodSavedFloatingHud.show(context);
    _returnToFood();
    return true;
  }

  void _returnToFood() {
    // A focused DOM input can retain the mobile browser's reduced visual
    // viewport while this route is removed. Clear it before the cascading pop
    // so FOOD receives fresh viewport metrics immediately on return.
    FocusScope.of(context).unfocus();
    Navigator.popUntil(context, ModalRoute.withName(AppRoutes.food));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) FocusScope.of(context).unfocus();
      },
      child: FoodFeatureScaffold(
        supply: true,
        appBar:
            foodSupplyAppBar(
              context,
              title: 'FOOD ENTRY',
              subtitle: 'FIELD SUPPLY / 01',
              titleWrapper: (heading) =>
                  coffeeToolbarTitle(
                    context,
                    baseCampSaveTitle(
                      context,
                      BaseCampSaveModule.food,
                      heading,
                    ),
                  ) ??
                  heading,
            ) ??
            foodFeatureAppBar(
              title: 'FOOD ENTRY',
              leading: Navigator.canPop(context)
                  ? (PresentationCapabilities.staticAppBarOf(context)
                        ? const ClassicBackButton()
                        : const FoodVfdBackButton())
                  : null,
              mode: FoodVfdScaleDisplayMode.entry,
            ),
        body: _localDate == null && _dateLoadError == null
            ? const Center(child: CircularProgressIndicator())
            : _dateLoadError != null
            ? const Center(child: Text('Operation Dateを取得できませんでした。'))
            : Padding(
                padding: EdgeInsets.all(
                  BaseCampPresentation.isActive(context) ? 12 : 16,
                ),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Column(
                    children: [
                      FoodInputForm(
                        initialDate: _localDate,
                        onSave: save,
                        onSaveWithCatalog: saveWithCatalog,
                        onSaveWithSources: saveWithSources,
                        scrollController: _scrollController,
                      ),
                      const SizedBox(height: 20),
                      ValueListenableBuilder(
                        valueListenable: foodSummaryNotifier,
                        builder: (context, summary, _) => summary == null
                            ? const SizedBox.shrink()
                            : FoodSummaryCard(summary: summary),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

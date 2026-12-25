import 'package:flutter/material.dart';

import '../themes/base_camp/widgets/base_camp_save_terminal.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/models/meal_data.dart';
import '../../core/navigation/app_routes.dart';
import '../../core/services/daily_log_mutation_guard.dart';
import '../../core/widgets/confirmed_log_message.dart';

import 'services/food_submit_service.dart';
import 'services/daily_meal_v2_editor.dart';
import 'models/daily_meal_v2_models.dart';
import 'models/food_catalog_models.dart';
import 'models/food_entry_sources.dart';
import 'widgets/food_input_form.dart';
import 'widgets/food_saved_floating_hud.dart';
import 'widgets/food_vfd_back_button.dart';
import 'widgets/food_feature_chrome.dart';
import '../themes/base_camp/base_camp_presentation.dart';
import 'widgets/food_supply_v13.dart';

PreferredSizeWidget _entryBar(BuildContext context) =>
    foodSupplyAppBar(
      context,
      title: 'FOOD ENTRY',
      subtitle: 'FIELD SUPPLY / 01',
    ) ??
    foodFeatureAppBar(
      title: 'FOOD ENTRY',
      leading: Navigator.canPop(context)
          ? (PresentationCapabilities.staticAppBarOf(context)
                ? const ClassicBackButton()
                : const FoodVfdBackButton())
          : null,
      saveFeedback: true,
    );

Widget _entryEditor(BuildContext context, Widget form) => FoodFeatureScaffold(
  supply: true,
  appBar: _entryBar(context),
  body: Padding(
    padding: EdgeInsets.all(BaseCampPresentation.isActive(context) ? 12 : 16),
    child: SingleChildScrollView(child: form),
  ),
);

class FoodEditPage extends StatelessWidget {
  final MealData meal;
  final bool returnAfterSave;

  const FoodEditPage({
    super.key,
    required this.meal,
    this.returnAfterSave = true,
  });

  Future<bool> _update(BuildContext context, MealData data) async {
    final save = BaseCampSaveOperation.begin(context, BaseCampSaveModule.food);
    try {
      await DailyLogMutationGuard.assertDateMutable(DateTime.parse(meal.date));
      await FoodSubmitService.update(data, onVerifying: save?.verifying);
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (context.mounted) showConfirmedLogMessage(context, error);
      return false;
    } catch (_) {
      save?.fail();
      if (context.mounted) {
        FoodSavedFloatingHud.showFor(
          context,
          label: 'MEAL',
          failed: true,
          detail: 'MEALの更新に失敗しました',
        );
      }
      return false;
    }

    if (!context.mounted) return true;

    save?.complete();
    if (save == null) {
      FoodSavedFloatingHud.showFor(
        context,
        label: 'MEAL',
        successLabel: 'UPDATED',
      );
    }

    if (returnAfterSave || data.isWaterEntry) {
      Navigator.pop(context, true);
    } else {
      Navigator.popUntil(context, ModalRoute.withName(AppRoutes.food));
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return _entryEditor(
      context,
      FoodInputForm(
        initialMeal: meal,
        onSave: (data) => _update(context, data),
      ),
    );
  }
}

class DailyMealV2EditPage extends StatelessWidget {
  const DailyMealV2EditPage({
    super.key,
    required this.meal,
    this.visualCatalogEntries = const {},
  });

  final DailyMealV2 meal;
  final Map<String, FoodCatalogEntry> visualCatalogEntries;

  Future<bool> _update(
    BuildContext context,
    MealData data,
    FoodEntrySources sources,
  ) async {
    final save = BaseCampSaveOperation.begin(context, BaseCampSaveModule.food);
    try {
      await DailyLogMutationGuard.assertDateMutable(
        DateTime.parse(meal.localDate),
      );
      final updated = DailyMealV2Editor.update(
        original: meal,
        data: data,
        sources: sources,
        timestamp: DateTime.now().toUtc(),
      );
      await FoodSubmitService.updateV2(updated, onVerifying: save?.verifying);
    } on ConfirmedDailyLogException catch (error) {
      save?.fail();
      if (context.mounted) showConfirmedLogMessage(context, error);
      return false;
    } catch (_) {
      save?.fail();
      if (context.mounted) {
        FoodSavedFloatingHud.showFor(
          context,
          label: 'MEAL',
          failed: true,
          detail: 'MEALの更新に失敗しました',
        );
      }
      return false;
    }
    if (!context.mounted) return true;
    save?.complete();
    if (save == null) {
      FoodSavedFloatingHud.showFor(
        context,
        label: 'MEAL',
        successLabel: 'UPDATED',
      );
    }
    Navigator.pop(context, true);
    return true;
  }

  @override
  Widget build(BuildContext context) => _entryEditor(
    context,
    FoodInputForm(
      initialMeal: DailyMealV2Editor.mealData(meal),
      initialSources: DailyMealV2Editor.sources(meal),
      visualCatalogEntries: visualCatalogEntries,
      onSave: (data) => _update(context, data, DailyMealV2Editor.sources(meal)),
      onSaveWithSources: (data, sources) => _update(context, data, sources),
    ),
  );
}

import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/engine/activity_summary.dart';
import '../../core/engine/food_summary.dart';
import '../../core/theme/app_spacing.dart';
import '../dashboard/models/dynamic_daily_target.dart';
import '../dashboard/services/dynamic_daily_target_service.dart';
import '../morning/models/morning_fact_state.dart';
import '../training/models/training_summary_state.dart';
import '../repositories/app_repository_container.dart';
import 'food_nutrition_formatter.dart';
import 'widgets/food_feature_chrome.dart';
import 'models/food_nutrition_aggregate.dart';
import 'models/food_unified_read_model.dart';

import 'models/food_summary_state.dart';

import 'widgets/nutrition_analysis_visuals.dart';
import 'widgets/nutrition_instrument.dart';

class MealAnalysisPage extends StatefulWidget {
  const MealAnalysisPage({
    super.key,
    required this.record,
    required this.onEdit,
    required this.onDelete,
    this.canEdit = true,
  });

  final FoodUnifiedReadModel record;
  final Future<bool> Function(BuildContext context) onEdit;
  final Future<bool> Function(BuildContext context) onDelete;
  final bool canEdit;

  @override
  State<MealAnalysisPage> createState() => _MealAnalysisPageState();
}

class _MealAnalysisPageState extends State<MealAnalysisPage> {
  late Future<_MealAnalysisContext> _context;

  @override
  void initState() {
    super.initState();
    _context = _loadContext();
    morningFactNotifier.addListener(_refreshTargets);
    trainingSummaryNotifier.addListener(_refreshTargets);
    foodSummaryNotifier.addListener(_refreshTargets);
  }

  @override
  void didUpdateWidget(covariant MealAnalysisPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.localDate != widget.record.localDate) {
      _context = _loadContext();
    }
  }

  @override
  void dispose() {
    morningFactNotifier.removeListener(_refreshTargets);
    trainingSummaryNotifier.removeListener(_refreshTargets);
    foodSummaryNotifier.removeListener(_refreshTargets);
    super.dispose();
  }

  void _refreshTargets() {
    setState(() => _context = _loadContext());
  }

  Future<_MealAnalysisContext> _loadContext() async {
    final summary = await loadFoodSummary(localDate: widget.record.localDate);
    DynamicDailyTargetResult? targets;
    if (AppRepositoryRegistry.hasContainer) {
      final container = AppRepositoryRegistry.container;
      targets =
          await DynamicDailyTargetService(
            statusRepository: container.status,
            trainingRepository: container.training,
          ).loadForOperationDate(
            operationDate: widget.record.localDate,
            food: summary,
            activity: const ActivitySummary.empty(),
            training: null,
            trigger: 'food_analysis',
          );
    }
    return _MealAnalysisContext(summary: summary, targets: targets);
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: NutritionInstrumentColors.theme(Theme.of(context)),
    child: FoodFeatureScaffold(
      supply: true,
      appBar: foodFeatureAppBar(
        leading: const ActionableBackButton(),
        title: 'MEAL ANALYSIS',
        saveFeedback: true,
        actions: [
          IconButton(
            key: const ValueKey('meal-analysis-edit'),
            tooltip: 'EDIT',
            icon: const Icon(Icons.edit_outlined),
            onPressed: !widget.canEdit
                ? null
                : () async {
                    final updated = await widget.onEdit(context);
                    if (!context.mounted) return;
                    if (updated) Navigator.pop(context, true);
                  },
          ).actionableFeedback(),
          IconButton(
            key: const ValueKey('meal-analysis-delete'),
            tooltip: 'DELETE',
            icon: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            onPressed: () async {
              final deleted = await widget.onDelete(context);
              if (!context.mounted) return;
              if (deleted) Navigator.pop(context, true);
            },
          ).actionableFeedback(),
        ],
      ),
      body: NutritionAnalysisSurface(
        child: FutureBuilder<_MealAnalysisContext>(
          future: _context,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data ?? const _MealAnalysisContext();
            return ListView(
              padding: AppSpacing.cardPadding,
              children: [
                NutritionInstrumentCard(
                  title:
                      '${analysisMealTypeLabel(widget.record.mealType)} · ${widget.record.localDate}',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${FoodNutritionFormatter.nutrient(widget.record.nutritionAggregate.calories.completeness == FoodNutritionCompleteness.unknown ? null : widget.record.nutritionAggregate.calories.knownTotal, energy: true)} kcal',
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (widget.record.memo != null) Text(widget.record.memo!),
                    ],
                  ),
                ),
                AppSpacing.gapMD,
                NutritionInstrumentCard(
                  title: 'PFC COMPOSITION',
                  child: NutritionComposition(
                    nutrition: widget.record.nutritionAggregate,
                  ),
                ),
                AppSpacing.gapMD,
                _ContributionCard(items: widget.record.items),
                AppSpacing.gapMD,
                _DailyContextCard(
                  summary: data.summary,
                  nutrition: widget.record.nutritionAggregate,
                ),
                AppSpacing.gapMD,
                _AdjustmentHintCard(
                  summary: data.summary,
                  targets: data.targets,
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _MealAnalysisContext {
  const _MealAnalysisContext({this.summary, this.targets});
  final FoodSummary? summary;
  final DynamicDailyTargetResult? targets;
}

class _DailyContextCard extends StatelessWidget {
  const _DailyContextCard({this.summary, required this.nutrition});
  final FoodSummary? summary;
  final FoodNutritionAggregate nutrition;
  @override
  Widget build(BuildContext context) {
    final day = summary;
    final meal = nutrition.calories;
    final ratio =
        day != null &&
            day.calories > 0 &&
            meal.completeness == FoodNutritionCompleteness.complete
        ? meal.knownTotal / day.calories
        : null;
    return NutritionInstrumentCard(
      title: 'DAILY IMPACT',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            day == null
                ? '—'
                : '1日 ${FoodNutritionFormatter.nutrient(day.calories, energy: true)} kcal',
          ),
          if (ratio != null) ...[
            Text('${(ratio * 100).round()}%'),
            LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              color: NutritionInstrumentColors.carbs,
            ),
          ] else
            const Text('—'),
        ],
      ),
    );
  }
}

class _ContributionCard extends StatelessWidget {
  const _ContributionCard({required this.items});
  final List<FoodUnifiedItemReadModel> items;
  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(
      0,
      (sum, item) => sum + (item.nutrition.calories ?? 0),
    );
    return NutritionInstrumentCard(
      title: 'FOOD IMPACT',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.displayName),
                  Text(
                    '${FoodNutritionFormatter.nutrient(item.nutrition.calories, energy: true)} kcal',
                  ),
                  const SizedBox(height: 4),
                  if (item.nutrition.calories != null && total > 0)
                    LinearProgressIndicator(
                      value: (item.nutrition.calories! / total).clamp(0.0, 1.0),
                      color: NutritionInstrumentColors.carbs,
                      backgroundColor: NutritionInstrumentColors.background,
                    ),
                ],
              ),
            ),
          if (items.isEmpty) const Text('—'),
        ],
      ),
    );
  }
}

class _AdjustmentHintCard extends StatelessWidget {
  const _AdjustmentHintCard({this.summary, this.targets});
  final FoodSummary? summary;
  final DynamicDailyTargetResult? targets;
  @override
  Widget build(BuildContext context) => NutritionInstrumentCard(
    title: 'MEAL REVIEW',
    child: Text(_hint(summary, targets)),
  );
}

String _hint(FoodSummary? summary, DynamicDailyTargetResult? targets) {
  if (summary == null ||
      targets == null ||
      !targets.nutritionTargetsAvailable) {
    return '目標データなし';
  }
  final calories = DynamicDailyTargetPresentation.caloriesTargetKcal(
    targets.calories,
  );
  final protein = DynamicDailyTargetPresentation.proteinTargetG(
    targets.protein,
  );
  final fat = DynamicDailyTargetPresentation.fatTargetMaxG(targets.fat);
  final carbs = DynamicDailyTargetPresentation.carbohydrateTargetG(
    targets.carbohydrate,
  );
  if (calories != null && summary.calories > calories) return '次の食事は低カロリーを優先';
  if (fat != null && summary.fat > fat) return '次の食事は低脂質を優先';
  if (protein != null && summary.protein >= protein) return 'たんぱく質は目標に到達しています';
  if (protein != null && summary.protein < protein) {
    return '次の食事は高たんぱくを優先';
  }
  if (carbs != null && summary.carbohydrates < carbs) return '炭水化物はまだ余裕があります';
  return '次の食事も記録して、1日の推移を確認';
}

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
import 'models/food_summary_state.dart';
import 'models/daily_nutrition_target_assessment.dart';
import 'models/food_unified_read_model.dart';
import 'models/nutrition_models.dart';
import 'widgets/nutrition_instrument.dart';
import 'widgets/nutrition_analysis_visuals.dart';

class DailyNutritionAnalysisPage extends StatefulWidget {
  const DailyNutritionAnalysisPage({
    super.key,
    required this.operationDate,
    required this.records,
  });

  final String operationDate;
  final List<FoodUnifiedReadModel> records;

  @override
  State<DailyNutritionAnalysisPage> createState() =>
      _DailyNutritionAnalysisPageState();
}

class _DailyNutritionAnalysisPageState
    extends State<DailyNutritionAnalysisPage> {
  late Future<_DailyContext> _context;

  @override
  void initState() {
    super.initState();
    _context = _loadContext();
    morningFactNotifier.addListener(_refreshTargets);
    trainingSummaryNotifier.addListener(_refreshTargets);
    foodSummaryNotifier.addListener(_refreshTargets);
  }

  @override
  void didUpdateWidget(covariant DailyNutritionAnalysisPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.operationDate != widget.operationDate) {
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

  Future<_DailyContext> _loadContext() async {
    final summary = await loadFoodSummary(localDate: widget.operationDate);
    DynamicDailyTargetResult? targets;
    if (AppRepositoryRegistry.hasContainer) {
      final container = AppRepositoryRegistry.container;
      targets =
          await DynamicDailyTargetService(
            statusRepository: container.status,
            trainingRepository: container.training,
          ).loadForOperationDate(
            operationDate: widget.operationDate,
            food: summary,
            activity: const ActivitySummary.empty(),
            training: null,
            trigger: 'food_analysis',
          );
    }
    return _DailyContext(summary: summary, targets: targets);
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: NutritionInstrumentColors.theme(Theme.of(context)),
    child: FoodFeatureScaffold(
      supply: true,
      appBar: foodFeatureAppBar(
        leading: const ActionableBackButton(),
        title: 'NUTRITION ANALYSIS',
      ),
      body: NutritionAnalysisSurface(
        child: FutureBuilder<_DailyContext>(
          future: _context,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data ?? const _DailyContext();
            final nutrition = FoodMixedDaySummary.fromRecords(
              widget.records,
            ).nutrition;
            final meals = widget.records
                .where((record) => record.waterMl == null)
                .toList();
            return ListView(
              padding: AppSpacing.cardPadding,
              children: [
                NutritionInstrumentCard(
                  title: 'DAILY ENERGY · ${widget.operationDate}',
                  child: NutritionGauge(
                    label: 'ENERGY',
                    actual: _known(nutrition.calories),
                    target: data.targets?.nutritionTargetsAvailable == true
                        ? DynamicDailyTargetPresentation.caloriesTargetKcal(
                            data.targets!.calories,
                          )?.toDouble()
                        : null,
                    unit: 'kcal',
                    color: NutritionInstrumentColors.ink,
                    semicircle: true,
                  ),
                ),
                AppSpacing.gapMD,
                NutritionInstrumentCard(
                  title: 'NUTRIENT MONITOR',
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    spacing: 10,
                    runSpacing: 12,
                    children: [
                      for (final (label, value, target, color) in [
                        (
                          'P',
                          nutrition.protein,
                          data.targets?.nutritionTargetsAvailable == true
                              ? DynamicDailyTargetPresentation.proteinTargetG(
                                  data.targets!.protein,
                                )?.toDouble()
                              : null,
                          NutritionInstrumentColors.protein,
                        ),
                        (
                          'F',
                          nutrition.fat,
                          data.targets?.nutritionTargetsAvailable == true
                              ? DynamicDailyTargetPresentation.fatTargetG(
                                  data.targets!.fat,
                                )?.toDouble()
                              : null,
                          NutritionInstrumentColors.fat,
                        ),
                        (
                          'C',
                          nutrition.carbohydrate,
                          data.targets?.nutritionTargetsAvailable == true
                              ? DynamicDailyTargetPresentation.carbohydrateTargetG(
                                  data.targets!.carbohydrate,
                                )?.toDouble()
                              : null,
                          NutritionInstrumentColors.carbs,
                        ),
                      ])
                        SizedBox(
                          width: 76,
                          child: NutritionGauge(
                            label: label,
                            actual: _known(value),
                            target: target,
                            unit: 'g',
                            color: color,
                          ),
                        ),
                    ],
                  ),
                ),
                AppSpacing.gapMD,
                _MealShareCard(meals: meals, nutrition: nutrition),
                AppSpacing.gapMD,
                _AssessmentCard(summary: data.summary, targets: data.targets),
                AppSpacing.gapMD,
                _HintCard(
                  operationDate: widget.operationDate,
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

class _DailyContext {
  const _DailyContext({this.summary, this.targets});
  final FoodSummary? summary;
  final DynamicDailyTargetResult? targets;
}

class _MealShareCard extends StatelessWidget {
  const _MealShareCard({required this.meals, required this.nutrition});
  final List<FoodUnifiedReadModel> meals;
  final FoodNutritionAggregate nutrition;
  @override
  Widget build(BuildContext context) {
    final shares = <String, double>{};
    for (final meal in meals) {
      final kcal = _mealCalories(meal.nutritionAggregate);
      if (kcal != null && kcal > 0) {
        shares[meal.mealType] = (shares[meal.mealType] ?? 0) + kcal;
      }
    }
    final total = shares.values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) {
      return const NutritionInstrumentCard(
        title: 'MEAL DISTRIBUTION',
        child: Text('—'),
      );
    }
    final entries = shares.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return NutritionInstrumentCard(
      title: 'MEAL DISTRIBUTION',
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++)
            _MealShareLegendRow(
              color: NutritionInstrumentColors.macros[i % 3],
              label: analysisMealTypeLabel(entries[i].key),
              calories: entries[i].value,
              percent: _percent(entries[i].value, total),
            ),
        ],
      ),
    );
  }
}

class _MealShareLegendRow extends StatelessWidget {
  const _MealShareLegendRow({
    required this.color,
    required this.label,
    required this.calories,
    required this.percent,
  });

  final Color color;
  final String label;
  final double calories;
  final int percent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          SizedBox(
            child: Text(
              '${FoodNutritionFormatter.nutrient(calories, energy: true)} kcal',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            child: Text(
              '$percent%',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      LinearProgressIndicator(
        value: (percent / 100).clamp(0.0, 1.0),
        color: color,
        backgroundColor: NutritionInstrumentColors.background,
      ),
      const SizedBox(height: 12),
    ],
  );
}

/// A ranking candidate is one persisted Food entry inside one Meal record.
/// Names, catalog references, and recipes intentionally do not collapse these
/// entries: a separate recorded entry remains a separate daily contribution.
class DailyNutritionContributorEntry {
  const DailyNutritionContributorEntry({
    required this.item,
    required this.mealType,
    required this.recordOrder,
  });

  final FoodUnifiedItemReadModel item;
  final String mealType;
  final int recordOrder;
}

List<DailyNutritionContributorEntry> dailyNutritionContributorEntries(
  Iterable<FoodUnifiedReadModel> meals,
) {
  final entries = <DailyNutritionContributorEntry>[];
  var recordOrder = 0;
  for (final meal in meals) {
    for (final item in meal.items) {
      entries.add(
        DailyNutritionContributorEntry(
          item: item,
          mealType: meal.mealType,
          recordOrder: recordOrder++,
        ),
      );
    }
  }
  return entries;
}

DailyNutritionContributorEntry? dailyNutritionTopContributor(
  Iterable<DailyNutritionContributorEntry> entries,
  double? Function(NutritionSnapshot) select,
) {
  final ranked =
      entries
          .where((entry) => select(entry.item.nutrition) != null)
          .toList(growable: false)
        ..sort((a, b) {
          final aValue = select(a.item.nutrition)!;
          final bValue = select(b.item.nutrition)!;
          final valueOrder = bValue.compareTo(aValue);
          return valueOrder != 0
              ? valueOrder
              : a.recordOrder.compareTo(b.recordOrder);
        });
  return ranked.isEmpty ? null : ranked.first;
}

/// Contributor shares use the selected entry only over the established daily
/// aggregate; sibling entries with the same name never enter the numerator.
int dailyNutritionContributorSharePercent(double value, double dailyTotal) =>
    _percent(value, dailyTotal);

class _AssessmentCard extends StatelessWidget {
  const _AssessmentCard({this.summary, this.targets});
  final FoodSummary? summary;
  final DynamicDailyTargetResult? targets;
  @override
  Widget build(BuildContext context) {
    if (summary == null || targets?.nutritionTargetsAvailable != true) {
      return const SizedBox.shrink();
    }
    return NutritionInstrumentCard(
      title: 'NUTRITION FINDINGS',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AssessmentRow(
            'CALORIES',
            assessSingleNutritionTarget(
              summary!.calories,
              DynamicDailyTargetPresentation.caloriesTargetKcal(
                targets!.calories,
              )?.toDouble(),
            ),
          ),
          _AssessmentRow(
            'PROTEIN',
            assessSingleNutritionTarget(
              summary!.protein,
              DynamicDailyTargetPresentation.proteinTargetG(
                targets!.protein,
              )?.toDouble(),
            ),
          ),
          _AssessmentRow(
            'FAT',
            assessRangedNutritionTarget(
              summary!.fat,
              DynamicDailyTargetPresentation.fatTargetMinG(
                targets!.fat,
              )?.toDouble(),
              DynamicDailyTargetPresentation.fatTargetMaxG(
                targets!.fat,
              )?.toDouble(),
            ),
          ),
          _AssessmentRow(
            'CARBOHYDRATE',
            assessSingleNutritionTarget(
              summary!.carbohydrates,
              DynamicDailyTargetPresentation.carbohydrateTargetG(
                targets!.carbohydrate,
              )?.toDouble(),
            ),
          ),
        ],
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.operationDate, this.summary, this.targets});
  final String operationDate;
  final FoodSummary? summary;
  final DynamicDailyTargetResult? targets;
  @override
  Widget build(BuildContext context) => NutritionInstrumentCard(
    title: 'ADJUSTMENT / REVIEW',
    child: Text(_dailyHint(operationDate, summary, targets)),
  );
}

class _AssessmentRow extends StatelessWidget {
  const _AssessmentRow(this.label, this.assessment);
  final String label;
  final DailyNutritionTargetAssessment assessment;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 300;
      final comment = nutritionAssessmentComment(
        _assessmentMetric(label),
        assessment,
      );
      final commentStyle = Theme.of(context).textTheme.bodySmall;
      final commentWidth =
          (constraints.maxWidth - (compact ? 102 : 116) - (compact ? 80 : 92))
              .clamp(0.0, double.infinity);
      final painter = TextPainter(
        text: TextSpan(text: comment, style: commentStyle),
        maxLines: 1,
        textDirection: Directionality.of(context),
      )..layout(maxWidth: commentWidth);
      final isTruncated = painter.didExceedMaxLines;
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Row(
          children: [
            SizedBox(width: compact ? 102 : 116, child: Text(label)),
            SizedBox(
              width: compact ? 80 : 92,
              child: Center(
                child: NutritionStatusBadge(status: assessment.badgeLabel),
              ),
            ),
            Expanded(
              child: Semantics(
                button: isTruncated,
                label: isTruncated
                    ? '$label ${assessment.badgeLabel}: $comment'
                    : null,
                child: InkWell(
                  onTap: isTruncated
                      ? () => _showAssessmentDetail(
                          context,
                          label: label,
                          status: assessment.badgeLabel,
                          comment: comment,
                        )
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      comment,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: commentStyle,
                    ),
                  ),
                ).actionableFeedback(),
              ),
            ),
          ],
        ),
      );
    },
  );
}

void _showAssessmentDetail(
  BuildContext context, {
  required String label,
  required String status,
  required String comment,
}) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(label),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NutritionStatusBadge(status: status),
          AppSpacing.gapSM,
          Text(comment),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CLOSE'),
        ).actionableFeedback(),
      ],
    ),
  );
}

DailyNutritionAssessmentMetric _assessmentMetric(String label) =>
    switch (label) {
      'CALORIES' => DailyNutritionAssessmentMetric.calories,
      'PROTEIN' => DailyNutritionAssessmentMetric.protein,
      'FAT' => DailyNutritionAssessmentMetric.fat,
      'CARBOHYDRATE' => DailyNutritionAssessmentMetric.carbohydrate,
      _ => DailyNutritionAssessmentMetric.calories,
    };

String _dailyHint(
  String date,
  FoodSummary? summary,
  DynamicDailyTargetResult? targets,
) {
  if (summary == null ||
      targets == null ||
      !targets.nutritionTargetsAvailable) {
    return '目標データなし';
  }
  final findings =
      <(DailyNutritionAssessmentMetric, DailyNutritionTargetAssessment)>[
        (
          DailyNutritionAssessmentMetric.calories,
          assessSingleNutritionTarget(
            summary.calories,
            DynamicDailyTargetPresentation.caloriesTargetKcal(
              targets.calories,
            )?.toDouble(),
          ),
        ),
        (
          DailyNutritionAssessmentMetric.protein,
          assessSingleNutritionTarget(
            summary.protein,
            DynamicDailyTargetPresentation.proteinTargetG(
              targets.protein,
            )?.toDouble(),
          ),
        ),
        (
          DailyNutritionAssessmentMetric.fat,
          assessRangedNutritionTarget(
            summary.fat,
            DynamicDailyTargetPresentation.fatTargetMinG(
              targets.fat,
            )?.toDouble(),
            DynamicDailyTargetPresentation.fatTargetMaxG(
              targets.fat,
            )?.toDouble(),
          ),
        ),
        (
          DailyNutritionAssessmentMetric.carbohydrate,
          assessSingleNutritionTarget(
            summary.carbohydrates,
            DynamicDailyTargetPresentation.carbohydrateTargetG(
              targets.carbohydrate,
            )?.toDouble(),
          ),
        ),
      ];
  final historical = date != DateTime.now().toIso8601String().substring(0, 10);
  final abnormal =
      findings
          .where(
            (finding) =>
                finding.$2.status != DailyNutritionTargetStatus.onTrack &&
                finding.$2.status != DailyNutritionTargetStatus.unavailable,
          )
          .toList()
        ..sort((first, second) {
          final severity = second.$2.severity.index.compareTo(
            first.$2.severity.index,
          );
          return severity != 0
              ? severity
              : second.$2.relativeDeviation.compareTo(
                  first.$2.relativeDeviation,
                );
        });
  if (abnormal.isNotEmpty) {
    final finding = abnormal.first;
    final comment = nutritionAssessmentComment(finding.$1, finding.$2);
    return historical ? 'この日は$commentでした。' : '$commentです。';
  }
  return historical ? 'この日は目標内でバランスを維持できました。' : '総摂取量は目標内。次の食事ではバランス維持を優先。';
}

double? _known(FoodNutritionValueAggregate value) =>
    value.completeness == FoodNutritionCompleteness.unknown
    ? null
    : value.knownTotal;
double? _mealCalories(FoodNutritionAggregate value) => _known(value.calories);
int _percent(double numerator, double denominator) =>
    denominator <= 0 ? 0 : (numerator / denominator * 100).round();

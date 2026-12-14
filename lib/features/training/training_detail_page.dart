import 'package:flutter/material.dart';
import '../themes/base_camp/widgets/base_camp_save_terminal.dart';
import '../themes/base_camp/base_camp_presentation.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/models/cardio_entry.dart';
import '../../core/state/app_initialization_state.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/operation_card.dart';
import '../../core/widgets/section_header.dart';
import 'models/persisted_training_record.dart';
import 'training_entry_page.dart';
import 'widgets/training_summary_card.dart';
import 'widgets/training_exercise_detail_card.dart';
import 'widgets/training_session_summary_card.dart';
import 'widgets/training_v2_record_detail.dart';
import 'widgets/training_dot_matrix_title.dart';
import 'widgets/training_led_back_button.dart';
import 'widgets/training_kinetic_scaffold.dart';
import '../training_analysis/pages/training_analysis_page.dart';

class TrainingDetailPage extends StatelessWidget {
  final TrainingRecord record;

  const TrainingDetailPage({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    final baseCamp = BaseCampPresentation.isActive(context);
    if (record.readModel.v2Data != null) {
      return TrainingKineticScaffold(
        appBar: operationAppBar(
          context,
          title: PresentationCapabilities.staticAppBarOf(context)
              ? const Text('TRAINING')
              : baseCamp
              ? const BaseCampSaveTerminal(
                  module: BaseCampSaveModule.training,
                  title: SizedBox.shrink(),
                )
              : null,
          leading: Navigator.canPop(context)
              ? (PresentationCapabilities.staticAppBarOf(context)
                    ? const ClassicBackButton()
                    : const TrainingLedBackButton())
              : null,
          // Keep the visual title centered in the viewport rather than in
          // AppBar's remaining slot beside the analysis/edit actions.
          flexibleSpace: PresentationCapabilities.staticAppBarOf(context)
              ? null
              : SafeArea(
                  bottom: false,
                  child: IgnorePointer(
                    child: Center(
                      child: baseCamp
                          ? const BaseCampSaveTerminal(
                              module: BaseCampSaveModule.training,
                              idleOnly: true,
                              title: TrainingDotMatrixTitle(
                                titleKey: ValueKey(
                                  'training-detail-appbar-title',
                                ),
                              ),
                            )
                          : const TrainingDotMatrixTitle(
                              titleKey: ValueKey(
                                'training-detail-appbar-title',
                              ),
                            ),
                    ),
                  ),
                ),
          actions: [
            IconButton(
              icon: const Icon(Icons.analytics_outlined),
              tooltip: 'ANALYSIS REPORT',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      TrainingAnalysisPage(targetRecordId: record.id),
                ),
              ),
            ).actionableFeedback(),
            if (record.isEditable &&
                !appInitializationController.value.isReadOnly)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'EDIT',
                onPressed: () async {
                  final updated = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          TrainingEntryPage(existingRecord: record.readModel),
                    ),
                  );
                  if (updated == true && context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
              ).actionableFeedback(),
          ],
        ),
        body: ListView(children: [TrainingV2RecordDetail(record: record)]),
      );
    }
    final session = record.session;
    final exerciseCount = session.exercises.length;

    final setCount = session.exercises.fold<int>(
      0,
      (sum, exercise) => sum + exercise.sets.length,
    );

    final totalVolume = session.exercises.fold<double>(
      0,
      (sum, exercise) =>
          sum +
          exercise.sets.fold<double>(
            0,
            (v, set) => v + (set.weight * set.reps),
          ),
    );

    final totalRep = session.exercises.fold<int>(
      0,
      (sum, exercise) =>
          sum + exercise.sets.fold<int>(0, (rep, set) => rep + set.reps),
    );

    return TrainingKineticScaffold(
      appBar: operationAppBar(
        context,
        title: PresentationCapabilities.staticAppBarOf(context)
            ? const Text('TRAINING')
            : baseCamp
            ? const BaseCampSaveTerminal(
                module: BaseCampSaveModule.training,
                title: SizedBox.shrink(),
              )
            : null,
        leading: Navigator.canPop(context)
            ? (PresentationCapabilities.staticAppBarOf(context)
                  ? const ClassicBackButton()
                  : const TrainingLedBackButton())
            : null,
        flexibleSpace: PresentationCapabilities.staticAppBarOf(context)
            ? null
            : SafeArea(
                bottom: false,
                child: IgnorePointer(
                  child: Center(
                    child: baseCamp
                        ? const BaseCampSaveTerminal(
                            module: BaseCampSaveModule.training,
                            idleOnly: true,
                            title: TrainingDotMatrixTitle(
                              titleKey: ValueKey(
                                'training-detail-appbar-title',
                              ),
                            ),
                          )
                        : const TrainingDotMatrixTitle(
                            titleKey: ValueKey('training-detail-appbar-title'),
                          ),
                  ),
                ),
              ),
      ),
      body: ListView(
        children: [
          TrainingSummaryCard(
            date: session.date.split('T').first,
            memo: session.memo,
            exerciseCount: exerciseCount,
            setCount: setCount,
            totalVolume: totalVolume,
          ),
          if (!record.isEditable)
            OperationCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('READ ONLY — Training Record v2'),
                  if (record.readModel.displaySessionName != null)
                    Text(record.readModel.displaySessionName!),
                  if (record.readModel.cardioEntryCount > 0)
                    Text('Cardio: ${record.readModel.cardioEntryCount}'),
                ],
              ),
            ),

          ...session.exercises.map(
            (exercise) => TrainingExerciseDetailCard(exercise: exercise),
          ),
          if (record.isEditable && session.cardioEntries.isNotEmpty)
            _CardioDetailCard(entries: session.cardioEntries),
          TrainingSessionSummaryCard(
            exerciseCount: exerciseCount,
            setCount: setCount,
            totalRep: totalRep,
            totalVolume: totalVolume,
          ),
        ],
      ),
    );
  }
}

class _CardioDetailCard extends StatelessWidget {
  const _CardioDetailCard({required this.entries});

  final List<CardioEntry> entries;

  @override
  Widget build(BuildContext context) {
    return OperationCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            icon: Icons.directions_run_outlined,
            title: 'CARDIO',
          ),
          AppSpacing.gapMD,
          for (var index = 0; index < entries.length; index++) ...[
            _CardioDetailEntry(index: index + 1, entry: entries[index]),
            if (index < entries.length - 1) ...[
              AppSpacing.gapMD,
              const Divider(),
              AppSpacing.gapMD,
            ],
          ],
        ],
      ),
    );
  }
}

class _CardioDetailEntry extends StatelessWidget {
  const _CardioDetailEntry({required this.index, required this.entry});

  final int index;
  final CardioEntry entry;

  @override
  Widget build(BuildContext context) {
    final notes = entry.notes?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$index. ${_cardioTypeLabel(entry.type)}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        AppSpacing.gapSM,
        Text(
          '${_cardioIntensityLabel(entry.intensity)} - '
          '${entry.durationMinutes} min',
        ),
        if (entry.distanceKm != null)
          Text('Distance: ${_formatDistance(entry.distanceKm!)} km'),
        if (entry.estimatedCalories != null)
          Text('Estimated: ${entry.estimatedCalories!.round()} kcal'),
        if (notes != null && notes.isNotEmpty) Text('Notes: $notes'),
      ],
    );
  }
}

String _cardioTypeLabel(CardioType type) => switch (type) {
  CardioType.walking => 'Walking',
  CardioType.running => 'Running',
  CardioType.exerciseBike => 'Exercise Bike',
  CardioType.elliptical => 'Elliptical / Cross Trainer',
  CardioType.treadmillWalking => 'Treadmill Walking',
  CardioType.treadmillRunning => 'Treadmill Running',
};

String _cardioIntensityLabel(CardioIntensity intensity) => switch (intensity) {
  CardioIntensity.light => 'Light',
  CardioIntensity.moderate => 'Moderate',
  CardioIntensity.vigorous => 'Vigorous',
};

String _formatDistance(double distanceKm) {
  if (distanceKm == distanceKm.roundToDouble()) {
    return distanceKm.round().toString();
  }

  return distanceKm.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

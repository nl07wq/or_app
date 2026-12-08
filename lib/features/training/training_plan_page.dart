import 'package:flutter/material.dart';

import '../../core/widgets/presentation_capabilities.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/data/default_training_templates.dart';
import '../../core/widgets/operation_card.dart';
import 'widgets/training_dot_matrix_title.dart';
import 'widgets/training_led_back_button.dart';
import 'widgets/training_kinetic_scaffold.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';

class TrainingPlanPage extends StatelessWidget {
  final Function(List<String>) onSelect;

  const TrainingPlanPage({super.key, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return TrainingKineticScaffold(
      appBar: operationAppBar(
        context,
        centerTitle: true,
        leading: Navigator.canPop(context)
            ? (PresentationCapabilities.staticAppBarOf(context)
                  ? const ClassicBackButton()
                  : const TrainingLedBackButton())
            : null,
        title: PresentationCapabilities.staticAppBarOf(context)
            ? const Text('TRAINING PLAN')
            : TrainingDotMatrixTitle(title: 'TRAINING PLAN'),
      ),
      body: ListView.builder(
        itemCount: defaultTrainingTemplates.length,
        itemBuilder: (context, index) {
          final plan = defaultTrainingTemplates[index];

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OperationCard(
              selectable: true,
              onTap: () async {
                final result = await showBaseCampOperationConfirmation(
                  context,
                  title: 'APPLY TRAINING PLAN',
                  message: 'トレーニングプランを適用しますか？\n現在の種目は置き換えられます。',
                  confirmLabel: '適用',
                  cancelLabel: 'キャンセル',
                );

                if (!result) return;

                onSelect(plan.exercises);

                if (context.mounted) {
                  Navigator.pop(context);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.fitness_center),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Text(
                          plan.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),

                      Text(
                        '${plan.exercises.length} Exercises',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  ...plan.exercises.map(
                    (exercise) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('• $exercise'),
                    ),
                  ),

                  const SizedBox(height: 16),

                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'SELECT ▶',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

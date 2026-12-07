import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';

import '../../../core/models/training_equipment_snapshot.dart';
import '../../../core/services/persistence_access.dart';
import '../../repositories/app_repository_container.dart';
import '../../themes/base_camp/widgets/base_camp_operation_panel.dart';
import '../repository/indexed_db_custom_training_equipment_repository.dart';
import '../training_edit_page.dart';
import '../services/equipment_catalog.dart';
import '../services/training_equipment_candidates.dart';

class TrainingEquipmentField extends StatelessWidget {
  final TrainingEquipmentSnapshot? value;
  final TrainingEquipmentCandidates candidates;
  final ValueChanged<TrainingEquipmentSnapshot?> onChanged;
  final String fieldKey;
  final bool hasSelection;
  final bool allowCustom;

  const TrainingEquipmentField({
    super.key,
    required this.value,
    required this.candidates,
    required this.onChanged,
    required this.fieldKey,
    this.hasSelection = true,
    this.allowCustom = true,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key(fieldKey),
      onTap: () => _select(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: hasSelection ? 'EQUIPMENT' : null,
          suffixIcon: Icon(Icons.arrow_drop_down),
        ),
        isEmpty: !hasSelection,
        child: Text(
          !hasSelection
              ? 'EQUIPMENT'
              : value == null
              ? 'なし'
              : trainingEquipmentDisplayLabel(value!),
          style: Theme.of(context).textTheme.bodyLarge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ).actionableFeedback(role: ActionableFeedbackRole.silent);
  }

  Future<void> _select(BuildContext context) async {
    var values = candidates.values;
    if (PersistenceAccess.canReadIndexedDb) {
      try {
        final masters = await IndexedDbCustomTrainingEquipmentRepository(
          AppRepositoryRegistry.container.database,
        ).findAll();
        final byId = {for (final master in masters) master.id: master};
        values = [
          ...values.where(
            (candidate) =>
                !byId.containsKey(candidate.catalogId) &&
                canonicalEquipmentId(
                      catalogId: candidate.catalogId,
                      name: candidate.name,
                    ) !=
                    null,
          ),
          for (final master in masters)
            if (!master.archived && master.category != null) master.snapshot,
        ];
      } catch (error) {
        if (context.mounted) {
          showBaseCampOperationNotice(
            context,
            title: 'EQUIPMENT',
            message: error.toString(),
          );
        }
        return;
      }
    }
    if (!context.mounted) return;
    final selected = await showModalBottomSheet<_EquipmentSelection>(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _EquipmentSheet(candidates: values, allowCustom: allowCustom),
    );
    if (selected == null || selected.value == value) return;
    GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
    onChanged(selected.value);
  }
}

class _EquipmentSheet extends StatelessWidget {
  final List<TrainingEquipmentSnapshot> candidates;
  final bool allowCustom;

  const _EquipmentSheet({required this.candidates, required this.allowCustom});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    leading: const Icon(Icons.block),
                    title: const Text('なし'),
                    onTap: () =>
                        Navigator.pop(context, const _EquipmentSelection(null)),
                  ).actionableFeedback(
                    enabled: true,
                    role: ActionableFeedbackRole.silent,
                  ),
                  for (final candidate in candidates)
                    ListTile(
                      leading: const Icon(Icons.fitness_center_outlined),
                      title: Text(trainingEquipmentDisplayLabel(candidate)),
                      subtitle: candidate.catalogId == null
                          ? const Text('標準')
                          : null,
                      onTap: () => Navigator.pop(
                        context,
                        _EquipmentSelection(candidate),
                      ),
                    ).actionableFeedback(
                      enabled: true,
                      role: ActionableFeedbackRole.silent,
                    ),
                ],
              ),
            ),
            if (allowCustom) ...[
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('CUSTOM EQUIPMENT'),
                onTap: () => _custom(context),
              ).actionableFeedback(
                enabled: true,
                role: ActionableFeedbackRole.silent,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _custom(BuildContext context) async {
    if (!PersistenceAccess.usesCompatibilityStorage) {
      final item = await showTrainingMasterEditDialog(
        context,
        title: 'CUSTOM EQUIPMENT',
        name: '',
        equipment: true,
      );
      if (item == null || !context.mounted) return;
      try {
        PersistenceAccess.requireWrite('customTrainingEquipment.create');
        final saved = await IndexedDbCustomTrainingEquipmentRepository(
          AppRepositoryRegistry.container.database,
        ).create(item.name, item.category!);
        if (context.mounted) {
          Navigator.pop(context, _EquipmentSelection(saved.snapshot));
        }
      } catch (error) {
        if (context.mounted) {
          showBaseCampOperationNotice(
            context,
            title: 'CUSTOM EQUIPMENT',
            message: error.toString(),
          );
        }
      }
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('CUSTOM EQUIPMENT'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'EQUIPMENT NAME'),
        ).inputFeedback(),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ).actionableFeedback(role: ActionableFeedbackRole.silent),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
            child: const Text('ADD'),
          ).actionableFeedback(role: ActionableFeedbackRole.silent),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (name == null || !context.mounted) return;
    Navigator.pop(
      context,
      _EquipmentSelection(TrainingEquipmentSnapshot(name: name)),
    );
  }
}

class _EquipmentSelection {
  final TrainingEquipmentSnapshot? value;

  const _EquipmentSelection(this.value);
}

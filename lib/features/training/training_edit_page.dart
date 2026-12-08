import 'package:flutter/material.dart';

import '../../core/widgets/operation_app_bar.dart';

import '../../core/data/default_training_templates.dart';
import '../../core/services/persistence_access.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/mixed_script_text.dart';
import '../../core/widgets/operation_button.dart';
import '../../core/widgets/operation_description.dart';
import '../../core/widgets/operation_text_field.dart';
import '../../core/widgets/presentation_capabilities.dart';
import '../../core/widgets/section_header.dart';
import '../repositories/app_repository_container.dart';
import '../themes/base_camp/base_camp_presentation.dart';
import '../themes/base_camp/base_camp_retro_terminal.dart';
import '../themes/base_camp/widgets/base_camp_operation_panel.dart';
import 'models/equipment.dart';
import 'repository/indexed_db_custom_training_equipment_repository.dart';
import 'repository/indexed_db_custom_training_exercise_repository.dart';
import 'services/equipment_catalog.dart';
import 'services/exercise_name_localization.dart';
import 'widgets/training_dot_matrix_title.dart';
import 'widgets/training_kinetic_scaffold.dart';
import 'widgets/training_led_back_button.dart';

class TrainingEditPage extends StatelessWidget {
  const TrainingEditPage({super.key});

  @override
  Widget build(BuildContext context) => TrainingKineticScaffold(
    appBar: _appBar(context, 'TRAINING EDIT'),
    body: ListView(
      padding: AppSpacing.cardPadding,
      children: [
        _TrainingEditSection(
          title: 'EXERCISE',
          description: 'トレーニング種目の新規登録・編集・削除を行います。',
          equipment: false,
        ),
        AppSpacing.gapXL,
        _TrainingEditSection(
          title: 'EQUIPMENT',
          description: 'トレーニング器具の新規登録・編集・削除を行います。',
          equipment: true,
        ),
      ],
    ),
  );
}

class _TrainingEditSection extends StatelessWidget {
  const _TrainingEditSection({
    required this.title,
    required this.description,
    required this.equipment,
  });

  final String title;
  final String description;
  final bool equipment;

  @override
  Widget build(BuildContext context) {
    final terminal = BaseCampTerminalPaletteScope.maybeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (terminal == null)
          SectionHeader(icon: Icons.fitness_center, title: title)
        else
          BaseCampTerminalSectionHeader(
            child: Text(
              title,
              style: TextStyle(
                color: terminal.primaryText,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        AppSpacing.gapSM,
        if (terminal == null)
          OperationDescription(text: description)
        else
          MixedScriptText(
            description,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        AppSpacing.gapMD,
        OperationButton(
          icon: Icons.fitness_center,
          text: title,
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => TrainingMasterPage(equipment: equipment),
            ),
          ),
        ),
      ],
    );
  }
}

class TrainingMasterPage extends StatefulWidget {
  const TrainingMasterPage({super.key, required this.equipment});
  final bool equipment;

  @override
  State<TrainingMasterPage> createState() => _TrainingMasterPageState();
}

class _TrainingMasterPageState extends State<TrainingMasterPage> {
  late Future<List<_MasterRow>> _items = _load();
  bool _busy = false;
  String? _error;
  String get _kind => widget.equipment ? 'EQUIPMENT' : 'EXERCISE';

  IndexedDbCustomTrainingExerciseRepository get _exercise =>
      IndexedDbCustomTrainingExerciseRepository(
        AppRepositoryRegistry.container.database,
      );
  IndexedDbCustomTrainingEquipmentRepository get _equipment =>
      IndexedDbCustomTrainingEquipmentRepository(
        AppRepositoryRegistry.container.database,
      );

  Future<List<_MasterRow>> _load() async {
    if (widget.equipment) {
      if (PersistenceAccess.canWriteIndexedDb) {
        await _equipment.registerHistoricalOccurrences();
      }
      return [
        for (final item in await _equipment.findAll())
          _MasterRow(
            item.id,
            item.name,
            item.archived,
            item.category,
            item.historicalOccurrences.length,
          ),
      ];
    }
    final records = await AppRepositoryRegistry.container.training
        .findAllRecords();
    return [
      for (final item in await _exercise.findAll())
        _MasterRow(
          item.id,
          item.name,
          item.archived,
          null,
          records.where((record) {
            final aliases = [
              item.name,
              ...item.previousNames,
            ].map(exerciseIdentityKey).toSet();
            final names =
                record.v2Data?.exercises.map((v) => v.exerciseName) ??
                record.v1Data!.exercises.map((v) => v.exerciseName);
            return names.map(exerciseIdentityKey).any(aliases.contains);
          }).length,
        ),
    ];
  }

  Future<void> _run(Future<void> Function() change) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      PersistenceAccess.requireWrite('trainingEdit');
      await change();
      if (mounted) setState(() => _items = _load());
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([_MasterRow? row]) async {
    final input = await showTrainingMasterEditDialog(
      context,
      title: row == null ? 'ADD $_kind' : 'EDIT $_kind',
      name: row?.name ?? '',
      equipment: widget.equipment,
      category: row?.category,
    );
    if (input == null || !mounted) return;
    await _run(() async {
      if (widget.equipment) {
        if (row == null) {
          await _equipment.create(input.name, input.category!);
        } else {
          await _equipment.update(row.id, input.name, input.category!);
        }
      } else {
        if (row == null) {
          await _exercise.create(input.name);
        } else {
          await _exercise.updateById(row.id, input.name);
        }
      }
    });
  }

  Future<void> _delete(_MasterRow row) async {
    final confirmed = await showBaseCampOperationConfirmation(
      context,
      title: 'DELETE $_kind',
      message: row.name,
      confirmLabel: 'DELETE',
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => widget.equipment
          ? _equipment.deleteUnused(row.id)
          : _exercise.deleteUnused(row.id),
    );
  }

  Future<void> _archive(_MasterRow row) => _run(() async {
    if (widget.equipment) {
      await _equipment.setArchived(row.id, !row.archived);
    } else {
      await _exercise.setArchived(row.id, !row.archived);
    }
  });

  Future<void> _link(_MasterRow row, List<_MasterRow> rows) async {
    final target = await showDialog<_MasterRow>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('LINK HISTORICAL EQUIPMENT\n${row.name}'),
        children: [
          const Padding(
            padding: AppSpacing.cardPadding,
            child: Text(
              'Select the same physical equipment. Recorded snapshots stay unchanged.',
            ),
          ),
          for (final candidate in rows)
            if (candidate.category != null && !candidate.archived)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, candidate),
                child: Text(candidate.name),
              ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    final confirmed = await showBaseCampOperationConfirmation(
      context,
      title: 'LINK EQUIPMENT',
      message: '${row.name} → ${target.name}',
      confirmLabel: 'LINK',
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => _equipment.linkHistoricalOccurrence(
        historicalId: row.id,
        equipmentId: target.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TrainingKineticScaffold(
    appBar: _appBar(context, _kind, kineticTitle: '$_kind EDIT'),
    body: FutureBuilder<List<_MasterRow>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('${snapshot.error}'));
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final kinetic = _usesKineticPresentation(context);
        Widget itemCard(ListTile tile) =>
            kinetic ? _MasterItemCard(child: tile) : tile;
        return ListView(
          padding: AppSpacing.cardPadding,
          children: [
            Text('CUSTOM ${widget.equipment ? 'EQUIPMENT' : 'EXERCISES'}'),
            AppSpacing.gapSM,
            OperationButton(
              icon: Icons.add,
              text: 'ADD $_kind',
              onPressed: _busy ? null : () => _edit(),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            for (final row in snapshot.data!)
              itemCard(
                ListTile(
                  title: Text(row.name),
                  subtitle: Text(
                    [
                      if (row.archived) 'ARCHIVED',
                      if (row.category != null) row.category!.name,
                      if (row.legacyOccurrences > 0 && widget.equipment)
                        '${row.category == null ? 'Unresolved legacy' : 'Linked legacy'} '
                            '${row.legacyOccurrences == 1 ? 'snapshot' : 'snapshots'} '
                            '(${row.legacyOccurrences}) · ${row.id.substring(row.id.length - 8)}',
                      if (row.legacyOccurrences > 0 && !widget.equipment)
                        '${row.legacyOccurrences} recorded sessions',
                    ].join(' · '),
                  ),
                  trailing: PopupMenuButton<String>(
                    enabled: !_busy,
                    onSelected: (value) async {
                      switch (value) {
                        case 'edit':
                          await _edit(row);
                        case 'archive':
                          await _archive(row);
                        case 'delete':
                          await _delete(row);
                        case 'link':
                          await _link(row, snapshot.data!);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text('EDIT $_kind')),
                      PopupMenuItem(
                        value: 'archive',
                        child: Text(row.archived ? 'RESTORE' : 'ARCHIVE'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('DELETE $_kind'),
                      ),
                      if (widget.equipment &&
                          row.category == null &&
                          row.legacyOccurrences > 0 &&
                          !row.archived &&
                          snapshot.data!.any(
                            (v) => v.category != null && !v.archived,
                          ))
                        const PopupMenuItem(
                          value: 'link',
                          child: Text('LINK TO EXISTING EQUIPMENT'),
                        ),
                    ],
                  ),
                ),
              ),
            AppSpacing.gapXL,
            Text('BUILT-IN ${widget.equipment ? 'EQUIPMENT' : 'EXERCISES'}'),
            if (widget.equipment)
              for (final item in builtInEquipment)
                itemCard(
                  ListTile(
                    title: Text(item.displayName),
                    subtitle: Text(item.category.name),
                  ),
                )
            else
              for (final name
                  in defaultTrainingTemplates
                      .expand((v) => v.exercises)
                      .toSet())
                itemCard(ListTile(title: Text(exerciseDisplayName(name)))),
          ],
        );
      },
    ),
  );
}

class _MasterItemCard extends StatelessWidget {
  const _MasterItemCard({required this.child});

  final ListTile child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: DecoratedBox(
      key: const ValueKey('training-master-item-card'),
      decoration: BoxDecoration(
        color: const Color(0xFF101E2D).withValues(alpha: .85),
        border: Border.all(color: const Color(0xFF496275)),
        borderRadius: AppRadius.large,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ListTileTheme(
          data: ListTileTheme.of(context).copyWith(
            contentPadding: EdgeInsets.zero,
            minVerticalPadding: 0,
            minTileHeight: 0,
          ),
          child: child,
        ),
      ),
    ),
  );
}

class _MasterRow {
  const _MasterRow(
    this.id,
    this.name,
    this.archived,
    this.category,
    this.legacyOccurrences,
  );
  final String id;
  final String name;
  final bool archived;
  final EquipmentCategory? category;
  final int legacyOccurrences;
}

bool _usesKineticPresentation(BuildContext context) =>
    !BaseCampPresentation.isActive(context) &&
    PresentationCapabilities.decorationsOf(context);

AppBar _appBar(BuildContext context, String title, {String? kineticTitle}) {
  final kinetic = _usesKineticPresentation(context);
  return operationAppBar(
    context,
    centerTitle: true,
    leading: PresentationCapabilities.staticAppBarOf(context)
        ? const ClassicBackButton()
        : const TrainingLedBackButton(),
    title: PresentationCapabilities.staticAppBarOf(context)
        ? Text(kineticTitle ?? title)
        : TrainingDotMatrixTitle(
            title: kinetic ? kineticTitle ?? title : title,
            fitEntireTitle: kinetic,
          ),
  );
}

Future<({String name, EquipmentCategory? category})?>
showTrainingMasterEditDialog(
  BuildContext context, {
  required String title,
  required String name,
  required bool equipment,
  EquipmentCategory? category,
}) async {
  final controller = TextEditingController(text: name);
  var value = name;
  final result = await showDialog<({String name, EquipmentCategory? category})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OperationTextField(
              controller: controller,
              label: 'NAME',
              onChanged: (text) => setState(() => value = text),
            ),
            if (equipment)
              DropdownButtonFormField<EquipmentCategory>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'CATEGORY'),
                items: [
                  for (final item in EquipmentCategory.values)
                    DropdownMenuItem(value: item, child: Text(item.name)),
                ],
                onChanged: (item) => setState(() => category = item),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: value.trim().isEmpty || (equipment && category == null)
                ? null
                : () => Navigator.pop(context, (
                    name: value.trim(),
                    category: category,
                  )),
            child: const Text('SAVE'),
          ),
        ],
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  return result;
}

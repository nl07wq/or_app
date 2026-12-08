import '../../../core/models/training_equipment_snapshot.dart';
import '../../../core/models/training_exercise.dart';
import '../../../core/models/training_exercise_v2.dart';
import '../../repositories/app_repository_container.dart';
import '../../report_sync/services/report_sync_canonical_service.dart';
import '../models/custom_training_exercise.dart';
import '../repository/indexed_db_custom_training_equipment_repository.dart';
import 'equipment_catalog.dart';
import 'exercise_name_localization.dart';
import 'training_exercise_identity.dart';

class TrainingMasterIdentity {
  const TrainingMasterIdentity._(this._exerciseIds, this._equipmentIds);
  static const empty = TrainingMasterIdentity._({}, {});

  final Map<String, String> _exerciseIds;
  final Map<String, String> _equipmentIds;

  static Future<TrainingMasterIdentity> load([
    AppRepositoryContainer? container,
  ]) async {
    if (container == null && !AppRepositoryRegistry.hasContainer) return empty;
    final source = container ?? AppRepositoryRegistry.container;
    final exercises = await source.customTrainingExercises.findAll();
    final catalog = await IndexedDbCustomTrainingEquipmentRepository(
      source.database,
    ).loadCatalog();
    final aliases = <String, String>{};
    for (final CustomTrainingExercise master in exercises) {
      for (final name in [master.name, ...master.previousNames]) {
        if (isBuiltInTrainingExercise(name)) continue;
        final key = exerciseIdentityKey(name);
        final existing = aliases[key];
        if (existing != null && existing != master.id) {
          throw const FormatException('Conflicting custom exercise identity.');
        }
        aliases[key] = master.id;
      }
    }
    final historical = <String, String>{};
    for (final master in catalog.customById.values) {
      for (final occurrence in master.historicalOccurrences) {
        if (historical.containsKey(occurrence)) {
          throw const FormatException(
            'Conflicting historical equipment association.',
          );
        }
        historical[occurrence] = master.id;
      }
    }
    return TrainingMasterIdentity._(aliases, historical);
  }

  TrainingExerciseIdentity forExercise(
    TrainingExerciseV2 exercise, {
    String? recordId,
    int? index,
  }) {
    final equipment = exercise.equipment;
    String? equipmentId;
    if (equipment != null &&
        recordId != null &&
        index != null &&
        index >= 0 &&
        canonicalEquipmentId(
              catalogId: equipment.catalogId,
              name: equipment.name,
            ) ==
            null) {
      final occurrence = legacyTrainingEquipmentOccurrence(
        recordId,
        'exercise:$index',
        equipment,
      );
      equipmentId = _equipmentIds[occurrence] ?? 'custom-equipment:$occurrence';
    }
    return TrainingExerciseIdentity.v2(
      exercise,
      masterExerciseId:
          _exerciseIds[exerciseIdentityKey(exercise.exerciseName)],
      masterEquipmentId: equipmentId,
    );
  }

  TrainingExerciseIdentity forLegacyExercise(TrainingExercise exercise) =>
      TrainingExerciseIdentity.fromV1(
        exerciseName: exercise.exerciseName,
        equipmentId: exercise.equipmentId,
        masterExerciseId:
            _exerciseIds[exerciseIdentityKey(exercise.exerciseName)],
      );
}

String legacyTrainingEquipmentOccurrence(
  String recordId,
  String slot,
  TrainingEquipmentSnapshot equipment,
) => ReportSyncCanonicalService.digest({
  'recordId': recordId,
  'slot': slot,
  'snapshot': equipment.toJson(),
});

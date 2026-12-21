import '../../../core/data/default_training_templates.dart';
import '../../../core/models/training_equipment_snapshot.dart';
import '../../../core/models/training_exercise_v2.dart';
import '../../../core/models/training_set_v2.dart';
import '../models/training_record_read_model.dart';
import '../models/custom_training_exercise.dart';
import '../models/custom_training_equipment.dart';
import 'equipment_catalog.dart';
import 'exercise_equipment_mapping.dart';
import 'exercise_name_localization.dart';
import 'training_exercise_identity.dart';
import 'training_history_domain_service.dart';
import 'training_master_identity.dart';
import 'training_v2_statistics_service.dart';

enum TrainingBestType { maxWeight, estimatedOneRepMax, maxVolume }

enum TrainingMethod { fullBody, twoSplit, custom }

enum TrainingSplitSession { a, b }

enum TrainingPlanCategory { chest, shoulders, back, legs }

extension TrainingPlanCategoryLabel on TrainingPlanCategory {
  String get label => switch (this) {
    TrainingPlanCategory.chest => '胸',
    TrainingPlanCategory.shoulders => '肩',
    TrainingPlanCategory.back => '背中',
    TrainingPlanCategory.legs => '脚',
  };
}

enum TrainingReferenceMode {
  auto,
  specificSession,
  personalBest,
  recentAverage,
}

class TrainingPlanSelection {
  TrainingPlanSelection({
    required this.method,
    required this.referenceMode,
    required Iterable<String> exerciseOrder,
    this.session = TrainingSplitSession.a,
    this.recordId,
    this.bestType = TrainingBestType.maxWeight,
    this.referenceCount = 3,
    Map<String, TrainingPlanCategory> categories = const {},
  }) : exerciseOrder = List.unmodifiable(exerciseOrder),
       categories = Map.unmodifiable(categories) {
    if (!const [3, 5, 10].contains(referenceCount) ||
        this.exerciseOrder.isEmpty ||
        this.exerciseOrder.any((id) => id.isEmpty) ||
        this.exerciseOrder.toSet().length != this.exerciseOrder.length ||
        (referenceMode == TrainingReferenceMode.specificSession) !=
            (recordId != null && recordId!.isNotEmpty)) {
      throw const FormatException('Incomplete TRAINING PLAN selection.');
    }
  }

  final TrainingMethod method;
  final TrainingReferenceMode referenceMode;
  final List<String> exerciseOrder;
  final TrainingSplitSession session;
  final String? recordId;
  final TrainingBestType bestType;
  final int referenceCount;
  final Map<String, TrainingPlanCategory> categories;

  Map<String, Object?> toJson() => {
    'trainingMethod': method.name,
    'targetSession': method == TrainingMethod.twoSplit ? session.name : null,
    'referenceMode': referenceMode.name,
    'selectedExerciseOrder': exerciseOrder,
    'referenceRecordId': recordId,
    'bestType': bestType.name,
    'referenceCount': referenceCount,
    if (categories.isNotEmpty)
      'categories': categories.map((key, value) => MapEntry(key, value.name)),
  };

  factory TrainingPlanSelection.fromJson(Map<String, Object?> json) =>
      TrainingPlanSelection(
        method: TrainingMethod.values.byName(json['trainingMethod']! as String),
        referenceMode: TrainingReferenceMode.values.byName(
          json['referenceMode']! as String,
        ),
        exerciseOrder: (json['selectedExerciseOrder']! as List).cast<String>(),
        session: TrainingSplitSession.values.byName(
          (json['targetSession'] as String?) ?? 'a',
        ),
        recordId: json['referenceRecordId'] as String?,
        bestType: TrainingBestType.values.byName(json['bestType']! as String),
        referenceCount: json['referenceCount']! as int,
        categories: {
          for (final entry in (json['categories'] as Map? ?? const {}).entries)
            entry.key as String: TrainingPlanCategory.values.byName(
              entry.value as String,
            ),
        },
      );
}

class TrainingPlanExerciseChoice {
  const TrainingPlanExerciseChoice(
    this.name,
    this.equipment, {
    this.masterExerciseId,
  });

  final String name;
  final TrainingEquipmentSnapshot? equipment;
  final String? masterExerciseId;

  TrainingExerciseIdentity get identity =>
      trainingPlanIdentity(name, equipment, masterExerciseId: masterExerciseId);
  String get key => '${identity.exerciseKey}|${identity.equipmentKey}';
  String get label {
    final id = equipment?.catalogId;
    final discriminator = id != null && id.startsWith('custom-equipment:')
        ? ' · ${id.substring(id.length - 8)}'
        : '';
    return '$name — ${equipment?.name ?? 'なし'}$discriminator';
  }

  Map<String, Object?> toJson() => {
    'exerciseIdentity': key,
    'exerciseName': name,
    'equipment': equipment?.toJson(),
  };
}

/// A performed occurrence for a single exercise/equipment identity.
class TrainingReferenceOccurrence {
  const TrainingReferenceOccurrence(
    this.record,
    this.exercise,
    this.statistics,
  );

  final TrainingRecordReadModel record;
  final TrainingExerciseV2 exercise;
  final TrainingV2Statistics statistics;

  ({TrainingSetV2 set, double kg})? get estimatedOneRepMax {
    if (record.recordVersion == 1) return null;
    ({TrainingSetV2 set, double kg})? best;
    for (final set in exercise.sets) {
      final weight = set.weightKg;
      if (set.setType != TrainingSetType.main ||
          !weight.isFinite ||
          weight <= 0 ||
          set.reps < 1 ||
          set.reps > 10) {
        continue;
      }
      final kg = set.reps == 1 ? weight : weight * (1 + set.reps / 30);
      if (!kg.isFinite) continue;
      if (best == null ||
          kg > best.kg ||
          (kg == best.kg && set.setNo < best.set.setNo)) {
        best = (set: set, kg: kg);
      }
    }
    return best;
  }

  Map<String, Object?> toSourceFacts() => {
    'recordId': record.id,
    'operationDate': record.localDate,
    'recordVersion': record.recordVersion,
    'setBasis': record.recordVersion == 1 ? 'legacyUnknown' : 'main',
    'exercise': exercise.toJson(),
  };
}

class TrainingReferenceAverage {
  const TrainingReferenceAverage(this.requested, this.samples);

  final int requested;
  final List<TrainingReferenceOccurrence> samples;

  int get available => samples.length;

  Map<String, Object?>? get derivedStatistics {
    if (samples.isEmpty) return null;
    final main = samples
        .where((sample) => sample.record.recordVersion == 2)
        .toList();
    final legacy = samples
        .where((sample) => sample.record.recordVersion == 1)
        .toList();
    final estimates = [
      for (final sample in samples)
        if (sample.estimatedOneRepMax case final estimate?)
          (recordId: sample.record.id, kg: estimate.kg),
    ];
    double? mean(
      List<TrainingReferenceOccurrence> group,
      num Function(TrainingV2Statistics) metric,
    ) => group.isEmpty
        ? null
        : group.fold<num>(0, (sum, sample) => sum + metric(sample.statistics)) /
              group.length;
    return {
      'averageMainSetTopWeightKg': mean(
        main,
        (value) => value.topSet!.weightKg,
      ),
      'averageMainSetTotalReps': mean(main, (value) => value.totalReps),
      'averageMainSetCount': mean(main, (value) => value.mainSetCount),
      'averageMainSetVolumeKg': mean(main, (value) => value.totalVolume),
      if (legacy.isNotEmpty)
        'legacyUnknownStatistics': {
          'sampleCount': legacy.length,
          'averageTopWeightKg': mean(legacy, (value) => value.topSet!.weightKg),
          'averageTotalReps': mean(legacy, (value) => value.totalReps),
          'averageVolumeKg': mean(legacy, (value) => value.totalVolume),
        },
      'estimatedOneRepMaxKg': estimates.isEmpty
          ? null
          : estimates.fold<double>(0, (sum, estimate) => sum + estimate.kg) /
                estimates.length,
      'estimatedOneRepMaxSampleCount': estimates.length,
      'estimatedOneRepMaxSourceRecordIds': [
        for (final estimate in estimates) estimate.recordId,
      ],
      'estimatedOneRepMaxFormula': 'epley',
    };
  }
}

/// Builds independent references from canonical Training records only.
class TrainingPlanReferenceData {
  TrainingPlanReferenceData(
    Iterable<TrainingRecordReadModel> records,
    this.operationDate, {
    Iterable<CustomTrainingExercise> exerciseMasters = const [],
    Iterable<CustomTrainingEquipment> equipmentMasters = const [],
  }) : _catalog = TrainingEquipmentCatalog(equipmentMasters) {
    final byName = <String, CustomTrainingExercise>{};
    for (final master in exerciseMasters) {
      for (final name in [master.name, ...master.previousNames]) {
        if (isBuiltInTrainingExercise(name)) continue;
        final key = exerciseIdentityKey(name);
        if (byName.containsKey(key) && byName[key]!.id != master.id) {
          throw const FormatException('Conflicting custom exercise identity.');
        }
        byName[key] = master;
      }
    }
    for (final master in exerciseMasters) {
      if (!master.archived && !isBuiltInTrainingExercise(master.name)) {
        _customChoices.add(
          TrainingPlanExerciseChoice(
            master.name,
            null,
            masterExerciseId: master.id,
          ),
        );
      }
    }
    final byEquipmentId = _catalog.customById;
    final byOccurrence = <String, CustomTrainingEquipment>{};
    for (final master in equipmentMasters) {
      for (final occurrence in master.historicalOccurrences) {
        if (byOccurrence.containsKey(occurrence)) {
          throw const FormatException(
            'Conflicting historical equipment identity.',
          );
        }
        byOccurrence[occurrence] = master;
      }
    }
    eligibleRecords =
        records
            .where((record) => record.localDate.compareTo(operationDate) <= 0)
            .toList()
          ..sort(_newestFirst);
    for (final record in eligibleRecords) {
      final session = record.v2Data;
      if (session == null) {
        for (final exercise in record.v1Data!.exercises) {
          if (exercise.sets.isEmpty) continue;
          final id = exercise.equipmentId;
          final master = byName[exerciseIdentityKey(exercise.exerciseName)];
          final equipment = id == null
              ? null
              : TrainingEquipmentSnapshot(
                  catalogId: id,
                  name: equipmentById(id)?.displayName ?? id,
                );
          final choice = TrainingPlanExerciseChoice(
            master?.name ?? exercise.exerciseName,
            equipment,
            masterExerciseId: master?.id,
          );
          _addChoice(choice);
          // V1 has no set type. Keep that uncertainty in the read projection.
          final projected = TrainingExerciseV2.forMigration(
            exerciseName: exercise.exerciseName,
            order: exercise.order,
            equipment: equipment,
            sets: [
              for (final set in exercise.sets)
                TrainingSetV2.forMigration(
                  setNo: set.setNo,
                  setType: TrainingSetType.legacyUnknown,
                  weightKg: set.weight,
                  reps: set.reps,
                ),
            ],
          );
          final sets = projected.sets;
          final top = sets.reduce(
            (a, b) => TrainingV2StatisticsService.isHigherSet(a, b) ? a : b,
          );
          final stats = TrainingV2Statistics(
            mainSetCount: 0,
            totalReps: sets.fold(0, (sum, set) => sum + set.reps),
            totalVolume: sets.fold(
              0.0,
              (sum, set) => sum + set.weightKg * set.reps,
            ),
            averageWeight:
                sets.fold(0.0, (sum, set) => sum + set.weightKg) / sets.length,
            heaviestSet: top,
            topSet: top,
          );
          (_byIdentity[choice.identity] ??= []).add(
            TrainingReferenceOccurrence(record, projected, stats),
          );
        }
        continue;
      }
      for (final (index, exercise) in session.exercises.indexed) {
        if (exercise.sets.isEmpty) continue;
        var equipment = exercise.equipment;
        if (equipment != null &&
            canonicalEquipmentId(
                  catalogId: equipment.catalogId,
                  name: equipment.name,
                ) ==
                null) {
          final occurrence = legacyTrainingEquipmentOccurrence(
            record.id,
            'exercise:$index',
            equipment,
          );
          equipment =
              byOccurrence[occurrence]?.snapshot ??
              TrainingEquipmentSnapshot(
                catalogId: 'custom-equipment:$occurrence',
                name: equipment.name,
              );
        } else if (equipment != null) {
          equipment = byEquipmentId[equipment.catalogId]?.snapshot ?? equipment;
        }
        final master = byName[exerciseIdentityKey(exercise.exerciseName)];
        final choice = TrainingPlanExerciseChoice(
          master?.name ?? exercise.exerciseName,
          equipment,
          masterExerciseId: master?.id,
        );
        _addChoice(choice);
        final identity = choice.identity;
        if (!identity.isValid) continue;
        final statistics = TrainingV2StatisticsService.calculate(exercise);
        if (statistics.mainSetCount == 0) continue;
        (_byIdentity[identity] ??= []).add(
          TrainingReferenceOccurrence(record, exercise, statistics),
        );
      }
    }
  }

  final String operationDate;
  final TrainingEquipmentCatalog _catalog;
  late final List<TrainingRecordReadModel> eligibleRecords;
  final _historicalChoices = <String, TrainingPlanExerciseChoice>{};
  final _customChoices = <TrainingPlanExerciseChoice>[];
  final _byIdentity =
      <TrainingExerciseIdentity, List<TrainingReferenceOccurrence>>{};

  void _addChoice(TrainingPlanExerciseChoice choice) {
    if (choice.identity.isValid) {
      _historicalChoices.putIfAbsent(choice.key, () => choice);
    }
  }

  List<List<TrainingPlanExerciseChoice>> choices(
    TrainingMethod method,
    TrainingSplitSession session, {
    Map<String, TrainingPlanCategory> categories = const {},
  }) {
    if (method == TrainingMethod.custom) {
      return [_historicalChoices.values.toList(growable: false)];
    }
    if (method == TrainingMethod.twoSplit) {
      final wanted = session == TrainingSplitSession.a
          ? [TrainingPlanCategory.chest, TrainingPlanCategory.shoulders]
          : [TrainingPlanCategory.back, TrainingPlanCategory.legs];
      return [
        for (final category in wanted) _categoryChoices(category, categories),
      ];
    }
    final groups = switch (method) {
      TrainingMethod.fullBody =>
        defaultTrainingTemplates
            .singleWhere((template) => template.name == 'Upper Body')
            .exercises
            .map((name) => [name]),
      TrainingMethod.twoSplit => throw StateError('Use split categories.'),
      TrainingMethod.custom => throw StateError('CUSTOM requires history.'),
    };
    return [for (final group in groups) _groupChoices(group)];
  }

  static TrainingPlanCategory? categoryFor(TrainingPlanExerciseChoice choice) {
    final targets = ExerciseMuscleRegistry.resolveExerciseKey(
      exerciseIdentityKey(choice.name),
    )?.targetMuscles;
    if (targets == null) return null;
    if (targets.contains(MuscleGroup.chest)) return TrainingPlanCategory.chest;
    if (targets.contains(MuscleGroup.shoulders)) {
      return TrainingPlanCategory.shoulders;
    }
    if (targets.any(
      {MuscleGroup.lats, MuscleGroup.trapezius, MuscleGroup.back}.contains,
    )) {
      return TrainingPlanCategory.back;
    }
    if (targets.any(
      {
        MuscleGroup.quadriceps,
        MuscleGroup.hamstrings,
        MuscleGroup.glutes,
        MuscleGroup.calves,
      }.contains,
    )) {
      return TrainingPlanCategory.legs;
    }
    return null;
  }

  List<TrainingPlanExerciseChoice> get unclassifiedChoices => {
    for (final choice in [..._historicalChoices.values, ..._customChoices])
      if (_canAssignCategory(choice)) choice.key: choice,
  }.values.toList(growable: false);

  static bool _canAssignCategory(TrainingPlanExerciseChoice choice) =>
      ExerciseMuscleRegistry.resolveExerciseKey(
        exerciseIdentityKey(choice.name),
      ) ==
      null;

  List<TrainingPlanExerciseChoice> _categoryChoices(
    TrainingPlanCategory category,
    Map<String, TrainingPlanCategory> categories,
  ) {
    final result = <String, TrainingPlanExerciseChoice>{};
    for (final name in builtInTrainingExerciseNames) {
      final base = TrainingPlanExerciseChoice(name, null);
      if (categoryFor(base) != category) continue;
      for (final choice in [
        base,
        for (final equipment in _catalog.selectable(compatibleEquipment(name)))
          TrainingPlanExerciseChoice(name, equipment),
      ]) {
        result[choice.key] = choice;
      }
    }
    for (final choice in [..._historicalChoices.values, ..._customChoices]) {
      if ((categoryFor(choice) ??
              (_canAssignCategory(choice) ? categories[choice.key] : null)) ==
          category) {
        result[choice.key] = choice;
      }
    }
    return result.values.toList(growable: false);
  }

  List<TrainingPlanExerciseChoice> _groupChoices(List<String> group) {
    final exerciseKeys = group.map(exerciseIdentityKey).toSet();
    final result = <String, TrainingPlanExerciseChoice>{
      for (final choice in _historicalChoices.values)
        if (exerciseKeys.contains(choice.identity.exerciseKey))
          choice.key: choice,
    };
    for (final name in group) {
      for (final choice in [
        TrainingPlanExerciseChoice(name, null),
        for (final equipment in _catalog.selectable(compatibleEquipment(name)))
          TrainingPlanExerciseChoice(name, equipment),
      ]) {
        result.putIfAbsent(choice.key, () => choice);
      }
    }
    return result.values.toList(growable: false);
  }

  List<TrainingPlanExerciseChoice> resolve(TrainingPlanSelection selection) {
    final groups = choices(
      selection.method,
      selection.session,
      categories: selection.categories,
    );
    final custom = selection.method == TrainingMethod.custom;
    if (!custom && selection.exerciseOrder.length != groups.length) {
      throw const FormatException('Select each required exercise.');
    }
    return [
      for (final (index, id) in selection.exerciseOrder.indexed)
        (custom ? groups.single : groups[index]).firstWhere(
          (choice) => choice.key == id,
          orElse: () => throw const FormatException(
            'Selected exercise/equipment identity is unavailable.',
          ),
        ),
    ];
  }

  List<TrainingReferenceOccurrence> latest(TrainingExerciseIdentity identity) =>
      (_byIdentity[identity] ?? const []).take(1).toList(growable: false);

  List<TrainingReferenceOccurrence> fromSession(
    TrainingExerciseIdentity identity,
    String? recordId,
  ) => (_byIdentity[identity] ?? const [])
      .where((occurrence) => occurrence.record.id == recordId)
      .toList(growable: false);

  TrainingReferenceOccurrence? best(
    TrainingExerciseIdentity identity,
    TrainingBestType type,
  ) {
    final occurrences = _byIdentity[identity];
    if (occurrences == null) return null;
    double? score(TrainingReferenceOccurrence candidate) => switch (type) {
      TrainingBestType.maxWeight => candidate.statistics.topSet!.weightKg,
      TrainingBestType.estimatedOneRepMax => candidate.estimatedOneRepMax?.kg,
      TrainingBestType.maxVolume => candidate.statistics.totalVolume,
    };
    TrainingReferenceOccurrence? highest;
    double? highestScore;
    for (final candidate in occurrences) {
      final candidateScore = score(candidate);
      if (candidateScore == null) continue;
      if (highestScore == null || candidateScore > highestScore) {
        highest = candidate;
        highestScore = candidateScore;
      }
    }
    return highest;
  }

  TrainingReferenceAverage average(
    TrainingExerciseIdentity identity,
    int count,
  ) {
    if (!const [3, 5, 10].contains(count)) {
      throw ArgumentError.value(count, 'count', 'Expected 3, 5, or 10.');
    }
    return TrainingReferenceAverage(
      count,
      List.unmodifiable((_byIdentity[identity] ?? const []).take(count)),
    );
  }

  static int _newestFirst(
    TrainingRecordReadModel first,
    TrainingRecordReadModel second,
  ) {
    final date = second.localDate.compareTo(first.localDate);
    if (date != 0) return date;
    DateTime timestamp(TrainingRecordReadModel record) =>
        DateTime.tryParse(record.v2Data?.startTime ?? '') ??
        record.sortDateTime;
    final time = timestamp(second).compareTo(timestamp(first));
    return time == 0 ? first.id.compareTo(second.id) : time;
  }
}

TrainingExerciseIdentity trainingPlanIdentity(
  String name,
  TrainingEquipmentSnapshot? equipment, {
  String? masterExerciseId,
}) => TrainingExerciseIdentity.v2(
  TrainingExerciseV2(exerciseName: name, order: 1, equipment: equipment),
  masterExerciseId: masterExerciseId,
);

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
import 'training_master_identity.dart';
import 'training_v2_statistics_service.dart';

enum TrainingBestType { maxWeight, estimatedOneRepMax, maxVolume }

enum TrainingMethod { fullBody, twoSplit, custom }

enum TrainingSplitSession { a, b }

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
  }) : exerciseOrder = List.unmodifiable(exerciseOrder) {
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

  Map<String, Object?> toJson() => {
    'trainingMethod': method.name,
    'targetSession': method == TrainingMethod.twoSplit ? session.name : null,
    'referenceMode': referenceMode.name,
    'selectedExerciseOrder': exerciseOrder,
    'referenceRecordId': recordId,
    'bestType': bestType.name,
    'referenceCount': referenceCount,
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
    final estimates = [
      for (final sample in samples)
        if (sample.estimatedOneRepMax case final estimate?)
          (recordId: sample.record.id, kg: estimate.kg),
    ];
    double mean(num Function(TrainingV2Statistics) metric) =>
        samples.fold<num>(0, (sum, sample) => sum + metric(sample.statistics)) /
        available;
    return {
      'averageMainSetTopWeightKg': mean((value) => value.topSet!.weightKg),
      'averageMainSetTotalReps': mean((value) => value.totalReps),
      'averageMainSetCount': mean((value) => value.mainSetCount),
      'averageMainSetVolumeKg': mean((value) => value.totalVolume),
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
  }) {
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
    final byEquipmentId = {
      for (final master in equipmentMasters) master.id: master,
    };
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
          _addChoice(
            TrainingPlanExerciseChoice(
              master?.name ?? exercise.exerciseName,
              id == null
                  ? null
                  : TrainingEquipmentSnapshot(
                      catalogId: id,
                      name: equipmentById(id)?.displayName ?? id,
                    ),
              masterExerciseId: master?.id,
            ),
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
  late final List<TrainingRecordReadModel> eligibleRecords;
  final _historicalChoices = <String, TrainingPlanExerciseChoice>{};
  final _byIdentity =
      <TrainingExerciseIdentity, List<TrainingReferenceOccurrence>>{};

  void _addChoice(TrainingPlanExerciseChoice choice) {
    if (choice.identity.isValid) {
      _historicalChoices.putIfAbsent(choice.key, () => choice);
    }
  }

  List<List<TrainingPlanExerciseChoice>> choices(
    TrainingMethod method,
    TrainingSplitSession session,
  ) {
    if (method == TrainingMethod.custom) {
      return [_historicalChoices.values.toList(growable: false)];
    }
    final groups = switch (method) {
      TrainingMethod.fullBody =>
        defaultTrainingTemplates
            .singleWhere((template) => template.name == 'Upper Body')
            .exercises
            .map((name) => [name]),
      TrainingMethod.twoSplit when session == TrainingSplitSession.a => const [
        ['ベンチプレス'],
        ['ショルダープレス'],
      ],
      TrainingMethod.twoSplit => const [
        ['ラットプルダウン'],
        ['スクワット', 'ハックスクワット'],
      ],
      TrainingMethod.custom => throw StateError('CUSTOM requires history.'),
    };
    return [for (final group in groups) _groupChoices(group)];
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
        for (final equipment in compatibleEquipment(name))
          TrainingPlanExerciseChoice(
            name,
            TrainingEquipmentSnapshot(
              catalogId: equipment.id,
              name: equipment.displayName,
            ),
          ),
      ]) {
        result.putIfAbsent(choice.key, () => choice);
      }
    }
    return result.values.toList(growable: false);
  }

  List<TrainingPlanExerciseChoice> resolve(TrainingPlanSelection selection) {
    final groups = choices(selection.method, selection.session);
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

import 'dart:convert';

import '../../../core/data/default_training_templates.dart';
import '../../../core/models/training_equipment_snapshot.dart';
import '../../../core/models/training_exercise.dart';
import '../../../core/models/training_exercise_v2.dart';
import '../../../core/models/training_set_v2.dart';
import '../../report_sync/models/report_sync_envelope.dart';
import '../../report_sync/models/report_sync_issue.dart';
import '../../report_sync/services/report_sync_canonical_service.dart';
import '../../repositories/app_repository_container.dart';
import '../../training_analysis/models/training_analysis_report.dart';
import '../../training_analysis/services/training_analysis_service.dart';
import '../models/active_training_draft.dart';
import '../models/training_plan_proposal.dart';
import '../models/training_record_read_model.dart';
import '../repository/active_training_draft_repository.dart';
import '../repository/indexed_db_active_training_draft_repository.dart';
import '../repository/indexed_db_custom_training_equipment_repository.dart';
import 'equipment_catalog.dart';
import 'training_exercise_identity.dart';
import 'training_plan_reference_data.dart';

class TrainingPlanPreparation {
  const TrainingPlanPreparation({
    required this.operationDate,
    required this.sourceDigest,
    required this.prompt,
    required this.reference,
    required this.referenceCandidates,
  });

  final String operationDate;
  final String sourceDigest;
  final String prompt;
  final TrainingPlanReferenceCandidate? reference;
  final List<TrainingPlanReferenceCandidate> referenceCandidates;
}

class TrainingPlanReferenceCandidate {
  const TrainingPlanReferenceCandidate({
    required this.recordId,
    required this.operationDate,
    required this.exerciseNames,
  });

  final String recordId;
  final String operationDate;
  final List<String> exerciseNames;

  String get summary => exerciseNames.join(' / ');
}

class TrainingPlanPreview {
  const TrainingPlanPreview({
    required this.response,
    required this.plan,
    required this.sourceDigest,
    required this.referenceOperationDate,
  });

  final ReportSyncEnvelope response;
  final TrainingPlanProposal plan;
  final String sourceDigest;
  final String? referenceOperationDate;
}

class TrainingPlanService {
  TrainingPlanService({
    AppRepositoryContainer? container,
    ActiveTrainingDraftRepository? draftRepository,
    DateTime Function()? clock,
  }) : _containerOverride = container,
       _draftRepositoryOverride = draftRepository,
       _clock = clock ?? DateTime.now;

  final AppRepositoryContainer? _containerOverride;
  final ActiveTrainingDraftRepository? _draftRepositoryOverride;
  final DateTime Function() _clock;

  Future<TrainingPlanReferenceData> referenceData() async {
    final date =
        (await _container.operationState.requireCurrent()).operationDate;
    return TrainingPlanReferenceData(
      await _container.training.findAllRecords(),
      date.value,
      exerciseMasters: await _container.customTrainingExercises.findAll(),
      equipmentMasters: await IndexedDbCustomTrainingEquipmentRepository(
        _container.database,
      ).findAll(),
    );
  }

  Future<Map<String, Object?>> describe(TrainingPlanSelection selection) async {
    final data = await referenceData();
    final date = data.operationDate;
    final exercises = data.resolve(selection);
    final strength = data.eligibleRecords.where(
      (record) => record.strengthTrainingPerformed,
    );
    final reference = switch (selection.referenceMode) {
      TrainingReferenceMode.specificSession =>
        strength.where((record) => record.id == selection.recordId).firstOrNull,
      _ => null,
    };
    if (selection.referenceMode == TrainingReferenceMode.specificSession &&
        reference == null) {
      throw const FormatException('Selected Strength session is unavailable.');
    }
    final sources = <String, TrainingRecordReadModel>{};
    final references = <Map<String, Object?>>[];
    for (final exercise in exercises) {
      final average =
          selection.referenceMode == TrainingReferenceMode.recentAverage
          ? data.average(exercise.identity, selection.referenceCount)
          : null;
      final best = selection.referenceMode == TrainingReferenceMode.personalBest
          ? data.best(exercise.identity, selection.bestType)
          : null;
      final samples = switch (selection.referenceMode) {
        TrainingReferenceMode.auto => data.latest(exercise.identity),
        TrainingReferenceMode.specificSession => data.fromSession(
          exercise.identity,
          reference?.id,
        ),
        TrainingReferenceMode.personalBest =>
          best == null ? <TrainingReferenceOccurrence>[] : [best],
        TrainingReferenceMode.recentAverage => average!.samples,
      };
      final useEstimate =
          selection.referenceMode == TrainingReferenceMode.personalBest &&
          selection.bestType == TrainingBestType.estimatedOneRepMax;
      final estimate = useEstimate ? best?.estimatedOneRepMax : null;
      for (final sample in samples) {
        sources[sample.record.id] = sample.record;
      }
      references.add({
        ...exercise.toJson(),
        'requested': average?.requested ?? 1,
        'available': samples.length,
        'referenceMode': selection.referenceMode.name,
        'referenceDates': [
          for (final sample in samples) sample.record.localDate,
        ],
        'sourceRecordIds': [for (final sample in samples) sample.record.id],
        'recordFormats': [
          for (final sample in samples) sample.record.recordVersion,
        ],
        if (best != null)
          'derivedBestScore': switch (selection.bestType) {
            TrainingBestType.maxWeight => best.statistics.topSet!.weightKg,
            TrainingBestType.maxVolume => best.statistics.totalVolume,
            TrainingBestType.estimatedOneRepMax => estimate?.kg,
          },
        if (useEstimate)
          'estimatedOneRepMax': estimate == null
              ? null
              : {
                  'formula': 'epley',
                  'estimatedKg': estimate.kg,
                  'recordId': best!.record.id,
                  'operationDate': best.record.localDate,
                  'exerciseOrder': best.exercise.order,
                  'setNo': estimate.set.setNo,
                  'actualWeightKg': estimate.set.weightKg,
                  'actualReps': estimate.set.reps,
                },
        'occurrences': samples.map((value) => value.toSourceFacts()).toList(),
        'derivedStatistics': average?.derivedStatistics,
      });
    }
    return {
      ...selection.toJson(),
      if (selection.referenceMode == TrainingReferenceMode.recentAverage ||
          (selection.referenceMode == TrainingReferenceMode.personalBest &&
              selection.bestType == TrainingBestType.estimatedOneRepMax))
        'estimatedOneRepMaxFormula': 'epley',
      'operationDate': date,
      'selectedExerciseIdentities': selection.exerciseOrder,
      'availableExercises': exercises.map((value) => value.toJson()).toList(),
      'referenceOperationDate': reference?.localDate,
      'sourceRecordIds': sources.keys.toList(),
      'exerciseReferences': references,
      'originalSourceFacts': sources.values.map(_recordFact).toList(),
    };
  }

  Future<String> prepareSelection(TrainingPlanSelection selection) async {
    final facts = await describe(selection);
    final sourceDigest = ReportSyncCanonicalService.digest(facts);
    final date = facts['operationDate']! as String;
    final timestamp = _clock().toUtc();
    final requestId =
        'training-plan-request:${timestamp.microsecondsSinceEpoch}-'
        '${sourceDigest.substring(0, 12)}';
    final payload = <String, Object?>{
      'planContractVersion': 2,
      'operationDate': date,
      'sourceDigest': sourceDigest,
      'facts': facts,
    };
    final request = _container.reportSyncCodec.create(
      direction: ReportSyncDirection.request,
      exchangeType: ReportSyncExchangeType.trainingPlan,
      exchangeId: requestId,
      requestId: requestId,
      operationDate: date,
      createdAt: timestamp,
      requestDigest: ReportSyncCanonicalService.digest(payload),
      confirmationDigest: null,
      payload: payload,
    );
    if (await _container.reportSyncHistory.readById(requestId) == null) {
      await _container.reportSyncPersistence.recordRequest(request);
    }
    return _prompt(request, sourceDigest);
  }

  AppRepositoryContainer get _container =>
      _containerOverride ?? AppRepositoryRegistry.container;

  ActiveTrainingDraftRepository get _draftRepository =>
      _draftRepositoryOverride ??
      IndexedDbActiveTrainingDraftRepository(_container.database);

  Future<TrainingPlanPreparation> prepare({String? targetRecordId}) async {
    final package = await _factPackage(targetRecordId: targetRecordId);
    final operationDate = package['operationDate']! as String;
    final strengthReference = package['latestStrengthReference'] as Map?;
    final sourceRecordId = strengthReference?['recordId'] as String?;
    final records = (await _container.training.findAllRecords()).toList()
      ..sort((a, b) => b.sortDateTime.compareTo(a.sortDateTime));
    final referenceCandidates = records
        .where((record) => record.strengthTrainingPerformed)
        .map(_referenceCandidate)
        .toList(growable: false);
    final sourceDigest = _sourceDigest(package);
    final timestamp = _clock().toUtc();
    final requestId =
        'training-plan-request:${timestamp.microsecondsSinceEpoch}-'
        '${sourceDigest.substring(0, 12)}';
    final payload = <String, Object?>{
      'operationDate': operationDate,
      'sourceRecordId': sourceRecordId,
      'sourceDigest': sourceDigest,
      'facts': package,
    };
    final request = _container.reportSyncCodec.create(
      direction: ReportSyncDirection.request,
      exchangeType: ReportSyncExchangeType.trainingPlan,
      exchangeId: requestId,
      requestId: requestId,
      operationDate: operationDate,
      createdAt: timestamp,
      requestDigest: ReportSyncCanonicalService.digest(payload),
      confirmationDigest: null,
      payload: payload,
    );
    await _container.reportSyncPersistence.recordRequest(request);
    return TrainingPlanPreparation(
      operationDate: operationDate,
      sourceDigest: sourceDigest,
      prompt: _prompt(request, sourceDigest),
      reference: sourceRecordId == null
          ? null
          : referenceCandidates.singleWhere(
              (candidate) => candidate.recordId == sourceRecordId,
            ),
      referenceCandidates: referenceCandidates,
    );
  }

  Future<TrainingPlanPreview> preview(
    String rawResponse, {
    TrainingPlanSelection? expectedSelection,
    bool requireSelection = false,
  }) async {
    final response = _container.reportSyncCodec.decode(rawResponse.trim());
    if (response.direction != ReportSyncDirection.response ||
        response.exchangeType != ReportSyncExchangeType.trainingPlan ||
        response.schemaVersion != ReportSyncEnvelope.importSchemaVersion2) {
      throw const ReportSyncException(
        ReportSyncIssueCode.exchangeTypeMismatch,
        'TRAINING PLAN response required.',
      );
    }
    final expectedOperationDate =
        (await _container.operationState.requireCurrent()).operationDate.value;
    await _container.reportSyncValidator.validateResponse(
      response,
      expectedOperationDate: expectedOperationDate,
    );
    final extended = response.payload['planContractVersion'] == 2;
    if (extended && requireSelection && expectedSelection == null) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'TRAINING PLAN selection is incomplete.',
      );
    }
    final sourceRecordId = response.payload['sourceRecordId'] as String?;
    final currentFacts = extended
        ? await _verifiedSelectionFacts(response, expectedSelection)
        : await _factPackage(targetRecordId: sourceRecordId);
    final expectedSourceRecordId =
        (currentFacts['latestStrengthReference'] as Map?)?['recordId']
            as String?;
    if (!extended && sourceRecordId != expectedSourceRecordId) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'Training Plan source identity changed.',
      );
    }
    final currentDigest = extended
        ? ReportSyncCanonicalService.digest(currentFacts)
        : _sourceDigest(currentFacts);
    if (response.payload['sourceDigest'] != currentDigest) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'Training facts changed after Prompt generation.',
      );
    }
    final allowed = extended
        ? {
            for (final raw in currentFacts['availableExercises']! as List)
              raw['exerciseIdentity'] as String: _AllowedExercise(
                raw['exerciseIdentity'] as String,
                raw['exerciseName'] as String,
                raw['equipment'] == null
                    ? null
                    : TrainingEquipmentSnapshot.fromJson(
                        Map<String, Object?>.from(raw['equipment'] as Map),
                      ),
              ),
          }
        : await _allowedExercises(await _container.training.findAllRecords());
    final rawPlan = Map<String, Object?>.from(response.payload['plan'] as Map);
    final planType = rawPlan['planType'] == null
        ? TrainingPlanType.training
        : TrainingPlanType.fromStableId(rawPlan['planType']! as String);
    final exercises = <TrainingPlanExercise>[];
    for (final rawExercise in rawPlan['exercises'] as List) {
      final value = Map<String, Object?>.from(rawExercise as Map);
      final identity = value['exerciseIdentity']! as String;
      final source = allowed[identity];
      if (source == null || source.name != value['exerciseName']) {
        throw const ReportSyncException(
          ReportSyncIssueCode.integrityFailure,
          'Unknown Training Plan exercise identity.',
        );
      }
      final sets = <TrainingPlanSet>[];
      for (final rawSet in value['sets'] as List) {
        final set = Map<String, Object?>.from(rawSet as Map);
        sets.add(
          TrainingPlanSet(
            order: set['order']! as int,
            setType: TrainingSetType.fromStableId(set['setType']! as String),
            plannedWeightKg: (set['plannedWeightKg']! as num).toDouble(),
            targetMinReps: set['targetMinReps']! as int,
            targetMaxReps: set['targetMaxReps']! as int,
            restAfterSeconds: set['restAfterSeconds'] as int?,
          ),
        );
      }
      exercises.add(
        TrainingPlanExercise(
          identity: identity,
          name: source.name,
          equipment: source.equipment,
          sets: sets,
        ),
      );
    }
    if (extended &&
        planType == TrainingPlanType.training &&
        jsonEncode(exercises.map((exercise) => exercise.identity).toList()) !=
            jsonEncode(currentFacts['selectedExerciseOrder'])) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'TRAINING PLAN exercise composition or order changed.',
      );
    }
    return TrainingPlanPreview(
      response: response,
      sourceDigest: currentDigest,
      referenceOperationDate: extended
          ? currentFacts['referenceOperationDate'] as String?
          : (currentFacts['latestStrengthReference'] as Map?)?['operationDate']
                as String?,
      plan: TrainingPlanProposal(
        operationDate: response.operationDate,
        planType: planType,
        exercises: exercises,
        note: rawPlan['note'] as String?,
      ),
    );
  }

  Future<Map<String, Object?>> _verifiedSelectionFacts(
    ReportSyncEnvelope response,
    TrainingPlanSelection? expectedSelection,
  ) async {
    final request = await _container.reportSyncHistory.readById(
      response.requestId!,
    );
    final payload = request?.trainingPlanRequest;
    if (request == null ||
        payload == null ||
        request.requestDigest != response.requestDigest ||
        request.operationDate != response.operationDate ||
        request.startedAt != response.createdAt ||
        payload['sourceDigest'] != response.payload['sourceDigest']) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'Authoritative TRAINING PLAN request does not match the response.',
      );
    }
    final selection = TrainingPlanSelection.fromJson(
      Map<String, Object?>.from(payload['facts']! as Map),
    );
    if (expectedSelection != null &&
        ReportSyncCanonicalService.digest(selection.toJson()) !=
            ReportSyncCanonicalService.digest(expectedSelection.toJson())) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'TRAINING PLAN selection changed after the prompt was copied.',
      );
    }
    return describe(selection);
  }

  Future<ActiveTrainingDraft> apply(TrainingPlanPreview preview) async {
    if (preview.plan.planType == TrainingPlanType.rest) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'REST PLAN cannot create an Active Training Draft.',
      );
    }
    final sourceRecordId =
        preview.response.payload['sourceRecordId'] as String?;
    final extended = preview.response.payload['planContractVersion'] == 2;
    if (extended) {
      preview = await this.preview(
        _container.reportSyncCodec.encode(preview.response),
      );
    }
    if (!extended &&
        _sourceDigest(await _factPackage(targetRecordId: sourceRecordId)) !=
            preview.sourceDigest) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'Training facts changed after validation.',
      );
    }
    final existing = await _draftRepository.findByOperationDate(
      preview.plan.operationDate,
    );
    if (existing?.startTime != null) {
      throw const ReportSyncException(
        ReportSyncIssueCode.integrityFailure,
        'An active Training Session cannot be replaced by a plan.',
      );
    }
    final customIds = preview.plan.exercises
        .map((exercise) => exercise.equipment?.catalogId)
        .whereType<String>()
        .where(TrainingEquipmentCatalog.isCustomId)
        .toSet();
    if (customIds.isNotEmpty) {
      final catalog = await IndexedDbCustomTrainingEquipmentRepository(
        _container.database,
      ).loadCatalog();
      if (!customIds.every(catalog.isActiveCustom)) {
        throw const ReportSyncException(
          ReportSyncIssueCode.integrityFailure,
          'Custom Equipment is unavailable. Select an active Equipment master.',
        );
      }
    }
    final draft = ActiveTrainingDraft(
      operationDate: preview.plan.operationDate,
      entryState: _entryState(preview),
    );
    await _draftRepository.save(draft);
    return (await _draftRepository.findByOperationDate(
      preview.plan.operationDate,
    ))!;
  }

  Future<Map<String, Object?>> _factPackage({String? targetRecordId}) async {
    final state = await _container.operationState.requireCurrent();
    final records = (await _container.training.findAllRecords()).toList()
      ..sort((a, b) => b.sortDateTime.compareTo(a.sortDateTime));
    final latestTrainingRecord = records.isEmpty ? null : records.first;
    TrainingRecordReadModel? strengthReference;
    if (targetRecordId != null) {
      strengthReference = await _container.training.findRecordById(
        targetRecordId,
      );
      if (strengthReference == null) {
        throw const ReportSyncException(
          ReportSyncIssueCode.integrityFailure,
          'Target Training Record does not exist.',
        );
      }
      if (!strengthReference.strengthTrainingPerformed) {
        throw const ReportSyncException(
          ReportSyncIssueCode.integrityFailure,
          'Selected Training Record is not an eligible Strength reference.',
        );
      }
    } else {
      for (final record in records) {
        if (record.strengthTrainingPerformed) {
          strengthReference = record;
          break;
        }
      }
    }
    final allowed = await _allowedExercises(records);
    final latestAnalysis = strengthReference == null
        ? null
        : await _currentAnalysisFor(strengthReference);
    return {
      'operationDate': state.operationDate.value,
      'referenceMode': targetRecordId == null ? 'auto' : 'selected',
      'latestTrainingRecord': latestTrainingRecord == null
          ? null
          : _recordFact(latestTrainingRecord),
      'latestStrengthReference': strengthReference == null
          ? null
          : _recordFact(strengthReference),
      'comparisons': strengthReference == null
          ? <Object?>[]
          : [
              for (final exercise in _exerciseFacts(strengthReference))
                {
                  'exerciseIdentity': exercise.identity,
                  'exerciseName': exercise.name,
                  'previous': _comparables(
                    records,
                    strengthReference,
                    exercise,
                  ),
                },
            ],
      'latestAnalysis': latestAnalysis?.toJson(),
      'availableExercises': [
        for (final value in allowed.values)
          {
            'exerciseIdentity': value.identity,
            'exerciseName': value.name,
            'equipment': value.equipment?.toJson(),
          },
      ],
    };
  }

  Future<TrainingAnalysis?> _currentAnalysisFor(
    TrainingRecordReadModel reference,
  ) async {
    final report = await _container.trainingAnalysisReports.read(reference.id);
    if (report == null) return null;
    final isCurrent = await TrainingAnalysisService(
      container: _container,
    ).isCurrent(report);
    return isCurrent ? report.analysis : null;
  }

  /// `referenceMode` describes the page selection, not a Formal Training fact.
  /// The response carries the resolved source record identity; it cannot
  /// distinguish AUTO from an explicit selection of that same record. Keeping
  /// this transient UI mode out of the source digest makes both paths compare
  /// the identical Formal fact package without weakening stale-fact checks.
  String _sourceDigest(Map<String, Object?> package) {
    final integrityFacts = Map<String, Object?>.from(package)
      ..remove('referenceMode');
    return ReportSyncCanonicalService.digest(integrityFacts);
  }

  Future<Map<String, _AllowedExercise>> _allowedExercises(
    List<TrainingRecordReadModel> records,
  ) async {
    final values = <String, _AllowedExercise>{};
    void add(String name, TrainingEquipmentSnapshot? equipment) {
      final exercise = TrainingExerciseV2(
        exerciseName: name,
        order: 1,
        equipment: equipment,
      );
      final identity = _identity(TrainingExerciseIdentity.v2(exercise));
      values.putIfAbsent(
        identity,
        () => _AllowedExercise(identity, name, equipment),
      );
    }

    for (final record in records) {
      if (record.v2Data != null) {
        for (final exercise in record.v2Data!.exercises) {
          add(exercise.exerciseName, exercise.equipment);
        }
      } else {
        for (final exercise in record.v1Data!.exercises) {
          final equipment = equipmentById(exercise.equipmentId);
          add(
            exercise.exerciseName,
            equipment == null
                ? null
                : TrainingEquipmentSnapshot(
                    catalogId: equipment.id,
                    name: equipment.displayName,
                  ),
          );
        }
      }
    }
    for (final template in defaultTrainingTemplates) {
      for (final name in template.exercises) {
        add(name, null);
      }
    }
    for (final custom in await _container.customTrainingExercises.findAll()) {
      add(custom.name, null);
    }
    return values;
  }

  List<Map<String, Object?>> _comparables(
    List<TrainingRecordReadModel> records,
    TrainingRecordReadModel target,
    _PlanExerciseFact current,
  ) {
    final result = <Map<String, Object?>>[];
    for (final record in records) {
      if (record.id == target.id ||
          !record.sortDateTime.isBefore(target.sortDateTime)) {
        continue;
      }
      for (final exercise in _exerciseFacts(record)) {
        if (exercise.identity != current.identity) continue;
        result.add({
          'recordId': record.id,
          'operationDate': record.localDate,
          'elapsedDays': DateTime.parse(
            target.localDate,
          ).difference(DateTime.parse(record.localDate)).inDays,
          'weightTrendKg': current.topWeightKg - exercise.topWeightKg,
          'repTrend': current.totalReps - exercise.totalReps,
          'setTrend': current.setCount - exercise.setCount,
          'volumeTrendKg': current.volumeKg - exercise.volumeKg,
          'fact': exercise.fact,
        });
        break;
      }
      if (result.length == 5) break;
    }
    return result;
  }

  List<_PlanExerciseFact> _exerciseFacts(TrainingRecordReadModel record) =>
      record.v2Data != null
      ? [
          for (final exercise in record.v2Data!.exercises)
            _PlanExerciseFact.v2(exercise),
        ]
      : [
          for (final exercise in record.v1Data!.exercises)
            _PlanExerciseFact.v1(exercise),
        ];

  Map<String, Object?> _recordFact(TrainingRecordReadModel record) => {
    'recordId': record.id,
    'recordVersion': record.recordVersion,
    'operationDate': record.localDate,
    'session': record.v2Data?.toJson() ?? record.v1Data!.toJson(),
  };

  TrainingPlanReferenceCandidate _referenceCandidate(
    TrainingRecordReadModel record,
  ) => TrainingPlanReferenceCandidate(
    recordId: record.id,
    operationDate: record.localDate,
    exerciseNames: _exerciseFacts(
      record,
    ).map((exercise) => exercise.name).take(3).toList(growable: false),
  );

  Map<String, Object?> _entryState(TrainingPlanPreview preview) {
    final importedAtMicros = DateTime.now().microsecondsSinceEpoch;
    return {
      'sessionName': '',
      'sessionMemo': '',
      'overallEvaluation': '',
      'sessionGrade': null,
      'dynamicStretchCompleted': null,
      'cooldownStretchCompleted': null,
      'planMetadata': {
        'exchangeId': preview.response.exchangeId,
        'sourceDigest': preview.sourceDigest,
        'sourceRecordId': preview.response.payload['sourceRecordId'],
        'sourceOperationDate': preview.referenceOperationDate,
        'note': preview.plan.note,
      },
      // V2 draft-only plan cassette.  Materialized exercise slots remain
      // disposable execution state; this is the prescribed authority.
      'planAuthorityVersion': 2,
      'planAuthority': {
        'items': [
          for (final exercise in preview.plan.exercises)
            {
              'planItemId': exercise.identity,
              'exerciseIdentity': exercise.identity,
              'exerciseName': exercise.name,
              'equipment': exercise.equipment?.toJson(),
              'planSlots': [
                for (final (index, set) in exercise.sets.indexed)
                  {
                    'index': index,
                    'setType': set.setType.stableId,
                    'plannedWeightKg': set.plannedWeightKg,
                    'targetMinReps': set.targetMinReps,
                    'targetMaxReps': set.targetMaxReps,
                    'restAfterSeconds': set.restAfterSeconds,
                  },
              ],
              'attachedExerciseInstanceId':
                  'plan-exercise-${preview.response.exchangeId}-${exercise.identity}',
            },
        ],
      },
      'exercises': [
        for (final exercise in preview.plan.exercises)
          {
            'instanceId':
                'plan-exercise-${preview.response.exchangeId}-${exercise.identity}',
            'createdAtMicros': importedAtMicros,
            'exerciseIdentity': exercise.identity,
            'exerciseName': exercise.name,
            'equipment': exercise.equipment?.toJson(),
            'equipmentSelectionMade': true,
            'evaluation': '',
            'targetWeight': '',
            'targetReps': <String>[],
            'targetNotes': '',
            'planSlots': [
              for (final (index, set) in exercise.sets.indexed)
                {
                  'index': index,
                  'setType': set.setType.stableId,
                  'plannedWeightKg': set.plannedWeightKg,
                  'targetMinReps': set.targetMinReps,
                  'targetMaxReps': set.targetMaxReps,
                  'restAfterSeconds': set.restAfterSeconds,
                },
            ],
            'sets': [
              for (final (index, set) in exercise.sets.indexed)
                {
                  'planSlotIndex': index,
                  'setType': set.setType.stableId,
                  'weight': _displayNumber(set.plannedWeightKg),
                  'reps': '${set.targetMinReps}',
                  'rpe': null,
                  'rest': set.restAfterSeconds?.toString() ?? '',
                  'plannedWeightKg': set.plannedWeightKg,
                  'targetMinReps': set.targetMinReps,
                  'targetMaxReps': set.targetMaxReps,
                },
            ],
          },
      ],
      'cardioEntries': <Object?>[],
    };
  }

  String _displayNumber(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);

  String _prompt(ReportSyncEnvelope request, String sourceDigest) {
    final operationDate = request.operationDate;
    final authoritativeCreatedAt = request.createdAt.toUtc().toIso8601String();
    final extended = request.payload['planContractVersion'] == 2;
    final example = {
      'format': ReportSyncEnvelope.formatId,
      'envelopeVersion': 1,
      'schemaVersion': ReportSyncEnvelope.importSchemaVersion2,
      'direction': ReportSyncDirection.response.stableId,
      'exchangeType': ReportSyncExchangeType.trainingPlan.stableId,
      'exchangeId': '<UNIQUE_RESPONSE_ID>',
      'operationDate': operationDate,
      'createdAt': authoritativeCreatedAt,
      'confirmationDigest': null,
      if (extended) 'requestId': request.requestId,
      if (extended) 'requestDigest': request.requestDigest,
      'payload': {
        'operationDate': operationDate,
        if (extended) ...{
          'planContractVersion': 2,
          'requestId': request.requestId,
          'requestDigest': request.requestDigest,
        } else
          'sourceRecordId': request.payload['sourceRecordId'],
        'sourceDigest': sourceDigest,
        'plan': {
          'planType': 'training',
          'note': '<concise Japanese note or null>',
          'exercises': [
            {
              'exerciseIdentity': '<exact available identity>',
              'exerciseName': '<exact available name>',
              'sets': [
                {
                  'order': 1,
                  'setType': 'main',
                  'plannedWeightKg': 70,
                  'targetMinReps': 8,
                  'targetMaxReps': 10,
                  'restAfterSeconds': 90,
                },
              ],
            },
          ],
        },
      },
      'packageDigest': null,
    };
    return '''
Create the next Operation Reboot TRAINING PLAN from the exact fact package.

RESPONSIBILITY
${extended ? 'Operation Reboot owns all Formal Training facts. Preserve the exact selected exercise identities, equipment and order for a training plan. Use exerciseReferences for the selected strategy. A personal best is reference evidence and does not prescribe a load. Recent averages and Epley estimated 1RM are derived statistics. An estimate is neither a performed maximum, a guaranteed capability, nor a prescribed load. Preserve missing references, actual sample counts and the distinction between warm-up and main sets. Do not invent history or equipment. targetMinReps and targetMaxReps are the lower and upper limits of each target range.' : '''
Operation Reboot owns all Formal Training facts, Strength reference selection, and comparisons. latestTrainingRecord may be Cardio-only context; use latestStrengthReference as the sole Strength comparison reference. If latestStrengthReference is null, do not invent one. Return a proposal only. Do not modify facts, invent history, create an exercise identity, or create a Formal Training Record. Use only an exact exerciseIdentity and exerciseName from availableExercises. Preserve warmUp/main meaning. targetMinReps is the minimum and targetMaxReps is the upper target.
'''}

PLAN TYPE CONTRACT
If Training is appropriate, return "planType": "training" with one or more exercises. If Training is not appropriate and rest should be prioritized, return "planType": "rest", an empty exercises array, and a non-empty Japanese note explaining the reason. Never use an empty exercise array for planType training. Do not infer or alter Formal Facts when choosing the plan type.

RESPONSE CONTRACT
Return exactly one fenced Plain Text code block using ```text. Put one JSON object inside and nothing outside it. Use schemaVersion "2.0", direction "response", exchangeType "trainingPlan", operationDate "$operationDate", and sourceDigest "$sourceDigest" exactly. Set packageDigest to null. Create a unique exchangeId. Copy the authoritative UTC timestamp "$authoritativeCreatedAt" to createdAt exactly; do not infer the current time or timezone, create a timestamp, or convert the supplied value. Do not add, remove, or rename fields.

COMPLETE RESPONSE SHAPE
${const JsonEncoder.withIndent('  ').convert(example)}

FORMAL FACT PACKAGE
${const JsonEncoder.withIndent('  ').convert(request.payload['facts'])}
'''
        .trim();
  }
}

class _AllowedExercise {
  const _AllowedExercise(this.identity, this.name, this.equipment);
  final String identity;
  final String name;
  final TrainingEquipmentSnapshot? equipment;
}

class _PlanExerciseFact {
  const _PlanExerciseFact({
    required this.identity,
    required this.name,
    required this.fact,
    required this.topWeightKg,
    required this.totalReps,
    required this.setCount,
    required this.volumeKg,
  });

  factory _PlanExerciseFact.v2(TrainingExerciseV2 exercise) =>
      _PlanExerciseFact._fromSets(
        identity: _identity(TrainingExerciseIdentity.v2(exercise)),
        name: exercise.exerciseName,
        fact: exercise.toJson(),
        weights: exercise.sets.map((set) => set.weightKg),
        reps: exercise.sets.map((set) => set.reps),
      );

  factory _PlanExerciseFact.v1(TrainingExercise exercise) =>
      _PlanExerciseFact._fromSets(
        identity: _identity(TrainingExerciseIdentity.v1(exercise)),
        name: exercise.exerciseName,
        fact: exercise.toJson(),
        weights: exercise.sets.map((set) => set.weight),
        reps: exercise.sets.map((set) => set.reps),
      );

  factory _PlanExerciseFact._fromSets({
    required String identity,
    required String name,
    required Map<String, Object?> fact,
    required Iterable<double> weights,
    required Iterable<int> reps,
  }) {
    final weightList = weights.toList();
    final repList = reps.toList();
    return _PlanExerciseFact(
      identity: identity,
      name: name,
      fact: fact,
      topWeightKg: weightList.isEmpty
          ? 0
          : weightList.reduce((a, b) => a > b ? a : b),
      totalReps: repList.fold(0, (sum, value) => sum + value),
      setCount: repList.length,
      volumeKg: List.generate(
        repList.length,
        (index) => weightList[index] * repList[index],
      ).fold(0, (sum, value) => sum + value),
    );
  }

  final String identity;
  final String name;
  final Map<String, Object?> fact;
  final double topWeightKg;
  final int totalReps;
  final int setCount;
  final double volumeKg;
}

String _identity(TrainingExerciseIdentity value) =>
    '${value.exerciseKey}|${value.equipmentKey}';

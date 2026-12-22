import 'package:or_app/features/training/models/equipment.dart';
import 'package:or_app/features/training/repository/indexed_db_custom_training_equipment_repository.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/font_readiness_service.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/core/models/cardio_entry.dart';
import 'package:or_app/core/models/cardio_entry_v2.dart';
import 'package:or_app/core/models/training_exercise_v2.dart';
import 'package:or_app/core/models/training_exercise.dart';
import 'package:or_app/core/models/training_session.dart';
import 'package:or_app/core/models/training_set.dart';
import 'package:or_app/features/training/models/training_record_read_model.dart';
import 'package:or_app/core/models/training_equipment_snapshot.dart';
import 'package:or_app/core/models/training_session_v2.dart';
import 'package:or_app/core/models/training_set_v2.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/report_sync/models/report_sync_envelope.dart';
import 'package:or_app/features/report_sync/models/report_sync_issue.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/training/models/active_training_draft.dart';
import 'package:or_app/features/training/models/training_plan_proposal.dart';
import 'package:or_app/features/training/models/training_v2_form_controller.dart';
import 'package:or_app/features/training/repository/indexed_db_active_training_draft_repository.dart';
import 'package:or_app/features/training/services/training_exercise_identity.dart';
import 'package:or_app/features/training/services/training_plan_service.dart';
import 'package:or_app/features/training/services/training_plan_reference_data.dart';
import 'package:or_app/features/training/services/training_v2_form_mapper.dart';
import 'package:or_app/features/training/training_plan_import_page.dart';
import 'package:or_app/features/training_analysis/models/training_analysis_report.dart';
import 'package:or_app/features/training_analysis/services/training_analysis_service.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  test(
    'split prompt and import retain the other reference when one is absent',
    () async {
      final fixture = await _fixture();
      final data = await fixture.service.referenceData();
      final shoulder = trainingPlanIdentity('Shoulder Press', null);
      final selection = TrainingPlanSelection(
        method: TrainingMethod.twoSplit,
        session: TrainingSplitSession.a,
        referenceMode: TrainingReferenceMode.auto,
        exerciseOrder: [
          fixture.identity,
          '${shoulder.exerciseKey}|${shoulder.equipmentKey}',
        ],
      );
      final facts = await fixture.service.describe(selection);
      final refs = facts['exerciseReferences'] as List;
      expect(refs[0]['available'], 1);
      expect(refs[1]['available'], 0);
      expect(refs[0]['referenceDates'], ['2026-08-24']);
      expect(refs[1]['referenceDates'], isEmpty);
      expect(facts['sourceRecordIds'], [fixture.targetId]);
      await fixture.service.prepareSelection(selection);
      final request = (await fixture.container.reportSyncHistory.list()).single;
      final exercise = (facts['availableExercises'] as List).last as Map;
      final firstPlan =
          _response(
                fixture,
                sourceDigest: '',
                identity: fixture.identity,
              ).payload['plan']
              as Map;
      final firstExercise = (firstPlan['exercises'] as List).single as Map;
      final response = fixture.container.reportSyncCodec.create(
        direction: ReportSyncDirection.response,
        exchangeType: ReportSyncExchangeType.trainingPlan,
        exchangeId: 'split-independent-response',
        operationDate: data.operationDate,
        createdAt: request.startedAt,
        requestId: request.requestId,
        requestDigest: request.requestDigest,
        schemaVersion: ReportSyncEnvelope.importSchemaVersion2,
        confirmationDigest: null,
        payload: {
          'planContractVersion': 2,
          'operationDate': data.operationDate,
          'requestId': request.requestId,
          'requestDigest': request.requestDigest,
          'sourceDigest': request.trainingPlanRequest!['sourceDigest'],
          'plan': {
            'planType': 'training',
            'note': 'Plan',
            'exercises': [
              firstExercise,
              {
                ...firstExercise,
                'exerciseIdentity': exercise['exerciseIdentity'],
                'exerciseName': exercise['exerciseName'],
              },
            ],
          },
        },
      );
      final preview = await fixture.service.preview(
        fixture.container.reportSyncCodec.encode(response),
        expectedSelection: selection,
      );
      expect(
        preview.plan.exercises.map((e) => e.identity),
        selection.exerciseOrder,
      );
      await fixture.service.apply(preview);
    },
  );

  test(
    'split categories and independent identity references preserve formats',
    () {
      TrainingRecordReadModel record(
        String id,
        int day,
        List<TrainingExerciseV2> exercises,
      ) {
        final date = DateTime(2026, 8, day);
        return TrainingRecordReadModel.v2(
          id: id,
          localDate: '2026-08-${day.toString().padLeft(2, '0')}',
          createdAt: date,
          updatedAt: date,
          data: TrainingSessionV2(
            date: date.toIso8601String(),
            exercises: exercises,
          ),
        );
      }

      TrainingExerciseV2 exercise(
        String name,
        double weight, {
        String? equipment,
        bool warm = false,
      }) => TrainingExerciseV2(
        exerciseName: name,
        order: 1,
        equipment: equipment == null
            ? null
            : TrainingEquipmentSnapshot(catalogId: equipment, name: equipment),
        sets: [
          TrainingSetV2(
            setNo: 1,
            setType: warm ? TrainingSetType.warmUp : TrainingSetType.main,
            weightKg: weight,
            reps: 8,
          ),
        ],
      );
      final date = DateTime(2026, 8, 15);
      final legacy = TrainingRecordReadModel.v1(
        id: 'legacy',
        localDate: '2026-08-15',
        createdAt: date,
        updatedAt: date,
        data: TrainingSession(
          date: date.toIso8601String(),
          memo: '',
          exercises: [
            TrainingExercise(
              exerciseName: 'Leg Press',
              order: 1,
              sets: [const TrainingSet(setNo: 1, weight: 80, reps: 8)],
            ),
          ],
        ),
      );
      final data = TrainingPlanReferenceData([
        record('chest', 20, [exercise('Bench Press', 90)]),
        record('shoulder', 21, [exercise('Shoulder Press', 40)]),
        record('other-machine', 22, [
          exercise('Bench Press', 150, equipment: 'smith_machine'),
        ]),
        record('warm-only', 23, [exercise('Bench Press', 200, warm: true)]),
        record('future', 26, [exercise('Shoulder Press', 100)]),
        legacy,
      ], '2026-08-25');
      final a = data.choices(TrainingMethod.twoSplit, TrainingSplitSession.a);
      final b = data.choices(TrainingMethod.twoSplit, TrainingSplitSession.b);
      expect(a[0].any((c) => c.identity.exerciseKey == 'benchpress'), isTrue);
      expect(a[1].any((c) => c.identity.exerciseKey == 'benchpress'), isFalse);
      expect(
        a[1].any((c) => c.identity.exerciseKey == 'shoulderpress'),
        isTrue,
      );
      expect(b[1].any((c) => c.identity.exerciseKey == 'legpress'), isTrue);
      final bench = trainingPlanIdentity('Bench Press', null);
      final shoulder = trainingPlanIdentity('Shoulder Press', null);
      expect(data.latest(bench).single.record.id, 'chest');
      expect(data.latest(shoulder).single.record.id, 'shoulder');
      expect(data.best(bench, TrainingBestType.maxWeight)!.record.id, 'chest');
      expect(
        data.best(shoulder, TrainingBestType.maxWeight)!.record.id,
        'shoulder',
      );
      final old = data.latest(trainingPlanIdentity('Leg Press', null)).single;
      expect(old.record.id, 'legacy');
      expect(old.toSourceFacts()['setBasis'], 'legacyUnknown');
      expect(old.estimatedOneRepMax, isNull);
      expect(data.latest(trainingPlanIdentity('Squat', null)), isEmpty);
    },
  );
  test(
    'Epley uses eligible actual sets, distinct identities and exact scores',
    () async {
      final fixture = await _fixture();
      final repository = fixture.container.training;
      TrainingSetV2 set(
        int order,
        double kg,
        int reps, {
        bool warmUp = false,
      }) => TrainingSetV2(
        setNo: order,
        setType: warmUp ? TrainingSetType.warmUp : TrainingSetType.main,
        weightKg: kg,
        reps: reps,
      );
      Future<void> save(
        String date,
        List<TrainingSetV2> sets, {
        String? equipment,
      }) async {
        await repository.saveNewV2(
          TrainingSessionV2(
            date: '${date}T10:00:00+09:00',
            exercises: [
              TrainingExerciseV2(
                exerciseName: 'Squat',
                order: 1,
                equipment: equipment == null
                    ? null
                    : TrainingEquipmentSnapshot(
                        catalogId: equipment,
                        name: equipment,
                      ),
                sets: sets,
              ),
            ],
          ),
        );
      }

      await save('2026-08-19', [set(1, 100, 1)]);
      await save('2026-08-20', [set(1, 70, 8)]);
      await save('2026-08-21', [set(1, 60, 10)]);
      await save('2026-08-22', [
        set(1, 0, 8),
        set(2, 200, 11),
        set(3, 300, 1, warmUp: true),
      ]);
      await save('2026-08-23', [set(1, 100.03, 1), set(2, 100.03, 1)]);
      await save('2026-08-24', [set(1, 100.02, 1)]);
      await save('2026-08-25', [set(1, 200, 1)], equipment: 'smith_machine');
      await save('2026-08-26', [set(1, 300, 1)]);
      final data = await fixture.service.referenceData();
      final identity = trainingPlanIdentity('Squat', null);
      final average = data.average(identity, 10);
      expect(average.available, 6);
      expect(average.samples.map((value) => value.estimatedOneRepMax?.kg), [
        100.02,
        100.03,
        null,
        80,
        closeTo(88.6666666667, .00000001),
        100,
      ]);
      expect(average.derivedStatistics?['estimatedOneRepMaxSampleCount'], 5);
      expect(
        average.derivedStatistics?['estimatedOneRepMaxKg'],
        closeTo(
          (100.02 + 100.03 + 80 + 70 * (1 + 8 / 30) + 100) / 5,
          .00000001,
        ),
      );
      expect(
        data
            .average(identity, 3)
            .derivedStatistics?['estimatedOneRepMaxSampleCount'],
        2,
      );
      expect(
        data
            .average(identity, 5)
            .derivedStatistics?['estimatedOneRepMaxSampleCount'],
        4,
      );

      final selection = TrainingPlanSelection(
        method: TrainingMethod.custom,
        referenceMode: TrainingReferenceMode.personalBest,
        bestType: TrainingBestType.estimatedOneRepMax,
        exerciseOrder: ['squat|none'],
      );
      final facts = await fixture.service.describe(selection);
      final reference = (facts['exerciseReferences'] as List).single as Map;
      final estimate = reference['estimatedOneRepMax'] as Map;
      expect(estimate['operationDate'], '2026-08-23');
      expect(estimate['setNo'], 1);
      expect(estimate['actualWeightKg'], 100.03);
      expect(estimate['actualReps'], 1);
      expect(estimate['estimatedKg'], 100.03);
      expect(estimate['formula'], 'epley');
      expect((facts['sourceRecordIds'] as List).single, estimate['recordId']);
      expect(
        await fixture.service.prepareSelection(selection),
        contains('Epley'),
      );

      await save('2026-08-25', [set(1, 100.03, 1)]);
      final tied = (await fixture.service.referenceData()).best(
        identity,
        TrainingBestType.estimatedOneRepMax,
      );
      expect(tied?.record.localDate, '2026-08-25');
      expect(
        (await fixture.service.referenceData())
            .best(
              trainingPlanIdentity(
                'Squat',
                TrainingEquipmentSnapshot(
                  catalogId: 'smith_machine',
                  name: 'smith_machine',
                ),
              ),
              TrainingBestType.estimatedOneRepMax,
            )
            ?.estimatedOneRepMax
            ?.kg,
        200,
      );
      final unavailable = trainingPlanIdentity(
        'Squat',
        TrainingEquipmentSnapshot(catalogId: 'power_rack', name: 'power_rack'),
      );
      expect(
        data.best(unavailable, TrainingBestType.estimatedOneRepMax),
        isNull,
      );
      expect(data.average(unavailable, 3).derivedStatistics, isNull);
      await save('2026-08-25', [set(1, 55, 11)], equipment: 'power_rack');
      final ineligible = (await fixture.service.referenceData()).average(
        unavailable,
        3,
      );
      expect(ineligible.available, 1);
      expect(ineligible.derivedStatistics?['estimatedOneRepMaxSampleCount'], 0);
      expect(ineligible.derivedStatistics?['estimatedOneRepMaxKg'], isNull);
    },
  );

  test(
    'FULL BODY keeps the ordered production preset and permits prompt generation',
    () async {
      final fixture = await _fixture();
      final data = await fixture.service.referenceData();
      final groups = data.choices(
        TrainingMethod.fullBody,
        TrainingSplitSession.a,
      );
      expect(groups.map((group) => group.first.identity.exerciseKey), [
        'benchpress',
        'latpulldown',
        'legpress',
        'shoulderpress',
      ]);
      expect(
        groups.first.map((choice) => choice.identity.equipmentKey),
        containsAll(['none', 'catalog:power_rack', 'catalog:smith_machine']),
      );
      final selection = TrainingPlanSelection(
        method: TrainingMethod.fullBody,
        referenceMode: TrainingReferenceMode.auto,
        exerciseOrder: groups.map((group) => group.first.key),
      );
      expect(
        await fixture.service.prepareSelection(selection),
        contains('fullBody'),
      );
    },
  );
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('Base Camp plan fields $width at $scale', (tester) async {
        final fixture = await _fixture();
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: BaseCampScreenEntry(
                screen: BaseCampScreen.training,
                child: child!,
              ),
            ),
            home: TrainingPlanImportPage(service: fixture.service),
          ),
        );
        for (var i = 0; i < 16; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        final method = find.text('FULL BODY').first;
        await tester.ensureVisible(method);
        await tester.tap(method);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.text('2-SPLIT').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('SESSION'), findsOneWidget);
        expect(find.text('EXERCISE 1'), findsOneWidget);
        expect(find.text('REFERENCE DATA'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final mode in ['standard', 'classic', 'base-camp']) {
    testWidgets('renders Plan V2 controls in $mode', (tester) async {
      await tester.runAsync(FontReadinessService.instance.ensureReady);
      final fixture = await _fixture();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const key = ValueKey('training-plan-capture');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: StandardTheme.theme,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => PresentationCapabilities(
              decorativeEffects: mode != 'classic',
              child: mode == 'base-camp'
                  ? BaseCampScreenEntry(
                      screen: BaseCampScreen.training,
                      child: child!,
                    )
                  : child!,
            ),
            home: TrainingPlanImportPage(service: fixture.service),
          ),
        ),
      );
      for (var i = 0; i < 16; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('TRAINING METHOD'), findsOneWidget);
      expect(find.text('REFERENCE DATA'), findsOneWidget);
      await tester.tap(find.text('FULL BODY').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('CUSTOM').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('ADD EXERCISE'), findsOneWidget);
      const path = String.fromEnvironment('TRAINING_CAPTURE_DIR');
      if (path.isNotEmpty) {
        await tester.runAsync(() async {
          final render = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(key),
          );
          final image = await render.toImage();
          try {
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await File(
              '$path/$mode-training-plan.png',
            ).writeAsBytes(png!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }
      expect(tester.takeException(), isNull);
    });
  }
  test(
    'all methods resolve each reference strategy without future facts',
    () async {
      final fixture = await _fixture();
      await fixture.container.training.saveNewV2(_session(27));
      final data = await fixture.service.referenceData();
      for (final method in TrainingMethod.values) {
        for (final session in TrainingSplitSession.values) {
          for (final mode in TrainingReferenceMode.values) {
            final selected = [
              for (final group in data.choices(method, session))
                group.first.key,
            ];
            final facts = await fixture.service.describe(
              TrainingPlanSelection(
                method: method,
                session: session,
                referenceMode: mode,
                recordId: mode == TrainingReferenceMode.specificSession
                    ? fixture.targetId
                    : null,
                referenceCount: 10,
                exerciseOrder: selected,
              ),
            );
            expect(facts['operationDate'], '2026-08-25');
            expect(facts['selectedExerciseIdentities'], selected);
            expect(jsonEncode(facts), isNot(contains('2026-08-27')));
            if (method == TrainingMethod.custom &&
                mode == TrainingReferenceMode.recentAverage) {
              final reference =
                  (facts['exerciseReferences'] as List).single as Map;
              expect(reference['requested'], 10);
              expect(reference['available'], 7);
              expect(
                (reference['derivedStatistics']
                    as Map)['averageMainSetTopWeightKg'],
                81,
              );
              expect(
                (reference['derivedStatistics']
                    as Map)['averageMainSetVolumeKg'],
                648,
              );
            }
          }
        }
      }
    },
  );

  for (final withCustomEquipment in [false, true]) {
    test(
      'versioned prompt validates and applies (Custom Equipment: $withCustomEquipment)',
      () async {
        final fixture = await _fixture(
          withCustomEquipment: withCustomEquipment,
        );
        final selection = TrainingPlanSelection(
          method: TrainingMethod.custom,
          referenceMode: TrainingReferenceMode.personalBest,
          exerciseOrder: [fixture.identity],
        );
        final prompt = await fixture.service.prepareSelection(selection);
        final request =
            (await fixture.container.reportSyncHistory.list()).single;
        expect(request.trainingPlanRequest?['planContractVersion'], 2);
        expect(prompt, contains(request.requestId));
        final response = fixture.container.reportSyncCodec.create(
          direction: ReportSyncDirection.response,
          exchangeType: ReportSyncExchangeType.trainingPlan,
          exchangeId: 'training-plan-v2-test-response',
          operationDate: '2026-08-25',
          createdAt: request.startedAt,
          requestId: request.requestId,
          requestDigest: request.requestDigest,
          schemaVersion: ReportSyncEnvelope.importSchemaVersion2,
          confirmationDigest: null,
          payload: {
            'planContractVersion': 2,
            'operationDate': '2026-08-25',
            'requestId': request.requestId,
            'requestDigest': request.requestDigest,
            'sourceDigest': request.trainingPlanRequest!['sourceDigest'],
            'plan': _response(
              fixture,
              sourceDigest: '0' * 64,
              identity: fixture.identity,
            ).payload['plan'],
          },
        );
        final encoded = fixture.container.reportSyncCodec.encode(response);
        await expectLater(
          fixture.service.preview(
            encoded,
            expectedSelection: TrainingPlanSelection(
              method: TrainingMethod.custom,
              referenceMode: TrainingReferenceMode.recentAverage,
              exerciseOrder: [fixture.identity],
            ),
          ),
          throwsA(isA<ReportSyncException>()),
        );
        final preview = await fixture.service.preview(
          encoded,
          expectedSelection: selection,
        );
        final saved = await fixture.service.apply(preview);
        expect(saved.entryState?['planAuthorityVersion'], 2);
        if (withCustomEquipment) {
          final custom = (await IndexedDbCustomTrainingEquipmentRepository(
            fixture.container.database,
          ).findAll()).single;
          final restored = await fixture.drafts.findByOperationDate(
            '2026-08-25',
          );
          final exercises = restored!.entryState!['exercises'] as List;
          expect(exercises.single['equipment'], custom.snapshot.toJson());
        }
        await fixture.container.training.updateV2ById(
          fixture.targetId,
          _session(24),
        );
        await fixture.container.training.saveNewV2(_session(25));
        await expectLater(
          fixture.service.apply(preview),
          throwsA(isA<ReportSyncException>()),
        );
      },
    );
  }

  testWidgets('IMPORT PLAN provides paste clear and validate actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(450, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = await _fixture();
    await tester.pumpWidget(
      _withoutDecorations(
        TrainingPlanImportPage(
          sourceRecordId: fixture.targetId,
          service: fixture.service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PASTE'), findsOneWidget);
    expect(find.byIcon(Icons.content_paste_outlined), findsOneWidget);
    expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
    expect(find.byIcon(Icons.fact_check_outlined), findsOneWidget);
    await tester.enterText(find.byType(TextField), '{"test":true}');

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump();
    await tester.tap(find.text('CLEAR'));
    await tester.pump();
    expect(
      (tester.widget<TextField>(find.byType(TextField))).controller?.text,
      isEmpty,
    );
    expect(find.text('VALIDATE'), findsOneWidget);
  });
  test('prompt owns facts, five comparables, and latest analysis', () async {
    final fixture = await _fixture();
    final preparation = await fixture.service.prepare(
      targetRecordId: fixture.targetId,
    );

    expect(preparation.prompt, contains('"exchangeType": "trainingPlan"'));
    expect(preparation.prompt, contains('2026-08-24T12:00:00.000Z'));
    expect(preparation.prompt, contains('authoritative UTC timestamp'));
    expect(preparation.prompt, isNot(contains('<UTC_TIMESTAMP>')));
    expect(preparation.prompt, contains('"sessionSummary": "Latest analysis"'));
    expect(preparation.prompt, contains('"planType": "training"'));
    expect(preparation.prompt, contains('"planType": "rest"'));
    for (final day in const [23, 22, 21, 20, 19]) {
      expect(preparation.prompt, contains('2026-08-$day'));
    }
    expect(preparation.prompt, isNot(contains('2026-08-18')));
    expect(preparation.prompt, contains('"weightTrendKg"'));
    expect(preparation.prompt, contains('"volumeTrendKg"'));
  });

  test('omits stale analysis from a Training Plan fact package', () async {
    final fixture = await _fixture();
    await fixture.container.training.updateV2ById(
      fixture.targetId,
      _session(24),
    );

    final preparation = await fixture.service.prepare(
      targetRecordId: fixture.targetId,
    );

    expect(preparation.prompt, contains('"latestAnalysis": null'));
    expect(
      preparation.prompt,
      isNot(contains('"sessionSummary": "Latest analysis"')),
    );
  });

  test('validates ranges and applies a version 3 plan-only draft', () async {
    final fixture = await _fixture();
    final preparation = await fixture.service.prepare(
      targetRecordId: fixture.targetId,
    );
    final before = await fixture.container.training.findAllRecords();
    final response = _response(
      fixture,
      sourceDigest: preparation.sourceDigest,
      identity: fixture.identity,
    );

    final preview = await fixture.service.preview(
      fixture.container.reportSyncCodec.encode(response),
    );
    expect(preview.plan.exercises.single.sets.first.targetMinReps, 8);
    expect(preview.plan.exercises.single.sets.first.targetMaxReps, 8);
    expect(preview.plan.exercises.single.sets.last.targetMinReps, 8);
    expect(preview.plan.exercises.single.sets.last.targetMaxReps, 10);

    final saved = await fixture.service.apply(preview);
    expect(saved.version, 3);
    expect(saved.startTime, isNull);
    expect(saved.endTime, isNull);
    expect(saved.entryState!['planAuthorityVersion'], 2);
    final authority = Map<String, Object?>.from(
      saved.entryState!['planAuthority']! as Map,
    );
    final items = authority['items']! as List;
    expect(items, hasLength(1));
    final planItem = Map<String, Object?>.from(items.single as Map);
    expect(planItem['planItemId'], fixture.identity);
    expect(planItem['attachedExerciseInstanceId'], isNotNull);
    expect(
      await fixture.container.training.findAllRecords(),
      hasLength(before.length),
    );

    final form = TrainingV2FormController.newSession(localDate: '2026-08-25');
    addTearDown(form.dispose);
    form.restoreDraftTimes(startTime: saved.startTime, endTime: saved.endTime);
    form.restoreDraftState(saved.entryState!);
    expect(form.hasPlan, isTrue);
    expect(form.startTime, isNull);
    expect(form.exercises.single.sets.last.plannedWeightKg, 70);
    expect(form.exercises.single.sets.last.targetMinReps, 8);
    expect(form.exercises.single.sets.last.targetMaxReps, 10);
    expect(form.exercises.single.planSlots.map((slot) => slot.index), [0, 1]);
    expect(form.exercises.single.sets.map((set) => set.planSlotIndex), [0, 1]);
    expect(form.exercises.single.sets.first.weight.text, '20');
    expect(form.exercises.single.sets.first.reps.text, '8');
    expect(form.exercises.single.sets.last.weight.text, '70');
    expect(form.exercises.single.sets.last.reps.text, '8');
    expect(form.planSourceRecordId, fixture.targetId);
    expect(form.planSourceOperationDate, '2026-08-24');

    form.exercises.single.sets.first.weight.text = '20';
    form.exercises.single.sets.first.reps.text = '8';
    form.exercises.single.sets.last.weight.text = '67.5';
    form.exercises.single.sets.last.reps.text = '9';
    final formal = TrainingV2FormMapper.toDomain(form);
    expect(formal.exercises.single.sets.last.weightKg, 67.5);
    expect(formal.exercises.single.sets.last.reps, 9);
    expect(formal.toJson().toString(), isNot(contains('plannedWeight')));
    expect(formal.toJson().toString(), isNot(contains('targetMinReps')));

    form.startTraining(DateTime(2026, 8, 25, 10));
    expect(form.startTime, isNotNull);
  });

  test('AUTO skips consecutive cardio-only records', () async {
    final fixture = await _fixture(latestCardioDays: const [25, 26]);

    final preparation = await fixture.service.prepare();

    expect(preparation.reference?.recordId, fixture.targetId);
    expect(preparation.reference?.operationDate, '2026-08-24');
    expect(preparation.referenceCandidates, hasLength(7));
    expect(preparation.prompt, contains('"latestTrainingRecord"'));
    expect(preparation.prompt, contains('"latestStrengthReference"'));
    expect(preparation.prompt, contains('2026-08-26'));
    expect(preparation.prompt, contains('2026-08-24'));
  });

  test(
    'AUTO source facts validate unchanged after Prompt generation',
    () async {
      final fixture = await _fixture(latestCardioDays: const [25, 26]);
      final preparation = await fixture.service.prepare();

      final preview = await fixture.service.preview(
        fixture.container.reportSyncCodec.encode(
          _response(
            fixture,
            sourceDigest: preparation.sourceDigest,
            identity: fixture.identity,
          ),
        ),
      );

      expect(preview.sourceDigest, preparation.sourceDigest);
      expect(preview.referenceOperationDate, '2026-08-24');
    },
  );

  test('unchanged AUTO facts produce a deterministic source digest', () async {
    final fixture = await _fixture(latestCardioDays: const [25]);

    final first = await fixture.service.prepare();
    final second = await fixture.service.prepare();

    expect(first.reference?.recordId, second.reference?.recordId);
    expect(first.sourceDigest, second.sourceDigest);
  });

  test('manual reference uses exact eligible Formal record identity', () async {
    final fixture = await _fixture(latestCardioDays: const [25]);
    final records = await fixture.container.training.findAllRecords();
    final selected = records.singleWhere(
      (record) => record.localDate == '2026-08-22',
    );

    final preparation = await fixture.service.prepare(
      targetRecordId: selected.id,
    );

    expect(preparation.reference?.recordId, selected.id);
    expect(preparation.reference?.operationDate, '2026-08-22');
    expect(preparation.prompt, contains('"referenceMode": "selected"'));
  });

  test('cardio-only manual reference is rejected safely', () async {
    final fixture = await _fixture(latestCardioDays: const [25]);
    final records = await fixture.container.training.findAllRecords();
    final cardio = records.singleWhere(
      (record) => record.localDate == '2026-08-25',
    );

    await expectLater(
      fixture.service.prepare(targetRecordId: cardio.id),
      throwsA(isA<ReportSyncException>()),
    );
  });

  test('unavailable manual reference identity is rejected safely', () async {
    final fixture = await _fixture();

    await expectLater(
      fixture.service.prepare(
        targetRecordId: 'training:00000000-0000-4000-8000-000000000099',
      ),
      throwsA(isA<ReportSyncException>()),
    );
  });

  test('AUTO leaves reference unavailable with cardio-only history', () async {
    final database = FakeIndexedDbDatabase();
    final container = AppRepositoryContainer.indexedDb(database);
    await container.operationState.createInitial(
      OperationLocalDate.parse('2026-08-25'),
    );
    await container.training.saveNewV2(_cardioSession(24));
    final service = TrainingPlanService(
      container: container,
      draftRepository: IndexedDbActiveTrainingDraftRepository(database),
      clock: () => DateTime.utc(2026, 8, 25),
    );

    final preparation = await service.prepare();

    expect(preparation.reference, isNull);
    expect(preparation.referenceCandidates, isEmpty);
    expect(preparation.prompt, contains('"latestStrengthReference": null'));
    expect(preparation.prompt, contains('"comparisons": []'));
  });

  testWidgets('REFERENCE SESSION selects an exact eligible session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(450, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = await _fixture(latestCardioDays: const [25]);
    await tester.pumpWidget(
      _withoutDecorations(TrainingPlanImportPage(service: fixture.service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('AUTO — LATEST STRENGTH'), findsOneWidget);
    expect(find.textContaining('REFERENCE  2026-08-24'), findsOneWidget);
    expect(find.textContaining('2026-08-25 —'), findsNothing);

    await tester.tap(find.text('AUTO — LATEST STRENGTH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SPECIFIC SESSION').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('REFERENCE SESSION'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-08-22 — Bench Press').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('REFERENCE  2026-08-22'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable selected reference can recover to AUTO', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(450, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = await _fixture();
    await tester.pumpWidget(
      _withoutDecorations(
        TrainingPlanImportPage(
          sourceRecordId: 'training:00000000-0000-4000-8000-000000000099',
          service: fixture.service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('REFERENCE SESSIONを利用できません'), findsOne);
    await tester.tap(find.text('USE AUTO REFERENCE'));
    await tester.pumpAndSettle();

    expect(find.text('AUTO — LATEST STRENGTH'), findsOneWidget);
    expect(find.textContaining('REFERENCE  2026-08-24'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('rejects invalid range and unknown exercise without a draft', () async {
    final fixture = await _fixture();
    final preparation = await fixture.service.prepare(
      targetRecordId: fixture.targetId,
    );
    final invalidRange = _response(
      fixture,
      sourceDigest: preparation.sourceDigest,
      identity: fixture.identity,
      minimum: 10,
      maximum: 8,
    );
    await expectLater(
      fixture.service.preview(
        fixture.container.reportSyncCodec.encode(invalidRange),
      ),
      throwsA(anything),
    );
    final unknown = _response(
      fixture,
      sourceDigest: preparation.sourceDigest,
      identity: 'unknown|none',
    );
    await expectLater(
      fixture.service.preview(
        fixture.container.reportSyncCodec.encode(unknown),
      ),
      throwsA(anything),
    );
    expect(await fixture.drafts.findByOperationDate('2026-08-25'), isNull);
  });

  test(
    'validates explicit rest and training types with legacy compatibility',
    () async {
      final fixture = await _fixture();
      final preparation = await fixture.service.prepare(
        targetRecordId: fixture.targetId,
      );

      final training = await fixture.service.preview(
        fixture.container.reportSyncCodec.encode(
          _response(
            fixture,
            sourceDigest: preparation.sourceDigest,
            identity: fixture.identity,
          ),
        ),
      );
      expect(training.plan.planType, TrainingPlanType.training);

      final legacy = await fixture.service.preview(
        fixture.container.reportSyncCodec.encode(
          _response(
            fixture,
            sourceDigest: preparation.sourceDigest,
            identity: fixture.identity,
            includePlanType: false,
          ),
        ),
      );
      expect(legacy.plan.planType, TrainingPlanType.training);

      final rest = await fixture.service.preview(
        fixture.container.reportSyncCodec.encode(
          _response(
            fixture,
            sourceDigest: preparation.sourceDigest,
            identity: fixture.identity,
            planType: 'rest',
            emptyExercises: true,
            note: '本日は休養を優先する。',
          ),
        ),
      );
      expect(rest.plan.planType, TrainingPlanType.rest);
      expect(rest.plan.exercises, isEmpty);

      for (final invalid in [
        _response(
          fixture,
          sourceDigest: preparation.sourceDigest,
          identity: fixture.identity,
          emptyExercises: true,
        ),
        _response(
          fixture,
          sourceDigest: preparation.sourceDigest,
          identity: fixture.identity,
          planType: 'rest',
        ),
        _response(
          fixture,
          sourceDigest: preparation.sourceDigest,
          identity: fixture.identity,
          includePlanType: false,
          emptyExercises: true,
        ),
        _response(
          fixture,
          sourceDigest: preparation.sourceDigest,
          identity: fixture.identity,
          planType: 'rest',
          emptyExercises: true,
          note: null,
        ),
      ]) {
        await expectLater(
          fixture.service.preview(
            fixture.container.reportSyncCodec.encode(invalid),
          ),
          throwsA(isA<ReportSyncException>()),
        );
      }
    },
  );

  test('rest plan cannot create a draft or formal record', () async {
    final fixture = await _fixture();
    final preparation = await fixture.service.prepare(
      targetRecordId: fixture.targetId,
    );
    final before = await fixture.container.training.findAllRecords();
    final preview = await fixture.service.preview(
      fixture.container.reportSyncCodec.encode(
        _response(
          fixture,
          sourceDigest: preparation.sourceDigest,
          identity: fixture.identity,
          planType: 'rest',
          emptyExercises: true,
          note: '本日は休養を優先する。',
        ),
      ),
    );

    await expectLater(fixture.service.apply(preview), throwsA(anything));
    expect(await fixture.drafts.findByOperationDate('2026-08-25'), isNull);
    expect(
      (await fixture.container.training.findAllRecords()).map(
        (record) => record.id,
      ),
      before.map((record) => record.id),
    );
  });

  test('rejects stale plans and preserves an active recording draft', () async {
    final staleFixture = await _fixture();
    final stalePreparation = await staleFixture.service.prepare(
      targetRecordId: staleFixture.targetId,
    );
    final stalePreview = await staleFixture.service.preview(
      staleFixture.container.reportSyncCodec.encode(
        _response(
          staleFixture,
          sourceDigest: stalePreparation.sourceDigest,
          identity: staleFixture.identity,
        ),
      ),
    );
    await staleFixture.container.training.saveNewV2(
      TrainingSessionV2(
        date: '2026-08-25T08:00:00+09:00',
        exercises: [TrainingExerciseV2(exerciseName: 'Squat', order: 1)],
      ),
    );
    await expectLater(
      staleFixture.service.apply(stalePreview),
      throwsA(anything),
    );
    expect(await staleFixture.drafts.findByOperationDate('2026-08-25'), isNull);

    final activeFixture = await _fixture();
    final activePreparation = await activeFixture.service.prepare(
      targetRecordId: activeFixture.targetId,
    );
    final activePreview = await activeFixture.service.preview(
      activeFixture.container.reportSyncCodec.encode(
        _response(
          activeFixture,
          sourceDigest: activePreparation.sourceDigest,
          identity: activeFixture.identity,
        ),
      ),
    );
    final active = ActiveTrainingDraft(
      operationDate: '2026-08-25',
      startTime: '2026-08-25T10:00:00+09:00',
      entryState: const {
        'sessionName': '',
        'sessionMemo': '',
        'overallEvaluation': '',
        'sessionGrade': null,
        'dynamicStretchCompleted': null,
        'cooldownStretchCompleted': null,
        'exercises': <Object?>[],
        'cardioEntries': <Object?>[],
      },
    );
    await activeFixture.drafts.save(active);
    await expectLater(
      activeFixture.service.apply(activePreview),
      throwsA(anything),
    );
    expect(
      (await activeFixture.drafts.findByOperationDate('2026-08-25'))?.startTime,
      active.startTime,
    );
  });

  for (final width in <double>[320, 390, 900, 1280]) {
    testWidgets(
      'shows a responsive validated plan preview at ${width.toInt()}px',
      (tester) async {
        tester.view.physicalSize = Size(width, 1800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fixture = await _fixture();
        final preparation = await fixture.service.prepare(
          targetRecordId: fixture.targetId,
        );
        final response = _response(
          fixture,
          sourceDigest: preparation.sourceDigest,
          identity: fixture.identity,
        );

        await tester.pumpWidget(
          _withoutDecorations(
            TrainingPlanImportPage(
              sourceRecordId: fixture.targetId,
              service: fixture.service,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('PASTE'), findsOneWidget);
        expect(find.text('CLEAR'), findsOneWidget);
        expect(find.text('VALIDATE'), findsOneWidget);
        final paste = find.byKey(
          const ValueKey('report-sync-response-action-paste'),
        );
        final clear = find.byKey(
          const ValueKey('report-sync-response-action-clear'),
        );
        final validate = find.byKey(
          const ValueKey('report-sync-response-action-validate'),
        );
        expect(tester.getTopLeft(paste).dy, tester.getTopLeft(clear).dy);
        expect(tester.getTopLeft(clear).dy, tester.getTopLeft(validate).dy);
        expect(tester.getSize(paste).height, 44);
        expect(tester.getSize(clear).height, 44);
        expect(tester.getSize(validate).height, 44);
        expect(find.byIcon(Icons.content_paste_outlined), findsOneWidget);
        expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
        expect(find.byIcon(Icons.fact_check_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.enterText(
          find.byType(TextField),
          fixture.container.reportSyncCodec.encode(response),
        );
        await tester.tap(find.text('VALIDATE'));
        await tester.pumpAndSettle();

        expect(find.text('WARM-UP'), findsOneWidget);
        expect(find.text('MAIN'), findsOneWidget);
        expect(find.text('20kg × 8'), findsOneWidget);
        expect(find.text('70kg × 8–10'), findsOneWidget);
        expect(find.text('APPLY PLAN'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final width in <double>[320, 390, 900, 1280]) {
    testWidgets('shows REST PLAN without APPLY at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fixture = await _fixture();
      final preparation = await fixture.service.prepare(
        targetRecordId: fixture.targetId,
      );
      final response = _response(
        fixture,
        sourceDigest: preparation.sourceDigest,
        identity: fixture.identity,
        planType: 'rest',
        emptyExercises: true,
        note: '本日は休養を優先する。',
      );

      await tester.pumpWidget(
        _withoutDecorations(
          TrainingPlanImportPage(
            sourceRecordId: fixture.targetId,
            service: fixture.service,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        fixture.container.reportSyncCodec.encode(response),
      );
      await tester.tap(find.text('VALIDATE'));
      await tester.pumpAndSettle();

      expect(find.text('REST PLAN'), findsOneWidget);
      expect(find.text('REST / NO TRAINING'), findsOneWidget);
      expect(find.text('本日は休養を優先する。'), findsOneWidget);
      expect(find.text('OPERATION DATE  2026-08-25'), findsWidgets);
      expect(find.text('BACK TO TRAINING'), findsOneWidget);
      expect(find.text('APPLY PLAN'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}

Widget _withoutDecorations(Widget child) => MaterialApp(
  home: PresentationCapabilities(decorativeEffects: false, child: child),
);

Future<_Fixture> _fixture({
  List<int> latestCardioDays = const [],
  bool withCustomEquipment = false,
}) async {
  final database = FakeIndexedDbDatabase();
  final container = AppRepositoryContainer.indexedDb(database);
  await container.operationState.createInitial(
    OperationLocalDate.parse('2026-08-25'),
  );
  final equipment = withCustomEquipment
      ? (await IndexedDbCustomTrainingEquipmentRepository(
          database,
        ).create('Plan Studio Rack', EquipmentCategory.rack)).snapshot
      : null;
  for (final day in const [18, 19, 20, 21, 22, 23, 24]) {
    await container.training.saveNewV2(_session(day, equipment));
  }
  for (final day in latestCardioDays) {
    await container.training.saveNewV2(_cardioSession(day));
  }
  final records = await container.training.findAllRecords();
  final target = records.singleWhere(
    (record) => record.localDate == '2026-08-24',
  );
  final identity = _identity(
    TrainingExerciseIdentity.v2(target.v2Data!.exercises.single),
  );
  final report = TrainingAnalysisReport.initial(
    targetRecordId: target.id,
    operationDate: target.localDate,
    sourceDigest: await TrainingAnalysisService(
      container: container,
    ).sourceDigestFor(target.id),
    responseDigest: 'b' * 64,
    exchangeId: 'analysis-1',
    timestamp: DateTime.utc(2026, 8, 24, 12),
    analysis: TrainingAnalysis(
      sessionSummary: 'Latest analysis',
      performanceAnalysis: 'Performance',
      previousComparison: 'Previous',
      progressAnalysis: 'Progress',
      recoveryFrequencyComment: 'Recovery',
      nextSessionProposal: 'Next',
      riskAttentionNotes: 'Risk',
      exerciseAnalyses: [
        TrainingExerciseAnalysis(
          exerciseIdentity: identity,
          exerciseName: 'Bench Press',
          assessment: 'Assessment',
          previousComparison: 'Previous',
          progress: 'Progress',
          nextProposal: 'Next',
        ),
      ],
    ),
  );
  database.seed(
    IndexedDbStoreNames.trainingAnalysisReportRecords,
    target.id,
    report.toRecord(),
  );
  final drafts = IndexedDbActiveTrainingDraftRepository(database);
  var clockTick = 0;
  return _Fixture(
    container: container,
    drafts: drafts,
    service: TrainingPlanService(
      container: container,
      draftRepository: drafts,
      clock: () => DateTime.utc(
        2026,
        8,
        24,
        12,
      ).add(Duration(microseconds: clockTick++)),
    ),
    targetId: target.id,
    identity: identity,
  );
}

TrainingSessionV2 _session(int day, [TrainingEquipmentSnapshot? equipment]) =>
    TrainingSessionV2(
      date: '2026-08-${day.toString().padLeft(2, '0')}T10:00:00+09:00',
      exercises: [
        TrainingExerciseV2(
          exerciseName: 'Bench Press',
          equipment: equipment,
          order: 1,
          sets: [
            TrainingSetV2(
              setNo: 1,
              setType: TrainingSetType.main,
              weightKg: 60 + day.toDouble(),
              reps: 8,
            ),
          ],
        ),
      ],
    );

TrainingSessionV2 _cardioSession(int day) => TrainingSessionV2(
  date: '2026-08-${day.toString().padLeft(2, '0')}T10:00:00+09:00',
  cardioEntries: [
    CardioEntryV2(
      purpose: CardioPurpose.main,
      type: CardioType.walking,
      durationSeconds: 1800,
    ),
  ],
);

ReportSyncEnvelope _response(
  _Fixture fixture, {
  required String sourceDigest,
  required String identity,
  int minimum = 8,
  int maximum = 10,
  String planType = 'training',
  bool includePlanType = true,
  bool emptyExercises = false,
  String? note = 'Plan note',
}) => fixture.container.reportSyncCodec.create(
  direction: ReportSyncDirection.response,
  exchangeType: ReportSyncExchangeType.trainingPlan,
  exchangeId: 'training-plan-response-1',
  operationDate: '2026-08-25',
  createdAt: DateTime.utc(2026, 8, 24, 12),
  confirmationDigest: null,
  schemaVersion: ReportSyncEnvelope.importSchemaVersion2,
  payload: {
    'operationDate': '2026-08-25',
    'sourceRecordId': fixture.targetId,
    'sourceDigest': sourceDigest,
    'plan': {
      if (includePlanType) 'planType': planType,
      'note': note,
      'exercises': emptyExercises
          ? <Object?>[]
          : [
              {
                'exerciseIdentity': identity,
                'exerciseName': identity == fixture.identity
                    ? 'Bench Press'
                    : 'Unknown Exercise',
                'sets': [
                  {
                    'order': 1,
                    'setType': 'warmUp',
                    'plannedWeightKg': 20,
                    'targetMinReps': 8,
                    'targetMaxReps': 8,
                    'restAfterSeconds': 60,
                  },
                  {
                    'order': 2,
                    'setType': 'main',
                    'plannedWeightKg': 70,
                    'targetMinReps': minimum,
                    'targetMaxReps': maximum,
                    'restAfterSeconds': 90,
                  },
                ],
              },
            ],
    },
  },
);

String _identity(TrainingExerciseIdentity value) =>
    '${value.exerciseKey}|${value.equipmentKey}';

class _Fixture {
  const _Fixture({
    required this.container,
    required this.drafts,
    required this.service,
    required this.targetId,
    required this.identity,
  });
  final AppRepositoryContainer container;
  final IndexedDbActiveTrainingDraftRepository drafts;
  final TrainingPlanService service;
  final String targetId;
  final String identity;
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/font_readiness_service.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/core/models/training_equipment_snapshot.dart';
import 'package:or_app/core/models/training_exercise_v2.dart';
import 'package:or_app/core/models/training_session_v2.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/import_export/models/backup_package.dart';
import 'package:or_app/features/import_export/services/backup_store_registry.dart';
import 'package:or_app/features/import_export/services/backup_export_service.dart';
import 'package:or_app/features/import_export/services/backup_import_service.dart';
import 'package:or_app/features/import_export/services/backup_v14_transform.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/training/models/active_training_draft.dart';
import 'package:or_app/features/training/models/equipment.dart';
import 'package:or_app/features/training/repository/indexed_db_active_training_draft_repository.dart';
import 'package:or_app/features/training/repository/indexed_db_custom_training_equipment_repository.dart';
import 'package:or_app/features/training/repository/indexed_db_custom_training_exercise_repository.dart';
import 'package:or_app/features/training/services/training_equipment_candidates.dart';
import 'package:or_app/features/training/training_edit_page.dart';
import 'package:or_app/features/training/widgets/training_ambient_comparison.dart';
import 'package:or_app/features/training/widgets/training_dot_matrix_title.dart';
import 'package:or_app/features/training/widgets/training_equipment_field.dart';
import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  testWidgets('entry selector reads current equipment master identities', (
    tester,
  ) async {
    final database = FakeIndexedDbDatabase();
    final container = AppRepositoryContainer.indexedDb(database);
    AppRepositoryRegistry.beginStartup(
      controller: AppInitializationController()..markReady(),
    );
    AppRepositoryRegistry.install(container);
    addTearDown(AppRepositoryRegistry.resetForTesting);
    final repository = IndexedDbCustomTrainingEquipmentRepository(database);
    final machine = await repository.create(
      'Old machine',
      EquipmentCategory.machine,
    );
    await container.training.saveNewV2(
      TrainingSessionV2(
        date: '2026-08-24T10:00:00+09:00',
        exercises: [
          TrainingExerciseV2(
            exerciseName: 'My Press',
            order: 1,
            equipment: TrainingEquipmentSnapshot(name: 'Unresolved machine'),
          ),
          TrainingExerciseV2(
            exerciseName: 'My Press',
            order: 2,
            equipment: machine.snapshot,
          ),
        ],
      ),
    );
    final candidates = TrainingEquipmentCandidates.forExercise(
      exerciseName: 'My Press',
      preferredRecords: await container.training.findAllRecords(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrainingEquipmentField(
            value: null,
            candidates: candidates,
            onChanged: (_) {},
            fieldKey: 'equipment-field',
          ),
        ),
      ),
    );
    await repository.update(
      machine.id,
      'Renamed machine',
      EquipmentCategory.machine,
    );
    await tester.tap(find.byKey(const Key('equipment-field')));
    await tester.pumpAndSettle();
    expect(find.text('Renamed machine'), findsOneWidget);
    expect(find.text('Old machine'), findsNothing);
    expect(find.text('Unresolved machine'), findsNothing);
    await tester.tap(find.text('なし').last);
    await tester.pumpAndSettle();
    await repository.setArchived(machine.id, true);
    await tester.tap(find.byKey(const Key('equipment-field')));
    await tester.pumpAndSettle();
    expect(find.text('Renamed machine'), findsNothing);
  });
  for (final equipment in [false, true]) {
    testWidgets(
      'master form persists CRUD and archive for equipment=$equipment',
      (tester) async {
        final database = FakeIndexedDbDatabase();
        AppRepositoryRegistry.beginStartup(
          controller: AppInitializationController()..markReady(),
        );
        AppRepositoryRegistry.install(
          AppRepositoryContainer.indexedDb(database),
        );
        addTearDown(AppRepositoryRegistry.resetForTesting);
        final kind = equipment ? 'EQUIPMENT' : 'EXERCISE';
        Widget page() => MaterialApp(
          home: PresentationCapabilities(
            decorativeEffects: false,
            child: TrainingMasterPage(equipment: equipment),
          ),
        );
        await tester.pumpWidget(page());
        await tester.pumpAndSettle();
        await tester.tap(find.text('ADD $kind'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'My original item');
        await tester.pump();
        if (equipment) {
          await tester.tap(find.text('CATEGORY'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('machine').last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();
        expect(find.text('My original item'), findsOneWidget);
        final devices = IndexedDbCustomTrainingEquipmentRepository(database);
        final exercises = IndexedDbCustomTrainingExerciseRepository(database);
        Future<String> savedId() async => equipment
            ? (await devices.findAll()).single.id
            : (await exercises.findAll()).single.id;
        final id = await savedId();
        Future<void> menu(String label) async {
          await tester.tap(find.byType(PopupMenuButton<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
        }

        await menu('EDIT $kind');
        await tester.enterText(find.byType(TextField), 'My renamed item');
        await tester.pump();
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();
        expect(await savedId(), id);
        await menu('ARCHIVE');
        expect(find.textContaining('ARCHIVED'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        AppRepositoryRegistry.install(
          AppRepositoryContainer.indexedDb(database),
        );
        await tester.pumpWidget(page());
        await tester.pumpAndSettle();
        expect(find.text('My renamed item'), findsOneWidget);
        expect(find.textContaining('ARCHIVED'), findsOneWidget);
        await menu('RESTORE');
        expect(find.textContaining('ARCHIVED'), findsNothing);
        await menu('DELETE $kind');
        await tester.tap(find.text('DELETE'));
        await tester.pumpAndSettle();
        expect(find.text('My renamed item'), findsNothing);
        expect(
          equipment ? await devices.findAll() : await exercises.findAll(),
          isEmpty,
        );
      },
    );
  }
  for (final (mode, width, height) in [
    ('standard', 320.0, 844.0),
    ('standard', 375.0, 667.0),
    ('standard', 390.0, 844.0),
    ('standard', 430.0, 844.0),
    ('standard', 844.0, 390.0),
    ('classic', 390.0, 844.0),
    ('base-camp', 390.0, 844.0),
  ]) {
    testWidgets('TRAINING EDIT opens both master routes in $mode at $width', (
      tester,
    ) async {
      await tester.runAsync(FontReadinessService.instance.ensureReady);
      final database = FakeIndexedDbDatabase();
      AppRepositoryRegistry.beginStartup(
        controller: AppInitializationController()..markReady(),
      );
      AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
      addTearDown(AppRepositoryRegistry.resetForTesting);
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const captureKey = ValueKey('training-edit-capture');
      final app = mode == 'base-camp'
          ? const BaseCampScreenEntry(
              screen: BaseCampScreen.training,
              child: TrainingEditPage(),
            )
          : const TrainingEditPage();
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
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
            home: app,
          ),
        ),
      );
      Future<void> pumpRoute() async {
        for (var i = 0; i < 16; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await pumpRoute();
      final standard = mode == 'standard';

      void checkTitle(String title) {
        if (mode == 'base-camp') {
          expect(
            find.descendant(
              of: find.byType(AppBar),
              matching: find.text(title),
            ),
            findsOneWidget,
          );
          return;
        }
        expect(find.bySemanticsLabel(title), findsOneWidget);
        if (!standard) return;
        final frame = find.byType(TrainingDotMatrixFrame);
        final glyphs = find.byType(TrainingDotMatrixGlyph);
        expect(
          tester
              .widgetList<TrainingDotMatrixGlyph>(glyphs)
              .map((g) => g.character),
          title.split(''),
        );
        final board = tester.getRect(frame);
        final screen = Offset.zero & Size(width, height);
        expect(screen.contains(board.topLeft), isTrue);
        expect(screen.contains(board.bottomRight), isTrue);
        for (var i = 0; i < title.length; i++) {
          final glyph = tester.getRect(glyphs.at(i));
          expect(board.contains(glyph.topLeft), isTrue);
          expect(board.contains(glyph.bottomRight), isTrue);
          final rows = TrainingDotMatrixGeometry.glyphs[title[i]]!;
          expect(rows, hasLength(7));
          expect(rows.every((row) => row.length == 5), isTrue);
          expect(rows.join().contains('1'), title[i] != ' ');
        }
        expect(
          find.byKey(const ValueKey('training-dot-matrix-marquee')),
          findsNothing,
        );
      }

      checkTitle('TRAINING EDIT');
      expect(find.text('EXERCISE'), findsOneWidget);
      expect(find.text('EQUIPMENT'), findsOneWidget);
      for (final category in ['EXERCISE', 'EQUIPMENT']) {
        final card = find.byKey(ValueKey('training-edit-card-$category'));
        expect(card, standard ? findsOneWidget : findsNothing);
        if (standard) {
          final decoration =
              tester.widget<DecoratedBox>(card).decoration as BoxDecoration;
          expect(decoration.color!.a, closeTo(.60, .005));
          expect(
            tester
                .getRect(card)
                .contains(tester.getCenter(find.text(category))),
            isTrue,
          );
        }
      }
      expect(
        find.byType(TrainingAmbientComparison),
        mode == 'standard' ? findsOneWidget : findsNothing,
      );

      Future<void> capture(String stage) async {
        const path = String.fromEnvironment('TRAINING_CAPTURE_DIR');
        if (path.isEmpty) return;
        await tester.runAsync(() async {
          final render = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(captureKey),
          );
          final image = await render.toImage();
          try {
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await File(
              '$path/$mode-${width.toInt()}-$stage.png',
            ).writeAsBytes(png!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      await capture('training-edit');
      await tester.tap(find.text('EXERCISE'));
      await pumpRoute();
      expect(find.text('ADD EXERCISE'), findsOneWidget);
      checkTitle(standard ? 'EXERCISE EDIT' : 'EXERCISE');
      await capture('exercise');
      final nested = tester.element(find.byType(TrainingMasterPage));
      Navigator.of(nested).pop();
      await pumpRoute();
      await tester.tap(find.text('EQUIPMENT'));
      await pumpRoute();
      expect(find.text('ADD EQUIPMENT'), findsOneWidget);
      checkTitle(standard ? 'EQUIPMENT EDIT' : 'EQUIPMENT');
      await capture('equipment');
      expect(tester.takeException(), isNull);
    });
  }
  test(
    'canonical backup restores archived equipment and exercise aliases',
    () async {
      final source = FakeIndexedDbDatabase();
      final sourceContainer = AppRepositoryContainer.indexedDb(source);
      await sourceContainer.operationState.createInitial(
        OperationLocalDate.parse('2026-08-25'),
      );
      final equipment = IndexedDbCustomTrainingEquipmentRepository(source);
      final device = await equipment.create(
        'Gym bench',
        EquipmentCategory.rack,
      );
      await equipment.setArchived(device.id, true);
      final exercises = IndexedDbCustomTrainingExerciseRepository(source);
      final exercise = await exercises.create('Original movement');
      await exercises.updateById(exercise.id, 'Renamed movement');
      final sourceBundle = await BackupExportService(
        database: source,
        controller: AppInitializationController()..markReady(),
      ).createCurrentBundle();
      final target = FakeIndexedDbDatabase();
      final importer = BackupImportService(
        database: target,
        controller: AppInitializationController()..markReady(),
        restore: () async {},
        restoreDeviceSettings: (_) async {},
      );
      final restored = await importer.execute(
        await importer.dryRun(
          BackupV14Transform.hydratePackage(
            sourceBundle.normal,
            sourceBundle.audit,
          ),
          BackupImportMode.replaceAll,
        ),
      );
      expect(restored.success, isTrue, reason: restored.message);
      final restoredEquipment =
          await IndexedDbCustomTrainingEquipmentRepository(target).findAll();
      expect(restoredEquipment.single.id, device.id);
      expect(restoredEquipment.single.archived, isTrue);
      final restoredExercise = await IndexedDbCustomTrainingExerciseRepository(
        target,
      ).findById(exercise.id);
      expect(restoredExercise?.name, 'Renamed movement');
      expect(restoredExercise?.previousNames, ['Original movement']);
    },
  );
  test(
    'same-name historical equipment stays separate and formal records stay intact',
    () async {
      final database = FakeIndexedDbDatabase();
      final training = AppRepositoryContainer.indexedDb(database).training;
      for (final day in [21, 22]) {
        await training.saveNewV2(
          TrainingSessionV2(
            date: '2026-08-${day}T10:00:00+09:00',
            exercises: [
              TrainingExerciseV2(
                exerciseName: 'Bench Press',
                order: 1,
                equipment: TrainingEquipmentSnapshot(name: 'Local gym bench'),
              ),
            ],
          ),
        );
      }
      final before = (await training.findAllRecords())
          .map((r) => r.v2Data!.toJson())
          .toList();
      final repository = IndexedDbCustomTrainingEquipmentRepository(database);
      await repository.registerHistoricalOccurrences();
      await repository.registerHistoricalOccurrences();
      final records = await repository.findAll();
      expect(records, hasLength(2));
      expect(records.map((v) => v.id).toSet(), hasLength(2));
      expect(records.map((v) => v.category), everyElement(isNull));
      final changed = await repository.update(
        records.first.id,
        'North bench',
        EquipmentCategory.rack,
      );
      expect(changed.id, records.first.id);
      expect(
        changed.historicalOccurrences,
        records.first.historicalOccurrences,
      );
      await expectLater(repository.deleteUnused(changed.id), throwsStateError);
      await repository.setArchived(changed.id, true);
      expect(
        (await repository.findAll())
            .firstWhere((v) => v.id == changed.id)
            .archived,
        isTrue,
      );
      await repository.setArchived(changed.id, false);
      final unresolved = records.last.id == changed.id
          ? records.first
          : records.last;
      await repository.linkHistoricalOccurrence(
        historicalId: unresolved.id,
        equipmentId: changed.id,
      );
      final linked = (await repository.findAll()).single;
      expect(linked.id, changed.id);
      expect(linked.historicalOccurrences, hasLength(2));
      expect(
        (await training.findAllRecords())
            .map((r) => r.v2Data!.toJson())
            .toList(),
        before,
      );
      expect(
        BackupStoreRegistry.validateAndSort(
          BackupSections.customEquipment,
          (await repository.findAll()).map((v) => v.toRecord()).toList(),
        ),
        hasLength(1),
      );
    },
  );

  test(
    'master repositories keep stable IDs and block draft-bound deletion',
    () async {
      final database = FakeIndexedDbDatabase();
      final exercises = IndexedDbCustomTrainingExerciseRepository(database);
      final equipment = IndexedDbCustomTrainingEquipmentRepository(database);
      final exercise = await exercises.create('Custom lift');
      final device = await equipment.create(
        'Custom machine',
        EquipmentCategory.machine,
      );
      final renamed = await exercises.updateById(
        exercise.id,
        'Custom lift renamed',
      );
      expect(renamed.id, exercise.id);
      expect(renamed.previousNames, [exercise.name]);
      await expectLater(exercises.create(exercise.name), throwsA(anything));
      final drafts = IndexedDbActiveTrainingDraftRepository(database);
      await drafts.save(
        ActiveTrainingDraft(
          operationDate: '2026-08-25',
          entryState: {
            'exercises': [
              {
                'exerciseName': exercise.name,
                'equipment': device.snapshot.toJson(),
              },
            ],
          },
        ),
      );
      await expectLater(exercises.deleteUnused(exercise.id), throwsStateError);
      await expectLater(equipment.deleteUnused(device.id), throwsStateError);
      await drafts.deleteByOperationDate('2026-08-25');
      await exercises.deleteUnused(exercise.id);
      await equipment.deleteUnused(device.id);
      expect(await exercises.findAll(), isEmpty);
      expect(await equipment.findAll(), isEmpty);
    },
  );
}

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
import 'package:or_app/core/models/training_set_v2.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/core/widgets/mixed_script_text.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/widgets/section_header.dart';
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
import 'package:or_app/features/training/models/training_record_read_model.dart';
import 'package:or_app/features/training/repository/indexed_db_custom_training_equipment_repository.dart';
import 'package:or_app/features/training/repository/indexed_db_custom_training_exercise_repository.dart';
import 'package:or_app/features/training/services/training_equipment_candidates.dart';
import 'package:or_app/features/training/services/exercise_equipment_mapping.dart';
import 'package:or_app/features/training/services/training_plan_reference_data.dart';
import 'package:or_app/features/training/training_edit_page.dart';
import 'package:or_app/features/training/training_entry_page.dart';
import 'package:or_app/features/training/training_page.dart';
import 'package:or_app/features/training/widgets/training_ambient_comparison.dart';
import 'package:or_app/features/training/widgets/training_dot_matrix_title.dart';
import 'package:or_app/features/training/widgets/training_equipment_field.dart';
import 'package:or_app/features/training_analysis/services/training_analysis_service.dart';
import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  test(
    'built-in and registered equipment have equivalent Plan references',
    () async {
      final container = AppRepositoryContainer.indexedDb(
        FakeIndexedDbDatabase(),
      );
      final equipment = IndexedDbCustomTrainingEquipmentRepository(
        container.database,
      );
      final custom = await equipment.create(
        'Studio rack',
        EquipmentCategory.rack,
      );
      final preset = TrainingEquipmentSnapshot(
        catalogId: 'power_rack',
        name: 'Power Rack',
      );
      TrainingPlanReferenceData referencesFor(
        List<TrainingRecordReadModel> records,
      ) => TrainingPlanReferenceData(
        records,
        '2026-08-25',
        equipmentMasters: [custom],
      );
      final empty = referencesFor([]);
      expect(
        empty
            .choices(TrainingMethod.fullBody, TrainingSplitSession.a)
            .first
            .map((choice) => choice.key),
        containsAll([
          TrainingPlanExerciseChoice('Bench Press', preset).key,
          TrainingPlanExerciseChoice('Bench Press', custom.snapshot).key,
        ]),
      );
      for (final snapshot in [preset, custom.snapshot]) {
        for (final (day, kilos) in [(20, 70.0), (21, 80.0)]) {
          await container.training.saveNewV2(
            TrainingSessionV2(
              date: '2026-08-${day}T10:00:00+09:00',
              exercises: [
                TrainingExerciseV2(
                  exerciseName: 'Bench Press',
                  order: 1,
                  equipment: snapshot,
                  sets: [
                    TrainingSetV2(
                      setNo: 1,
                      setType: TrainingSetType.main,
                      weightKg: kilos,
                      reps: 5,
                    ),
                  ],
                ),
              ],
            ),
          );
        }
      }
      final references = referencesFor(
        await container.training.findAllRecords(),
      );
      final sourceIds = <String>{};
      for (final snapshot in [preset, custom.snapshot]) {
        final identity = trainingPlanIdentity('Bench Press', snapshot);
        final best = references.best(identity, TrainingBestType.maxWeight)!;
        final recent = references.average(identity, 3);
        expect(best.statistics.topSet?.weightKg, 80);
        expect(recent.available, 2);
        expect(recent.derivedStatistics?['averageMainSetTopWeightKg'], 75);
        sourceIds.addAll(recent.samples.map((item) => item.record.id));
      }
      for (final snapshot in [preset, custom.snapshot]) {
        final identity = trainingPlanIdentity('Bench Press', snapshot);
        final pair = references.average(identity, 3).samples;
        final analysis = await TrainingAnalysisService(
          container: container,
        ).prepare(pair.first.record.id);
        expect(analysis.prompt, contains(pair.last.record.id));
        for (final other in sourceIds.difference(
          pair.map((item) => item.record.id).toSet(),
        )) {
          expect(analysis.prompt, isNot(contains(other)));
        }
      }
      expect(sourceIds, hasLength(4));
      final all = await container.training.findAllRecords();
      final saved = all.firstWhere(
        (record) =>
            record.v2Data!.exercises.single.equipment!.catalogId == custom.id,
      );
      await equipment.setArchived(custom.id, true);
      await expectLater(
        container.training.saveNewV2(saved.v2Data!),
        throwsA(anything),
      );
      await container.training.updateV2ById(saved.id, saved.v2Data!);
      expect((await container.training.findAllRecords()).length, all.length);
      await equipment.setArchived(custom.id, false);
      await equipment.registerHistoricalOccurrences();
      expect((await equipment.findAll()).single.historicalOccurrences, isEmpty);
    },
  );

  testWidgets(
    'inline equipment is reused by two formal sessions and never becomes a legacy item',
    (tester) async {
      final database = FakeIndexedDbDatabase();
      final container = AppRepositoryContainer.indexedDb(database);
      AppRepositoryRegistry.beginStartup(
        controller: AppInitializationController()..markReady(),
      );
      AppRepositoryRegistry.install(container);
      addTearDown(AppRepositoryRegistry.resetForTesting);
      await container.operationState.createInitial(
        OperationLocalDate.parse('2026-08-25'),
      );
      final equipment = IndexedDbCustomTrainingEquipmentRepository(database);
      final drafts = IndexedDbActiveTrainingDraftRepository(database);
      tester.view.physicalSize = const Size(600, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> openEntry() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            home: PresentationCapabilities(
              decorativeEffects: false,
              child: TrainingEntryPage(activeTrainingDraftRepository: drafts),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      const name = 'ELEIKO パワーラック';
      String? masterId;
      for (final weight in ['70', '80']) {
        await openEntry();
        await tap(find.text('START TRAINING'));
        await tap(find.byKey(const Key('exercise-selector')));
        await tap(find.text('ベンチプレス').first);
        await tap(find.byKey(const Key('v2-exercise-0-equipment')));
        if (masterId == null) {
          await tap(find.text('CUSTOM EQUIPMENT'));
          await tester.enterText(find.widgetWithText(TextField, 'NAME'), name);
          await tester.pump();
          await tap(find.text('CATEGORY'));
          await tap(find.text('rack').last);
          database.failNextPutForStore =
              IndexedDbStoreNames.customTrainingEquipment;
          await tester.tap(find.text('SAVE'));
          await tester.pump(const Duration(milliseconds: 450));
          await tester.pump(const Duration(milliseconds: 350));
          expect(
            find.textContaining('Fake store operation failed'),
            findsWidgets,
          );
          expect(await equipment.findAll(), isEmpty);
          expect(await container.training.findAllRecords(), isEmpty);
          final failedDraft = await drafts.findByOperationDate('2026-08-25');
          expect(
            (failedDraft!.entryState!['exercises'] as List).single['equipment'],
            isNull,
          );
          await tap(find.text('CUSTOM EQUIPMENT'));
          await tester.enterText(find.widgetWithText(TextField, 'NAME'), name);
          await tester.pump();
          await tap(find.text('CATEGORY'));
          await tap(find.text('rack').last);
          await tap(find.text('SAVE'));
        } else {
          await tap(find.text(name).last);
        }
        final master = (await equipment.findAll()).single;
        masterId ??= master.id;
        expect(master.id, masterId);
        expect(master.name, name);
        expect(master.category, EquipmentCategory.rack);
        expect(master.historicalOccurrences, isEmpty);
        final draft = await drafts.findByOperationDate('2026-08-25');
        final exercise =
            (draft?.entryState?['exercises'] as List).single as Map;
        expect(exercise['equipment'], {'catalogId': masterId, 'name': name});
        await expectLater(equipment.deleteUnused(masterId), throwsStateError);
        await tester.enterText(
          find.widgetWithText(TextField, 'WEIGHT'),
          weight,
        );
        await tester.enterText(find.widgetWithText(TextField, 'REPS'), '5');
        await tap(find.text('SAVE TRAINING'));
        await tap(find.text('NO'));
        await equipment.registerHistoricalOccurrences();
        await equipment.registerHistoricalOccurrences();
        expect((await equipment.findAll()).single.id, masterId);
        expect(await drafts.findByOperationDate('2026-08-25'), isNull);
      }
      final records = await container.training.findAllRecords();
      expect(records, hasLength(2));
      final snapshots = records.map(
        (record) => record.v2Data!.exercises.single.equipment!.toJson(),
      );
      expect(snapshots, everyElement({'catalogId': masterId, 'name': name}));
      final before = records.map((record) => record.v2Data!.toJson()).toList();
      await expectLater(equipment.deleteUnused(masterId!), throwsStateError);
      await equipment.update(
        masterId,
        'ELEIKO Rack renamed',
        EquipmentCategory.rack,
      );
      await equipment.setArchived(masterId, true);
      await equipment.setArchived(masterId, false);
      expect((await equipment.findAll()).single.id, masterId);
      expect(
        (await container.training.findAllRecords())
            .map((r) => r.v2Data!.toJson())
            .toList(),
        before,
      );
      final current = (await equipment.findAll()).single;
      final catalog = await equipment.loadCatalog();
      expect(
        catalog
            .selectable(compatibleEquipment('Bench Press'))
            .map((v) => v.catalogId),
        containsAll(['power_rack', masterId]),
      );
      final references = TrainingPlanReferenceData(
        records,
        '2026-08-25',
        equipmentMasters: [current],
      );
      final identity = trainingPlanIdentity('Bench Press', current.snapshot);
      final average = references.average(identity, 3);
      expect(average.available, 2);
      expect(average.derivedStatistics?['averageMainSetTopWeightKg'], 75);
      expect(
        references
            .best(identity, TrainingBestType.maxWeight)
            ?.statistics
            .topSet
            ?.weightKg,
        80,
      );
      expect(
        references
            .average(trainingPlanIdentity('Bench Press', null), 3)
            .available,
        0,
      );

      final bundle = await BackupExportService(
        database: database,
        clock: () => DateTime.utc(2026, 8, 25),
      ).createCurrentBundle();
      expect(bundle.normal.schemaVersion, 19);
      final restored = FakeIndexedDbDatabase();
      final importer = BackupImportService(
        database: restored,
        controller: AppInitializationController()..markReady(),
        restore: () async {},
        restoreDeviceSettings: (_) async {},
      );
      expect(
        (await importer.execute(
          await importer.dryRun(
            BackupV14Transform.hydratePackage(bundle.normal, bundle.audit),
            BackupImportMode.replaceAll,
          ),
        )).success,
        isTrue,
      );
      expect(
        (await IndexedDbCustomTrainingEquipmentRepository(
          restored,
        ).findAll()).single.id,
        masterId,
      );
      final restoredRecords = await AppRepositoryContainer.indexedDb(
        restored,
      ).training.findAllRecords();
      expect(
        restoredRecords.map((r) => r.id),
        unorderedEquals(records.map((r) => r.id)),
      );
      expect(
        restoredRecords.map(
          (r) => r.v2Data!.exercises.single.equipment!.toJson(),
        ),
        everyElement({'catalogId': masterId, 'name': name}),
      );
    },
  );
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
      const exerciseName = 'Custom cable press';
      const equipmentName = 'Longname adjustable dual cable training station';
      const archivedName = 'Retired independent cable station';
      final exerciseRepository = IndexedDbCustomTrainingExerciseRepository(
        database,
      );
      final equipmentRepository = IndexedDbCustomTrainingEquipmentRepository(
        database,
      );
      final exercise = await exerciseRepository.create(exerciseName);
      await exerciseRepository.setArchived(exercise.id, true);
      await exerciseRepository.create('Custom standing press');
      await equipmentRepository.create(
        equipmentName,
        EquipmentCategory.machine,
      );
      await AppRepositoryRegistry.container.training.saveNewV2(
        TrainingSessionV2(
          date: '2026-08-24T10:00:00+09:00',
          exercises: [
            TrainingExerciseV2(
              exerciseName: exerciseName,
              order: 1,
              equipment: TrainingEquipmentSnapshot(name: archivedName),
            ),
          ],
        ),
      );
      await equipmentRepository.registerHistoricalOccurrences();
      final retired = (await equipmentRepository.findAll()).singleWhere(
        (item) => item.name == archivedName,
      );
      await equipmentRepository.setArchived(retired.id, true);
      tester.view.physicalSize = Size(width * 3, height * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const captureKey = ValueKey('training-edit-capture');
      final app = mode == 'base-camp'
          ? const BaseCampScreenEntry(
              screen: BaseCampScreen.training,
              child: TrainingPage(),
            )
          : const TrainingPage();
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
      Finder button(String text) => find.byWidgetPredicate(
        (widget) => widget is OperationButton && widget.text == text,
      );
      Finder copy(String text) => find.byWidgetPredicate(
        (widget) => widget is MixedScriptText && widget.data == text,
      );
      Finder header(String title) => find.byWidgetPredicate(
        (widget) => widget is SectionHeader && widget.title == title,
      );
      const topCopy = 'トレーニングで使用する種目・器具を登録・編集・管理します。';
      final editButton = button('TRAINING EDIT');
      await tester.ensureVisible(editButton);
      await pumpRoute();
      expect(copy(topCopy), findsOneWidget);
      expect(
        tester.getBottomLeft(copy(topCopy)).dy,
        lessThan(tester.getTopLeft(editButton).dy),
      );
      if (mode == 'base-camp') {
        expect(copy('TRAINING EDIT'), findsNWidgets(2));
      } else {
        final editHeader = tester.getTopLeft(header('TRAINING EDIT')).dy;
        expect(
          tester.getBottomLeft(header('ANALYSIS REPORT')).dy,
          lessThan(editHeader),
        );
        expect(editHeader, lessThan(tester.getTopLeft(copy(topCopy)).dy));
        expect(
          tester.getBottomLeft(editButton).dy,
          lessThan(tester.getTopLeft(header('REPORT SYNC')).dy),
        );
      }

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

      Future<void> capture(String stage) async {
        const path = String.fromEnvironment('TRAINING_CAPTURE_DIR');
        if (path.isEmpty) return;
        await tester.runAsync(() async {
          final render = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(captureKey),
          );
          final image = await render.toImage(pixelRatio: 3);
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

      final cards = find.byKey(const ValueKey('training-master-item-card'));
      void checkRows() {
        if (!standard) {
          expect(cards, findsNothing);
          return;
        }
        final tiles = find.byType(ListTile);
        expect(cards.evaluate().length, tiles.evaluate().length);
        expect(cards, findsWidgets);
        for (var i = 0; i < tiles.evaluate().length; i++) {
          final tile = tiles.at(i);
          final surface = find.ancestor(of: tile, matching: cards);
          final box = tester.widget<DecoratedBox>(surface);
          final decoration = box.decoration as BoxDecoration;
          expect(
            decoration.color,
            const Color(0xFF101E2D).withValues(alpha: .85),
          );
          expect(decoration.border, Border.all(color: const Color(0xFF496275)));
          final rect = tester.getRect(surface);
          final inner = tester.getRect(tile);
          expect(inner.left - rect.left, 12);
          expect(inner.right + 12, rect.right);
          expect(inner.top - rect.top, 12);
          expect(inner.bottom + 12, rect.bottom);
        }
      }

      await capture('training-top');
      await tester.tap(editButton);
      await pumpRoute();
      checkTitle('TRAINING EDIT');
      expect(
        find.byType(TrainingAmbientComparison),
        standard ? findsOneWidget : findsNothing,
      );
      expect(cards, findsNothing);
      for (final (name, description) in [
        ('EXERCISE', 'トレーニング種目の新規登録・編集・削除を行います。'),
        ('EQUIPMENT', 'トレーニング器具の新規登録・編集・削除を行います。'),
      ]) {
        expect(copy(description), findsOneWidget);
        expect(
          mode == 'base-camp' ? find.text(name) : header(name),
          mode == 'base-camp' ? findsNWidgets(2) : findsOneWidget,
        );
        expect(
          tester.getBottomLeft(copy(description)).dy,
          lessThan(tester.getTopLeft(button(name)).dy),
        );
        expect(find.byKey(ValueKey('training-edit-card-$name')), findsNothing);
        expect(
          tester.widget<OperationButton>(button(name)).icon,
          Icons.fitness_center,
        );
      }
      await capture('training-edit');
      await tester.tap(button('EXERCISE'));
      await pumpRoute();
      expect(find.text('ADD EXERCISE'), findsOneWidget);
      checkTitle(standard ? 'EXERCISE EDIT' : 'EXERCISE');
      expect(find.text(exerciseName), findsOneWidget);
      expect(find.text('Custom standing press'), findsOneWidget);
      expect(find.textContaining('ARCHIVED'), findsOneWidget);
      expect(find.textContaining('recorded sessions'), findsOneWidget);
      checkRows();
      await capture('exercise');
      final nested = tester.element(find.byType(TrainingMasterPage));
      Navigator.of(nested).pop();
      await pumpRoute();
      await tester.ensureVisible(button('EQUIPMENT'));
      await tester.tap(button('EQUIPMENT'));
      await pumpRoute();
      expect(find.text('ADD EQUIPMENT'), findsOneWidget);
      checkTitle(standard ? 'EQUIPMENT EDIT' : 'EQUIPMENT');
      expect(find.text(equipmentName), findsOneWidget);
      expect(find.text(archivedName), findsOneWidget);
      expect(find.textContaining('ARCHIVED'), findsOneWidget);
      expect(
        find.textContaining(retired.id.substring(retired.id.length - 8)),
        findsOneWidget,
      );
      expect(
        find.textContaining('Unresolved legacy snapshot (1)'),
        findsOneWidget,
      );
      checkRows();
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
                equipment: TrainingEquipmentSnapshot(
                  name: 'Hammer Strength Linear Leg Press',
                ),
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

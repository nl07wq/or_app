import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/training/training_entry_page.dart';
import 'package:or_app/features/training/widgets/training_plan_chalkboard.dart';
import 'package:or_app/features/training/widgets/exercise_selector.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('Base Camp entry board at $width, scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(AppRepositoryRegistry.resetForTesting);
        AppRepositoryRegistry.resetForTesting();
        final initialization = AppInitializationController()..markReady();
        AppRepositoryRegistry.beginStartup(controller: initialization);
        final database = FakeIndexedDbDatabase();
        seedOperationState(database, '2026-07-31');
        AppRepositoryRegistry.install(
          AppRepositoryContainer.indexedDb(database),
        );
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: BaseCampScreenEntry(
                screen: BaseCampScreen.training,
                child: child!,
              ),
            ),
            home: const TrainingEntryPage(),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(TrainingPlanChalkboard), findsWidgets);
        expect(find.text('SESSION'), findsOneWidget);
        final selector = tester.widget<ExerciseSelector>(
          find.byType(ExerciseSelector),
        );
        selector.controller.text = '非常に長い日本語の種目名と器具名を含むトレーニング';
        await tester.pump(const Duration(milliseconds: 100));
        final addSet = find.widgetWithText(ElevatedButton, 'ADD SET');
        for (var i = 0; i < 4; i++) {
          tester.widget<ElevatedButton>(addSet).onPressed!();
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('SET 5'), findsOneWidget);
        tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'START TRAINING'),
        ).onPressed!();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('ACTIVE'), findsWidgets);
        tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'PAUSE TRAINING'),
        ).onPressed!();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('PAUSED'), findsWidgets);
        final add = find.widgetWithText(OutlinedButton, 'ADD CARDIO');
        tester.widget<OutlinedButton>(add).onPressed!();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('CARDIO 1'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

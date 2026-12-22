import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/training_set_v2.dart';
import 'package:or_app/features/training/models/training_v2_form_controller.dart';
import 'package:or_app/features/training/widgets/training_plan_chalkboard.dart';
import 'package:or_app/features/training/widgets/training_set_v2_editor.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('SET board $width scale $scale', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final exercise = TrainingV2ExerciseFormController();
        addTearDown(exercise.dispose);
        final set = exercise.sets.first;
        set.setType = TrainingSetType.warmUp;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                  width: width - 64,
                    child: TrainingEntryBoardScope(
                      enabled: true,
                      child: Theme(
                        data: trainingEntryBoardTheme(ThemeData()),
                        child: TrainingSetV2Editor(
                          controller: exercise,
                          activeBase: Colors.green,
                          onChanged: () {},
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final weight = find.byKey(const Key('v2-set-0-weight'));
        final reps = find.byKey(const Key('v2-set-0-reps'));
        final rpe = find.byKey(const Key('v2-set-0-rpe'));
        final rest = find.byKey(const Key('v2-set-0-rest'));
        expect(
          tester.getRect(weight).right,
          lessThan(tester.getRect(reps).left),
        );
        expect(tester.getRect(rpe).right, lessThan(tester.getRect(rest).left));
        final weightGrid = find.byKey(const Key('v2-set-0-weight-adjustments'));
        final repsGrid = find.byKey(const Key('v2-set-0-reps-adjustments'));
        Future<void> press(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pump();
        }

        set.weight.text = '20';
        set.reps.text = '10';
        await press(
          find.descendant(of: weightGrid, matching: find.text('+2.5')),
        );
        expect(set.weight.text, '22.5');
        expect(set.reps.text, '10');
        await press(find.descendant(of: repsGrid, matching: find.text('+1')));
        expect(set.weight.text, '22.5');
        expect(set.reps.text, '11');
        for (final seconds in [30, 45, 60, 90, 120]) {
          await press(find.widgetWithText(OutlinedButton, '$seconds'));
          expect(set.rest.text, '$seconds');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

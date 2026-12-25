import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/models/training_v2_form_controller.dart';
import 'package:or_app/features/training/services/training_cardio_calorie_calculator.dart';
import 'package:or_app/features/training/widgets/training_cardio_v2_editor.dart';
import 'package:or_app/features/training/widgets/training_plan_chalkboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('IBMPlexMono')
      ..addFont(rootBundle.load('assets/fonts/IBMPlexMono-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/IBMPlexMono-Bold.ttf'));
    await loader.load();
    final japaneseLoader = FontLoader('MPlus1Code')
      ..addFont(rootBundle.load('assets/fonts/MPLUS1Code-wght.ttf'));
    await japaneseLoader.load();
  });

  Future<void> saveEvidence(WidgetTester tester, String name) async {
    if (Platform.environment['CARDIO_EVIDENCE'] != '1') return;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    for (final (key, prefix) in [
      ('cardio-duration-dialog-evidence', ''),
      ('cardio-duration-full-dialog-evidence', 'full-'),
    ]) {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(ValueKey(key)),
      );
      if (boundary.debugNeedsPaint) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final directory = Directory('build/cardio-duration-evidence');
        await directory.create(recursive: true);
        await File(
          '${directory.path}/$prefix$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('three cardio wheels $width / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final session = TrainingV2FormController.newSession(
          now: DateTime(2026, 12, 24),
        );
        session.addCardio();
        final cardio = session.cardioEntries.single..duration.text = '5:00';
        addTearDown(session.dispose);
        final behind = ScrollController();
        addTearDown(behind.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: Theme(
                  data: trainingEntryBoardTheme(Theme.of(context)),
                  child: Scaffold(
                    body: TrainingEntryBoardScope(
                      enabled: true,
                      child: ListView(
                        controller: behind,
                        children: [
                          TrainingCardioV2Editor(
                            index: 0,
                            controller: cardio,
                            expanded: true,
                            calorieResult:
                                const TrainingCardioCalorieResult.uncomputed(
                                  TrainingCardioCalculationFailure.missingMets,
                                ),
                            onToggle: () {},
                            onDelete: () {},
                            onChanged: () {},
                          ),
                          const SizedBox(height: 1000),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        behind.jumpTo(100);
        await tester.pump();
        final trigger = find.byKey(const Key('v2-cardio-0-duration'));
        expect(tester.widget<TextField>(trigger).canRequestFocus, isFalse);
        await tester.ensureVisible(trigger);
        await tester.pumpAndSettle();
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        final dialogSurface = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byWidgetPredicate(
            (widget) => widget is Material && widget.type == MaterialType.card,
          ),
        );
        expect(dialogSurface, findsOneWidget);
        expect(tester.getRect(dialogSurface).height, lessThan(600));
        final backgroundOffset = behind.offset;
        final columns = [
          for (final key in [
            'cardio-duration-hours',
            'cardio-duration-minutes',
            'cardio-duration-seconds',
          ])
            find.byKey(ValueKey(key)),
        ];
        final rects = [for (final column in columns) tester.getRect(column)];
        expect(rects[0].top, closeTo(rects[1].top, 1));
        expect(rects[1].top, closeTo(rects[2].top, 1));
        expect(rects.every((rect) => rect.width <= 96), isTrue);
        expect(rects.every((rect) => (rect.height - 236).abs() < 1), isTrue);
        expect(rects[0].right, lessThan(rects[1].left));
        expect(rects[1].right, lessThan(rects[2].left));
        await saveEvidence(tester, 'cardio-$width-$scale-stopped');
        for (final label in ['HOURS', 'MINUTES', 'SECONDS']) {
          expect(find.text(label), findsOneWidget);
        }
        final minutes = find.byKey(const ValueKey('cardio-duration-minutes'));
        final minuteWheelBeforeDrag = tester.widget<ListWheelScrollView>(
          find.descendant(
            of: minutes,
            matching: find.byType(ListWheelScrollView),
          ),
        );
        expect(
          (minuteWheelBeforeDrag.controller! as FixedExtentScrollController)
              .selectedItem,
          5,
        );
        final minutePositionBeforeDrag =
            (minuteWheelBeforeDrag.controller! as FixedExtentScrollController)
                .position
                .pixels;
        final minuteWheelFinder = find.descendant(
          of: minutes,
          matching: find.byType(ListWheelScrollView),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(minuteWheelFinder),
        );
        await gesture.moveBy(const Offset(0, -32));
        await tester.pump(const Duration(milliseconds: 70));
        expect(behind.offset, backgroundOffset);
        final minuteWheelDuringDrag = tester.widget<ListWheelScrollView>(
          find.descendant(
            of: minutes,
            matching: find.byType(ListWheelScrollView),
          ),
        );
        expect(
          (minuteWheelDuringDrag.controller! as FixedExtentScrollController)
              .position
              .pixels,
          isNot(minutePositionBeforeDrag),
        );
        await saveEvidence(tester, 'cardio-$width-$scale-dragging');
        await gesture.up();
        await tester.pumpAndSettle();
        final minuteWheelAfterDrag = tester.widget<ListWheelScrollView>(
          find.descendant(
            of: minutes,
            matching: find.byType(ListWheelScrollView),
          ),
        );
        expect(
          (minuteWheelAfterDrag.controller! as FixedExtentScrollController)
              .selectedItem,
          isNot(5),
        );
        expect(minuteWheelAfterDrag.itemExtent, 46);
        expect(cardio.duration.text, '5:00');
        await tester.tap(find.text('CANCEL'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(cardio.duration.text, '5:00');

        await tester.tap(trigger);
        await tester.pump(const Duration(milliseconds: 500));
        final minuteWheel = tester.widget<ListWheelScrollView>(
          find.descendant(
            of: minutes,
            matching: find.byType(ListWheelScrollView),
          ),
        );
        final minuteController =
            minuteWheel.controller! as FixedExtentScrollController;
        expect(minuteController.selectedItem, 5);
        await tester.drag(minutes, const Offset(0, 3200));
        await tester.pumpAndSettle();
        expect(minuteController.selectedItem, 0);
        final secondsFinder = find.byKey(
          const ValueKey('cardio-duration-seconds'),
        );
        final secondsWheel = tester.widget<ListWheelScrollView>(
          find.descendant(
            of: secondsFinder,
            matching: find.byType(ListWheelScrollView),
          ),
        );
        final secondController =
            secondsWheel.controller! as FixedExtentScrollController;
        await tester.drag(secondsFinder, const Offset(0, -4000));
        await tester.pumpAndSettle();
        expect(secondController.selectedItem, 59);
        expect(minuteController.selectedItem, 0);
        await tester.drag(secondsFinder, const Offset(0, 4000));
        await tester.pumpAndSettle();
        await tester.drag(minutes, const Offset(0, -44));
        await tester.pumpAndSettle();
        expect(minuteController.selectedItem, 1);
        expect(secondController.selectedItem, 0);
        final hourWheel = tester.widget<ListWheelScrollView>(
          find.descendant(
            of: find.byKey(const ValueKey('cardio-duration-hours')),
            matching: find.byType(ListWheelScrollView),
          ),
        );
        final hourController =
            hourWheel.controller! as FixedExtentScrollController;
        await tester.drag(minutes, const Offset(0, -4000));
        await tester.pumpAndSettle();
        await tester.drag(secondsFinder, const Offset(0, -4000));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const ValueKey('cardio-duration-hours')),
          const Offset(0, -6000),
        );
        await tester.pumpAndSettle();
        expect(minuteController.selectedItem, 59);
        expect(secondController.selectedItem, 59);
        expect(hourController.selectedItem, 99);
        final durationBeforeApply = cardio.duration.text;
        expect(durationBeforeApply, '5:00');
        await tester.tap(find.text('APPLY'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(cardio.duration.text, '99:59:59');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('STANDARD cardio duration keeps its dropdowns', (tester) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = TrainingV2FormController.newSession(
      now: DateTime(2026, 12, 24),
    );
    session.addCardio();
    final cardio = session.cardioEntries.single;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TrainingEntryBoardScope(
          enabled: false,
          child: Scaffold(
            body: TrainingCardioV2Editor(
              index: 0,
              controller: cardio,
              expanded: true,
              calorieResult: const TrainingCardioCalorieResult.uncomputed(
                TrainingCardioCalculationFailure.missingMets,
              ),
              onToggle: () {},
              onDelete: () {},
              onChanged: () {},
            ),
          ),
        ),
      ),
    );
    final durationField = find.byKey(const Key('v2-cardio-0-duration'));
    expect(tester.widget<TextField>(durationField).canRequestFocus, isTrue);
    await tester.tap(durationField);
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<int>), findsNWidgets(3));
    expect(find.byType(ListWheelScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

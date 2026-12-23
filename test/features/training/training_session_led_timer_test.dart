import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/models/training_v2_form_controller.dart';
import 'package:or_app/features/training/widgets/training_plan_chalkboard.dart';
import 'package:or_app/features/training/widgets/training_session_v2_form.dart';

void main() {
  if (Platform.environment['TRAINING_LED_EVIDENCE'] == '1') {
    setUpAll(() async {
      for (final entry in {
        'MPlus1Code': 'assets/fonts/MPLUS1Code-wght.ttf',
        'IBMPlexMono': 'assets/fonts/IBMPlexMono-Regular.ttf',
      }.entries) {
        final loader = FontLoader(entry.key)
          ..addFont(
            Future.value(
              ByteData.sublistView(File(entry.value).readAsBytesSync()),
            ),
          );
        await loader.load();
      }
    });
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('capture LED session $width / $scale', (tester) async {
          tester.view.physicalSize = Size(width, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final controller = TrainingV2FormController.newSession(
            now: DateTime(2026, 12, 23, 10),
          )..startTraining(DateTime(2026, 12, 23, 10));
          addTearDown(controller.dispose);
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: TrainingEntryBoardScope(
                        enabled: true,
                        child: Theme(
                          data: trainingEntryBoardTheme(Theme.of(context)),
                          child: RepaintBoundary(
                            key: key,
                            child: TrainingSessionV2Form(
                              controller: controller,
                              active: true,
                              now: () => DateTime(2026, 12, 23, 11),
                              onChanged: () {},
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final directory = Directory('build/training-led-evidence')
              ..createSync(recursive: true);
            File(
              '${directory.path}/session-$width-$scale.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('LED instrument and session controls $width / $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final now = DateTime(2026, 12, 23, 10);
        final controller = TrainingV2FormController.newSession(now: now);
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: StatefulBuilder(
              builder: (context, refresh) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: TrainingEntryBoardScope(
                    enabled: true,
                    child: Theme(
                      data: trainingEntryBoardTheme(Theme.of(context)),
                      child: SingleChildScrollView(
                        child: TrainingSessionV2Form(
                          controller: controller,
                          active: true,
                          now: () => now,
                          onChanged: () => refresh(() {}),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.bySemanticsLabel('経過時間 00:00:00'), findsOneWidget);
        final timer = find.byType(TrainingSessionLedTimer);
        final bounds = tester.getRect(
          find.descendant(of: timer, matching: find.byType(CustomPaint)).first,
        );
        expect(bounds.width, lessThanOrEqualTo(310));
        await tester.ensureVisible(find.text('START TRAINING'));
        await tester.tap(find.text('START TRAINING'));
        await tester.pump();
        expect(controller.startTime, isNotNull);
        await tester.ensureVisible(find.text('PAUSE TRAINING'));
        await tester.tap(find.text('PAUSE TRAINING'));
        await tester.pump();
        expect(controller.isPaused, isTrue);
        await tester.ensureVisible(find.text('RESUME TRAINING'));
        await tester.tap(find.text('RESUME TRAINING'));
        await tester.pump();
        expect(controller.isPaused, isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
      });

      testWidgets('LED readouts stay centered $width / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        for (final value in ['00:00:00', '00:00:59', '00:01:00', '01:00:00']) {
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(
                    body: TrainingSessionLedTimer(
                      label: 'DURATION',
                      value: value,
                      status: 'ENDED',
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(find.bySemanticsLabel('所要時間 $value'), findsOneWidget);
          final rect = tester.getRect(find.byType(TrainingSessionLedTimer));
          expect(rect.center.dx, closeTo(width / 2, 0.01));
          expect(tester.takeException(), isNull);
        }
        semantics.dispose();
      });
    }
  }
}

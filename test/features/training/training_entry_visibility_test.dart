import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/models/training_v2_form_controller.dart';
import 'package:or_app/features/training/widgets/training_plan_chalkboard.dart';
import 'package:or_app/features/training/widgets/training_session_v2_form.dart';
import 'package:or_app/features/training/widgets/training_set_v2_editor.dart';

void main() {
  if (Platform.environment['TRAINING_ENTRY_EVIDENCE'] == '1') {
    setUpAll(() async {
      for (final entry in {
        'MPlus1Code': 'assets/fonts/MPLUS1Code-wght.ttf',
        'IBMPlexMono': 'assets/fonts/IBMPlexMono-Regular.ttf',
        'Caveat': 'assets/fonts/Caveat-wght.ttf',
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
  }
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('Base Camp session and sets $width / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final now = DateTime(2026, 12, 23, 10);
        final session = TrainingV2FormController.newSession(now: now);
        final exercise = session.exercises.first..addSet();
        addTearDown(session.dispose);
        final evidenceKey = GlobalKey();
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
                        child: RepaintBoundary(
                          key: evidenceKey,
                          child: Column(
                            children: [
                              TrainingSessionV2Form(
                                controller: session,
                                active: true,
                                now: () => now,
                                onChanged: () => refresh(() {}),
                              ),
                              TrainingSetV2Editor(
                                controller: exercise,
                                activeBase: Colors.green,
                                onChanged: () => refresh(() {}),
                              ),
                            ],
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
        await tester.ensureVisible(find.text('START TRAINING'));
        await tester.tap(find.text('START TRAINING'));
        await tester.pump();
        expect(find.text('ACTIVE'), findsOneWidget);
        Future<void> capture(String state) async {
          if (Platform.environment['TRAINING_ENTRY_EVIDENCE'] != '1') return;
          await tester.runAsync(() async {
            final boundary = evidenceKey.currentContext!.findRenderObject()!;
            final image = await (boundary as RenderRepaintBoundary).toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final dir = Directory('build/training-entry-visibility')
              ..createSync(recursive: true);
            File(
              '${dir.path}/$state-$width-$scale.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        await capture('active');
        await tester.ensureVisible(find.text('PAUSE TRAINING'));
        await tester.tap(find.text('PAUSE TRAINING'));
        await tester.pump();
        expect(find.text('PAUSED'), findsOneWidget);
        await capture('paused');
        for (var index = 0; index < 2; index++) {
          final rest = find.byKey(Key('v2-set-$index-rest'));
          await tester.ensureVisible(rest);
          final rpe = tester.getRect(find.byKey(Key('v2-set-$index-rpe')));
          final restRect = tester.getRect(rest);
          expect(rpe.top, closeTo(restRect.top, 0.1));
          expect(rpe.height, closeTo(restRect.height, 0.1));
          final card = find.byKey(Key('training-set-card-$index'));
          final buttons = [
            for (final seconds in [30, 45, 60, 90, 120])
              find.descendant(of: card, matching: find.text('$seconds')),
          ];
          final centers = [
            for (final button in buttons) tester.getCenter(button),
          ];
          expect(
            centers.every((point) => (point.dy - centers.first.dy).abs() < 1),
            isTrue,
          );
          await tester.ensureVisible(buttons.last);
          await tester.tap(buttons.last);
          await tester.pump();
          expect(exercise.sets[index].rest.text, '120');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/widgets/training_plan_chalkboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (family, asset) in [
      ('Caveat', 'assets/fonts/Caveat-wght.ttf'),
      ('KleeOne', 'assets/fonts/KleeOne-Regular.ttf'),
      ('MPlus1Code', 'assets/fonts/MPLUS1Code-wght.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
    }
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('chalkboard at $width, text scale $scale', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                backgroundColor: TrainingPlanChalkboard.background,
                body: RepaintBoundary(
                  key: const ValueKey('board-evidence'),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: TrainingPlanChalkboard(
                      title: 'PLAN PROMPT',
                      child: const Text(
                        'REFERENCE SUMMARY\n長い種目名の表示確認',
                        style: TextStyle(color: TrainingPlanChalkboard.chalk),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('PLAN PROMPT'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (scale == 1 && Platform.environment['PLAN_EVIDENCE'] == '1') {
          await tester.runAsync(() async {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('board-evidence')),
            );
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final directory = Directory('build/training-plan-evidence');
            await directory.create(recursive: true);
            await File(
              '${directory.path}/board-$width.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }
}

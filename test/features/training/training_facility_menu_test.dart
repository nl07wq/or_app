import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/training_design.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final reduced in [false, true]) {
      testWidgets('rectangular facility actions $width reduced=$reduced',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final calls = <int>[];
        await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 900), disableAnimations: reduced),
            child: Scaffold(body: SingleChildScrollView(
              child: TrainingFacilityMenu(
                facilityImage: const SizedBox(height: 100),
                onAction: [for (var i = 0; i < 6; i++) () => calls.add(i)],
              ),
            )),
          ),
        ));
        expect(find.text('TRAINING ENTRY'), findsOneWidget);
        expect(find.text('ANALYSIS REPORT'), findsOneWidget);
        expect(find.text('TRAINING EDIT'), findsOneWidget);
        expect(find.byKey(const ValueKey('training-radial-paint')), findsNothing);
        for (var i = 0; i < 6; i++) {
          final button = find.byKey(ValueKey('training-facility-button-$i'));
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pump();
          if (!reduced) {
            await tester.pump(const Duration(milliseconds: 60));
            expect(calls, hasLength(i));
            await tester.pump(const Duration(milliseconds: 61));
          }
          await tester.pump();
          expect(calls, [for (var j = 0; j <= i; j++) j]);
          await tester.tap(button);
          await tester.pump(const Duration(milliseconds: 350));
          expect(calls, hasLength(i + 1));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

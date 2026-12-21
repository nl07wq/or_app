import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/training_design.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final reduced in [false, true]) {
      testWidgets('radial actions $width reduced=$reduced', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final calls = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 900),
                disableAnimations: reduced,
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: TrainingFacilityMenu(
                    facilityImage: const SizedBox(height: 100),
                    onAction: [for (var i = 0; i < 6; i++) () => calls.add(i)],
                  ),
                ),
              ),
            ),
          ),
        );
        final paint = find.byKey(const ValueKey('training-radial-paint'));
        final origin = tester.getTopLeft(paint);
        final scale = width / 390;
        final points = [
          const Offset(195, 195),
          const Offset(195, 76),
          const Offset(315, 195),
          const Offset(195, 315),
          const Offset(75, 195),
        ];
        await tester.tapAt(origin + const Offset(20, 20) * scale);
        await tester.pump(const Duration(milliseconds: 350));
        expect(calls, isEmpty);
        // The diagonal gap separates PLAN and RECORD.
        await tester.tapAt(origin + const Offset(290, 100) * scale);
        await tester.pump(const Duration(milliseconds: 350));
        expect(calls, isEmpty);
        for (var i = 0; i < points.length; i++) {
          await tester.tapAt(origin + points[i] * scale);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 121));
          await tester.pump();
          expect(calls.last, i);
          await tester.tapAt(origin + points[i] * scale);
          await tester.pump(const Duration(milliseconds: 350));
          expect(calls.length, i + 1);
        }
        await tester.ensureVisible(find.text('SYNC TRAINING'));
        await tester.tap(find.text('SYNC TRAINING'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 121));
        await tester.pump();
        expect(calls, [0, 1, 2, 3, 4, 5]);
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });
    }
  }
}

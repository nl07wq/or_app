import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/training/training_design.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('facility menu actions at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final calls = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TrainingFacilityMenu(
                facilityImage: const ColoredBox(color: Colors.green),
                onAction: [for (var i = 0; i < 6; i++) () => calls.add(i)],
              ),
            ),
          ),
        ),
      );
      expect(find.text('TRAINING'), findsNothing);
      final labels = [
        'TRAINING ENTRY',
        'PLAN',
        'RECORD',
        'ANALYSIS REPORT',
        'TRAINING EDIT',
        'SYNC TRAINING',
      ];
      for (final label in labels) {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pump();
      }
      expect(calls, [0, 1, 2, 3, 4, 5]);
      expect(tester.takeException(), isNull);
    });
  }
}

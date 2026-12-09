import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/morning_data.dart';
import 'package:or_app/features/morning/widgets/recovery_card.dart';
import 'package:or_app/features/morning/widgets/sleep_score_gauge.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('gauge switching and reloading never measure an empty score', (
    tester,
  ) async {
    final sleep = TextEditingController(text: '7:00');
    final score = TextEditingController();
    addTearDown(sleep.dispose);
    addTearDown(score.dispose);

    Widget entry() => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: RecoveryCard(
            sleepController: sleep,
            sleepScoreController: score,
            sleepType: SleepType.sleep,
            onSleepTypeChanged: (_) {},
            sleepTimeUnmeasured: false,
            onSleepTimeUnmeasured: () {},
            onSleepTimeMeasured: () {},
          ),
        ),
      ),
    );

    final gauge = find.byType(SleepScoreGauge);
    final slider = find.byKey(const ValueKey('status-sleep-score-ruler'));
    final minus = find.byKey(const ValueKey('status-sleep-score-minus'));
    final plus = find.byKey(const ValueKey('status-sleep-score-plus'));
    await tester.pumpWidget(entry());
    await tester.pumpAndSettle();
    expect(
      tester.widget<SleepScoreGauge>(gauge).design,
      SleepScoreGaugeDesign.a,
    );

    for (final design in SleepScoreGaugeDesign.values) {
      await tester.tap(
        find.byKey(ValueKey('status-sleep-score-gauge-${design.name}')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<SleepScoreGauge>(gauge).design, design);
      expect(score.text, isEmpty);
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(entry());
    await tester.pumpAndSettle();
    expect(
      tester.widget<SleepScoreGauge>(gauge).design,
      SleepScoreGaugeDesign.f,
    );
    expect(score.text, isEmpty);

    expect(tester.getSize(minus).shortestSide, greaterThanOrEqualTo(44));
    expect(tester.getSize(plus).shortestSide, greaterThanOrEqualTo(44));
    final readout = find.byKey(
      const ValueKey('status-sleep-score-lcd-readout'),
    );
    final text = tester.widget<Text>(readout);
    final span = text.textSpan! as TextSpan;
    expect(text.style?.fontSize, 36);
    expect(text.style?.fontWeight, FontWeight.bold);
    expect(text.style?.fontFamily, 'ShareTechMono');
    expect((span.children!.single as TextSpan).style?.fontSize, 12);
    expect(tester.getRect(minus).right + 8, tester.getRect(plus).left);
    expect(tester.getRect(readout).right, lessThan(tester.getRect(minus).left));
    final row = find.ancestor(of: minus, matching: find.byType(Row)).first;
    final bounds = tester.getRect(row);
    final groupLeft = tester
        .getTopLeft(
          find.byKey(const ValueKey('status-sleep-score-lcd-readout')),
        )
        .dx;
    expect(
      (groupLeft + tester.getRect(plus).right) / 2,
      closeTo(bounds.center.dx, .1),
    );
    final outline = tester.widget<Material>(
      find.descendant(of: plus, matching: find.byType(Material)),
    );
    final shape = outline.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(10));
    expect(shape.side.width, 1);
    expect(outline.color, Colors.transparent);
    final plusIcon = tester.widget<Icon>(
      find.descendant(of: plus, matching: find.byType(Icon)),
    );
    expect(plusIcon.size, 19);
    expect(plusIcon.icon, Icons.add);
    tester.widget<Slider>(slider).onChanged!(0);
    await tester.pump();
    expect(
      tester
          .widget<InkWell>(
            find.descendant(of: minus, matching: find.byType(InkWell)),
          )
          .onTap,
      isNull,
    );
    await tester.tap(plus);
    await tester.pump();
    expect(score.text, '1');
    expect(tester.widget<Slider>(slider).value, 1);
    tester.widget<Slider>(slider).onChanged!(100);
    await tester.pump();
    expect(
      tester
          .widget<InkWell>(
            find.descendant(of: plus, matching: find.byType(InkWell)),
          )
          .onTap,
      isNull,
    );
    await tester.tap(minus);
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, 99);
    expect(tester.widget<SleepScoreGauge>(gauge).score, 99);
    await tester.tap(find.byKey(const ValueKey('status-sleep-score-gauge-e')));
    await tester.pump();
    expect(score.text, '99');
    expect(find.text('99/100'), findsOneWidget);
  });

  testWidgets('reference-scale painter raster matches all score checkpoints', (
    tester,
  ) async {
    for (final design in SleepScoreGaugeDesign.values) {
      for (final score in [0, 1, 25, 50, 59, 75, 99, 100]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 320,
                child: SleepScoreGauge(design: design, score: score),
              ),
            ),
          ),
        );
        final paint = find.descendant(
          of: find.byType(SleepScoreGauge),
          matching: find.byType(CustomPaint),
        );
        final painter = tester.widget<CustomPaint>(paint).painter!;
        expect(tester.getSize(paint), Size(320, design.height));
        final pixels = (await tester.runAsync(
          () => _raster(painter, design.height),
        ))!;
        switch (design) {
          case SleepScoreGaugeDesign.a:
            for (var i = 0; i < 25; i++) {
              final x = 10 + i * 12.2;
              final points = (score - i * 4).clamp(0, 4);
              for (var sample = 0; sample < 4; sample++) {
                expect(
                  _color(pixels, x + (sample + .5) * 2.25, 25),
                  sample < points ? 0x91bcdf : 0x29323c,
                );
              }
            }
          case SleepScoreGaugeDesign.c:
            for (var i = 0; i < 40; i++) {
              final x = 12.5 + i * 7.5;
              final top = 42 - i * .85;
              expect(
                _color(pixels, x, top + 1),
                (i + .5) * 2.5 <= score ? 0x96c1e6 : 0x29343e,
              );
              expect(_color(pixels, x, top - 1), 0);
            }
          case SleepScoreGaugeDesign.e:
            final theta = math.pi * score / 100;
            expect(
              _color(
                pixels,
                160 - 45 * math.cos(theta),
                125 - 45 * math.sin(theta),
              ),
              0xd4e9ff,
            );
            expect(_color(pixels, 160, 125), 0x9bbad6);
            if (score > 0) {
              expect(
                _color(
                  pixels,
                  160 - 98 * math.cos(theta / 2),
                  125 - 98 * math.sin(theta / 2),
                ),
                0x8cb7dc,
              );
            }
            if (score < 100) {
              final inactive = (theta + math.pi) / 2;
              expect(
                _color(
                  pixels,
                  160 - 98 * math.cos(inactive),
                  125 - 98 * math.sin(inactive),
                ),
                0x26333e,
              );
            }
          case SleepScoreGaugeDesign.f:
            for (var i = 0; i < 100; i++) {
              expect(
                _color(pixels, 14.75 + (i % 25) * 12.1, 58.75 - (i ~/ 25) * 15),
                i < score ? 0x8cb8dd : 0x25313c,
              );
            }
        }
      }
    }
  });
}

Future<ByteData> _raster(CustomPainter painter, double height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(3);
  painter.paint(canvas, Size(320, height));
  final picture = recorder.endRecording();
  final image = await picture.toImage(960, (height * 3).round());
  try {
    return (await image.toByteData())!;
  } finally {
    image.dispose();
    picture.dispose();
  }
}

int _color(ByteData pixels, double x, double y) =>
    pixels.getUint32(((y * 3).floor() * 960 + (x * 3).floor()) * 4) >> 8;

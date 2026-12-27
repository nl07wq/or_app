import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/widgets/food_unified_pickers.dart';

void main() {
  for (final width in [320, 390]) {
    testWidgets('all 20 thumbnail choices fit at ${width}px with safe areas', (
      tester,
    ) async {
      final font = File('assets/fonts/IBMPlexMono-Regular.ttf');
      final loader = FontLoader('IBMPlexMono')
        ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
      await loader.load();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 568);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      final boundary = GlobalKey();
      FoodThumbnailResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDialog<FoodThumbnailResult>(
                    context: context,
                    builder: (_) => RepaintBoundary(
                      key: boundary,
                      child: const FoodThumbnailPicker(
                        initial: FoodVisualKey.meat,
                      ),
                    ),
                  );
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      for (final id in [
        'not-set',
        ...FoodVisualKey.values.map((e) => e.stableId),
      ]) {
        final choice = find.byKey(ValueKey('food-thumbnail-choice-$id'));
        expect(choice, findsOneWidget);
        expect(tester.getSize(choice).width, greaterThan(40));
        expect(tester.getSize(choice).height, greaterThan(40));
      }
      expect(find.byType(GridView), findsNothing);
      expect(tester.takeException(), isNull);
      const capture = bool.fromEnvironment('FOOD_PICKER_CAPTURE');
      if (capture) {
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final dir = Directory('build/food_ui_unification_evidence')
            ..createSync(recursive: true);
          File(
            '${dir.path}/thumbnail_$width.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      await tester.tap(
        find.byKey(const ValueKey('food-thumbnail-choice-friedFood')),
      );
      await tester.pump();
      expect(result, isNull);
      await tester.tap(find.text('DONE'));
      await tester.pumpAndSettle();
      expect(result?.key, FoodVisualKey.friedFood);
    });
  }

  testWidgets('thumbnail picker follows the approved five-by-four order', (
    tester,
  ) async {
    final font = File('assets/fonts/IBMPlexMono-Regular.ttf');
    final loader = FontLoader('IBMPlexMono')
      ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
    await loader.load();
    const ids = [
      'not-set',
      'meat',
      'fish',
      'egg',
      'dairy',
      'grain',
      'vegetable',
      'fruit',
      'snack',
      'drink',
      'condiment',
      'plate',
      'soup',
      'surimi',
      'riceBall',
      'noodles',
      'bread',
      'friedFood',
      'protein',
      'fuel',
    ];
    for (final width in [320, 390]) {
      for (final scale in [1.0, 1.5]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width.toDouble(), 844);
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetPadding);
        final boundary = GlobalKey();
        FoodThumbnailResult? result;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async =>
                        result = await showDialog<FoodThumbnailResult>(
                          context: context,
                          builder: (_) => RepaintBoundary(
                            key: boundary,
                            child: const FoodThumbnailPicker(initial: null),
                          ),
                        ),
                    child: const Text('OPEN'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();
        final rects = [
          for (final id in ids)
            tester.getRect(find.byKey(ValueKey('food-thumbnail-choice-$id'))),
        ];
        for (var i = 0; i < rects.length; i++) {
          expect(rects[i].width, greaterThan(0));
          expect(rects[i].height, greaterThan(0));
          if (i > 0) {
            final sameRow = i ~/ 5 == (i - 1) ~/ 5;
            if (sameRow) {
              expect(rects[i].left, greaterThan(rects[i - 1].left));
              expect(rects[i].top, closeTo(rects[i - 1].top, 0.1));
            } else {
              expect(rects[i].top, greaterThan(rects[i - 1].top));
              expect(rects[i].left, lessThan(rects[i - 1].right));
            }
          }
        }
        expect(tester.takeException(), isNull);
        const capture = bool.fromEnvironment('FOOD_PICKER_CAPTURE');
        if (capture) {
          await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            image.dispose();
            final directory = Directory('build/food_ui_unification_evidence')
              ..createSync(recursive: true);
            File(
              '${directory.path}/thumbnail_${width}_scale${scale.toString().replaceAll('.', '_')}.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }
        await tester.tap(
          find.byKey(const ValueKey('food-thumbnail-choice-fuel')),
        );
        await tester.pump();
        await tester.tap(find.text('DONE'));
        await tester.pumpAndSettle();
        expect(result?.key, FoodVisualKey.fuel);
      }
    }
  });

  for (final width in [320, 390]) {
    testWidgets('calendar fits at ${width}px with safe areas', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 844);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<DateTime>(
                  context: context,
                  builder: (_) => RepaintBoundary(
                    key: boundary,
                    child: FoodRecordDatePicker(
                      initial: DateTime(2026, 12, 20),
                      first: DateTime(1900),
                      last: DateTime(2100),
                    ),
                  ),
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(find.text('DECEMBER 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
      const capture = bool.fromEnvironment('FOOD_PICKER_CAPTURE');
      if (capture) {
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final dir = Directory('build/food_ui_unification_evidence')
            ..createSync(recursive: true);
          File(
            '${dir.path}/calendar_$width.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
    });
  }

  testWidgets('date navigation, today, cancel and commit', (tester) async {
    DateTime? committed;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                committed = await showDialog<DateTime>(
                  context: context,
                  builder: (_) => FoodRecordDatePicker(
                    initial: DateTime(2026, 12, 31),
                    today: DateTime(2027, 2, 3),
                    first: DateTime(1900),
                    last: DateTime(2100),
                  ),
                );
              },
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );
    Future<void> open() async {
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('SELECT DATE'), findsOneWidget);
    expect(find.text('DATE NAVIGATOR'), findsNothing);
    for (final legend in ['SELECTED', 'SUN', 'HOLIDAY']) {
      expect(find.text(legend), findsOneWidget);
    }
    await tester.tap(find.text('›'));
    await tester.pumpAndSettle();
    expect(find.text('JANUARY 2027'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'TODAY'));
    await tester.pumpAndSettle();
    expect(find.text('FEBRUARY 2027'), findsOneWidget);
    expect(committed, isNull);
    await tester.ensureVisible(find.text('CANCEL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(committed, isNull);
    await open();
    await tester.tap(find.widgetWithText(TextButton, 'TODAY'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(committed, DateTime(2027, 2, 3));
  });
}

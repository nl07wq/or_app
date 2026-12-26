import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/food/services/food_history_catalog_registration_store.dart';
import 'package:or_app/features/food/widgets/food_supply_v13.dart';
import 'package:or_app/features/food/widgets/food_history_catalog_reflection_dialog.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = FontLoader('MPlus1Code')
      ..addFont(rootBundle.load('assets/fonts/MPLUS1Code-wght.ttf'));
    await font.load();
  });
  for (final size in [const Size(320, 700), const Size(390, 844)]) {
    testWidgets('reflection choices fit ${size.width}px at text scale 1.5', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final supplyTheme = foodSupplyTheme(ThemeData(fontFamily: 'MPlus1Code'));
      final testTheme = supplyTheme.copyWith(
        textTheme: supplyTheme.textTheme.apply(fontFamily: 'MPlus1Code'),
      );
      FoodHistoryReflectionChoice? selected;

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          builder: (_, child) => RepaintBoundary(
            key: const ValueKey('food-reflection-capture'),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    selected = await showDialog<FoodHistoryReflectionChoice>(
                      context: context,
                      builder: (_) => const FoodHistoryCatalogReflectionDialog(
                        foodName: '食品名称の長いテストデータ',
                        beforeValues: {
                          '名称': '古い名称',
                          'ブランド': '—',
                          'カテゴリ': '食材',
                          '基準量／単位': '100 g',
                          '栄養／基準量': 'kcal 200 · P 10 · F 5 · C 20 / 100 g',
                          'サムネイル': '未設定',
                        },
                        afterValues: {
                          '名称': '新しい名称',
                          'ブランド': '—',
                          'カテゴリ': '食材',
                          '基準量／単位': '100 g',
                          '栄養／基準量': 'kcal 250 · P 12 · F 6 · C 22 / 100 g',
                          'サムネイル': 'grain',
                        },
                        changedFields: {'名称', '栄養／基準量', 'サムネイル'},
                        mealImpact: '200 kcal → 250 kcal',
                      ),
                    );
                  },
                  child: const Text('OPEN'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(find.text('食品DB登録後の反映'), findsOneWidget);
      expect(find.text('食品名称の長いテストデータ'), findsOneWidget);
      expect(find.text('名称'), findsOneWidget);
      expect(find.text('栄養／基準量'), findsOneWidget);
      expect(find.text('ブランド'), findsNothing);
      expect(find.text('カテゴリ'), findsNothing);
      expect(tester.takeException(), isNull);
      const captureDir = String.fromEnvironment('FOOD_REFLECTION_CAPTURE_DIR');
      if (captureDir.isNotEmpty) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('food-reflection-capture')),
          );
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File(
            '$captureDir/reflection-${size.width.toInt()}-scale-1_5.png',
          );
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      for (final entry in {
        'food-reflection-thumbnail-only':
            FoodHistoryReflectionChoice.thumbnailOnly,
        'food-reflection-record-update':
            FoodHistoryReflectionChoice.recordUpdated,
        'food-reflection-database-only':
            FoodHistoryReflectionChoice.databaseOnly,
        'food-reflection-cancel': null,
      }.entries) {
        if (entry.key != 'food-reflection-thumbnail-only') {
          await tester.tap(find.text('OPEN'));
          await tester.pumpAndSettle();
        }
        final action = find.byKey(ValueKey(entry.key));
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(selected, entry.value);
        expect(tester.takeException(), isNull);
      }
    });
  }
}

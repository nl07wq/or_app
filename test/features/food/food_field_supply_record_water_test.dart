import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/food_item.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/core/repositories/food_repository.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/features/food/food_history_page.dart';
import 'package:or_app/features/food/food_edit_page.dart';
import 'package:or_app/features/food/food_page.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in {
      'DotGothic16': 'assets/fonts/DotGothic16-Regular.ttf',
      'Arial': 'assets/fonts/MPLUS1Code-wght.ttf',
      'MaterialIcons': 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final loader = FontLoader(font.key)
        ..addFont(File(font.value).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
  });
  late FakeIndexedDbDatabase database;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = FakeIndexedDbDatabase();
    AppRepositoryRegistry.beginStartup(
      controller: AppInitializationController()..markReady(),
    );
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    seedOperationState(database, '2026-12-20');
  });
  tearDown(AppRepositoryRegistry.resetForTesting);

  for (final (width, height) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('field supply record and quick water at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await FoodRepository.save(
        const MealData(
          id: 'meal-test',
          date: '2026-12-20',
          mealType: 'Breakfast',
          items: [
            FoodItem(
              name: 'Rice',
              calories: 200,
              protein: 4,
              fat: 1,
              carbohydrate: 45,
            ),
          ],
          memo: 'test memo',
        ),
      );
      await FoodRepository.save(
        const MealData(
          id: 'water-test',
          date: '2026-12-20',
          mealType: 'Water',
          items: [],
          memo: '',
          waterMl: 250,
        ),
      );
      Widget page(Widget child) => MaterialApp(
        theme: ThemeData(fontFamily: 'DotGothic16'),
        builder: (_, child) =>
            RepaintBoundary(key: const ValueKey('capture'), child: child!),
        home: BaseCampScreenEntry(screen: BaseCampScreen.food, child: child),
      );
      Future<void> capture(String name) async {
        const dir = String.fromEnvironment('FOOD_FIELD_CAPTURE_DIR');
        if (dir.isEmpty) return;
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('capture')),
          );
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('$dir/$name-${width.toInt()}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.pumpWidget(page(const FoodHistoryPage()));
      await tester.pumpAndSettle();
      expect(find.text('WATER'), findsOneWidget);
      expect(find.text('Rice'), findsOneWidget);
      await capture('record');
      await tester.tap(find.text('WATER'));
      await tester.pumpAndSettle();
      expect(find.text('編集'), findsOneWidget);
      await tester.tap(find.text('編集'));
      await tester.pumpAndSettle();
      expect(find.byType(FoodEditPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('WATER'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(page(const FoodPage()));
      await tester.pumpAndSettle();
      final add = find.byKey(const ValueKey('food-menu-water-add'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('QUICK WATER ADD'), findsOneWidget);
      await capture('quick-water');
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(
        (await FoodRepository.getAll()).where((e) => e.isWaterEntry),
        hasLength(1),
      );
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '125');
      database.failNextPutForStore = 'food_records';
      await tester.tap(find.text('SAVE WATER'));
      await tester.pumpAndSettle();
      expect(find.text('QUICK WATER ADD'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '125',
      );
      await tester.tap(find.text('SAVE WATER'));
      await tester.pumpAndSettle();
      final waters = (await FoodRepository.getAll())
          .where((e) => e.isWaterEntry)
          .toList();
      expect(waters.length, 2);
      expect(waters.map((e) => e.waterMl).reduce((a, b) => a! + b!), 375);
      expect(tester.takeException(), isNull);
    });
  }
}

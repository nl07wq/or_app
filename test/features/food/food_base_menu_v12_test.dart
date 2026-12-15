import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/engine/food_summary.dart';
import 'package:or_app/features/food/food_page.dart';
import 'package:or_app/features/food/models/food_summary_state.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (width, height) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('native menu and persisted facility at $width', (tester) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final savedSummary = foodSummaryNotifier.value;
      addTearDown(() => foodSummaryNotifier.value = savedSummary);
      foodSummaryNotifier.value = const FoodSummary(
        calories: 1514,
        protein: 76.1,
        fat: 49.8,
        carbohydrates: 200.9,
        hydrationMl: 0,
        mealCount: 1,
        waterRecorded: true,
      );
      SharedPreferences.setMockInitialValues({});
      Widget fixture() => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, height),
            disableAnimations: true,
          ),
          child: const BaseCampScreenEntry(
            screen: BaseCampScreen.food,
            child: FoodPage(),
          ),
        ),
      );
      await tester.pumpWidget(fixture());
      await tester.pumpAndSettle();
      final facility = find.byKey(const ValueKey('food-facility-bounds'));
      final before = tester.getSize(facility);
      final nutrition = find.byKey(const ValueKey('food-daily-nutrition'));
      expect(before.width, width - 24);
      expect(
        tester.getTopLeft(nutrition).dy - tester.getBottomLeft(facility).dy,
        12,
      );
      expect(find.text('1,514'), findsOneWidget);
      expect(find.text('76.1 g'), findsOneWidget);
      expect(find.text('0 mL'), findsOneWidget);
      await tester.tapAt(tester.getCenter(facility));
      await tester.pumpAndSettle();
      expect(tester.getSize(facility), before);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'foodFacilityPresentation',
        ),
        true,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(fixture());
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade))
            .crossFadeState,
        CrossFadeState.showSecond,
      );
      expect(find.text('MESS HALL / SUPPLY DEPOT'), findsOneWidget);
      final menu = find.byKey(const ValueKey('food-base-menu-scroll'));
      for (final title in [
        'FOOD ENTRY',
        'RECORD',
        'FOOD DATABASE',
        'SYNC FOOD',
        'COFFEE LAB',
      ]) {
        expect(find.text(title), findsOneWidget);
        await tester.ensureVisible(find.text(title));
        final material = find
            .ancestor(of: find.text(title), matching: find.byType(Material))
            .first;
        expect(tester.getSize(material).height, greaterThanOrEqualTo(54));
      }
      expect(menu, findsOneWidget);
      expect(find.text("TODAY'S TOTAL"), findsNothing);
      expect(find.text('OPEN'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}

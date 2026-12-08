import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/core/widgets/presentation_capabilities.dart';
import 'package:or_app/features/food/food_entry_page.dart';
import 'package:or_app/features/food/models/food_summary_state.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  const date = '2026-08-31';
  const nutrients = {
    'CALORIES': '382.5',
    'PROTEIN': '19.2',
    'FAT': '12.8',
    'CARBOHYDRATE': '46.3',
  };
  const decimal = TextInputType.numberWithOptions(decimal: true, signed: false);

  for (final mode in AppPresentationTheme.values) {
    testWidgets('${mode.name} FOOD ENTRY retains decimal input through save', (
      tester,
    ) async {
      final database = FakeIndexedDbDatabase();
      AppRepositoryRegistry.beginStartup(
        controller: AppInitializationController()..markReady(),
      );
      final container = AppRepositoryContainer.indexedDb(database);
      AppRepositoryRegistry.install(container);
      seedOperationState(database, date);
      addTearDown(() {
        foodSummaryNotifier.value = null;
        AppRepositoryRegistry.resetForTesting();
      });
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          initialRoute: AppRoutes.food,
          routes: {
            AppRoutes.food: (_) => const Scaffold(body: Text('FOOD HOME')),
          },
          theme: mode == AppPresentationTheme.baseCamp
              ? BaseCampRetroTheme.apply(StandardTheme.theme)
              : StandardTheme.theme,
          builder: (_, child) => PresentationCapabilities(
            decorativeEffects: mode.decorativeEffects,
            staticAppBar: mode == AppPresentationTheme.classic,
            child: child!,
          ),
        ),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => FoodEntryPage(
            operationDateService: operationDateServiceFromFuture(
              Future.value(operationStateForTest(date)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Finder field(String label) => find.widgetWithText(TextField, label);
      Finder control(String name) =>
          find.byKey(ValueKey('food-nutrition-focus-$name'));
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      void expectDecimal(Finder target) {
        final widget = tester.widget<TextField>(target);
        expect(widget.keyboardType, decimal);
        final editable = find.descendant(
          of: target,
          matching: find.byType(EditableText),
        );
        expect(
          tester.widget<EditableText>(editable).focusNode.hasFocus,
          isTrue,
        );
        expect(
          tester.testTextInput.setClientArgs?['inputType'],
          decimal.toJson(),
        );
      }

      await tester.enterText(field('NAME'), 'Decimal meal test');
      final basis = find.byKey(const ValueKey('food-entry-base-quantity'));
      await tap(basis);
      expectDecimal(basis);
      tester.testTextInput.enterText('100');
      await tester.testTextInput.receiveAction(TextInputAction.done);

      final amount = find.descendant(
        of: find.byKey(const ValueKey('food-amount-input')),
        matching: find.byType(TextField),
      );
      await tester.enterText(amount, '50');

      for (final entry in nutrients.entries) {
        final target = field(entry.key);
        await tap(target);
        expectDecimal(target);
        tester.testTextInput.enterText(entry.value);
        await tester.pump();
        expect(tester.widget<TextField>(target).controller!.text, entry.value);
      }

      for (final label in nutrients.keys.toList().reversed.skip(1)) {
        await tap(control('previous'));
        expectDecimal(field(label));
      }
      for (final label in nutrients.keys.skip(1)) {
        await tap(control('next'));
        expectDecimal(field(label));
      }
      await tap(control('done'));
      expect(
        find.byKey(const ValueKey('food-nutrition-focus-toolbar')),
        findsNothing,
      );
      await tap(field('CALORIES'));
      expectDecimal(field('CALORIES'));
      expect(
        tester.widget<TextField>(field('CALORIES')).controller!.text,
        '382.5',
      );

      await tester.enterText(field('CALORIES'), '382..5');
      await tester.pumpAndSettle();
      expect(find.text('SAVE MEAL'), findsNothing);
      expect(await container.dailyMealsV2.readForLocalDate(date), isEmpty);
      expect(find.byType(FoodEntryPage), findsOneWidget);
      await tester.enterText(field('CALORIES'), '382.5');
      await tester.pumpAndSettle();
      await tap(find.text('SAVE MEAL'));
      expect(find.text('FOOD HOME'), findsOneWidget);

      final meal = (await container.dailyMealsV2.readForLocalDate(date)).single;
      final stored = (await container.dailyMealsV2.readById(
        meal.mealId,
      ))!.items.single;
      expect(stored.quantity.value, 50);
      expect(stored.nutritionBasisQuantity?.value, 100);
      expect(stored.nutritionPerBase.toJson(), {
        'calories': 382.5,
        'protein': 19.2,
        'fat': 12.8,
        'carbohydrate': 46.3,
      });
      expect(stored.nutritionConsumed.toJson(), {
        'calories': 191.25,
        'protein': 9.6,
        'fat': 6.4,
        'carbohydrate': 23.15,
      });
    });
  }
}

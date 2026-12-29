import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/theme/app_theme.dart';
import 'package:or_app/features/food/models/food_catalog_models.dart';
import 'package:or_app/features/food/models/food_quantity_models.dart';
import 'package:or_app/features/food/widgets/food_input_fields.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';

void main() {
  testWidgets(
    '390px V1.2 form keeps basis panels independent and nutrition cohesive',
    (tester) async {
      final controllers = _Controllers();
      addTearDown(controllers.dispose);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_subject(controllers, width: 320));

      expect(tester.getSize(_field('NAME')).width, 320);
      expect(_centerY(tester, _field('BRAND')), _centerY(tester, _category()));
      expect(
        _centerY(tester, _field('BARCODE / JAN')),
        _centerY(tester, _scan()),
      );
      expect(_centerY(tester, _field('表示量')), _centerY(tester, _packageUnit()));
      expect(
        _top(tester, _field('表示量')),
        lessThan(_top(tester, _field('登録基準量'))),
      );
      expect(_centerY(tester, _field('登録基準量')), _centerY(tester, _baseUnit()));
      expect(
        _top(tester, _field('CALORIES')),
        lessThan(_top(tester, _field('PROTEIN'))),
      );
      expect(_top(tester, _field('PROTEIN')), _top(tester, _field('FAT')));
      expect(
        _top(tester, _field('CARBOHYDRATE')),
        _top(tester, _field('PROTEIN')),
      );
      final amountBounds = tester.getRect(_amount());
      final memoBounds = tester.getRect(_field('MEMO'));
      final stepperBounds = tester.getRect(
        find.byKey(const ValueKey('food-amount-stepper-column')),
      );
      final quantityBounds = tester.getRect(
        find.byKey(const ValueKey('food-quantity-input')),
      );
      final totalBounds = tester.getRect(
        find.byKey(const ValueKey('food-quantity-total')),
      );
      expect(amountBounds.top, quantityBounds.top);
      expect(amountBounds.right, lessThan(quantityBounds.left));
      expect(quantityBounds.bottom, lessThanOrEqualTo(totalBounds.top));
      expect(totalBounds.bottom, lessThanOrEqualTo(memoBounds.top));
      expect(stepperBounds.top, amountBounds.top);
      expect(stepperBounds.bottom, amountBounds.bottom);
      expect(stepperBounds.width, FoodNumericStepper.width);
      expect(memoBounds.width, greaterThan(amountBounds.width));
      final quantityStepperBounds = tester.getRect(
        find.byKey(const ValueKey('food-quantity-stepper-column')),
      );
      expect(quantityStepperBounds.right, lessThanOrEqualTo(quantityBounds.right));
      expect(quantityStepperBounds.top, quantityBounds.top);
      expect(quantityStepperBounds.bottom, quantityBounds.bottom);
      final incrementBounds = tester.getRect(
        find.byKey(const ValueKey('food-amount-increment')),
      );
      final decrementBounds = tester.getRect(
        find.byKey(const ValueKey('food-amount-decrement')),
      );
      expect(incrementBounds.top, greaterThanOrEqualTo(amountBounds.top));
      expect(decrementBounds.bottom, lessThanOrEqualTo(amountBounds.bottom));
      expect(incrementBounds.center.dy, lessThan(decrementBounds.center.dy));
      expect(find.text('栄養成分の基準量を設定'), findsOneWidget);
      expect(find.text('NUTRITION DATA · 100g'), findsOneWidget);
      expect(tester.getSize(_field('NAME')).height, lessThan(56));
      final packageLabel = find.byKey(
        const ValueKey('food-entry-package-group-label'),
      );
      final baseLabel = find.byKey(
        const ValueKey('food-entry-base-group-label'),
      );
      final packageModule = find.byKey(
        const ValueKey('food-entry-package-quantity-module'),
      );
      final baseModule = find.byKey(
        const ValueKey('food-entry-base-quantity-module'),
      );
      expect(
        tester.getRect(packageLabel).left,
        greaterThanOrEqualTo(tester.getRect(packageModule).left),
      );
      expect(
        tester.getRect(baseLabel).left,
        greaterThanOrEqualTo(tester.getRect(baseModule).left),
      );
      expect(
        tester.getRect(_packageUnit()).left -
            tester.getRect(_field('表示量')).right,
        closeTo(1, .01),
      );
      expect(
        tester.getRect(_baseUnit()).left -
            tester.getRect(_field('登録基準量')).right,
        closeTo(1, .01),
      );
      for (final quantity in [_field('表示量'), _field('登録基準量')]) {
        final decoration = tester.widget<TextField>(quantity).decoration!;
        expect(tester.widget<TextField>(quantity).textAlign, TextAlign.right);
        expect(decoration.border, InputBorder.none);
        expect(decoration.enabledBorder, InputBorder.none);
        expect(decoration.focusedBorder, InputBorder.none);
        expect(decoration.disabledBorder, InputBorder.none);
        expect(decoration.errorBorder, InputBorder.none);
        expect(decoration.focusedErrorBorder, InputBorder.none);
        expect(decoration.filled, isFalse);
        expect(
          decoration.contentPadding,
          const EdgeInsets.only(left: 6, right: 10),
        );
      }
      for (final unit in [_packageUnit(), _baseUnit()]) {
        final dropdown = tester.widget<DropdownButton>(unit);
        expect(dropdown.isExpanded, isTrue);
        expect(dropdown.alignment, AlignmentDirectional.centerStart);
        expect(dropdown.padding, const EdgeInsets.only(right: 4));
      }
      final packageQuantityBounds = tester.getRect(_field('表示量'));
      final packageUnitBounds = tester.getRect(_packageUnit());
      final baseQuantityBounds = tester.getRect(_field('登録基準量'));
      final baseUnitBounds = tester.getRect(_baseUnit());
      expect(
        packageQuantityBounds.width /
            (packageQuantityBounds.width + packageUnitBounds.width),
        closeTo(.4, .01),
      );
      expect(
        baseQuantityBounds.width /
            (baseQuantityBounds.width + baseUnitBounds.width),
        closeTo(.4, .01),
      );
      for (final module in [packageModule, baseModule]) {
        expect(tester.getSize(module).height, 76);
      }
      expect(
        tester
            .getRect(
              find.byKey(
                const ValueKey('food-entry-package-horizontal-divider'),
              ),
            )
            .width,
        closeTo(tester.getRect(packageModule).width - 2, .01),
      );
      expect(
        tester
            .getRect(
              find.byKey(const ValueKey('food-entry-base-horizontal-divider')),
            )
            .width,
        closeTo(tester.getRect(baseModule).width - 2, .01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320px falls back safely without compressing quantity semantics',
    (tester) async {
      final controllers = _Controllers();
      addTearDown(controllers.dispose);
      await tester.binding.setSurfaceSize(const Size(320, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_subject(controllers, width: 250));

      expect(
        _top(tester, _field('BRAND')),
        lessThan(_top(tester, _category())),
      );
      expect(
        _top(tester, _field('表示量')),
        lessThan(_top(tester, _field('登録基準量'))),
      );
      expect(_top(tester, _amount()), lessThan(_top(tester, _field('MEMO'))));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('quantity editors stay borderless while focused', (tester) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(_subject(controllers, width: 320));

    for (final quantity in [_field('表示量'), _field('登録基準量')]) {
      await tester.tap(quantity);
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isTrue);
      final decoration = tester.widget<TextField>(quantity).decoration!;
      expect(decoration.focusedBorder, InputBorder.none);
      expect(decoration.focusedErrorBorder, InputBorder.none);
      expect(
        decoration.contentPadding,
        const EdgeInsets.only(left: 6, right: 10),
      );
    }
  });

  testWidgets('40:60 quantity modules keep practical numeric editing width', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_subject(controllers, width: 320));

    for (final value in ['1', '55', '100', '250', '500', '1000', '10000']) {
      for (final quantity in [_field('表示量'), _field('登録基準量')]) {
        await tester.enterText(quantity, value);
        await tester.pump();
        expect(tester.getRect(quantity).width, greaterThan(50));
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('BASE and PACKAGE AMOUNT × QUANTITY show physical TOTAL', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(
      _subject(controllers, width: 320, usageUnit: FoodQuantityUnit.gram),
    );
    controllers.amount.text = '10';
    controllers.quantity.text = '8';
    await tester.pumpWidget(
      _subject(controllers, width: 320, usageUnit: FoodQuantityUnit.gram),
    );
    expect(find.text('TOTAL  80g'), findsOneWidget);

    controllers.amount.text = '1';
    controllers.quantity.text = '1';
    controllers.packageQuantity.text = '80';
    await tester.pumpWidget(
      _subject(
        controllers,
        width: 320,
        packageUnit: FoodQuantityUnit.gram,
        usageUnit: FoodQuantityUnit.pack,
      ),
    );
    expect(find.text('TOTAL  80g'), findsOneWidget);

    final usagePicker = tester.widget<DropdownButton<bool>>(
      find.descendant(
        of: find.byKey(const ValueKey('food-entry-usage-unit-package')),
        matching: find.byType(DropdownButton<bool>),
      ),
    );
    expect(usagePicker.value, true);
    expect(usagePicker.items?.map((item) => item.value), [false, true]);

    await tester.pumpWidget(
      _subject(
        controllers,
        width: 320,
        packageUnit: FoodQuantityUnit.piece,
        usageUnit: FoodQuantityUnit.gram,
      ),
    );
    expect(find.text('TOTAL  1g'), findsOneWidget);
    final incompatiblePicker = tester.widget<DropdownButton<bool>>(
      find.descendant(
        of: find.byKey(const ValueKey('food-entry-usage-unit-gram')),
        matching: find.byType(DropdownButton<bool>),
      ),
    );
    expect(incompatiblePicker.items?.map((item) => item.value), [false]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both inline steppers change their own value by one', (tester) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(_subject(controllers, width: 320));
    controllers.amount.text = '10';
    controllers.quantity.text = '2';
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('food-amount-increment')));
    await tester.pump();
    expect(controllers.amount.text, '11');
    expect(controllers.quantity.text, '2');
    await tester.tap(find.byKey(const ValueKey('food-quantity-increment')));
    await tester.pump();
    expect(controllers.amount.text, '11');
    expect(controllers.quantity.text, '3');
    await tester.tap(find.byKey(const ValueKey('food-amount-decrement')));
    await tester.tap(find.byKey(const ValueKey('food-quantity-decrement')));
    await tester.pump();
    expect(controllers.amount.text, '10');
    expect(controllers.quantity.text, '2');
    await tester.pumpWidget(_subject(controllers, width: 320));
    expect(find.text('TOTAL  20g'), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'quantity fields stay visible at ${width.toInt()}px ×$scale',
        (tester) async {
          final controllers = _Controllers();
          addTearDown(controllers.dispose);
          await tester.binding.setSurfaceSize(Size(width, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            _subject(controllers, width: width - 32, textScale: scale),
          );
          for (final key in [
            const ValueKey('food-amount-input'),
            const ValueKey('food-quantity-input'),
            const ValueKey('food-quantity-total'),
          ]) {
            expect(find.byKey(key), findsOneWidget);
            expect(
              tester.getRect(find.byKey(key)).left,
              greaterThanOrEqualTo(0),
            );
            expect(
              tester.getRect(find.byKey(key)).right,
              lessThanOrEqualTo(width),
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Memo grows from one line to two visible lines and then caps', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(_subject(controllers, width: 320));
    final memo = _field('MEMO');
    final oneLineHeight = tester.getSize(memo).height;

    await tester.enterText(memo, 'first line\nsecond line');
    await tester.pump();
    final twoLineHeight = tester.getSize(memo).height;
    final twoLineStepper = tester.getRect(
      find.byKey(const ValueKey('food-amount-stepper-column')),
    );
    final twoLineAmount = tester.getRect(_amount());
    final twoLineMemo = tester.getRect(memo);
    expect(twoLineStepper.top, twoLineAmount.top);
    expect(twoLineStepper.bottom, twoLineAmount.bottom);
    expect(twoLineMemo.top, greaterThan(twoLineAmount.bottom));

    await tester.enterText(memo, 'first line\nsecond line\nthird line');
    await tester.pump();
    expect(twoLineHeight, greaterThan(oneLineHeight));
    expect(tester.getSize(memo).height, twoLineHeight);
    expect(controllers.memo.text, contains('third line'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('900px keeps AMOUNT, QUANTITY and TOTAL readable', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.binding.setSurfaceSize(const Size(900, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_subject(controllers, width: 560));

    final amount = tester.getRect(_amount());
    final quantity = tester.getRect(
      find.byKey(const ValueKey('food-quantity-input')),
    );
    final total = tester.getRect(
      find.byKey(const ValueKey('food-quantity-total')),
    );
    final memo = tester.getRect(_field('MEMO'));
    expect(amount.top, quantity.top);
    expect(amount.right, lessThan(quantity.left));
    expect(quantity.bottom, lessThanOrEqualTo(total.top));
    expect(total.bottom, lessThanOrEqualTo(memo.top));
    expect(amount.width, greaterThan(200));
    expect(quantity.width, closeTo(amount.width, .01));
  });

  testWidgets(
    '390px keeps every canonical unit clear of its selector chevron',
    (tester) async {
      for (final unit in <FoodQuantityUnit?>[
        null,
        ...FoodQuantityUnit.values,
      ]) {
        final controllers = _Controllers();
        addTearDown(controllers.dispose);
        await tester.binding.setSurfaceSize(const Size(390, 844));
        await tester.pumpWidget(
          _subject(
            controllers,
            width: 320,
            packageUnit: unit,
            baseUnit: unit ?? FoodQuantityUnit.gram,
          ),
        );
        final label = unit == null ? 'NOT SET' : _unitLabel(unit);
        final fields = <(Finder, Finder)>[
          (
            _packageUnit(),
            find.byKey(const ValueKey('food-entry-package-unit-value')),
          ),
          if (unit != null)
            (
              _baseUnit(),
              find.byKey(const ValueKey('food-entry-base-unit-value')),
            ),
        ];
        for (final (field, valueText) in fields) {
          final bounds = tester.getRect(field);
          expect(valueText, findsOneWidget);
          final selectedText = tester.widget<Text>(valueText);
          expect(selectedText.data, label);
          expect(selectedText.style?.fontSize, 14);
          final chevron = find.descendant(
            of: field,
            matching: find.byIcon(Icons.arrow_drop_down),
          );
          expect(chevron, findsOneWidget);
          expect(
            bounds.right - tester.getRect(chevron).left,
            greaterThanOrEqualTo(20),
          );
          expect(
            tester.getRect(valueText).right,
            lessThanOrEqualTo(tester.getRect(chevron).left - 4),
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('short unit values begin from the divider-side group origin', (
    tester,
  ) async {
    for (final unit in [FoodQuantityUnit.gram, FoodQuantityUnit.milliliter]) {
      final controllers = _Controllers();
      addTearDown(controllers.dispose);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        _subject(controllers, width: 320, packageUnit: unit, baseUnit: unit),
      );

      for (final (field, valueText) in <(Finder, Finder)>[
        (
          _packageUnit(),
          find.byKey(const ValueKey('food-entry-package-unit-value')),
        ),
        (_baseUnit(), find.byKey(const ValueKey('food-entry-base-unit-value'))),
      ]) {
        expect(
          tester.getRect(valueText).left - tester.getRect(field).left,
          closeTo(10, .5),
        );
      }
    }
  });

  testWidgets(
    'BASE CAMP fits every actual selected unit in both fixed selectors',
    (tester) async {
      final fittedSizes = <double>{};
      for (final unit in <FoodQuantityUnit?>[
        null,
        ...FoodQuantityUnit.values,
      ]) {
        final controllers = _Controllers();
        addTearDown(controllers.dispose);
        await tester.binding.setSurfaceSize(const Size(320, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          _subject(
            controllers,
            width: 288,
            packageUnit: unit,
            baseUnit: unit ?? FoodQuantityUnit.gram,
            baseCamp: true,
          ),
        );
        await tester.pump();

        final fields = <(Finder, Finder, Finder)>[
          (
            _packageUnit(),
            find.byKey(const ValueKey('food-entry-package-unit-value')),
            find.byKey(const ValueKey('food-entry-package-horizontal-divider')),
          ),
          (
            _baseUnit(),
            find.byKey(const ValueKey('food-entry-base-unit-value')),
            find.byKey(const ValueKey('food-entry-base-horizontal-divider')),
          ),
        ];
        for (final (field, valueText, divider) in fields) {
          final fieldRect = tester.getRect(field);
          final valueRect = tester.getRect(valueText);
          final chevron = find.descendant(
            of: field,
            matching: find.byIcon(Icons.arrow_drop_down),
          );
          final text = tester.widget<Text>(valueText);
          fittedSizes.add(text.style!.fontSize!);
          expect(text.style?.fontFamily, 'IBMPlexMono');
          expect(text.maxLines, 1);
          expect(text.softWrap, isFalse);
          expect(text.overflow, TextOverflow.visible);
          expect(
            valueRect.top,
            greaterThanOrEqualTo(tester.getRect(divider).bottom),
          );
          expect(valueRect.bottom, lessThanOrEqualTo(fieldRect.bottom));
          expect(
            valueRect.right,
            lessThanOrEqualTo(tester.getRect(chevron).left - 4),
          );
          expect(tester.takeException(), isNull);
        }
      }
      expect(fittedSizes, {11.2});
    },
  );

  testWidgets('dynamic conversion label preserves its target basis', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(_subject(controllers, width: 320));
    expect(find.text('100gあたりに換算'), findsOneWidget);
    expect(find.text('NUTRITION DATA · 100g'), findsOneWidget);

    controllers.base.text = '50';
    await tester.pumpWidget(_subject(controllers, width: 320));
    expect(find.text('50gあたりに換算'), findsOneWidget);
    expect(find.text('NUTRITION DATA · 50g'), findsOneWidget);

    await tester.pumpWidget(
      _subject(controllers, width: 320, baseUnit: FoodQuantityUnit.milliliter),
    );
    controllers.base.text = '250';
    await tester.pumpWidget(
      _subject(controllers, width: 320, baseUnit: FoodQuantityUnit.milliliter),
    );
    expect(find.text('250mLあたりに換算'), findsOneWidget);
    expect(find.text('NUTRITION DATA · 250mL'), findsOneWidget);
  });

  testWidgets('category and manual validation text use compact Japanese UI', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(
      _subject(
        controllers,
        width: 320,
        recalculationBlockReason: 'NUTRITION BASIS MUST BE GREATER THAN ZERO',
      ),
    );

    final category = tester.widget<DropdownButton<FoodCatalogCategory>>(
      find.descendant(
        of: _category(),
        matching: find.byType(DropdownButton<FoodCatalogCategory>),
      ),
    );
    expect(category.style?.fontSize, closeTo(11.2, .01));
    expect(find.text('登録基準量は0より大きい値を入力してください'), findsOneWidget);
    expect(
      find.text('NUTRITION BASIS MUST BE GREATER THAN ZERO'),
      findsNothing,
    );

    controllers.base.clear();
    await tester.pumpWidget(_subject(controllers, width: 320));
    expect(find.text('NUTRITION DATA'), findsOneWidget);
  });

  testWidgets('manual nutrition validation localizes all visible reasons', (
    tester,
  ) async {
    final controllers = _Controllers();
    addTearDown(controllers.dispose);
    await tester.pumpWidget(
      _subject(
        controllers,
        width: 320,
        recalculationBlockReason: 'ENTER AT LEAST ONE NUTRITION VALUE',
      ),
    );

    expect(find.text('栄養成分を1項目以上入力してください'), findsOneWidget);
    expect(find.text('ENTER AT LEAST ONE NUTRITION VALUE'), findsNothing);
  });

  testWidgets(
    'nutrition fields retain explicit forward and reverse focus order',
    (tester) async {
      final controllers = _Controllers();
      final calories = FocusNode();
      final protein = FocusNode();
      final fat = FocusNode();
      final carbohydrate = FocusNode();
      addTearDown(controllers.dispose);
      addTearDown(calories.dispose);
      addTearDown(protein.dispose);
      addTearDown(fat.dispose);
      addTearDown(carbohydrate.dispose);
      await tester.pumpWidget(
        _subject(
          controllers,
          width: 320,
          calorieFocusNode: calories,
          proteinFocusNode: protein,
          fatFocusNode: fat,
          carbohydrateFocusNode: carbohydrate,
        ),
      );

      calories.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(protein.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(fat.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(carbohydrate.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(fat.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(protein.hasFocus, isTrue);
    },
  );

  testWidgets('touch nutrition navigation changes focus and done never saves', (
    tester,
  ) async {
    final controllers = _Controllers();
    final calories = FocusNode();
    final protein = FocusNode();
    final fat = FocusNode();
    final carbohydrate = FocusNode();
    addTearDown(controllers.dispose);
    addTearDown(calories.dispose);
    addTearDown(protein.dispose);
    addTearDown(fat.dispose);
    addTearDown(carbohydrate.dispose);
    await tester.pumpWidget(
      _subject(
        controllers,
        width: 320,
        calorieFocusNode: calories,
        proteinFocusNode: protein,
        fatFocusNode: fat,
        carbohydrateFocusNode: carbohydrate,
      ),
    );

    calories.requestFocus();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('food-nutrition-focus-toolbar')),
      findsOneWidget,
    );
    await tester.showKeyboard(find.widgetWithText(TextField, 'CALORIES'));
    expect(calories.hasFocus, isTrue);
    final previous = find.byKey(
      const ValueKey('food-nutrition-focus-previous'),
    );
    await tester.ensureVisible(previous);
    await tester.tap(previous);
    await tester.pump();
    expect(calories.hasFocus, isTrue);
    final next = find.byKey(const ValueKey('food-nutrition-focus-next'));
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pump();
    expect(protein.hasFocus, isTrue);
    controllers.protein.text = '12.3';
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pump();
    expect(fat.hasFocus, isTrue);
    controllers.fat.text = '4.5';
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pump();
    expect(carbohydrate.hasFocus, isTrue);
    controllers.carbohydrate.text = '21.0';
    await tester.tap(find.byKey(const ValueKey('food-nutrition-focus-next')));
    await tester.pump();
    expect(carbohydrate.hasFocus, isTrue);
    await tester.tap(
      find.byKey(const ValueKey('food-nutrition-focus-previous')),
    );
    await tester.pump();
    expect(fat.hasFocus, isTrue);
    await tester.tap(
      find.byKey(const ValueKey('food-nutrition-focus-previous')),
    );
    await tester.pump();
    expect(protein.hasFocus, isTrue);
    expect(controllers.protein.text, '12.3');
    await tester.tap(
      find.byKey(const ValueKey('food-nutrition-focus-previous')),
    );
    await tester.pump();
    expect(calories.hasFocus, isTrue);
    expect(controllers.fat.text, '4.5');
    expect(controllers.carbohydrate.text, '21.0');
    await tester.tap(find.byKey(const ValueKey('food-nutrition-focus-done')));
    await tester.pump();
    expect(
      [calories, protein, fat, carbohydrate].any((node) => node.hasFocus),
      isFalse,
    );
    expect(controllers.protein.text, '12.3');
  });

  for (final width in [320.0, 375.0, 390.0, 430.0]) {
    testWidgets(
      'PFC stays three columns with full carbohydrate label at $width',
      (tester) async {
        final controllers = _Controllers();
        addTearDown(controllers.dispose);
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(_subject(controllers, width: width - 32));

        final protein = _field('PROTEIN');
        final fat = _field('FAT');
        final carbohydrate = _field('CARBOHYDRATE');
        expect(_top(tester, protein), _top(tester, fat));
        expect(_top(tester, protein), _top(tester, carbohydrate));
        expect(
          tester.widget<TextField>(carbohydrate).decoration?.labelText,
          'CARBOHYDRATE',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Widget _subject(
  _Controllers controllers, {
  required double width,
  FoodQuantityUnit baseUnit = FoodQuantityUnit.gram,
  FoodQuantityUnit? packageUnit = FoodQuantityUnit.gram,
  FoodQuantityUnit? usageUnit,
  double textScale = 1,
  String? recalculationBlockReason,
  FocusNode? calorieFocusNode,
  FocusNode? proteinFocusNode,
  FocusNode? fatFocusNode,
  FocusNode? carbohydrateFocusNode,
  bool baseCamp = false,
}) {
  final scaffold = Scaffold(
    body: SingleChildScrollView(
      child: SizedBox(
        width: width,
        child: FoodInputFields(
          foodNameController: controllers.name,
          brandController: controllers.brand,
          barcodeController: controllers.barcode,
          packageQuantityController: controllers.packageQuantity,
          calorieController: controllers.calories,
          proteinController: controllers.protein,
          fatController: controllers.fat,
          carbohydrateController: controllers.carbohydrate,
          baseAmountController: controllers.base,
          amountController: controllers.amount,
          quantityController: controllers.quantity,
          foodMemoController: controllers.memo,
          category: FoodCatalogCategory.preparedFood,
          packageUnit: packageUnit,
          usageUnit: usageUnit ?? baseUnit,
          packageUsageSelected: usageUnit == FoodQuantityUnit.pack,
          baseUnit: baseUnit,
          onChanged: (_) {},
          onBaseAmountChanged: (_) {},
          onBaseUnitChanged: (_) {},
          onCategoryChanged: (_) {},
          onPackageQuantityChanged: (_) {},
          onPackageUnitChanged: (_) {},
          onPackageUsageChanged: (_) {},
          onCaloriesChanged: () {},
          onProteinChanged: () {},
          onFatChanged: () {},
          onCarbohydrateChanged: () {},
          calorieFocusNode: calorieFocusNode,
          proteinFocusNode: proteinFocusNode,
          fatFocusNode: fatFocusNode,
          carbohydrateFocusNode: carbohydrateFocusNode,
          onRecalculateNutrition: () {},
          recalculationBlockReason: recalculationBlockReason,
        ),
      ),
    ),
  );
  return MaterialApp(
    theme: StandardTheme.theme,
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 844),
        textScaler: TextScaler.linear(textScale),
      ),
      child: baseCamp
          ? BaseCampScreenEntry(screen: BaseCampScreen.food, child: scaffold)
          : scaffold,
    ),
  );
}

Finder _field(String label) => switch (label) {
  '表示量' => find.byKey(const ValueKey('food-entry-package-quantity')),
  '登録基準量' => find.byKey(const ValueKey('food-entry-base-quantity')),
  _ => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
    description: 'TextField with label $label',
  ),
};

Finder _category() =>
    find.byKey(const ValueKey('food-entry-category-preparedFood'));
Finder _scan() => find.byKey(const ValueKey('food-entry-barcode-scan'));
Finder _packageUnit() => find.byWidgetPredicate(
  (widget) =>
      widget is DropdownButton &&
      widget.key is ValueKey &&
      (widget.key! as ValueKey).value.toString().startsWith(
        'food-entry-package-unit-',
      ),
);
Finder _baseUnit() => find.byWidgetPredicate(
  (widget) =>
      widget is DropdownButton &&
      widget.key is ValueKey &&
      (widget.key! as ValueKey).value.toString().startsWith(
        'food-entry-base-unit-',
      ),
);
String _unitLabel(FoodQuantityUnit unit) => switch (unit) {
  FoodQuantityUnit.gram => 'g',
  FoodQuantityUnit.milliliter => 'mL',
  FoodQuantityUnit.piece => 'piece',
  FoodQuantityUnit.pack => 'pack',
  FoodQuantityUnit.serving => 'serving',
};
Finder _amount() => find.byKey(const ValueKey('food-amount-input'));
double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;
double _centerY(WidgetTester tester, Finder finder) =>
    tester.getCenter(finder).dy;

class _Controllers {
  final name = TextEditingController();
  final brand = TextEditingController();
  final barcode = TextEditingController();
  final packageQuantity = TextEditingController(text: '150');
  final calories = TextEditingController();
  final protein = TextEditingController();
  final fat = TextEditingController();
  final carbohydrate = TextEditingController();
  final base = TextEditingController(text: '100');
  final amount = TextEditingController(text: '1');
  final quantity = TextEditingController(text: '1');
  final memo = TextEditingController();

  void dispose() {
    for (final controller in [
      name,
      brand,
      barcode,
      packageQuantity,
      calories,
      protein,
      fat,
      carbohydrate,
      base,
      amount,
      quantity,
      memo,
    ]) {
      controller.dispose();
    }
  }
}

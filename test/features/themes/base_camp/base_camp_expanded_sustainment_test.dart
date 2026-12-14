import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_sustainment.dart';

const _fixture = BaseCampSustainmentValues(
  calories: 3199.6,
  calorieTarget: 2200,
  protein: 131,
  fat: 117.9,
  carbohydrate: 400.9,
  proteinTarget: 130,
  fatTarget: 70,
  carbohydrateTarget: 265,
  water: 2700,
  waterTarget: 2900,
  meals: 3,
  trainingRecorded: true,
  steps: 1500,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final bytes = File(
      'assets/fonts/PressStart2P-Regular.ttf',
    ).readAsBytesSync();
    await (FontLoader(
      baseCampPixelFontFamily,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  test('real ratios, adaptive scales, and fractional component widths', () {
    for (final (actual, target, ratio, max) in <(double?, int?, double?, int)>[
      (0, 2200, 0, 200),
      (1100, 2200, 50, 200),
      (2200, 2200, 100, 200),
      (3199.6, 2200, 145.43636, 200),
      (4400, 2200, 200, 200),
      (5170, 2200, 235, 300),
      (7920, 2200, 360, 400),
      (null, 2200, null, 200),
      (600, null, null, 200),
      (600, 0, null, 200),
    ]) {
      final value = sustainmentRatio(actual, target);
      expect(value, ratio == null ? isNull : closeTo(ratio, .0001));
      expect(sustainmentMaximum(value, 200), max);
    }
    for (final (water, scale) in [
      (0, 100),
      (2700, 100),
      (2900, 100),
      (3500, 200),
      (6500, 300),
    ]) {
      expect(
        sustainmentMaximum(sustainmentRatio(water.toDouble(), 2900), 100),
        scale,
      );
    }
    final boundary = 100 / 300;
    final green = sustainmentSegment(13, 40, 0, boundary)!;
    final amber = sustainmentSegment(13, 40, boundary, 235 / 300)!;
    expect(green.right, closeTo(1 / 3, 1e-9));
    expect(amber.left, green.right);
    expect(amber.right, 1);
    final energy = _fixture.componentEnergy!;
    expect(energy, [524, 1061.1000000000001, 1603.6]);
    expect(_fixture.calories, 3199.6);
    final shares = energy.map(
      (v) => (100 * v / energy.reduce((a, b) => a + b)).toStringAsFixed(1),
    );
    expect(shares, ['16.4', '33.3', '50.3']);
    expect(
      const BaseCampSustainmentValues(
        protein: 6,
        fat: 0,
        carbohydrate: 0,
      ).componentEnergy,
      [24, 0, 0],
    );
    expect(
      const BaseCampSustainmentValues(
        protein: 0,
        fat: 0,
        carbohydrate: 0,
      ).componentEnergy,
      [0, 0, 0],
    );
    expect(
      const BaseCampSustainmentValues(protein: 0, fat: 0).componentEnergy,
      isNull,
    );
    expect(
      const BaseCampSustainmentValues(
        distributionComplete: false,
        protein: 1,
        fat: 1,
        carbohydrate: 1,
      ).componentEnergy,
      isNull,
    );
  });

  testWidgets('one sweep, hydration-only retarget, rapid update and disposal', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = _Fixture();
    await tester.pumpWidget(f.show(_fixture));
    await tester.pump();
    final initial = await _image(tester, f.key);
    expect(_color(initial, 65, 242), 0xff35442c);
    expect(_color(initial, 61, 320), 0xff35442c);
    expect(_color(initial, 65, 559), 0xff35442c);
    expect(_color(initial, 180, 249), isNot(0xff35442c));
    await tester.pump(const Duration(milliseconds: 200));
    final half = await _image(tester, f.key);
    expect(_color(half, 65, 242), 0xffb6d578);
    expect(_color(half, 61, 320), 0xffb6d578);
    await tester.pumpWidget(f.show(_withWater(2950), negative: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final late = await _image(tester, f.key);
    expect(_color(late, 189, 242), 0xffd4b65d);
    expect(_color(late, 278, 320), 0xff8cbaa8);
    await tester.pumpWidget(f.show(_withWater(3200), negative: true));
    await tester.pump();
    final retarget = await _image(tester, f.key);
    final repeat = await _image(tester, f.key);
    expect(_color(retarget, 90, 560), _color(repeat, 90, 560));
    await tester.pump(const Duration(milliseconds: 400));
    final done = await _image(tester, f.key);
    expect(_color(done, 189, 242), 0xffd4b65d);
    expect(_color(done, 61, 320), 0xffb6d578);
    expect(_color(done, 172, 561), 0xff8cbaa8);
    await tester.pumpWidget(const SizedBox());
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'short viewport has 44px controls and missing values remain missing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 420));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = _Fixture();
      await tester.pumpWidget(
        f.show(const BaseCampSustainmentValues(), reduced: true),
      );
      expect(
        find.bySemanticsLabel(
          RegExp('CALORIES NO DATA.*WATER NO DATA.*TRAINING NO DATA'),
        ),
        findsOneWidget,
      );
      final add = find.byKey(
        const ValueKey('base-camp-sustainment-quick-water'),
      );
      await tester.ensureVisible(add);
      expect(tester.getSize(add).height, 44);
      await tester.tap(add);
      expect(f.added, 1);
      await tester.ensureVisible(find.text('ACTIVITY'));
      await tester.tap(find.text('ACTIVITY'));
      expect(f.destination, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('capture both INV palettes and above-scale fixtures', (
    tester,
  ) async {
    final frames = Platform.environment['OR_APP_SUSTAINMENT_FRAMES'];
    if (frames == null) return;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = _Fixture();
    for (final negative in [false, true]) {
      final label = negative ? 'dark' : 'light';
      await tester.pumpWidget(f.show(_fixture, negative: negative));
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        if (i > 0) await tester.pump(const Duration(milliseconds: 100));
        await _capture(tester, f.key, '$frames/$label-${i * 100}.png');
      }
      await tester.pumpWidget(
        f.show(
          const BaseCampSustainmentValues(
            calories: 5170,
            calorieTarget: 2200,
            water: 6500,
            waterTarget: 2900,
            protein: 131,
            fat: 117.9,
            carbohydrate: 400.9,
            meals: 3,
            trainingRecorded: true,
            steps: 1500,
          ),
          negative: negative,
          reduced: true,
        ),
      );
      await _capture(tester, f.key, '$frames/$label-over-target.png');
      await tester.pumpWidget(const SizedBox());
    }
  });
}

BaseCampSustainmentValues _withWater(double water) => BaseCampSustainmentValues(
  calories: _fixture.calories,
  calorieTarget: _fixture.calorieTarget,
  water: water,
  waterTarget: _fixture.waterTarget,
  protein: _fixture.protein,
  fat: _fixture.fat,
  carbohydrate: _fixture.carbohydrate,
  meals: 3,
);

class _Fixture {
  final key = GlobalKey();
  var added = 0;
  int? destination;
  Widget show(
    BaseCampSustainmentValues values, {
    bool negative = false,
    bool reduced = false,
  }) => MaterialApp(
    theme: BaseCampRetroTheme.apply(ThemeData.dark()),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: RepaintBoundary(
        key: key,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('COMMAND TERMINAL'),
            toolbarHeight: 47,
          ),
          backgroundColor: const Color(0xff11150f),
          body: BaseCampExpandedSustainment(
            values: values,
            negative: negative,
            onShrink: () {},
            onQuickWater: () => added++,
            onModule: (i) => destination = i,
          ),
        ),
      ),
    ),
  );
}

typedef _Raster = ({ByteData bytes, int width});

int _color(_Raster image, int x, int y) {
  final i = 4 * (x + y * image.width);
  final data = image.bytes;
  return data.getUint8(i + 3) << 24 |
      data.getUint8(i) << 16 |
      data.getUint8(i + 1) << 8 |
      data.getUint8(i + 2);
}

Future<_Raster> _image(WidgetTester tester, GlobalKey key) async {
  final render =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await render.toImage();
    try {
      return (bytes: (await image.toByteData())!, width: image.width);
    } finally {
      image.dispose();
    }
  }))!;
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String path) async {
  final render =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await render.toImage();
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File(path)..parent.createSync(recursive: true);
      file.writeAsBytesSync(data.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

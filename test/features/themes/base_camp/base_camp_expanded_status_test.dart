import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/morning_data.dart';
import 'package:or_app/core/models/work_type.dart';
import 'package:or_app/features/dashboard/models/dynamic_daily_target.dart';
import 'package:or_app/features/dashboard/services/dynamic_daily_target_service.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_status.dart';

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

  test('adaptive duration marks and bands share one coordinate mapping', () {
    const cases = <(int?, int)>[
      (null, 12),
      (0, 12),
      (196, 12),
      (240, 12),
      (345, 12),
      (360, 12),
      (420, 12),
      (480, 12),
      (540, 12),
      (600, 12),
      (720, 12),
      (900, 16),
      (1080, 20),
      (1440, 24),
      (4500, 76),
    ];
    for (final (minutes, maximum) in cases) {
      final scale = BaseCampStatusScale.time(minutes);
      expect(scale.maximum, maximum);
      expect(scale.ticks, [
        0,
        maximum ~/ 4,
        maximum ~/ 2,
        maximum * 3 ~/ 4,
        maximum,
      ]);
      expect(scale.segmentCount, maximum * 2);
      expect(scale.y(0), 141);
      expect(scale.y(maximum.toDouble()), 35);
      for (var j = 0; j < scale.segmentCount; j++) {
        final band = scale.segment(j);
        expect(band.center.dy, closeTo(scale.y(j * .5 + .25), .0001));
        expect(band.bottom, lessThan(scale.y(j * .5)));
        expect(
          BaseCampStatusScale.sleepTarget(j),
          j * .5 >= 7 && (j + 1) * .5 <= 9,
        );
      }
    }
    const pain = BaseCampStatusScale.pain();
    expect(pain.segmentCount, 10);
    expect(pain.ticks, [0, 2, 4, 6, 8, 10]);
  });

  test(
    'combined body glyph bounds are centered and preserve 3px clearance',
    () {
      final safe = baseCampBodyLcdSafeBounds;
      expect(safe.height, closeTo(47 * .68 - 10, .0001));
      for (final (number, unit) in [
        ('96.2', 'kg'),
        ('32.7', '%'),
        ('123.4', 'kg'),
        ('0.0', 'kg'),
        ('0.0', '%'),
      ]) {
        final reading = baseCampBodyReadingLayout(number, unit);
        expect(reading.ink.center.dx, closeTo(safe.center.dx, .001));
        expect(reading.ink.center.dy, closeTo(safe.center.dy, .001));
        expect(reading.ink.width, lessThanOrEqualTo(safe.width + .001));
        expect(reading.ink.height, lessThanOrEqualTo(safe.height + .001));
        expect(reading.fontSize, lessThanOrEqualTo(25));
      }
    },
  );

  test('energy legend compacts the four canonical component combinations', () {
    expect(baseCampEnergyLegendItems([2124, 0, 0]).map((item) => item.label), [
      'WEIGHT BASE 2124 kcal',
    ]);
    expect(
      baseCampEnergyLegendItems([2124, 600, 0]).map((item) => item.category),
      [0, 1],
    );
    expect(
      baseCampEnergyLegendItems([2124, 0, 350]).map((item) => item.category),
      [0, 2],
    );
    expect(
      baseCampEnergyLegendItems([2124, 600, 350]).map((item) => item.label),
      ['WEIGHT BASE 2124 kcal', 'WORK +600 kcal', 'EXERCISE +350 kcal'],
    );
  });

  test('energy boundaries split actual visible segment widths', () {
    for (final (a, b, c) in [
      (2124.0, 600.0, 0.0),
      (2124.0, 600.0, 350.0),
      (2124.0, 0.0, 350.0),
      (2124.0, .001, 0.0),
    ]) {
      final total = a + b + c;
      final bounds = [0.0, a / total, (a + b) / total, 1.0];
      final weights = [a, b, c];
      for (var component = 0; component < 3; component++) {
        var width = 0.0;
        for (var segment = 0; segment < 36; segment++) {
          final slice = baseCampEnergySlice(
            segment: segment,
            start: bounds[component],
            end: bounds[component + 1],
            reveal: 1,
          );
          if (slice != null) width += slice.right - slice.left;
        }
        expect(width / 36, closeTo(weights[component] / total, 1e-9));
      }
    }
    expect(
      baseCampEnergySlice(segment: 0, start: 0, end: .1, reveal: 0),
      isNull,
    );
    final partial = baseCampEnergySlice(
      segment: 0,
      start: 0,
      end: .1,
      reveal: 1 / 72,
    )!;
    expect(partial.right - partial.left, closeTo(.5, 1e-9));
  });

  testWidgets('energy swatches occupy exact visible rows in both palettes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = _Fixture();
    final labels = tester.ensureSemantics();
    for (final negative in [false, true]) {
      for (final (minutes, exercise) in [
        (0, 0.0),
        (360, 0.0),
        (0, 350.0),
        (360, 350.0),
      ]) {
        await tester.pumpWidget(
          f.show(
            _target(
              sleep: 196,
              minutes: minutes,
              exercise: exercise,
              unmeasuredBody: true,
            ),
            negative: negative,
            reduced: true,
          ),
        );
        final px = await _pixels(tester, f.key);
        const weight = 0xff779455, work = 0xffb6d578, training = 0xffd4b65d;
        final first = {for (var x = 35; x < 325; x++) px(x, 549)};
        expect(first.contains(weight), isTrue);
        expect(first.contains(work), minutes > 0);
        expect(first.contains(training), exercise > 0 && minutes == 0);
        final second = {for (var y = 556; y < 569; y++) px(38, y)};
        expect(second.contains(training), exercise > 0 && minutes > 0);
        if (exercise > 0 && minutes > 0) {
          expect(
            find.bySemanticsLabel(
              RegExp('BASE BURN 2724 kcal, EST. TOTAL BURN 3074 kcal'),
            ),
            findsOneWidget,
          );
        }
      }
    }
    labels.dispose();
  });

  testWidgets('initial target, minute partial fill and live scale continuity', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = _Fixture();
    await tester.pumpWidget(
      fixture.show(_target(sleep: 196, minutes: 345, pain: 7)),
    );
    await tester.pump();
    final initial = await _pixels(tester, fixture.key);
    expect(initial(65, 286), const Color(0xff426b36).toARGB32());
    expect(initial(65, 357), const Color(0xff35442c).toARGB32());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(
      fixture.show(_target(sleep: 196, minutes: 345, pain: 7), negative: true),
    );
    final halfway = await _pixels(tester, fixture.key);
    expect(halfway(65, 357), const Color(0xffd4b65d).toARGB32());
    expect(halfway(65, 335), initial(65, 335));
    await tester.pump(const Duration(milliseconds: 200));
    final complete = await _pixels(tester, fixture.key);
    expect(complete(65, 335), const Color(0xffd4b65d).toARGB32());
    expect(complete(65, 329), isNot(const Color(0xffd4b65d).toARGB32()));
    await tester.pumpWidget(
      fixture.show(_target(sleep: 900, minutes: 345, pain: 7), negative: true),
    );
    await tester.pump();
    final retarget = await _pixels(tester, fixture.key);
    expect(retarget(65, 353), const Color(0xffd4b65d).toARGB32());
    expect(retarget(163, 335), complete(163, 335));
    await tester.pump(const Duration(milliseconds: 400));
    final expanded = await _pixels(tester, fixture.key);
    expect(expanded(65, 264), const Color(0xffd4b65d).toARGB32());
    await tester.pumpWidget(
      fixture.show(
        _target(sleep: 0, minutes: 0, pain: 0, exercise: 350),
        negative: true,
      ),
    );
    await tester.pump();
    expect(
      (await _pixels(tester, fixture.key))(65, 335),
      const Color(0xffd4b65d).toARGB32(),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('exact final zero/missing values and accessible button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 440));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = _Fixture();
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      f.show(
        _target(sleep: 0, minutes: 0, pain: 0, exercise: 0),
        reduced: true,
      ),
    );
    expect(
      find.bySemanticsLabel(RegExp('SLEEP 00:00, WORK 00:00, FOOT PAIN LV.0')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('EXERCISE')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('WORK 0 kcal')), findsNothing);
    for (var pain = 1; pain <= 10; pain++) {
      await tester.pumpWidget(
        f.show(_target(sleep: 480, minutes: 360, pain: pain), reduced: true),
      );
      expect(
        find.bySemanticsLabel(
          RegExp('SLEEP 08:00, WORK 06:00, FOOT PAIN LV.$pain,'),
        ),
        findsOneWidget,
      );
    }
    await tester.pumpWidget(f.show(null, reduced: true));
    expect(
      find.bySemanticsLabel(
        RegExp(
          r'WEIGHT --\.- kg, BODY FAT --\.- percent, SLEEP --:--, WORK --:--, FOOT PAIN LV\.--',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('WEIGHT BASE NO DATA, BASE BURN NO DATA')),
      findsOneWidget,
    );
    final shrink = find.byTooltip('Shrink status data');
    expect(tester.getSize(shrink), const Size(44, 44));
    await tester.tap(shrink);
    expect(f.shrunk, 1);
    final open = find.text('OPEN STATUS');
    await tester.ensureVisible(open);
    await tester.tap(open);
    expect(f.opened, 1);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('bundled numeric glyphs are centered and fully fit at one size', (
    tester,
  ) async {
    final bounds = BaseCampStatusReadout.safeBounds;
    final size = BaseCampStatusReadout.fontSize(2);
    expect(size, closeTo(72 / 4.875, .001));
    for (final string in [
      '00:00',
      '03:16',
      '06:00',
      '09:59',
      '12:00',
      '15:00',
      '24:00',
      '99:59',
      '--:--',
      'LV.0',
      'LV.4',
      'LV.9',
      'LV.10',
      'LV.--',
      '11:11',
    ]) {
      for (final palette in [Colors.black, Colors.white]) {
        final ink = BaseCampStatusReadout.centeredInk(string, size);
        expect((ink.center - bounds.center).distance, lessThan(1e-9));
        expect(ink.left, greaterThanOrEqualTo(bounds.left - 1e-9));
        expect(ink.right, lessThanOrEqualTo(bounds.right + 1e-9));
        expect(ink.top, greaterThanOrEqualTo(bounds.top - 1e-9));
        expect(ink.bottom, lessThanOrEqualTo(bounds.bottom + 1e-9));
        final image = (await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)..scale(4);
          BaseCampStatusReadout.paint(canvas, string, size, palette);
          final picture = recorder.endRecording();
          final raster = await picture.toImage(376, 720);
          try {
            return (await raster.toByteData())!;
          } finally {
            raster.dispose();
            picture.dispose();
          }
        }))!;
        var top = 720, right = 0, bottom = 0, left = 376;
        for (var y = 595; y < 709; y++) {
          for (var x = 0; x < 376; x++) {
            if (image.getUint8((y * 376 + x) * 4 + 3) < 128) continue;
            if (y < top) top = y;
            if (y > bottom) bottom = y;
            if (x < left) left = x;
            if (x > right) right = x;
          }
        }
        expect(top, lessThan(bottom), reason: string);
        expect(
          left / 4,
          greaterThanOrEqualTo(bounds.left - .25),
          reason: string,
        );
        expect(
          (right + 1) / 4,
          lessThanOrEqualTo(bounds.right + .25),
          reason: string,
        );
        expect(top / 4, greaterThanOrEqualTo(bounds.top - .25), reason: string);
        expect(
          (bottom + 1) / 4,
          lessThanOrEqualTo(bounds.bottom + .25),
          reason: string,
        );
        expect(
          (top + bottom + 1) / 8,
          closeTo(bounds.center.dy, .25),
          reason: string,
        );
        expect(
          (left + right + 1) / 8,
          closeTo(bounds.center.dx, .25),
          reason: string,
        );
      }
    }
    final longSize = BaseCampStatusReadout.fontSize(3);
    expect(longSize, closeTo(72 / 5.875, .001));
    expect(
      BaseCampStatusReadout.centeredInk('220:30', longSize).width,
      closeTo(72, .001),
    );
  });

  testWidgets(
    'footer follows painted housing with 12px gap and only necessary scroll',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final (viewport, exercise, safeBottom) in [
        (const Size(390, 844), 0.0, 34.0),
        (const Size(390, 768), 0.0, 34.0),
        (const Size(390, 844), 350.0, 34.0),
        (const Size(320, 568), 350.0, 20.0),
      ]) {
        await tester.binding.setSurfaceSize(viewport);
        final f = _Fixture();
        await tester.pumpWidget(
          f.show(
            _target(
              sleep: 196,
              minutes: 360,
              pain: 4,
              exercise: exercise,
              unmeasuredBody: true,
            ),
            reduced: true,
            safeBottom: safeBottom,
          ),
        );
        final shell = tester.getRect(
          find.byKey(const ValueKey('base-camp-status-housing')),
        );
        final control = find.widgetWithText(TextButton, 'OPEN STATUS');
        final button = tester.getRect(control);
        final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
        expect(button.top - shell.bottom, closeTo(12, .001));
        expect(button.height, greaterThanOrEqualTo(44));
        final remaining = viewport.height - safeBottom;
        final necessary = (button.bottom + 8 - remaining).clamp(
          0,
          double.infinity,
        );
        expect(scroll.position.maxScrollExtent, closeTo(necessary, .01));
        if (viewport.height == 844) expect(scroll.position.maxScrollExtent, 0);
        if (viewport.height == 568) {
          expect(scroll.position.maxScrollExtent, greaterThan(0));
        }
        debugPrint(
          'STATUS_LAYOUT viewport=$viewport safe=$safeBottom exercise=$exercise '
          'housingBottom=${shell.bottom} buttonTop=${button.top} buttonBottom=${button.bottom} '
          'scroll=${scroll.position.maxScrollExtent}',
        );
        await tester.ensureVisible(control);
        await tester.tap(control);
        expect(f.opened, 1);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('capture both INV states and deterministic frames', (
    tester,
  ) async {
    final directory = Platform.environment['OR_APP_BODY_MONITOR_FRAMES'];
    if (directory == null) return;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = _Fixture();
    for (final negative in [false, true]) {
      final label = negative ? 'dark' : 'light';
      await tester.pumpWidget(
        f.show(
          _target(sleep: 196, minutes: 360, pain: 4, unmeasuredBody: true),
          negative: negative,
        ),
      );
      await tester.pump();
      final shell = tester.getRect(
        find.descendant(
          of: find.byType(BaseCampExpandedStatus),
          matching: find.byKey(const ValueKey('base-camp-status-housing')),
        ),
      );
      final button = tester.getRect(
        find.widgetWithText(TextButton, 'OPEN STATUS'),
      );
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      debugPrint(
        'STATUS_LAYOUT shellTop=${shell.top} shellHeight=${shell.height} '
        'buttonTop=${button.top} buttonBottom=${button.bottom} '
        'viewport=${scroll.position.viewportDimension} max=${scroll.position.maxScrollExtent}',
      );
      for (var i = 0; i <= 4; i++) {
        if (i > 0) await tester.pump(const Duration(milliseconds: 100));
        await _capture(tester, f.key, '$directory/$label-${i * 100}.png');
      }
      await tester.pumpWidget(
        f.show(
          _target(sleep: 480, minutes: 360, pain: 0, exercise: 350),
          negative: negative,
          reduced: true,
        ),
      );
      await _capture(tester, f.key, '$directory/$label-sleep-8h-exercise.png');
      await tester.pumpWidget(
        f.show(
          _target(sleep: 900, minutes: 0, pain: 3),
          negative: negative,
          reduced: true,
        ),
      );
      await _capture(tester, f.key, '$directory/$label-sleep-15h-holiday.png');
      for (final (name, minutes, exercise) in [
        ('base', 0, 0.0),
        ('base-work', 360, 0.0),
        ('base-training', 0, 350.0),
        ('all', 360, 350.0),
      ]) {
        await tester.pumpWidget(
          f.show(
            _target(
              sleep: 196,
              minutes: minutes,
              exercise: exercise,
              unmeasuredBody: true,
            ),
            negative: negative,
            reduced: true,
          ),
        );
        await _capture(tester, f.key, '$directory/$label-energy-$name.png');
      }
      for (final sleep in <int?>[null, 0, 420, 480, 540]) {
        await tester.pumpWidget(
          f.show(_target(sleep: sleep), negative: negative, reduced: true),
        );
        await _capture(tester, f.key, '$directory/$label-sleep-$sleep.png');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

DynamicDailyTargetResult _target({
  int? sleep,
  int? minutes,
  int pain = 0,
  double exercise = 0,
  bool unmeasuredBody = false,
}) {
  final measured = MorningData(
    date: '2026-12-15',
    weight: unmeasuredBody ? null : 96.2,
    bodyFat: unmeasuredBody ? null : 32.7,
    sleepHours: sleep == null ? null : sleep / 60,
    sleepScore: null,
    footPain: pain,
    workType: WorkType.work,
    workStart: '',
    workEnd: '',
    workBreak: '',
    workHours: (minutes ?? 0) / 60,
    memo: '',
  );
  final reference = MorningData(
    date: '2026-12-15',
    weight: 2124 / 22,
    bodyFat: null,
    sleepHours: null,
    sleepScore: null,
    footPain: 0,
    workType: WorkType.work,
    workStart: '',
    workEnd: '',
    workBreak: '',
    workHours: 0,
    memo: '',
  );
  return DynamicDailyTargetEngine.evaluate(
    operationDate: '2026-12-15',
    statusHistory: [reference],
    currentStatus: null,
    currentFormalStatus: measured,
    formalWorkHours: minutes == null ? null : minutes / 60,
    useFormalSources: true,
    currentCaloriesKcal: null,
    currentProteinG: null,
    currentFatG: null,
    currentCarbohydrateG: null,
    currentWaterMl: null,
    formalTrainingRecorded: exercise > 0,
    formalCardioAtLeast30Minutes: false,
    trainingEnergyKcal: exercise,
  );
}

class _Fixture {
  final key = GlobalKey();
  int opened = 0, shrunk = 0;
  Widget show(
    DynamicDailyTargetResult? targets, {
    bool negative = false,
    bool reduced = false,
    double safeBottom = 0,
  }) => MaterialApp(
    theme: BaseCampRetroTheme.apply(ThemeData.dark()),
    home: MediaQuery(
      data: MediaQueryData(
        disableAnimations: reduced,
        padding: EdgeInsets.only(bottom: safeBottom),
      ),
      child: RepaintBoundary(
        key: key,
        child: Scaffold(
          backgroundColor: const Color(0xff11150f),
          appBar: AppBar(
            title: const Text('COMMAND TERMINAL'),
            toolbarHeight: 47,
          ),
          body: SafeArea(
            top: false,
            child: BaseCampExpandedStatus(
              targets: targets,
              negative: negative,
              onShrink: () => shrunk++,
              onOpenStatus: () => opened++,
            ),
          ),
        ),
      ),
    ),
  );
}

Future<int Function(int, int)> _pixels(
  WidgetTester tester,
  GlobalKey key,
) async {
  final render =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await render.toImage();
    try {
      final data = (await image.toByteData())!;
      final width = image.width;
      return (int x, int y) {
        final offset = 4 * (x + y * width);
        return (data.getUint8(offset + 3) << 24) |
            (data.getUint8(offset) << 16) |
            (data.getUint8(offset + 1) << 8) |
            data.getUint8(offset + 2);
      };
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

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_sequence.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_communication_motion.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_crt.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_save_terminal.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/services/device_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.environment['OR_APP_CRT_FRAMES'] == null) return;
    for (final (family, asset) in [
      ('PressStart2P', 'assets/fonts/PressStart2P-Regular.ttf'),
      ('DotGothic16', 'assets/fonts/DotGothic16-Regular.ttf'),
    ]) {
      final bytes = File(asset).readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  test('CRT palette and reveal are deterministic', () {
    expect(BaseCampCrt.background, const Color(0xFF09170D));
    expect(BaseCampCrt.phosphor, const Color(0xFFA8D18D));
    expect(BaseCampCrt.highlight, const Color(0xFFD0F4B5));
    expect(BaseCampCrt.inactive, const Color(0xFF263B25));
    expect(BaseCampCrt.error, const Color(0xFFD48D75));
    expect([0, 49, 50, 100, 150, 200].map((t) => BaseCampCrt.reveal(t, 200)), [
      0,
      0,
      .25,
      .5,
      .75,
      1,
    ]);
  });

  for (final module in BaseCampSaveModule.values) {
    testWidgets(
      '${module.name} presents actual result and ignores stale operations',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        late BuildContext route;
        final key = GlobalKey();
        final boundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: BaseCampRetroTheme.apply(ThemeData.dark()),
            builder: (context, child) =>
                RepaintBoundary(key: boundary, child: child),
            home: BaseCampPresentation(
              screen: BaseCampScreen.food,
              child: Builder(
                builder: (context) {
                  route = context;
                  return RepaintBoundary(
                    key: key,
                    child: Scaffold(
                      appBar: AppBar(
                        title: baseCampSaveTitle(
                          context,
                          module,
                          const Text('EXISTING TITLE'),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        expect(find.text('EXISTING TITLE'), findsOneWidget);
        final first = BaseCampSaveOperation.begin(route, module)!;
        final second = BaseCampSaveOperation.begin(route, module)!;
        first.complete();
        await tester.pump();
        await tester.pump();
        expect(find.bySemanticsLabel(module.writing), findsOneWidget);
        expect(find.text('EXISTING TITLE'), findsOneWidget);
        final panel = find.byKey(const ValueKey('base-camp-save-overlay'));
        expect(tester.getRect(panel), const Rect.fromLTWH(12, 532, 296, 96));
        expect(
          find.ancestor(of: panel, matching: find.byType(IgnorePointer)),
          findsWidgets,
        );
        var prior = 0;
        for (final time in [100, 250, 500]) {
          await tester.pump(Duration(milliseconds: time - prior));
          await _capture(tester, boundary, '${module.name}-writing-$time');
          prior = time;
        }
        second.verifying();
        await tester.pump();
        expect(find.bySemanticsLabel('VERIFYING DATA'), findsOneWidget);
        expect(tester.getRect(panel).bottom, 628);
        await _capture(tester, boundary, '${module.name}-verifying');
        second.complete();
        await tester.pump();
        expect(find.bySemanticsLabel('WRITE COMPLETE'), findsOneWidget);
        expect(tester.getRect(panel).bottom, 628);
        await _capture(tester, boundary, '${module.name}-complete-0');
        await tester.pump(const Duration(milliseconds: 325));
        await _capture(tester, boundary, '${module.name}-complete-325');
        await tester.pump(const Duration(milliseconds: 324));
        await _capture(
          tester,
          boundary,
          '${module.name}-complete-650-boundary',
        );
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('EXISTING TITLE'), findsOneWidget);
        await _capture(tester, boundary, '${module.name}-idle');
        final third = BaseCampSaveOperation.begin(route, module)!..fail();
        await tester.pump();
        await tester.pump();
        expect(third.phase, BaseCampSavePhase.error);
        expect(find.bySemanticsLabel('WRITE ERROR'), findsOneWidget);
        expect(tester.getRect(panel).bottom, 628);
        await _capture(tester, boundary, '${module.name}-error');
        await tester.pump(const Duration(milliseconds: 1000));
        expect(find.text('EXISTING TITLE'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'pop hands completion to the originating module without waiting',
    (tester) async {
      late BuildContext editor;
      const module = BaseCampSaveModule.food;
      await tester.pumpWidget(
        MaterialApp(
          home: BaseCampPresentation(
            screen: BaseCampScreen.food,
            child: Builder(
              builder: (context) => Scaffold(
                appBar: AppBar(
                  title: baseCampSaveTitle(context, module, const Text('FOOD')),
                ),
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      transitionDuration: const Duration(milliseconds: 220),
                      reverseTransitionDuration: const Duration(
                        milliseconds: 220,
                      ),
                      pageBuilder: (_, _, _) => BaseCampPresentation(
                        screen: BaseCampScreen.food,
                        child: Builder(
                          builder: (context) {
                            editor = context;
                            return Scaffold(
                              appBar: AppBar(
                                title: baseCampSaveTitle(
                                  context,
                                  module,
                                  const Text('EDIT FOOD'),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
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
      final write = BaseCampSaveOperation.begin(editor, module)!;
      write.complete();
      Navigator.pop(editor);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      expect(find.text('EDIT FOOD'), findsNothing);
      expect(find.bySemanticsLabel('WRITE COMPLETE'), findsOneWidget);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('base-camp-save-overlay')))
            .bottom,
        588,
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('FOOD'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion keeps one static overlay and recolors it under INV',
    (tester) async {
      late BuildContext route;
      final old = DeviceSettingsController.instance.value;
      addTearDown(() => DeviceSettingsController.instance.update(old));
      await tester.pumpWidget(
        MaterialApp(
          theme: BaseCampRetroTheme.apply(ThemeData.dark()),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) {
              route = context;
              return Scaffold(
                appBar: AppBar(
                  title: baseCampSaveTitle(
                    context,
                    BaseCampSaveModule.training,
                    const Text('TRAINING'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      final operation = BaseCampSaveOperation.begin(
        route,
        BaseCampSaveModule.training,
      )!;
      await tester.pump();
      await tester.pump();
      final panel = find.byKey(const ValueKey('base-camp-save-overlay'));
      BaseCampSavePainter painter() =>
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: panel,
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as BaseCampSavePainter;
      expect(panel, findsOneWidget);
      expect(painter().reducedMotion, isTrue);
      final before = tester.getRect(panel);
      DeviceSettingsController.instance.update(
        old.copyWith(baseCampLcdNegative: !old.baseCampLcdNegative),
      );
      await tester.pump();
      expect(painter().negative, !old.baseCampLcdNegative);
      expect(tester.getRect(panel), before);
      operation.fail();
      await tester.pump();
      expect(find.bySemanticsLabel('WRITE ERROR'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      expect(panel, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'short viewport keeps the overlay centered above safe area and keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 420);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(
        left: 6,
        right: 20,
        bottom: 34,
      );
      addTearDown(tester.view.reset);
      final old = DeviceSettingsController.instance.value;
      addTearDown(() => DeviceSettingsController.instance.update(old));
      final boundary = GlobalKey();
      final field = GlobalKey();
      late BuildContext route;
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: BaseCampRetroTheme.apply(ThemeData.dark()),
          builder: (context, child) =>
              RepaintBoundary(key: boundary, child: child),
          home: BaseCampPresentation(
            screen: BaseCampScreen.food,
            child: Builder(
              builder: (context) {
                route = context;
                return Scaffold(
                  appBar: AppBar(
                    title: baseCampSaveTitle(
                      context,
                      BaseCampSaveModule.food,
                      const Text('FOOD'),
                    ),
                  ),
                  body: Column(
                    children: [
                      TextField(key: field),
                      const Spacer(),
                      TextButton(
                        onPressed: () => taps++,
                        child: const Text('UNDER OVERLAY'),
                      ),
                      const SizedBox(height: 44),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      final originalField = tester.getRect(find.byKey(field));
      final action = find.text('UNDER OVERLAY');
      final originalAction = tester.getRect(action);
      final panel = find.byKey(const ValueKey('base-camp-save-overlay'));
      final operation = BaseCampSaveOperation.begin(
        route,
        BaseCampSaveModule.food,
      )!;
      operation.verifying();
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(panel), const Rect.fromLTWH(32, 278, 256, 96));
      await _expectPaintedHousingBottom(tester, panel, 374);
      expect(tester.getRect(action), originalAction);
      expect(tester.getRect(panel).contains(originalAction.center), isTrue);
      await tester.tap(action);
      expect(taps, 1);
      expect(tester.getRect(find.byKey(field)), originalField);
      await _capture(tester, boundary, 'bottom-safe-area');
      await tester.tap(find.byKey(field));
      tester.view.viewInsets = const FakeViewPadding(bottom: 224);
      tester.view.padding = const FakeViewPadding(left: 6, right: 20);
      await tester.pump();
      expect(tester.getRect(panel), const Rect.fromLTWH(32, 88, 256, 96));
      await _expectPaintedHousingBottom(tester, panel, 184);
      DeviceSettingsController.instance.update(
        old.copyWith(baseCampLcdNegative: true),
      );
      await tester.pump();
      expect(tester.getRect(panel), const Rect.fromLTWH(32, 88, 256, 96));
      await _capture(tester, boundary, 'bottom-keyboard-inv');
      operation.complete();
      await tester.pump();
      expect(tester.getRect(panel).bottom, 184);
      await tester.pump(const Duration(milliseconds: 750));
      expect(panel, findsNothing);
    },
  );

  testWidgets('standard titles do not start CRT operations', (tester) async {
    late BuildContext route;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            route = context;
            return Scaffold(
              appBar: AppBar(
                title: baseCampSaveTitle(
                  context,
                  BaseCampSaveModule.status,
                  const Text('BASE TITLE'),
                ),
              ),
            );
          },
        ),
      ),
    );
    expect(
      BaseCampSaveOperation.begin(route, BaseCampSaveModule.status),
      isNull,
    );
    expect(find.text('BASE TITLE'), findsOneWidget);
  });

  testWidgets('capture deterministic boot and dedicated transfer frames', (
    tester,
  ) async {
    if (Platform.environment['OR_APP_CRT_FRAMES'] == null) return;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    final init = ValueNotifier(const AppInitializationState.initializing());
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: BaseCampBootSequenceGate(
            initialization: init,
            fallbackBuilder: (_) => const SizedBox(),
            onPresentationReleased: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    var prior = 0;
    for (final ms in [0, 60, 100, 190, 280, 340, 400]) {
      await tester.pump(Duration(milliseconds: ms - prior));
      await _capture(tester, key, 'boot-$ms');
      prior = ms;
    }
    await tester.pumpWidget(const SizedBox());
    init.dispose();
    for (final kind in [
      BaseCampCommunicationKind.dailyBrief,
      BaseCampCommunicationKind.dailyDebrief,
      BaseCampCommunicationKind.backup,
    ]) {
      late BuildContext assets;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              assets = context;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.runAsync(() => prepareBaseCampCommunicationAssets(assets));
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: BaseCampCommunicationMotion(
              kind: kind,
              phase: BaseCampCommunicationPhase.running,
            ),
          ),
        ),
      );
      await tester.pump();
      prior = 0;
      for (final ms in [0, 50, 100, 150, 200, 300, 500, 700, 900, 1100, 1300]) {
        await tester.pump(Duration(milliseconds: ms - prior));
        final name = ms < 300 ? 'reveal-$ms' : 'transfer-${ms - 300}';
        await _capture(tester, key, '${kind.name}-$name');
        prior = ms;
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

Future<void> _expectPaintedHousingBottom(
  WidgetTester tester,
  Finder panel,
  double expected,
) async {
  final bounds = tester.getRect(panel);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.descendant(of: panel, matching: find.byType(RepaintBoundary)),
  );
  final lastBorderPixel = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final rgba = (await image.toByteData())!;
      for (var y = image.height - 1; y >= 0; y--) {
        final offset = (y * image.width + image.width ~/ 2) * 4;
        if (rgba.getUint32(offset) == 0x858d68ff) return y;
      }
      return -1;
    } finally {
      image.dispose();
    }
  });
  expect(lastBorderPixel, greaterThan(0));
  expect(bounds.top + lastBorderPixel! + 1, closeTo(expected, 1));
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final path = Platform.environment['OR_APP_CRT_FRAMES'];
  if (path == null) return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      Directory(path).createSync(recursive: true);
      File('$path/$name.png').writeAsBytesSync(png.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/command_center/models/daily_command_read_model.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_progress.dart';

const complete = DailyCommandModuleState.recorded;
const none = DailyCommandModuleState.missing;
const incomplete = DailyCommandModuleState.invalid;
const frame = Duration(milliseconds: 100);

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

  final meter = find.byKey(const ValueKey('base-camp-expanded-meter'));
  ({int segments, int percentage}) read(WidgetTester tester) =>
      (tester.widget<CustomPaint>(meter).painter! as BaseCampMeterPainter)
          .reading;

  test('gauge geometry shares the canonical centerline and normal', () {
    Offset center(double u) =>
        Offset(44 + 272 * u, 165 + 83 * math.pow(1 - u, 3).toDouble());
    Offset tangent(double u) =>
        Offset(272, -249 * math.pow(1 - u, 2).toDouble());
    void near(Offset actual, Offset expected) {
      expect((actual - expected).distance, lessThanOrEqualTo(.01));
    }

    for (var i = 0; i <= 100; i++) {
      final u = i / 100;
      final d = tangent(u);
      final n = Offset(d.dy, -d.dx) / d.distance;
      final v = BaseCampGaugeGeometry.guide[i] - center(u);
      near(v, n * 12);
      expect(v.distance, closeTo(12, .01));
    }
    for (var j = 0; j <= 5; j++) {
      final u = j / 5;
      final d = tangent(u);
      final n = Offset(d.dy, -d.dx) / d.distance;
      final mark = BaseCampGaugeGeometry.marks[j];
      near(mark.label, center(u) + n * 25);
      near(mark.tickStart, center(u) - n * 8);
      near(mark.tickEnd, center(u) - n * 16);
      final tick = mark.tickEnd - mark.tickStart;
      expect((tick.dx * d.dx + tick.dy * d.dy) / d.distance, closeTo(0, .01));

      final boundary = baseCampMeterReading(u).segments;
      expect(boundary, j * 10);
      if (boundary < 50) {
        near(BaseCampGaugeGeometry.segments[boundary].$1, center(u));
      }
      if (boundary > 0) {
        // The preceding lit segment stops before the canonical boundary.
        near(
          BaseCampGaugeGeometry.segments[boundary - 1].$2,
          center(u - .28 / 50),
        );
      }
    }
  });

  testWidgets('only the twelve record LCD windows change with INV', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = _Fixture();
    const states = [complete, none, complete, incomplete, complete];
    final light = await _raster(tester, fixture, states, negative: false);
    final dark = await _raster(tester, fixture, states, negative: true);
    expect(light.length, dark.length);

    final rows = [305, 348, 391, 434, 477, 549];
    final windows = [
      for (final y in rows) ...[
        Rect.fromLTWH(61, y + 5, 128, 25),
        Rect.fromLTWH(196, y + 5, 124, 25),
      ],
    ];
    final changedWindows = List.filled(windows.length, 0);
    var outsideChanges = 0;
    for (var y = 108; y < 601; y++) {
      for (var x = 23; x < 337; x++) {
        final index = y * 360 + x;
        if (light[index] == dark[index]) continue;
        final point = Offset(x + .5, y + .5);
        final window = windows.indexWhere(
          (rect) => rect.inflate(1).contains(point),
        );
        if (window < 0) {
          outsideChanges++;
        } else {
          changedWindows[window]++;
        }
      }
    }
    expect(outsideChanges, 0);
    expect(changedWindows, hasLength(12));
    expect(changedWindows, everyElement(greaterThan(1500)));
    int color(Uint32List pixels, int x, int y) => pixels[y * 360 + x];
    // RGBA in memory is read as little-endian uint32.
    expect(color(light, 32, 292), 0xff151f19);
    expect(color(light, 48, 322), 0xff4cd8a7);
    expect(color(light, 48, 365), 0xff263327);
    expect(color(light, 171, 257), 0xff050c02);
    expect(color(dark, 171, 257), 0xff050c02);
    // The LCD grid has a distinct line pixel inside each window. Between the
    // windows the material stays flat at the corresponding grid x coordinate.
    for (final rect in windows) {
      final x = rect.left.toInt();
      final y = rect.top.toInt();
      expect(color(light, x + 6, y + 22), 0xffa5c9bc);
      expect(color(light, x + 4, y + 22), isNot(0xffa5c9bc));
    }
    expect(color(light, 192, 317), color(light, 193, 317));
  });

  test(
    'all positional gradient colors match independently rounded sRGB stops',
    () {
      const stops = [
        (119, 152, 199),
        (119, 192, 240),
        (102, 211, 208),
        (123, 227, 170),
        (153, 238, 130),
        (182, 255, 161),
      ];
      for (var i = 0; i < stops.length; i++) {
        final (r, g, b) = stops[i];
        expect(baseCampProgressColor(20.0 * i), Color.fromARGB(255, r, g, b));
      }
      for (var i = 0; i < 50; i++) {
        final segment = math.min(4, i * 5 ~/ 49);
        final offset = (i * 5 - segment * 49) / 49;
        final (r, g, b) = stops[segment];
        final (r2, g2, b2) = stops[segment + 1];
        expect(
          baseCampProgressSegmentColors[i],
          Color.fromARGB(
            255,
            (r + (r2 - r) * offset).round(),
            (g + (g2 - g) * offset).round(),
            (b + (b2 - b) * offset).round(),
          ),
        );
      }
    },
  );

  for (var count = 0; count <= 5; count++) {
    testWidgets('$count required records excludes training', (tester) async {
      final fixture = _Fixture();
      final records = List.filled(5, none);
      for (var i = 0; i < count; i++) {
        records[(i * 2) % 5] = complete;
      }
      await tester.pumpWidget(fixture.show(records));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(read(tester), (segments: count * 10, percentage: count * 20));
      await tester.pumpWidget(fixture.show(records, training: complete));
      expect(read(tester), (segments: count * 10, percentage: count * 20));
      for (var i = 0; i < 5; i++) {
        expect(
          find.bySemanticsLabel(
            '${labels[i]}, ${records[i] == complete ? 'COMPLETE' : 'NO DATA'}',
          ),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets(
    'sweep, INV, training, rebuild, interruption, and reduced motion',
    (tester) async {
      final fixture = _Fixture();
      const three = [complete, none, complete, incomplete, complete];
      await tester.pumpWidget(fixture.show(three));
      await tester.pump();
      expect(read(tester), (segments: 0, percentage: 0));
      expect(find.bySemanticsLabel('BRIEF, INCOMPLETE'), findsOneWidget);
      await tester.pump(frame);
      expect(read(tester), (segments: 7, percentage: 15));
      await tester.pumpWidget(
        fixture.show(three, negative: true, training: complete),
      );
      expect(read(tester), (segments: 7, percentage: 15));
      await tester.pump(frame);
      expect(read(tester), (segments: 15, percentage: 30));
      await tester.pumpWidget(fixture.show(List.filled(5, complete)));
      await tester.pump();
      expect(read(tester), (segments: 15, percentage: 30));
      await tester.pump(frame);
      expect(read(tester), (segments: 23, percentage: 47));
      await tester.pumpWidget(fixture.show(List.filled(5, none)));
      await tester.pump();
      expect(read(tester), (segments: 23, percentage: 47));
      await tester.pump(frame * 2);
      expect(read(tester), (segments: 11, percentage: 23));
      await tester.pumpWidget(fixture.show(three, reduced: true));
      expect(read(tester), (segments: 30, percentage: 60));
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('short viewport, large text, shrink and row hit targets', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = _Fixture();
    await tester.pumpWidget(
      fixture.show(List.filled(5, complete), reduced: true),
    );
    final shrink = find.byTooltip('Shrink operation progress');
    expect(tester.getSize(shrink), const Size(44, 44));
    await tester.tap(shrink);
    expect(fixture.closed, 1);
    final training = find.byKey(const ValueKey('base-camp-expanded-record-5'));
    await tester.ensureVisible(training);
    await tester.tap(training);
    expect(fixture.destination, 5);
    expect(read(tester), (segments: 50, percentage: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('capture exact elapsed-time frames and both final palettes', (
    tester,
  ) async {
    final directory = Platform.environment['OR_APP_EXPANDED_FRAMES'];
    if (directory == null) return;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = _Fixture();
    for (var count = 0; count <= 5; count++) {
      final states = List.generate(5, (i) => i < count ? complete : none);
      await tester.pumpWidget(fixture.show(states, reduced: true));
      expect(read(tester), (segments: count * 10, percentage: count * 20));
      await _capture(tester, directory, fixture.key, 'gauge-${count * 20}');
    }
    await tester.pumpWidget(const SizedBox());
    for (final negative in [false, true]) {
      final palette = negative ? 'dark' : 'light';
      await tester.pumpWidget(
        fixture.show(const [
          complete,
          none,
          complete,
          none,
          complete,
        ], negative: negative),
      );
      await tester.pump();
      for (var i = 0; i <= 5; i++) {
        expect(read(tester), baseCampMeterReading(.6 * (i / 4).clamp(0, 1)));
        final painter =
            tester.widget<CustomPaint>(meter).painter! as BaseCampMeterPainter;
        expect(
          painter.displayColor,
          baseCampProgressColor(read(tester).percentage.toDouble()),
        );
        await _capture(
          tester,
          directory,
          fixture.key,
          '$palette-60-${i * 100}',
        );
        if (i < 5) await tester.pump(frame);
      }
      await tester.pumpWidget(
        fixture.show(List.filled(5, complete), negative: negative),
      );
      await tester.pump();
      await tester.pump(frame * 4);
      await _capture(tester, directory, fixture.key, '$palette-100');
      await tester.pumpWidget(const SizedBox());
    }
  });
}

const labels = ['STATUS', 'FOOD', 'ACTIVITY', 'BRIEF', 'DEBRIEF'];

class _Fixture {
  final key = GlobalKey();
  int closed = 0;
  int? destination;

  Widget show(
    List<DailyCommandModuleState> records, {
    DailyCommandModuleState training = none,
    bool negative = false,
    bool reduced = false,
  }) => MaterialApp(
    theme: BaseCampRetroTheme.apply(ThemeData.dark()),
    home: MediaQuery(
      data: MediaQueryData(
        disableAnimations: reduced,
        textScaler: TextScaler.linear(reduced ? 2 : 1),
      ),
      child: RepaintBoundary(
        key: key,
        child: Scaffold(
          backgroundColor: const Color(0xff11150f),
          appBar: AppBar(
            title: const Text('COMMAND TERMINAL'),
            toolbarHeight: 47,
          ),
          body: BaseCampExpandedProgress(
            requiredStates: records,
            trainingState: training,
            negative: negative,
            onShrink: () => closed++,
            onRecord: (index) => destination = index,
            onCommand: () => destination = -1,
          ),
        ),
      ),
    ),
  );
}

Future<void> _capture(
  WidgetTester tester,
  String directory,
  GlobalKey key,
  String name,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      Directory(directory).createSync(recursive: true);
      File('$directory/$name.png').writeAsBytesSync(png.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<Uint32List> _raster(
  WidgetTester tester,
  _Fixture fixture,
  List<DailyCommandModuleState> states, {
  required bool negative,
}) async {
  await tester.pumpWidget(
    fixture.show(states, negative: negative, reduced: true),
  );
  final boundary =
      fixture.key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = (await image.toByteData())!;
      return Uint32List.fromList(bytes.buffer.asUint32List());
    } finally {
      image.dispose();
    }
  }))!;
}

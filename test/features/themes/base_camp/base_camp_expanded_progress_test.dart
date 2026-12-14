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
    await tester.binding.setSurfaceSize(const Size(360, 635));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = _Fixture();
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

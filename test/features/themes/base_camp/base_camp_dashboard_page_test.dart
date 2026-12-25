import 'package:or_app/features/schedule/models/schedule_plan_revision.dart';
import 'package:or_app/features/schedule/models/schedule_record.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/models/meal_data.dart';
import 'package:or_app/features/food/models/food_summary_state.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/engine/operation_status.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/core/models/morning_data.dart';
import 'package:or_app/core/models/work_type.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_terminal.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/models/daily_log_confirmation_status.dart';
import 'package:or_app/core/services/daily_log_confirmation_state.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_expanded_progress.dart';
import 'package:or_app/core/services/system_diagnostics.dart';
import 'package:or_app/features/dashboard/widgets/operation_ambient_animation.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/command_center/widgets/brief_debrief_page.dart';
import 'package:or_app/features/report_sync/models/formal_record_change.dart';
import 'package:or_app/features/report_sync/models/morning_brief_record.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_dashboard_page.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:or_app/features/themes/base_camp/base_camp_retro_theme.dart';
import 'package:or_app/features/themes/base_camp/base_camp_soldier_pixelation.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../../operation_date/operation_date_test_fixture.dart';

void main() {
  test('expanded console uses display and copy faces independently', () {
    for (final title in const [
      'OPERATION PROGRESS',
      'STATUS DATA',
      'SUSTAINMENT',
      'COMMAND / SCHEDULE',
    ]) {
      expect(consoleInstrumentFont(title), baseCampPixelFontFamily);
    }
    expect(consoleInstrumentFont('CARBOHYDRATE'), 'MPlus1Code');
    expect(consoleInstrumentFont('COMMANDER INTENT'), 'MPlus1Code');
    expect(
      consoleInstrumentFont('123', display: true),
      baseCampPixelFontFamily,
    );
  });
  late FakeIndexedDbDatabase database;
  setUpAll(() async {
    final japaneseBytes = File(
      'assets/fonts/DotGothic16-Regular.ttf',
    ).readAsBytesSync();
    final latinBytes = File(
      'assets/fonts/PressStart2P-Regular.ttf',
    ).readAsBytesSync();
    final japaneseLoader = FontLoader(baseCampJapaneseFontFallback)
      ..addFont(Future.value(ByteData.sublistView(japaneseBytes)));
    final latinLoader = FontLoader(baseCampPixelFontFamily)
      ..addFont(Future.value(ByteData.sublistView(latinBytes)));
    await Future.wait([japaneseLoader.load(), latinLoader.load()]);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    baseCampRifleGlobalAlignment.resetForTesting();
    database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-11-01');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
  });

  tearDown(AppRepositoryRegistry.resetForTesting);

  testWidgets(
    'expanded console preserves vertical scroll when switching pages',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 350));
      final preview = find.byKey(
        const ValueKey('base-camp-terminal-page-progress'),
      );
      await tester.ensureVisible(preview);
      await tester.tap(
        find.descendant(of: preview, matching: find.byIcon(Icons.open_in_full)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final indicator = find.byKey(
        const ValueKey('base-camp-expanded-indicator-1'),
      );
      await tester.tap(indicator);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final status = find.byKey(
        const ValueKey('base-camp-expanded-status-scroll'),
      );
      final scrollable = find.descendant(
        of: status,
        matching: find.byType(Scrollable),
      );
      await tester.drag(status, const Offset(0, -240));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final offset = tester.state<ScrollableState>(scrollable).position.pixels;
      expect(offset, greaterThan(0));
      await tester.tap(
        find.byKey(const ValueKey('base-camp-expanded-indicator-2')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(indicator);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        closeTo(offset, 1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('console swipes and independently scoped typography stay local', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 350));
    final preview = find.byKey(
      const ValueKey('base-camp-terminal-page-progress'),
    );
    for (final page in ['progress', 'morning', 'sustainment', 'command']) {
      final panel = find.byKey(ValueKey('base-camp-terminal-page-$page'));
      if (page != 'progress') {
        await tester.fling(
          find.byKey(const ValueKey('base-camp-terminal-pages')),
          const Offset(-270, 0),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      }
      final title = find
          .descendant(of: panel, matching: find.byType(Text))
          .first;
      final element = tester.element(title);
      final text = tester.widget<Text>(title);
      final style = DefaultTextStyle.of(element).style.merge(text.style);
      expect(style.fontFamily, baseCampPixelFontFamily, reason: page);
      expect(style.fontFamilyFallback, contains(baseCampJapaneseFontFallback));
      for (final element in find
          .descendant(of: panel, matching: find.byType(Text))
          .evaluate()) {
        final widget = element.widget as Text;
        final effective = DefaultTextStyle.of(element).style.merge(widget.style);
        expect(effective.fontFamily, baseCampPixelFontFamily,
            reason: '$page: ${widget.data}');
      }
    }
    await tester.fling(
      find.byKey(const ValueKey('base-camp-terminal-pages')),
      const Offset(270, 0),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // Return to the first compact page before opening its detail.
    for (var i = 0; i < 2; i++) {
      await tester.fling(
        find.byKey(const ValueKey('base-camp-terminal-pages')),
        const Offset(270, 0),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
    await tester.ensureVisible(preview);
    await tester.tap(
      find.descendant(of: preview, matching: find.byIcon(Icons.open_in_full)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final pages = find.byKey(const ValueKey('base-camp-expanded-pages'));
    Finder indicator(int index) =>
        find.byKey(ValueKey('base-camp-expanded-indicator-$index'));
    bool selected(int index) =>
        tester
            .widget<Semantics>(
              find
                  .ancestor(
                    of: indicator(index),
                    matching: find.byType(Semantics),
                  )
                  .first,
            )
            .properties
            .selected ==
        true;
    expect(selected(0), isTrue);
    expect(
      find.ancestor(
        of: pages,
        matching: find.byType(BaseCampExpandedConsoleTypographyScope),
      ),
      findsOneWidget,
    );
    for (var index = 1; index < 4; index++) {
      await tester.fling(pages, const Offset(-270, 0), 1000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(selected(index), isTrue);
    }
    await tester.fling(pages, const Offset(-270, 0), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(selected(3), isTrue);
    await tester.tap(indicator(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(selected(1), isTrue);
    await tester.fling(pages, const Offset(270, 0), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(selected(0), isTrue);
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pages, findsNothing);
  });

  testWidgets(
    'SOLDIER uses the formal status cycle and retains phase on live updates',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final visible = ValueNotifier(true);
      final reduced = ValueNotifier(false);
      addTearDown(visible.dispose);
      addTearDown(reduced.dispose);
      final capture = GlobalKey();
      final directory = Platform.environment['OR_APP_SOLDIER_STATUS_FRAMES'];
      const date = '2026-11-01';
      const soldierKey = ValueKey('base-camp-soldier-display-window');
      final soldier = find.byType(
        BaseCampBreathingSoldier,
        skipOffstage: false,
      );
      double dy() => tester.widget<BaseCampBreathingSoldier>(soldier).dy;

      void writeStatus(MorningBriefOperationStatus status) {
        database.seed(
          IndexedDbStoreNames.morningBriefRecords,
          date,
          _brief(date, status: status).toRecord(),
        );
        notifyFormalRecordChanged(
          operationDate: date,
          kind: FormalRecordKind.dailyBrief,
        );
      }

      Future<void> takeFrame(String name) async {
        if (directory == null) return;
        final bounds = tester.getRect(find.byKey(soldierKey));
        await tester.runAsync(() async {
          final boundary =
              capture.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final full = await boundary.toImage();
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)..translate(-bounds.left, -bounds.top);
          canvas.drawImage(full, Offset.zero, Paint());
          final picture = recorder.endRecording();
          final frame = await picture.toImage(
            bounds.width.floor(),
            bounds.height.floor(),
          );
          try {
            final png = (await frame.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            final file = File('$directory/$name.png')
              ..parent.createSync(recursive: true);
            file.writeAsBytesSync(png.buffer.asUint8List());
          } finally {
            frame.dispose();
            picture.dispose();
            full.dispose();
          }
        });
      }

      for (final (status, cycleMs) in [
        (MorningBriefOperationStatus.green, 2400),
        (MorningBriefOperationStatus.yellow, 1920),
        (MorningBriefOperationStatus.red, 1500),
      ]) {
        writeStatus(status);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(status),
            builder: (context, child) => ValueListenableBuilder(
              valueListenable: reduced,
              builder: (context, noMotion, _) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: noMotion),
                child: child!,
              ),
            ),
            home: ValueListenableBuilder(
              valueListenable: visible,
              child: RepaintBoundary(
                key: capture,
                child: const BaseCampDashboardPage(),
              ),
              builder: (context, enabled, child) =>
                  TickerMode(enabled: enabled, child: child!),
            ),
          ),
        );
        await tester.pump();
        expect(dy(), 0);
        // The same eight phases render in the same order; only wall time changes.
        for (var i = 1; i <= 8; i++) {
          await tester.pump(Duration(microseconds: cycleMs * 125));
          expect(dy(), closeTo(baseCampBreathingOffset(i * 300.0), 1e-9));
          await takeFrame('${status.name}-$i');
        }
        await tester.pumpWidget(const SizedBox());
      }

      writeStatus(MorningBriefOperationStatus.green);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => ValueListenableBuilder(
            valueListenable: reduced,
            builder: (context, noMotion, _) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: noMotion),
              child: child!,
            ),
          ),
          home: ValueListenableBuilder(
            valueListenable: visible,
            child: const BaseCampDashboardPage(),
            builder: (context, enabled, child) =>
                TickerMode(enabled: enabled, child: child!),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      var phase = 100.0;
      final profile = tester
          .widget<BaseCampBreathingSoldier>(soldier)
          .pixelProfile;
      for (final (status, advance) in [
        (MorningBriefOperationStatus.yellow, 125),
        (MorningBriefOperationStatus.red, 160),
        (MorningBriefOperationStatus.yellow, 125),
        (MorningBriefOperationStatus.green, 100),
        (MorningBriefOperationStatus.red, 160),
        (MorningBriefOperationStatus.green, 100),
      ]) {
        final previous = dy();
        writeStatus(status);
        await tester.pump();
        await tester.pump();
        expect(dy(), previous);
        await tester.pump(const Duration(milliseconds: 100));
        phase += advance;
        expect(dy(), closeTo(baseCampBreathingOffset(phase), 1e-9));
        expect(
          tester.widget<BaseCampBreathingSoldier>(soldier).pixelProfile,
          same(profile),
        );
      }

      final held = dy();
      visible.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(dy(), held);
      visible.value = true;
      await tester.pump();
      await tester.pump();
      expect(dy(), held);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 4));
      expect(dy(), held);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(dy(), held);
      reduced.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(dy(), 0);
      reduced.value = false;
      await tester.pump();
      await tester.pump();
      expect(dy(), held);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('BASE CAMP owns a compact terminal and retains the square map', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.byKey(const ValueKey('base-camp-tactical-terminal')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('base-camp-soldier-lower')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('base-camp-soldier-upper')),
      findsOneWidget,
    );
    expect(find.text('OPERATION PROGRESS'), findsOneWidget);
    expect(find.byType(OperationAmbientAnimation), findsOneWidget);
    final waveform = tester.widget<OperationAmbientAnimation>(
      find.byType(OperationAmbientAnimation),
    );
    expect(waveform.showStatusLabel, isFalse);
    final grain = find.byKey(const ValueKey('base-camp-lcd-grain'));
    expect(grain, findsNWidgets(6));
    for (final element in grain.evaluate()) {
      final grid = find.byElementPredicate((candidate) => candidate == element);
      expect(
        find.ancestor(
          of: grid,
          matching: find.byKey(const ValueKey('base-camp-compact-lcd-face')),
        ),
        findsOneWidget,
      );
      final painter =
          tester.widget<CustomPaint>(grid).painter! as BaseCampLcdGrainPainter;
      expect(painter.strokeWidth, .4);
    }
    expect(BaseCampLcdGrainPainter.pitch, 4);
    expect(BaseCampLcdGrainPainter.opacity, .08);
    for (final surface in const ['clock', 'ecg', 'soldier']) {
      final overlay = find.byKey(ValueKey('base-camp-$surface-lcd-grain'));
      expect(overlay, findsOneWidget);
      final paint = tester.widget<CustomPaint>(overlay);
      final painter = paint.painter! as BaseCampLcdGrainPainter;
      expect(painter.alpha, surface == 'soldier' ? .05 : .08);
      final pointerGuard = find
          .ancestor(of: overlay, matching: find.byType(IgnorePointer))
          .first;
      expect(tester.widget<IgnorePointer>(pointerGuard).ignoring, isTrue);
      expect(
        painter.shouldRepaint(
          BaseCampLcdGrainPainter(
            negative: painter.negative,
            alpha: painter.alpha,
          ),
        ),
        isFalse,
      );
    }
    expect(
      tester.getSize(find.byKey(const ValueKey('base-camp-clock-lcd-grain'))),
      tester.getSize(find.byKey(const ValueKey('base-camp-dot-matrix-clock'))),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('base-camp-ecg-lcd-grain'))),
      tester.getSize(
        find.byKey(const ValueKey('base-camp-ecg-display-window')),
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('base-camp-soldier-lcd-grain'))),
      tester.getSize(
        find.byKey(const ValueKey('base-camp-soldier-display-window')),
      ),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('base-camp-map')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter is BaseCampLcdGrainPainter,
        ),
      ),
      findsNothing,
    );
    expect(find.text('COMMAND TERMINAL'), findsOneWidget);
    expect(find.textContaining('BASE CAMP //'), findsNothing);
    expect(find.byKey(const ValueKey('base-camp-map')), findsOneWidget);
    final mapSize = tester.getSize(find.byKey(const ValueKey('base-camp-map')));
    expect(
      mapSize.width / mapSize.height,
      closeTo(
        baseCampMapArtworkSize.width / baseCampMapArtworkSize.height,
        .02,
      ),
    );
    final viewport = tester.getSize(
      find.byKey(const ValueKey('base-camp-home-map-viewport')),
    );
    expect(viewport.height, closeTo(mapSize.height, .1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('soldier panel long press opens the independent live preview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.longPress(
      find.byKey(const ValueKey('base-camp-soldier-panel')),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('SOLDIER LIVE MOTION PREVIEW'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soldier-live-breathing-pixel-level-controls')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('soldier-live-regrip-pixel-level-controls')),
      findsOneWidget,
    );
    final trigger = find.byKey(const ValueKey('soldier-live-trigger-regrip'));
    await tester.scrollUntilVisible(
      trigger,
      160,
      scrollable: find.byType(Scrollable).last,
    );
    expect(trigger, findsOneWidget);

    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 1100));
    final dashboardPanel = find.byKey(
      const ValueKey('base-camp-soldier-panel'),
    );
    expect(
      find.descendant(
        of: dashboardPanel,
        matching: find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: dashboardPanel,
        matching: find.byKey(const ValueKey('base-camp-soldier-lower')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('soldier panel tap plays one exclusive manual regrip', (
    tester,
  ) async {
    SystemDiagnostics.instance.clear();
    addTearDown(SystemDiagnostics.instance.clear);
    await baseCampRifleGlobalAlignment.save(
      const BaseCampRifleGlobalAlignment(
        x: 7,
        y: -4,
        scale: 1.1,
        verticalScaleX: 1.2,
        horizontalScaleY: .8,
      ),
    );
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 300));

    final panel = find.byKey(const ValueKey('base-camp-soldier-panel'));
    await tester.tap(panel);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('base-camp-soldier-lower')),
      findsOneWidget,
    );
    await _pumpUntilDiagnostic(tester, 'RIFLE_REGRIP_PLAYBACK_START');
    expect(
      find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
      findsOneWidget,
    );
    final rendered = tester.widget<BaseCampRifleRegripFrame>(
      find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
    );
    expect(rendered.globalX, 7);
    expect(rendered.globalY, -4);
    expect(rendered.globalScale, 1.1);
    expect(rendered.verticalScaleX, 1.2);
    expect(rendered.horizontalScaleY, .8);

    // A second tap during the event must not restart or queue another event.
    await tester.tap(panel);
    await tester.pump(const Duration(milliseconds: 1850));
    expect(
      find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('base-camp-soldier-lower')),
      findsOneWidget,
    );
  });

  testWidgets(
    'Dashboard routes independent pixel levels through regrip transition',
    (tester) async {
      SystemDiagnostics.instance.clear();
      BaseCampSoldierPixelCache.instance.resetForTesting();
      addTearDown(SystemDiagnostics.instance.clear);
      addTearDown(BaseCampSoldierPixelCache.instance.resetForTesting);
      DeviceSettingsController.instance.resetForTesting(
        const DeviceSettings(
          breathingPixelLevel: SoldierPixelationLevel.coarse,
          regripPixelLevel: SoldierPixelationLevel.fine,
        ),
      );
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 300));

      final panel = find.byKey(const ValueKey('base-camp-soldier-panel'));
      await tester.tap(panel);
      await _pumpUntilDiagnostic(tester, 'RIFLE_REGRIP_PLAYBACK_START');
      expect(
        find.descendant(
          of: panel,
          matching: find.byKey(
            ValueKey<String>(
              'soldier-pixelated-${SoldierPixelationLevel.fine.name}-'
              '${baseCampRifleRegripAssets.first}',
            ),
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('manual regrip stays breathing until every frame is ready', (
    tester,
  ) async {
    SystemDiagnostics.instance.clear();
    addTearDown(SystemDiagnostics.instance.clear);
    final blocker = Completer<void>();
    final bundle = _ControlledRifleAssetBundle(blocker: blocker);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: const MaterialApp(home: BaseCampDashboardPage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('base-camp-soldier-panel')));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(
      find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('base-camp-soldier-lower')),
      findsOneWidget,
    );
    var trace = SystemDiagnostics.instance.copyText();
    expect(trace, contains('RIFLE_REGRIP_MANUAL_DEFERRED'));
    expect(trace, isNot(contains('RIFLE_REGRIP_PLAYBACK_START')));

    blocker.complete();
    await _pumpUntilDiagnostic(tester, 'RIFLE_REGRIP_PLAYBACK_START');
    trace = SystemDiagnostics.instance.copyText();
    expect(trace, contains('RIFLE_REGRIP_FRAMES_READY'));
    expect(
      find.byKey(const ValueKey('base-camp-rifle-regrip-frame-0')),
      findsOneWidget,
    );
  });

  testWidgets('failed regrip retry loads only the missing frame', (
    tester,
  ) async {
    SystemDiagnostics.instance.clear();
    addTearDown(SystemDiagnostics.instance.clear);
    final bundle = _ControlledRifleAssetBundle(
      failingSuffixes: <String>{'rifle_regrip_corrected_F2.png'},
    );
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: const MaterialApp(home: BaseCampDashboardPage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final panel = find.byKey(const ValueKey('base-camp-soldier-panel'));
    await tester.tap(panel);
    await _pumpUntilDiagnostic(tester, 'RIFLE_REGRIP_PRECACHE_INCOMPLETE');
    final reported = tester.takeException();
    var trace = SystemDiagnostics.instance.copyText();
    expect(trace, contains('rifle_regrip_corrected_F2.png'));
    expect(trace, isNot(contains('RIFLE_REGRIP_PLAYBACK_START')));
    expect(reported, isA<FlutterError>());

    bundle.failingSuffixes.clear();
    await tester.tap(panel);
    await _pumpUntilDiagnostic(tester, 'RIFLE_REGRIP_PLAYBACK_START');
    trace = SystemDiagnostics.instance.copyText();
    final retryStart = trace.lastIndexOf('RIFLE_REGRIP_PRECACHE_START');
    expect(retryStart, greaterThanOrEqualTo(0));
    expect(trace.substring(retryStart), contains('"frameCount": 1'));
  });

  testWidgets('disposing the soldier panel drops a pending manual request', (
    tester,
  ) async {
    SystemDiagnostics.instance.clear();
    addTearDown(SystemDiagnostics.instance.clear);
    final blocker = Completer<void>();
    final bundle = _ControlledRifleAssetBundle(blocker: blocker);
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: const MaterialApp(home: BaseCampDashboardPage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('base-camp-soldier-panel')));
    await tester.pump();
    expect(
      SystemDiagnostics.instance.copyText(),
      contains('RIFLE_REGRIP_MANUAL_DEFERRED'),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    blocker.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(
      SystemDiagnostics.instance.copyText(),
      isNot(contains('RIFLE_REGRIP_PLAYBACK_START')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard map uses the approved available width at mobile heights',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in const [
        Size(390, 844),
        Size(390, 750),
        Size(375, 667),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          const MaterialApp(home: BaseCampDashboardPage()),
        );
        await tester.pump(const Duration(milliseconds: 300));

        final terminal = tester.getRect(
          find.byKey(const ValueKey('base-camp-tactical-terminal')),
        );
        final mapRegion = tester.getRect(
          find.byKey(const ValueKey('base-camp-home-map-region')),
        );
        final mapViewport = tester.getRect(
          find.byKey(const ValueKey('base-camp-home-map-viewport')),
        );
        expect(terminal.height, closeTo(317.8, .2));
        expect(mapRegion.top - terminal.bottom, closeTo(6, .1));
        expect(mapRegion.width, closeTo(size.width - 24, .1));
        expect(mapRegion.width, closeTo(mapRegion.height, .1));
        expect(mapViewport.width, closeTo(mapViewport.height, .1));
        // The chassis contributes 7px padding plus its 1.4px border per side.
        expect(mapViewport.width, closeTo(mapRegion.width - 16.8, .2));
        expect(
          find.byKey(const ValueKey('base-camp-dashboard-scroll')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<SingleChildScrollView>(
                find.byKey(const ValueKey('base-camp-dashboard-scroll')),
              )
              .physics,
          isA<NeverScrollableScrollPhysics>(),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('dashboard viewport ignores vertical drag and bounce', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const <Size>[
      Size(320, 844),
      Size(375, 667),
      Size(390, 750),
      Size(390, 844),
      Size(430, 844),
      Size(844, 390),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 300));

      final scroll = find.byKey(const ValueKey('base-camp-dashboard-scroll'));
      final scrollable = find.descendant(
        of: scroll,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable.first).position;
      final before = position.pixels;
      final maxExtent = position.maxScrollExtent;
      await tester.drag(scroll, const Offset(0, -240));
      await tester.pump(const Duration(milliseconds: 300));

      expect(position.pixels, before, reason: 'viewport $size');
      expect(position.pixels, 0, reason: 'viewport $size');
      expect(position.outOfRange, isFalse, reason: 'viewport $size');
      // Keep the measured clipping evidence visible in focused-test output.
      // A positive extent is an accepted V1.1 trial limitation, not movement.
      // ignore: avoid_print
      print('DASHBOARD_SCROLL_METRIC size=$size maxExtent=$maxExtent');
      expect(tester.takeException(), isNull);
    }
  });

  for (final width in <double>[320, 375, 390, 430]) {
    testWidgets('terminal fasteners keep safe vertical clearance at $width', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 300));

      final terminal = tester.getRect(
        find.byKey(const ValueKey('base-camp-tactical-terminal')),
      );
      final heading = tester.getRect(
        find.byKey(const ValueKey('base-camp-terminal-heading')),
      );
      final indicator = tester.getRect(
        find.byKey(const ValueKey('base-camp-page-indicator-0')),
      );

      expect(heading.top, greaterThanOrEqualTo(terminal.top + 15));
      expect(terminal.bottom - indicator.bottom, closeTo(9.4, .2));
      expect(terminal.height, closeTo(317.8, .2));
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in <double>[320, 375, 390]) {
    testWidgets('terminal restores the original three-column order at $width', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 300));
      final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));

      List<Rect> panelRects(String pageName) {
        final page = find.byKey(ValueKey('base-camp-terminal-page-$pageName'));
        return find
            .descendant(
              of: page,
              matching: find.byKey(
                const ValueKey('base-camp-instrument-panel'),
              ),
            )
            .evaluate()
            .map(
              (element) => tester.getRect(
                find.byElementPredicate((candidate) => candidate == element),
              ),
            )
            .toList(growable: false);
      }

      List<String> panelLabels(String pageName) {
        final page = find.byKey(ValueKey('base-camp-terminal-page-$pageName'));
        return find
            .descendant(
              of: page,
              matching: find.byKey(
                const ValueKey('base-camp-instrument-panel'),
              ),
            )
            .evaluate()
            .map((element) {
              final panel = find.byElementPredicate(
                (candidate) => candidate == element,
              );
              return tester
                  .widgetList<Text>(
                    find.descendant(of: panel, matching: find.byType(Text)),
                  )
                  .first
                  .data!;
            })
            .toList(growable: false);
      }

      void expectTwoRows(List<Rect> rects) {
        expect(rects.length, greaterThanOrEqualTo(5));
        expect(rects[0].top, closeTo(rects[1].top, .01));
        expect(rects[1].top, closeTo(rects[2].top, .01));
        expect(rects[3].top, greaterThan(rects[0].bottom));
        expect(rects[3].left, closeTo(rects[0].left, .01));
        expect(rects[4].left, closeTo(rects[1].left, .01));
        for (final rect in rects) {
          expect(rect.height, closeTo(53, .01));
        }
      }

      expect(panelLabels('progress'), [
        'STATUS',
        'FOOD',
        'TRAINING',
        'ACTIVITY',
        'BRIEF',
        'DEBRIEF',
      ]);
      expectTwoRows(panelRects('progress'));

      await tester.drag(pages, const Offset(-280, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(panelLabels('morning'), [
        'WEIGHT',
        'SLEEP',
        'BASE BURN',
        'EXERCISE',
        'TOTAL BURN',
      ]);
      expectTwoRows(panelRects('morning'));

      await tester.drag(pages, const Offset(-280, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(panelLabels('sustainment'), [
        'CALORIES',
        'PROTEIN',
        'WATER',
        'TRAINING',
        'ACTIVITY',
      ]);
      final sustainment = panelRects('sustainment');
      expect(sustainment.length, 5);
      expect(sustainment[0].top, closeTo(sustainment[1].top, .01));
      expect(sustainment[2].top, greaterThan(sustainment[0].bottom));
      expect(sustainment[2].left, closeTo(sustainment[0].left, .01));
      expect(sustainment[3].left, closeTo(sustainment[2].right + 6, .01));
      expect(sustainment[4].left, closeTo(sustainment[3].right + 6, .01));
      expect(sustainment[0].right + 6, closeTo(sustainment[1].left, .01));
      expect(sustainment[0].width, closeTo(sustainment[1].width * 2, .02));
      expect(sustainment[2].width, closeTo(sustainment[3].width, .02));
      expect(sustainment[3].width, closeTo(sustainment[4].width, .02));
      expect(sustainment[1].right, closeTo(sustainment[4].right, .01));
      for (final rect in sustainment) {
        expect(rect.height, closeTo(53, .01));
      }
      expect(
        find.byKey(const ValueKey('base-camp-sustainment-empty-cell')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('all terminal pages retain one compact chassis height', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 750));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 300));

    final terminalFinder = find.byKey(
      const ValueKey('base-camp-tactical-terminal'),
    );
    final pagesFinder = find.byKey(const ValueKey('base-camp-terminal-pages'));
    final initialHeight = tester.getSize(terminalFinder).height;
    const pageKeys = <String>[
      'base-camp-terminal-page-progress',
      'base-camp-terminal-page-morning',
      'base-camp-terminal-page-sustainment',
      'base-camp-terminal-page-command',
    ];

    for (var page = 0; page < pageKeys.length; page++) {
      expect(find.byKey(ValueKey(pageKeys[page])), findsOneWidget);
      expect(tester.getSize(terminalFinder).height, initialHeight);
      expect(
        tester
            .getSize(find.byKey(ValueKey('base-camp-page-indicator-$page')))
            .width,
        20,
        reason: 'page $page must own the active indicator',
      );
      if (page < pageKeys.length - 1) {
        await tester.fling(pagesFinder, const Offset(-320, 0), 1000);
        await tester.pump(const Duration(milliseconds: 600));
      }
    }

    final terminal = tester.getRect(terminalFinder);
    final indicator = tester.getRect(
      find.byKey(const ValueKey('base-camp-page-indicator-3')),
    );
    expect(terminal.bottom - indicator.bottom, closeTo(9.4, .2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact missing water matches adjacent NO DATA typography', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 350));
    final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));
    for (var i = 0; i < 2; i++) {
      await tester.fling(pages, const Offset(-275, 0), 1000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
    }
    final page = find.byKey(
      const ValueKey('base-camp-terminal-page-sustainment'),
    );
    final readouts = find.descendant(
      of: page,
      matching: find.byType(BaseCampResponsiveReadout),
    );
    expect(readouts, findsNWidgets(5));
    for (var polarity = 0; polarity < 2; polarity++) {
      final styles = <TextStyle?>[];
      final rects = <Rect>[];
      for (final index in [2, 3, 4]) {
        final missing = find.descendant(
          of: readouts.at(index),
          matching: find.text('NO DATA', findRichText: true),
        );
        final text = tester.widget<RichText>(missing);
        styles.add(text.text.style);
        rects.add(tester.getRect(missing));
      }
      expect(styles, everyElement(styles.first));
      for (final rect in rects.skip(1)) {
        expect(rect.top, closeTo(rects.first.top, .001));
        expect(rect.width, closeTo(rects.first.width, .001));
        expect(rect.height, closeTo(rects.first.height, .001));
      }
      await tester.tap(
        find.byKey(const ValueKey('base-camp-lcd-polarity-switch')),
      );
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('SUSTAINMENT reads and adds water without leaving the terminal', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-11-01');
    AppRepositoryRegistry.beginStartup(
      controller: AppInitializationController()..markReady(),
    );
    final repositories = AppRepositoryContainer.indexedDb(database);
    AppRepositoryRegistry.install(repositories);
    final oldFood = foodSummaryNotifier.value;
    addTearDown(() => foodSummaryNotifier.value = oldFood);
    await repositories.food.save(
      const MealData(
        id: 'sustain-water-initial',
        date: '2026-11-01',
        mealType: 'Water',
        items: [],
        memo: '',
        waterMl: 2700,
      ),
    );
    await refreshFoodSummary(localDate: '2026-11-01');
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 350));
    final map = tester.state(find.byType(BaseCampMap));
    for (var i = 0; i < 2; i++) {
      await tester.drag(
        find.byKey(const ValueKey('base-camp-terminal-pages')),
        const Offset(-320, 0),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
    }
    final panel = find.byKey(
      const ValueKey('base-camp-terminal-page-sustainment'),
    );
    await tester.ensureVisible(panel);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.descendant(of: panel, matching: find.byIcon(Icons.open_in_full)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    final expanded = find.byKey(
      const ValueKey('base-camp-expanded-sustainment'),
    );
    expect(expanded, findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.bySemanticsLabel(RegExp('WATER 2700')), findsOneWidget);
    final quick = find.byKey(
      const ValueKey('base-camp-sustainment-quick-water'),
    );
    for (final total in [2950, 3200]) {
      await tester.tap(quick);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(OutlinedButton, '+250'));
      final save = tester.widget<ButtonStyleButton>(
        find
            .ancestor(
              of: find.text('SAVE WATER'),
              matching: find.bySubtype<ButtonStyleButton>(),
            )
            .first,
      );
      save.onPressed!();
      save.onPressed!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 450));
      expect(foodSummaryNotifier.value?.hydrationMl, total);
      expect(find.text('HYDRATION UNIT'), findsNothing);
      for (var tick = 0; tick < 5; tick++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(expanded, findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('WATER $total')), findsOneWidget);
    }
    var records = await repositories.food.findAll();
    expect(records.map((record) => record.waterMl), [2700, 250, 250]);
    expect(records.every((record) => record.date == '2026-11-01'), isTrue);

    await tester.tap(quick);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithText(OutlinedButton, '+250'));
    database.failNextTransactionWith = StateError('fixture save failed');
    await tester.tap(find.text('SAVE WATER'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('HYDRATION UNIT'), findsOneWidget);
    records = await repositories.food.findAll();
    expect(records.map((record) => record.waterMl), [2700, 250, 250]);
    expect(foodSummaryNotifier.value?.hydrationMl, 3200);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(expanded, findsNothing);
    expect(tester.state(find.byType(BaseCampMap)), same(map));
    expect(panel, findsOneWidget);
  });

  testWidgets(
    'COMMAND expands in place, refreshes plan and restores the dashboard',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final storage = AppRepositoryRegistry.container;
      await storage.morningBriefs.create(_brief('2026-11-01'));
      await tester.pumpWidget(
        MaterialApp(
          home: const BaseCampDashboardPage(),
          routes: {
            AppRoutes.commandCenter: (_) =>
                const Scaffold(body: Text('COMMAND DESTINATION')),
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final map = tester.state(find.byType(BaseCampMap));
      for (var i = 0; i < 3; i++) {
        await tester.drag(
          find.byKey(const ValueKey('base-camp-terminal-pages')),
          const Offset(-320, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 550));
      }
      final compact = find.byKey(
        const ValueKey('base-camp-terminal-page-command'),
      );
      await tester.ensureVisible(compact);
      await tester.pump(const Duration(milliseconds: 300));
      final open = find.descendant(
        of: compact,
        matching: find.byIcon(Icons.open_in_full),
      );
      await tester.tap(open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      final expanded = find.byKey(const ValueKey('base-camp-expanded-command'));
      expect(expanded, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('COMMAND TERMINAL'), findsOneWidget);
      expect(find.text('NO SCHEDULE'), findsOneWidget);
      await storage.schedules.save(
        ScheduleRecord(
          id: 'selected-day',
          localDate: '2026-11-01',
          type: ScheduleType.other,
          title: '当日の予定',
          startTime: '08:00',
          notificationOffsetsMinutes: [10, 30],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      );
      notifySchedulePlanChanged();
      await tester.pump();
      await tester.pump();
      expect(find.text('当日の予定'), findsOneWidget);
      expect(find.text('08:00'), findsOneWidget);
      final action = find.text('COMMAND CENTER');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('COMMAND DESTINATION'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(expanded, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(expanded, findsNothing);
      expect(compact, findsOneWidget);
      expect(tester.state(find.byType(BaseCampMap)), same(map));
    },
  );

  testWidgets('STATUS DATA uses date-bound records and restores dashboard', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final repositories = AppRepositoryRegistry.container;
    Future<void> status(String date, double? weight, double sleep) =>
        repositories.status.save(
          MorningData(
            date: date,
            weight: weight,
            bodyFat: null,
            sleepHours: sleep,
            sleepScore: null,
            footPain: 0,
            workType: WorkType.work,
            workStart: '18:00',
            workEnd: '24:15',
            workBreak: '00:30',
            workHours: 5.75,
            memo: '',
          ),
        );
    await status('2026-10-31', 2124 / 22, 10);
    await status('2026-11-01', null, 3 + 16 / 60);
    await tester.pumpWidget(
      MaterialApp(
        home: const BaseCampDashboardPage(),
        routes: {
          AppRoutes.morning: (_) =>
              const Scaffold(body: Text('STATUS DESTINATION')),
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final map = tester.state(find.byType(BaseCampMap));
    await tester.drag(
      find.byKey(const ValueKey('base-camp-terminal-pages')),
      const Offset(-320, 0),
    );
    await tester.pump(const Duration(milliseconds: 400));
    final page = find.byKey(const ValueKey('base-camp-terminal-page-morning'));
    final open = find.descendant(
      of: page,
      matching: find.byIcon(Icons.open_in_full),
    );
    await tester.ensureVisible(page);
    await tester.pump(const Duration(milliseconds: 300));
    final expanded = find.byKey(const ValueKey('base-camp-expanded-status'));
    await tester.tap(open);
    await tester.pump();
    expect(expanded, findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('COMMAND TERMINAL'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(r'WEIGHT --\.- kg.*SLEEP 03:16, WORK 05:45, FOOT PAIN LV\.0'),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('WEIGHT BASE 2124 kcal, WORK 575 kcal')),
      findsOneWidget,
    );

    await tester.tap(find.text('OPEN STATUS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('STATUS DESTINATION'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(expanded, findsOneWidget);

    final before = await repositories.operationState.requireCurrent();
    final nextDate = before.operationDate.addDays(1);
    await status(nextDate.value, 92, 15);
    await repositories.operationState.save(
      before.copyWith(operationDate: nextDate),
      expectedRevision: before.revision,
    );
    final previousConfirmation = dailyLogConfirmationNotifier.value;
    addTearDown(
      () => dailyLogConfirmationNotifier.value = previousConfirmation,
    );
    dailyLogConfirmationNotifier.value = DailyLogConfirmationStatus.unconfirmed(
      DateTime.parse(nextDate.value),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp(r'WEIGHT 92\.0 kg.*SLEEP 15:00')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('base-camp-shrink-status')));
    await tester.pump();
    expect(expanded, findsNothing);
    expect(tester.state(find.byType(BaseCampMap)), same(map));
    expect(page, findsOneWidget);
    await tester.tap(open);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(expanded, findsNothing);
    expect(tester.state(find.byType(BaseCampMap)), same(map));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'expanded lamps use every compact lamp state under both INV values',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final container = AppRepositoryRegistry.container;
      await container.morningBriefs.create(_brief('2026-11-01'));
      final old = DeviceSettingsController.instance.value;
      final frames = Platform.environment['OR_APP_BODY_MONITOR_FRAMES'];
      final capture = GlobalKey();
      Future<void> recordLamps(String name) async {
        if (frames == null) return;
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            final file = File('$frames/$name.png')
              ..parent.createSync(recursive: true);
            file.writeAsBytesSync(bytes.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      addTearDown(() => DeviceSettingsController.instance.update(old));
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: capture,
            child: const BaseCampDashboardPage(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final page = find.byKey(
        const ValueKey('base-camp-terminal-page-progress'),
      );
      final open = find.descendant(
        of: page,
        matching: find.byIcon(Icons.open_in_full),
      );
      for (final negative in [false, true]) {
        final palette = negative ? 'dark' : 'light';
        DeviceSettingsController.instance.update(
          old.copyWith(baseCampLcdNegative: negative),
        );
        await tester.pump();
        final compact = tester
            .widgetList<BaseCampInstrumentPilotLamp>(
              find.descendant(
                of: page,
                matching: find.byType(BaseCampInstrumentPilotLamp),
              ),
            )
            .map((lamp) => (lamp.active, lamp.partial))
            .toList();
        expect(compact, hasLength(6));
        expect(compact[4].$1, isTrue);
        await recordLamps('compact-lamps-$palette');
        await tester.tap(open);
        await tester.pump();
        final enlarged = [
          for (var i = 0; i < 6; i++)
            tester.widget<BaseCampInstrumentPilotLamp>(
              find.byKey(ValueKey('base-camp-expanded-lamp-$i')),
            ),
        ];
        expect(enlarged.map((lamp) => (lamp.active, lamp.partial)), [
          for (final i in [0, 1, 3, 4, 5, 2]) compact[i],
        ]);
        await recordLamps('expanded-lamps-$palette');
        await tester.tap(
          find.byKey(const ValueKey('base-camp-shrink-progress')),
        );
        await tester.pump();
      }
    },
  );

  testWidgets(
    'progress expands in place and restores retained map on shrink and back',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: const BaseCampDashboardPage(),
          routes: {
            '/food': (_) => const Scaffold(body: Text('FOOD DESTINATION')),
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final map = find.byType(BaseCampMap);
      final retainedMap = tester.state(map);
      final initialBounds = tester.getRect(map);
      final page = find.byKey(
        const ValueKey('base-camp-terminal-page-progress'),
      );
      final open = find.descendant(
        of: page,
        matching: find.byIcon(Icons.open_in_full),
      );
      final expanded = find.byKey(
        const ValueKey('base-camp-expanded-progress'),
      );

      await tester.tap(open);
      await tester.pump();
      expect(expanded, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('COMMAND TERMINAL'), findsOneWidget);
      expect(map, findsNothing);
      expect(
        tester.state(find.byType(BaseCampMap, skipOffstage: false)),
        same(retainedMap),
      );

      await tester.tap(
        find.byKey(const ValueKey('base-camp-expanded-record-1')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('FOOD DESTINATION'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(expanded, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('base-camp-shrink-progress')));
      await tester.pump();
      expect(expanded, findsNothing);
      expect(tester.state(map), same(retainedMap));
      expect(tester.getRect(map), initialBounds);
      expect(page, findsOneWidget);
      await tester.tap(open);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(expanded, findsNothing);
      expect(page, findsOneWidget);
      expect(tester.state(map), same(retainedMap));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'open progress refreshes formal records and an operation-date change',
    (tester) async {
      final container = AppRepositoryRegistry.container;
      final oldConfirmation = dailyLogConfirmationNotifier.value;
      addTearDown(() => dailyLogConfirmationNotifier.value = oldConfirmation);
      await container.morningBriefs.create(_brief('2026-11-01'));
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 300));
      final page = find.byKey(
        const ValueKey('base-camp-terminal-page-progress'),
      );
      final compactComplete = find.descendant(
        of: page,
        matching: find.text('COMPLETE'),
      );
      expect(compactComplete, findsOneWidget);
      await tester.tap(
        find.descendant(of: page, matching: find.byIcon(Icons.open_in_full)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final paint = find.byKey(const ValueKey('base-camp-expanded-meter'));
      int percentage() =>
          (tester.widget<CustomPaint>(paint).painter! as BaseCampMeterPainter)
              .reading
              .percentage;
      expect(percentage(), 20);
      final before = await container.operationState.requireCurrent();
      final nextDate = before.operationDate.addDays(1);
      await container.operationState.save(
        before.copyWith(operationDate: nextDate),
        expectedRevision: before.revision,
      );
      dailyLogConfirmationNotifier.value =
          DailyLogConfirmationStatus.unconfirmed(
            DateTime.parse(nextDate.value),
          );
      await tester.pump();
      await tester.pump();
      expect(percentage(), 20);
      await tester.pump(const Duration(milliseconds: 200));
      expect(percentage(), 10);
      await tester.pump(const Duration(milliseconds: 200));
      expect(percentage(), 0);
      await container.morningBriefs.create(_brief(nextDate.value));
      notifyFormalRecordChanged(
        operationDate: nextDate.value,
        kind: FormalRecordKind.dailyBrief,
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(percentage(), 20);
      await tester.tap(find.byKey(const ValueKey('base-camp-shrink-progress')));
      await tester.pump();
      expect(compactComplete, findsOneWidget);
    },
  );

  testWidgets('progress preserves the original three-column grid on iPhone', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 300));

    final grid = tester.widget<GridView>(
      find.descendant(
        of: find.byKey(const ValueKey('base-camp-progress-grid')),
        matching: find.byType(GridView),
      ),
    );
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
    expect(delegate.crossAxisSpacing, 6);
    expect(delegate.mainAxisSpacing, 6);
  });

  testWidgets('status compartment contains the clock, monitor and lamps', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.byKey(const ValueKey('base-camp-dot-matrix-clock')),
      findsOneWidget,
    );
    expect(find.text('FINE'), findsOneWidget);
    expect(find.text('CAUTION'), findsOneWidget);
    expect(find.text('DANGER'), findsOneWidget);
  });

  test('dot matrix clock dims every changed character at second rollovers', () {
    const prefix = '11/09 (MON) ';
    expect(
      dotMatrixClockChangedIndexes('${prefix}12:34:08', '${prefix}12:34:09'),
      {prefix.length + 7},
    );
    expect(
      dotMatrixClockChangedIndexes('${prefix}12:34:09', '${prefix}12:34:10'),
      {prefix.length + 6, prefix.length + 7},
    );
    expect(
      dotMatrixClockChangedIndexes('${prefix}12:34:59', '${prefix}12:35:00'),
      {prefix.length + 4, prefix.length + 6, prefix.length + 7},
    );
    expect(
      dotMatrixClockChangedIndexes('${prefix}23:59:59', '${prefix}00:00:00'),
      {
        prefix.length,
        prefix.length + 1,
        prefix.length + 3,
        prefix.length + 4,
        prefix.length + 6,
        prefix.length + 7,
      },
    );
  });

  test('clock formats every weekday with its required three-letter value', () {
    expect(baseCampClockText(DateTime(2026, 11, 9)), contains('(MON)'));
    expect(baseCampClockText(DateTime(2026, 11, 10)), contains('(TUE)'));
    expect(baseCampClockText(DateTime(2026, 11, 11)), contains('(WED)'));
    expect(baseCampClockText(DateTime(2026, 11, 12)), contains('(THU)'));
    expect(baseCampClockText(DateTime(2026, 11, 13)), contains('(FRI)'));
    expect(baseCampClockText(DateTime(2026, 11, 14)), contains('(SAT)'));
    expect(baseCampClockText(DateTime(2026, 11, 15)), contains('(SUN)'));
  });

  testWidgets('progress uses instrument cells instead of progress bars', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BRIEF and DEBRIEF progress cards open their matching tabs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final grid = find.byKey(const ValueKey('base-camp-progress-grid'));
    for (final (label, expectedTab) in [
      ('BRIEF', BriefDebriefTab.dailyBrief),
      ('DEBRIEF', BriefDebriefTab.dailyDebrief),
    ]) {
      final card = find.descendant(of: grid, matching: find.text(label));
      await tester.ensureVisible(card);
      await tester.tap(card);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final page = tester.widget<CommandCenterPage>(
        find.byType(CommandCenterPage),
      );
      expect(page.showBaseCampEntry, isFalse);
      expect(page.initialSection, CommandCenterSection.briefDebrief);
      expect(page.initialBriefDebriefTab, expectedTab);
      expect(
        tester
            .widget<BriefDebriefPage>(find.byType(BriefDebriefPage))
            .initialTab,
        expectedTab,
      );

      await tester.pageBack();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(BaseCampDashboardPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('current formal-record event refreshes the cached snapshot', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 160));
    expect(_progressStatus(tester, 'BRIEF'), 'NO DATA');

    await AppRepositoryRegistry.container.morningBriefs.create(
      _brief('2026-11-01'),
    );
    notifyFormalRecordChanged(
      operationDate: '2026-11-01',
      kind: FormalRecordKind.dailyBrief,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));

    expect(_progressStatus(tester, 'BRIEF'), 'COMPLETE');
    expect(tester.takeException(), isNull);
  });

  testWidgets('other-date event does not invalidate the current snapshot', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 160));
    expect(_progressStatus(tester, 'BRIEF'), 'NO DATA');

    await AppRepositoryRegistry.container.morningBriefs.create(
      _brief('2026-11-01'),
    );
    notifyFormalRecordChanged(
      operationDate: '2026-10-31',
      kind: FormalRecordKind.dailyDebrief,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));

    expect(_progressStatus(tester, 'BRIEF'), 'NO DATA');
    expect(tester.takeException(), isNull);
  });

  testWidgets('pixel readouts preserve required values and Japanese glyphs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const values = <String>[
      'COMPLETE',
      'NO DATA',
      '2098 kcal',
      'NOT CALCULATED',
      '水分 2500 ml',
      '作戦予定を確認',
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: BaseCampScreenEntry(
          screen: BaseCampScreen.dashboard,
          child: Scaffold(
            body: Column(
              children: [
                for (final value in values)
                  SizedBox(
                    width: 140,
                    height: 42,
                    child: BaseCampResponsiveReadout(value: value),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    for (final value in values) {
      final text = tester.widget<Text>(find.text(value));
      expect(text.overflow, TextOverflow.visible);
      expect(text.style?.fontFamily, baseCampPixelFontFamily);
      expect(text.style?.fontWeight, FontWeight.w700);
      expect(text.style?.letterSpacing, -1);
      expect(text.style?.fontSize, greaterThanOrEqualTo(5));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('all four terminal panels keep required text at 320px', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: BaseCampScreenEntry(
          screen: BaseCampScreen.dashboard,
          child: BaseCampDashboardPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));

    expect(find.text('NO DATA'), findsWidgets);
    expect(find.text('NOT RECORDED'), findsNothing);
    for (final text in tester.widgetList<Text>(
      find.byKey(const ValueKey('base-camp-progress-status-text')),
    )) {
      expect(text.overflow, TextOverflow.visible);
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
    }

    await tester.drag(pages, const Offset(-280, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('NOT CALCULATED'), findsWidgets);

    await tester.drag(pages, const Offset(-280, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('NO DATA'), findsWidgets);

    await tester.drag(pages, const Offset(-280, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('COMMANDER INTENT UNAVAILABLE'), findsOneWidget);
    expect(find.text('NO SCHEDULED ITEMS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Japanese schedule titles use 11px and fit one or two lines', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in const [320.0, 375.0, 390.0]) {
      await tester.binding.setSurfaceSize(Size(width, 844));
      for (final title in const ['朝会', '重要な作戦予定を確認して記録内容を最終報告する']) {
        await tester.pumpWidget(
          MaterialApp(
            home: BaseCampScreenEntry(
              screen: BaseCampScreen.dashboard,
              child: Scaffold(
                body: SizedBox(
                  width: 280,
                  child: BaseCampTacticalScheduleRow(
                    number: 1,
                    time: '09:30',
                    title: title,
                    active: true,
                  ),
                ),
              ),
            ),
          ),
        );

        final titleFinder = find.text(title);
        final text = tester.widget<Text>(titleFinder);
        final rowRect = tester.getRect(
          find.byType(BaseCampTacticalScheduleRow),
        );
        final titleRect = tester.getRect(titleFinder);
        expect(text.style?.fontFamily, baseCampJapaneseFontFallback);
        expect(text.style?.fontSize, 11);
        expect(text.style?.fontWeight, FontWeight.w700);
        expect(text.style?.height, 1);
        expect(text.maxLines, 2);
        expect(text.overflow, TextOverflow.visible);
        expect(rowRect.height, 24);
        expect(titleRect.top, greaterThanOrEqualTo(rowRect.top));
        expect(titleRect.bottom, lessThanOrEqualTo(rowRect.bottom));
        if (title.length > 2) expect(titleRect.height, greaterThan(11));
        expect(tester.takeException(), isNull, reason: '$title at $width');
      }
    }
  });

  test('FOOD readout preserves formal partial and completion semantics', () {
    expect(baseCampFoodProgressText(0), 'NO DATA');
    expect(baseCampFoodProgressText(1), '1 / 3');
    expect(baseCampFoodProgressText(2), '2 / 3');
    expect(baseCampFoodProgressText(3), 'COMPLETE');
  });

  test('progress presentation renames only the missing formal state', () {
    expect(baseCampProgressDisplayValue('COMPLETE'), 'COMPLETE');
    expect(baseCampProgressDisplayValue('NOT RECORDED'), 'NO DATA');
    expect(baseCampProgressDisplayValue('INCOMPLETE'), 'INCOMPLETE');
    expect(baseCampProgressDisplayValue('1 / 3'), '1 / 3');
  });

  test('EXERCISE presentation renames only the uncalculated display', () {
    expect(baseCampExerciseDisplayText(null), 'NO DATA');
    expect(baseCampExerciseDisplayText(275.4), '275 kcal');
  });

  testWidgets('STATUS DATA shows NO DATA only in the EXERCISE card', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 120));
    final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));
    await tester.drag(pages, const Offset(-280, 0));
    await tester.pump(const Duration(milliseconds: 300));
    final statusPage = find.byKey(
      const ValueKey('base-camp-terminal-page-morning'),
    );
    final panels = find.descendant(
      of: statusPage,
      matching: find.byKey(const ValueKey('base-camp-instrument-panel')),
    );
    final exercise = panels.at(3);

    expect(
      find.descendant(of: exercise, matching: find.text('NO DATA')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: exercise, matching: find.text('NOT CALCULATED')),
      findsNothing,
    );
    expect(
      find.descendant(of: statusPage, matching: find.text('NOT CALCULATED')),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  for (final width in <double>[320, 375, 390]) {
    testWidgets(
      'progress lamp precedes every fitted status at ${width.toInt()}px',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          const MaterialApp(home: BaseCampDashboardPage()),
        );
        await tester.pump(const Duration(milliseconds: 120));
        final progressPage = find.byKey(
          const ValueKey('base-camp-terminal-page-progress'),
        );
        final panel = find
            .descendant(
              of: progressPage,
              matching: find.byKey(
                const ValueKey('base-camp-instrument-panel'),
              ),
            )
            .first;
        final lineWidth = tester.getSize(panel).width - 8;
        Rect? stableLampRect;
        final fontSizes = <String, double>{};

        for (final formalValue in const [
          'COMPLETE',
          'NOT RECORDED',
          'INCOMPLETE',
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: BaseCampScreenEntry(
                screen: BaseCampScreen.dashboard,
                child: Scaffold(
                  body: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: lineWidth,
                      child: BaseCampProgressStatusLine(
                        formalValue: formalValue,
                        active: formalValue == 'COMPLETE',
                        partial: formalValue == 'INCOMPLETE',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          final lamp = find.byKey(
            const ValueKey('base-camp-progress-status-lamp'),
          );
          final readout = find.byKey(
            const ValueKey('base-camp-progress-status-readout'),
          );
          final text = find.byKey(
            const ValueKey('base-camp-progress-status-text'),
          );
          final lampRect = tester.getRect(lamp);
          final readoutRect = tester.getRect(readout);
          final textRect = tester.getRect(text);
          final textWidget = tester.widget<Text>(text);
          final displayed = baseCampProgressDisplayValue(formalValue);

          stableLampRect ??= lampRect;
          expect(lampRect, stableLampRect, reason: displayed);
          expect(lampRect.size, const Size(12, 12), reason: displayed);
          expect(readoutRect.left - lampRect.right, closeTo(5, .01));
          expect(lampRect.right, lessThan(textRect.left));
          expect(textRect.right, lessThanOrEqualTo(readoutRect.right));
          expect(textWidget.data, displayed);
          expect(textWidget.maxLines, 1);
          expect(textWidget.softWrap, isFalse);
          expect(textWidget.overflow, TextOverflow.visible);
          expect(textWidget.style?.fontFamily, baseCampPixelFontFamily);
          expect(textWidget.style?.fontWeight, FontWeight.w700);
          expect(textWidget.style?.letterSpacing, -1);
          fontSizes[displayed] = textWidget.style!.fontSize!;
          expect(tester.takeException(), isNull, reason: displayed);
        }

        expect(fontSizes['COMPLETE'], width == 320 ? 7.75 : 10);
        expect(fontSizes['NO DATA'], fontSizes['COMPLETE']);
        expect(fontSizes['INCOMPLETE'], switch (width) {
          320 => 6.5,
          375 => 8.25,
          _ => 8.75,
        });
      },
    );
  }

  testWidgets('terminal readouts use fitted Press Start spans on one line', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in <double>[320, 375, 390]) {
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 120));
      final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));
      for (var page = 0; page < 2; page++) {
        await tester.drag(pages, const Offset(-280, 0));
        await tester.pump(const Duration(milliseconds: 300));
      }
      final sustainment = find.byKey(
        const ValueKey('base-camp-terminal-page-sustainment'),
      );
      final panels = find.descendant(
        of: sustainment,
        matching: find.byKey(const ValueKey('base-camp-instrument-panel')),
      );
      final caloriesWidth = tester.getSize(panels.at(0)).width - 8;
      final narrowWidth = tester.getSize(panels.at(2)).width - 8;

      const cases = <(String, bool, BaseCampReadoutProfile)>[
        ('2098 / 2500 kcal', true, BaseCampReadoutProfile.sustainment),
        ('9999.9 / 9999 kcal', true, BaseCampReadoutProfile.sustainment),
        ('500 / 2900 ml', false, BaseCampReadoutProfile.water),
        ('1500 / 2900 ml', false, BaseCampReadoutProfile.water),
        ('9999 / 9999 ml', false, BaseCampReadoutProfile.water),
        ('999.9 / 999 g', false, BaseCampReadoutProfile.sustainment),
        ('12345 steps', false, BaseCampReadoutProfile.sustainment),
        ('COMPLETE', false, BaseCampReadoutProfile.sustainment),
        ('NO DATA', false, BaseCampReadoutProfile.sustainment),
        ('999.9 kg', false, BaseCampReadoutProfile.statusData),
        ('23h 59m', false, BaseCampReadoutProfile.statusData),
        ('9999 kcal', false, BaseCampReadoutProfile.statusData),
        ('NO DATA', false, BaseCampReadoutProfile.statusData),
        ('NOT CALCULATED', false, BaseCampReadoutProfile.statusData),
      ];
      for (final (value, usesCaloriesWidth, profile) in cases) {
        final readoutWidth = usesCaloriesWidth ? caloriesWidth : narrowWidth;
        await tester.pumpWidget(
          MaterialApp(
            home: BaseCampScreenEntry(
              screen: BaseCampScreen.dashboard,
              child: Scaffold(
                body: SizedBox(
                  width: readoutWidth,
                  child: BaseCampResponsiveReadout(
                    value: value,
                    singleLine: true,
                    profile: profile,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final readoutRect = tester.getRect(
          find.byKey(const ValueKey('base-camp-lcd-readout')),
        );
        if (profile == BaseCampReadoutProfile.water) {
          final numericFinder = find.byKey(
            const ValueKey('base-camp-water-numeric-line'),
          );
          final unitFinder = find.byKey(
            const ValueKey('base-camp-water-unit-line'),
          );
          final upperRegionFinder = find.byKey(
            const ValueKey('base-camp-water-upper-region'),
          );
          final lowerRegionFinder = find.byKey(
            const ValueKey('base-camp-water-lower-region'),
          );
          final numeric = tester.widget<Text>(numericFinder);
          final unit = tester.widget<Text>(unitFinder);
          final numericRect = tester.getRect(numericFinder);
          final unitRect = tester.getRect(unitFinder);
          final upperRegionRect = tester.getRect(upperRegionFinder);
          final lowerRegionRect = tester.getRect(lowerRegionFinder);
          final span = numeric.textSpan! as TextSpan;
          final painter = TextPainter(
            text: span,
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.noScaling,
            maxLines: 1,
          )..layout();
          final availableWidth = readoutWidth - 4;
          expect(
            availableWidth,
            closeTo(switch (width) {
              320 => 72.4,
              375 => 90.73333333333333,
              _ => 95.73333333333333,
            }, .001),
          );
          expect(numeric.maxLines, 1, reason: '$value at $width');
          expect(numeric.softWrap, isFalse, reason: '$value at $width');
          expect(numeric.overflow, TextOverflow.visible);
          expect(numeric.style?.fontFamily, baseCampPixelFontFamily);
          expect(numeric.style?.fontWeight, FontWeight.w700);
          expect(numeric.style?.letterSpacing, -1);
          final isShortValue = value.startsWith('500 ');
          final expectedFontSize = width == 320
              ? isShortValue
                    ? 9.5
                    : 8.5
              : 10.0;
          final expectedWidth = width == 320
              ? isShortValue
                    ? 72.0
                    : 71.5
              : isShortValue
              ? 76.0
              : 85.0;
          final expectedNumericInkHeight = width == 320
              ? isShortValue
                    ? 9.0
                    : 8.0
              : 10.0;
          expect(numeric.style?.fontSize, expectedFontSize);
          expect(painter.width, expectedWidth);
          expect(painter.width, lessThanOrEqualTo(availableWidth));
          expect(unit.data, 'ml');
          expect(unit.style?.fontFamily, baseCampPixelFontFamily);
          expect(unit.style?.fontSize, 7);
          expect(unit.style?.letterSpacing, -1);
          expect(unitRect.right, closeTo(readoutRect.right - 2, .01));
          expect(upperRegionRect.height, closeTo(11.4, .01));
          expect(lowerRegionRect.height, closeTo(7.6, .01));
          expect(
            upperRegionRect.height / lowerRegionRect.height,
            closeTo(3 / 2, .01),
          );
          expect(upperRegionRect.bottom, closeTo(lowerRegionRect.top, .01));
          final inkBounds = await tester.runAsync(
            () async => (
              numeric: await _rasterTextInkBounds(span),
              unit: await _rasterTextInkBounds(
                TextSpan(text: unit.data, style: unit.style),
              ),
            ),
          );
          final numericInk = inkBounds!.numeric;
          final unitInk = inkBounds.unit;
          final numericInkTop = numericRect.top + numericInk.top;
          final numericInkBottom = numericRect.top + numericInk.bottom;
          final unitInkTop = unitRect.top + unitInk.top;
          final unitInkBottom = unitRect.top + unitInk.bottom;
          expect(numericInkTop, greaterThanOrEqualTo(upperRegionRect.top));
          expect(numericInkBottom, lessThanOrEqualTo(upperRegionRect.bottom));
          final boundaryExtension = lowerRegionRect.top - unitInkTop;
          expect(boundaryExtension, greaterThanOrEqualTo(0));
          expect(boundaryExtension, lessThanOrEqualTo(.7 + .01));
          expect(unitInkBottom, lessThanOrEqualTo(lowerRegionRect.bottom));
          expect(numericInk.height, expectedNumericInkHeight);
          expect(unitInk.height, 8);
          expect(numericInkTop, greaterThanOrEqualTo(readoutRect.top));
          expect(unitInkBottom, lessThanOrEqualTo(readoutRect.bottom));
          expect(unitInkTop - numericInkBottom, greaterThan(0));
          expect(tester.takeException(), isNull, reason: '$value at $width');
          continue;
        }
        final text = tester.widget<Text>(find.text(value));
        final textRect = tester.getRect(find.text(value));
        expect(text.maxLines, 1, reason: '$value at $width');
        expect(text.softWrap, isFalse, reason: '$value at $width');
        expect(text.overflow, TextOverflow.visible, reason: '$value at $width');
        expect(text.style?.fontFamily, baseCampPixelFontFamily);
        expect(text.style?.fontWeight, FontWeight.w700);
        expect(text.style?.letterSpacing, -1);
        expect(text.style?.fontSize, greaterThanOrEqualTo(5));
        final span = text.textSpan! as TextSpan;
        if (RegExp(r'(kcal|steps|kg|g|h|m)$').hasMatch(value)) {
          final unit = span.children!.whereType<TextSpan>().last;
          expect(
            unit.style?.fontSize,
            text.style!.fontSize! - 2,
            reason: '$value at $width',
          );
        }
        expect(textRect.right, lessThanOrEqualTo(readoutRect.right));
        expect(tester.takeException(), isNull, reason: '$value at $width');
      }
    }
  });

  testWidgets('schedule time LCD keeps approved normal and inverse colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BaseCampScreenEntry(
          screen: BaseCampScreen.dashboard,
          child: Scaffold(
            body: BaseCampTacticalScheduleRow(
              number: 1,
              time: '09:30',
              title: 'SCHEDULE',
              active: true,
            ),
          ),
        ),
      ),
    );

    final timeDisplay = tester.widget<Container>(
      find.byKey(const ValueKey('base-camp-schedule-time-display')),
    );
    final time = tester.widget<Text>(find.text('09:30'));
    expect(timeDisplay.color, const Color(0xff93a485));
    expect(time.style?.color, const Color(0xff273a23));
    expect(baseCampScheduleTimeBackground(true), const Color(0xff142317));
    expect(baseCampScheduleTimeTextColor(false), const Color(0xff273a23));
    expect(baseCampScheduleTimeTextColor(true), const Color(0xffc0dba9));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'instrument panels retain fixed original geometry on mobile widths',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final width in [320.0, 375.0, 390.0, 430.0]) {
        await tester.binding.setSurfaceSize(Size(width, 844));
        await tester.pumpWidget(
          const MaterialApp(home: BaseCampDashboardPage()),
        );
        await tester.pump(const Duration(milliseconds: 120));
        final progress = find.byKey(
          const ValueKey('base-camp-terminal-page-progress'),
        );
        final panels = find.descendant(
          of: progress,
          matching: find.byKey(const ValueKey('base-camp-instrument-panel')),
        );
        final readouts = find.descendant(
          of: progress,
          matching: find.byKey(
            const ValueKey('base-camp-progress-status-readout'),
          ),
        );
        expect(panels, findsNWidgets(6));
        expect(readouts, findsNWidgets(6));
        final panelRects = panels
            .evaluate()
            .map(
              (panel) => tester.getRect(
                find.byElementPredicate((element) => element == panel),
              ),
            )
            .toList(growable: false);
        final heights = panelRects.map((rect) => rect.height).toList();
        expect(
          heights.reduce(math.max) - heights.reduce(math.min),
          lessThan(.01),
        );
        expect(panelRects.first.height, closeTo(53, .01));
        for (final readout in readouts.evaluate()) {
          final readoutRect = tester.getRect(
            find.byElementPredicate((element) => element == readout),
          );
          expect(
            panels
                .evaluate()
                .map((panel) {
                  return tester.getRect(
                    find.byElementPredicate((element) => element == panel),
                  );
                })
                .any(
                  (panelRect) =>
                      panelRect.contains(readoutRect.topLeft) &&
                      panelRect.contains(readoutRect.bottomRight),
                ),
            isTrue,
          );
          expect(readoutRect.height, closeTo(25, .01));
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  test(
    'breathing offset is periodic, vertical-only and stays within range',
    () {
      expect(baseCampBreathingOffset(0), 0);
      expect(baseCampBreathingOffset(600), closeTo(-.5, .0001));
      expect(baseCampBreathingOffset(1200), closeTo(-1, .0001));
      expect(baseCampBreathingOffset(1800), closeTo(-.5, .0001));
      expect(baseCampBreathingOffset(2400), closeTo(0, .0001));
    },
  );

  test(
    'tactical grid shares wall origins with the bounded perspective floor',
    () {
      const panel = Size(128, 100);
      expect(baseCampSoldierGroundY(panel), 78);
      expect(baseCampSoldierWallLinePositions(panel.width), [0, 32, 64, 96]);
      expect(baseCampSoldierWallLinePositions(78), [0, 32, 64]);
      expect(baseCampSoldierFloorLinePositions(panel), [83.5, 90.1, 96.7]);
      for (final expectation in <(double, double)>[
        (-51.2, 0),
        (6.4, 32),
        (64, 64),
        (121.6, 96),
      ]) {
        final endpoint = baseCampSoldierPerspectiveEndpoint(
          panel,
          expectation.$2,
        );
        expect(endpoint.dx, closeTo(expectation.$1, .001));
        expect(endpoint.dy, 100);
      }
    },
  );

  test(
    'rifle frame transform has one stable standing size and foot anchor',
    () {
      final layout = baseCampRifleRegripLayout(const Size(122, 90));
      expect(layout.normalFootY, closeTo(layout.specialFootY, .001));
      expect(
        layout.normalFootY - layout.normalHeadY,
        closeTo(layout.specialFootY - layout.specialHeadY, .15),
      );
      expect(layout.specialHeadY, greaterThanOrEqualTo(0));
      expect(layout.specialFootY, lessThanOrEqualTo(90));
    },
  );

  test('rifle regrip timeline uses every approved frame once in order', () {
    expect(baseCampRifleRegripPreIdleMs, 0);
    expect(baseCampRifleRegripAnimationMs, 1850);
    expect(baseCampRifleRegripPostIdleMs, 0);
    expect(baseCampRifleRegripEventMs, 1850);
    expect(baseCampRifleRegripFrameDurations, [400, 350, 200, 350, 150, 400]);

    expect(baseCampRifleRegripPhase(0), BaseCampRifleRegripPhase.rifleRegrip);
    expect(baseCampRifleRegripFrameIndex(0), 0);
    expect(baseCampRifleRegripFrameIndex(399), 0);
    expect(baseCampRifleRegripFrameIndex(400), 1);
    expect(baseCampRifleRegripFrameIndex(750), 2);
    expect(baseCampRifleRegripFrameIndex(950), 3);
    expect(baseCampRifleRegripFrameIndex(1300), 4);
    expect(baseCampRifleRegripFrameIndex(1450), 5);
    expect(
      baseCampRifleRegripPhase(1849),
      BaseCampRifleRegripPhase.rifleRegrip,
    );
    expect(baseCampRifleRegripPhase(1850), BaseCampRifleRegripPhase.breathing);
  });

  test('rifle regrip random interval is always between 60 and 120 seconds', () {
    expect(baseCampRifleRegripIntervalMs((_) => 0), 60000);
    expect(baseCampRifleRegripIntervalMs((_) => 1), 60001);
    expect(baseCampRifleRegripIntervalMs((_) => 60000), 120000);
    expect(baseCampRifleRegripIntervalAfterEventMs((_) => 0), 62000);
    expect(baseCampRifleRegripIntervalAfterEventMs((_) => 60000), 122000);
  });

  test('custom rifle timing changes only the requested frame boundaries', () {
    const durations = <int>[50, 100, 150, 200, 250, 300];
    expect(baseCampRifleRegripEventDurationMs(durations), 1050);
    expect(baseCampRifleRegripFrameIndex(0, frameDurations: durations), 0);
    expect(baseCampRifleRegripFrameIndex(49, frameDurations: durations), 0);
    expect(baseCampRifleRegripFrameIndex(50, frameDurations: durations), 1);
    expect(baseCampRifleRegripFrameIndex(150, frameDurations: durations), 2);
    expect(baseCampRifleRegripFrameIndex(300, frameDurations: durations), 3);
    expect(baseCampRifleRegripFrameIndex(500, frameDurations: durations), 4);
    expect(baseCampRifleRegripFrameIndex(750, frameDurations: durations), 5);
    expect(
      baseCampRifleRegripPhase(1049, frameDurations: durations),
      BaseCampRifleRegripPhase.rifleRegrip,
    );
    expect(
      baseCampRifleRegripPhase(1050, frameDurations: durations),
      BaseCampRifleRegripPhase.breathing,
    );
  });

  test(
    'all corrected rifle frames are transparent, normalized RGBA assets',
    () async {
      expect(baseCampRifleRegripAssets, hasLength(6));
      final normalMaterial = await _opaqueRgbaMean(
        baseCampBreathingSoldierUpperAsset,
      );
      for (final asset in baseCampRifleRegripAssets) {
        final data = await rootBundle.load(asset);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 512);
        expect(frame.image.height, 512);
        final rgba = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(rgba, isNotNull);
        var top = frame.image.height;
        var bottom = -1;
        final material = await _opaqueRgbaMean(asset);
        for (var y = 0; y < frame.image.height; y++) {
          for (var x = 0; x < frame.image.width; x++) {
            final offset = (y * frame.image.width + x) * 4;
            final alpha = rgba!.getUint8(offset + 3);
            if (alpha == 0) continue;
            top = math.min(top, y);
            bottom = math.max(bottom, y);
          }
        }
        expect(top, 32);
        expect(bottom, 511);
        expect(bottom - top + 1, 480);
        // PNG channel rounding and Flutter's decoder differ by at most 1.5
        // channel values (under 0.6% of the full range).
        expect(material.red, closeTo(normalMaterial.red, 1.5));
        expect(material.green, closeTo(normalMaterial.green, 1.5));
        expect(material.blue, closeTo(normalMaterial.blue, 1.5));
        frame.image.dispose();
        codec.dispose();
      }
    },
  );

  testWidgets('STATUS DATA and SUSTAINMENT retain five nested instruments', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 120));
    final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));
    await tester.drag(pages, const Offset(-320, 0));
    await tester.pump(const Duration(milliseconds: 300));
    for (final pageName in ['morning', 'sustainment']) {
      final page = find.byKey(ValueKey('base-camp-terminal-page-$pageName'));
      final panels = find.descendant(
        of: page,
        matching: find.byKey(const ValueKey('base-camp-instrument-panel')),
      );
      final readouts = find.descendant(
        of: page,
        matching: find.byKey(const ValueKey('base-camp-lcd-readout')),
      );
      expect(panels, findsNWidgets(5));
      expect(readouts, findsNWidgets(5));
      for (final panel in panels.evaluate()) {
        expect(
          tester
              .getRect(find.byElementPredicate((element) => element == panel))
              .bottom,
          // The content viewport ends before the page's 10dp lower padding;
          // keep the complete panel at least 2dp above that boundary.
          lessThanOrEqualTo(tester.getRect(page).bottom - 5.5),
        );
      }
      if (pageName == 'morning') {
        await tester.drag(pages, const Offset(-320, 0));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('instrument geometry remains bounded at accessibility scale', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: const MaterialApp(home: BaseCampDashboardPage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.byKey(const ValueKey('base-camp-instrument-panel')),
      findsNWidgets(6),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact LCDs isolate polarity and retain mobile geometry', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [320.0, 390.0]) {
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(const SizedBox());
      DeviceSettingsController.instance.update(
        DeviceSettingsController.instance.value.copyWith(
          baseCampLcdNegative: false,
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
      await tester.pump(const Duration(milliseconds: 300));
      final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));
      final map = find.byKey(const ValueKey('base-camp-map'));
      final chassis = find.byKey(const ValueKey('base-camp-tactical-terminal'));
      final originalMap = tester.getRect(map);
      final originalChassis = tester.getRect(chassis);
      const counts = {
        'progress': 6,
        'morning': 5,
        'sustainment': 5,
        'command': 2,
      };
      for (final entry in counts.entries) {
        final page = find.byKey(
          ValueKey('base-camp-terminal-page-${entry.key}'),
        );
        Finder within(String key) =>
            find.descendant(of: page, matching: find.byKey(ValueKey(key)));
        final housing = within('base-camp-compact-housing');
        final faces = within('base-camp-compact-lcd-face');
        final grids = within('base-camp-lcd-grain');
        List<Rect> bounds(Finder finder) => [
          for (final element in finder.evaluate())
            tester.getRect(
              find.byElementPredicate((widget) => widget == element),
            ),
        ];
        expect(faces, findsNWidgets(entry.value));
        expect(grids, findsNWidgets(entry.value));
        final cardRects = bounds(faces);
        final gridRects = bounds(grids);
        expect(gridRects, cardRects.map((rect) => rect.deflate(1)).toList());
        for (final negative in [false, true]) {
          expect(
            (tester.widget<DecoratedBox>(housing).decoration as BoxDecoration)
                .color,
            const Color(0xff515a45),
          );
          for (final face in tester.widgetList<DecoratedBox>(faces)) {
            final decoration = face.decoration as BoxDecoration;
            expect(
              decoration.color,
              negative ? const Color(0xff243324) : const Color(0xffb0bc9e),
            );
            expect(
              (decoration.border! as Border).top.color,
              negative ? const Color(0xff35442d) : const Color(0xff78896c),
            );
          }
          expect(bounds(faces), cardRects);
          expect(tester.getRect(map), originalMap);
          expect(tester.getRect(chassis), originalChassis);
          await tester.tap(
            find.byKey(const ValueKey('base-camp-lcd-polarity-switch')),
          );
          await tester.pump();
        }
        if (entry.key != 'command') {
          await tester.drag(pages, Offset(-width + 65, 0));
          await tester.pump(const Duration(milliseconds: 300));
        }
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('terminal polarity updates the LCD immediately', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(
      find.byKey(const ValueKey('base-camp-lcd-polarity-switch')),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('LCD polarity controls command text and page indicators only', (
    tester,
  ) async {
    DeviceSettingsController.instance.update(
      DeviceSettingsController.instance.value.copyWith(
        baseCampLcdNegative: false,
      ),
    );
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(const MaterialApp(home: BaseCampDashboardPage()));
    await tester.pump(const Duration(milliseconds: 160));
    final pages = find.byKey(const ValueKey('base-camp-terminal-pages'));
    final indicators = List<Finder>.generate(
      4,
      (index) => find.byKey(ValueKey('base-camp-page-indicator-$index')),
    );
    expect(tester.getSize(indicators[0]), const Size(20, 5));
    expect(tester.getSize(indicators[1]), const Size(8, 5));
    for (var index = 0; index < 3; index++) {
      await tester.drag(pages, const Offset(-320, 0));
      await tester.pump(const Duration(milliseconds: 300));
    }

    final command = tester.widget<Text>(
      find.byKey(const ValueKey('base-camp-command-intent')),
    );
    expect(command.style?.color, const Color(0xff273a23));
    final selectedBefore = indicators.indexWhere(
      (indicator) =>
          (tester.widget<AnimatedContainer>(indicator).decoration!
                  as BoxDecoration)
              .color ==
          const Color(0xffc7d6a0),
    );
    expect(selectedBefore, greaterThan(0));
    final active = indicators[selectedBefore];
    final inactive = indicators.firstWhere((indicator) => indicator != active);
    expect(tester.getSize(inactive), const Size(8, 5));

    await tester.tap(
      find.byKey(const ValueKey('base-camp-lcd-polarity-switch')),
    );
    await tester.pump();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('base-camp-command-intent')))
          .style
          ?.color,
      const Color(0xffc0dba9),
    );
    expect(
      indicators.indexWhere(
        (indicator) =>
            (tester.widget<AnimatedContainer>(indicator).decoration!
                    as BoxDecoration)
                .color ==
            const Color(0xffc7d6a0),
      ),
      selectedBefore,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ambient waveform preserves the STANDARD label by default', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OperationAmbientAnimation(status: OperationStatus.green),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('operation-ambient-status-label')),
      findsOneWidget,
    );
  });
}

String _progressStatus(WidgetTester tester, String label) {
  final panel = find.ancestor(
    of: find.text(label),
    matching: find.byKey(const ValueKey('base-camp-instrument-panel')),
  );
  return tester
      .widget<Text>(
        find.descendant(
          of: panel,
          matching: find.byKey(
            const ValueKey('base-camp-progress-status-text'),
          ),
        ),
      )
      .data!;
}

MorningBriefRecord _brief(
  String date, {
  MorningBriefOperationStatus status = MorningBriefOperationStatus.green,
}) {
  final timestamp = DateTime.utc(2026, 11, 1);
  return MorningBriefRecord(
    localDate: date,
    requestId: 'request-$date',
    requestDigest:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    responseDigest:
        'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
    generatedAt: timestamp,
    importedAt: timestamp,
    situationAnalysis: 'FORMAL SITUATION',
    operationStatus: status,
    commanderIntent: 'FORMAL INTENT',
    argoComment: 'FORMAL COMMENT',
    strategicResourceDecision: 'FORMAL RESOURCE',
    actions: const [],
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

Future<void> _pumpUntilDiagnostic(
  WidgetTester tester,
  String event, {
  int attempts = 80,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (SystemDiagnostics.instance.copyText().contains(event)) return;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
  }
  fail('Diagnostic event not recorded: $event');
}

class _ControlledRifleAssetBundle extends CachingAssetBundle {
  _ControlledRifleAssetBundle({this.blocker, Set<String>? failingSuffixes})
    : failingSuffixes = failingSuffixes ?? <String>{};

  final Completer<void>? blocker;
  final Set<String> failingSuffixes;

  @override
  Future<ByteData> load(String key) async {
    if (key.contains('/rifle_regrip/')) {
      await blocker?.future;
      if (failingSuffixes.any(key.endsWith)) {
        throw FlutterError('Rejected test asset: $key');
      }
    }
    return rootBundle.load(key);
  }
}

Future<Rect> _rasterTextInkBounds(TextSpan span) async {
  final painter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    maxLines: 1,
  )..layout();
  const inset = 4.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, const Offset(inset, inset));
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    math.max(1, (painter.width + inset * 2).ceil()),
    math.max(1, (painter.height + inset * 2).ceil()),
  );
  picture.dispose();
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  var minX = image.width;
  var minY = image.height;
  var maxX = -1;
  var maxY = -1;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final alpha = rgba!.getUint8((y * image.width + x) * 4 + 3);
      if (alpha < 16) continue;
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x);
      maxY = math.max(maxY, y);
    }
  }
  image.dispose();
  expect(maxX, greaterThanOrEqualTo(minX));
  expect(maxY, greaterThanOrEqualTo(minY));
  return Rect.fromLTRB(
    minX - inset,
    minY - inset,
    maxX + 1 - inset,
    maxY + 1 - inset,
  );
}

Future<({double red, double green, double blue})> _opaqueRgbaMean(
  String asset,
) async {
  final data = await rootBundle.load(asset);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final frame = await codec.getNextFrame();
  final rgba = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  var red = 0;
  var green = 0;
  var blue = 0;
  var count = 0;
  for (var offset = 0; offset < rgba!.lengthInBytes; offset += 4) {
    if (rgba.getUint8(offset + 3) < 16) continue;
    red += rgba.getUint8(offset);
    green += rgba.getUint8(offset + 1);
    blue += rgba.getUint8(offset + 2);
    count++;
  }
  frame.image.dispose();
  codec.dispose();
  return (red: red / count, green: green / count, blue: blue / count);
}

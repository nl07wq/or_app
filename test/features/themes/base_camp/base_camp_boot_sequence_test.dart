import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/font_readiness_service.dart';
import 'package:or_app/core/services/startup_initialization_service.dart';
import 'package:or_app/core/widgets/startup_gate.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_dashboard_page.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../../operation_date/operation_date_test_fixture.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/widgets/boot_sequence.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_sequence.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_console_v3.dart';

const ready = AppInitializationState(
  mode: PersistenceMode.indexedDbReadWrite,
  currentStage: InitializationStage.complete,
);
const pending = AppInitializationState.initializing();
const failed = AppInitializationState(
  mode: PersistenceMode.failed,
  currentStage: InitializationStage.checkingMigrations,
  errorCode: 'FIXTURE',
  errorMessage: 'Failed safely',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await FontReadinessService.instance.ensureReady();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final db = FakeIndexedDbDatabase();
    seedOperationState(db, '2026-12-15');
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(db));
  });
  tearDown(AppRepositoryRegistry.resetForTesting);

  testWidgets(
    'same Navigator, Dashboard and map survive the real measured split',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fixture = _Fixture(pending);
      await tester.pumpWidget(fixture.widget());
      expect(fixture.navigator.currentState, isNull);
      fixture.initialization.value = ready;
      await tester.pump();
      await tester.pump();
      final nav = fixture.navigator.currentState;
      expect(nav, isNotNull);
      final dashboard = tester.state(find.byType(BaseCampDashboardPage));
      final map = tester.state(find.byType(BaseCampMap));
      final terminalBounds = tester.getRect(
        find.byKey(const ValueKey('base-camp-tactical-terminal')),
      );
      final mapBounds = tester.getRect(
        find.byKey(const ValueKey('base-camp-home-map-region')),
      );
      final appBarBounds = tester.getRect(
        find.byKey(const ValueKey('base-camp-dashboard-app-bar')),
      );
      await tester.pump(const Duration(milliseconds: 4000));
      await tester.pump(const Duration(milliseconds: 300));
      final terminal = tester.widget<BaseCampBootTerminal>(
        find.byType(BaseCampBootTerminal),
      );
      final housing = tester.getRect(
        find.byKey(const ValueKey('base-camp-boot-housing')),
      );
      expect(
        terminal.targets!.shells(housing, terminal.frame.value.elapsedMs),
        (terminalBounds, mapBounds),
      );
      expect(terminal.targets!.appBar, appBarBounds);
      expect(terminal.targets!.terminalContent, isNotNull);
      await tester.pump(const Duration(milliseconds: 399));
      expect(fixture.releases, 0);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(fixture.releases, 1);
      expect(find.byType(BaseCampBootTerminal), findsNothing);
      expect(fixture.navigator.currentState, same(nav));
      expect(tester.state(find.byType(BaseCampDashboardPage)), same(dashboard));
      expect(tester.state(find.byType(BaseCampMap)), same(map));
      expect(
        tester.getRect(
          find.byKey(const ValueKey('base-camp-tactical-terminal')),
        ),
        terminalBounds,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('base-camp-home-map-region'))),
        mapBounds,
      );
      expect(
        tester.getRect(
          find.byKey(const ValueKey('base-camp-dashboard-app-bar')),
        ),
        appBarBounds,
      );
      await fixture.dispose(tester);
    },
  );

  testWidgets(
    'fast readiness presents completion at 3600 and releases at 4700ms',
    (tester) async {
      final fixture = _Fixture(ready);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(const Duration(milliseconds: 3599));
      expect(_frame(tester).complete, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      expect(_frame(tester).complete, isTrue);
      await tester.pump(const Duration(milliseconds: 1099));
      expect(fixture.releases, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(fixture.releases, 1);
      expect(fixture.events, [
        BootSequenceEventType.bootStart,
        BootSequenceEventType.systemInitialized,
        BootSequenceEventType.bootComplete,
      ]);
      await fixture.dispose(tester);
    },
  );

  testWidgets(
    'late readiness remains pending, stops animation and acknowledges actual ready',
    (tester) async {
      final fixture = _Fixture(pending);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(const Duration(milliseconds: 4200));
      expect(_frame(tester).complete, isFalse);
      expect(fixture.releases, 0);
      fixture.initialization.value = ready;
      await tester.pump();
      expect(_frame(tester).complete, isTrue);
      await tester.pump(const Duration(milliseconds: 299));
      expect(fixture.releases, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(fixture.releases, 0);
      await tester.pump(const Duration(milliseconds: 700));
      expect(fixture.releases, 1);
      await fixture.dispose(tester);
    },
  );

  for (final elapsed in [
    150,
    350,
    600,
    850,
    1200,
    2100,
    3250,
    3800,
    4050,
    4400,
    4650,
  ]) {
    testWidgets('skip at ${elapsed}ms never changes actual readiness', (
      tester,
    ) async {
      final fixture = _Fixture(elapsed >= 4000 ? ready : pending);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(Duration(milliseconds: elapsed));
      await tester.tap(find.byKey(const ValueKey('base-camp-boot-skip')));
      await tester.pump();
      expect(fixture.releases, 1);
      expect(
        fixture.initialization.value.mode,
        elapsed >= 4000 ? ready.mode : pending.mode,
      );
      expect(fixture.events, [
        BootSequenceEventType.bootStart,
        if (elapsed >= 4000) BootSequenceEventType.systemInitialized,
      ]);
      await fixture.dispose(tester);
    });

    testWidgets('failure at ${elapsed}ms exposes actual recovery', (
      tester,
    ) async {
      final fixture = _Fixture(elapsed >= 4000 ? ready : pending);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(Duration(milliseconds: elapsed));
      fixture.initialization.value = failed;
      await tester.pump();
      expect(find.text('DATA INITIALIZATION FAILED'), findsOneWidget);
      expect(find.byType(BaseCampBootTerminal), findsNothing);
      expect(fixture.releases, 0);
      await fixture.dispose(tester);
    });
  }

  testWidgets(
    'reduced motion and non-write recovery hand off without waiting',
    (tester) async {
      for (final mode in [
        PersistenceMode.indexedDbReadWrite,
        PersistenceMode.maintenance,
        PersistenceMode.legacyReadOnly,
      ]) {
        final fixture = _Fixture(
          AppInitializationState(
            mode: mode,
            currentStage: InitializationStage.complete,
          ),
        );
        await tester.pumpWidget(
          fixture.widget(reduced: mode == PersistenceMode.indexedDbReadWrite),
        );
        expect(fixture.releases, 1);
        await fixture.dispose(tester);
      }
    },
  );

  for (final size in const [
    Size(320, 568),
    Size(390, 844),
    Size(430, 932),
    Size(844, 390),
  ]) {
    testWidgets('fullscreen housing fits at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fixture = _Fixture(pending);
      await tester.pumpWidget(fixture.widget());
      final crt = tester.getRect(
        find.byKey(const ValueKey('base-camp-boot-crt')),
      );
      expect(crt.width, size.width - 52);
      expect((Offset.zero & size).contains(crt.topLeft), isTrue);
      expect((Offset.zero & size).contains(crt.bottomRight), isTrue);
      expect(tester.takeException(), isNull);
      await fixture.dispose(tester);
    });
  }

  testWidgets('background stops ticker and resumes without duplicate release', (
    tester,
  ) async {
    final fixture = _Fixture(ready);
    await tester.pumpWidget(fixture.widget());
    await tester.pump(const Duration(milliseconds: 700));
    final elapsed = _frame(tester).elapsedMs;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10));
    expect(_frame(tester).elapsedMs, elapsed);
    expect(fixture.releases, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 4100));
    expect(fixture.releases, 1);
    await fixture.dispose(tester);
  });
}

BaseCampBootFrame _frame(WidgetTester tester) => tester
    .widget<BaseCampBootTerminal>(find.byType(BaseCampBootTerminal))
    .frame
    .value;

class _Fixture {
  _Fixture(AppInitializationState initial)
    : initialization = AppInitializationController()..value = initial;
  final AppInitializationController initialization;
  final navigator = GlobalKey<NavigatorState>();
  final events = <BootSequenceEventType>[];
  int releases = 0;

  Widget widget({bool reduced = false}) => MaterialApp(
    navigatorKey: navigator,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: StartupGate(
        service: StartupInitializationService(controller: initialization),
        showBootSequence: true,
        bootPresentationBuilder:
            (_, initialization, dashboardContext, release, onEvent) =>
                BaseCampBootSequenceGate(
                  initialization: initialization,
                  dashboardContext: dashboardContext,
                  onPresentationReleased: () {
                    releases++;
                    release();
                  },
                  onEvent: onEvent,
                ),
        onBootEvent: (event) => events.add(event.type),
        child: child!,
      ),
    ),
    home: const BaseCampDashboardPage(),
  );

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    initialization.dispose();
  }
}

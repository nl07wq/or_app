import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/widgets/boot_sequence.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_sequence.dart';
import 'package:or_app/features/themes/base_camp/widgets/base_camp_boot_terminal.dart';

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
  test('matches every clock keyframe and uses linear interpolation', () {
    const keyframes = {
      -1: 0.0,
      0: 0.0,
      150: 0.0,
      300: 0.0,
      400: .04,
      550: .10,
      700: .16,
      825: .355,
      950: .55,
      1250: .75,
      1550: .95,
      1700: 1.075,
      1850: 1.20,
      2500: 2.05,
      3250: 3.05,
      3550: 3.40,
      4000: 4.0,
      9000: 4.0,
    };
    for (final entry in keyframes.entries) {
      expect(baseCampBootClock(entry.key), closeTo(entry.value, 1e-12));
    }
  });

  test(
    'three logs, real readiness thresholds, five moving blocks, all 24 on completion',
    () {
      expect(const BaseCampBootFrame(1849).logPrefix(0), '');
      expect(const BaseCampBootFrame(1850).logPrefix(0), '> P');
      expect(const BaseCampBootFrame(2499).logPrefix(0), '> POWER ON');
      expect(
        const BaseCampBootFrame(2500, databaseReady: true).checkReady(0),
        isFalse,
      );
      expect(const BaseCampBootFrame(3250).checkReady(0), isFalse);
      expect(
        const BaseCampBootFrame(3250, databaseReady: true).checkReady(0),
        isTrue,
      );
      expect(
        const BaseCampBootFrame(3250, statusReady: true).checkReady(1),
        isTrue,
      );
      expect(
        const BaseCampBootFrame(3250, systemReady: true).checkReady(2),
        isTrue,
      );
      final indexes = List.generate(24, (i) => i);
      final packet = indexes
          .where(const BaseCampBootFrame(3100).blockOn)
          .toList();
      expect(packet, hasLength(5));
      expect(
        indexes.where(const BaseCampBootFrame(3250).blockOn),
        isNot(packet),
      );
      expect(const BaseCampBootFrame(3550).complete, isFalse);
      expect(
        indexes.where(const BaseCampBootFrame(4000).blockOn),
        hasLength(5),
      );
      expect(const BaseCampBootFrame(3550, systemReady: true).complete, isTrue);
      expect(
        indexes.every(const BaseCampBootFrame(4000, systemReady: true).blockOn),
        isTrue,
      );
    },
  );

  testWidgets(
    'fast readiness presents completion at 3550 and releases at 4000ms',
    (tester) async {
      final fixture = _Fixture(ready);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(const Duration(milliseconds: 3549));
      expect(_frame(tester).complete, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      expect(_frame(tester).complete, isTrue);
      await tester.pump(const Duration(milliseconds: 449));
      expect(fixture.releases, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(fixture.releases, 1);
      expect(fixture.events, [
        BootSequenceEventType.bootStart,
        BootSequenceEventType.systemInitialized,
        BootSequenceEventType.bootComplete,
      ]);
      expect(tester.binding.transientCallbackCount, 0);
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
      expect(_frame(tester).checkReady(2), isFalse);
      expect(fixture.releases, 0);
      expect(tester.binding.transientCallbackCount, 0);
      fixture.initialization.value = ready;
      await tester.pump();
      expect(_frame(tester).complete, isTrue);
      await tester.pump(const Duration(milliseconds: 299));
      expect(fixture.releases, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(fixture.releases, 1);
      await fixture.dispose(tester);
    },
  );

  for (final elapsed in [150, 400, 825, 1250, 1700, 2100, 3250, 3800]) {
    testWidgets('skip at ${elapsed}ms never changes actual readiness', (
      tester,
    ) async {
      final fixture = _Fixture(pending);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(Duration(milliseconds: elapsed));
      await tester.tap(find.byKey(const ValueKey('base-camp-boot-skip')));
      await tester.pump();
      expect(fixture.releases, 1);
      expect(fixture.initialization.value.mode, PersistenceMode.initializing);
      expect(fixture.events, [BootSequenceEventType.bootStart]);
      expect(tester.binding.transientCallbackCount, 0);
      await fixture.dispose(tester);
    });

    testWidgets('failure at ${elapsed}ms exposes actual recovery', (
      tester,
    ) async {
      final fixture = _Fixture(pending);
      await tester.pumpWidget(fixture.widget());
      await tester.pump(Duration(milliseconds: elapsed));
      fixture.initialization.value = failed;
      await tester.pump();
      expect(find.byKey(const ValueKey('startup-fallback')), findsOneWidget);
      expect(find.byType(BaseCampBootTerminal), findsNothing);
      expect(fixture.releases, 0);
      expect(tester.binding.transientCallbackCount, 0);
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
        expect(tester.binding.transientCallbackCount, 0);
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
    testWidgets('reference housing fits and preserves CRT aspect at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fixture = _Fixture(pending);
      await tester.pumpWidget(fixture.widget());
      final crt = tester.getRect(
        find.byKey(const ValueKey('base-camp-boot-crt')),
      );
      expect(crt.width / crt.height, closeTo(356 / 363, 1e-8));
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
    await tester.pump(const Duration(seconds: 4));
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
    : initialization = ValueNotifier(initial);
  final ValueNotifier<AppInitializationState> initialization;
  final events = <BootSequenceEventType>[];
  int releases = 0;

  Widget widget({bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: BaseCampBootSequenceGate(
        initialization: initialization,
        fallbackBuilder: (_) =>
            const SizedBox(key: ValueKey('startup-fallback')),
        onPresentationReleased: () => releases++,
        onEvent: (event) => events.add(event.type),
      ),
    ),
  );

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    initialization.dispose();
  }
}

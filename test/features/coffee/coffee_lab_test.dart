import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/coffee/coffee_controller.dart';
import 'package:or_app/features/coffee/coffee_lab.dart';
import 'package:or_app/features/coffee/coffee_model.dart';
import 'package:or_app/features/coffee/coffee_platform.dart';
import 'package:or_app/features/coffee/coffee_repository.dart';
import 'package:or_app/features/import_export/models/backup_package.dart';
import 'package:or_app/features/import_export/services/backup_export_service.dart';
import 'package:or_app/features/import_export/services/backup_import_service.dart';
import 'package:or_app/features/import_export/services/backup_v14_transform.dart';
import 'package:or_app/features/operation_date/models/operation_local_date.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

const date = '2026-11-01';
final stamp = DateTime.utc(2026, 11, 1, 10);
CoffeeJson bean({double? stock}) => {
  'id': 'bean-a',
  'name': '豆の試験 / Ethiopia',
  'bag': 0,
  'archived': false,
  'stock': stock,
};
CoffeeBrew brew({
  bool ice = false,
  String strength = 'NORMAL',
  double grams = 20,
  double ratio = 15,
  double? stock,
}) => CoffeeBrew.read({
  'bean': bean(stock: stock),
  'recipe': CoffeeRecipe.example(ice).json,
  'strength': strength,
  'grams': grams,
  'ratio': ratio,
  'temperature': 94,
  'grind': '4.5',
  'fraction': .4,
});

class _Instrument extends CoffeePlatform {
  final alarms = <List<int>>[];
  final wake = <bool>[];
  @override
  Future<bool> unlock() async => true;
  @override
  bool play(List<int> pattern, double gain) {
    alarms.add(pattern);
    return true;
  }

  @override
  Future<void> keepAwake(bool enabled) async {
    wake.add(enabled);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(AppRepositoryRegistry.resetForTesting);

  test('six preset totals and cumulative rounding conserve usable water', () {
    for (final (ice, ratio, hot, cold) in [
      (false, 17.0, 340, 0),
      (false, 15.0, 300, 0),
      (false, 13.0, 260, 0),
      (true, 17.0, 204, 136),
      (true, 15.0, 180, 120),
      (true, 13.0, 156, 104),
    ]) {
      final b = brew(ice: ice, ratio: ratio);
      expect((b.hot, b.ice), (hot, cold));
      expect(b.targets.last, hot);
    }
    expect(brew().targets, [60, 135, 210, 300]);
    expect(brew(ice: true).targets, [36, 81, 126, 180]);
    final b = brew(ice: true, grams: 19.35, ratio: 16.7);
    expect(b.total, 323);
    expect(b.targets.last, b.hot);
    expect(
      List.generate(
        4,
        (i) => b.stage(b.recipe.stages[i].start).add,
      ).reduce((a, b) => a + b),
      b.hot,
    );
    expect(b.stage(195).name, 'TARGET REACHED');
    expect(
      () => CoffeeBrew.read({...b.json, 'fraction': 1.0}),
      throwsFormatException,
    );
    expect(
      () => CoffeeRecipe.read({...b.recipe.json, 'draw': 1}),
      throwsFormatException,
    );
    final stages = coffeeRows(b.recipe.json['stages']);
    stages[0]['percent'] = 21;
    expect(
      () => CoffeeRecipe.read({...b.recipe.json, 'stages': stages}),
      throwsFormatException,
    );
  });

  test(
    'atomic record retries and stock decrement leave immutable history',
    () async {
      final db = FakeIndexedDbDatabase();
      final repository = CoffeeRepository(db);
      final b = brew(stock: 200);
      final s = CoffeeSession(
        'test-brew',
        b,
        CoffeePhase.stopped,
        1000,
        5000,
        20000,
        20000,
        {'start'},
        operationDate: date,
      );
      await repository.change((data) => data['session'] = s.json);
      await repository.change(
        (data) =>
            CoffeeRepository.saveBrew(data, s, {'usage': 20.0, 'water': null}),
      );
      await repository.change(
        (data) =>
            CoffeeRepository.saveBrew(data, s, {'usage': 20.0, 'water': null}),
      );
      await repository.change((data) {
        final beans = coffeeRows(data['beans']);
        beans.single['name'] = 'Renamed';
        beans.single['archived'] = true;
        data['beans'] = beans;
      });
      final state = await repository.load();
      expect(coffeeRows(state['beans']).single['stock'], 180);
      expect(coffeeRows(state['logs']), hasLength(1));
      final history = CoffeeSession.read(
        coffeeMap(coffeeRows(state['logs']).single['session']),
      );
      expect(history.brew.bean['name'], b.bean['name']);
      expect(history.elapsed(999999), 14000);
      expect(await db.findAll(IndexedDbStoreNames.foodRecords), isEmpty);
    },
  );

  test('failed save leaves stopped session and tracked stock intact', () async {
    final db = FakeIndexedDbDatabase();
    final repository = CoffeeRepository(db);
    final s = CoffeeSession(
      'brew',
      brew(stock: 5),
      CoffeePhase.stopped,
      1000,
      0,
      2000,
      2000,
      {},
      operationDate: date,
    );
    await repository.change((data) => data['session'] = s.json);
    await expectLater(
      repository.change(
        (data) => CoffeeRepository.saveBrew(data, s, {'usage': 20.0}),
      ),
      throwsStateError,
    );
    expect(coffeeMap((await repository.load())['session'])['id'], s.id);
    expect(coffeeRows((await repository.load())['logs']), isEmpty);
  });

  testWidgets(
    'cold restart skips expired alarms and retains timestamp elapsed',
    (tester) async {
      final db = FakeIndexedDbDatabase();
      final repository = CoffeeRepository(db);
      final platform = _Instrument();
      var now = stamp;
      final a = CoffeeController(
        repository,
        clock: () => now,
        platform: platform,
      );
      await a.load();
      expect(await a.start(brew()), isTrue);
      expect(platform.alarms, [
        const [120],
      ]);
      a.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 80));
      a.dispose();
      final b = CoffeeController(
        repository,
        clock: () => now,
        platform: platform,
      );
      await b.load();
      expect(b.elapsed, 80000);
      expect(b.session!.events, containsAll(['start', 'stage-1', 'stage-2']));
      expect(platform.alarms, hasLength(1));
      expect(await b.pause(), isTrue);
      now = now.add(const Duration(seconds: 12));
      expect(b.elapsed, 80000);
      expect(await b.resume(), isTrue);
      expect(b.elapsed, 80000);
      expect(b.session!.pauses, 12000);
      expect(platform.wake, contains(true));
      await b.discard();
      expect(platform.wake.last, isFalse);
      b.dispose();
    },
  );

  testWidgets('timer is theme independent on short mobile viewport', (
    tester,
  ) async {
    final controller = CoffeeController(
      CoffeeRepository(FakeIndexedDbDatabase()),
    );
    await controller.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: CoffeeTimerPage(
            controller: controller,
            pending: brew(ice: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('36 g'), findsNWidgets(2));
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        isNull,
      );
      expect(
        Theme.of(tester.element(find.text('BLOOM'))).scaffoldBackgroundColor,
        const Color(0xff211713),
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  test(
    'backup roundtrip keeps Coffee snapshot and formal stores separate',
    () async {
      final db = FakeIndexedDbDatabase();
      final container = AppRepositoryContainer.indexedDb(db);
      await container.operationState.createInitial(
        OperationLocalDate.parse(date),
      );
      final source = CoffeeRepository(db);
      final s = CoffeeSession(
        'draft',
        brew(),
        CoffeePhase.paused,
        1000,
        0,
        2000,
        2000,
        {'start'},
      );
      await source.change((data) => data['session'] = s.json);
      final bundle = await BackupExportService(
        database: db,
        controller: AppInitializationController()..markReady(),
        clock: () => stamp,
      ).createCurrentBundle();
      final hydrated = BackupV14Transform.hydratePackage(
        bundle.normal,
        bundle.audit,
      );
      final target = FakeIndexedDbDatabase();
      final importer = BackupImportService(
        database: target,
        controller: AppInitializationController()..markReady(),
        restore: () async {},
      );
      final result = await importer.execute(
        await importer.dryRun(hydrated, BackupImportMode.replaceAll),
      );
      expect(result.success, isTrue, reason: result.toString());
      expect((await CoffeeRepository(target).load())['session'], s.json);
      expect(await target.findAll(IndexedDbStoreNames.foodRecords), isEmpty);
    },
  );
  test(
    'older schema restore preserves Coffee data that it cannot describe',
    () async {
      final oldSource = FakeIndexedDbDatabase();
      await AppRepositoryContainer.indexedDb(
        oldSource,
      ).operationState.createInitial(OperationLocalDate.parse(date));
      final bundle = await BackupExportService(
        database: oldSource,
        controller: AppInitializationController()..markReady(),
        clock: () => stamp,
      ).createV14Bundle();
      final hydrated = BackupV14Transform.hydratePackage(
        bundle.normal,
        bundle.audit,
      );
      expect(
        hydrated.includedSections,
        isNot(contains(BackupSections.coffeeLab)),
      );
      final target = FakeIndexedDbDatabase();
      final coffee = CoffeeRepository(target);
      await coffee.change((data) => data['beans'] = [bean()]);
      final importer = BackupImportService(
        database: target,
        controller: AppInitializationController()..markReady(),
        restore: () async {},
      );
      expect(
        (await importer.execute(
          await importer.dryRun(hydrated, BackupImportMode.replaceAll),
        )).success,
        isTrue,
      );
      expect(coffeeRows((await coffee.load())['beans']).single['id'], 'bean-a');
    },
  );

  testWidgets(
    'explicit consumed coffee is the only WATER write and is idempotent',
    (tester) async {
      final db = FakeIndexedDbDatabase();
      final container = AppRepositoryContainer.indexedDb(db);
      await container.operationState.createInitial(
        OperationLocalDate.parse(date),
      );
      AppRepositoryRegistry.beginStartup(
        controller: AppInitializationController()..markReady(),
      );
      AppRepositoryRegistry.install(container);
      final repo = CoffeeRepository(db);
      final stopped = CoffeeSession(
        'review',
        brew(),
        CoffeePhase.stopped,
        1000,
        0,
        2000,
        2000,
        {'start'},
        operationDate: date,
      );
      await repo.change((state) => state['session'] = stopped.json);
      final c = CoffeeController(repo);
      await c.load();
      await c.save({'water': 300.0, 'yield': null});
      expect(await container.food.findAll(), isEmpty);
      expect(await c.logWater('review', 120), isTrue, reason: c.error);
      expect(await c.logWater('review', 120), isFalse);
      final water = (await container.food.findAll()).single;
      expect(water.waterMl, 120);
      expect(water.date, date);
      c.dispose();
    },
  );

  test('alarm precedence and patterns preserve actual events', () {
    final b = brew();
    final events = CoffeeController.alarmEvents(b, 5);
    expect(events.where((e) => e.at == 75000).single.pattern, [
      120,
      120,
      -150,
      120,
      120,
    ]);
    expect(events.where((e) => e.id == 'draw').single.pattern, [500]);
    expect(events.where((e) => e.id == 'finish').single.pattern, [
      120,
      120,
      120,
      -150,
      120,
      120,
      120,
    ]);
    expect(events.any((e) => e.at == 0), isFalse);
    expect(
      CoffeeController.alarmEvents(b, 0).any((e) => e.priority == 0),
      isFalse,
    );
  });
}

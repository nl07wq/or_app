import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/widgets/operation_app_bar.dart';
import 'package:or_app/data/indexed_db/indexed_db_store_names.dart';
import 'package:or_app/features/coffee/coffee_controller.dart';
import 'package:or_app/features/coffee/coffee_art.dart';
import 'package:or_app/features/coffee/coffee_completion.dart';
import 'package:or_app/features/coffee/coffee_lab.dart';
import 'package:or_app/features/coffee/coffee_stage_art.dart';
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
Future<void> captureCoffeeView(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('coffee-evidence')),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('build/coffee_lab_evidence')
      ..createSync(recursive: true);
    await File(
      '${directory.path}/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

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
  final frequencies = <int>[];
  int cancellations = 0;
  @override
  Future<bool> unlock() async => true;
  @override
  Future<bool> reactivate() async => false;
  @override
  bool play(
    List<int> pattern,
    double gain, {
    int hz = 2000,
    int gap = 100,
    int? confirmationFrom,
  }) {
    alarms.add(pattern);
    frequencies.add(hz);
    return true;
  }

  @override
  void stop() => cancellations++;

  @override
  Future<void> keepAwake(bool enabled) async {
    wake.add(enabled);
  }
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('review prefill remains editable at ${width.toInt()}px', (
      tester,
    ) async {
      final repository = CoffeeRepository(FakeIndexedDbDatabase());
      CoffeeSession stopped(String id, int end) => CoffeeSession(
        id,
        brew(),
        CoffeePhase.stopped,
        1000,
        0,
        end,
        end,
        {},
        operationDate: date,
      );
      final previous = stopped('previous', 2000);
      final current = stopped('current', 3000);
      await repository.change((state) {
        state['logs'] = [
          {
            'id': previous.id,
            'session': previous.json,
            'review': {'Acidity': 4},
          },
        ];
        state['session'] = current.json;
      });
      final c = CoffeeController(repository);
      await c.load();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('coffee-evidence'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: CoffeeTimerPage(controller: c),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('前回評価を反映'), findsOneWidget);
      await captureCoffeeView(tester, 'review-prefill-${width.toInt()}');
      final acidity = find
          .ancestor(of: find.text('酸味'), matching: find.byType(Semantics))
          .first;
      final two = find.descendant(of: acidity, matching: find.text('2')).first;
      await tester.ensureVisible(two);
      await tester.tap(two);
      await tester.pump();
      expect(c.reviewDraft(current)['Acidity'], 2);
      await tester.ensureVisible(find.text('評価をクリア'));
      await tester.tap(find.text('評価をクリア'));
      await tester.pump();
      expect(c.reviewDraft(current)['Acidity'], isNull);
      expect(find.text('前回評価を反映'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
  test(
    'taste prefill matches complete snapshots and persists edited draft',
    () async {
      final repository = CoffeeRepository(FakeIndexedDbDatabase());
      final b = brew();
      CoffeeSession stopped(String id, CoffeeBrew value, int end) =>
          CoffeeSession(
            id,
            value,
            CoffeePhase.stopped,
            1000,
            0,
            end,
            end,
            {},
            operationDate: date,
          );
      final previous = stopped('previous', b, 2000);
      final current = stopped('current', b, 3000);
      await repository.change((state) {
        state['logs'] = [
          {
            'id': previous.id,
            'session': previous.json,
            'review': {
              'Acidity': 4,
              'Body': null,
              'water': 250,
              'notes': 'old',
            },
          },
        ];
        state['session'] = current.json;
      });
      final c = CoffeeController(repository);
      await c.load();
      final draft = c.reviewDraft(current);
      expect(draft['Acidity'], 4);
      expect(draft['Body'], isNull);
      expect(draft['water'], isNull);
      expect(draft['notes'], isNull);
      expect(
        coffeeMap(coffeeMap(draft['tasteOrigins'])['Acidity'])['recordId'],
        'previous',
      );
      draft['Acidity'] = 2;
      draft['tasteOrigins'] = {
        'Acidity': {'type': 'manual'},
      };
      c.updateReviewDraft(current, draft);
      expect(c.reviewDraft(current)['Acidity'], 2);
      expect(await c.save(draft), isTrue, reason: c.error);
      final saved = coffeeRows((await repository.load())['logs']).last;
      expect(coffeeMap(saved['review'])['Acidity'], 2);
      expect(coffeeMap(coffeeMap(saved['review'])['tasteOrigins'])['Acidity'], {
        'type': 'manual',
      });
      c.dispose();
      expect(b.matchesTasteConditions(brew(grams: 21)), isFalse);
      expect(b.matchesTasteConditions(brew(ratio: 16)), isFalse);
      expect(b.matchesTasteConditions(brew(ice: true)), isFalse);
      expect(b.matchesTasteConditions(brew(strength: 'LIGHT')), isFalse);
      final different = [
        {'grind': '23'},
        {'temperature': 95},
        {
          'bean': {...b.bean, 'id': 'other'},
        },
        {
          'recipe': {...b.recipe.json, 'id': 'other'},
        },
        {
          'recipe': {...b.recipe.json, 'finish': 160},
        },
        {
          'recipe': {
            ...b.recipe.json,
            'stages': [
              {...b.recipe.stages.first.json, 'end': 29},
              ...b.recipe.stages.skip(1).map((s) => s.json),
            ],
          },
        },
      ];
      for (final change in different) {
        expect(
          b.matchesTasteConditions(CoffeeBrew.read({...b.json, ...change})),
          isFalse,
        );
      }
    },
  );
  setUpAll(() async {
    final loader = FontLoader('MPlus1Code')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            await File('assets/fonts/MPLUS1Code-wght.ttf').readAsBytes(),
          ),
        ),
      );
    await loader.load();
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(AppRepositoryRegistry.resetForTesting);

  testWidgets(
    'completion intro reaches its final state and hidden motion stops',
    (tester) async {
      var visible = true;
      late StateSetter changeVisibility;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              changeVisibility = setState;
              return TickerMode(
                enabled: visible,
                child: Scaffold(
                  body: ListView(
                    children: [CoffeeCompletion(seconds: 180, onReview: () {})],
                  ),
                ),
              );
            },
          ),
        ),
      );
      double opacity(String label) {
        return tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.text(label),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity;
      }

      await tester.pump();
      expect(opacity('BREW COMPLETE'), 0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(opacity('BREW COMPLETE'), closeTo(0, .01));
      await tester.pump(const Duration(milliseconds: 350));
      expect(opacity('BREW COMPLETE'), 1);
      await tester.pump(const Duration(milliseconds: 500));
      expect(opacity('抽出完了'), 1);
      changeVisibility(() => visible = false);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'cold recovery at an expired target persists exact elapsed without alarms',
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
      final platform = _Instrument();
      var now = stamp;
      final initial = CoffeeController(
        repo,
        clock: () => now,
        platform: platform,
      );
      await initial.load();
      await initial.start(brew(stock: 100));
      await initial.pause();
      now = now.add(const Duration(seconds: 20));
      await initial.resume();
      initial.didChangeAppLifecycleState(AppLifecycleState.paused);
      initial.dispose();
      now = now.add(const Duration(seconds: 200));
      final recovered = CoffeeController(
        repo,
        clock: () => now,
        platform: platform,
      );
      await recovered.load();
      expect(recovered.session!.phase, CoffeePhase.stopped);
      expect(recovered.elapsed, 150000);
      expect(recovered.session!.pauses, 20000);
      expect(platform.alarms, hasLength(1));
      expect(recovered.logs, isEmpty);
      recovered.dispose();
    },
  );

  testWidgets('reduced motion completion stays static with reachable review', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: ListView(
              children: [
                CoffeeCompletion(seconds: 180, onReview: () => opened = true),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('抽出完了'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.tap(find.text('抽出レビューへ'));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('terminal boundary persists once and recovers without replay', (
    tester,
  ) async {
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
    final instrument = _Instrument();
    var now = stamp;
    var monotonic = 0;
    final c = CoffeeController(
      repo,
      clock: () => now,
      monotonicMilliseconds: () => monotonic,
      platform: instrument,
    );
    await c.load();
    final config = CoffeeBrew.read({
      ...brew().json,
      'recipe': {...brew().recipe.json, 'finish': 180},
    });
    await c.start(config);
    now = stamp.add(const Duration(seconds: 180));
    monotonic = 180000;
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(c.session!.phase, CoffeePhase.stopped);
    expect(c.elapsed, 180000);
    final id = c.session!.id;
    expect(c.session!.events, contains('$id/completed'));
    expect(instrument.alarms, hasLength(2));
    expect(instrument.wake.last, isFalse);
    expect(c.logs, isEmpty);
    c.dispose();
    now = now.add(const Duration(seconds: 50));
    final recovered = CoffeeController(
      repo,
      clock: () => now,
      platform: instrument,
    );
    await recovered.load();
    expect(recovered.session!.id, id);
    expect(recovered.elapsed, 180000);
    expect(instrument.alarms, hasLength(2));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: CoffeeTimerPage(controller: recovered)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.ensureVisible(find.text('抽出レビューへ'));
    await tester.tap(find.text('抽出レビューへ'));
    await tester.pump();
    expect(find.text('BREW REVIEW'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    recovered.dispose();
  });

  testWidgets('brewing station shows real bean metadata and preferred target', (
    tester,
  ) async {
    final c = CoffeeController(
      CoffeeRepository(FakeIndexedDbDatabase()),
      clock: () => stamp,
    );
    await c.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: CoffeeLabPage(controller: c)));
    expect(find.text('NO BEAN SELECTED'), findsOneWidget);
    expect(find.text('02:30'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is HandDripStationArt,
      ),
      findsOneWidget,
    );
    final recipe = {
      ...CoffeeRecipe.example(false).json,
      'id': 'custom',
      'finish': 180,
    };
    await c.change((row) {
      row['recipes'] = [recipe];
      row['beans'] = [
        {...bean(stock: 0), 'opening': '2026-11-01', 'hotRecipe': 'custom'},
      ];
      row['selected'] = 'bean-a';
    });
    await tester.pump();
    expect(find.text('0 g'), findsOneWidget);
    expect(find.text('開封から 0 日'), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
    'shelf lays out seven active beans and separates archived beans',
    (tester) async {
      final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
      await c.load();
      await c.change((row) {
        row['beans'] = [
          for (var i = 0; i < 7; i++)
            {...bean(), 'id': 'bean-$i', 'name': '長い豆の名前 $i', 'bag': i % 3},
          {...bean(), 'id': 'archived', 'name': '保管確認', 'archived': true},
        ];
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: CoffeeLabPage(controller: c)));
      final shelf = find.text('BEAN SHELF').hitTestable();
      await tester.scrollUntilVisible(shelf, 240);
      await tester.tap(shelf);
      await tester.pumpAndSettle();
      expect(find.text('07'), findsOneWidget);
      final before = tester.getRect(find.text('長い豆の名前 0'));
      expect(tester.getRect(find.text('長い豆の名前 1')).top, before.top);
      expect(tester.getRect(find.text('長い豆の名前 2')).top, before.top);
      expect(
        tester.getRect(find.text('長い豆の名前 3')).top,
        greaterThan(before.bottom),
      );
      final archive = find.text('保管済みの豆  1').hitTestable();
      await tester.scrollUntilVisible(archive, 180);
      await tester.tap(archive);
      await tester.pumpAndSettle();
      expect(find.text('保管確認'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'latest taste panel selects the newest rated record and opens its detail',
    (tester) async {
      final repository = CoffeeRepository(FakeIndexedDbDatabase());
      final c = CoffeeController(repository);
      await c.load();
      final entries = [
        (
          id: 'rated',
          day: '2026-11-01',
          start: 1000,
          review: {'Acidity': 4, coffeeTaste[6]: 3},
        ),
        (
          id: 'unrated',
          day: '2026-11-02',
          start: 3000,
          review: <String, Object?>{},
        ),
      ];
      await c.change((row) {
        row['beans'] = [bean()];
        row['logs'] = [
          for (final entry in entries)
            {
              'id': entry.id,
              'session': CoffeeSession(
                entry.id,
                brew(),
                CoffeePhase.stopped,
                entry.start,
                0,
                entry.start + 1000,
                entry.start + 1000,
                {},
                operationDate: entry.day,
              ).json,
              'review': entry.review,
            },
        ];
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 768);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('coffee-evidence'),
          child: MaterialApp(home: CoffeeLabPage(controller: c)),
        ),
      );
      final log = find.text('BREW LOG').hitTestable();
      await tester.scrollUntilVisible(log, 250);
      await tester.tap(log);
      await tester.pumpAndSettle();
      final summary = find.text('LATEST TASTE EVALUATION');
      expect(summary, findsOneWidget);
      expect(find.text('2026-11-01 · ${bean()['name']}'), findsOneWidget);
      expect(find.text('雑味は数値が高いほど強い'), findsOneWidget);
      await tester.tap(summary);
      await tester.pumpAndSettle();
      expect(find.text('BREW RECORD'), findsOneWidget);
      expect(find.text('酸味'), findsWidgets);
      await captureCoffeeView(tester, 'record-390');
      final actions = find.text('この抽出条件で淹れる').hitTestable();
      await tester.scrollUntilVisible(
        actions,
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await captureCoffeeView(tester, 'record-actions-390');
      await tester.tap(actions);
      await tester.pumpAndSettle();
      expect(find.text('BREW SETTINGS'), findsOneWidget);
      await captureCoffeeView(tester, 'settings-390');
      final editRecipe = find.text('レシピ編集').hitTestable();
      await tester.scrollUntilVisible(
        editRecipe,
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(editRecipe);
      await tester.pumpAndSettle();
      expect(find.text('BREW RECIPE EDITOR'), findsOneWidget);
      await captureCoffeeView(tester, 'recipe-390');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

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

  test(
    'bean deletion clears selection but preserves historical snapshot',
    () async {
      final db = FakeIndexedDbDatabase();
      final repository = CoffeeRepository(db);
      final s = CoffeeSession(
        'delete-history',
        brew(stock: 100),
        CoffeePhase.stopped,
        1000,
        0,
        2000,
        2000,
        {},
        operationDate: date,
      );
      await repository.change((state) {
        state['beans'] = [bean(stock: 100)];
        state['selected'] = 'bean-a';
        state['session'] = s.json;
      });
      await repository.change(
        (state) => CoffeeRepository.saveBrew(state, s, {'taste': 'balanced'}),
      );
      await repository.change(
        (state) => CoffeeRepository.deleteBean(state, 'bean-a'),
      );
      final state = await repository.load();
      expect(coffeeRows(state['beans']), isEmpty);
      expect(state['selected'], isNull);
      expect(coffeeRows(state['logs']), hasLength(1));
      expect(
        CoffeeSession.read(
          coffeeMap(coffeeRows(state['logs']).single['session']),
        ).brew.bean['id'],
        'bean-a',
      );
    },
  );

  test(
    'bean deletion is blocked while an active session references it',
    () async {
      final db = FakeIndexedDbDatabase();
      final repository = CoffeeRepository(db);
      final s = CoffeeSession(
        'delete-blocked',
        brew(),
        CoffeePhase.running,
        1000,
        0,
        null,
        1000,
        {},
        operationDate: date,
      );
      await repository.change((state) {
        state['beans'] = [bean()];
        state['session'] = s.json;
      });
      expect(
        () => repository.change(
          (state) => CoffeeRepository.deleteBean(state, 'bean-a'),
        ),
        throwsStateError,
      );
      expect(coffeeRows((await repository.load())['beans']), hasLength(1));
    },
  );

  for (final choice in ['correct', 'skip', 'back']) {
    testWidgets('review stock conflict: $choice', (tester) async {
      final repository = CoffeeRepository(FakeIndexedDbDatabase());
      final s = CoffeeSession(
        'review',
        brew(stock: 30),
        CoffeePhase.stopped,
        1000,
        0,
        2000,
        2000,
        {},
        operationDate: date,
      );
      await repository.change((state) {
        state['beans'] = [bean(stock: 30)];
        state['selected'] = 'bean-a';
        state['session'] = s.json;
      });
      final c = CoffeeController(repository);
      await c.load();
      await tester.pumpWidget(
        MaterialApp(home: CoffeeTimerPage(controller: c)),
      );
      final usage = find.widgetWithText(TextFormField, '使用した豆の量（g）');
      expect(tester.widget<TextFormField>(usage).initialValue, '20');
      await tester.enterText(usage, '31');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.tap(find.text('抽出記録を保存'));
      await tester.pumpAndSettle();
      final label = switch (choice) {
        'correct' => '残量を修正して保存',
        'skip' => '在庫を更新せず記録',
        _ => 'レビューに戻る',
      };
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      if (choice == 'correct') {
        await tester.enterText(
          find.widgetWithText(TextFormField, '修正後の実在庫（g）'),
          '40',
        );
        await tester.tap(find.text('修正を確定'));
        await tester.pumpAndSettle();
      }
      final state = await repository.load();
      if (choice == 'back') {
        expect(coffeeRows(state['logs']), isEmpty);
        expect(
          tester.widget<TextFormField>(usage).controller?.text ??
              tester.widget<TextFormField>(usage).initialValue,
          isNotNull,
        );
        await tester.tap(find.text('抽出記録を保存'));
        await tester.pumpAndSettle();
        expect(find.text('登録残量が不足しています'), findsOneWidget);
      } else {
        expect(
          coffeeRows(state['beans']).single['stock'],
          choice == 'correct' ? 9 : 30,
        );
        expect(
          coffeeMap(coffeeRows(state['logs']).single['review'])['usage'],
          31,
        );
      }
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('dose and stock correction at ${width.toInt()}px', (
      tester,
    ) async {
      final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
      await c.load();
      await c.change((state) {
        state['beans'] = [bean(stock: 30)];
        state['selected'] = 'bean-a';
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('coffee-evidence'),
          child: MaterialApp(home: CoffeeLabPage(controller: c)),
        ),
      );
      final timer = find.text('BREW TIMER').hitTestable();
      await tester.scrollUntilVisible(timer, 200);
      await tester.tap(timer);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, '豆量（g）'), '31');
      await tester.pump();
      expect(find.text('登録残量 30g / 設定量 31g'), findsOneWidget);
      expect(find.text('不足1g · 在庫を確認してください'), findsOneWidget);
      final doseRect = tester.getRect(
        find.widgetWithText(TextFormField, '豆量（g）'),
      );
      final ratioRect = tester.getRect(
        find.widgetWithText(TextFormField, '抽出比率（1:x）'),
      );
      final grindRect = tester.getRect(find.text('挽き目').first);
      expect(doseRect.center.dy, closeTo(ratioRect.center.dy, 2));
      expect(grindRect.top, greaterThan(doseRect.bottom));
      await captureCoffeeView(tester, 'stock-warning-${width.toInt()}');
      await tester.tap(find.text('残量修正'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '修正後の実在庫（g）'),
        '40',
      );
      await tester.tap(find.text('残量を更新'));
      await tester.pumpAndSettle();
      expect(find.text('登録残量 40g / 設定量 31g'), findsNothing);
      expect(find.text('不足1g · 在庫を確認してください'), findsNothing);
      expect(find.text('残量修正'), findsNothing);
      await captureCoffeeView(tester, 'settings-normal-${width.toInt()}');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }

  test(
    'stock conflicts can be corrected or explicitly skipped atomically',
    () async {
      for (final skip in [false, true]) {
        final db = FakeIndexedDbDatabase();
        final repository = CoffeeRepository(db);
        final s = CoffeeSession(
          'brew',
          brew(stock: 30),
          CoffeePhase.stopped,
          1000,
          0,
          2000,
          2000,
          {},
          operationDate: date,
        );
        await repository.change((state) {
          state['beans'] = [bean(stock: 30)];
          state['selected'] = 'bean-a';
          state['session'] = s.json;
        });
        final c = CoffeeController(repository);
        await c.load();
        expect(await c.save({'usage': 31, 'notes': 'keep'}), isFalse);
        expect(c.stockConflict?.stock, 30);
        expect(c.session?.id, 'brew');
        expect(coffeeRows((await repository.load())['logs']), isEmpty);
        if (!skip) {
          expect(await c.save({'usage': 31}, correctedStock: 30), isFalse);
          expect(
            coffeeRows((await repository.load())['beans']).single['stock'],
            30,
          );
        }
        db.failNextPutForStore = IndexedDbStoreNames.coffeeLab;
        expect(
          await c.save(
            {'usage': 31, 'notes': 'keep'},
            correctedStock: skip ? null : 40,
            skipStock: skip,
          ),
          isFalse,
        );
        expect(coffeeRows((await repository.load())['logs']), isEmpty);
        expect(
          await c.save(
            {'usage': 31, 'notes': 'keep'},
            correctedStock: skip ? null : 40,
            skipStock: skip,
          ),
          isTrue,
        );
        final state = await repository.load();
        expect(coffeeRows(state['beans']).single['stock'], skip ? 30 : 9);
        expect(
          coffeeRows(state['logs']).single['stockUpdateSkipped'] == true,
          skip,
        );
        await repository.change(
          (row) => CoffeeRepository.saveBrew(row, s, {
            'usage': 31,
          }, correctedStock: 40),
        );
        expect(coffeeRows((await repository.load())['logs']), hasLength(1));
        expect(
          coffeeRows((await repository.load())['beans']).single['stock'],
          skip ? 30 : 9,
        );
        c.dispose();
      }
    },
  );

  test(
    'start checks current registered stock and allows untracked beans',
    () async {
      final repository = CoffeeRepository(FakeIndexedDbDatabase());
      final c = CoffeeController(repository, platform: _Instrument());
      await c.load();
      await c.change((state) => state['beans'] = [bean(stock: 0)]);
      expect(await c.start(brew()), isFalse);
      expect(c.stockConflict?.stock, 0);
      expect(c.session, isNull);
      expect(await c.correctStock('bean-a', 30), isTrue);
      expect(await c.start(brew()), isTrue);
      c.dispose();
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
      throwsA(isA<CoffeeStockConflict>()),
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
      final id = b.session!.id;
      expect(
        b.session!.events,
        containsAll(['$id/start', '$id/stage-1', '$id/stage-2']),
      );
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
      expect(find.byType(CoffeeStageArt), findsNWidgets(2));
      expect(find.text('36 g'), findsNWidgets(2));
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        isNull,
      );
      expect(
        Theme.of(
          tester.element(find.byType(CoffeeStageArt).first),
        ).scaffoldBackgroundColor,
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
    expect(events.where((e) => e.at == 30000).single.pattern, [100, 100, 100]);
    expect(
      events
          .where((e) => e.id.startsWith('stage-1/countdown'))
          .map((e) => e.at)
          .toSet(),
      {27000, 28000, 29000},
    );
    expect(events.where((e) => e.id == 'draw').single.pattern, [100, 100, 100]);
    expect(events.where((e) => e.id == 'finish').single.pattern, [
      100,
      100,
      100,
      -180,
      100,
      100,
      100,
    ]);
    expect(events.any((e) => e.at == 0), isFalse);
    expect(
      CoffeeController.alarmEvents(b, 0).any((e) => e.priority == 0),
      isFalse,
    );
  });

  testWidgets(
    'foreground countdown plays once and resume skips expired tones',
    (tester) async {
      var clock = stamp;
      final platform = _Instrument();
      final c = CoffeeController(
        CoffeeRepository(FakeIndexedDbDatabase()),
        clock: () => clock,
        monotonicMilliseconds: () => clock.difference(stamp).inMilliseconds,
        platform: platform,
      );
      await c.load();
      await c.start(brew());
      for (var sec = 1; sec <= 30; sec++) {
        for (var i = 0; i < 5; i++) {
          clock = clock.add(const Duration(milliseconds: 200));
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      expect(platform.frequencies, [2000, 1800, 1800, 1800, 2200]);
      final beforePause = platform.cancellations;
      await c.pause();
      expect(platform.cancellations, beforePause + 1);
      await c.resume();
      c.didChangeAppLifecycleState(AppLifecycleState.paused);
      clock = clock.add(const Duration(seconds: 34));
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 200));
      expect(c.elapsed, 64000);
      expect(c.soundUnavailable, isTrue);
      expect(platform.alarms, hasLength(5));
      expect(platform.wake, containsAllInOrder([true, false, true]));
      await c.reactivateSound(gesture: true);
      expect(c.soundUnavailable, isFalse);
      await c.discard();
      c.dispose();
    },
  );

  test(
    'default upgrade preserves custom recipes and unresolved old dates',
    () async {
      final repository = CoffeeRepository(FakeIndexedDbDatabase());
      final original = CoffeeRecipe.example(false, legacy: true);
      final custom = {
        ...CoffeeRecipe.example(true, legacy: true).json,
        'name': 'Custom ICE',
      };
      final oldBean = {...bean(), 'purchase': '2021-03-04'};
      await repository.change((row) {
        row['recipes'] = [original.json, custom];
        row['beans'] = [oldBean];
      });
      final c = CoffeeController(repository);
      await c.load();
      expect(c.recipes(false).single.finish, 150);
      expect(c.recipes(true).map((r) => r.finish), [195, 150]);
      expect(c.recipes(true).map((r) => r.id).toSet(), hasLength(2));
      expect(c.beans.single['roastDate'], isNull);
      expect(c.beans.single['purchase'], '2021-03-04');
      await c.change(
        (row) => row['beans'] = [
          {...oldBean, 'roastDate': '2020-02-29'},
        ],
      );
      expect(
        coffeeRows((await repository.load())['beans']).single['roastDate'],
        '2020-02-29',
      );
      expect(
        () => validateCoffeeBean({...oldBean, 'roastDate': '2021-02-29'}),
        throwsFormatException,
      );
      expect(original.finish, 195);
      c.dispose();
    },
  );

  testWidgets(
    '320 and 390 toolbar reserve separate regions with an active brew',
    (tester) async {
      final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
      await c.load();
      await c.start(brew());
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final size in [
        const Size(320, 568),
        const Size(390, 768),
        const Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            home: CoffeeScope(
              controller: c,
              onOpen: () {},
              child: Builder(
                builder: (context) => Scaffold(
                  appBar: operationAppBar(
                    context,
                    title: const Text('LONG ROUTE TITLE'),
                    leading: IconButton(
                      key: const ValueKey('leading'),
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () {},
                    ),
                    actions: [
                      IconButton(
                        key: const ValueKey('trailing'),
                        icon: const Icon(Icons.menu),
                        onPressed: () {},
                      ),
                    ],
                  ),
                  body: const SizedBox(key: ValueKey('body')),
                ),
              ),
            ),
          ),
        );
        final mini = tester.getRect(
          find.byKey(const ValueKey('coffee-toolbar-timer')),
        );
        final title = tester.getRect(
          find.byKey(const ValueKey('coffee-toolbar-title')),
        );
        expect(mini.height, greaterThanOrEqualTo(44));
        expect(mini.left, greaterThanOrEqualTo(title.right));
        expect(
          mini.right,
          lessThanOrEqualTo(
            tester.getRect(find.byKey(const ValueKey('trailing'))).left,
          ),
        );
        expect(
          title.left,
          greaterThanOrEqualTo(
            tester.getRect(find.byKey(const ValueKey('leading'))).right,
          ),
        );
        expect(tester.getRect(find.byKey(const ValueKey('body'))).top, 56);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('320px STOP opens review with reachable verified save', (
    tester,
  ) async {
    final db = FakeIndexedDbDatabase();
    final container = AppRepositoryContainer.indexedDb(db);
    await container.operationState.createInitial(
      OperationLocalDate.parse(date),
    );
    AppRepositoryRegistry.beginStartup(
      controller: AppInitializationController()..markReady(),
    );
    AppRepositoryRegistry.install(container);
    final c = CoffeeController(CoffeeRepository(db));
    await c.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('coffee-evidence'),
        child: MaterialApp(
          home: CoffeeTimerPage(controller: c, pending: brew()),
        ),
      ),
    );
    await c.start(brew());
    await tester.pump(const Duration(milliseconds: 300));
    await captureCoffeeView(tester, 'timer-320');
    final dial = tester.getRect(find.byType(CoffeeStageArt).first);
    final equipment = tester.getRect(find.byType(CoffeeStageArt).last);
    expect(equipment.top, greaterThanOrEqualTo(dial.bottom));
    final stop = find.text('抽出終了').hitTestable();
    await tester.scrollUntilVisible(stop, 175);
    await tester.tap(stop);
    await tester.pumpAndSettle();
    await captureCoffeeView(tester, 'review-320');
    await tester.scrollUntilVisible(
      find.text('酸味').hitTestable(),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('酸味'), findsOneWidget);
    final acidity = find
        .ancestor(of: find.text('酸味'), matching: find.byType(Semantics))
        .first;
    final five = find.descendant(of: acidity, matching: find.text('5')).first;
    await tester.ensureVisible(five);
    await tester.pump();
    await tester.tap(five);
    await tester.pump();
    expect(
      find.descendant(of: acidity, matching: find.text('5')),
      findsWidgets,
    );
    await tester.tap(five);
    await tester.pump();
    expect(
      find.descendant(of: acidity, matching: find.text('—')),
      findsOneWidget,
    );
    await captureCoffeeView(tester, 'ratings-320');
    final save = find.text('抽出記録を保存').hitTestable();
    expect(save, findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(c.session, isNull);
    expect(coffeeRows((await c.repository.load())['logs']), hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'compact timer layout remains stable across phases at ${width.toInt()}px',
      (tester) async {
        final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
        await c.load();
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 568);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('coffee-evidence'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: CoffeeTimerPage(controller: c, pending: brew()),
            ),
          ),
        );
        void checkLayout() {
          final dial = tester.getRect(find.byType(CoffeeStageArt).first);
          final art = tester.getRect(find.byType(CoffeeStageArt).last);
          final bars = tester.getRect(
            find.byKey(const ValueKey('coffee-stage-progress')),
          );
          final current = tester.getRect(find.text('今回の投湯量'));
          final cumulative = tester.getRect(find.text('累計投湯量'));
          final info = tester.getRect(find.text('総使用水量'));
          expect(bars.top, greaterThanOrEqualTo(dial.bottom));
          expect(art.top, greaterThan(bars.bottom));
          expect(current.center.dy, closeTo(cumulative.center.dy, 1));
          expect(current.right, lessThan(cumulative.left));
          expect(info.top, greaterThan(art.bottom));
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('coffee-stage-progress')),
              matching: find.byType(Expanded),
            ),
            findsNWidgets(5),
          );
          expect(tester.takeException(), isNull);
        }

        checkLayout();
        await captureCoffeeView(tester, 'timer-start-${width.toInt()}');
        expect(await c.start(brew()), isTrue, reason: c.error);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        checkLayout();
        expect(await c.pause(), isTrue, reason: c.error);
        await tester.pump();
        await tester.pump();
        checkLayout();
        expect(c.session?.phase, CoffeePhase.paused);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.scrollUntilVisible(find.text('再開'), 150);
        expect(find.text('再開'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
  testWidgets('390px timer keeps equipment below the dial', (tester) async {
    final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
    await c.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('coffee-evidence'),
        child: MaterialApp(
          home: CoffeeTimerPage(controller: c, pending: brew(ice: true)),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.getRect(find.byType(CoffeeStageArt).last).top,
      greaterThanOrEqualTo(
        tester.getRect(find.byType(CoffeeStageArt).first).bottom,
      ),
    );
    await captureCoffeeView(tester, 'timer-390');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Japanese bean calendar supports cancel, select and clear', (
    tester,
  ) async {
    final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
    await c.load();
    await c.change((row) {
      row['beans'] = [
        {...bean(), 'purchase': '2020-02-08', 'roastDate': '2020-02-03'},
      ];
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: CoffeeLabPage(controller: c)));
    await tester.scrollUntilVisible(find.text('BEAN SHELF').hitTestable(), 230);
    await tester.tap(find.text('BEAN SHELF').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text(bean()['name']! as String));
    await tester.pumpAndSettle();
    final name = find.byType(TextFormField).first;
    await tester.enterText(name, '試験豆を編集');
    tester.testTextInput.hide();
    final roast = find.text('2020-02-03').hitTestable();
    await tester.scrollUntilVisible(
      roast,
      130,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(roast);
    await tester.pumpAndSettle();
    expect(find.text('2020年2月'), findsOneWidget);
    expect(find.text('日'), findsOneWidget);
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(roast, findsOneWidget);
    await tester.tap(roast);
    await tester.pumpAndSettle();
    await tester.tap(find.text('クリア'));
    await tester.pumpAndSettle();
    final opening = find.text('開封日');
    await tester.scrollUntilVisible(
      opening.hitTestable(),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(opening);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(TextButton, '決定');
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);
    await tester.tap(find.text('15').hitTestable().last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    final save = find.text('登録・保存').hitTestable();
    await tester.scrollUntilVisible(
      save,
      170,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(c.beans.single['name'], '試験豆を編集');
    expect(c.beans.single['purchase'], '2020-02-08');
    expect(c.beans.single['roastDate'], isNull);
    expect(c.beans.single['opening'], endsWith('-15'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
    'compact bean fields float without moving and unset grind stays null',
    (tester) async {
      final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
      await c.load();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: CoffeeLabPage(controller: c)));
      await tester.scrollUntilVisible(
        find.text('SELECT BEAN').hitTestable(),
        230,
      );
      await tester.tap(find.text('SELECT BEAN').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('REGISTER BEAN'));
      await tester.pumpAndSettle();
      expect(find.text('コーヒー豆登録'), findsOneWidget);
      Finder field(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is InputDecorator && widget.decoration.labelText == label,
      );
      final scroller = find.byType(Scrollable).first;
      for (final (left, right) in [
        ('産地', '焙煎度'),
        ('焙煎日', '開封日'),
        ('推奨挽き目', '在庫量（g・任意）'),
        ('ホット用レシピ', 'アイス用レシピ'),
      ]) {
        await tester.scrollUntilVisible(field(left), 100, scrollable: scroller);
        final a = tester.getRect(field(left));
        final b = tester.getRect(field(right));
        expect(a.top, b.top);
        expect(a.width, b.width);
        expect(a.height, b.height);
        expect(b.left - a.right, 8);
      }
      Scrollable.of(tester.element(field('ホット用レシピ'))).position.jumpTo(0);
      await tester.pumpAndSettle();
      final name = find.byType(TextFormField).first;
      final decorator = field('豆の名称');
      final initial = tester.getRect(decorator);
      final initialLabel = tester.getRect(find.text('豆の名称'));
      expect(tester.widget<InputDecorator>(decorator).isEmpty, isTrue);
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(tester.widget<InputDecorator>(decorator).isFocused, isTrue);
      expect(tester.getRect(find.text('豆の名称')).top, lessThan(initialLabel.top));
      expect(tester.getRect(decorator), initial);
      await tester.enterText(name, '検証豆');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(tester.widget<InputDecorator>(decorator).isEmpty, isFalse);
      await tester.enterText(name, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(tester.widget<InputDecorator>(decorator).isEmpty, isTrue);
      expect(tester.getRect(find.text('豆の名称')), initialLabel);
      expect(tester.getRect(decorator), initial);
      await tester.enterText(name, '検証豆');
      FocusManager.instance.primaryFocus?.unfocus();
      final grind = field('推奨挽き目');
      await tester.scrollUntilVisible(
        grind.hitTestable(),
        100,
        scrollable: scroller,
      );
      await tester.tap(grind);
      await tester.pumpAndSettle();
      expect(find.text('23').hitTestable(), findsOneWidget);
      Navigator.of(tester.element(find.text('23'))).pop();
      await tester.pumpAndSettle();
      expect(tester.widget<InputDecorator>(grind).isEmpty, isTrue);
      final save = find.text('登録・保存').hitTestable();
      await tester.scrollUntilVisible(save, 100, scrollable: scroller);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(c.beans.single['grind'], isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('bean selectors round-trip canonical and legacy choices', (
    tester,
  ) async {
    final c = CoffeeController(CoffeeRepository(FakeIndexedDbDatabase()));
    await c.load();
    await c.change((row) {
      row['beans'] = [
        {...bean(), 'roast': '既存の長い自由入力値をそのまま保持する', 'grind': '4.5 / legacy'},
      ];
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: CoffeeLabPage(controller: c)));
    await tester.scrollUntilVisible(find.text('BEAN SHELF').hitTestable(), 230);
    await tester.tap(find.text('BEAN SHELF').hitTestable());
    await tester.pumpAndSettle();
    final row = find.text(bean()['name']! as String);
    final save = find.text('登録・保存').hitTestable();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(c.beans.single['roast'], '既存の長い自由入力値をそのまま保持する');
    expect(c.beans.single['grind'], '4.5 / legacy');
    await tester.tap(row);
    await tester.pumpAndSettle();
    final roast = find.widgetWithText(DropdownButtonFormField<String>, '焙煎度');
    await tester.tap(roast);
    await tester.pumpAndSettle();
    for (final name in [
      'ライトロースト',
      'シナモンロースト',
      'ミディアムロースト',
      'ハイロースト',
      'シティロースト',
      'フルシティロースト',
      'フレンチロースト',
      'イタリアンロースト',
    ]) {
      expect(find.text(name), findsWidgets);
    }
    await tester.tap(find.text('フレンチロースト').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('4.5 / legacy'));
    await tester.pumpAndSettle();
    expect(find.text('4.5 / legacy').hitTestable(), findsWidgets);
    await tester.tap(find.text('30').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    final saved = coffeeRows((await c.repository.load())['beans']).single;
    expect(saved['roast'], 'フレンチロースト');
    expect(saved['grind'], '30');
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('フレンチロースト').hitTestable(), findsOneWidget);
    expect(find.text('30').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/activity_data.dart';
import 'package:or_app/core/models/digestive_event.dart';
import 'package:or_app/core/models/daily_log_confirmation.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/core/services/app_clock.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/features/activity/activity_entry_page.dart';
import 'package:or_app/features/activity/activity_history_page.dart';
import 'package:or_app/features/activity/activity_page.dart';
import 'package:or_app/features/activity/widgets/activity_clipboard.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeIndexedDbDatabase database;
  setUpAll(() async {
    for (final (family, asset) in [
      ('IBMPlexMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
      ('MPlus1Code', 'assets/fonts/MPLUS1Code-wght.ttf'),
    ]) {
      final loader = FontLoader(family)..addFont(rootBundle.load(asset));
      await loader.load();
    }
  });
  final date = DateTime(2026, 12, 22);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppClock.setSystemNowForTesting(() => date);
    database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-12-22');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
  });

  tearDown(() {
    AppClock.resetForTesting();
    AppRepositoryRegistry.resetForTesting();
  });

  testWidgets('Registered Activity disables only the entry note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await AppRepositoryRegistry.container.activity.save(
      ActivityData(date: date, measuredSteps: 5000, carryOver: 0),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: BaseCampScreenEntry(
          screen: BaseCampScreen.activity,
          child: ActivityPage(),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final notes = tester.widgetList<ActivityPaperNote>(
      find.byType(ActivityPaperNote),
    );
    expect(notes.first.onPressed, isNull);
    expect(notes.skip(1).every((note) => note.onPressed != null), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Daily Log confirmation updates ENTRY note after return', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    Future<void> advance() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        home: const BaseCampScreenEntry(
          screen: BaseCampScreen.activity,
          child: ActivityPage(),
        ),
      ),
    );
    await advance();
    var entry = tester.widget<ActivityPaperNote>(
      find.byKey(const ValueKey('activity-entry-button')),
    );
    expect(entry.completed, isFalse);
    expect(entry.description, '歩数・排便を記入');
    expect(entry.onPressed, isNotNull);

    await tester.tap(find.text('ACTIVITY RECORD'));
    await advance();
    final state = database.rawRecord('operation_state', 'current')!;
    database.seed('operation_state', 'current', {
      ...state,
      'phase': 'finalizing',
      'activeAttempt': {
        'idempotencyKey': 'activity-note-finalize-test',
        'targetLocalDate': '2026-12-22',
        'startedAt': '2026-12-22T12:00:00.000Z',
        'confirmationId': null,
        'confirmationDigest': null,
        'backupPackageDigest': null,
        'backupGeneratedAt': null,
        'failureCode': null,
      },
    });
    await AppRepositoryRegistry.container.confirmation.save(
      DailyLogConfirmation(
        date: date,
        confirmedAt: DateTime.utc(2026, 12, 22, 12),
        morning: null,
        food: null,
        activity: null,
        training: null,
      ),
    );
    Navigator.of(tester.element(find.byType(ActivityHistoryPage))).pop();
    await advance();

    entry = tester.widget<ActivityPaperNote>(
      find.byKey(const ValueKey('activity-entry-button')),
    );
    expect(entry.completed, isTrue);
    expect(entry.onPressed, isNull);
    expect(entry.description, '本日の記録は確定済み');
    expect(find.byType(ActivityNoteCheck), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finalized Activity entry note render evidence', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    final state = database.rawRecord('operation_state', 'current')!;
    database.seed('operation_state', 'current', {
      ...state,
      'phase': 'finalizedPendingBackup',
      'activeAttempt': {
        'idempotencyKey': 'activity-finalized-evidence',
        'targetLocalDate': '2026-12-22',
        'startedAt': '2026-12-22T12:00:00.000Z',
        'confirmationId': 'confirmation:2026-12-22',
        'confirmationDigest': 'evidence-digest',
        'backupPackageDigest': null,
        'backupGeneratedAt': null,
        'failureCode': null,
      },
    });
    await AppRepositoryRegistry.container.confirmation.save(
      DailyLogConfirmation(
        date: date,
        confirmedAt: DateTime.utc(2026, 12, 22, 12),
        morning: null,
        food: null,
        activity: null,
        training: null,
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('activity-finalized-evidence'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: const BaseCampScreenEntry(
            screen: BaseCampScreen.activity,
            child: ActivityPage(),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/themes/base_camp/entry/activity.jpg'),
        tester.element(find.byType(ActivityPage)),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final entry = tester.widget<ActivityPaperNote>(
      find.byKey(const ValueKey('activity-entry-button')),
    );
    expect(entry.completed, isTrue);
    expect(entry.onPressed, isNull);
    expect(entry.description, '本日の記録は確定済み');
    expect(find.byType(ActivityNoteCheck), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (Platform.environment['ACTIVITY_EVIDENCE'] == '1') {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('activity-finalized-evidence')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final directory = Directory('build/activity-clipboard-evidence');
        await directory.create(recursive: true);
        await File(
          '${directory.path}/ActivityPage-390-finalized.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });

  testWidgets('Base Camp clipboard actions navigate and respect availability', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      MaterialApp(
        home: const BaseCampScreenEntry(
          screen: BaseCampScreen.activity,
          child: ActivityPage(),
        ),
        routes: {
          AppRoutes.dataCenterHistory: (_) =>
              const Scaffold(body: Text('DATA CENTER DESTINATION')),
        },
      ),
    );
    Future<void> advance() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await advance();
    await tester.ensureVisible(find.text('ACTIVITY ENTRY'));
    await advance();
    await tester.tap(find.text('ACTIVITY ENTRY'));
    await advance();
    expect(find.byType(ActivityEntryPage), findsOneWidget);
    await tester.pageBack();
    await advance();
    await tester.ensureVisible(find.text('ACTIVITY RECORD'));
    await advance();
    await tester.tap(find.text('ACTIVITY RECORD'));
    await advance();
    expect(find.byType(ActivityHistoryPage), findsOneWidget);
    await tester.pageBack();
    await advance();
    await tester.ensureVisible(find.text('DATA CENTER'));
    await advance();
    await tester.tap(find.text('DATA CENTER'));
    await advance();
    expect(find.text('DATA CENTER DESTINATION'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('clipboard pages fit ${width}dp at scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        final events = [
          for (var i = 1; i <= 2; i++)
            DigestiveEvent(
              id: 'event-$i',
              sequence: i,
              amount: i,
              shape: i,
              relief: i,
              recordedAt: date,
            ),
        ];
        await AppRepositoryRegistry.container.activity.save(
          ActivityData(
            date: date,
            measuredSteps: 12345,
            carryOver: 20,
            digestiveEvents: events,
            note: '長い記録の確認',
          ),
        );
        Widget app(Widget page) => MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: BaseCampScreenEntry(
            screen: BaseCampScreen.activity,
            child: page,
          ),
        );
        for (final page in [
          const ActivityPage(),
          const ActivityEntryPage(),
          const ActivityHistoryPage(),
        ]) {
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('activity-evidence'),
              child: app(page),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            tester.takeException(),
            isNull,
            reason: 'layout overflow in ${page.runtimeType}',
          );
          if (Platform.environment['ACTIVITY_EVIDENCE'] == '1') {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('activity-evidence')),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final directory = Directory('build/activity-clipboard-evidence');
              await directory.create(recursive: true);
              await File(
                '${directory.path}/${page.runtimeType}-$width-scale-$scale.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          if (page is ActivityHistoryPage) {
            expect(find.text('AMOUNT'), findsNWidgets(2));
            expect(find.text('SHAPE'), findsNWidgets(2));
            expect(find.text('RELIEF'), findsNWidgets(2));
            expect(find.byTooltip('編集'), findsOneWidget);
          } else if (page is ActivityEntryPage) {
            expect(find.text('歩数・排便の記録'), findsOneWidget);
            for (final value in [10, 50, 100, 500, 1000, 2500, 5000, 10000]) {
              expect(
                find.byKey(ValueKey('activity-quick-steps-$value')),
                findsOneWidget,
              );
            }
          } else {
            expect(find.byType(Scrollable), findsNothing);
            expect(find.text('ACTIVITY ENTRY'), findsOneWidget);
            expect(find.text('ACTIVITY RECORD'), findsOneWidget);
            expect(find.text('DATA CENTER'), findsOneWidget);
            final clipboard = find.byType(ActivityClipboard);
            final clipboardRect = tester.getRect(clipboard);
            final expectedBottomClearance = tester.view.padding.bottom < 14
                ? 14.0
                : tester.view.padding.bottom;
            expect(
              844 - clipboardRect.bottom,
              closeTo(expectedBottomClearance, 1),
            );
            final today = find.textContaining('/  TODAY');
            expect(today, findsOneWidget);
            expect(
              tester.getTopLeft(today).dy - clipboardRect.top,
              greaterThanOrEqualTo(scale == 1 ? 45 : 25),
            );
            expect(
              clipboardRect.bottom,
              greaterThanOrEqualTo(
                tester.getRect(find.text('DATA CENTER')).bottom,
              ),
            );
            for (final label in [
              '01 / INPUT',
              '歩数・排便を記入',
              '02 / ARCHIVE',
              '保存済みの記録を確認・編集',
              'EXTERNAL / 03',
            ]) {
              expect(find.text(label), findsOneWidget);
            }
            expect(find.byType(ActivityNoteArrow), findsNWidgets(3));
            final notes = find.byType(ActivityPaperNote);
            final entry = tester.getRect(notes.at(0));
            final record = tester.getRect(notes.at(1));
            final data = tester.getRect(notes.at(2));
            expect(entry.width, closeTo(record.width, 1));
            expect(entry.height, greaterThanOrEqualTo(80));
            expect(
              record.top - entry.bottom,
              closeTo(
                scale >= 1.4
                    ? 2
                    : scale == 1
                    ? 13
                    : 8,
                1,
              ),
            );
            expect(data.width, closeTo(222, 1));
            expect(data.height, greaterThanOrEqualTo(62));
            expect(
              tester
                  .widgetList<ActivityNoteArrow>(find.byType(ActivityNoteArrow))
                  .where((arrow) => arrow.external),
              hasLength(1),
            );
          }
        }
      });
    }
  }
}

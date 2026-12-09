import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/models/morning_data.dart';
import 'package:or_app/core/models/work_type.dart';
import 'package:or_app/core/navigation/app_routes.dart';
import 'package:or_app/core/services/device_settings_controller.dart';
import 'package:or_app/core/state/app_initialization_state.dart';
import 'package:or_app/core/widgets/operation_button.dart';
import 'package:or_app/core/widgets/operation_card.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/features/command_center/pages/command_center_page.dart';
import 'package:or_app/features/command_center/widgets/command_center_hud_sign.dart';
import 'package:or_app/features/morning/morning_fact_page.dart';
import 'package:or_app/features/morning/morning_page.dart';
import 'package:or_app/features/morning/services/morning_submit_service.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/report_sync/models/morning_brief_record.dart';
import 'package:or_app/features/report_sync/pages/report_sync_exchange_page.dart';
import 'package:or_app/features/schedule/models/schedule_record.dart';
import 'package:or_app/features/themes/base_camp/base_camp_presentation.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';
import '../operation_date/operation_date_test_fixture.dart';

void main() {
  late FakeIndexedDbDatabase database;
  late DeviceSettings originalDeviceSettings;

  setUp(() async {
    originalDeviceSettings = DeviceSettingsController.instance.value;
    DeviceSettingsController.instance.resetForTesting(
      originalDeviceSettings.copyWith(ambientKineticFieldEnabled: false),
    );
    database = FakeIndexedDbDatabase();
    seedOperationState(database, '2026-08-15');
    final controller = AppInitializationController()..markReady();
    AppRepositoryRegistry.beginStartup(controller: controller);
    AppRepositoryRegistry.install(AppRepositoryContainer.indexedDb(database));
    final now = DateTime.utc(2026, 8, 15);
    await AppRepositoryRegistry.container.schedules.save(
      ScheduleRecord(
        id: 'status-test-shift',
        localDate: '2026-08-15',
        type: ScheduleType.work,
        title: 'Work',
        startTime: '11:00',
        endTime: '18:00',
        breakDuration: '01:00',
        createdAt: now,
        updatedAt: now,
      ),
    );
  });

  tearDown(() {
    DeviceSettingsController.instance.resetForTesting(originalDeviceSettings);
    AppRepositoryRegistry.resetForTesting();
  });

  testWidgets('STATUS ENTRY is enabled only before the current-day save', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MorningPage(key: ValueKey('registered-status-page')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MANUAL ENTRY'), findsNothing);
    expect(find.text('STATUS ENTRY'), findsWidgets);
    expect(_entryButton(tester).onPressed, isNotNull);
    expect(find.textContaining('本日のSTATUSは登録済みです。'), findsNothing);

    await AppRepositoryRegistry.container.status.save(_status('2026-08-15'));
    await tester.pumpWidget(const MaterialApp(home: MorningPage()));
    await tester.pumpAndSettle();

    expect(_entryButton(tester).onPressed, isNull);
    expect(find.textContaining('本日のSTATUSは登録済みです。'), findsOneWidget);
    expect(find.textContaining('編集する場合はRECORDから行ってください。'), findsOneWidget);
  });

  testWidgets(
    'completed STATUS ENTRY keeps its disabled action and claims failure feedback',
    (tester) async {
      final audio = _RecordingTouchRippleAudio();
      var rippleEvents = 0;
      await AppRepositoryRegistry.container.status.save(_status('2026-08-15'));
      await tester.pumpWidget(
        MaterialApp(
          home: GlobalTouchRipple(
            audio: audio,
            onRippleEventCreated: (_) => rippleEvents++,
            child: const MorningPage(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      final entry = find.byKey(const ValueKey('status-entry-button'));
      expect(_entryButton(tester).onPressed, isNull);
      final tap = await tester.startGesture(tester.getCenter(entry));
      await tester.pump();
      expect(audio.played, isEmpty);
      await tap.up();
      await tester.pump(const Duration(milliseconds: 32));

      expect(find.byType(MorningFactPage), findsNothing);
      expect(
        await AppRepositoryRegistry.container.status.findByLocalDate(
          '2026-08-15',
        ),
        isNotNull,
      );
      expect(audio.played, [TouchFeedbackSound.failure]);
      expect(rippleEvents, 0);

      audio.played.clear();
      final drag = await tester.startGesture(tester.getCenter(entry));
      await drag.moveBy(const Offset(0, 40));
      await drag.up();
      await tester.pump(const Duration(milliseconds: 32));

      expect(audio.played, isEmpty);
      expect(rippleEvents, 0);
    },
  );

  test(
    'same-day second new STATUS save is rejected without replacement',
    () async {
      final original = _status('2026-08-15');
      await AppRepositoryRegistry.container.status.save(original);

      final error = await MorningSubmitService.submit(
        workType: WorkType.holiday,
        sleepType: SleepType.sleep,
        weightText: '75',
        bodyFatText: '25',
        sleepText: '8:00',
        sleepScoreText: '90',
        footPainText: '3',
        workStart: '',
        workEnd: '',
        workBreak: '',
        memo: 'second',
        operationLocalDate: '2026-08-15',
      );

      expect(error, '本日のSTATUSは登録済みです。編集する場合はRECORDから行ってください。');
      final readBack = await AppRepositoryRegistry.container.status
          .findByLocalDate('2026-08-15');
      expect(readBack!.weight, original.weight);
      expect(readBack.memo, original.memo);
    },
  );

  testWidgets(
    'current STATUS delete reenables entry while historical delete does not',
    (tester) async {
      await AppRepositoryRegistry.container.status.save(_status('2026-08-15'));
      await AppRepositoryRegistry.container.status.save(_status('2026-08-14'));
      await tester.pumpWidget(const MaterialApp(home: MorningPage()));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(_entryButton(tester).onPressed, isNull);

      await tester.tap(find.text('RECORD').last);
      await tester.pumpAndSettle();
      await _deleteStatus(tester, '2026-08-14');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_entryButton(tester).onPressed, isNull);

      await tester.tap(find.text('RECORD').last);
      await tester.pumpAndSettle();
      await _deleteStatus(tester, '2026-08-15');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_entryButton(tester).onPressed, isNotNull);

      final error = await MorningSubmitService.submit(
        workType: WorkType.holiday,
        sleepType: SleepType.sleep,
        weightText: '75',
        bodyFatText: '25',
        sleepText: '8:00',
        sleepScoreText: '90',
        footPainText: '3',
        workStart: '',
        workEnd: '',
        workBreak: '',
        memo: 'recreated',
        operationLocalDate: '2026-08-15',
      );
      expect(error, isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: MorningPage(key: ValueKey('reloaded-status-page')),
        ),
      );
      await tester.pumpAndSettle();
      expect(_entryButton(tester).onPressed, isNull);
    },
  );

  testWidgets(
    'first STATUS save persists edited sleep score and offers DAILY BRIEF',
    (tester) async {
      await _pumpEntry(tester);
      final collapsed = find.byKey(
        const ValueKey('status-sleep-score-collapsed'),
      );
      if (collapsed.evaluate().isNotEmpty) {
        await tester.ensureVisible(collapsed);
        await tester.tap(collapsed);
        await tester.pump();
      }
      final slider = find.byKey(const ValueKey('status-sleep-score-ruler'));
      await tester.ensureVisible(slider);
      tester.widget<Slider>(slider).onChanged!(58);
      await tester.pump();
      final plus = find.byKey(const ValueKey('status-sleep-score-plus'));
      await tester.ensureVisible(plus);
      await tester.tap(plus);
      await tester.pump();
      expect(find.text('59/100'), findsOneWidget);
      final done = find.byKey(const ValueKey('status-sleep-score-done'));
      await tester.ensureVisible(done);
      await tester.tap(done);
      await tester.pump();
      final pain = find.byKey(const Key('foot-pain-scale'));
      await tester.ensureVisible(pain);
      final rail = tester.getRect(pain);
      await tester.tapAt(
        Offset(rail.left + 18 + (rail.width - 36) / 3, rail.center.dy),
      );
      await tester.pump();
      expect(find.text('LV.4 /10'), findsOneWidget);
      await tester.ensureVisible(find.text('SAVE STATUS'));
      await tester.tap(find.text('SAVE STATUS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.text('STATUS SAVED'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('food-saved-floating-hud')),
        findsOneWidget,
      );
      expect(find.text('DAILY BRIEFを作成できます。\n今すぐ作成しますか？'), findsOneWidget);
      expect(
        await AppRepositoryRegistry.container.status.findByLocalDate(
          '2026-08-15',
        ),
        isNotNull,
      );

      final saved = await AppRepositoryRegistry.container.status
          .findByLocalDate('2026-08-15');
      expect(saved?.sleepScore, 59);
      expect(saved?.footPain, 4);
      await tester.tap(find.text('NO'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('DASHBOARD TEST'), findsOneWidget);
    },
  );

  testWidgets(
    'BASE CAMP keeps the existing DAILY BRIEF decision in operation-panel chrome',
    (tester) async {
      DeviceSettingsController.instance.resetForTesting(
        originalDeviceSettings.copyWith(
          ambientKineticFieldEnabled: false,
          presentationTheme: AppPresentationTheme.baseCamp,
        ),
      );
      await _pumpEntry(tester, baseCamp: true);
      await tester.ensureVisible(find.text('SAVE STATUS'));
      await tester.tap(find.text('SAVE STATUS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(
        find.byKey(const ValueKey('base-camp-operation-panel')),
        findsOneWidget,
      );
      expect(find.text('DAILY BRIEF'), findsOneWidget);
      expect(find.text('DAILY BRIEFを作成できます。\n今すぐ作成しますか？'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);
      expect(find.text('CREATE'), findsOneWidget);

      await tester.tap(find.text('CANCEL'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('DASHBOARD TEST'), findsOneWidget);
    },
  );

  testWidgets(
    'first STATUS save YES opens the existing DAILY BRIEF create page',
    (tester) async {
      await _pumpEntry(tester);
      await tester.ensureVisible(find.text('SAVE STATUS'));
      await tester.tap(find.text('SAVE STATUS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('YES'));
      await tester.pumpAndSettle();

      expect(find.byType(ReportSyncExchangePage), findsOneWidget);
    },
  );

  testWidgets(
    'STATUS brief success returns to latest brief top in COMMAND CENTER',
    (tester) async {
      await _pumpEntry(
        tester,
        dailyBriefCreationPageBuilder: (onApplied) => Scaffold(
          appBar: AppBar(title: const Text('DAILY BRIEF CREATE TEST')),
          body: TextButton(
            onPressed: () {
              onApplied();
              Navigator.pop(tester.element(find.text('COMPLETE BRIEF')));
            },
            child: const Text('COMPLETE BRIEF'),
          ),
        ),
      );
      await tester.ensureVisible(find.text('SAVE STATUS'));
      await tester.tap(find.text('SAVE STATUS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('YES'));
      await tester.pumpAndSettle();
      await AppRepositoryRegistry.container.morningBriefs.create(
        _morningBrief('2026-08-15'),
      );
      await tester.tap(find.text('COMPLETE BRIEF'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(find.byType(CommandCenterPage), findsOneWidget);
      expect(find.byKey(CommandCenterHudSign.titleKey), findsOneWidget);
      final briefDebriefTab = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('command-center-tab-1')),
          matching: find.text('BRIEF / DEBRIEF'),
        ),
      );
      final periodicTab = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('command-center-tab-0')),
          matching: find.text('PERIODIC REPORT'),
        ),
      );
      expect(briefDebriefTab.style?.fontWeight, FontWeight.bold);
      expect(periodicTab.style?.fontWeight, isNot(FontWeight.bold));
      expect(
        find.byKey(const ValueKey('morning-brief-content')),
        findsOneWidget,
      );
      expect(find.textContaining('LATEST BRIEF'), findsOneWidget);
      expect(find.text('DASHBOARD TEST'), findsNothing);
      expect(find.byKey(CommandCenterHudSign.backKey), findsOneWidget);
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('morning-brief-content')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, 0);

      await tester.tap(find.byKey(CommandCenterHudSign.backKey));
      await tester.pumpAndSettle();
      expect(find.text('DASHBOARD TEST'), findsOneWidget);
    },
  );

  testWidgets('rapid STATUS saves keep one confirmation flow', (tester) async {
    await _pumpEntry(tester);
    await tester.ensureVisible(find.text('SAVE STATUS'));
    await tester.tap(find.text('SAVE STATUS'));
    await tester.tap(find.text('SAVE STATUS'));
    await tester.pumpAndSettle();

    expect(find.text('DAILY BRIEFを作成できます。\n今すぐ作成しますか？'), findsOneWidget);
  });

  testWidgets(
    'STATUS brief success preserves its parent route for COMMAND CENTER back navigation',
    (tester) async {
      await _pumpEntryFromParent(
        tester,
        dailyBriefCreationPageBuilder: (onApplied) => Scaffold(
          appBar: AppBar(title: const Text('DAILY BRIEF CREATE TEST')),
          body: TextButton(
            onPressed: () {
              onApplied();
              Navigator.pop(tester.element(find.text('COMPLETE BRIEF')));
            },
            child: const Text('COMPLETE BRIEF'),
          ),
        ),
      );
      await tester.ensureVisible(find.text('SAVE STATUS'));
      await tester.tap(find.text('SAVE STATUS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('YES'));
      await tester.pumpAndSettle();
      await AppRepositoryRegistry.container.morningBriefs.create(
        _morningBrief('2026-08-15'),
      );
      await tester.tap(find.text('COMPLETE BRIEF'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(find.byType(CommandCenterPage), findsOneWidget);
      expect(find.byKey(CommandCenterHudSign.backKey), findsOneWidget);

      await tester.tap(find.byKey(CommandCenterHudSign.backKey));
      await tester.pumpAndSettle();
      expect(find.text('PARENT TEST'), findsOneWidget);
    },
  );

  testWidgets('RECORD edit saves without the DAILY BRIEF prompt', (
    tester,
  ) async {
    final status = _status('2026-08-15');
    await AppRepositoryRegistry.container.status.save(status);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      MorningFactPage(data: status, returnAfterSave: true),
                ),
              ),
              child: const Text('OPEN EDIT'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OPEN EDIT'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('UPDATE STATUS'));
    await tester.tap(find.text('UPDATE STATUS'));
    await tester.pumpAndSettle();

    expect(find.textContaining('DAILY BRIEFを作成できます。'), findsNothing);
    expect(
      await AppRepositoryRegistry.container.status.findByLocalDate(
        '2026-08-15',
      ),
      isNotNull,
    );
  });
}

OperationButton _entryButton(WidgetTester tester) =>
    tester.widget(find.byKey(const ValueKey('status-entry-button')));

class _RecordingTouchRippleAudio implements TouchRippleAudio {
  final played = <TouchFeedbackSound>[];

  @override
  void dispose() {}

  @override
  void playFromUserGesture(TouchFeedbackSound sound) => played.add(sound);

  @override
  void prepare() {}
}

Future<void> _pumpEntry(
  WidgetTester tester, {
  DailyBriefCreationPageBuilder? dailyBriefCreationPageBuilder,
  bool baseCamp = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      routes: {
        AppRoutes.dashboard: (context) => Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('DASHBOARD TEST'),
                TextButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.morning),
                  child: const Text('OPEN STATUS TEST'),
                ),
              ],
            ),
          ),
        ),
        AppRoutes.morning: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) {
                    final page = MorningFactPage(
                      dailyBriefCreationPageBuilder:
                          dailyBriefCreationPageBuilder,
                    );
                    return baseCamp
                        ? BaseCampScreenEntry(
                            screen: BaseCampScreen.morning,
                            child: page,
                          )
                        : page;
                  },
                ),
              ),
              child: const Text('OPEN STATUS FACT TEST'),
            ),
          ),
        ),
      },
    ),
  );
  // STATUS owns a perpetual ambient ticker; bounded pumps reach the routes
  // without asking the test binding to settle that presentation animation.
  await tester.pump();
  await tester.tap(find.text('OPEN STATUS TEST'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.text('OPEN STATUS FACT TEST'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpEntryFromParent(
  WidgetTester tester, {
  required DailyBriefCreationPageBuilder dailyBriefCreationPageBuilder,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('PARENT TEST'),
                TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => MorningFactPage(
                        dailyBriefCreationPageBuilder:
                            dailyBriefCreationPageBuilder,
                      ),
                    ),
                  ),
                  child: const Text('OPEN STATUS FROM PARENT'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('OPEN STATUS FROM PARENT'));
  await tester.pumpAndSettle();
}

Future<void> _deleteStatus(WidgetTester tester, String localDate) async {
  final card = find.ancestor(
    of: find.text(localDate),
    matching: find.byType(OperationCard),
  );
  await tester.tap(
    find.descendant(of: card, matching: find.byTooltip('Delete')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('削除'));
  await tester.pumpAndSettle();
}

MorningData _status(String localDate) => MorningData(
  date: '${localDate}T00:00:00.000',
  weight: 70,
  bodyFat: 20,
  sleepHours: 7,
  sleepScore: 80,
  footPain: 2,
  workType: WorkType.holiday,
  workStart: '',
  workEnd: '',
  workBreak: '',
  workHours: 0,
  memo: '',
);

MorningBriefRecord _morningBrief(String localDate) {
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  final timestamp = DateTime.utc(2026, 8, 15, 9);
  return MorningBriefRecord(
    localDate: localDate,
    requestId: 'status-origin-request',
    requestDigest: digest,
    responseDigest: digest,
    generatedAt: timestamp,
    importedAt: timestamp,
    situationAnalysis: 'LATEST BRIEF',
    operationStatus: MorningBriefOperationStatus.green,
    commanderIntent: 'Latest intent',
    argoComment: 'Latest comment',
    strategicResourceDecision: 'Latest resources',
    actions: const [],
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

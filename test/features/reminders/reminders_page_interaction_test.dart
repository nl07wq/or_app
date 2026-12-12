import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';
import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/features/dashboard/services/dashboard_plan_information_service.dart';
import 'package:or_app/features/reminders/models/reminder_definition.dart';
import 'package:or_app/features/reminders/models/reminder_occurrence.dart';
import 'package:or_app/features/reminders/pages/reminders_page.dart';
import 'package:or_app/features/reminders/services/reminder_occurrence_service.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/schedule/models/schedule_plan_revision.dart';
import 'package:or_app/features/schedule/widgets/shared_time_picker.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  late AppRepositoryContainer container;

  setUp(() {
    container = AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase());
    AppRepositoryRegistry.install(container);
  });

  tearDown(AppRepositoryRegistry.resetForTesting);

  testWidgets('Reminder production filter tabs provide cursor feedback', (
    tester,
  ) async {
    final audio = _RecordingTouchRippleAudio();
    var rippleEvents = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GlobalTouchRipple(
          audio: audio,
          onRippleEventCreated: (_) => rippleEvents++,
          child: const RemindersPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['ALL', 'RECURRING', 'COMPLETED', 'TODAY']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    expect(audio.played, everyElement(TouchFeedbackSound.cursor));
    expect(audio.played, hasLength(4));
    expect(rippleEvents, 0);
  });

  testWidgets('mounted Reminder lists react to external completion changes', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final todayKey = _dateKey(today);
    await container.reminders.saveDefinition(
      _definition(id: 'external-complete', startDate: todayKey),
    );
    await _pumpPage(tester);
    expect(find.text('Single'), findsOneWidget);

    final service = ReminderOccurrenceService(container.reminders);
    final occurrence = (await service.inRange(
      DateTimeRange(start: today, end: today),
    )).single;
    await service.complete(occurrence, DateTime.now());
    notifySchedulePlanChanged();
    await tester.pumpAndSettle();
    expect(find.text('Single'), findsNothing);

    await tester.tap(find.text('COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Single'), findsOneWidget);

    await service.restore(occurrence);
    notifySchedulePlanChanged();
    await tester.pumpAndSettle();
    expect(find.text('Single'), findsNothing);
    await tester.tap(find.text('TODAY'));
    await tester.pumpAndSettle();
    expect(find.text('Single'), findsOneWidget);
  });

  testWidgets(
    'circle completes while row tap edits and scroll stays distinct',
    (tester) async {
      final today = _dateKey(DateTime.now());
      await container.reminders.saveDefinition(
        _definition(id: 'single', startDate: today),
      );
      await _pumpPage(tester);

      final occurrenceId = 'single@$today';
      final row = find.byKey(ValueKey('reminder-row-$occurrenceId'));
      expect(row, findsOneWidget);
      expect(find.text('完了'), findsNothing);

      await tester.tap(find.text('Single'));
      await tester.pumpAndSettle();
      expect(find.text('REMINDERを編集'), findsOneWidget);
      Navigator.of(tester.element(find.text('REMINDERを編集'))).pop();
      await tester.pumpAndSettle();

      await tester.drag(row, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(find.text('REMINDERを削除'), findsNothing);

      await tester.drag(row, const Offset(-20, 0));
      await tester.pumpAndSettle();
      expect(find.text('REMINDERを削除'), findsNothing);

      await tester.longPress(row);
      await tester.pumpAndSettle();
      expect(find.text('REMINDERを編集'), findsOneWidget);
      Navigator.of(tester.element(find.text('REMINDERを編集'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ValueKey('reminder-toggle-$occurrenceId')));
      await tester.pumpAndSettle();
      expect(find.text('REMINDERを編集'), findsNothing);
      expect(find.text('Single'), findsOneWidget);
      expect(
        (await container.reminders.findStates()).single.status,
        ReminderOccurrenceStatus.completed,
      );
      expect(
        find.byKey(const ValueKey('reminder-completion-check-circle')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle), findsOneWidget);

      await tester.tap(find.text('COMPLETED'));
      await tester.pumpAndSettle();
      expect(find.text('Single'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('reminder-toggle-$occurrenceId')));
      await tester.pumpAndSettle();
      expect(await container.reminders.findStates(), isEmpty);
    },
  );

  testWidgets('complete remains undoable only in its current list context', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    await container.reminders.saveDefinition(
      _definition(id: 'transient', title: 'Transient', startDate: today),
    );
    await _pumpPage(tester);

    final toggle = find.byKey(ValueKey('reminder-toggle-transient@$today'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Transient'), findsOneWidget);
    expect(
      (await container.reminders.findStates()).single.status,
      ReminderOccurrenceStatus.completed,
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(await container.reminders.findStates(), isEmpty);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ALL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TODAY'));
    await tester.pumpAndSettle();
    expect(find.text('Transient'), findsNothing);
    await tester.tap(find.text('COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Transient'), findsOneWidget);
  });

  testWidgets('ALL keeps its own newly-completed occurrence undoable', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    await container.reminders.saveDefinition(
      _definition(
        id: 'all-transient',
        title: 'All transient',
        startDate: today,
      ),
    );
    await _pumpPage(tester);
    await tester.tap(find.text('ALL'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(ValueKey('reminder-toggle-all-transient@$today'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('All transient'), findsOneWidget);
    expect(
      (await container.reminders.findStates()).single.status,
      ReminderOccurrenceStatus.completed,
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(await container.reminders.findStates(), isEmpty);
  });

  testWidgets('Reminder HUD remains responsive at supported widths', (
    tester,
  ) async {
    for (final width in <double>[320, 390, 900]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      await tester.pumpWidget(
        MaterialApp(home: RemindersPage(key: ValueKey('hud-$width'))),
      );
      await tester.pumpAndSettle();
      for (final label in ['TODAY', 'ALL', 'RECURRING', 'COMPLETED']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        find.byKey(const ValueKey('holographic-ambient-background')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('holographic-scanline-overlay')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('reminder-hud-tabs')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reminder-floating-list-surface')),
        findsOneWidget,
      );
      expect(find.byType(ListTile), findsNothing);
      expect(find.text('TASK CONTROL // OCCURRENCE STATUS'), findsNothing);
      expect(reminderHudCompletionUsesOuterPolygon, isFalse);
      expect(
        find.byKey(const ValueKey('reminder-add-control')),
        findsOneWidget,
      );
      expect(
        tester.widget<TabBar>(find.byType(TabBar)).indicator,
        isA<ShapeDecoration>(),
      );
      expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isTrue);
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  testWidgets('Reminder tabs scroll horizontally and retain active selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    await _pumpPage(tester);

    final tabs = find.byKey(const ValueKey('reminder-hud-tabs'));
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabBar.isScrollable, isTrue);
    await tester.drag(tabs, const Offset(-180, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('COMPLETED'));
    await tester.pumpAndSettle();
    expect(tabBar.controller!.index, 3);
    expect(tester.takeException(), isNull);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  testWidgets('Reminder occurrences use one measured full-list timeline rail', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    await container.reminders.saveDefinition(
      _definition(id: 'first-node', title: 'First node', startDate: today),
    );
    await container.reminders.saveDefinition(
      _definition(id: 'last-node', title: 'Last node', startDate: today),
    );
    await _pumpPage(tester);

    final firstId = 'first-node@$today';
    final lastId = 'last-node@$today';
    expect(reminderHudCompletionUsesOuterPolygon, isFalse);
    expect(reminderCompletionVisibleDiameter, 14);
    expect(reminderCompletionIconSize, 16);
    expect(reminderCompletionTouchTarget, 48);
    expect(reminderCircuitRailIsStatic, isFalse);
    expect(reminderCircuitRailWidth, 2);
    expect(find.byIcon(Icons.circle_outlined), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('reminder-completion-circle')),
      findsNWidgets(2),
    );
    expect(
      find.byKey(const ValueKey('reminder-completion-check-circle')),
      findsNothing,
    );
    expect(
      tester.getSize(find.byKey(ValueKey('reminder-toggle-$firstId'))),
      const Size(48, 48),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('reminder-full-list-timeline-rail')),
      findsOneWidget,
    );
    final markerRects = [
      for (final marker
          in find
              .byKey(const ValueKey('reminder-completion-circle'))
              .evaluate())
        tester.getRect(find.byWidget(marker.widget)),
    ];
    expect(markerRects, hasLength(2));
    expect(markerRects.first.size, const Size(16, 16));
    expect(
      markerRects.first.center.dx,
      closeTo(markerRects.last.center.dx, .1),
    );
    expect(markerRects.first.bottom, lessThan(markerRects.last.top));
    expect(
      find.byKey(ValueKey('reminder-circuit-rail-top-$firstId')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('reminder-circuit-rail-bottom-$firstId')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('reminder-circuit-rail-top-$lastId')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('reminder-circuit-rail-bottom-$lastId')),
      findsNothing,
    );
    final add = tester.widget<Material>(
      find.byKey(const ValueKey('reminder-add-control')),
    );
    expect(add.shape, isA<RoundedRectangleBorder>());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'single swipe requires confirmation and removes definition and states',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final todayKey = _dateKey(today);
      final definition = _definition(id: 'single', startDate: todayKey);
      await container.reminders.saveDefinition(definition);
      await container.reminders.saveState(
        ReminderOccurrenceState(
          id: 'single@${_dateKey(today.subtract(const Duration(days: 1)))}',
          definitionId: 'single',
          localDate: _dateKey(today.subtract(const Duration(days: 1))),
          status: ReminderOccurrenceStatus.completed,
          updatedAt: DateTime.now().toUtc(),
          completedAt: DateTime.now().toUtc(),
        ),
      );
      await _pumpPage(tester);

      final dismissible = find.byKey(ValueKey('reminder-single@$todayKey'));
      await _swipeLeft(tester, dismissible);
      expect(find.text('REMINDERを編集'), findsNothing);
      expect(find.text('このREMINDERを削除しますか？'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'キャンセル'));
      await tester.pumpAndSettle();
      expect(await container.reminders.findDefinitions(), hasLength(1));

      await _swipeLeft(tester, dismissible);
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();
      expect(await container.reminders.findDefinitions(), isEmpty);
      expect(await container.reminders.findStates(), isEmpty);
      expect(find.text('Single'), findsNothing);

      final projection = await ReminderOccurrenceService(
        container.reminders,
      ).inRange(DateTimeRange(start: today, end: today));
      expect(projection, isEmpty);
      final dashboard = await DashboardPlanInformationService(
        container.schedules,
        reminders: container.reminders,
      ).loadFor(todayKey);
      expect(dashboard.entries, isEmpty);
    },
  );

  testWidgets('ALL owns one measured rail across visible reminder dates', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final dates = <DateTime>[
      today,
      today.add(const Duration(days: 5)),
      today.add(const Duration(days: 12)),
    ];
    for (var index = 0; index < dates.length; index++) {
      await container.reminders.saveDefinition(
        _definition(
          id: 'cross-date-$index',
          title: 'Cross date $index',
          startDate: _dateKey(dates[index]),
        ),
      );
    }
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpPage(tester);
    await tester.tap(find.text('ALL'));
    await tester.pumpAndSettle();

    final rail = find.byKey(const ValueKey('reminder-full-list-timeline-rail'));
    expect(rail, findsOneWidget);
    final markers = find.byKey(const ValueKey('reminder-completion-circle'));
    expect(markers, findsNWidgets(3));
    final markerRects = [
      for (final marker in markers.evaluate())
        tester.getRect(find.byWidget(marker.widget)),
    ];
    expect(
      markerRects.every((rect) => rect.size == const Size(16, 16)),
      isTrue,
    );
    expect(
      markerRects
          .skip(1)
          .every(
            (rect) => (rect.center.dx - markerRects.first.center.dx).abs() < .1,
          ),
      isTrue,
    );
    for (var index = 0; index < markerRects.length - 1; index++) {
      expect(markerRects[index].bottom, lessThan(markerRects[index + 1].top));
    }
    expect(find.textContaining(_dateKey(dates[0])), findsOneWidget);
    expect(find.textContaining(_dateKey(dates[1])), findsOneWidget);
    expect(find.textContaining(_dateKey(dates[2])), findsOneWidget);

    await expectLater(
      find.byKey(const ValueKey('reminder-full-list-timeline')),
      matchesGoldenFile('goldens/reminders_full_list_cross_date.png'),
    );
  });

  testWidgets('vertical drag scrolls without editing or deleting', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    for (var index = 0; index < 20; index++) {
      await container.reminders.saveDefinition(
        _definition(
          id: 'scroll-$index',
          title: 'Scroll $index',
          startDate: today,
        ),
      );
    }
    await _pumpPage(tester);
    final list = find.byType(ListView).first;
    final scrollable = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    final before = tester.state<ScrollableState>(scrollable).position.pixels;

    await tester.drag(find.text('Scroll 0'), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(before),
    );
    expect(find.text('REMINDERを編集'), findsNothing);
    expect(find.text('このREMINDERを削除しますか？'), findsNothing);
  });

  testWidgets(
    'recurring once-delete persists SKIPPED and keeps the next occurrence',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final todayKey = _dateKey(today);
      await container.reminders.saveDefinition(
        _definition(
          id: 'daily',
          title: 'Daily',
          startDate: todayKey,
          recurrence: ReminderRecurrence.daily,
        ),
      );
      await _pumpPage(tester);

      await _swipeLeft(
        tester,
        find.byKey(ValueKey('reminder-daily@$todayKey')),
      );
      await tester.tap(find.widgetWithText(TextButton, '今回のみ削除'));
      await tester.pumpAndSettle();

      final state = (await container.reminders.findStates()).single;
      expect(state.status, ReminderOccurrenceStatus.skipped);
      expect(find.text('Daily'), findsNothing);
      final service = ReminderOccurrenceService(container.reminders);
      expect(
        await service.inRange(DateTimeRange(start: today, end: today)),
        isEmpty,
      );
      expect(
        await service.completed(),
        isEmpty,
        reason: 'SKIPPED must never be projected as COMPLETED.',
      );
      final tomorrow = today.add(const Duration(days: 1));
      expect(
        (await service.inRange(
          DateTimeRange(start: tomorrow, end: tomorrow),
        )).single.localDate,
        _dateKey(tomorrow),
      );
      expect(await container.reminders.findDefinitions(), hasLength(1));

      final dashboard = await DashboardPlanInformationService(
        container.schedules,
        reminders: container.reminders,
      ).loadFor(todayKey);
      expect(dashboard.entries, isEmpty);
    },
  );

  testWidgets(
    'occurrence future-delete keeps past completion and stops at boundary',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final yesterday = today.subtract(const Duration(days: 1));
      final todayKey = _dateKey(today);
      final yesterdayKey = _dateKey(yesterday);
      await container.reminders.saveDefinition(
        _definition(
          id: 'daily',
          title: 'Daily',
          startDate: yesterdayKey,
          recurrence: ReminderRecurrence.daily,
        ),
      );
      await container.reminders.saveState(
        ReminderOccurrenceState(
          id: 'daily@$yesterdayKey',
          definitionId: 'daily',
          localDate: yesterdayKey,
          status: ReminderOccurrenceStatus.completed,
          updatedAt: DateTime.now().toUtc(),
          completedAt: DateTime.now().toUtc(),
        ),
      );
      await _pumpPage(tester);

      await _swipeLeft(
        tester,
        find.byKey(ValueKey('reminder-daily@$todayKey')),
      );
      await tester.tap(find.widgetWithText(TextButton, '今後すべて削除'));
      await tester.pumpAndSettle();

      final stored = (await container.reminders.findDefinitions()).single;
      expect(stored.recurrenceEnd, yesterdayKey);
      final service = ReminderOccurrenceService(container.reminders);
      final projected = await service.inRange(
        DateTimeRange(
          start: yesterday,
          end: today.add(const Duration(days: 2)),
        ),
      );
      expect(projected.map((value) => value.localDate), [yesterdayKey]);
      expect(projected.single.status, ReminderOccurrenceStatus.completed);
      expect((await service.completed()).single.localDate, yesterdayKey);
    },
  );

  testWidgets(
    'recurring definition tap edits and swipe stops future generation',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final yesterday = today.subtract(const Duration(days: 1));
      final yesterdayKey = _dateKey(yesterday);
      await container.reminders.saveDefinition(
        _definition(
          id: 'daily',
          title: 'Daily',
          startDate: yesterdayKey,
          recurrence: ReminderRecurrence.daily,
        ),
      );
      await container.reminders.saveState(
        ReminderOccurrenceState(
          id: 'daily@$yesterdayKey',
          definitionId: 'daily',
          localDate: yesterdayKey,
          status: ReminderOccurrenceStatus.completed,
          updatedAt: DateTime.now().toUtc(),
          completedAt: DateTime.now().toUtc(),
        ),
      );
      await _pumpPage(tester);
      await tester.tap(find.text('RECURRING'));
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('recurring-row-daily'));
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('REMINDERを編集'), findsOneWidget);
      expect(find.text('毎日'), findsWidgets);
      await tester.enterText(find.byType(TextField).first, 'Daily edited');
      await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
      await tester.pumpAndSettle();
      final editedDefinitions = await container.reminders.findDefinitions();
      expect(editedDefinitions, hasLength(1));
      expect(editedDefinitions.single.id, 'daily');
      expect(editedDefinitions.single.title, 'Daily edited');
      expect(editedDefinitions.single.recurrence, ReminderRecurrence.daily);

      await _swipeLeft(tester, find.byKey(const ValueKey('recurring-daily')));
      expect(find.text('過去と完了履歴は保持します。'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();

      expect(find.text('Daily'), findsNothing);
      final definitions = await container.reminders.findDefinitions();
      expect(definitions.single.recurrenceEnd, yesterdayKey);
      expect(await container.reminders.findStates(), hasLength(1));
      expect(
        (await ReminderOccurrenceService(
          container.reminders,
        ).completed()).single.localDate,
        yesterdayKey,
      );
    },
  );

  testWidgets(
    'Japanese recurrence controls and shared Material time picker remain wired',
    (tester) async {
      await _pumpPage(tester);
      await tester.tap(find.byKey(const ValueKey('reminder-add-control')));
      await tester.pumpAndSettle();

      expect(find.text('タイトル'), findsOneWidget);
      expect(find.text('メモ'), findsOneWidget);
      expect(find.text('繰り返し'), findsOneWidget);
      expect(find.text('繰り返しの設定'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'Custom');
      final recurrenceNone = find.text('なし');
      await tester.ensureVisible(recurrenceNone);
      await tester.tap(recurrenceNone);
      await tester.pumpAndSettle();
      await tester.tap(find.text('曜日指定').last);
      await tester.pumpAndSettle();
      expect(find.text('繰り返しの設定'), findsOneWidget);
      expect(find.text('終了日を指定する'), findsOneWidget);
      for (final label in ['月', '火', '水', '木', '金', '土', '日']) {
        expect(find.text(label), findsOneWidget);
      }

      final startTime = find.byKey(const ValueKey('shared-date-time-開始-time'));
      await tester.tap(find.widgetWithText(SwitchListTile, '終日'));
      await tester.pumpAndSettle();
      expect(startTime, findsOneWidget);
      await tester.ensureVisible(startTime);
      await tester.tap(startTime);
      await tester.pumpAndSettle();
      expect(find.byType(OperationOrbitalTimePickerDialog), findsOneWidget);
      Navigator.of(
        tester.element(find.byType(OperationOrbitalTimePickerDialog)),
      ).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('月'));
      final save = find.widgetWithText(ElevatedButton, '保存');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final saved = (await container.reminders.findDefinitions()).single;
      expect(saved.recurrence, ReminderRecurrence.customWeekdays);
      expect(saved.weekdays, [DateTime.monday]);
    },
  );

  testWidgets('custom month days save numeric slots and month-end separately', (
    tester,
  ) async {
    await _pumpPage(tester);
    await tester.tap(find.byKey(const ValueKey('reminder-add-control')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Month slots');
    final recurrenceNone = find.text('なし');
    await tester.ensureVisible(recurrenceNone);
    await tester.tap(recurrenceNone);
    await tester.pumpAndSettle();
    await tester.tap(find.text('日付指定').last);
    await tester.pumpAndSettle();

    expect(find.text('月末'), findsOneWidget);
    final dayOne = find.text('1');
    await tester.ensureVisible(dayOne);
    await tester.tap(dayOne);
    await tester.pump();
    final dayFifteen = find.text('15');
    await tester.ensureVisible(dayFifteen);
    await tester.tap(dayFifteen);
    await tester.pump();
    final monthEnd = find.text('月末');
    await tester.ensureVisible(monthEnd);
    await tester.tap(monthEnd);
    await tester.pump();
    final save = find.widgetWithText(ElevatedButton, '保存');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final saved = (await container.reminders.findDefinitions()).single;
    expect(saved.recurrence, ReminderRecurrence.customMonthDays);
    expect(saved.monthDays, [1, 15]);
    expect(saved.monthEnd, isTrue);
  });

  testWidgets(
    'monthly stays anchored to its start day without month-slot controls',
    (tester) async {
      await _pumpPage(tester);
      await tester.tap(find.byKey(const ValueKey('reminder-add-control')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Monthly');
      final recurrenceNone = find.text('なし');
      await tester.ensureVisible(recurrenceNone);
      await tester.tap(recurrenceNone);
      await tester.pumpAndSettle();
      await tester.tap(find.text('毎月').last);
      await tester.pumpAndSettle();

      expect(find.text('月末'), findsNothing);
      final save = find.widgetWithText(ElevatedButton, '保存');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('RECURRING'));
      await tester.pumpAndSettle();
      expect(find.text('毎月  ${DateTime.now().day}日'), findsOneWidget);
    },
  );

  testWidgets('recurring and occurrence lists show one-line note previews', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    const note = 'This is a deliberately long reminder note preview.';
    await container.reminders.saveDefinition(
      _definition(
        id: 'noted',
        title: 'Noted',
        startDate: today,
        recurrence: ReminderRecurrence.daily,
        note: note,
      ),
    );
    await _pumpPage(tester);

    final occurrenceNote = tester.widget<Text>(find.text(note));
    expect(occurrenceNote.maxLines, 1);
    expect(occurrenceNote.overflow, TextOverflow.ellipsis);

    await tester.tap(find.text('RECURRING'));
    await tester.pumpAndSettle();
    final recurringNote = tester.widget<Text>(find.text(note));
    expect(recurringNote.maxLines, 1);
    expect(recurringNote.overflow, TextOverflow.ellipsis);
    expect(find.text('毎日'), findsOneWidget);
  });

  testWidgets('full-screen editor guards dirty header and system exits', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    await _pumpPage(tester);

    await tester.tap(find.byKey(const ValueKey('reminder-add-control')));
    await tester.pumpAndSettle();
    expect(find.text('REMINDERを追加'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('変更内容が保存されていません。破棄しますか？'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('reminder-add-control')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Discarded');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('変更内容が保存されていません。破棄しますか？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '編集を続ける'));
    await tester.pumpAndSettle();
    expect(find.text('Discarded'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '破棄する'));
    await tester.pumpAndSettle();
    expect(await container.reminders.findDefinitions(), isEmpty);

    await container.reminders.saveDefinition(
      _definition(id: 'edit', title: 'Original', startDate: today),
    );
    await tester.pumpWidget(
      const MaterialApp(home: RemindersPage(key: ValueKey('editor-updated'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Original'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Changed');
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '破棄する'));
    await tester.pumpAndSettle();
    expect(
      (await container.reminders.findDefinitions()).single.title,
      'Original',
    );

    await tester.tap(find.text('Original'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Saved');
    await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
    await tester.pumpAndSettle();
    final savedDefinitions = await container.reminders.findDefinitions();
    expect(savedDefinitions, hasLength(1));
    expect(savedDefinitions.single.id, 'edit');
    expect(savedDefinitions.single.title, 'Saved');
    expect(savedDefinitions.single.retiredAt, isNull);
  });

  testWidgets(
    'changing a saved Reminder from midnight to noon preserves identity',
    (tester) async {
      final today = _dateKey(DateTime.now());
      final created = DateTime.utc(2026, 10, 7);
      await container.reminders.saveDefinition(
        _definition(
          id: 'canonical-clock',
          title: 'Canonical clock',
          startDate: today,
          allDay: false,
          time: '00:15',
          notificationOffsetsMinutes: const [5],
          createdAt: created,
        ),
      );
      await _pumpPage(tester);
      await tester.tap(find.text('Canonical clock'));
      await tester.pumpAndSettle();
      await _enterTime(
        tester,
        find.byKey(const ValueKey('shared-date-time-開始-time')),
        hour: '12',
        minute: '15',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
      await tester.pumpAndSettle();
      final stored = (await container.reminders.findDefinitions()).single;
      expect(
        (stored.id, stored.time, stored.createdAt),
        ('canonical-clock', '12:15', created),
      );
      expect(stored.notificationOffsetsMinutes, [5]);
    },
  );

  testWidgets('editing 09:15 to 09:30 replaces the same persisted reminder', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    final createdAt = DateTime.utc(2026, 10, 7);
    await container.reminders.saveDefinition(
      _definition(
        id: 'edit-time',
        title: 'テスト',
        startDate: today,
        allDay: false,
        time: '09:15',
        endTime: '10:00',
        notificationOffsetsMinutes: const [5],
        createdAt: createdAt,
      ),
    );
    await _pumpPage(tester);

    expect(find.text('$today  09:15'), findsOneWidget);
    await tester.tap(find.text('テスト'));
    await tester.pumpAndSettle();
    await _enterTime(
      tester,
      find.byKey(const ValueKey('shared-date-time-開始-time')),
      hour: '09',
      minute: '30',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
    await tester.pumpAndSettle();

    final definitions = await container.reminders.findDefinitions();
    expect(definitions, hasLength(1));
    expect(definitions.single.id, 'edit-time');
    expect(definitions.single.time, '09:30');
    expect(definitions.single.createdAt, createdAt);
    expect(definitions.single.retiredAt, isNull);
    expect(find.text('$today  09:15'), findsNothing);
    expect(find.text('$today  09:30'), findsOneWidget);
    expect(find.text('テスト'), findsOneWidget);

    await tester.tap(find.text('ALL'));
    await tester.pumpAndSettle();
    expect(find.text('テスト'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: RemindersPage(key: ValueKey('reload'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('$today  09:15'), findsNothing);
    expect(find.text('$today  09:30'), findsOneWidget);
    expect(await container.reminders.findDefinitions(), hasLength(1));
  });

  testWidgets('date edit migrates non-recurring occurrence state', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final todayKey = _dateKey(today);
    final yesterdayKey = _dateKey(yesterday);
    await container.reminders.saveDefinition(
      _definition(id: 'edit-date', title: 'Move date', startDate: yesterdayKey),
    );
    await container.reminders.saveState(
      ReminderOccurrenceState(
        id: 'edit-date@$yesterdayKey',
        definitionId: 'edit-date',
        localDate: yesterdayKey,
        status: ReminderOccurrenceStatus.completed,
        updatedAt: DateTime.now().toUtc(),
        completedAt: DateTime.now().toUtc(),
      ),
    );
    await _pumpPage(tester);
    await tester.tap(find.text('COMPLETED'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move date'));
    await tester.pumpAndSettle();
    final startDate = find.byKey(const ValueKey('shared-date-time-開始-date'));
    await tester.ensureVisible(startDate);
    await tester.tap(startDate);
    await tester.pumpAndSettle();
    await tester.tap(find.text('${today.day}').last);
    await tester.tap(find.widgetWithText(TextButton, 'OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
    await tester.pumpAndSettle();

    final definitions = await container.reminders.findDefinitions();
    expect(definitions, hasLength(1));
    expect(definitions.single.id, 'edit-date');
    expect(definitions.single.startDate, todayKey);
    final states = await container.reminders.findStates();
    expect(states, hasLength(1));
    expect(states.single.id, 'edit-date@$todayKey');
    expect(states.single.localDate, todayKey);
    expect(states.single.status, ReminderOccurrenceStatus.completed);
    expect(states.where((value) => value.localDate == yesterdayKey), isEmpty);
  });

  testWidgets('memo and all-day transitions update one reminder in place', (
    tester,
  ) async {
    final today = _dateKey(DateTime.now());
    await container.reminders.saveDefinition(
      _definition(
        id: 'edit-all-day',
        title: 'Transitions',
        startDate: today,
        note: 'before',
        allDay: false,
        time: '08:00',
        endTime: '09:00',
      ),
    );
    await _pumpPage(tester);
    await tester.tap(find.text('Transitions'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('reminder-editor-note-card')),
        matching: find.byType(TextField),
      ),
      'after',
    );
    await tester.tap(find.widgetWithText(SwitchListTile, '終日'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
    await tester.pumpAndSettle();

    var definitions = await container.reminders.findDefinitions();
    expect(definitions, hasLength(1));
    expect(definitions.single.id, 'edit-all-day');
    expect(definitions.single.note, 'after');
    expect(definitions.single.allDay, isTrue);
    expect(definitions.single.time, isNull);
    expect(definitions.single.endTime, isNull);

    await tester.tap(find.text('Transitions'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, '終日'));
    await tester.pumpAndSettle();
    await _enterTime(
      tester,
      find.byKey(const ValueKey('shared-date-time-終了-time')),
      hour: '10',
      minute: '30',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
    await tester.pumpAndSettle();

    definitions = await container.reminders.findDefinitions();
    expect(definitions, hasLength(1));
    expect(definitions.single.id, 'edit-all-day');
    expect(definitions.single.allDay, isFalse);
    expect(definitions.single.time, '09:00');
    expect(definitions.single.endTime, '10:30');
  });
}

Future<void> _pumpPage(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: RemindersPage()));
  await tester.pumpAndSettle();
}

Future<void> _swipeLeft(WidgetTester tester, Finder finder) async {
  await tester.drag(finder, const Offset(-500, 0));
  await tester.pumpAndSettle();
}

Future<void> _enterTime(
  WidgetTester tester,
  Finder tile, {
  required String hour,
  required String minute,
}) async {
  await tester.tap(tile);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('orbital-time-picker-keyboard')));
  await tester.pumpAndSettle();
  final fields = find.descendant(
    of: find.byType(OperationOrbitalTimePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.at(0), hour);
  await tester.enterText(fields.at(1), minute);
  await tester.tap(find.widgetWithText(FilledButton, 'OK'));
  await tester.pumpAndSettle();
}

class _RecordingTouchRippleAudio implements TouchRippleAudio {
  final played = <TouchFeedbackSound>[];

  @override
  void dispose() {}

  @override
  void prepare() {}

  @override
  void playFromUserGesture(TouchFeedbackSound sound) => played.add(sound);
}

ReminderDefinition _definition({
  required String id,
  String title = 'Single',
  required String startDate,
  ReminderRecurrence recurrence = ReminderRecurrence.none,
  String? note,
  bool allDay = true,
  String? time,
  String? endTime,
  List<int> notificationOffsetsMinutes = const [],
  DateTime? createdAt,
}) {
  final now = DateTime.now().toUtc();
  return ReminderDefinition(
    id: id,
    title: title,
    note: note,
    startDate: startDate,
    allDay: allDay,
    time: time,
    endTime: endTime,
    recurrence: recurrence,
    notificationOffsetsMinutes: notificationOffsetsMinutes,
    notificationTimeZone: 'Asia/Tokyo',
    active: true,
    createdAt: createdAt ?? now,
    updatedAt: now,
  );
}

String _dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

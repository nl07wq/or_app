import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:or_app/features/reminders/models/reminder_definition.dart';
import 'package:or_app/features/reminders/models/reminder_occurrence.dart';
import 'package:or_app/features/reminders/services/reminder_occurrence_service.dart';
import 'package:or_app/features/repositories/app_repository_container.dart';
import 'package:or_app/features/schedule/models/schedule_plan_revision.dart';
import 'package:or_app/features/schedule/models/schedule_record.dart';
import 'package:or_app/features/schedule/pages/calendar_page.dart';

import '../../repositories/indexed_db/fake_indexed_db_database.dart';

void main() {
  late AppRepositoryContainer container;

  setUp(() {
    container = AppRepositoryContainer.indexedDb(FakeIndexedDbDatabase());
    AppRepositoryRegistry.install(container);
  });

  tearDown(AppRepositoryRegistry.resetForTesting);

  testWidgets('WORK dial saves and reopens the normalized next-year midnight', (
    tester,
  ) async {
    final day = DateTime(2026, 12, 31);
    final stamp = DateTime.utc(2026, 12, 1);
    await container.schedules.save(
      ScheduleRecord(
        id: 'year-end-work',
        localDate: '2026-12-31',
        type: ScheduleType.work,
        title: 'Year-end work',
        startTime: '18:00',
        endTime: '23:15',
        createdAt: stamp,
        updatedAt: stamp,
      ),
    );
    await _pumpCalendar(tester, day);
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Year-end work'));
    final endTime = find.byKey(const ValueKey('shared-date-time-終了-time'));
    await tap(endTime);
    await tap(find.byKey(const ValueKey('orbital-time-picker-am')));
    final dial = find.byKey(const ValueKey('orbital-time-picker-dial'));
    await tester.tapAt(tester.getCenter(dial) - const Offset(0, 90));
    await tester.pump();
    await tap(find.byKey(const ValueKey('orbital-time-picker-next-day')));
    await tap(find.byKey(const ValueKey('orbital-time-picker-ok')));
    await tap(find.text('保存'));
    final saved = (await container.schedules.findAll()).single;
    expect(
      (saved.id, saved.startTime, saved.endTime, saved.endDate),
      ('year-end-work', '18:00', '00:15', '2027-01-01'),
    );
    await tap(find.text('Year-end work'));
    await tap(endTime);
    final readout = find.byKey(const ValueKey('orbital-time-picker-hour'));
    expect(
      find.descendant(of: readout, matching: find.text('24')),
      findsOneWidget,
    );
    await tap(find.text('CANCEL'));
    await tap(find.text('保存'));
    final reopened = (await container.schedules.findAll()).single;
    expect((reopened.endTime, reopened.endDate), ('00:15', '2027-01-01'));
  });

  for (final hasExcludedSeries in [false, true]) {
    testWidgets(
      'WORK reminder edit on 2026-12-15 with excluded series: $hasExcludedSeries',
      (tester) async {
        const date = '2026-12-15';
        final stamp = DateTime.utc(2026, 11, 1);
        await container.schedules.save(
          ScheduleRecord(
            id: 'middle-shift',
            localDate: date,
            type: ScheduleType.work,
            title: '中番勤務',
            startTime: '12:00',
            endTime: '18:00',
            breakDuration: '00:30',
            createdAt: stamp,
            updatedAt: stamp,
          ),
        );
        final before = (await container.schedules.findAll()).single;
        if (hasExcludedSeries) {
          // Model the existing records as restored by backup without a repository save.
          final database = FakeIndexedDbDatabase();
          database.seed('schedule_records', before.id, before.toRecord());
          for (final value in [
            ScheduleRecord(
              id: 'weekly',
              localDate: '2026-12-08',
              type: ScheduleType.work,
              title: 'Weekly shift',
              startTime: '08:00',
              recurrence: ReminderRecurrence.weekly,
              createdAt: stamp,
              updatedAt: stamp,
            ),
            ScheduleRecord(
              id: 'weekly@$date',
              localDate: date,
              type: ScheduleType.work,
              title: 'Weekly shift',
              seriesId: 'weekly',
              occurrenceDate: date,
              occurrenceExcluded: true,
              createdAt: stamp,
              updatedAt: stamp,
            ),
          ]) {
            database.seed('schedule_records', value.id, value.toRecord());
          }
          container = AppRepositoryContainer.indexedDb(database);
          AppRepositoryRegistry.resetForTesting();
          AppRepositoryRegistry.install(container);
        }
        final day = DateTime(2026, 12, 15);
        await _pumpCalendar(tester, day);
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await tap(find.text('中番勤務'));
        await tap(find.byKey(const ValueKey('calendar-notification-field')));
        await tap(
          find.byKey(const ValueKey('calendar-notification-preset-10')),
        );
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        await tap(find.text('保存'));
        expect(
          find.textContaining('A WORK schedule already exists'),
          findsNothing,
        );
        final updated = (await container.schedules.findAll()).singleWhere(
          (r) => r.id == before.id,
        );
        expect(updated.notificationOffsetsMinutes, [10]);
        expect(updated.createdAt, before.createdAt);
        expect(updated.startTime, '12:00');
        expect(updated.endTime, '18:00');
        expect(updated.breakDuration, '00:30');
      },
    );
  }

  testWidgets(
    'mounted Calendar reacts immediately to create edit date and delete',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final tomorrow = today.add(const Duration(days: 1));
      final todayKey = _dateKey(today);
      final tomorrowKey = _dateKey(tomorrow);
      final createdAt = DateTime.utc(2026, 10, 7);
      await container.schedules.save(
        ScheduleRecord(
          id: 'schedule-control',
          localDate: todayKey,
          type: ScheduleType.work,
          title: 'Schedule remains',
          allDay: true,
          createdAt: createdAt,
          updatedAt: createdAt,
        ),
      );
      await _pumpCalendar(tester, today);
      expect(find.text('Schedule remains'), findsOneWidget);
      expect(find.text('Live reminder'), findsNothing);

      await container.reminders.saveDefinition(
        _definition(
          id: 'live',
          title: 'Live reminder',
          startDate: todayKey,
          time: '09:15',
          createdAt: createdAt,
        ),
      );
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();

      expect(find.text('Live reminder'), findsOneWidget);
      expect(find.textContaining('09:15'), findsOneWidget);
      expect(
        find.byKey(ValueKey('calendar-timeline-marker-toggle-live@$todayKey')),
        findsOneWidget,
      );

      await container.reminders.saveDefinition(
        _definition(
          id: 'live',
          title: 'Live reminder',
          startDate: todayKey,
          time: '09:30',
          createdAt: createdAt,
        ),
      );
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();

      expect(find.textContaining('09:15'), findsNothing);
      expect(find.textContaining('09:30'), findsOneWidget);
      expect(find.text('Live reminder'), findsOneWidget);
      final edited = await container.reminders.findDefinitions();
      expect(edited, hasLength(1));
      expect(edited.single.id, 'live');

      await container.reminders.saveDefinition(
        _definition(
          id: 'live',
          title: 'Live reminder',
          startDate: tomorrowKey,
          time: '09:30',
          createdAt: createdAt,
        ),
      );
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();

      expect(find.text('Live reminder'), findsNothing);
      expect(find.text('Schedule remains'), findsOneWidget);
      await _selectCalendarDate(tester, tomorrowKey);
      expect(find.text('Live reminder'), findsOneWidget);
      expect(find.textContaining('09:30'), findsOneWidget);

      await container.reminders.deleteDefinition('live');
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();
      expect(find.text('Live reminder'), findsNothing);
      expect(
        find.byKey(
          ValueKey('calendar-timeline-marker-toggle-live@$tomorrowKey'),
        ),
        findsNothing,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: CalendarPage(
            key: const ValueKey('reloaded-calendar'),
            initialDate: tomorrow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Live reminder'), findsNothing);
      expect(await container.reminders.findDefinitions(), isEmpty);
    },
  );

  testWidgets(
    'completion and recurrence invalidation update a mounted Calendar range',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final tomorrow = today.add(const Duration(days: 1));
      final todayKey = _dateKey(today);
      final tomorrowKey = _dateKey(tomorrow);
      final createdAt = DateTime.utc(2026, 10, 7);
      var definition = _definition(
        id: 'daily-live',
        title: 'Daily live',
        startDate: todayKey,
        time: '10:00',
        recurrence: ReminderRecurrence.daily,
        createdAt: createdAt,
      );
      await container.reminders.saveDefinition(definition);
      await container.schedules.save(
        ScheduleRecord(
          id: 'tomorrow-schedule',
          localDate: tomorrowKey,
          type: ScheduleType.appointment,
          title: 'Tomorrow schedule',
          allDay: true,
          createdAt: createdAt,
          updatedAt: createdAt,
        ),
      );
      await _pumpCalendar(tester, today);

      final todayOccurrence = (await ReminderOccurrenceService(
        container.reminders,
      ).inRange(DateTimeRange(start: today, end: today))).single;
      await ReminderOccurrenceService(
        container.reminders,
      ).complete(todayOccurrence, DateTime.now());
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          ValueKey('calendar-timeline-marker-toggle-daily-live@$todayKey'),
        ),
        findsOneWidget,
      );
      expect(find.text('Daily live'), findsOneWidget);

      await _selectCalendarDate(tester, tomorrowKey);
      expect(find.text('Daily live'), findsOneWidget);
      expect(find.text('Tomorrow schedule'), findsOneWidget);

      definition = _definition(
        id: 'daily-live',
        title: 'Daily live',
        startDate: todayKey,
        time: '10:00',
        recurrence: ReminderRecurrence.none,
        createdAt: createdAt,
      );
      await container.reminders.saveDefinition(definition);
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();
      expect(find.text('Daily live'), findsNothing);
      expect(find.text('Tomorrow schedule'), findsOneWidget);

      await container.reminders.deleteDefinition('daily-live');
      notifySchedulePlanChanged();
      await tester.pumpAndSettle();
      expect(find.text('Tomorrow schedule'), findsOneWidget);
    },
  );

  testWidgets('Calendar TODAY projects incomplete past reminders once', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final tomorrow = today.add(const Duration(days: 1));
    final createdAt = DateTime.utc(2026, 10, 7);
    await container.reminders.saveDefinition(
      _definition(
        id: 'carryover',
        title: 'Carryover reminder',
        startDate: _dateKey(yesterday),
        time: '09:15',
        createdAt: createdAt,
      ),
    );

    await _pumpCalendar(tester, today);
    expect(find.text('Carryover reminder'), findsOneWidget);
    expect(find.textContaining('超過'), findsOneWidget);
    expect(find.textContaining(_dateKey(yesterday)), findsOneWidget);

    await _selectCalendarDate(tester, _dateKey(tomorrow));
    expect(find.text('Carryover reminder'), findsNothing);
    await _selectCalendarDate(tester, _dateKey(yesterday));
    expect(find.text('Carryover reminder'), findsOneWidget);
  });

  testWidgets('timeline markers toggle schedule and reminder completion', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final todayKey = _dateKey(today);
    final createdAt = DateTime.utc(2026, 10, 7);
    await container.schedules.save(
      ScheduleRecord(
        id: 'toggle-schedule',
        localDate: todayKey,
        type: ScheduleType.work,
        title: 'Toggle schedule',
        allDay: true,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
    await container.reminders.saveDefinition(
      _definition(
        id: 'toggle-reminder',
        title: 'Toggle reminder',
        startDate: todayKey,
        time: '09:00',
        createdAt: createdAt,
      ),
    );
    await _pumpCalendar(tester, today);

    final scheduleMarker = find.byKey(
      const ValueKey('calendar-timeline-marker-toggle-toggle-schedule'),
    );
    await tester.ensureVisible(scheduleMarker);
    await tester.tap(scheduleMarker);
    await tester.pumpAndSettle();
    expect((await container.schedules.findAll()).single.completed, isTrue);
    expect(
      tester.widget<Text>(find.text('Toggle schedule')).style?.decoration,
      TextDecoration.lineThrough,
    );

    final reminderId = 'toggle-reminder@$todayKey';
    final reminderMarker = find.byKey(
      ValueKey('calendar-timeline-marker-toggle-$reminderId'),
    );
    await tester.ensureVisible(reminderMarker);
    await tester.tap(reminderMarker);
    await tester.pumpAndSettle();
    final occurrence = (await ReminderOccurrenceService(
      container.reminders,
    ).inRange(DateTimeRange(start: today, end: today))).single;
    expect(occurrence.status, ReminderOccurrenceStatus.completed);

    await tester.ensureVisible(scheduleMarker);
    await tester.tap(scheduleMarker);
    await tester.pumpAndSettle();
    expect((await container.schedules.findAll()).single.completed, isFalse);
  });
}

Future<void> _pumpCalendar(WidgetTester tester, DateTime initialDate) async {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: CalendarPage(initialDate: initialDate)),
  );
  await tester.pumpAndSettle();
}

Future<void> _selectCalendarDate(WidgetTester tester, String dateKey) async {
  final day = find.byKey(ValueKey('calendar-day-$dateKey'));
  final target = find.ancestor(of: day, matching: find.byType(InkWell)).last;
  await tester.tap(target);
  await tester.pumpAndSettle();
}

ReminderDefinition _definition({
  required String id,
  required String title,
  required String startDate,
  required String time,
  required DateTime createdAt,
  ReminderRecurrence recurrence = ReminderRecurrence.none,
}) => ReminderDefinition(
  id: id,
  title: title,
  startDate: startDate,
  allDay: false,
  time: time,
  recurrence: recurrence,
  notificationOffsetsMinutes: const [5],
  notificationTimeZone: 'Asia/Tokyo',
  active: true,
  createdAt: createdAt,
  updatedAt: DateTime.now().toUtc(),
);

String _dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

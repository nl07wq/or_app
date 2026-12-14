import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/models/operation_civil_time.dart';
import '../../../reminders/repository/reminder_repository.dart';
import '../../../reminders/services/reminder_occurrence_service.dart';
import '../../../schedule/models/schedule_record.dart';
import '../../../schedule/repository/schedule_repository.dart';
import '../../../schedule/services/schedule_recurrence_service.dart';

enum CommandEventKind { work, schedule, reminder }

String commandDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${commandTwo(date.month)}-${commandTwo(date.day)}';

String commandTwo(int value) => value.toString().padLeft(2, '0');

double commandTimeX(num minutes) => 43 + 274 * minutes / 1440;

class CommandEvent {
  const CommandEvent({
    required this.id,
    required this.title,
    required this.kind,
    this.start,
    this.end,
    this.allDay = false,
    this.completed = false,
  });

  final String id, title;
  final CommandEventKind kind;
  // Minutes relative to the selected civil date. Keep uncut endpoints.
  final int? start, end;
  final bool allDay, completed;

  bool get interval => start != null && end != null && end! > start!;
  bool get timed => !allDay && start != null;
  String get shortTime => allDay
      ? 'ALL DAY'
      : start == null
      ? 'UNTIMED'
      : _clock(start!);
  String? get fullInterval =>
      interval ? '${_clock(start!)}–${_clock(end!)}' : null;

  String get visualKey => '$id:${kind.name}:$start:$end:$title:$allDay';

  static String _clock(int minutes) => minutes < 0
      ? '${OperationCivilTime.formatClock((minutes % 1440) ~/ 60, minutes % 60)} −${(-minutes / 1440).ceil()}d'
      : OperationCivilTime.formatClock(minutes ~/ 60, minutes % 60);

  static CommandEvent? fromSchedule(ScheduleRecord record, DateTime day) {
    final date = DateTime.tryParse(record.localDate);
    if (date == null) return null;
    final dayOffset = OperationCivilTime.calendarDaysBetween(day, date);
    final kind = record.kind == ScheduleEntryKind.reminder
        ? CommandEventKind.reminder
        : record.type == ScheduleType.work
        ? CommandEventKind.work
        : CommandEventKind.schedule;
    final start = _parse(record.startTime);
    final end = _parse(record.endTime);
    final endDate = DateTime.tryParse(record.endDate ?? '');
    if (record.allDay) {
      if (dayOffset > 0 ||
          (dayOffset < 0 &&
              (endDate == null ||
                  OperationCivilTime.calendarDaysBetween(day, endDate) < 0))) {
        return null;
      }
      return CommandEvent(
        id: record.id,
        title: record.title,
        kind: kind,
        allDay: true,
        completed: record.completed,
      );
    }
    final from = start == null
        ? null
        : 1440 * dayOffset + start.minutesFromBaseDate;
    final to = start == null || end == null
        ? null
        : 1440 * dayOffset + _relativeEnd(start, end, date, endDate);
    if (from == null
        ? dayOffset != 0
        : (to != null && to > from
              ? (from >= 1440 || to <= 0)
              : (from < 0 || from >= 1440))) {
      return null;
    }
    return CommandEvent(
      id: record.id,
      title: record.title,
      kind: kind,
      start: from,
      end: to,
      completed: record.completed,
    );
  }

  static int lookback(ScheduleRecord record) {
    final date = DateTime.tryParse(record.localDate);
    if (date == null || record.kind == ScheduleEntryKind.reminder) return 0;
    final endDate = DateTime.tryParse(record.endDate ?? '');
    if (record.allDay) {
      return endDate == null
          ? 0
          : math.max(0, OperationCivilTime.calendarDaysBetween(date, endDate));
    }
    final start = _parse(record.startTime);
    final end = _parse(record.endTime);
    return start == null || end == null
        ? 0
        : math.max(0, (_relativeEnd(start, end, date, endDate) - 1) ~/ 1440);
  }

  static OperationCivilTime? _parse(String? value) =>
      value == null ? null : OperationCivilTime.tryParse(value, maxHour: 99);

  static int _relativeEnd(
    OperationCivilTime start,
    OperationCivilTime end,
    DateTime startDate,
    DateTime? endDate,
  ) {
    if (endDate != null) {
      final days = OperationCivilTime.calendarDaysBetween(startDate, endDate);
      return 1440 * days + end.hourOfDay * 60 + end.minute;
    }
    return end.minutesFromBaseDate +
        (OperationCivilTime.infersNextDay(start, end) ? 1440 : 0);
  }
}

/// Canonical occurrence resolution with enough look-back to include intervals
/// that started earlier and still intersect the selected civil day.
Future<List<CommandEvent>> loadCommandEvents(
  String selected,
  ScheduleRepository schedules,
  ReminderRepository reminders,
) async {
  final day = DateTime.tryParse(selected);
  if (day == null) return const [];
  final persisted = await schedules.findAll();
  final lookback = persisted.fold<int>(
    0,
    (days, record) => math.max(days, CommandEvent.lookback(record)),
  );
  final projected = ScheduleRecurrenceService.project(
    persisted,
    DateTimeRange(
      start: OperationCivilTime.addCalendarDays(day, -lookback),
      end: day,
    ),
  );
  final dayReminders = await ReminderOccurrenceService(
    reminders,
  ).inRange(DateTimeRange(start: day, end: day), includeCompleted: false);
  final items = <String, CommandEvent>{};
  for (final record in projected.where(
    (r) => r.kind == ScheduleEntryKind.schedule,
  )) {
    final item = CommandEvent.fromSchedule(record, day);
    if (item != null) items['schedule:${item.id}'] = item;
  }
  for (final occurrence in dayReminders) {
    final definition = occurrence.definition;
    final time = definition.time;
    items['reminder:${occurrence.id}'] = CommandEvent(
      id: 'reminder:${occurrence.id}',
      title: definition.title,
      kind: CommandEventKind.reminder,
      allDay: definition.allDay,
      start: time == null
          ? null
          : OperationCivilTime.tryParse(time)?.minutesFromBaseDate,
    );
  }
  return List.unmodifiable(items.values.toList()..sort(compareCommandEvents));
}

int compareCommandEvents(CommandEvent a, CommandEvent b) {
  int rank(CommandEvent item) => item.allDay
      ? 0
      : item.timed
      ? 1
      : 2;
  final group = rank(a).compareTo(rank(b));
  if (group != 0) return group;
  final start = (a.start ?? 0).compareTo(b.start ?? 0);
  if (start != 0) return start;
  final end = (a.end ?? a.start ?? 0).compareTo(b.end ?? b.start ?? 0);
  return end == 0 ? a.id.compareTo(b.id) : end;
}

class CommandGrid {
  CommandGrid(List<CommandEvent> events) {
    for (final kind in CommandEventKind.values) {
      final group =
          events.where((event) => event.timed && event.kind == kind).toList()
            ..sort(compareCommandEvents);
      final lanes = <double>[];
      final base = laneCount;
      for (final event in group) {
        final start = commandTimeX(event.start!.clamp(0, 1440));
        final end = event.interval
            ? commandTimeX(event.end!.clamp(0, 1440))
            : start;
        final left = event.interval ? start : start - 3;
        final right = event.interval ? end : end + 3;
        final lane = lanes.indexWhere((used) => left >= used);
        if (lane < 0) {
          placements.add((event: event, lane: base + lanes.length));
          lanes.add(right);
        } else {
          placements.add((event: event, lane: base + lane));
          lanes[lane] = right;
        }
      }
      laneCount += math.max(1, lanes.length);
    }
    final work =
        events
            .where(
              (e) => e.kind == CommandEventKind.work && e.timed && e.interval,
            )
            .toList()
          ..sort(compareCommandEvents);
    var end = 0;
    for (final event in work) {
      final next = event.end!.clamp(0, 1440);
      workMinutes += math.max(
        0,
        next - math.max(end, event.start!.clamp(0, 1440)),
      );
      end = math.max(end, next);
    }
  }
  final placements = <({CommandEvent event, int lane})>[];
  int laneCount = 0;
  int workMinutes = 0;
}

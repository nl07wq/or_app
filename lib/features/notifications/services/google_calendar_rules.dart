import '../../reminders/models/reminder_definition.dart';
import '../../reminders/models/reminder_occurrence.dart';
import '../../schedule/models/schedule_record.dart';
import '../models/notification_configuration.dart';

/// Sends only the fields needed to continue the opted-in notification horizon.
Map<String, Object?> googleCalendarRules({
  required List<ScheduleRecord> schedules,
  required List<ReminderDefinition> reminders,
  required List<ReminderOccurrenceState> states,
  required DateTime through,
  required NotificationPrivacyMode privacy,
}) {
  final visible = privacy == NotificationPrivacyMode.titleVisible;
  final series = {
    for (final entry in schedules)
      if (entry.isRecurringSeries &&
          !entry.completed &&
          entry.notificationOffsetsMinutes.isNotEmpty)
        entry.effectiveSeriesId,
    for (final entry in schedules)
      if (entry.isOccurrenceOverride &&
          !entry.occurrenceExcluded &&
          !entry.completed &&
          entry.notificationOffsetsMinutes.isNotEmpty)
        entry.effectiveSeriesId,
  };
  final reminderIds = {
    for (final reminder in reminders)
      if ((reminder.active || reminder.retiredAt != null) &&
          reminder.notificationOffsetsMinutes.isNotEmpty)
        reminder.id,
  };
  String key(DateTime date) => date.toIso8601String().split('T').first;
  final anchor = key(through);
  String clock(String value) => value.padLeft(5, '0');
  List<int> ordinal(List<int> values, int? fallback) =>
      values.isNotEmpty ? values : [?fallback];

  return {
    'v': 1,
    'through': anchor,
    'privacy': privacy.name,
    'schedules': [
      for (final s in schedules)
        if ((s.isRecurringSeries && series.contains(s.effectiveSeriesId)) ||
            (s.isOccurrenceOverride &&
                series.contains(s.effectiveSeriesId) &&
                (s.occurrenceDate!.compareTo(anchor) > 0 ||
                    s.localDate.compareTo(anchor) > 0)) ||
            (!s.isRecurringSeries &&
                !s.isOccurrenceOverride &&
                !s.completed &&
                s.notificationOffsetsMinutes.isNotEmpty &&
                s.localDate.compareTo(anchor) > 0))
          {
            'id': s.id,
            'date': s.localDate,
            'recurrence': s.recurrence.name,
            if (s.seriesId != null) 'series': s.seriesId,
            if (s.occurrenceDate != null) 'original': s.occurrenceDate,
            if (s.occurrenceExcluded) 'excluded': true,
            if (s.recurrenceEnd != null) 'until': s.recurrenceEnd,
            'weekdays': s.recurrenceWeekdays,
            'monthDays': s.recurrenceMonthDays,
            'monthWeeks': ordinal(
              s.recurrenceMonthWeeks,
              s.recurrenceMonthWeek,
            ),
            if (s.recurrenceMonthEnd) 'monthEnd': true,
            if (s.allDay) 'allDay': true,
            if (s.startTime != null) 'time': clock(s.startTime!),
            if (visible && s.endTime != null) 'endTime': clock(s.endTime!),
            if (visible && s.endDate != null) 'endDate': s.endDate,
            if (visible) 'title': s.title,
            'offsets': s.completed
                ? const <int>[]
                : s.notificationOffsetsMinutes,
          },
    ],
    'reminders': [
      for (final r in reminders)
        if (reminderIds.contains(r.id) &&
            (r.recurrence != ReminderRecurrence.none ||
                r.startDate.compareTo(anchor) > 0))
          {
            'id': r.id,
            'date': r.startDate,
            'recurrence': r.recurrence.name,
            if (r.recurrenceEnd != null) 'until': r.recurrenceEnd,
            'weekdays': r.weekdays,
            'monthDays': r.monthDays,
            'monthWeeks': ordinal(r.monthWeeks, r.monthWeek),
            if (r.monthEnd) 'monthEnd': true,
            if (r.allDay) 'allDay': true,
            if (r.time != null) 'time': clock(r.time!),
            if (visible && r.endTime != null) 'endTime': clock(r.endTime!),
            if (visible) 'title': r.title,
            if (!r.active) 'inactive': true,
            if (r.effectiveFrom != null)
              'effective': r.effectiveFrom!.toUtc().toIso8601String(),
            if (r.retiredAt != null)
              'retired': r.retiredAt!.toUtc().toIso8601String(),
            // Boundary comparisons in the existing resolver use local wall
            // time. Store the boundary's civil offset, not the user's zone ID.
            if (r.effectiveFrom != null)
              'effectiveOffset': r.effectiveFrom!
                  .toLocal()
                  .timeZoneOffset
                  .inMinutes,
            if (r.retiredAt != null)
              'retiredOffset': r.retiredAt!.toLocal().timeZoneOffset.inMinutes,
            'offsets': r.notificationOffsetsMinutes,
          },
    ],
    'blocked': [
      for (final state in states)
        if (reminderIds.contains(state.definitionId) &&
            state.localDate.compareTo(anchor) > 0 &&
            state.status != ReminderOccurrenceStatus.pending)
          state.id,
    ],
  };
}

import 'package:flutter/material.dart';

import '../../../core/repositories/morning_repository.dart';
import '../../../core/models/work_type.dart';
import '../../repositories/app_repository_container.dart';
import '../../schedule/models/schedule_record.dart';
import '../../schedule/services/schedule_recurrence_service.dart';
import '../../status/services/status_latest_valid_values_resolver.dart';
import '../models/morning_initial_values.dart';

class MorningFactInitializer {
  const MorningFactInitializer();

  Future<MorningInitialValues> initialize({String? beforeOrOnLocalDate}) async {
    try {
      final records = await MorningRepository.getAll();
      if (records.isEmpty) {
        return MorningInitialValues(
          weight: '',
          bodyFat: '',
          sleep: '',
          sleepScore: '',
        );
      }
      final values = StatusLatestValidValuesResolver.resolve(
        records,
        beforeOrOnLocalDate: beforeOrOnLocalDate,
      );

      return MorningInitialValues(
        weight: values.weight?.value.toString() ?? '',
        bodyFat: values.bodyFat?.value.toString() ?? '',
        sleep: values.sleepHours == null
            ? ''
            : _formatTime(values.sleepHours!.value),
        sleepScore: values.sleepScore?.value.toString() ?? '',
        hasPreviousRecord: true,
      );
    } catch (_) {
      return const MorningInitialValues.empty();
    }
  }

  Future<({WorkType type, String start, String end, String rest})?>
  scheduledWorkFor(String localDate) async {
    if (!AppRepositoryRegistry.hasContainer) return null;
    final date = DateTime.parse(localDate);
    final service = ScheduleRecurrenceService(
      AppRepositoryRegistry.container.schedules,
    );
    final work = (await service.inRange(DateTimeRange(start: date, end: date)))
        .where(
          (record) =>
              record.localDate == localDate &&
              record.kind == ScheduleEntryKind.schedule &&
              record.type == ScheduleType.work,
        )
        .toList();
    if (work.length != 1) return null;
    final shift = work.single;
    // Calendar has no holiday field. Only map an explicit all-day 公休日
    // entry. An all-day shift, a national holiday, or no shift is ambiguous.
    if (shift.allDay && shift.title.trim() == WorkType.holiday.label) {
      return (type: WorkType.holiday, start: '', end: '', rest: '');
    }
    return (
      type: WorkType.work,
      start: shift.startTime ?? '',
      end: shift.endTime ?? '',
      rest: shift.breakDuration ?? '',
    );
  }

  String _formatTime(double hours) {
    final totalMinutes = (hours * 60).round();
    final hour = totalMinutes ~/ 60;
    final minute = totalMinutes % 60;
    return '$hour:${minute.toString().padLeft(2, '0')}';
  }
}

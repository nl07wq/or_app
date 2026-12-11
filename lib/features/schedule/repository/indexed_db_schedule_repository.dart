import 'package:flutter/material.dart';

import '../../../data/indexed_db/indexed_db_database_contract.dart';
import '../../../data/indexed_db/indexed_db_store_names.dart';
import '../../notifications/models/notification_time_zone.dart';
import '../../repositories/repository_exception.dart';
import '../models/schedule_record.dart';
import '../services/schedule_recurrence_service.dart';
import 'schedule_repository.dart';

class IndexedDbScheduleRepository implements ScheduleRepository {
  IndexedDbScheduleRepository(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final IndexedDbDatabase _database;
  final DateTime Function() _now;

  @override
  Future<List<ScheduleRecord>> findAll() => _all();

  @override
  Future<List<ScheduleRecord>> findForDate(String localDate) async =>
      (await _all()).where((record) => record.localDate == localDate).toList();

  @override
  Future<List<ScheduleRecord>> findForMonth(DateTime month) async {
    final prefix =
        '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';
    return (await _all())
        .where((record) => record.localDate.startsWith(prefix))
        .toList();
  }

  @override
  Future<ScheduleRecord?> findWorkForDate(String localDate) async {
    final work = (await findForDate(localDate))
        .where(
          (record) =>
              record.kind == ScheduleEntryKind.schedule &&
              record.type == ScheduleType.work,
        )
        .toList();
    if (work.length > 1) {
      throw StateError('Multiple WORK schedules exist for $localDate.');
    }
    return work.isEmpty ? null : work.single;
  }

  @override
  Future<void> save(ScheduleRecord record) => saveChanges([record], const []);

  @override
  Future<void> saveChanges(
    List<ScheduleRecord> records,
    List<String> removedIds,
  ) async {
    for (final record in records) {
      if (record.title.trim().isEmpty) {
        throw ArgumentError.value(record.title, 'title');
      }
    }
    try {
      await _database.runTransaction<void>(
        storeNames: const [IndexedDbStoreNames.scheduleRecords],
        mode: IndexedDbTransactionMode.readWrite,
        action: (transaction) async {
          final existing = {
            for (final raw in await transaction.findAll(
              IndexedDbStoreNames.scheduleRecords,
            ))
              raw['id'] as String: ScheduleRecord.fromRecord(raw),
          };
          final next = {...existing};
          for (final id in removedIds) {
            next.remove(id);
          }
          for (final record in records) {
            next[record.id] = record;
          }
          _validateWork(next.values.toList(), records);
          final timestamp = _now().toUtc().toIso8601String();
          for (final id in removedIds) {
            await transaction.deleteById(
              IndexedDbStoreNames.scheduleRecords,
              id,
            );
          }
          for (final record in records) {
            await transaction.put(IndexedDbStoreNames.scheduleRecords, {
              ...record.toRecord(),
              'title': record.title.trim(),
              'notificationTimeZone': normalizeNotificationTimeZone(
                record.notificationTimeZone,
              ),
              'createdAt':
                  existing[record.id]?.createdAt.toUtc().toIso8601String() ??
                  timestamp,
              'updatedAt': timestamp,
            });
          }
        },
      );
    } catch (error) {
      throw RepositoryException(operation: 'schedule.save', cause: error);
    }
  }

  bool _isWorkSchedule(ScheduleRecord value) =>
      value.kind == ScheduleEntryKind.schedule &&
      value.type == ScheduleType.work;

  void _validateWork(
    List<ScheduleRecord> records,
    List<ScheduleRecord> changed,
  ) {
    final overrideParents = records
        .where(
          (record) =>
              record.isOccurrenceOverride &&
              _isWorkSchedule(record) &&
              !record.occurrenceExcluded,
        )
        .map((record) => record.effectiveSeriesId)
        .toSet();
    final work = changed.where(
      (record) =>
          !record.occurrenceExcluded &&
          (_isWorkSchedule(record) ||
              (record.isRecurringSeries &&
                  overrideParents.contains(record.effectiveSeriesId))),
    );
    if (work.isEmpty) return;

    final relevant = records
        .where(
          (record) =>
              _isWorkSchedule(record) ||
              record.isOccurrenceOverride ||
              (record.isRecurringSeries &&
                  overrideParents.contains(record.effectiveSeriesId)),
        )
        .toList();
    final changedIds = work.map((record) => record.id).toSet();
    final seriesIds = work
        .where((record) => record.isRecurringSeries)
        .map((record) => record.effectiveSeriesId)
        .toSet();

    void validateRange(DateTimeRange range) {
      final byDate = <String, List<ScheduleRecord>>{};
      for (final record in ScheduleRecurrenceService.project(relevant, range)) {
        if (_isWorkSchedule(record)) {
          (byDate[record.localDate] ??= []).add(record);
        }
      }
      for (final group in byDate.values) {
        if (group.length > 1 &&
            group.any(
              (record) =>
                  changedIds.contains(record.id) ||
                  seriesIds.contains(record.effectiveSeriesId),
            )) {
          throw StateError('A WORK schedule already exists for this date.');
        }
      }
    }

    // Explicit dates remain checked even beyond the series overlap horizon.
    final explicitDates = {
      for (final record in work)
        if (!record.isRecurringSeries) record.localDate,
      if (seriesIds.isNotEmpty)
        for (final record in relevant)
          if (!record.isRecurringSeries) record.localDate,
    };
    for (final key in explicitDates) {
      final date = DateTime.parse(key);
      validateRange(DateTimeRange(start: date, end: date));
    }
    if (seriesIds.isEmpty) return;
    final series = relevant
        .where((record) => record.isRecurringSeries)
        .toList();
    // Retain the existing bounded comparison for open-ended recurrence rules.
    for (final candidate in work.where((record) => record.isRecurringSeries)) {
      for (final other in series) {
        if (candidate.id == other.id) continue;
        final start = DateTime.parse(
          candidate.localDate.compareTo(other.localDate) >= 0
              ? candidate.localDate
              : other.localDate,
        );
        final horizon = start.add(const Duration(days: 366 * 8));
        final candidateEnd = candidate.recurrenceEnd == null
            ? horizon
            : DateTime.parse(candidate.recurrenceEnd!);
        final otherEnd = other.recurrenceEnd == null
            ? horizon
            : DateTime.parse(other.recurrenceEnd!);
        final end = candidateEnd.isBefore(otherEnd) ? candidateEnd : otherEnd;
        if (!end.isBefore(start)) {
          validateRange(DateTimeRange(start: start, end: end));
        }
      }
    }
  }

  @override
  Future<void> delete(String id) =>
      _database.deleteById(IndexedDbStoreNames.scheduleRecords, id);

  Future<List<ScheduleRecord>> _all() async {
    try {
      final records = (await _database.findAll(
        IndexedDbStoreNames.scheduleRecords,
      )).map(ScheduleRecord.fromRecord).toList();
      records.sort(
        (a, b) => a.localDate == b.localDate
            ? a.id.compareTo(b.id)
            : a.localDate.compareTo(b.localDate),
      );
      return List.unmodifiable(records);
    } catch (error) {
      throw RepositoryException(operation: 'schedule.read', cause: error);
    }
  }
}

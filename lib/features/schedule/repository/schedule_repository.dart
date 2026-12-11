import '../models/schedule_record.dart';

abstract interface class ScheduleRepository {
  Future<List<ScheduleRecord>> findAll();
  Future<List<ScheduleRecord>> findForDate(String localDate);
  Future<List<ScheduleRecord>> findForMonth(DateTime month);
  Future<ScheduleRecord?> findWorkForDate(String localDate);
  Future<void> save(ScheduleRecord record);

  /// Commits a scoped series edit and its override removals atomically.
  Future<void> saveChanges(
    List<ScheduleRecord> records,
    List<String> removedIds,
  );
  Future<void> delete(String id);
}

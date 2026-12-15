import '../../../data/indexed_db/indexed_db_store_names.dart';
import '../../coffee/coffee_repository.dart';
import '../../activity/models/persisted_activity_record.dart';
import '../../daily_log_confirmation/models/persisted_daily_log_confirmation_record.dart';
import '../../daily_aggregate/models/daily_aggregate_v1.dart';
import '../../food/models/persisted_food_record.dart';
import '../../food/models/persisted_daily_meal_v2_record.dart';
import '../../food/models/food_catalog_models.dart';
import '../../food/models/recipe_models_v2.dart';
import '../../food/models/food_meal_master_models.dart';
import '../../food/services/food_v2_canonical_service.dart';
import '../../status/models/persisted_status_record.dart';
import '../../schedule/models/schedule_record.dart';
import '../../reminders/models/reminder_definition.dart';
import '../../reminders/models/reminder_occurrence.dart';
import '../../notifications/models/notification_time_zone.dart';
import '../../training/models/persisted_custom_training_exercise_record.dart';
import '../../training/models/persisted_training_record.dart';
import '../../training/models/custom_training_equipment.dart';
import '../../training/services/exercise_name_localization.dart';
import '../../training_analysis/models/training_analysis_report.dart';
import '../../periodic_report/models/periodic_report.dart';
import '../../operation_date/models/operation_state.dart';
import '../../operation_sync/models/operation_sync_history.dart';
import '../../report_sync/models/morning_brief_record.dart';
import '../../report_sync/models/daily_debrief_record.dart';
import '../../report_sync/models/report_sync_history.dart';
import '../../legacy_archive/models/dns_archive_models.dart';
import '../../system/models/profile_model.dart';
import '../models/backup_package.dart';
import 'backup_canonical_codec.dart';
import 'backup_schema_diagnostics.dart';

abstract final class BackupStoreRegistry {
  static const stores = <String, String>{
    BackupSections.coffeeLab: IndexedDbStoreNames.coffeeLab,
    BackupSections.status: IndexedDbStoreNames.statusRecords,
    BackupSections.activity: IndexedDbStoreNames.activityRecords,
    BackupSections.food: IndexedDbStoreNames.foodRecords,
    BackupSections.training: IndexedDbStoreNames.trainingRecords,
    BackupSections.confirmations: IndexedDbStoreNames.dailyLogConfirmations,
    BackupSections.customExercises: IndexedDbStoreNames.customTrainingExercises,
    BackupSections.customEquipment: IndexedDbStoreNames.customTrainingEquipment,
    BackupSections.operationState: IndexedDbStoreNames.operationState,
    BackupSections.foodCatalog: IndexedDbStoreNames.foodCatalogRecords,
    BackupSections.foodRecipes: IndexedDbStoreNames.foodRecipeRecords,
    BackupSections.foodMealMasters: IndexedDbStoreNames.foodMealMasterRecords,
    BackupSections.operationSyncHistory:
        IndexedDbStoreNames.operationSyncHistory,
    BackupSections.morningBriefRecords: IndexedDbStoreNames.morningBriefRecords,
    BackupSections.dailyDebriefRecords: IndexedDbStoreNames.dailyDebriefRecords,
    BackupSections.reportSyncHistory: IndexedDbStoreNames.reportSyncHistory,
    BackupSections.trainingAnalysisReportRecords:
        IndexedDbStoreNames.trainingAnalysisReportRecords,
    BackupSections.periodicReportRecords:
        IndexedDbStoreNames.periodicReportRecords,
    BackupSections.legacyDailySummaryRecords:
        IndexedDbStoreNames.legacyDailySummaryRecords,
    BackupSections.profile: IndexedDbStoreNames.profileRecords,
    BackupSections.dailyAggregateRecords:
        IndexedDbStoreNames.dailyAggregateRecords,
    BackupSections.schedules: IndexedDbStoreNames.scheduleRecords,
    BackupSections.reminderDefinitions: IndexedDbStoreNames.reminderDefinitions,
    BackupSections.reminderOccurrenceStates:
        IndexedDbStoreNames.reminderOccurrenceStates,
  };

  static void validateRecord(String section, Map<String, Object?> record) {
    switch (section) {
      case BackupSections.coffeeLab:
        CoffeeRepository.validate(record);
      case BackupSections.status:
        PersistedStatusRecord.fromRecord(record);
      case BackupSections.activity:
        PersistedActivityRecord.fromRecord(record);
      case BackupSections.food:
        if (record['recordVersion'] == 2) {
          PersistedDailyMealV2Record.fromRecord(record);
        } else {
          PersistedFoodRecord.fromRecord(record);
        }
      case BackupSections.training:
        PersistedTrainingRecord.fromRecord(record);
      case BackupSections.confirmations:
        PersistedDailyLogConfirmationRecord.fromRecord(record);
      case BackupSections.customExercises:
        PersistedCustomTrainingExerciseRecord.fromRecord(record);
      case BackupSections.customEquipment:
        CustomTrainingEquipment.fromRecord(record);
      case BackupSections.operationState:
        OperationState.fromRecord(record);
      case BackupSections.foodCatalog:
        FoodCatalogEntry.fromJson(record);
      case BackupSections.foodRecipes:
        FoodRecipeDefinition.fromJson(record);
      case BackupSections.foodMealMasters:
        FoodMealMaster.fromJson(record);
      case BackupSections.operationSyncHistory:
        validateOperationSyncStoredRecord(record);
      case BackupSections.morningBriefRecords:
        MorningBriefRecord.fromRecord(record);
      case BackupSections.dailyDebriefRecords:
        DailyDebriefRecord.fromRecord(record);
      case BackupSections.reportSyncHistory:
        ReportSyncHistory.fromRecord(record);
      case BackupSections.trainingAnalysisReportRecords:
        TrainingAnalysisReport.fromRecord(record);
      case BackupSections.periodicReportRecords:
        PeriodicReportRecord.fromRecord(record);
      case BackupSections.legacyDailySummaryRecords:
        LegacyDailySummaryRecord.fromRecord(record);
      case BackupSections.profile:
        ProfileModel.fromBackupRecord(record);
      case BackupSections.dailyAggregateRecords:
        DailyAggregateV1.fromJson(record);
      case BackupSections.schedules:
        ScheduleRecord.fromRecord(record);
      case BackupSections.reminderDefinitions:
        ReminderDefinition.fromRecord(record);
      case BackupSections.reminderOccurrenceStates:
        ReminderOccurrenceState.fromRecord(record);
      default:
        throw BackupException('unknown_section', 'Unknown section: $section.');
    }
  }

  static List<Map<String, Object?>> validateAndSort(
    String section,
    Iterable<Map<String, Object?>> records,
  ) {
    final result = <Map<String, Object?>>[];
    final ids = <String>{};
    final canonicalDates = <String>{};
    final normalizedNames = <String>{};
    final historicalEquipment = <String>{};
    for (final source in records) {
      final record = _deepCopyMap(source);
      try {
        validateRecord(section, record);
      } catch (error) {
        throw BackupRecordValidationException(
          BackupSchemaDiagnostics.forRecord(
            section: section,
            store: stores[section],
            record: record,
            validationStage: 'record_schema_validation',
            validationSubstage: 'record_parser',
            failureCategory: _failureCategory(error),
          ),
        );
      }
      final id = recordId(section, record);
      if (!ids.add(id)) {
        throw BackupException(
          'duplicate_id',
          '$section contains duplicate ID $id.',
        );
      }
      final canonicalDate = record['canonicalDate'];
      if ((section == BackupSections.status ||
              section == BackupSections.activity) &&
          canonicalDate is String) {
        if (!canonicalDates.add(canonicalDate)) {
          throw BackupException(
            'unique_index_conflict',
            '$section contains duplicate canonicalDate $canonicalDate.',
          );
        }
      }
      if (section == BackupSections.customExercises) {
        final exercise = PersistedCustomTrainingExerciseRecord.fromRecord(
          record,
        );
        final names = {
          exercise.normalizedName,
          ...exercise.data.previousNames.map(exerciseIdentityKey),
        };
        for (final name in names) {
          if (!normalizedNames.add(name)) {
            throw BackupException(
              'unique_index_conflict',
              '$section contains conflicting exercise identity $name.',
            );
          }
        }
      }
      if (section == BackupSections.customEquipment) {
        final equipment = CustomTrainingEquipment.fromRecord(record);
        for (final occurrence in equipment.historicalOccurrences) {
          if (!historicalEquipment.add(occurrence)) {
            throw const BackupException(
              'unique_index_conflict',
              'The same historical equipment occurrence has multiple masters.',
            );
          }
        }
      }
      result.add(record);
    }
    if (section == BackupSections.profile && result.length != 1) {
      throw const BackupException(
        'invalid_record',
        'Profile section must contain exactly one record.',
      );
    }
    result.sort((a, b) => _sortKey(section, a).compareTo(_sortKey(section, b)));
    return List.unmodifiable(result);
  }

  static String _sortKey(String section, Map<String, Object?> record) {
    final id = recordId(section, record);
    return switch (section) {
      BackupSections.status || BackupSections.activity =>
        '${record['localDate']}\u0000'
            '${record['recordKind'] == 'canonical' ? '0' : '1'}\u0000$id',
      BackupSections.food =>
        '${record['localDate']}\u0000${record['createdAt']}\u0000$id',
      BackupSections.training =>
        '${record['localDate']}\u0000'
            '${(record['data'] as Map)['date']}\u0000$id',
      BackupSections.confirmations => '${record['localDate']}\u0000$id',
      BackupSections.customExercises => '${record['normalizedName']}\u0000$id',
      BackupSections.operationState => id.toString(),
      BackupSections.foodCatalog ||
      BackupSections.foodRecipes ||
      BackupSections.foodMealMasters => id,
      BackupSections.operationSyncHistory =>
        '${record['completedAt']}\u0000$id',
      BackupSections.morningBriefRecords ||
      BackupSections.dailyDebriefRecords => '${record['localDate']}\u0000$id',
      BackupSections.reportSyncHistory => '${record['completedAt']}\u0000$id',
      BackupSections.trainingAnalysisReportRecords =>
        '${record['operationDate']}\u0000$id',
      BackupSections.periodicReportRecords =>
        '${record['periodStart']}\u0000$id',
      BackupSections.legacyDailySummaryRecords =>
        '${record['localDate']}\u0000$id',
      BackupSections.profile => id,
      BackupSections.dailyAggregateRecords => record['operationDate'] as String,
      BackupSections.schedules => '${record['localDate']}\u0000${record['id']}',
      BackupSections.reminderDefinitions =>
        '${record['startDate']}\u0000${record['id']}',
      BackupSections.reminderOccurrenceStates =>
        '${record['localDate']}\u0000${record['id']}',
      _ => id.toString(),
    };
  }

  static bool envelopesEqual(
    Map<String, Object?> first,
    Map<String, Object?> second,
  ) =>
      BackupCanonicalCodec.encode(first) == BackupCanonicalCodec.encode(second);

  static bool recordsEqual(
    String section,
    Map<String, Object?> first,
    Map<String, Object?> second,
  ) {
    if (section == BackupSections.foodCatalog ||
        section == BackupSections.foodRecipes ||
        section == BackupSections.foodMealMasters) {
      return FoodV2CanonicalService.digest(first) ==
          FoodV2CanonicalService.digest(second);
    }
    if (section == BackupSections.food &&
        first['recordVersion'] == 2 &&
        second['recordVersion'] == 2) {
      final firstData = first['data'];
      final secondData = second['data'];
      if (firstData is Map && secondData is Map) {
        return FoodV2CanonicalService.digest(
              Map<String, Object?>.from(firstData),
            ) ==
            FoodV2CanonicalService.digest(
              Map<String, Object?>.from(secondData),
            );
      }
    }
    return envelopesEqual(first, second);
  }

  static String recordId(String section, Map<String, Object?> record) {
    final key = switch (section) {
      BackupSections.foodCatalog => 'foodId',
      BackupSections.foodRecipes => 'recipeId',
      BackupSections.foodMealMasters => 'mealMasterId',
      BackupSections.operationSyncHistory => 'operationId',
      BackupSections.morningBriefRecords ||
      BackupSections.dailyDebriefRecords => 'localDate',
      BackupSections.reportSyncHistory => 'exchangeId',
      BackupSections.trainingAnalysisReportRecords => 'targetRecordId',
      BackupSections.periodicReportRecords => 'id',
      BackupSections.legacyDailySummaryRecords => 'localDate',
      BackupSections.profile => 'version',
      BackupSections.dailyAggregateRecords => 'operationDate',
      _ => 'id',
    };
    final value = record[key];
    if (section == BackupSections.profile && value == 1) {
      return ProfileModel.recordId;
    }
    if (value is! String || value.isEmpty) {
      throw BackupException('invalid_record', '$section has an invalid ID.');
    }
    return value;
  }

  static Map<String, Object?> _deepCopyMap(Map source) => {
    for (final entry in source.entries)
      entry.key.toString(): _deepCopyValue(entry.value),
  };

  static String _failureCategory(Object error) => switch (error) {
    FormatException _ => 'format_exception',
    TypeError _ => 'type_error',
    BackupException _ => 'backup_contract',
    _ => 'validator_exception',
  };

  /// Applies the current local notification contract only at restore time.
  /// Decode validation intentionally sees original backup bytes first so their
  /// published integrity digests remain meaningful.
  static Map<String, Object?> normalizeForImport(
    String section,
    Map<String, Object?> record,
  ) =>
      section == BackupSections.schedules ||
          section == BackupSections.reminderDefinitions
      ? normalizeNotificationTimeZoneRecord(record)
      : record;

  static Object? _deepCopyValue(Object? value) {
    if (value is Map) return _deepCopyMap(value);
    if (value is Iterable) {
      return [for (final item in value) _deepCopyValue(item)];
    }
    return value;
  }
}

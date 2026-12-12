import '../../features/activity/models/activity_summary_state.dart';
import '../../features/food/repository/indexed_db_food_repository.dart';
import '../../features/repositories/app_repository_container.dart';
import '../../features/status/repositories/status_repository.dart';
import '../../features/training/models/training_record_read_model.dart';
import '../../features/food/models/food_summary_state.dart';
import '../../features/morning/models/morning_fact_state.dart';
import '../../features/training/models/training_summary_state.dart';
import '../../features/operation_date/services/operation_date_service.dart';
import 'package:flutter/foundation.dart';
import 'daily_log_confirmation_state.dart';

class DailyStateRestoreService {
  DailyStateRestoreService._();

  static Future<void>? _inFlightRestore;
  static bool _hasRestored = false;

  // Inputs are verified during this initialization only. No snapshot survives
  // startup, recovery, or a refresh following a write.
  static Future<void> restoreAfterVerification({
    required String localDate,
    required StatusReadResult status,
    required FoodReadResult food,
    required List<TrainingRecordReadModel> training,
    required AppRepositoryContainer repositories,
  }) => _restoreOnce(
    () => _restoreDate(
      localDate,
      morning: () async {
        morningFactNotifier.value = summarizeMorningRecords(
          status.values,
          localDate,
        );
      },
      food: () async {
        foodSummaryNotifier.value = summarizeFoodRecords(
          repositories.foodMixedRead.projectVerifiedDay(food, localDate),
        );
      },
      training: () async {
        trainingSummaryNotifier.value = summarizeTrainingRecords(
          training,
          localDate,
        );
      },
    ),
    force: true,
  );

  static Future<void> restore({
    bool force = false,
    OperationDateService operationDateService = const OperationDateService(),
  }) => _restoreOnce(
    () async => _restoreDate((await operationDateService.current()).value),
    force: force,
  );

  static Future<void> _restoreOnce(
    Future<void> Function() action, {
    required bool force,
  }) {
    if (force) {
      _hasRestored = false;
      _inFlightRestore = null;
    }
    if (_hasRestored) {
      return Future<void>.value();
    }

    final inFlightRestore = _inFlightRestore;
    if (inFlightRestore != null) {
      return inFlightRestore;
    }

    final restoreFuture = _restore(action);
    _inFlightRestore = restoreFuture;
    return restoreFuture;
  }

  static Future<void> _restore(Future<void> Function() action) async {
    try {
      await action();
      _hasRestored = true;
    } finally {
      _inFlightRestore = null;
    }
  }

  static Future<void> _restoreDate(
    String localDate, {
    Future<void> Function()? morning,
    Future<void> Function()? food,
    Future<void> Function()? training,
  }) => Future.wait<void>([
    morning?.call() ?? refreshMorningFact(localDate: localDate),
    refreshActivitySummary(localDate: localDate),
    food?.call() ?? refreshFoodSummary(localDate: localDate),
    training?.call() ?? refreshTrainingSummary(localDate: localDate),
    refreshDailyLogConfirmationStatus(localDate: localDate),
  ]);

  @visibleForTesting
  static void resetForTesting() {
    _inFlightRestore = null;
    _hasRestored = false;
  }
}
